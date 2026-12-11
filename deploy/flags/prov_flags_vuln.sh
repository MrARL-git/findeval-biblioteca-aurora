#!/bin/bash
# Instancia VULNERABLE del material original (laboratorio, NUNCA producción):
# caza de F1 (pickle RCE — hallazgos A-02+A-07) y F2 (BD con credenciales del
# config.py original — hallazgo A-08). Deja la API original tal cual la escribió
# el técnico: 0.0.0.0:5000, debug=True, Redis sin AUTH y bind 0.0.0.0.
# Ejecutar en aurora-lab-vuln con sudo: sudo bash prov_flags_vuln.sh
set -euo pipefail

REPO=/opt/aurora-lab/repo        # clon del fork del proyecto
LAB=/opt/aurora-lab/vuln
FLAG1='FLAG{compromiso_web}'
FLAG2='FLAG{flag_bd_interna}'

# ---- 1) el código original sale del commit base del fork (a771357…: upstream) --
if [ ! -d "$REPO/.git" ]; then
    mkdir -p "$(dirname "$REPO")"
    git clone https://github.com/MrARL-git/findeval-biblioteca-aurora.git "$REPO"
fi
SHA=$(git -C "$REPO" rev-list --max-parents=0 main | head -1)
mkdir -p "$LAB/deploy"
for f in app.py config.py setup.sql; do git -C "$REPO" show "$SHA:$f" > "$LAB/$(basename "$f")"; done
git -C "$REPO" show "$SHA:deploy/redis.conf" > "$LAB/deploy/redis.conf"
echo "codigo original extraido de $SHA"

# ---- 2) esta VM es copia de la de defensa: aquí se apunta el lab ---------------
systemctl disable --now nginx aurora-api cron redis-server >/dev/null 2>&1 || true

# ---- 3) firewall del lab: gestion + la superficie vulnerable ------------------
ufw --force reset >/dev/null
ufw default deny incoming
ufw default allow outgoing
ufw allow from 10.0.2.2 to any port 22 proto tcp comment 'gestion NAT'
ufw allow 5000/tcp comment 'API vulnerable del lab'
ufw allow 6379/tcp comment 'redis vulnerable (A-07, tal como la dejo el tecnico)'
ufw --force enable >/dev/null

# ---- 4) BD original (semillas en claro del material) + fila F2 ----------------
systemctl restart mariadb
sleep 3
mysql -e 'DROP DATABASE IF EXISTS biblioteca;'
mysql < "$LAB/setup.sql"
mysql biblioteca -e "INSERT INTO usuarios (email, password, nombre) VALUES ('${FLAG2}@flag.interna', '123456', 'Senal BD interna');"

# ---- 5) Redis vulnerable, tal como lo dejo el tecnico (sin AUTH, 0.0.0.0) -----
redis-server "$LAB/deploy/redis.conf" --daemonize yes
sleep 1

# ---- 6) F1 en disco: la lee el payload pickle (eval) --------------------------
printf '%s\n' "$FLAG1" > /opt/aurora/flag1.txt
chmod 644 /opt/aurora/flag1.txt

# ---- 7) API original en :5000 -------------------------------------------------
PIDFILE=/opt/aurora-lab/app.pid
if [ -f "$PIDFILE" ]; then kill "$(cat "$PIDFILE")" 2>/dev/null || true; fi
cd "$LAB"
nohup /opt/aurora/venv/bin/python app.py > "$LAB/app.log" 2>&1 &
echo $! > "$PIDFILE"
sleep 5
curl -s -m 5 http://127.0.0.1:5000/api/salud && echo && echo PROV_VULN_OK
