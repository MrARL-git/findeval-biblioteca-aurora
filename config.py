"""Configuración de Biblioteca Aurora.

Requisito del trabajo: ningún secreto en el repositorio. Todos los valores
criticos llegan por entorno (systemd EnvironmentFile) y los ficheros con
valores reales no se versionan (.env / config.local en .gitignore).
"""
import os


def _env(nombre, defecto=None, obligatorio=False):
    valor = os.environ.get(nombre, defecto)
    if obligatorio and not valor:
        raise RuntimeError(f"Falta la variable de entorno {nombre}")
    return valor


# Flask: clave de firma de sesiones (fuera del repo)
SECRET_KEY = _env("AURORA_SECRET_KEY", "solo-laboratorio-cambiar", obligatorio=True)

# SMTP para avisos (fuera del repo)
SMTP = {
    "host": _env("AURORA_SMTP_HOST", ""),
    "user": _env("AURORA_SMTP_USER", ""),
    "password": _env("AURORA_SMTP_PASSWORD", ""),
}

# Base de datos: la API solo habla con la BD por la red interna (10.0.2.x)
DB = {
    "host": _env("AURORA_DB_HOST", "127.0.0.1"),
    "user": _env("AURORA_DB_USER", "aurora"),
    "password": _env("AURORA_DB_PASSWORD", "", obligatorio=True),
    "database": _env("AURORA_DB_NAME", "biblioteca"),
}

# Redis: loopback + contraseña (deploy/redis.conf activa protected-mode)
REDIS_URL = _env("AURORA_REDIS_URL", "redis://127.0.0.1:6379/0")

# Carpeta temporal compartida (grupo dedicado aurora-cron, modo 0770)
TMP_PORTADAS = _env("AURORA_TMP", "/var/lib/aurora/tmp")

# Fichero "extra" de configuración del técnico: FUERA de la carpeta
# compartida (escribible solo por root). Cierra la cadena
# API -> tmp -> cron->root (informe_prestamos.py ya no hace exec de tmp).
ETC_EXTRA = _env("AURORA_ETC_EXTRA", "/etc/aurora/extra.py")

# Fuentes de catálogo permitidas para importar-catalogo (lista blanca, anti SSRF)
CATALOGOS = {
    "municipal": "https://catalogo.aurora.madrid/lista.json",
}

# TTL del código de reset (minutos) y tope de peticiones por correo
RESET_TTL_MIN = int(_env("AURORA_RESET_TTL_MIN", "10"))
RESET_MAX_POR_CORREO = int(_env("AURORA_RESET_MAX", "3"))
