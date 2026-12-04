#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
REGION="${AWS_REGION:-us-east-1}"
PLATFORM="${PLATFORM:-linux/amd64}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGISTRY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY"
for svc in get-products create-product update-product delete-product; do
  repo="cleanmarket-$svc"
  if ! aws ecr describe-repositories --region "$REGION" --repository-names "$repo" >/dev/null 2>&1; then
    aws ecr create-repository --region "$REGION" --repository-name "$repo" >/dev/null
  fi
  docker build --platform "$PLATFORM" -t "$REGISTRY/$repo:latest" "microserviciosEKSBackend/$svc"
  docker push "$REGISTRY/$repo:latest"
done
