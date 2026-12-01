#!/bin/bash
# prov05c: rol EDGE (nginx público) — netplan estáticos con optional + UFW sin bloqueo de gestión
set -e
export DEBIAN_FRONTEND=noninteractive
mv -f /etc/netplan/50-cloud-init.yaml /etc/netplan/50-cloud-init.yaml.bak 2>/dev/null || true
cat > /etc/netplan/60-aurora.yaml <<'Y'
network:
  version: 2
  renderer: networkd
  ethernets:
    eth0:
      dhcp4: true
      optional: true
    eth1:
      dhcp4: false
      optional: true
      addresses: [192.168.56.40/24]
    eth2:
      dhcp4: false
      optional: true
      addresses: [10.0.1.1/24]
Y
chmod 600 /etc/netplan/60-aurora.yaml
netplan apply
sleep 3
# identificación y claves propias del edge (los clones copian la del original)
printf '%s' 'edge-aurora' > /etc/hostname
sed -ri "s/^\s*127.0.1.1.*/127.0.1.1 edge-aurora/" /etc/hosts
grep -q edge-aurora /etc/hosts || echo "127.0.1.1 edge-aurora" >> /etc/hosts
rm -f /etc/machine-id && systemd-machine-id-setup >/dev/null
# roles que no tocan al edge fuera
systemctl disable --now aurora-api mariadb redis-server cron >/dev/null 2>&1 || true
# nginx: proxy hacia la APP por la red interna
cat > /etc/nginx/sites-available/aurora <<'NGX'
server {
    listen 80 default_server;
    server_name _;
    client_max_body_size 2m;
    autoindex off;
    location / {
        proxy_pass http://10.0.1.2:5000;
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
systemctl enable nginx fail2ban >/dev/null 2>&1
systemctl restart nginx fail2ban
echo PROV05C_NET_OK
