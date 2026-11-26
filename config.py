"""Configuración de Biblioteca Aurora."""
SECRETS = {
    "SECRET_KEY": "aurora-2025-flask-sessions",
    "SMTP": {"host": "smtp.aurora.madrid", "user": "avisos@aurora.madrid", "password": "Aviso2025#"},
}
DB = {"host": "127.0.0.1", "user": "aurora", "password": "Aurora2025!", "database": "biblioteca"}
REDIS_URL = "redis://127.0.0.1:6379/0"
TMP_PORTADAS = "/var/lib/aurora/tmp"   # el script de cron y la API comparten esta carpeta temporale
