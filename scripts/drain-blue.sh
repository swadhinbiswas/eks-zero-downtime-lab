#!/usr/bin/env bash
set -euo pipefail

mapfile -t NODES < <(kubectl get nodes -l role=blue -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')

if [ "${#NODES[@]}" -eq 0 ]; then
  echo "no blue nodes found" >&2
  exit 1
fi

for NODE in "${NODES[@]}"; do
  echo "draining $NODE"
  kubectl drain "$NODE" \
    --ignore-daemonsets \
    --delete-emptydir-data \
    --timeout=180s
done
