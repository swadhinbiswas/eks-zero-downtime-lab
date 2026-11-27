#!/usr/bin/env bash
set -euo pipefail

kubectl apply -k k8s/
kubectl rollout status deployment/web -n zero-downtime --timeout=180s
kubectl get pods -n zero-downtime -o wide
