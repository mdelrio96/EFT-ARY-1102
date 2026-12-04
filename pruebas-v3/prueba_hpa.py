#!/usr/bin/env python3
"""Prueba V3 de HPA en tres fases fechadas: antes, durante y despues de la carga.

Genera carga HTTP sobre GET /api/products por API Gateway (el mismo camino del
usuario) y registra cada 15 s: CPU que informa el HPA, replicas deseadas/actuales/
disponibles, pods y su nodo, numero de nodos, CPU medida por pod (kubectl top) y
codigos HTTP por fase. El HPA escala pods; los nodos no escalan solos (sin Cluster
Autoscaler en el lab), por eso tambien se registra el numero de nodos.

Salida en --output-dir: hpa.json (todo), hpa-muestras.csv, hpa-resumen.md.

  python pruebas-v3/prueba_hpa.py --api-url https://<id>.execute-api.us-east-1.amazonaws.com/prod \
      --output-dir evidencias/hpa
"""
import argparse
import collections
import concurrent.futures
import statistics
import sys
import threading
import time

from comun import guardar, guardar_csv, http, kubectl_json, resumen_pods, run, utc

p = argparse.ArgumentParser()
p.add_argument("--api-url", required=True)
p.add_argument("--namespace", default="cleanmarket")
p.add_argument("--deployment", default="get-products")
p.add_argument("--workers", type=int, default=48, help="hilos concurrentes de carga")
p.add_argument("--antes", type=int, default=60, help="segundos de linea base")
p.add_argument("--duracion", type=int, default=300, help="segundos de carga")
p.add_argument("--despues", type=int, default=300, help="segundos maximos de enfriamiento")
p.add_argument("--intervalo", type=int, default=15)
p.add_argument("--output-dir", required=True)
a = p.parse_args()
assert 1 <= a.workers <= 64 and 60 <= a.duracion <= 600 and 60 <= a.despues <= 600

NS, DEP = a.namespace, a.deployment
target = a.api_url.rstrip("/") + "/api/products"
fase = {"actual": "antes"}
lock = threading.Lock()
http_por_fase = collections.defaultdict(collections.Counter)
latencias = collections.defaultdict(list)
stop = threading.Event()
inicio = time.monotonic()


def worker():
    while not stop.is_set():
        t = time.monotonic()
        code, cuerpo = http(target, timeout=12)
        clave = str(code) if code else f"0:{cuerpo}"  # 0 = error de red, con el tipo (p. ej. TimeoutError)
        with lock:
            http_por_fase[fase["actual"]][clave] += 1
            latencias[fase["actual"]].append(time.monotonic() - t)


def top_pods():
    r = run(["kubectl", "-n", NS, "top", "pods", "-l", "app=" + DEP, "--no-headers"], check=False)
    return {l.split()[0]: l.split()[1] for l in r.stdout.splitlines() if l.strip()} if r.returncode == 0 else {}


def muestra():
    h = kubectl_json(NS, "get", "hpa", DEP + "-hpa")
    d = kubectl_json(NS, "get", "deployment", DEP)
    pods = [x for x in kubectl_json(NS, "get", "pods", "-l", "app=" + DEP)["items"] if not x["metadata"].get("deletionTimestamp")]
    nodos = kubectl_json(NS, "get", "nodes")["items"]
    st = h.get("status", {})
    cpu = next((m["resource"]["current"].get("averageUtilization") for m in st.get("currentMetrics", []) or [] if m.get("type") == "Resource"), None)
    with lock:
        codigos = dict(http_por_fase[fase["actual"]])
    fila = {
        "utc": utc(), "t": round(time.monotonic() - inicio, 1), "fase": fase["actual"],
        "cpu_hpa_pct": cpu, "objetivo_pct": h["spec"]["metrics"][0]["resource"]["target"]["averageUtilization"],
        "replicas_actuales": st.get("currentReplicas"), "replicas_deseadas": st.get("desiredReplicas"),
        "disponibles": d.get("status", {}).get("availableReplicas", 0),
        "pods_ready": sum(1 for x in resumen_pods(pods) if x["ready"]), "nodos": len(nodos),
        "http_fase_acumulado": codigos,
    }
    cpu_top = top_pods()
    fila["cpu_top_pods"] = " ".join(f"{k}={v}" for k, v in sorted(cpu_top.items()))
    detalle = {**fila, "pods": resumen_pods(pods), "cpu_top": cpu_top, "nodos_detalle": [n["metadata"]["name"] for n in nodos]}
    print({k: fila[k] for k in ["utc", "fase", "cpu_hpa_pct", "replicas_deseadas", "disponibles", "nodos"]}, flush=True)
    return fila, detalle


