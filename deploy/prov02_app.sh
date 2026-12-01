#!/bin/bash
# prov02: aplicación, entorno Python y servicios (rol "todo" en la VM base)
set -e
export DEBIAN_FRONTEND=noninteractive
cd /opt
[ -d aurora ] || git clone -q https://github.com/MrARL-git/findeval-biblioteca-aurora.git aurora
cd /opt/aurora
python3 -m venv venv
./venv/bin/pip -q install -r requirements.txt

# usuarios dedicados
useradd -m -s /usr/sbin/nologin aurora-api 2>/dev/null || true
useradd -m -s /usr/sbin/nologin aurora-cron 2>/dev/null || true

# carpeta compartida con permisos: API escribe, cron (grupo) lee/escribe
mkdir -p /var/lib/aurora/tmp /var/lib/aurora/informes /etc/aurora
chown -R aurora-api:aurora-cron /var/lib/aurora
chmod 2770 /var/lib/aurora/tmp /var/lib/aurora/informes

# fichero de entorno de la API (los valores reales lo rellena prov04)
install -m 600 -o aurora-api -g aurora-api /dev/null /etc/aurora/aurora.env

# unidades y cron
install -m 644 deploy/aurora-api.service /etc/systemd/system/aurora-api.service
install -m 644 deploy/cron-aurora /etc/cron.d/aurora-informe
install -m 644 deploy/redis.conf /etc/redis/redis.conf

# nginx site (proxy inverso del edge: solo la API pública)
cat > /etc/nginx/sites-available/aurora <<'NGX'
server {
    listen 80 default_server;
    server_name _;
    client_max_body_size 2m;
    # sin autoindex ni ficheros sensibles si se usara root (bastionado)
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
echo PROV02_OK
