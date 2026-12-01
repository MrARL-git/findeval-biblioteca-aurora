#!/bin/bash
# prov04: rol APP (API + Redis + cron): arranca servicios con los ficheros ya remediados
set -e
export DEBIAN_FRONTEND=noninteractive
# redis ya está hardcodeada en /etc/redis/redis.conf (loopback+AUTH): reemplazo AUTH
REDIS_PW="${REDIS_PW:-AuroraRedis2026!}"
sed -i "s/AURORAREDIS_CAMBIAR/$REDIS_PW/" /etc/redis/redis.conf
systemctl restart redis-server
# env de la API (hash de la sesión + credenciales de BD reales)
REDIS_URL_LINE="redis://:${REDIS_PW}@127.0.0.1:6379/0"
DB_PW="${AURORA_DB_PASSWORD:-AuroraLab2026!}"
cat > /etc/aurora/aurora.env <<ENV
AURORA_SECRET_KEY=${AURORA_SECRET_KEY:-$(head -c 24 /dev/urandom | base64)}
AURORA_DB_HOST=10.0.2.3
AURORA_DB_USER=aurora
AURORA_DB_PASSWORD=${DB_PW}
AURORA_DB_NAME=biblioteca
AURORA_REDIS_URL=${REDIS_URL_LINE}
AURORA_TMP=/var/lib/aurora/tmp
AURORA_ETC_EXTRA=/etc/aurora/extra.py
AURORA_RESET_TTL_MIN=10
AURORA_RESET_MAX=3
ENV
chown aurora-api:aurora-api /etc/aurora/aurora.env
chmod 600 /etc/aurora/aurora.env
# extra del técnico: solo root lo escribe
printf 'CORREOS = ["avisos@aurora.madrid"]\n' > /etc/aurora/extra.py
chmod 644 /etc/aurora/extra.py
systemctl restart aurora-api
sleep 3
systemctl enable aurora-api redis-server cron >/dev/null 2>&1
# cortafuegos: app habla con la BD y la edge la alcanza en 5000
IP_EDGE=$(ip -4 addr show "$(ip route | awk '/10.0.1.1/ {print $3; exit}')" 2>/dev/null | grep -oP '(?<=inet )[\d.]+' | head -1)
ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing
ufw allow from 10.0.1.1 to any port 22 proto tcp
ufw allow from 10.0.1.1 to any port 5000 proto tcp
ufw allow out to 10.0.2.3 port 3306 proto tcp
ufw --force enable >/dev/null
echo PROV04_OK
