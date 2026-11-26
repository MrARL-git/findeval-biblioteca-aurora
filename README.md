# Biblioteca Aurora — API de socios y préstamos de la red de bibliotecas

> **Material de laboratorio para la práctica de fin de evaluación (Módulo 5023).** Contiene
> vulnerabilidades **deliberadas**. Ejecutar SOLO en `localhost`/redes del laboratorio.
> Nunca desplegarlo en producción ni usarlo fuera de clase.

## Qué es esto

Biblioteca Aurora: la API que usan la web pública y los terminales de las 3 bibliotecas
municipales para socios, préstamos y avisos. Arquitectura de **tres servicios**, además de
un **script de sistema** que corre por cron:

```
Nginx ──► gunicorn / API Flask (:5000, solo interna) ──► MySQL (:3306 interno)
                                         └────────────► Redis (:6379, sesiones y preferencias)
cron (root) ──► scripts/informe_prestamos.py ──► CSV de vencidos + carpeta compartida tmp/
```

## Stack

| Pieza | Tecnología |
|---|---|
| API | Python + Flask 2.0 (+ pymMySQL, redis, requests) |
| Cache/sesiones | Redis 6 |
| BD | MariaDB / MySQL 8 |
| Script | Python CLI lanzado por cron (informe de vencidos) |

## Puesta en marcha (entorno de desarrollo)

```powershell
# 1. Base de datos:
C:\xampp\mysql\bin\mysql.exe -u root < setup.sql
# 2. Dependencias:
cd C-biblioteca-aurora
python3 -m pip install -r requirements.txt
# 3. Redis arrancado con la configuración entregada (deploy/redis.conf tal y como está)
redis-server deploy/redis.conf
# 4. API:
python3 app.py         # http://localhost:5000
# 5. El cron de la instalación original está en deploy/cron-aurora (así lo dejó el técnico)
```

Usuarios de la API: `bibliotecaria@aurora.madrid` / `Biblio2025!` · `auxiliar@aurora.madrid` / `123456`.

## Superficie de la API (+ el script)

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/api/salud` | Comprobación de vida |
| GET | `/api/socios` | Listado de socios |
| POST | `/api/login` | Login del personal (devuelve `socio-<id>-<email>`) |
| GET | `/api/prestamo/:id` | Detalle de un préstamo |
| POST | `/api/preferencias` | Guardar preferencias del socio (se cachean en Redis) |
| GET | `/api/preferencias/<email>` | Leer preferencias del socio |
| POST | `/api/importar-catalogo` | Descarga un catálogo externo sugerido por el bibliotecario |
| POST | `/api/reset` · `/api/reset/confirmar` | Recuperación de contraseña con código de 8 dígitos |
| POST | `/api/portada/<socio_id>` | Subir la foto que se imprime en el carnet (cabecera `X-Nombre-Fichero`) |
| GET | `/api/vencidos` | Préstamos vencidos |
| cron | `scripts/informe_prestamos.py` | Informe de vencidos cada 30 min (como root, tal está instalado) |
| — | `deploy/redis.conf` | Configuración de Redis tal y como la dejó el técnico |
| — | `deploy/cron-aurora` | Fichero de cron tal y como está instalado |

## Notas técnicas

- La API NO incluye tests, docker-compose ni scripts de despliegue: eso lo decide cada equipo
  en el trabajo (realismo: tal y como está la empresa).
- La carpeta compartida `/var/lib/aurora/tmp` se usa para temporales del script y para las
  portadas que suben los socios desde el terminal de la biblioteca.
