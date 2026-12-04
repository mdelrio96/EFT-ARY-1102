#!/bin/bash
# ============================================
# Despliega CleanMarket en EKS con las salidas de Terraform (infra/cleanmarket):
#   1. kubeconfig y chequeo de que las 4 imagenes del tag existen en ECR
#   2. completa los manifiestos de desarrolloappEFT/k8s en .render/ (fuera de Git, permisos 600)
#   3. namespace, ConfigMap y Secrets (claves desde Terraform, nunca en argumentos)
#   4. Job init-db: esquema idempotente + usuario de aplicacion
#   5. Deployments, Services, HPA y PDB; espera el rollout
#   6. IngressClass + Ingress (ALB de EKS Auto Mode con reglas por metodo y header)
#   7. espera el DNS del ALB y lo guarda en la variable de stage albHost de API Gateway
#
#   IMAGE_TAG=<tag publicado en ECR> ./script/aplicar-k8s.sh
# Requiere aws, kubectl y terraform con el backend inicializado (script/tf-init.sh).
# ============================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/cleanmarket"
APP_DIR="$ROOT/desarrolloappEFT"
K8S_DIR="$APP_DIR/k8s"
OUT="$ROOT/.render"
NS=cleanmarket
APPS=(get-products create-product update-product delete-product)
IMAGE_TAG="${IMAGE_TAG:-$(git -C "$ROOT" rev-parse --short=7 HEAD)}"

for c in aws kubectl terraform; do
  command -v "$c" > /dev/null || { echo "Falta $c en el PATH"; exit 1; }
done

tf() { terraform -chdir="$TF_DIR" output -raw "$1"; }
REGION="$(tf aws_region)"
CLUSTER="$(tf cluster_name)"
REGISTRY="$(tf ecr_registry)"
RDS_ENDPOINT="$(tf rds_endpoint)"
SG_ALB="$(tf sg_alb_id)"
API_ID="$(tf api_id)"

echo "=== Cluster $CLUSTER ($REGION) | imagenes $REGISTRY/cleanmarket-*:$IMAGE_TAG ==="
aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION" --alias "$CLUSTER" > /dev/null

for app in "${APPS[@]}"; do
  aws ecr describe-images --repository-name "cleanmarket-$app" --image-ids imageTag="$IMAGE_TAG" \
    --region "$REGION" > /dev/null 2>&1 \
    || { echo "No existe cleanmarket-$app:$IMAGE_TAG en ECR: ejecuta antes el build del workflow."; exit 1; }
done

# --- 1. Manifiestos con valores reales (el secreto del header no pasa por argumentos) ---
umask 077
rm -rf "$OUT"
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT # el render contiene el secreto del header y las claves
ORIGIN_SECRET="$(tf origin_verify_secret)"
for f in "$K8S_DIR"/*.yaml; do
  sed -e "s|<ECR_REGISTRY>|$REGISTRY|g" \
      -e "s|<IMAGE_TAG>|$IMAGE_TAG|g" \
      -e "s|<RDS_ENDPOINT>|$RDS_ENDPOINT|g" \
      -e "s|<SG_ALB_ID>|$SG_ALB|g" \
      -e "s|<ORIGIN_SECRET>|$ORIGIN_SECRET|g" "$f" > "$OUT/$(basename "$f")"
done
unset ORIGIN_SECRET
if grep -l '<[A-Z_]*>' "$OUT"/*.yaml; then echo "Quedaron marcadores sin reemplazar"; exit 1; fi

# --- 2. Namespace, ConfigMap y Secrets ---
# Si cambian hay que reiniciar los pods: leen esos valores solo al arrancar.
REINICIAR=0
kubectl apply -f "$OUT/namespace.yaml"
kubectl apply -f "$OUT/configmap.yaml" | tee "$OUT/apply.log"
{ printf 'DB_USER=%s\n' "$(tf db_app_user)"; printf 'DB_PASS=%s\n' "$(tf db_app_password)"; } > "$OUT/app.env"
{ printf 'DB_USER=%s\n' "$(tf db_admin_user)"; printf 'DB_PASS=%s\n' "$(tf db_admin_password)"; } > "$OUT/admin.env"
kubectl create secret generic cleanmarket-secret -n "$NS" --from-env-file="$OUT/app.env" \
  --dry-run=client -o yaml | kubectl apply -f - | tee -a "$OUT/apply.log"
kubectl create secret generic cleanmarket-db-admin -n "$NS" --from-env-file="$OUT/admin.env" \
  --dry-run=client -o yaml | kubectl apply -f - > /dev/null
rm -f "$OUT/app.env" "$OUT/admin.env"
grep -q " configured" "$OUT/apply.log" && REINICIAR=1

# --- 3. Job de esquema y usuario de aplicacion ---
kubectl create configmap cleanmarket-init-sql -n "$NS" --from-file=init.sql="$APP_DIR/init.sql" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl delete job init-db -n "$NS" --ignore-not-found
kubectl apply -f "$OUT/init-db-job.yaml"
if ! kubectl wait --for=condition=complete job/init-db -n "$NS" --timeout=300s; then
  kubectl logs job/init-db -n "$NS" --tail=50 || true
  echo "El Job init-db no termino: revisa SG-RDS, el endpoint y las claves."
  exit 1
fi
kubectl logs job/init-db -n "$NS"

# --- 4. Deployments, Services, HPA y PodDisruptionBudgets ---
kubectl apply -f "$OUT/servicios.yaml" -f "$OUT/hpa.yaml" -f "$OUT/pdb.yaml"
if [ "$REINICIAR" = 1 ]; then
  echo "ConfigMap o Secret cambiaron: reinicio de los Deployments"
  kubectl rollout restart deployment -n "$NS"
fi
for app in "${APPS[@]}"; do
  kubectl rollout status "deployment/$app" -n "$NS" --timeout=300s
done

# --- 5. ALB (Ingress de EKS Auto Mode) ---
if kubectl get ingress cleanmarket-ingress -n "$NS" > /dev/null 2>&1 \
   && [ -z "$(kubectl get ingress cleanmarket-ingress -n "$NS" -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')" ]; then
  echo "El Ingress existe sin DNS del ALB: se borra y se vuelve a crear"
  kubectl delete ingress cleanmarket-ingress -n "$NS" --wait=true --timeout=300s
fi
kubectl apply -f "$OUT/ingressclass.yaml" -f "$OUT/ingress.yaml"

# --- 6. DNS del ALB ---
ALB=""
for i in $(seq 1 40); do
  ALB="$(kubectl get ingress cleanmarket-ingress -n "$NS" -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2> /dev/null || true)"
  [ -n "$ALB" ] && break
  echo "[$i] esperando el DNS del ALB..."
  sleep 15
done
if [ -z "$ALB" ]; then
  kubectl describe ingress cleanmarket-ingress -n "$NS" | tail -20
  echo "El Ingress no recibio DNS en 10 minutos (revisa los eventos de arriba)."
  exit 1
fi

# --- 7. albHost en API Gateway: el stage apunta al ALB sin redesplegar la API ---
aws apigateway update-stage --rest-api-id "$API_ID" --stage-name prod --region "$REGION" \
  --patch-operations "op=replace,path=/variables/albHost,value=$ALB" > /dev/null
echo "API Gateway (stage prod): albHost = $ALB"

rm -rf "$OUT"
kubectl get nodes -o wide
kubectl get pods,services,ingress,hpa,pdb -n "$NS" -o wide
echo "=== ALB $ALB listo (solo acepta requests con el header de API Gateway) ==="
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "alb_dns=$ALB" >> "$GITHUB_OUTPUT"
fi
