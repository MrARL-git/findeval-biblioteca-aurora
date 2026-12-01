#!/bin/bash
# prov02b: remata la instalación de la app (la parte que falló por ficheros ausentes)
set -e
cd /opt/aurora
# usuarios dedicados
id aurora-api &>/dev/null || useradd -m -s /usr/sbin/nologin aurora-api
id aurora-cron &>/dev/null || useradd -m -s /usr/sbin/nologin aurora-cron
# carpeta compartida con permisos controlados
mkdir -p /var/lib/aurora/tmp /var/lib/aurora/informes /etc/aurora
chown -R aurora-api:aurora-cron /var/lib/aurora
chmod 2770 /var/lib/aurora/tmp /var/lib/aurora/informes
install -m 600 -o aurora-api -g aurora-api /dev/null /etc/aurora/aurora.env
# unidades y cron
install -m 644 /opt/aurora/deploy/aurora-api.service /etc/systemd/system/aurora-api.service
install -m 644 /opt/aurora/deploy/cron-aurora /etc/cron.d/aurora-informe
install -m 644 /opt/aurora/deploy/redis.conf /etc/redis/redis.conf
# nginx site proxy
cat > /etc/nginx/sites-available/aurora <<'NGX'
server {
    listen 80 default_server;
    server_name _;
    client_max_body_size 2m;
    autoindex off;
    location / {
        proxy_pass http://127.0.0.1:5000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_connect_timeout 5s;
        proxy_read_timeout 15s;
        add_header X-Content-Type-Options "nosniff" always;
        add_header X-Frame-Options "DENY" always;
        add_header Referrer-Policy "no-referrer" always;
    }
}
NGX
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/aurora /etc/nginx/sites-enabled/aurora
systemctl daemon-reload
# dueños de la app
chown -R aurora-api:aurora-api /opt/aurora
echo PROV02B_OK
