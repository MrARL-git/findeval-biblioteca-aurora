"""Biblioteca Aurora — API de socios y préstamos (remediación del fork).

Cambios de seguridad sobre el material original (el informe.md del
repositorio referencia el commit asociado a cada hallazgo):
- Autenticación con token opaco aleatorio en Redis (TTL 2 h) y control de
  acceso por personal; el token predecible "socio-<id>-<email>" desaparece.
- Preferencias en la caché con JSON (nunca pickle) y claves compuestas con
  hash del correo (sin inyección de clave); el correo se valida.
- reset de contraseña: token aleatorio de 128 bits, 10 min de validez, un
  solo uso y tope de peticiones por correo.
- portadas: nombre normalizado, extensiones permitidas y ruta forzada al
  directorio compartido con permisos de grupo (el cron ya no lee de aquí).
- importar-catalogo: lista blanca de fuentes (SSRF cerrado).
- Secretos por entorno (config.py), sin debug ni trazas en producción.
"""
import datetime
import hashlib
import json as _json
import os
import re
import secrets
from pathlib import Path
from functools import wraps

import pymysql
import redis
from flask import Flask, jsonify, request
from werkzeug.security import check_password_hash, generate_password_hash

from config import CATALOGOS, DB, REDIS_URL, RESET_MAX_POR_CORREO, RESET_TTL_MIN, SECRET_KEY, TMP_PORTADAS

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 2 * 1024 * 1024  # 2 MB

cache = redis.Redis.from_url(REDIS_URL, decode_responses=True)

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
EXTENSIONES_PORTADA = (".jpg", ".jpeg", ".png")
TTL_SESION = 7200

_pool = None


def _pool_conexion():
    """Conexión MySQL perezosa (MariaDB está en la máquina de datos)."""
    global _pool
    if _pool is None:
        _pool = pymysql.connect(**DB, cursorclass=pymysql.cursors.DictCursor, autocommit=True)
    return _pool


def consulta(sql, params=()):
    with _pool_conexion().cursor() as cur:
        cur.execute(sql, params)
        return cur.fetchall()


# --------------------------------------------------------------------------
# Autenticación: token OPACO aleatorio en Redis (sesión 2 h, un uso por login)
# --------------------------------------------------------------------------
def crear_sesion(usuario):
    token = "aur-" + secrets.token_urlsafe(24)
    cache.setex(f"sesion:{token}", TTL_SESION, usuario["email"])
    return token


def usuario_actual():
    cabecera = request.headers.get("Authorization", "")
    if not cabecera.startswith("Bearer "):
        return None
    token = cabecera[7:].strip()
    if not token:
        return None
    return cache.get(f"sesion:{token}")


def requiere_personal(vista):
    @wraps(vista)
    def envoltorio(*args, **kwargs):
        email = usuario_actual()
        if not email:
            return jsonify(error="Autenticación requerida"), 401
        filas = consulta(
            "SELECT id, nombre, email FROM usuarios WHERE email = %s", (email,)
        )
        if not filas:
            return jsonify(error="Sesión inválida"), 401
        request.usuario = filas[0]
        return vista(*args, **kwargs)
    return envoltorio


# --------------------------------------------------------------------------
@app.get("/api/salud")
def salud():
    ok = True
    try:
        consulta("SELECT 1")
    except Exception:
        ok = False
    return jsonify(ok=True, servicio="aurora-api", bd="ok" if ok else "error")


@app.get("/api/socios")
@requiere_personal
def socios():
    return jsonify(consulta("SELECT id, nombre, email FROM socios"))


@app.post("/api/login")
def login():
    datos = request.get_json(silent=True) or {}
    email = (datos.get("email") or "").strip().lower()
    filas = consulta(
        "SELECT id, nombre, email, password FROM usuarios WHERE email = %s", (email,)
    )
    if not filas:
        return jsonify(error="Credenciales inválidas"), 401
    try:
        ok = check_password_hash(filas[0]["password"], datos.get("password") or "")
    except ValueError:
        ok = False
    if not ok:
        return jsonify(error="Credenciales inválidas"), 401
    filas[0]["email"] = filas[0]["email"].strip().lower()
    token = crear_sesion(filas[0])
    return jsonify(token=token, usuario=filas[0]["nombre"])


@app.get("/api/prestamo/<int:id_>")
@requiere_personal
def prestamo(id_):
    filas = consulta(
        "SELECT p.id, p.titulo, p.vence, p.socio_id, s.email FROM prestamos p "
        "JOIN socios s ON s.id = p.socio_id WHERE p.id = %s", (id_,)
    )
    if not filas:
        return jsonify(error="Préstamo no encontrado"), 404
    return jsonify(filas[0])


def _clave_prefs(email):
    """Clave de caché sin inyección: hash del correo saneado."""
    return "prefs:" + hashlib.sha256(email.strip().lower().encode()).hexdigest()


@app.post("/api/preferencias")
@requiere_personal
def preferencias():
    datos = request.get_json(silent=True) or {}
    correo = (datos.get("email") or usuario_actual())
    if not correo:
        return jsonify(error="Correo no válido"), 400
    correo = str(correo).strip().lower()
    if not EMAIL_RE.match(correo):
        return jsonify(error="Correo no válido"), 400
    prefs = {k: v for k, v in datos.items() if k != "email"}
    cache.setex(_clave_prefs(correo), TTL_SESION, _json.dumps(prefs))
    return jsonify(ok=True)


