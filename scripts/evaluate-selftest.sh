#!/usr/bin/env bash
# Regression test: evaluation case files must work with Windows CRLF line endings.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
CRLF_CASES="$TMP/route-cases-crlf.tsv"

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"
  printf '%s\r\n' "$line"
done < "$ROOT/evaluations/route-cases.tsv" > "$CRLF_CASES"

bash "$ROOT/scripts/evaluate.sh" --strict --cases "$CRLF_CASES"
echo "PASS evaluate CRLF input compatibility"
