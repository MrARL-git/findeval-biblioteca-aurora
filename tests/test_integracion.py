"""Tests de integración contra la API real (se omiten si no está levantada).

La API completa necesita Redis y MariaDB; estos tests van contra la
instancia desplegada (API_BASE, por defecto http://127.0.0.1:5000) y
comprueban los flujos de autenticación y la protección de los endpoints.
"""
import os

import pytest
import requests

BASE = os.environ.get("API_BASE", "http://127.0.0.1:5000")


def _api_viva(base):
    try:
        return requests.get(f"{base}/api/salud", timeout=3).ok
    except requests.RequestException:
        return False


def _limpia_contador_reset():
    """Si el entorno da AURORA_REDIS_URL, reinicia el top de peticiones
    para que el test de límite pueda exigir sus 3 + 1 limpios."""
    url = os.environ.get("AURORA_REDIS_URL")
    if not url:
        return
    try:
        import redis

        redis.Redis.from_url(url, decode_responses=True).delete(
            "reset:intentos:auxiliar@aurora.madrid"
        )
    except Exception:
        pass


_limpa_contador_reset = _limpia_contador_reset
_limpa_contador_reset()

pytestmark = pytest.mark.skipif(not _api_viva(BASE), reason="API no disponible en " + BASE)

PASS_ADMIN = os.environ.get("AURORA_TEST_PASS", "Biblio2025!")


@pytest.fixture(scope="module")
def token():
    r = requests.post(
        f"{BASE}/api/login",
        json={"email": "bibliotecaria@aurora.madrid", "password": PASS_ADMIN},
        timeout=5,
    )
    assert r.status_code == 200, r.text
    return r.json()["token"]


def _con(token):
    return {"Authorization": f"Bearer {token}"}


def test_salud(token):
    r = requests.get(f"{BASE}/api/salud", timeout=5)
    assert r.json()["bd"] == "ok"


def test_socios_exige_auth():
    r = requests.get(f"{BASE}/api/socios", timeout=5)
    assert r.status_code == 401


def test_socios_con_token(token):
    r = requests.get(f"{BASE}/api/socios", headers=_con(token), timeout=5)
    assert r.status_code == 200 and len(r.json()) >= 1


def test_preferencias_ida_y_vuelta(token):
    r = requests.post(
        f"{BASE}/api/preferencias",
        headers=_con(token),
        json={"email": "elena@demo.es", "tema": "oscuro", "letras": "grandes"},
        timeout=5,
    )
    assert r.status_code == 200
    r2 = requests.get(
        f"{BASE}/api/preferencias/elena@demo.es", headers=_con(token), timeout=5
    )
    assert r2.status_code == 200 and r2.json()["tema"] == "oscuro"


def test_importar_catalogo_rechaza_fuente_desconocida(token):
    r = requests.post(
        f"{BASE}/api/importar-catalogo",
        headers=_con(token),
        json={"fuente": "http://10.0.2.3:3306/"},
        timeout=5,
    )
    assert r.status_code == 400


def test_portada_rechaza_traversal(token):
    r = requests.post(
        f"{BASE}/api/portada/1",
        headers={**_con(token), "X-Nombre-Fichero": "../../../etc/passwd.jpg"},
        data=b"JPG",
        timeout=5,
    )
    assert r.status_code == 400


def test_portada_acepta_imagen(token):
    r = requests.post(
        f"{BASE}/api/portada/1",
        headers={**_con(token), "X-Nombre-Fichero": "carnet-1.jpg"},
        data=b"\xff\xd8\xff\xe0 JPG",
        timeout=5,
    )
    assert r.status_code == 200 and r.json()["guardado"] == "carnet-1.jpg"


def test_reset_pide_codigo_y_limita(token):
    for _ in range(3):
        r = requests.post(
            f"{BASE}/api/reset", json={"email": "auxiliar@aurora.madrid"}, timeout=5
        )
        assert r.status_code == 200
    r4 = requests.post(
        f"{BASE}/api/reset", json={"email": "auxiliar@aurora.madrid"}, timeout=5
    )
    assert r4.status_code == 429


def test_login_rechaza_mal_password(token):
    r = requests.post(
        f"{BASE}/api/login",
        json={"email": "bibliotecaria@aurora.madrid", "password": "malo"},
        timeout=5,
    )
    assert r.status_code == 401