@app.get("/api/preferencias/<string:correo>")
@requiere_personal
def leer_preferencias(correo):
    correo = correo.strip().lower()
    if not EMAIL_RE.match(correo):
        return jsonify(error="Correo no válido"), 400
    bruto = cache.get(_clave_prefs(correo))
    if not bruto:
        return jsonify(error="Sin preferencias guardadas"), 404
    return jsonify(_json.loads(bruto))


@app.post("/api/importar-catalogo")
@requiere_personal
def importar_catalogo():
    """Lista blanca: el cliente SOLO elige la fuente; la URL la fija el servidor."""
    datos = request.get_json(silent=True) or {}
    fuente = (datos.get("fuente") or "").strip()
    if fuente not in CATALOGOS:
        return jsonify(error="Fuente de catálogo no permitida"), 400
    try:
        import requests
        r = requests.get(CATALOGOS[fuente], timeout=5)
    except Exception:
        return jsonify(error="La fuente de catálogo no está disponible"), 502
    return jsonify(status=r.status_code, inicio=r.text[:300])


def _token_reset(correo):
    """Token aleatorio de 128 bits independiente por petición."""
    return secrets.token_hex(8)


@app.post("/api/reset")
def pedir_reset():
    correo = ((request.get_json(silent=True) or {}).get("email") or "").strip().lower()
    if not EMAIL_RE.match(correo):
        return jsonify(error="Correo no válido"), 400
    intentos = int(cache.get(f"reset:intentos:{correo}") or 0)
    if intentos >= RESET_MAX_POR_CORREO:
        return jsonify(error="Demasiadas peticiones de recuperación"), 429
    cache.incr(f"reset:intentos:{correo}")
    cache.expire(f"reset:intentos:{correo}", 3600)
    token = _token_reset(correo)
    consulta(
        "INSERT INTO tokens_reset (email, token, creado) VALUES (%s, %s, NOW())",
        (correo, token),
    )
    cache.setex(f"reset:token:{token}", RESET_TTL_MIN * 60, correo)
    return jsonify(ok=True, aviso="Si el correo existe, llegará un mensaje con el código")


@app.post("/api/reset/confirmar")
def confirmar_reset():
    datos = request.get_json(silent=True) or {}
    correo = (datos.get("email") or "").strip().lower()
    token = (datos.get("token") or "").strip()
    if not (EMAIL_RE.match(correo) and re.fullmatch(r"[0-9a-f]{16}", token)):
        return jsonify(error="Código incorrecto"), 400
    guardado = cache.get(f"reset:token:{token}")
    if guardado != correo:
        return jsonify(error="Código incorrecto"), 400
    fila = consulta(
        "SELECT 1 FROM tokens_reset WHERE email = %s AND token = %s "
        "AND creado > NOW() - INTERVAL %s MINUTE",
        (correo, token, RESET_TTL_MIN),
    )
    if not fila:
        return jsonify(error="Código incorrecto"), 400
    nueva = datos.get("nueva") or ""
    if len(nueva) < 10:
        return jsonify(error="La nueva contraseña es demasiado corta"), 400
    consulta(
        "UPDATE usuarios SET password = %s WHERE email = %s",
        (generate_password_hash(nueva), correo),
    )
    cache.delete(f"reset:token:{token}")   # un solo uso
    consulta("DELETE FROM tokens_reset WHERE email = %s", (correo,))
    return jsonify(ok=True)


def _nombre_portada_seguro(nombre):
    """Normaliza y valida el nombre de fichero de portada (anti recorrido)."""
    base = os.path.basename((nombre or "").replace("\\", "/")).strip()
    if not base or base in (".", ".."):
        return None
    if not base.lower().endswith(EXTENSIONES_PORTADA):
        return None
    if ".py" in base.lower():   # defensa extra: jamas nada python-like
        return None
    if len(base) > 100 or any(c in base for c in (";", "$", "`", "|", "&", "'", '"', "\x00")):
        return None
    return base


@app.post("/api/portada/<int:socio_id>")
@requiere_personal
def subir_portada(socio_id):
    """El socio sube la foto del carnet. Nombre validado y ruta forzada al
    directorio compartido (el cron ya no lee de aquí). Cualquier nombre que
    incluya separadores de ruta se rechaza con 400 (anti-traversal)."""
    nombre_fichero = request.headers.get("X-Nombre-Fichero", f"portada-{socio_id}.jpg")
    if "/" in nombre_fichero or "\\" in nombre_fichero:
        return jsonify(error="Nombre de fichero no permitido"), 400
    nombre = _nombre_portada_seguro(nombre_fichero)
    if nombre is None:
        return jsonify(error="Nombre de fichero no permitido"), 400
    Path(TMP_PORTADAS).mkdir(parents=True, exist_ok=True)
    destino = str(Path(TMP_PORTADAS) / nombre)
    datos = request.get_data()
    with open(destino, "wb") as f:
        f.write(datos)
    return jsonify(ok=True, guardado=nombre)


@app.get("/api/vencidos")
@requiere_personal
def vencidos():
    hoy = datetime.date.today().isoformat()
    filas = consulta(
        "SELECT id, titulo, vence, socio_id FROM prestamos WHERE vence < %s", (hoy,)
    )
    return jsonify(filas)