h0 = kubectl_json(NS, "get", "hpa", DEP + "-hpa")
d0 = kubectl_json(NS, "get", "deployment", DEP)
minimo = h0["spec"]["minReplicas"]
resultado = {
    "prueba": "HPA en 3 fases", "inicio_utc": utc(), "objetivo": target,
    "parametros": {"namespace": NS, "deployment": DEP, "workers": a.workers, "antes_s": a.antes,
                   "duracion_s": a.duracion, "despues_max_s": a.despues, "intervalo_s": a.intervalo},
    "hpa_spec": h0["spec"],
    "recursos_contenedor": d0["spec"]["template"]["spec"]["containers"][0].get("resources"),
    "muestras": [],
}
filas = []

try:
    # Linea base: si quedaron replicas de una prueba anterior, se espera a volver al minimo.
    limite = time.monotonic() + a.despues
    while kubectl_json(NS, "get", "hpa", DEP + "-hpa").get("status", {}).get("currentReplicas", minimo) > minimo:
        if time.monotonic() > limite:
            sys.exit("El HPA no volvio al minimo antes de empezar; reintentar mas tarde.")
        print("esperando que el HPA vuelva al minimo...", flush=True)
        time.sleep(15)

    for nombre, segundos in [("antes", a.antes), ("durante", a.duracion)]:
        fase["actual"] = nombre
        resultado[f"{nombre}_inicio_utc"] = utc()
        if nombre == "durante":
            pool = concurrent.futures.ThreadPoolExecutor(max_workers=a.workers)
            for _ in range(a.workers):
                pool.submit(worker)
        fin = time.monotonic() + segundos
        while time.monotonic() < fin:
            f, det = muestra()
            filas.append(f)
            resultado["muestras"].append(det)
            time.sleep(a.intervalo)
    stop.set()
    pool.shutdown(wait=True)

    fase["actual"] = "despues"
    resultado["despues_inicio_utc"] = utc()
    fin = time.monotonic() + a.despues
    while time.monotonic() < fin:
        f, det = muestra()
        filas.append(f)
        resultado["muestras"].append(det)
        if f["replicas_deseadas"] == minimo and f["disponibles"] == minimo:
            break
        time.sleep(a.intervalo)
finally:
    stop.set()
    resultado["fin_utc"] = utc()
    maximos = max((f["replicas_deseadas"] or 0 for f in filas), default=0)
    resultado["conclusion"] = {
        "replicas_min": minimo,
        "replicas_max_observadas": maximos,
        "escalo_hacia_arriba": maximos > minimo,
        "volvio_al_minimo": bool(filas) and filas[-1]["fase"] == "despues" and filas[-1]["replicas_deseadas"] == minimo,
        "nodos_inicio_fin": [filas[0]["nodos"], filas[-1]["nodos"]] if filas else None,
        "http_por_fase": {k: dict(v) for k, v in http_por_fase.items()},
        "latencia_ms_por_fase": {k: {"media": round(statistics.mean(v) * 1000, 1), "p95": round(sorted(v)[int(.95 * (len(v) - 1))] * 1000, 1)}
                                 for k, v in latencias.items() if v},
    }
    guardar(a.output_dir, "hpa", resultado)
    guardar_csv(a.output_dir, "hpa-muestras", [{**f, "http_fase_acumulado": f["http_fase_acumulado"]} for f in filas])
    c = resultado["conclusion"]
    with open(f"{a.output_dir}/hpa-resumen.md", "w", encoding="utf-8") as md:
        md.write(f"# Prueba HPA ({DEP})\n\n- Inicio: {resultado['inicio_utc']}\n- Fin: {resultado['fin_utc']}\n")
        md.write(f"- Carga: {a.workers} hilos durante {a.duracion} s sobre {target}\n")
        md.write(f"- HPA: min {minimo}, max {h0['spec']['maxReplicas']}, objetivo {filas[0]['objetivo_pct'] if filas else '?'} % CPU\n")
        md.write(f"- Replicas maximas observadas: {c['replicas_max_observadas']}; volvio al minimo: {c['volvio_al_minimo']}\n")
        md.write(f"- Nodos inicio/fin: {c['nodos_inicio_fin']} (el HPA escala pods, no nodos)\n- HTTP por fase: {c['http_por_fase']}\n\n")
        md.write("| UTC | Fase | CPU HPA % | Deseadas | Disponibles | Nodos |\n|---|---|---|---|---|---|\n")
        for f in filas:
            md.write(f"| {f['utc']} | {f['fase']} | {f['cpu_hpa_pct']} | {f['replicas_deseadas']} | {f['disponibles']} | {f['nodos']} |\n")
    print(resultado["conclusion"], flush=True)

if not resultado["conclusion"]["escalo_hacia_arriba"]:
    sys.exit("No se observo aumento de replicas: subir --workers o --duracion.")
