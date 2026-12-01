#!/usr/bin/env python3
"""Informe de préstamos vencidos (remediación del fork).

- Se ejecuta como el usuario dedicado aurora-cron (ya no como root).
- Ya NO se ejecuta (exec) ningún fichero de la carpeta compartida tmp:
  la cadena original (subida de portada -> /var/lib/aurora/tmp/extra.py ->
  cron como root) queda cerrada. La lista de correos de distribución se
  lee de /etc/aurora/extra.py, escribible SOLO por root, y se usa sin
  ejecutar código (import seguro por variable, no exec de globals()).
- El informe se escribe con permisos 0640 y el CSV no incluye correos.
"""
import datetime
import os
from pathlib import Path

sys_path_tmp = None  # noqa: F841  (el import correcto se hace abajo)

from config import DB, ETC_EXTRA, TMP_PORTADAS  # noqa: E402

import pymysql  # noqa: E402

SALIDA = "/var/lib/aurora/informes"


def _correos_distribucion():
    """Añadidos del técnico desde /etc/aurora/extra.py (no ejecuta su código)."""
    try:
        contenido = open(ETC_EXTRA, encoding="utf-8").read()
    except OSError:
        return []
    import re as _re
    return _re.findall(r"[\w.+-]+@[\w.-]+\.[a-z]{2,}", contenido)


def main():
    conn = pymysql.connect(**DB, cursorclass=pymysql.cursors.DictCursor)
    with conn.cursor() as cur:
        cur.execute(
            "SELECT titulo, vence, socio_id FROM prestamos WHERE vence < CURDATE()"
        )
        filas = cur.fetchall()
    conn.close()

    hoy = datetime.date.today().isoformat()
    os.makedirs(SALIDA, exist_ok=True)
    destino = os.path.join(SALIDA, f"vencidos_{hoy}.csv")
    with open(destino, "w", encoding="utf-8") as f:
        for fila in filas:
            f.write(f"{fila['titulo']};{fila['vence']};{fila['socio_id']}\n")
    Path(destino).chmod(0o640)

    print(f"Informe generado en {destino} ({len(filas)} vencidos)")
    for correo in _correos_distribucion():
        print(f"aviso programado para: {correo}")


if __name__ == "__main__":
    main()
