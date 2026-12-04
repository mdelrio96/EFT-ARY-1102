#!/usr/bin/env python3
"""Prueba V3: eliminacion en vivo de un pod, sin --force y sin tocar el Deployment.

Mientras 4 hilos consultan GET /api/products por API Gateway (cada request con su
hora UTC, fase y codigo HTTP), elimina un pod con un borrado normal:
    kubectl delete pod <pod> -n cleanmarket --wait=false
y registra la linea de tiempo: pod original Terminating -> desaparece, pod de
reemplazo creado -> Ready, Deployment con todas sus replicas disponibles.
Guarda tambien los eventos de Kubernetes del Deployment y de los pods.

Salida en --output-dir: pod.json, pod-requests.csv, pod-resumen.md.

  python pruebas-v3/prueba_pod.py --api-url https://<id>.execute-api.us-east-1.amazonaws.com/prod \
      --output-dir evidencias/pod
"""
import argparse
import collections
import threading
import time

from comun import guardar, guardar_csv, http, kubectl_json, resumen_pods, run, utc

p = argparse.ArgumentParser()
p.add_argument("--api-url", required=True)
p.add_argument("--namespace", default="cleanmarket")
p.add_argument("--deployment", default="get-products")
p.add_argument("--antes", type=int, default=20)
p.add_argument("--despues", type=int, default=30)
p.add_argument("--hilos", type=int, default=4)
p.add_argument("--output-dir", required=True)
a = p.parse_args()

NS, DEP = a.namespace, a.deployment
target = a.api_url.rstrip("/") + "/api/products"
fase = {"actual": "antes"}
requests_log, lock, stop = [], threading.Lock(), threading.Event()


def consultas():
    while not stop.is_set():
        t, f = time.monotonic(), fase["actual"]
        code, cuerpo = http(target, timeout=8)
        with lock:
            requests_log.append({"utc": utc(), "fase": f, "http": code, "error": "" if code else str(cuerpo),
                                 "ms": round((time.monotonic() - t) * 1000)})
        stop.wait(0.2)


def pods():
    return resumen_pods(kubectl_json(NS, "get", "pods", "-l", "app=" + DEP)["items"])


def deployment():
    d = kubectl_json(NS, "get", "deployment", DEP)
    return d["spec"]["replicas"], d.get("status", {}).get("availableReplicas", 0)


deseadas, disponibles = deployment()
assert disponibles >= 2, f"Se requieren al menos 2 replicas disponibles (hay {disponibles})"
pods_antes = pods()
victima = next(x for x in pods_antes if x["ready"] and not x["terminating"])
comando = ["kubectl", "delete", "pod", victima["name"], "-n", NS, "--wait=false"]
resultado = {"prueba": "Eliminacion de pod sin --force", "inicio_utc": utc(), "objetivo": target,
             "deployment": DEP, "replicas_deseadas": deseadas, "pods_antes": pods_antes,
             "victima": victima, "comando": " ".join(comando), "linea_de_tiempo": []}


def hito(texto, **extra):
    resultado["linea_de_tiempo"].append({"utc": utc(), "evento": texto, **extra})
    print(resultado["linea_de_tiempo"][-1], flush=True)


hilos = [threading.Thread(target=consultas, daemon=True) for _ in range(a.hilos)]
for h in hilos:
    h.start()
try:
    time.sleep(a.antes)
    fase["actual"] = "durante"
    hito("kubectl delete pod (sin --force)", pod=victima["name"], uid=victima["uid"], nodo=victima["node"])
    t_borrado = time.monotonic()
    salida = run(comando).stdout.strip()
    hito("respuesta de kubectl", salida=salida)

    visto_terminating = desaparecio = reemplazo_creado = reemplazo_ready = None
    reemplazo = None
    limite = time.monotonic() + 180
    while time.monotonic() < limite:
        actuales = pods()
        v = next((x for x in actuales if x["uid"] == victima["uid"]), None)
        if v and v["terminating"] and not visto_terminating:
            visto_terminating = True
            hito("pod original en Terminating", pod=v["name"])
        if not v and not desaparecio:
            desaparecio = round(time.monotonic() - t_borrado, 1)
            hito("pod original eliminado", segundos=desaparecio)
        nuevos = [x for x in actuales if x["uid"] not in {y["uid"] for y in pods_antes}]
        if nuevos and not reemplazo_creado:
            reemplazo = nuevos[0]
            reemplazo_creado = round(time.monotonic() - t_borrado, 1)
            hito("pod de reemplazo creado por el ReplicaSet", pod=reemplazo["name"], uid=reemplazo["uid"], nodo=reemplazo["node"], segundos=reemplazo_creado)
        if reemplazo and not reemplazo_ready and any(x["uid"] == reemplazo["uid"] and x["ready"] for x in actuales):
            reemplazo_ready = round(time.monotonic() - t_borrado, 1)
            hito("pod de reemplazo Ready", pod=reemplazo["name"], segundos=reemplazo_ready)
        _, disp = deployment()
        if reemplazo_ready and desaparecio and disp >= deseadas:
            hito("Deployment con todas sus replicas disponibles", disponibles=disp, segundos=round(time.monotonic() - t_borrado, 1))
            break
        time.sleep(1)
    else:
        hito("no se completo la recuperacion en 180 s")

    fase["actual"] = "despues"
    time.sleep(a.despues)
finally:
    stop.set()
    for h in hilos:
        h.join(10)

resultado["pods_despues"] = pods()
eventos = kubectl_json(NS, "get", "events", "--sort-by=.lastTimestamp")["items"]
resultado["eventos_k8s"] = [{"hora": e.get("lastTimestamp") or e.get("eventTime"), "objeto": e["involvedObject"]["kind"] + "/" + e["involvedObject"]["name"],
                             "razon": e.get("reason"), "mensaje": e.get("message")}
                            for e in eventos if DEP in e["involvedObject"]["name"]][-40:]
por_fase = collections.defaultdict(collections.Counter)
for r in requests_log:
    por_fase[r["fase"]][str(r["http"])] += 1
resultado["http_por_fase"] = {k: dict(v) for k, v in por_fase.items()}
resultado["recuperacion_segundos"] = reemplazo_ready
resultado["fin_utc"] = utc()
resultado["exito"] = bool(reemplazo_ready and desaparecio)

guardar(a.output_dir, "pod", resultado)
guardar_csv(a.output_dir, "pod-requests", requests_log)
with open(f"{a.output_dir}/pod-resumen.md", "w", encoding="utf-8") as md:
    md.write(f"# Eliminacion de pod ({DEP})\n\n- Comando: `{resultado['comando']}` (sin --force, Deployment intacto)\n")
    md.write(f"- Pod eliminado: {victima['name']} (UID {victima['uid']}, nodo {victima['node']})\n")
    md.write(f"- Recuperacion (reemplazo Ready): {reemplazo_ready} s\n- HTTP por fase: {resultado['http_por_fase']}\n\n")
    md.write("| UTC | Evento |\n|---|---|\n")
    for h in resultado["linea_de_tiempo"]:
        md.write(f"| {h['utc']} | {h['evento']} |\n")
print({k: resultado[k] for k in ["exito", "recuperacion_segundos", "http_por_fase"]}, flush=True)
if not resultado["exito"]:
    raise SystemExit("La recuperacion no se completo")
