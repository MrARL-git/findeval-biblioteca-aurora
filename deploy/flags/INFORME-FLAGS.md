# Anexo de informe — Flags de defensa (Biblioteca Aurora, opción C)

**Autor:** Rodriguez Alejandro · **Fecha:** 11/12/2026
**Entorno original entregado:** fork `MrARL-git/findeval-biblioteca-aurora` (rama `main`,
entrega 2026-12-01, sin modificar) · **Esta capa de flags:** rama `flags-defensa`.

## 1. Qué añade esta iteración

Tres señales, una por nivel de penetración, plantadas en el despliegue con scripts de
provisión versionados (`deploy/flags/`). No aparecen en ningún endpoint del material
original: verifican en directo las afirmaciones de seguridad del enunciado.

| # | Valor | Entorno/escondite | Caza | Evidencia | Demuestra |
|---|---|---|---|---|---|
| F1 | `FLAG{compromiso_web}` | **lab vulnerable** `aurora-lab-vuln`: `/opt/aurora/flag1.txt` | pickle malicioso sobre Redis expuesto (A-07) + `pickle.loads` (A-02): `SET prefs:caza@flag.local`; `eval` del payload lee el fichero y la API lo devuelve | `evidencias-flags/f1_caza.txt` | req. 7/12: qué se pierde si cae la capa web |
| F2 | `FLAG{flag_bd_interna}` | fila en `usuarios` (lab **y** producción) | lab: credenciales en claro del `config.py` original (A-08), MySQL por TCP; producción: solo `sudo mysql` en la máquina | `evidencias-flags/prod_flags.txt` | req. 5/7: la BD solo la toca quien la necesita |
| F3 | `FLAG{flag_zona_gestion}` | **producción**: `/opt/gestion/flag3.txt` (directorio 750 root:root) | canal de administración: SSH desde la red de gestión + clave ed25519 + `sudo`; sin sudo → *Permission denied* | `evidencias-flags/prod_flags.txt` | req. 4/6: administración solo desde gestión con verificación adicional |

## 2. Procedimiento reproducible

1. **Producción** (`ubuntu-24.04-…3311`, snapshot `aurora-final-defensa`): `scp
   deploy/flags/prov_flags_prod.sh` + `sudo bash /tmp/prov_flags_prod.sh`
   (idempotente: siembra F2 con contraseña hash werkzeug y F3 750/644).
2. **Lab vulnerable**: `VBoxManage clonevm` de la de producción, reglas NAT propias
   (2234/5001/6379), `scp deploy/flags/prov_flags_vuln.sh` + `sudo bash
   /tmp/prov_flags_vuln.sh`: extrae el código ORIGINAL del commit base `a7713572…`
   (upstream), re-siembra la BD con el `setup.sql` original (contraseñas en claro),
   recrea el usuario `aurora` con las credenciales del `config.py` original, levanta
   Redis TAL CUAL lo dejó el técnico (bind 0.0.0.0, sin AUTH) y arranca la API
   original en 0.0.0.0:5000 con `debug=True`.
3. La caza exacta de cada flag está en `deploy/flags/README-FLAGS.md` y la herramienta
   de F1 es `deploy/flags/caza_f1.py` (stdlib: socket RESP + HTTP).

## 3. Resultados y negativos (11/12/2026)

- **F1 cazada**: respuesta de la API con `"FLAG{compromiso_web}\n"` tras
  `SET …prefs:caza@flag.local` (`+OK`) y `GET /api/preferences/caza@flag.local`.
- **F2 cazada**: fila `3 · FLAG{flag_bd_interna}@flag.interna` en lab (creds A-08)
  y en producción (consola gestion).
- **F3 cazada**: `sudo cat /opt/gestion/flag3.txt` → `FLAG{flag_zona_gestion}`;
  como `vagrant` sin sudo → *Permission denied*.
- **Negativos en producción**: `POST /api/preferencias` sin token → **401**;
  `GET /api/usuarios` → **404**; Redis → **NOAUTH** (mismo Redis que dio `PONG`
  en el lab); 3306/6379/5000 en 127.0.0.1, solo nginx :80 público (UFW: 22 solo
  desde 10.0.2.2, gestión).
- **Suite**: `15 passed in 1.36s` contra la API de producción después de plantar
  las flags — la capa de flags no altera el comportamiento entregado.

## 4. Justificación de las decisiones

- **F1 solo en el lab vulnerable**: la producción es la remediación del trabajo
  (caché JSON, Redis con AUTH): el mismo ataque no produce nada. La comparación
  es la demo de que la remediación muerde.
- **F2 en `usuarios` y no en `socios`**: los socios SÍ se sirven por API (con
  token tras la remediación); en `usuarios` ningún endpoint llega: hay que ser
  la BD. En producción la contraseña de la fila va con hash (coherente con A-09).
- **F3 como fichero de zona de gestión**: el canal de administración de este
  despliegue ES el SSH (clave ed25519 + UFW allowlist de gestión); el directorio
  750 root añade la segunda verificación a nivel de sistema. Endurecible a
  TOTP-PAM en un cambio en vivo si el evaluador lo pide.

## 5. Notas de entorno (reproducibilidad)

- VT-X no disponible en el host (Hyper-V/WHPX activo → VirtualBox corre por NEM):
  los arranques en frío tardan ~10 min y el primer arranque del clon se congeló
  en un oops de kernel a los ~400 s; un `controlvm reset` lo resolvió.
- Reglas NAT por VM — producción: solo `sshtest` (2233→22) y `webapp` (8080→80);
  lab: `vulnssh` (2234→22), `vulnweb` (5001→5000), `vulnredis` (6379→6379).
  Al clonar, la copia hereda los pf: si ambas arrancan, el último roba el puerto
  y las «evidencias de producción» salen del lab (ocurrido y reparado en vivo:
  `controlvm natpf1 delete` + `natpf1 "<regla>"` — sin verbo `add`).
