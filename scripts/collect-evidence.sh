#!/usr/bin/env bash
set -euo pipefail

CLUSTER="${1:?usage: collect-evidence.sh <cluster> <region> [output]}"
REGION="${2:?usage: collect-evidence.sh <cluster> <region> [output]}"
OUT="${3:-evidence/collect.txt}"

mkdir -p "$(dirname "$OUT")"

{
  echo "### date"
  date -u +%FT%TZ
  echo "### cluster"
  aws eks describe-cluster \
    --name "$CLUSTER" \
    --region "$REGION" \
    --query 'cluster.{name:name,version:version,status:status,endpoint:endpoint}' \
    --output json
  echo "### nodes"
  kubectl get nodes -o wide
  echo "### pods"
  kubectl get pods -n zero-downtime -o wide
  echo "### pdb"
  kubectl get pdb -n zero-downtime
  echo "### deployments"
  kubectl get deploy -n zero-downtime
} | tee "$OUT"
