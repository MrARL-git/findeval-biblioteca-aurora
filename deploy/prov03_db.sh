#!/bin/bash
# prov03: base de datos (se ejecuta en la VM de datos) + arranque de servicios
set -e
export DEBIAN_FRONTEND=noninteractive
# MariaDB: escuchar en la red de datos 10.0.2.0/24 (solo app), no en 0.0.0.0
cat > /etc/mysql/mariadb.conf.d/60-aurora.cnf <<'MY'
[mysqld]
bind-address = 10.0.2.3
skip-name-resolve = ON
MY
systemctl restart mariadb
sleep 3
# BD y usuario desde setup.sql (hashes incluidos) - credenciales por variable
mysql < /home/vagrant/setup.sql
mysql -e "CREATE USER IF NOT EXISTS 'aurora'@'10.0.2.2' IDENTIFIED BY '${AURORA_DB_PASSWORD:-AuroraLab2026!}';
GRANT SELECT,INSERT,UPDATE,DELETE ON biblioteca.* TO 'aurora'@'10.0.2.2';
FLUSH PRIVILEGES;"
ufw --force reset >/dev/null
ufw default deny incoming
ufw default deny outgoing
ufw allow out on enp0s8 to any proto tcp
ufw allow out 3306/tcp
ufw allow out 53/tcp
ufw allow out 123/udp
ufw --force enable >/dev/null
echo PROV03_OK
