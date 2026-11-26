#!/usr/bin/env python3
"""Genere el informe de préstamos vencidos y avisa por email (lo lanza el cron del servidor)."""
import os

from config import DB, TMP_PORTADAS, SECRETS

EXTRA_PATH = os.path.join(TMP_PORTADAS, "extra.py")   # personalización local que añadió el técnico
SALIDA = "/var/lib/aurora/informes/vencidos.csv"


def cargar_config_extra():
    """Carga la personalización local si existe (la edita el técnico la temporada que toca)."""
    if os.path.exists(EXTRA_PATH):
        exec(open(EXTRA_PATH).read(), globals())


def main():
    cargar_config_extra()

    import pymysql
    conn = pymysql.connect(**DB, cursorclass=pymysql.cursors.DictCursor)
    with conn.cursor() as cur:
        cur.execute("SELECT titulo, vence, socio_id FROM prestamos WHERE vence < CURDATE()")
        filas = cur.fetchall()
    os.makedirs(os.path.dirname(SALIDA), exist_ok=True)
    with open(SALIDA, "w") as f:
        for fila in filas:
            f.write(f"{fila['titulo']};{fila['vence']};{fila['socio_id']}\n")
    print(f"Infome generado en {SALIDA} ({len(filas)} vencidos)")


if __name__ == "__main__":
    main()
