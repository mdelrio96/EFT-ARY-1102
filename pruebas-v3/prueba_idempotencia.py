#!/usr/bin/env python3
"""Prueba V3 de idempotencia: reenviar a SQS el MISMO evento de una orden ya procesada.

1. Crea una compra por API Gateway (carrito -> POST /api/orders -> 202 pendiente) y
   espera GET /api/orders/{orderId} = procesado.
2. Recupera de CloudWatch Logs el evento ORIGINAL que publico crear-orden
   (linea "orden-encolada" con el messageBody exacto enviado a SQS).
3. Consulta RDS antes (consulta SQL y resultado completos) y el estado de la cola y la DLQ.
4. Reenvia ese mismo cuerpo a SQS y anota el nuevo messageId.
5. Busca en los logs de procesar-orden la linea con ese messageId ("duplicada-ignorada").
6. Consulta RDS despues: debe seguir habiendo UNA fila, con los mismos datos.

Salida en --output-dir: idempotencia.json, idempotencia-evento-original.json,
idempotencia-resumen.md.

  python pruebas-v3/prueba_idempotencia.py --api-url https://... --queue-url https://sqs... \
      --dlq-url https://sqs... --output-dir evidencias/idempotencia
"""
import argparse
import datetime
import json
import time
import uuid
from pathlib import Path

from comun import aws_json, guardar, http, run, utc

p = argparse.ArgumentParser()
p.add_argument("--api-url", required=True)
p.add_argument("--queue-url", required=True)
p.add_argument("--dlq-url", required=True)
p.add_argument("--creator-function", default="cleanmarket-crear-orden")
p.add_argument("--processor-function", default="cleanmarket-procesar-orden")
p.add_argument("--namespace", default="cleanmarket")
p.add_argument("--region", default="us-east-1")
p.add_argument("--output-dir", required=True)
a = p.parse_args()

API = a.api_url.rstrip("/")
SQL = "SELECT id, order_id, user_id, total, estado, created_at, processed_at FROM ordenes WHERE order_id = ?"
resultado = {"prueba": "Idempotencia por orderId en SQS", "inicio_utc": utc(), "consulta_sql": SQL, "pasos": []}


def paso(texto, **extra):
    resultado["pasos"].append({"utc": utc(), "paso": texto, **extra})
    print(resultado["pasos"][-1], flush=True)


def filas_rds(order_id):
    # Consulta desde un pod de get-products: ya tiene mysql2 y las credenciales del usuario de app.
    js = ("(async()=>{const c=await require('mysql2/promise').createConnection({host:process.env.DB_HOST,user:process.env.DB_USER,"
          "password:process.env.DB_PASS,database:process.env.DB_NAME,dateStrings:true});"
          f"const [r]=await c.execute({json.dumps(SQL)},[{json.dumps(order_id)}]);console.log(JSON.stringify(r));await c.end()}})()"
          ".catch(e=>{console.error(e.message);process.exit(1)})")
    r = run(["kubectl", "-n", a.namespace, "exec", "deployment/get-products", "--", "node", "-e", js])
    return json.loads(r.stdout)


def colas():
    attrs = ["ApproximateNumberOfMessages", "ApproximateNumberOfMessagesNotVisible"]
    return {n: aws_json(a.region, "sqs", "get-queue-attributes", QueueUrl=u, AttributeNames=attrs)["Attributes"]
            for n, u in [("cola", a.queue_url), ("dlq", a.dlq_url)]}


def buscar_log(funcion, patron, intentos=30):
    for _ in range(intentos):
        ev = aws_json(a.region, "logs", "filter-log-events", logGroupName="/aws/lambda/" + funcion,
                      filterPattern=patron, startTime=int((time.time() - 3600) * 1000)).get("events", [])
        if ev:
            return ev
        time.sleep(3)
    return []


# --- 1. Orden original ---
usuario = "idem-" + uuid.uuid4().hex[:10]
code, productos = http(API + "/api/products")
if code != 200 or not isinstance(productos, list) or not productos:
    raise SystemExit(f"GET /api/products no devolvio productos (HTTP {code}: {productos})")
prod = productos[0]
code, _ = http(API + "/api/cart", "POST", {"userId": usuario, "productId": str(prod["id"]), "nombre": prod["nombre"], "precio": float(prod["precio"]), "cantidad": 1})
assert code == 200, f"POST /api/cart devolvio {code}"
code, orden = http(API + "/api/orders", "POST", {"userId": usuario})
assert code == 202, f"POST /api/orders devolvio {code}: {orden}"
order_id = orden["orderId"]
paso("POST /api/orders", http=code, orderId=order_id, estado=orden["estado"])
for _ in range(45):
    _, st = http(f"{API}/api/orders/{order_id}?userId={usuario}")
    if isinstance(st, dict) and st.get("estado") == "procesado":
        break
    time.sleep(2)
