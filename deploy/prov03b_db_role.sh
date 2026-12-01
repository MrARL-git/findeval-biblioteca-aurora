#!/bin/bash
# prov03b: rol DB (MariaDB en la red interna; su NAT se retira al acabar)
set -e
export DEBIAN_FRONTEND=noninteractive
cat > /etc/netplan/60-db.yaml <<'Y'
network:
  version: 2
  ethernets:
    eth0: {dhcp4: true, optional: true}
    eth1: {addresses: [10.0.2.3/24]}
Y
netplan apply
sleep 2
printf '%s' 'db-aurora' > /etc/hostname
sed -ri "s/^\s*127.0.1.1.*/127.0.1.1 db-aurora/" /etc/hosts
grep -q db-aurora /etc/hosts || echo "127.0.1.1 db-aurora" >> /etc/hosts
rm -f /etc/machine-id && systemd-machine-id-setup >/dev/null
# MariaDB: solo en la red de datos
cat > /etc/mysql/mariadb.conf.d/60-aurora.cnf <<'MY'
[mysqld]
bind-address = 10.0.2.3
skip-name-resolve = ON
MY
systemctl restart mariadb
sleep 3
mysql < /root/setup.sql
mysql -e "CREATE USER IF NOT EXISTS 'aurora'@'10.0.2.2' IDENTIFIED BY '${AURORA_DB_PASSWORD:-AuroraLab2026!}';
GRANT SELECT,INSERT,UPDATE,DELETE ON biblioteca.* TO 'aurora'@'10.0.2.2';
FLUSH PRIVILEGES;"
systemctl stop aurora-api redis-server nginx 2>/dev/null || true
systemctl disable aurora-api redis-server nginx cron 2>/dev/null || true
rm -f /etc/cron.d/aurora-informe /etc/redis/redis.conf
# cortafuegos: solo la APP entra (gestión SSH) y el puerto de la BD
ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing
ufw allow from 10.0.2.2 to any port 22 proto tcp
ufw allow from 10.0.2.2 to any port 3306 proto tcp
ufw --force enable >/dev/null
echo PROV03_OK
