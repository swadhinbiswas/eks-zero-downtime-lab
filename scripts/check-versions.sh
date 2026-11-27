#!/usr/bin/env bash
set -euo pipefail

REGION="${1:-ap-southeast-1}"

aws eks describe-cluster-versions \
  --region "$REGION" \
  --query 'clusterVersions[?status==`STANDARD_SUPPORT`].clusterVersion' \
  --output text