else:
    raise SystemExit("La orden original no quedo procesada")
paso("GET /api/orders/{orderId}", estado=st["estado"], processedAt=st.get("processedAt"))

# --- 2. Evento original desde CloudWatch ---
lineas = buscar_log(a.creator_function, f'"orden-encolada" "{order_id}"')
assert lineas, "No se encontro el evento original en los logs de crear-orden"
registro = json.loads(lineas[0]["message"][lineas[0]["message"].index("{"):])
cuerpo_original = registro["messageBody"]
out = Path(a.output_dir)
out.mkdir(parents=True, exist_ok=True)
(out / "idempotencia-evento-original.json").write_text(json.dumps(json.loads(cuerpo_original), indent=2, ensure_ascii=False), encoding="utf-8")
paso("evento original recuperado de CloudWatch", messageIdOriginal=registro["messageId"])

# --- 3. Estado antes ---
antes = filas_rds(order_id)
assert len(antes) == 1, f"Se esperaba 1 fila antes, hay {len(antes)}"
resultado["rds_antes"], resultado["colas_antes"] = antes, colas()
paso("RDS antes", filas=len(antes))

# --- 4. Reenvio del mismo evento ---
enviado = aws_json(a.region, "sqs", "send-message", QueueUrl=a.queue_url, MessageBody=cuerpo_original)
mid = enviado["MessageId"]
paso("reenvio a SQS del mismo cuerpo", messageId=mid, mismo_orderId=json.loads(cuerpo_original)["orderId"] == order_id)

# --- 5. Procesamiento del duplicado ---
t_reenvio_ms = int(time.time() * 1000) - 5000
logs = buscar_log(a.processor_function, f'"{mid}"')


def iso(ms):
    return datetime.datetime.fromtimestamp(ms / 1000, datetime.timezone.utc).isoformat(timespec="milliseconds")


resultado["logs_procesar_orden"] = [{"utc": iso(e["timestamp"]), "mensaje": e["message"].strip()} for e in logs]
paso("logs de procesar-orden para el messageId reenviado", lineas=len(logs))
# Errores o timeouts de procesar-orden desde el reenvio (no deberia haber).
errores = aws_json(a.region, "logs", "filter-log-events", logGroupName="/aws/lambda/" + a.processor_function,
                   filterPattern='?ERROR ?"Task timed out" ?"Runtime.ExitError"', startTime=t_reenvio_ms).get("events", [])
resultado["errores_procesar_orden"] = [{"utc": iso(e["timestamp"]), "mensaje": e["message"].strip()[:500]} for e in errores]
paso("errores de procesar-orden desde el reenvio", cantidad=len(errores))

# --- 6. Estado despues ---
time.sleep(5)
despues = filas_rds(order_id)
resultado["rds_despues"], resultado["colas_despues"] = despues, colas()
resultado["exito"] = (len(despues) == 1 and despues[0] == antes[0] and bool(logs) and not errores
                      and any("duplicada-ignorada" in l["mensaje"] for l in resultado["logs_procesar_orden"])
                      and resultado["colas_despues"]["dlq"]["ApproximateNumberOfMessages"] == resultado["colas_antes"]["dlq"]["ApproximateNumberOfMessages"])
paso("RDS despues", filas=len(despues), identica=despues[0] == antes[0] if despues else False)
resultado["orderId"], resultado["fin_utc"] = order_id, utc()

guardar(a.output_dir, "idempotencia", resultado)
with open(out / "idempotencia-resumen.md", "w", encoding="utf-8") as md:
    md.write(f"# Idempotencia por orderId ({order_id})\n\n- Consulta: `{SQL}`\n")
    md.write(f"- Filas antes: {len(antes)} | despues: {len(despues)} | fila identica: {despues == antes}\n")
    md.write(f"- messageId original: {registro['messageId']} | reenviado: {mid}\n")
    md.write(f"- DLQ antes/despues: {resultado['colas_antes']['dlq']} / {resultado['colas_despues']['dlq']}\n\n")
    md.write("```json\n" + json.dumps(despues, indent=2, ensure_ascii=False) + "\n```\n\n| UTC | Paso |\n|---|---|\n")
    for s in resultado["pasos"]:
        md.write(f"| {s['utc']} | {s['paso']} |\n")
print({"exito": resultado["exito"], "orderId": order_id, "filas": len(despues)}, flush=True)
if not resultado["exito"]:
    raise SystemExit("La prueba de idempotencia no se cumplio")
