"""Utilidades compartidas por las pruebas V3 (HPA, eliminacion de pod, idempotencia).

Solo biblioteca estandar + los binarios kubectl y aws del PATH, con las credenciales
que ya tenga el entorno (secretos del workflow o sesion del Learner Lab).
"""
import csv
import datetime
import json
import subprocess
import urllib.error
import urllib.request
from pathlib import Path


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="milliseconds")


def run(cmd, check=True):
    r = subprocess.run(cmd, text=True, capture_output=True)
    if check and r.returncode:
        raise RuntimeError(f"{' '.join(cmd[:4])}...: {r.stderr.strip()}")
    return r


def kubectl_json(namespace, *args):
    r = run(["kubectl", "-n", namespace, *args, "-o", "json"])
    return json.loads(r.stdout) if r.stdout.strip() else {}


def aws_json(region, service, op, **kw):
    cmd = ["aws", "--region", region, service, op, "--output", "json"]
    if kw:
        cmd += ["--cli-input-json", json.dumps(kw)]
    r = run(cmd)
    return json.loads(r.stdout) if r.stdout.strip() else {}


def http(url, method="GET", body=None, timeout=12):
    """Devuelve (codigo HTTP, cuerpo decodificado o texto). Codigo 0 = error de red/timeout."""
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, method=method, data=data, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
            return resp.status, _decode(raw)
    except urllib.error.HTTPError as e:
        return e.code, _decode(e.read())
    except Exception as e:  # timeout, conexion rechazada, DNS
        return 0, type(e).__name__


def _decode(raw):
    try:
        return json.loads(raw)
    except Exception:
        return raw.decode(errors="replace")[:200]


def pod_ready(pod):
    return any(c["type"] == "Ready" and c["status"] == "True" for c in pod.get("status", {}).get("conditions", []))


def resumen_pods(pods):
    return [{
        "name": p["metadata"]["name"],
        "uid": p["metadata"]["uid"],
        "node": p["spec"].get("nodeName"),
        "phase": p["status"].get("phase"),
        "ready": pod_ready(p),
        "terminating": bool(p["metadata"].get("deletionTimestamp")),
        "created": p["metadata"].get("creationTimestamp"),
    } for p in pods]


def guardar(out_dir, nombre, datos):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    (out / f"{nombre}.json").write_text(json.dumps(datos, indent=2, ensure_ascii=False), encoding="utf-8")
    return out / f"{nombre}.json"


def guardar_csv(out_dir, nombre, filas):
    if not filas:
        return None
    out = Path(out_dir) / f"{nombre}.csv"
    with out.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(filas[0].keys()))
        w.writeheader()
        w.writerows(filas)
    return out
