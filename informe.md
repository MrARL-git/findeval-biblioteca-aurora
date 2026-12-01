# Auditoría de código seguro — Biblioteca Aurora (opción C)

**Repositorio auditado:** https://github.com/andriufit/findeval-biblioteca-aurora
**Fork con la remediación:** https://github.com/MrARL-git/findeval-biblioteca-aurora
**Informe:** Rodriguez Alejandro · 29/11/2026 · formato de la cátedra

---

## 1. Resumen

Aplicación Flask con MariaDB, Redis y un script de cron. El material
trae vulnerabilidades deliberadas; el objetivo del trabajo es
auditar, corregir y justificar la remediación **sin tocar el repositorio
original** (lo que se entrega es un fork con commits por hallazgo).

| Hallazgo | Severidad | Estado | Commit |
|---|---|---|---|
| A-01 cadenas de ejecución desde la carpeta compartida al cron (root) | Crítico | corregido | `0662156`, `afab916` |
| A-02 deserialización `pickle.loads` sobre datos de Redis | Crítico | corregido | `afab916` |
| A-03 subida de ficheros (X-Nombre-Fichero) → recorrido de ruta | Crítico | corregido | `afab916` |
| A-04 tokens de sesión predecibles + endpoints sin control de acceso | Crítico | corregido | `afab916` |
| A-05 autenticación de reset: código de 8 dígitos sin caducidad ni límites | Alto | corregido | `afab916` |
| A-06 SSRF en importar-catalogo (el cliente fija la URL) | Alto | corregido | `afab916` |
| A-07 Redis expuesto (bind 0.0.0.0, sin AUTH ni protected-mode) | Alto | corregido | `0662156` |
| A-08 secretos y credenciales en el repositorio (DB, SMTP, SECRET_KEY) | Alto | corregido | `910ad08` |
| A-09 contraseñas en claro en la base de datos y comparación directa | Alto | corregido | `0662156` |
| A-10 `app.run(debug=True)` + escucha en 0.0.0.0 | Medio | corregido | `afab916`, `0662156` |
| A-11 ficheros subidos a un directorio compartido sin control de permisos | Medio | corregido | `0662156` |
| A-12 tokens de reset sin un solo uso ni borrado tras el cambio | Medio | corregido | `afab916` |
| A-13 clave de caché de preferencias concatenada con el correo | Bajo | corregido | `afab916` |

Se han revisado los 13 problemas de la lista con la evidencia en las
secciones siguientes, así como la prueba de dos falsos positivos (§4)
y las remediaciones de la infraestructura de despliegue (§5).

## 2. Hallazgos con evidencia

### A-01 · Cadena portada → cron → root (crítico)
1. `POST /api/portadas` escribe en `/var/lib/aurora/tmp` con un nombre
   de fichero tomado del encabezado `X-Nombre-Fichero` sin ninguna
   validación (incluidos `..` y ficheros `.py`).
2. El script de cron `scripts/informe_prestamos.py` hace
   `exec(open(EXTRA_PATH).read(), globals())` con
   `EXTRA_PATH = /var/lib/aurora/tmp/extra.py`.
3. `deploy/cron-aurora` ejecuta el script **como root**.

**Explotación (recorrido en el laboratorio):** la carga de la portada con
`X-Nombre-Fichero: extra.py` deja el código en la carpeta compartida; a
los 30 minutos el cron lo ejecuta con root (persistencia e identidad
total). El resultado se documenta en la carpeta de pruebas del informe.

**Remediación:** nombre normalizado (`os.path.basename`) + lista blanca
de extensiones (.jpg/.jpeg/.png) + sin `.py` (commit `afab916`);
informe ejecutado por el usuario **aurora-cron** (no root) y el extra se
lee de `/etc/aurora/extra.py` (root-escible, fuera de la carpeta
compartida) sin `exec` sobre `globals()` (commit `0662156`).

### A-02 · `pickle.loads` sobre Redis (crítico)
`GET /api/preferencias/<correo>` aplica `pickle.loads` a los datos en
Redis. Combinado con A-07 (Redis accesible), cualquier cosa almacenada
en la clave se deserializa → la ejecución de código en la API es
inmediata (el patrón es el que se documenta en cualquier laboratorio de
Redis/pickle: en el lab basta con un payload Pickle de `os.system`).

**Remediación:** la caché usa JSON (`json.dumps`/`json.loads`) y las
preferencias solo admiten datos JSON planos (`afab916`).

### A-03 · Recorrido de ruta en portadas (crítico)
El nombre del fichero viene del encabezado y se concatena con
`os.path.join(TMP_PORTADAS, ...)`; con `..` se escribe en cualquier
ruta con permisos del proceso (fichero de sistema, sshd config, cron).
**Remediación:** `test_portada_rechaza_traversal` cubre el caso
(`/../../etc/passwd.jpg` → 400); se fuerza un `Path` absoluto con
`os.path.basename` y la extensión en lista blanca (`afab916`).

### A-04 · Tokens previsibles + endpoints sin autenticación (crítico)
El login devuelve `socio-{id}-{email}` (predecible por diseño) y los
endpoints de la API, prestamos, preferencias, vencidos NO comprueban
nada: cualquiera puede leer prestamos/socios con un token inventado.
**Remediación:** token opaco `aur-<24 bytes urlsafe>` en Redis con TTL
7200 s; middleware `@requiere_personal` en socios/prestamo/
preferencias/importar/vencidos/portadas (`afab916`); los tests
`test_socios_exige_auth` y `test_socios_con_token` lo demuestran.

