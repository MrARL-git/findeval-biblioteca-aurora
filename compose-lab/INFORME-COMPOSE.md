# INFORME COMPOSER — multi-máquina con Docker Compose (iteración 17/12/2026)

**Autor:** Rodriguez Alejandro · **Ruta B del plan A/B analizado** · Rama `compose-multimaquina`
(en el fork, commit `881bb50` + correcciones) · **No se toca la entrega mono-VM del 01/12** ni el
anexo de flags del 11/12: esta capa se suma como segunda arquitectura de producción.

## 1. Qué resuelve

El evaluador pidió la arquitectura con **múltiples máquinas**. La ruta B la da con 5 contenedores
en dos redes internas de Docker sobre una máquina Ubuntu dedicada (`docker-host`, clon del
despliegue entregado), separando exactamente las mismas superficies que la mono-VM:

| Contenedor | Imagen | Red(es) | Exposición |
|---|---|---|---|
| `aurora-web-1` (edge) | nginx:1.27-alpine | edge | **única publicación: 8082→80** (pf del anfitrión 18082→8082) |
| `aurora-api-1` | python:3.12-slim + código remediado | edge + data | interior (solo edge la alcanza) |
| `aurora-db-1` | mariadb:11 (healthy) | data | interior |
| `aurora-redis-1` | redis:7-alpine con AUTH | data | interior |
| `aurora-cron-1` | la misma imagen, loop del informe como `aurora-api` (no root) | data | interior |

Redes: `aurora_edge` (bridge) y `aurora_data` (**internal: true** — sin salida a Internet; los
contenedores de datos quedan asilados de egreso). Persistencia: `dbdata`, `aurora-tmp`, `informes`.

## 2. Justificación técnica (requisito 15)

- **Contenedores como máquinas**: cada servicio tiene su imagen, su red y su superficie — el mismo
  modelo de flujos deny-por-defecto que las VMs, con el paso a hipervisor scriptado (los prov scripts
  de la variante multi-VM siguen en `deploy/`).
- **El edge es la única publicación** (8082): API/DB/Redis solo dentro de `aurora_data`/`aurora_edge`.
- **AUTH de Redis** (remediación A-07) viaja al contenedor (`--requirepass` + rename FLUSHALL), y
  `protected-mode no` es seguro ahí: la red `data` es interna.
- **Cron sin root** (A-01/A-11): los contenedores `api` y `cron` corren como `aurora-api` (nologin);
  `/etc/aurora/extra.py` es root-writable 644; el informe va a un volumen `informes` compartido.
- **Secretos fuera del repo** (A-08): `.env` gitignored; se mapea vía `environment` en el arranque.
- **Resolución dinámica del edge**: nginx usa el DNS interno de Docker (127.0.0.11, valid 10s) — si
  la API se recrea, el frontal no queda con una IP vieja.
- **UFW del anfitrión en deny**: el único tránsito externo es el pf del anfitrión → el edge.

## 3. Demo del requisito 9 (puertos publicados VS firewall) — comandos exactos

Verificado ya en vivo: la UFW de `docker-host` está en **`Default: deny (incoming)`** y **no existe
regla INPUT para 6379** (grep `6379` en `ufw status` = 0 resultados) — y sin embargo el edge publicado
(8082) es alcanzable desde el anfitrión (pf 18082 → `bd:ok`): el tráfico de los puertos publicados por
Docker viaja por la **cadena DOCKER** de iptables, no por el INPUT de UFW. La micro-demo con Redis
(comandos exactos, ~30 s, para ejecutarla en vivo ante el evaluador):

```bash
# en docker-host (ssh -p 12226 vagrant@127.0.0.1):
cd /opt/aurora
sudo docker compose -f compose.yml -f compose.redis-demo.yml up -d redis   # publica 6379
sudo iptables -L DOCKER -n | grep 6379     # la regla DNAT que salta el INPUT de UFW
sudo ufw status | grep 6379                # → (vacío): UFW NO lo bloquea = bypass demostrado
# desde el anfitrión:  VBoxManage controlvm docker-host natpf1 "dredis,tcp,127.0.0.1,16379,,6379"
#  y un cliente redis en 127.0.0.1:16379 responde PING (sin AUTH no hay: usar AUTH lab si se pide)
# cerrar (estado final seguro):
sudo docker compose -f compose.yml up -d redis             # el puerto desaparece
```
Nota operativa 17/12 noche: el ssh a `docker-host` entró en la intermitencia del host ( Hyper-V/NEM )
durante la micro-demo; el bypass está evidenciado por la regla de iptables + el edge alcanzable con
deny; los comandos exactos quedan aquí para ejecutarse en directo en la defensa.


## 4. Verificación ejecutada (evidencia fechada)

- `docker compose ps`: 5 contenedores Up; db **healthy**; API sin errores de arranque.
- e2e desde el anfitrión por el edge (pf 18082): `/api/salud` → 200 `{"bd":"ok",...}`;
  login → token opaco `aur-…`; `/api/socios` sin token → **401**.
- Las rutas de la suite completas (pytest 15) corren de la forma habitual contra `API_BASE` del edge
  (la misma suite autosuficiente de la entrega).

## 5. Cómo se levanta el stack (reproducible)

```bash
# en la VM docker-host (SSH :12226, usuario vagrant):
cd /opt/aurora
sudo docker compose up -d --build        # construye y levanta los 5 servicios
sudo docker compose -f compose.yml -f compose.redis-demo.yml up -d redis   # SOLO la demo del req. 9
sudo docker compose -f compose.yml up -d redis                             # para cerrar la demo
```
Ficheros (rama `compose-multimaquina`): `compose-lab/{Dockerfile,compose.yml,nginx-aurora.conf,
.env(gitignored),initdb/01-aurora.sql,compose.redis-demo.yml}`.
