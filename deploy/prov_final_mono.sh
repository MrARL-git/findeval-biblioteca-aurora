#!/bin/bash
# prov_final: despliegue monolítico defendible (todo en aurora-app).
# nginx :80 -> gunicorn 127.0.0.1:5000 -> MariaDB local + Redis local + cron remediado.
set -e
export DEBIAN_FRONTEND=noninteractive
# netplan simple: solo eth0 (NAT) con optional
mv -f /etc/netplan/50-cloud-init.yaml /etc/netplan/50-cloud-init.yaml.bak 2>/dev/null || true
cat > /etc/netplan/60-aurora.yaml <<'Y'
network:
  version: 2
  renderer: networkd
  ethernets:
    eth0:
      dhcp4: true
      optional: true
Y
chmod 600 /etc/netplan/*.yaml
netplan apply
sleep 2
# MariaDB local (la BD en la misma máquina, puerto solo loopback)
cat > /etc/mysql/mariadb.conf.d/60-aurora.cnf <<'MY'
[mysqld]
bind-address = 127.0.0.1
skip-name-resolve = ON
MY
systemctl restart mariadb
sleep 3
mysql < /root/setup.sql 2>/dev/null || mysql < /home/vagrant/setup.sql
mysql -e "CREATE USER IF NOT EXISTS 'aurora'@'127.0.0.1' IDENTIFIED BY 'AuroraLab2026!';
GRANT SELECT,INSERT,UPDATE,DELETE ON biblioteca.* TO 'aurora'@'127.0.0.1';
FLUSH PRIVILEGES;"
# env: DB local, redis local con AUTH
cat > /etc/aurora/aurora.env <<'ENV'
AURORA_DB_HOST=127.0.0.1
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
ENV
grep -q AURORA_SECRET_KEY /etc/aurora/aurora.env || sed -i "1i AURORA_SECRET_KEY=$(head -c 24 /dev/urandom | base64 | tr -d '=')" /etc/aurora/aurora.env
printf 'CORREOS = ["avisos@aurora.madrid"]\n' > /etc/aurora/extra.py
chmod 640 /etc/aurora/aurora.env /etc/aurora/extra.py
# nginx en :80 con proxy local + cabeceras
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
systemctl enable --now nginx >/dev/null 2>&1
systemctl restart nginx
systemctl restart aurora-api
sleep 3
systemctl enable aurora-api redis-server cron mariadb >/dev/null 2>&1
# UFW: gestión por NAT permitida (22), web 80 expuesta, todo lo demás denegado
ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing
ufw allow from 10.0.2.2 to any port 22 proto tcp comment 'gestion NAT'
ufw allow 80/tcp comment 'web publica'
ufw allow out on eth0 comment 'salida NAT updates/dns'
ufw --force enable >/dev/null
curl -s -m 4 http://127.0.0.1/api/salud && echo && echo PROV_FINAL_OK
