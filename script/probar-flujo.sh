#!/bin/bash
# ============================================
# Prueba de punta a punta de CleanMarket, siempre por API Gateway (como el sitio S3):
#   1. CRUD de productos: GET, POST, GET por id, PUT, DELETE
#   2. carrito por userId: POST y GET
#   3. orden asincrona: POST /api/orders -> 202 pendiente + orderId,
#      GET /api/orders/{orderId}?userId=... hasta "procesado" (tras RDS + DynamoDB)
#   4. el ALB rechaza un request directo sin el header de API Gateway
#
#   ./script/probar-flujo.sh             # toma la URL de API Gateway de Terraform
#   ./script/probar-flujo.sh https://...  # o una URL explicita
# ============================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/cleanmarket"
NS=cleanmarket

for c in curl jq; do
  command -v "$c" > /dev/null || { echo "Falta $c en el PATH"; exit 1; }
done

BASE="${1:-$(terraform -chdir="$TF_DIR" output -raw api_url)}"
BASE="${BASE%/}"
API="$BASE/api/products"
USUARIO="verif-$(date +%s)"

paso() { printf '\n--- %s (%s)\n' "$1" "$(date -u +%FT%TZ)"; }

echo "=== Esperando que API Gateway responda por el ALB ($BASE) ==="
for i in $(seq 1 40); do
  curl -fsS --max-time 10 "$API" > /dev/null 2>&1 && break
  [ "$i" = 40 ] && { echo "API Gateway no respondio en 10 minutos"; exit 1; }
  echo "[$i] aun no responde..."
  sleep 15
done

# --- 1. CRUD ---
paso "GET /api/products (get-products)"
LISTA="$(curl -fsS "$API")"
echo "$LISTA" | jq -c '.[0:2]'
ID_BASE="$(echo "$LISTA" | jq -r '.[0].id')"
NOMBRE_BASE="$(echo "$LISTA" | jq -r '.[0].nombre')"
PRECIO_BASE="$(echo "$LISTA" | jq -r '.[0].precio | tonumber')"
[ "$ID_BASE" != "null" ] || { echo "La lista no trae productos: revisa el Job init-db"; exit 1; }

paso "POST /api/products (create-product)"
CREADO="$(curl -fsS -X POST -H 'Content-Type: application/json' \
  -d '{"nombre":"Prueba CRUD EFT","descripcion":"Registro temporal","precio":1990,"stock":5,"categoria":"Prueba"}' "$API")"
echo "$CREADO"
ID="$(echo "$CREADO" | jq -r '.id')"

paso "GET /api/products/$ID (get-products por id)"
curl -fsS "$API/$ID" | jq -c .

paso "PUT /api/products/$ID (update-product)"
curl -fsS -X PUT -H 'Content-Type: application/json' \
  -d '{"nombre":"Prueba CRUD EFT (editado)","descripcion":"Registro temporal","precio":2490,"stock":3,"categoria":"Prueba"}' "$API/$ID" | jq -c .

paso "POST /api/products con precio invalido (400 esperado)"
CODE="$(curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{"nombre":"x","precio":"abc","stock":1}' "$API")"
echo "HTTP $CODE"
[ "$CODE" = 400 ] || { echo "Se esperaba 400"; exit 1; }

paso "DELETE /api/products/$ID (delete-product)"
curl -fsS -X DELETE "$API/$ID" | jq -c .
CODE="$(curl -s -o /dev/null -w '%{http_code}' "$API/$ID")"
echo "GET tras borrar: HTTP $CODE"
[ "$CODE" = 404 ] || { echo "Se esperaba 404"; exit 1; }

# --- 2. Carrito ---
paso "POST /api/cart (procesar-carrito, userId=$USUARIO)"
curl -fsS -X POST -H 'Content-Type: application/json' \
  -d "$(jq -nc --arg u "$USUARIO" --arg p "$ID_BASE" --arg n "$NOMBRE_BASE" --argjson pr "$PRECIO_BASE" '{userId:$u,productId:$p,nombre:$n,precio:$pr,cantidad:2}')" \
  "$BASE/api/cart"
echo
paso "GET /api/cart?userId=$USUARIO"
curl -fsS "$BASE/api/cart?userId=$USUARIO" | jq -c .

# --- 3. Orden asincrona ---
paso "POST /api/orders (crear-orden): 202 + orderId, estado pendiente"
RESP="$(curl -sS -w '\n%{http_code}' -X POST -H 'Content-Type: application/json' -d "{\"userId\":\"$USUARIO\"}" "$BASE/api/orders")"
CODE="${RESP##*$'\n'}"; ORDEN="${RESP%$'\n'*}"
echo "HTTP $CODE $ORDEN"
[ "$CODE" = 202 ] || { echo "Se esperaba 202"; exit 1; }
ORDER_ID="$(echo "$ORDEN" | jq -r '.orderId')"

paso "GET /api/orders/$ORDER_ID?userId=$USUARIO hasta 'procesado'"
for i in $(seq 1 45); do
  ESTADO="$(curl -fsS "$BASE/api/orders/$ORDER_ID?userId=$USUARIO" | jq -r '.estado')"
  echo "[$i] $(date -u +%T) estado=$ESTADO"
  [ "$ESTADO" = procesado ] && break
  [ "$i" = 45 ] && { echo "La orden no quedo procesada en 90 s: revisa la DLQ y los logs de procesar-orden."; exit 1; }
  sleep 2
done
curl -fsS "$BASE/api/orders/$ORDER_ID?userId=$USUARIO" | jq -c .

paso "GET de la orden con otro userId (404 esperado)"
CODE="$(curl -s -o /dev/null -w '%{http_code}' "$BASE/api/orders/$ORDER_ID?userId=otro-usuario")"
echo "HTTP $CODE"
[ "$CODE" = 404 ] || { echo "Se esperaba 404"; exit 1; }

# --- 4. ALB sin el header de API Gateway ---
if command -v kubectl > /dev/null && kubectl get ingress cleanmarket-ingress -n "$NS" > /dev/null 2>&1; then
  ALB="$(kubectl get ingress cleanmarket-ingress -n "$NS" -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
  paso "GET directo al ALB sin X-Origin-Verify (404 esperado)"
  CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "http://$ALB/api/products")"
  echo "HTTP $CODE"
  [ "$CODE" = 404 ] || { echo "El ALB respondio sin el header de API Gateway"; exit 1; }
fi

printf '\n=== Flujo CleanMarket OK por %s (orden %s) ===\n' "$BASE" "$ORDER_ID"
