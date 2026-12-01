#!/bin/bash
# prov04c: rol APP (API + Redis + cron) — netplan statics con optional + UFW sin bloqueo de gestión NAT
set -e
export DEBIAN_FRONTEND=noninteractive
# netplan: eth0 NAT (dhcp, opcional), eth1 red edge (10.0.1.2), eth2 red datos (10.0.2.2)
mv -f /etc/netplan/50-cloud-init.yaml /etc/netplan/50-cloud-init.yaml.bak 2>/dev/null || true
cat > /etc/netplan/60-aurora.yaml <<'Y'
network:
  version: 2
  renderer: networkd
  ethernets:
    eth0:
      dhcp4: true
      optional: true
      dhcp4-overrides:
        use-routes: true
    eth1:
      dhcp4: false
      optional: true
      addresses: [10.0.1.2/24]
    eth2:
      dhcp4: false
      optional: true
      addresses: [10.0.2.2/24]
Y
chmod 600 /etc/netplan/60-aurora.yaml
netplan apply
sleep 3
# Redis remediado del repo (loopback + AUTH)
sed -i "s/AURORAREDIS_CAMBIAR/AuroraRedis2026!/" /etc/redis/redis.conf
systemctl restart redis-server
# MariaDB local NO es rol de la app (la BD vive en la máquina de datos)
systemctl disable --now mariadb >/dev/null 2>&1 || true
# env de la API
cat > /etc/aurora/aurora.env <<'ENV'
AURORA_DB_HOST=10.0.2.3
AURORA_DB_USER=aurora
AURORA_DB_PASSWORD=AuroraLab2026!
AURORA_DB_NAME=biblioteca
AURORA_REDIS_URL=redis://:AuroraRedis2026!@127.0.0.1:6379/0
AURORA_TMP=/var/lib/aurora/tmp
AURORA_ETC_EXTRA=/etc/aurora/extra.py
AURORA_RESET_TTL_MIN=10
AURORA_RESET_MAX=3
AURORA_SMTP_HOST=smtp.aurora.madrid
AURORA_SMTP_USER=avisos@aurora.madrid
AURORA_SMTP_PASSWORD=
ENV
grep -q AURORA_SECRET_KEY /etc/aurora/aurora.env || sed -i "1i AURORA_SECRET_KEY=$(head -c 24 /dev/urandom | base64 | tr -d '=')" /etc/aurora/aurora.env
chown aurora-api:aurora-api /etc/aurora/aurora.env
chmod 600 /etc/aurora/aurora.env
printf 'CORREOS = ["avisos@aurora.madrid"]\n' > /etc/aurora/extra.py
chmod 644 /etc/aurora/extra.py
systemctl restart aurora-api
sleep 4
systemctl enable aurora-api redis-server cron >/dev/null 2>&1
ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing
ufw allow from 10.0.2.2 to any port 22 proto tcp comment 'gestion NAT'
ufw allow from 10.0.1.1 to any port 22 proto tcp comment 'gestion edge'
ufw allow from 10.0.1.1 to any port 5000 proto tcp comment 'api edge'
ufw allow out to 10.0.2.3 proto tcp comment 'a BD'
ufw allow out to 10.0.1.1 proto tcp comment 'respuesta edge'
ufw --force enable >/dev/null
echo PROV04C_OK
