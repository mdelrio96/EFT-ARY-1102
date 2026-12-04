#!/bin/bash
# ============================================
# terraform init contra el bucket de estado de la cuenta actual del lab.
#   ./script/tf-init.sh
# ============================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="${TF_STATE_BUCKET:-cleanmarket-tfstate-$ACCOUNT}"

terraform -chdir="$ROOT/infra/cleanmarket" init -input=false -reconfigure \
  -backend-config="bucket=$BUCKET" -backend-config="region=$REGION"
