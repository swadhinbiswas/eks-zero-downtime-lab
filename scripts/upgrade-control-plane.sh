#!/usr/bin/env bash
set -euo pipefail

CLUSTER="${1:?usage: upgrade-control-plane.sh <cluster> <region> <version>}"
REGION="${2:?usage: upgrade-control-plane.sh <cluster> <region> <version>}"
VERSION="${3:?usage: upgrade-control-plane.sh <cluster> <region> <version>}"

UPDATE_ID=$(aws eks update-cluster-version \
  --name "$CLUSTER" \
  --region "$REGION" \
  --kubernetes-version "$VERSION" \
  --query 'update.id' \
  --output text)

echo "update_id=$UPDATE_ID"

while true; do
  STATUS=$(aws eks describe-update \
    --name "$CLUSTER" \
    --region "$REGION" \
    --update-id "$UPDATE_ID" \
    --query 'update.status' \
    --output text)

  echo "$(date -u +%FT%TZ) $STATUS"

  case "$STATUS" in
    Successful)
      break
      ;;
    Failed|Cancelled)
      echo "control plane update ended with $STATUS" >&2
      exit 1
      ;;
  esac

  sleep 20
done
