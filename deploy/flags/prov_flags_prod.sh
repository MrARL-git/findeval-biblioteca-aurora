#!/bin/bash
# Planta F2 (BD interna) y F3 (zona de gestión) en la VM BASTIONADA aurora-prod.
# F1 NO se planta aquí: su caza ocurre en la instancia vulnerable del material
# original (deploy/flags/prov_flags_vuln.sh) — en producción esa técnica rebota.
# Idempotente. Ejecutar como root: sudo bash prov_flags_prod.sh
set -euo pipefail

FLAG2='FLAG{flag_bd_interna}'
FLAG3='FLAG{flag_zona_gestion}'

# ---- F2: fila en MySQL interno ---------------------------------------------
# Justificación: la API no expone la tabla usuarios por ningún endpoint y
# MariaDB solo escucha en 127.0.0.1 con UFW deny por defecto: la flag solo la
# ve quien tenga consola en la máquina (requisitos 5 y 7 del enunciado).
# La contraseña va con hash (werkzeug) para no contravenir A-09.
HASH=$(/opt/aurora/venv/bin/python -c 'from werkzeug.security import generate_password_hash; print(generate_password_hash("Lab-Flag-2026!"))')
mysql biblioteca <<SQL
DELETE FROM usuarios WHERE email LIKE 'FLAG{%';
INSERT INTO usuarios (email, password, nombre)
VALUES ('${FLAG2}@flag.interna', '$HASH', 'Senal de aislamiento interno');
SQL

# ---- F3: zona de gestión ----------------------------------------------------
# Justificación: /opt/gestion solo es alcanzable por el canal de administración
# (SSH desde la red de gestión, clave ed25519 + UFW allowlist 10.0.0.2/10.0.2.2),
# nunca desde la superficie pública 80/tcp (requisitos 4 y 6).
mkdir -p /opt/gestion
chmod 750 /opt/gestion
printf '%s\n' "$FLAG3" > /opt/gestion/flag3.txt
chmod 644 /opt/gestion/flag3.txt

echo "PROV_FLAGS_PROD_OK"
echo "verifica F2: sudo mysql -N -e \"SELECT id,email FROM biblioteca.usuarios WHERE email LIKE 'FLAG{%';\""
echo "verifica F3: cat /opt/gestion/flag3.txt"
