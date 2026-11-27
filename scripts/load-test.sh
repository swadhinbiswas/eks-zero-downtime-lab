#!/usr/bin/env bash
set -euo pipefail

DURATION="${1:-2700}"
OUT="${2:-evidence/load-test.log}"

mkdir -p "$(dirname "$OUT")"

kubectl apply -f k8s/loadgen.yaml
kubectl rollout status deployment/loadgen -n zero-downtime --timeout=120s

timeout "$DURATION" kubectl logs -f deployment/loadgen -n zero-downtime > "$OUT" || true
