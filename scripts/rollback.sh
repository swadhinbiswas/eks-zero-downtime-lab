#!/usr/bin/env bash
set -euo pipefail

mapfile -t GREEN < <(kubectl get nodes -l role=green -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')
mapfile -t BLUE < <(kubectl get nodes -l role=blue -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')

for NODE in "${GREEN[@]}"; do
  echo "cordoning green node $NODE"
  kubectl cordon "$NODE"
done

for NODE in "${BLUE[@]}"; do
  echo "uncordoning blue node $NODE"
  kubectl uncordon "$NODE"
done
