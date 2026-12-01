#!/bin/bash
# prov05: rol EDGE (nginx público + SSH de gestión con llave)
set -e
export DEBIAN_FRONTEND=noninteractive
systemctl stop aurora-api redis-server 2>/dev/null || true
systemctl disable aurora-api redis-server 2>/dev/null || true
# identificación y claves propias del edge
rm -f /etc/machine-id && systemd-machine-id-setup >/dev/null
rm -f /etc/ssh/ssh_host_* && ssh-keygen -A >/dev/null
# MariaDB se apaga (no es rol del edge)
systemctl stop mariadb 2>/dev/null || true
systemctl disable mariadb 2>/dev/null || true
# nginx ya sirve el proxy (config de prov02) hacia la APP por la red interna
sed -i 's|http://127.0.0.1:5000|http://10.0.1.2:5000|' /etc/nginx/sites-available/aurora
# SSH de gestión: keys ONLY + fail2ban
cat > /etc/ssh/sshd_config.d/60-aurora.conf <<'SSH'
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
SSH
systemctl restart ssh
ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow out on eth2 to 10.0.1.2 proto tcp
ufw --force enable >/dev/null
systemctl enable nginx fail2ban >/dev/null 2>&1
systemctl restart nginx fail2ban
echo PROV05_OK
