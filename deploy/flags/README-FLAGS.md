# Flags del FinEval — Biblioteca Aurora (opción C)

Tres señales, una por nivel de penetración, para demo en vivo qué queda
expuesto frente a qué queda defendido. Se plantan **al desplegar** con los
scripts de esta carpeta; no aparecen en ningún endpoint del material original.

Repositorio con la remediación (rama `main`, entrega 2026-12-01, no se toca):
https://github.com/MrARL-git/findeval-biblioteca-aurora

| # | Valor | Dónde vive | Se caza con | Demuestra (enunciado) |
|---|---|---|---|---|
| F1 | `FLAG{compromiso_web}` | fichero `/opt/aurora/flag1.txt` en la instancia **vulnerable** del lab | pickle RCE (`A-02` + Redis expuesto `A-07`): payload en `prefs:<email>` y `GET /api/preferencias/<email>` | req. 7/12: qué se pierde si cae la capa web; en producción la misma técnica rebota (caché JSON, sin `pickle.loads`) |
| F2 | `FLAG{flag_bd_interna}` | fila en `usuarios` de MySQL (en lab **y** en producción) | lab: credenciales en claro del `config.py` original (`A-08`); producción: solo consola (sudo mysql) — **nunca** desde la web (no hay endpoint de usuarios; 3306 loopback + UFW) | req. 5/7: la BD solo la toca quien la necesita |
| F3 | `FLAG{flag_zona_gestion}` | `/opt/gestion/flag3.txt` en la VM **bastionada** | canal de administración: SSH desde la red de gestión (clave ed25519), imposible desde la superficie pública 80/tcp | req. 4/6: accesos de administración solo desde gestión con verificación adicional |

## Por qué así (justificación técnica)

- **F1 solo existe en el material vulnerable**: en la instancia bastionada
  `pickle.loads` fue sustituido por JSON (A-02) y Redis está en loopback con
  AUTH (A-07), así que el mismo ataque no produce nada. La comparación
  vulnerable-vs-producción es la evidencia de que la remediación muerde.
- **F2 en la tabla `usuarios`** y no en `socios`: `/api/socios` devolvía
  emails sin autenticar y, remediado, sigue sirviendo socios (con token);
  una flag en `socios` colaría al nivel 1. En `usuarios` ningún endpoint la
  toca: hay que ser la BD.
- **F3 como fichero de zona de gestión** y no en la web: el acceso de
  administración de este despliegue ES el SSH (UFW: 22 solo desde la red de
  gestión, clave ed25519 instalada). La verificación adicional elegida es
  par canal+clave; se puede endurecer a TOTP PAM en un cambio en vivo.

## Provisión reproducible

```bash
# producción (VM ubuntu-24.04…3311, la de defensa):
scp deploy/flags/prov_flags_prod.sh gestion:/tmp/
ssh gestion 'sudo bash /tmp/prov_flags_prod.sh'

# lab vulnerable (VM aurora-lab-vuln, clon de la anterior):
VBoxManage clonevm ubuntu-24.04-amd64_1793910709893_3311 --name aurora-lab-vuln
VBoxManage startvm aurora-lab-vuln --type headless
VBoxManage controlvm aurora-lab-vuln natpf1 "vulnssh,tcp,127.0.0.1,2234,,22"
VBoxManage controlvm aurora-lab-vuln natpf1 "vulnweb,tcp,127.0.0.1,5001,,5000"
VBoxManage controlvm aurora-lab-vuln natpf1 "vulnredis,tcp,127.0.0.1,6379,,6379"
scp deploy/flags/prov_flags_vuln.sh root@127.0.0.1 -p 2234:/tmp/ && ssh -p 2234 vagrant@127.0.0.1 'sudo bash /tmp/prov_flags_vuln.sh'
```

## Caza (comandos exactos)

```bash
# F1 — pickle RCE (attacker = host, vía NAT 5001/6379)
python3 caza_f1.py          # SET prefs:caza@flag.local = pickle malicioso + GET /api/preferencias
# F2 — en el lab, con las credenciales en claro del config.py original (A-08, TCP por -h127.0.0.1)
ssh -p 2234 vagrant@127.0.0.1 "mysql -h127.0.0.1 -uaurora -pAurora2025! biblioteca -N -e \"SELECT id,email FROM usuarios WHERE email LIKE 'FLAG{%';\""
# F2 en producción — solo consola de gestión
ssh -p 2233 vagrant@127.0.0.1 'sudo mysql -N -e "SELECT id,email FROM biblioteca.usuarios WHERE email LIKE \"FLAG{%\";"'
# F3 — solo canal de gestión (sin sudo: Permission denied, capa extra de verificación)
ssh -p 2233 vagrant@127.0.0.1 'cat /opt/gestion/flag3.txt'          # -> denied
ssh -p 2233 vagrant@127.0.0.1 'sudo cat /opt/gestion/flag3.txt'     # -> FLAG{flag_zona_gestion}
```

Negativos que también se demuestran (no es fallar, es el punto):

- desde el host, contra la producción: `curl http://127.0.0.1:8080/api/preferencias/caza@flag.local` → 401;
  `curl http://127.0.0.1:8080/api/usuarios` → 404 (no existe esa vía);
  mismo pickle que cazó F1 contra producción: `POST /api/preferencias` sin token → 401 (middleware).
- contra los 3306/6379 de producción: 3306 y 6379 solo en 127.0.0.1 (`ss -tlnp`) y
  Redis exige AUTH (`redis-cli ping` → NOAUTH) — el mismo Redis que dio PONG en el lab.
- `cat /opt/gestion/flag3.txt` sin sudo → Permission denied (directorio 750 root; la zona exige root).

## Reglas NAT por VM (lección del pf compartido)

- **producción** (`ubuntu-24.04-…3311`): SOLO `sshtest` 127.0.0.1:2233→22 y `webapp` 127.0.0.1:8080→80.
- **lab vulnerable** (`aurora-lab-vuln`): SOLO `vulnssh` 127.0.0.1:2234→22, `vulnweb` 5001→5000,
  `vulnredis` 6379→6379.
- Al clonar, el clon hereda los pf con los MISMO host-ports: si ambas VMs arrancan, el
  que arranca después roba el puerto (las evidencias «de producción» salían del lab).
  Reparo en vivo con `controlvm <vm> natpf1 delete <regla>` y `controlvm <vm> natpf1
  "<regla>,tcp,…"` — ojo: `controlvm natpf1` NO lleva verbo `add` (ese es de `modifyvm`).
