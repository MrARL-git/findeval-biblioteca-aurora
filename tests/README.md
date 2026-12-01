# Suite de tests — Biblioteca Aurora (opción C)

Unitarios: sin servicios externos (validadores puros de la API).
Integración: contra una instancia real de la API; se omiten si no está
disponible (API_BASE, por defecto http://127.0.0.1:5000).

    python -m pytest tests/ -v
