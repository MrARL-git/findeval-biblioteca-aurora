"""Tests unitarios de los validadores puros de la API (sin servicios)."""
import importlib.util
import os
import sys
from pathlib import Path

import pytest

# La API asume secretos por entorno; para los unitarios van a unos valores de test
os.environ.setdefault("AURORA_SECRET_KEY", "clave-de-test")
os.environ.setdefault("AURORA_DB_PASSWORD", "clave-de-test")

RAIZ = Path(__file__).resolve().parents[1]
spec_app = importlib.util.spec_from_file_location("config_test", RAIZ / "config.py")
config_test = importlib.util.module_from_spec(spec_app)
spec_app.loader.exec_module(config_test)


def _cargar_app():
    """Carga app.py SIN inicializar redis/mysql (import a nivel de módulo)."""
    sys.path.insert(0, str(RAIZ))
    import app  # noqa: F401
    return app


def test_config_sin_secretos_en_repo():
    """El config.py no contiene las credenciales del material original."""
    texto = (RAIZ / "config.py").read_text(encoding="utf-8")
    for secreto in ("Aurora2025!", "Aviso2025#", "aurora-2025-flask-sessions"):
        assert secreto not in texto, f"secreto del original sigue en el repo: {secreto}"


def test_portada_rechaza_traversal():
    """La vista rechaza (400) todo nombre con separadores de ruta y la
    funcion auxiliar, si recibe una ruta, solo puede devolver basenames."""
    app = _cargar_app()
    for malo in (
        "../../etc/passwd.jpg",
        "..\\..\\win.ini.png",
        "/var/lib/aurora/tmp/informe.py.png",
    ):
        resultado = app._nombre_portada_seguro(malo)
        assert resultado is None or (
            "/" not in resultado
            and "\\" not in resultado
            and resultado.lower().endswith((".jpg", ".jpeg", ".png"))
        ), malo


def test_portada_rechaza_py_y_texto():
    app = _cargar_app()
    for malo in ("extra.py.jpg", "portada.txt", "informe.py", ".", ""):
        assert app._nombre_portada_seguro(malo) is None, malo


def test_portada_acepta_solo_imagenes():
    app = _cargar_app()
    assert app._nombre_portada_seguro("carnet-12.jpg") == "carnet-12.jpg"
    assert app._nombre_portada_seguro("a/b.png.jpg") == "b.png.jpg"


def test_token_reset_formato_aleatorio():
    app = _cargar_app()
    tokens = {app._token_reset("x@y.z") for _ in range(50)}
    assert len(tokens) == 50, "los tokens de reset no deben repetirse"
    assert all(len(t) == 16 for t in tokens)


def test_clave_prefs_no_inyectable():
    app = _cargar_app()
    a = app._clave_prefs("elena@demo.es")
    b = app._clave_prefs('elena@demo.es\r\nSET otro 1')
    assert a != b and a.startswith("prefs:") and b.startswith("prefs:")
