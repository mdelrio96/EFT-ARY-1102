#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p dist
for fn in procesar-carrito crear-orden procesar-orden; do
  (cd "lambda/$fn"; npm ci --omit=dev --no-audit --no-fund; zip -qr "../../dist/$fn.zip" index.js package.json package-lock.json node_modules)
done
