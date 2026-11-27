#!/usr/bin/env bash
set -euo pipefail

FILE="${1:?usage: summarize-load-test.sh <log>}"

TOTAL=$(wc -l < "$FILE")
FAILED=$(awk '$2 != 200 {count++} END {print count+0}' "$FILE")

echo "total=$TOTAL failed=$FAILED"

if [ "$FAILED" -ne 0 ]; then
  echo "first failures:"
  awk '$2 != 200 {print; count++; if (count == 10) exit}' "$FILE"
fi
