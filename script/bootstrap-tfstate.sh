#!/bin/bash
# ============================================
# Crea el bucket S3 del estado de Terraform si no existe (idempotente).
# Nombre: cleanmarket-tfstate-<ID de cuenta del lab>. El candado del estado es un
# archivo .tflock en el mismo bucket (use_lockfile), sin tabla DynamoDB.
#
# No puede ser un recurso de Terraform: el backend lo necesita antes del init y la
# SCP del Learner Lab deniega s3:GetBucketObjectLockConfiguration, que el proveedor
# consulta al leer buckets. Un reset del lab lo borra; este script lo recrea.
#
# Deja el nombre en $GITHUB_ENV (TF_STATE_BUCKET) para el "terraform init".
#   ./script/bootstrap-tfstate.sh
# ============================================
set -euo pipefail

command -v aws > /dev/null || { echo "Falta aws en el PATH"; exit 1; }

REGION="${AWS_REGION:-us-east-1}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)" \
  || { echo "Credenciales del Lab vencidas o ausentes: actualiza los secretos AWS_* del repositorio."; exit 1; }
BUCKET="cleanmarket-tfstate-$ACCOUNT"

if out="$(aws s3api head-bucket --bucket "$BUCKET" --region "$REGION" 2>&1)"; then
  echo "Bucket $BUCKET: ya existe."
elif grep -q "(404)" <<< "$out"; then
  echo "Bucket $BUCKET: no existe; creando en $REGION..."
  if [ "$REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" > /dev/null
  else
    aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
      --create-bucket-configuration LocationConstraint="$REGION" > /dev/null
  fi
  aws s3api wait bucket-exists --bucket "$BUCKET" --region "$REGION"
  aws s3api put-bucket-versioning --bucket "$BUCKET" --region "$REGION" \
    --versioning-configuration Status=Enabled
  aws s3api put-bucket-encryption --bucket "$BUCKET" --region "$REGION" \
    --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
  aws s3api put-public-access-block --bucket "$BUCKET" --region "$REGION" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
  aws s3api put-bucket-tagging --bucket "$BUCKET" --region "$REGION" \
    --tagging 'TagSet=[{Key=Project,Value=CleanMarket},{Key=Env,Value=EFT},{Key=ManagedBy,Value=script}]'
  echo "Bucket $BUCKET: creado (versionado, cifrado, sin acceso publico)."
else
  echo "$out"
  echo "No se pudo consultar $BUCKET (403 = nombre en uso por otra cuenta o sin permisos)."
  exit 1
fi

if [ -n "${GITHUB_ENV:-}" ]; then
  echo "TF_STATE_BUCKET=$BUCKET" >> "$GITHUB_ENV"
fi
echo "Backend listo: s3://$BUCKET"