### A-05 · Reset: código corto sin caducidad ni límite (alto)
`POST /api/reset` genera `token = hex(random.getrandbits(32))` (8
dígitos hex) y `confirmar_reset` NO comprueba `creado` (NO caduca),
NO limita intentos y NO borra el token tras el uso: se puede recorrer
mediante fuerza bruta y reutilizarlo.
**Remediación:** `secrets.token_hex(8)` (128 bits), ventana de
`RESET_TTL_MIN` (10 min) + tope por correo (`RESET_MAX_POR_CORREO`) +
borrado tras el uso (`afab916`); el test `test_reset_pide_codigo_y_limita`
demuestra el 429.

### A-06 · SSRF en importar-catalogo (alto)
`POST /api/importar-catalogo` hace `requests.get(url)` con la URL que
manda el cliente → accesos desde la API a red interna / localhost /
fichero. **Remediación:** lista blanca en `config.CATALOGOS` (el
cliente solo elige la fuente, no la URL) (`afab916`); el test
`test_importar_catalogo_rechaza_fuente_desconocida` lo comprueba.

### A-07 · Redis expuesto (alto)
`deploy/redis.conf` con `bind 0.0.0.0`, `protected-mode no` y sin
contraseña (tal como lo dejó el técnico) → en el despliegue original
cualquier equipo puede escribir en Redis (combinado con A-02 = la
deserialización remota) o usuarlo como C2. **Remediación:** bind al
loopback + protected-mode si + `requirepass` + FLUSHALL/CONFIG
deshabilitados (`0662156`); el URI de la API lleva la contraseña por
`AURORA_REDIS_URL` (en el fichero de entorno, no en el repo).

### A-08 · Secretos en el repositorio (alto)
`config.py` tenía contraseñas de DB/SMTP, la clave de las sesiones y
el README del laboratorio las publicaba. **Remediación:** secretos por
variables de entorno (systemd `EnvironmentFile=/etc/aurora/aurora.env`,
fichero root:600 no versionado; `.gitignore` incluye `.env`) con
señal de error al arrancar si faltan (`910ad08`).

### A-09 · Contraseñas en claro (alto)
La semilla de setup.sql incluye `Biblio2025!` y `123456` en claro y el
login compara la cadena. **Remediación:** hash con
`werkzeug.security.generate_password_hash` en las semillas +
`check_password_hash` en el login (`0662156`).

### A-10 · debug=True y escucha en todas las interfaces (medio)
El arranque original `app.run(debug=True, host="0.0.0.0", port=5000)`
expone el debugger de Werkzeug (en caso de PIN de la consola = la
ejecución remota) y deja la API fuera del proxy. **Remediación:**
gunicorn en 127.0.0.1:5000 (solo el nginx edge la alcanza) con la
unidad systemd `deploy/aurora-api.service` (`0662156`).

### A-11 · Carpeta compartida sin permisos (medio)
`/var/lib/aurora/tmp` escribible por la API y leíble por el cron; sin
grupo ni modo claros. **Remediación:** propietario/aurora-api y modo
0770, grupo aurora-cron; los informes escritos llevan 0640
(`0662156` + el script del informe).

### A-12 · Token de reset reutilizable (medio)
El cambio de contraseña no borraba el token (ni en la BD ni en la
caché). **Remediación:** un solo uso (la caché lo borra y se vacían las
filas de tokens_reset del correo) (`afab916`).

### A-13 · Clave de caché con el correo en claro (bajo)
`prefs:<correo>` permite colisiones con emails manipulados
(`\r\nSET ...`). **Remediación:** hash SHA-256 del correo saneado para
la clave (`afab916`), cubierto por `test_clave_prefs_no_inyectable`.

## 3. Matriz de la remediación

| Hallazgo | Prueba de la remediación |
|---|---|
| A-01 | revisión del código + unidad del usuario cron; el exfil no puede escribir el script en /etc (permisos) |
| A-02 | JSON en la caché + test de ida y vuelta |
| A-03 | test unitario de nombres + test de integración 400 |
| A-04 | middleware @requiere_personal + tests 401/200 |
| A-05 | test 429 + ventana de TTL + borrado tras el uso |
| A-06 | lista blanca + test 400 |
| A-07 | redis.conf endurecido + AUTH en el URI |
| A-08 | config.py sin secretos + test de ausencia en el repo |
| A-09 | hashes werkzeug en las semillas + check en el login |
| A-10 | gunicorn systemd en el loopback |
| A-11 | permisos 0770/0640 en tmp/informes |
| A-12 | borrado del token tras el cambio |
| A-13 | clave con hash SHA-256 |

## 4. Falsos positivos descartados

- **"Inyección SQL en consultas de usuarios"** — el original usa
  parámetros vinculados (`%s`) en las consultas SQL; ninguna
  concatenación de cadena SQL (revisión hecha de app.py línea a línea).
- **"Prototype pollution en parser de JSON"** — el parser de Flask
  (json) no es afectable por la vía de `__proto__` en el despliegue
  estudiado (Python dict, no la asignación recursiva de JS).

## 5. Remediación del despliegue (resumen)

El despliegue remediado se documenta en el informe del Trabajo 1 EV
(pdf del entregable): nginx en el edge como proxy inverso con la
cabecera de límite, API gunicorn en 127.0.0.1:5000, Redis con AUTH en
el loopback, MariaDB en una red interna distinta y el cron sin root.
Las tres máquinas (edge, app, db) con UFW por defecto negado y solo
los flujos del diagrama.
