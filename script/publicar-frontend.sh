#!/bin/bash
# ============================================
# Sitio de CleanMarket en Amazon S3 Static Website. Crea el bucket si no existe,
# activa el hosting estatico, deja solo lectura publica de los objetos y sube
# desarrolloappEFT/S3Frontend con la URL de API Gateway en js/config.js.
# Idempotente. Lee api_url, frontend_bucket y aws_region del estado de Terraform.
#
# Por que un script y no Terraform: la SCP del Learner Lab deniega
# s3:GetBucketObjectLockConfiguration, que aws_s3_bucket consulta al leer buckets.
#   ./script/publicar-frontend.sh
# ============================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/cleanmarket"
SRC="$ROOT/desarrolloappEFT/S3Frontend"

for c in aws terraform; do
  command -v "$c" > /dev/null || { echo "Falta $c en el PATH"; exit 1; }
done

tf() { terraform -chdir="$TF_DIR" output -raw "$1"; }
REGION="$(tf aws_region)"
API_URL="$(tf api_url)"
API_URL="${API_URL%/}"
BUCKET="$(tf frontend_bucket)"

case "$API_URL" in
  https://*) ;;
  *) echo "api_url debe empezar con https:// ($API_URL)"; exit 1 ;;
esac

if aws s3api head-bucket --bucket "$BUCKET" --region "$REGION" > /dev/null 2>&1; then
  echo "Bucket $BUCKET: ya existe."
else
  echo "Bucket $BUCKET: creando en $REGION..."
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" > /dev/null
  aws s3api wait bucket-exists --bucket "$BUCKET" --region "$REGION"
fi

aws s3api put-bucket-tagging --bucket "$BUCKET" --region "$REGION" \
  --tagging 'TagSet=[{Key=Project,Value=CleanMarket},{Key=Env,Value=EFT},{Key=Layer,Value=web},{Key=ManagedBy,Value=script}]'

# Solo la politica del bucket da acceso publico; las ACL siguen bloqueadas.
aws s3api put-public-access-block --bucket "$BUCKET" --region "$REGION" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=false,RestrictPublicBuckets=false

aws s3api put-bucket-website --bucket "$BUCKET" --region "$REGION" \
  --website-configuration '{"IndexDocument":{"Suffix":"index.html"},"ErrorDocument":{"Key":"index.html"}}'

POLICY="$(printf '{"Version":"2012-10-17","Statement":[{"Sid":"LecturaPublicaSitio","Effect":"Allow","Principal":"*","Action":"s3:GetObject","Resource":"arn:aws:s3:::%s/*"}]}' "$BUCKET")"
if ! aws s3api put-bucket-policy --bucket "$BUCKET" --region "$REGION" --policy "$POLICY"; then
  echo "::error::No se pudo aplicar la politica publica del bucket (Block Public Access de la cuenta o SCP del lab)."
  echo "Revisa: aws s3control get-public-access-block --account-id <cuenta>"
  exit 1
fi

# Copia temporal con la configuracion real (el archivo versionado queda en modo local).
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp -R "$SRC/." "$TMP/"
rm -f "$TMP/Dockerfile" "$TMP/nginx.conf"
printf "// Generado por script/publicar-frontend.sh\nwindow.CLEANMARKET_CONFIG={apiBase:'%s',serverlessEnabled:true};\n" "$API_URL" > "$TMP/js/config.js"

aws s3 sync "$TMP" "s3://$BUCKET" --region "$REGION" --delete --cache-control "no-cache"

URL="http://$BUCKET.s3-website-$REGION.amazonaws.com"
echo "Sitio publicado: $URL (API: $API_URL)"
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "frontend_url=$URL" >> "$GITHUB_OUTPUT"
fi
