#!/bin/bash
# prov_net.sh ROLE: netplan estático por rol (edge|app|db) + regeneración de claves host
set -e
ROLE="$1"
case "$ROLE" in
  edge)
    cat > /etc/netplan/60-aurora.yaml <<'Y'
network:
  version: 2
  ethernets:
    eth0: {dhcp4: true, optional: true}
    eth1: {addresses: [192.168.56.40/24]}
    enp0s9: {addresses: [10.0.1.1/24]}
Y
    ;;
  app)
    cat > /etc/netplan/60-aurora.yaml <<'Y'
network:
  version: 2
  ethernets:
    eth0: {dhcp4: true, optional: true}
    eth1: {addresses: [10.0.1.2/24]}
    enp0s9: {addresses: [10.0.2.2/24]}
Y
    ;;
  db)
    cat > /etc/netplan/60-aurora.yaml <<'Y'
network:
  version: 2
  ethernets:
    eth0: {dhcp4: true, optional: true}
    eth1: {addresses: [10.0.2.3/24]}
Y
    ;;
  *) echo "rol?" >&2; exit 1;;
esac
chmod 600 /etc/netplan/60-aurora.yaml
rm -f /etc/netplan/50-cloud-init.yaml /etc/netplan/00-installer-config.yaml 2>/dev/null || true
# identidad propia de la máquina (los clones copian la del original)
printf '%s' "$ROLE-aurora" > /etc/hostname
sed -ri "s/^127.0.1.1.*/127.0.1.1 $ROLE-aurora/" /etc/hosts
grep -q "$ROLE-aurora" /etc/hosts || echo "127.0.1.1 $ROLE-aurora" >> /etc/hosts
rm -f /etc/machine-id && systemd-machine-id-setup >/dev/null
rm -f /etc/ssh/ssh_host_* && ssh-keygen -A >/dev/null
systemctl restart systemd-networkd
echo "NET_$ROLE"_OK
