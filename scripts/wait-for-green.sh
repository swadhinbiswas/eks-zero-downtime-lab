#!/usr/bin/env bash
set -euo pipefail

kubectl wait --for=condition=Ready node -l role=green --timeout=600s
kubectl get nodes -l role=green -o wide
