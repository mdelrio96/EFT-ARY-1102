#!/bin/bash
# ============================================
# Libera el candado del estado de Terraform despues de cancelar un apply a medias.
# Un run cancelado deja el archivo .tflock en el bucket y el siguiente apply falla
# con "Error acquiring the state lock". Solo debe correr cuando NO hay un apply en
# marcha (el workflow lo garantiza con el grupo de concurrencia).
#
# Los recursos que AWS alcanzo a crear sin quedar en el estado se revisan despues
# con la accion "plan": un "already exists" se resuelve con terraform import.
#   ./script/desbloquear-estado.sh     # con script/tf-init.sh ya ejecutado
# ============================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TF_DIR="$ROOT/infra/cleanmarket"
CFG="$TF_DIR/.terraform/terraform.tfstate"

for c in aws terraform jq; do
  command -v "$c" > /dev/null || { echo "Falta $c en el PATH"; exit 1; }
done
[ -f "$CFG" ] || { echo "Falta terraform init (script/tf-init.sh)"; exit 1; }

BUCKET="$(jq -r '.backend.config.bucket // empty' "$CFG")"
KEY="$(jq -r '.backend.config.key // empty' "$CFG")"
LOCK="$KEY.tflock"

if ! aws s3api head-object --bucket "$BUCKET" --key "$LOCK" > /dev/null 2>&1; then
  echo "No hay candado en s3://$BUCKET/$LOCK"
  exit 0
fi

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
aws s3api get-object --bucket "$BUCKET" --key "$LOCK" "$TMP" > /dev/null
LOCK_ID="$(jq -r '.ID // empty' "$TMP" 2> /dev/null || true)"
echo "Candado encontrado: ${LOCK_ID:-sin ID} ($(jq -r '.Who // "?"' "$TMP" 2> /dev/null), $(jq -r '.Created // "?"' "$TMP" 2> /dev/null))"

if [ -n "$LOCK_ID" ]; then
  terraform -chdir="$TF_DIR" force-unlock -force "$LOCK_ID" || true
fi
if aws s3api head-object --bucket "$BUCKET" --key "$LOCK" > /dev/null 2>&1; then
  aws s3api delete-object --bucket "$BUCKET" --key "$LOCK" > /dev/null
fi
echo "Candado liberado. Siguiente: accion plan del workflow."
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  echo "### Candado ${LOCK_ID:-sin ID} liberado en s3://$BUCKET/$LOCK" >> "$GITHUB_STEP_SUMMARY"
fi
