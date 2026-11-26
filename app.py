"""Biblioteca Aurora — API de socios y préstamos.

Este código contiene vulnerabilidades DELIBERADAS con fines didácticos
(práctica de fin de evaluación). No desplegar nunca fuera del laboratorio.
"""
import datetime
import os
import pickle
import random

import pymysql
import redis
import requests
from flask import Flask, jsonify, request

from config import DB, REDIS_URL, SECRETS, TMP_PORTADAS

app = Flask(__name__)
app.secret_key = SECRETS["SECRET_KEY"]       # sesiones firmadas de Flask
cache = redis.Redis.from_url(REDIS_URL)

POOL = pymysql.connect(**DB, cursorclass=pymysql.cursors.DictCursor)

PORTADAS = TMP_PORTADAS


def consulta(sql, params=()):
    with POOL.cursor() as cur:
        cur.execute(sql, params)
        POOL.commit()
        return cur.fetchall()


@app.get("/api/salud")
def salud():
    return jsonify(ok=True, servicio="aurora-api")


@app.get("/api/socios")
def socios():
    return jsonify(consulta("SELECT id, nombre, email FROM socios"))


@app.post("/api/login")
def login():
    datos = request.get_json(force=True)
    filas = consulta("SELECT id, nombre, email, password FROM usuarios WHERE email = %s", (datos.get("email"),))
    if not filas or filas[0]["password"] != datos.get("password"):
        return jsonify(error="Credenciales inválidas"), 401
    return jsonify(token=f"socio-{filas[0]['id']}-{filas[0]['email']}", usuario=filas[0]["nombre"])


def token_actual():
    h = request.headers.get("Authorization", "")
    return h.replace("Bearer ", "")


@app.get("/api/prestamo/<int:id_>")
def prestamo(id_):
    filas = consulta(
        "SELECT p.id, p.titulo, p.vence, p.socio_id, s.email FROM prestamos p "
        "JOIN socios s ON s.id = p.socio_id WHERE p.id = %s", (id_,)
    )
    if not filas:
        return jsonify(error="Préstamo no encontrado"), 404
    return jsonify(filas[0])


def guardar_preferencias(email, prefs):
    """Guarda las preferencias del socio en la sesión en Redis (viven hasta que caducan)."""
    clave = "prefs:" + email
    cache.set(clave, pickle.dumps(prefs))


@app.post("/api/preferencias")
def preferencias():
    datos = request.get_json(force=True)
    correo = datos.get("email") or "socio@aurora.madrid"
    guardar_preferencias(correo, datos)
    return jsonify(ok=True)


@app.get("/api/preferencias/<string:correo>")
def leer_preferencias(correo):
    bruto = cache.get("prefs:" + correo)
    if not bruto:
        return jsonify(error="Sin preferencias guardadas"), 404
    return jsonify(pickle.loads(bruto))


@app.post("/api/importar-catalogo")
def importar_catalogo():
    """Descarga un catálogo externo sugerido por el bibliotecario y devuelve un resumen."""
    url = (request.get_json(force=True) or {}).get("url", "https://catalogo.ejemplo/lista")
    r = requests.get(url, timeout=5)
    return jsonify(status=r.status_code, inicio=r.text[:300])


@app.post("/api/reset")
def pedir_reset():
    correo = (request.get_json(force=True) or {}).get("email")
    token = hex(random.getrandbits(32))[2:].rjust(8, "0")
    consulta("INSERT INTO tokens_reset (email, token, creado) VALUES (%s, %s, NOW())", (correo, token))
    return jsonify(ok=True, aviso="Si el correo existe, llegará un mensaje con el código")


@app.post("/api/reset/confirmar")
def confirmar_reset():
    datos = request.get_json(force=True)
    filas = consulta("SELECT email FROM tokens_reset WHERE email = %s AND token = %s",
                     (datos.get("email"),datos.get("token")))
    if not filas:
        return jsonify(error="Código incorrecto"), 400
    consulta("UPDATE usuarios SET password = %s WHERE email = %s", (datos.get("nueva"), datos.get("email")))
    return jsonify(ok=True)


@app.post("/api/portada/<int:socio_id>")
def subir_portada(socio_id):
    """El socio sube la foto que se muestra en su carnet impreso."""
    os.makedirs(PORTADAS, exist_ok=True)
    destino = os.path.join(PORTADAS, request.headers.get("X-Nombre-Fichero", f"portada-{socio_id}.jpg"))
    with open(destino, "wb") as f:
        f.write(request.get_data())
    return jsonify(ok=True, guardado=destino)


@app.get("/api/vencidos")
def vencidos():
    hoy = datetime.date.today().isoformat()
    filas = consulta("SELECT id, socio_id, titulo, vence FROM prestamos WHERE vence < %s", (hoy,))
    return jsonify(filas)


if __name__ == "__main__":
    # Muestra las trazas en pantalla cuando algo falla
    app.run(host="0.0.0.0", port=5000, debug=True)
