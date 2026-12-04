#!/bin/bash
# ============================================
# Vacia y borra el bucket del sitio (lo contrario de publicar-frontend.sh).
# terraform destroy no lo toca porque no es recurso de Terraform. Si no existe, no falla.
#   ./script/bajar-frontend.sh
# ============================================
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="cleanmarket-frontend-$ACCOUNT"

if aws s3api head-bucket --bucket "$BUCKET" --region "$REGION" > /dev/null 2>&1; then
  aws s3 rm "s3://$BUCKET" --recursive --region "$REGION"
  aws s3api delete-bucket --bucket "$BUCKET" --region "$REGION"
  echo "Bucket $BUCKET: vaciado y borrado."
else
  echo "Bucket $BUCKET: no existe, nada que borrar."
fi
