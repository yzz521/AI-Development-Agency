#!/usr/bin/env bash
# Deterministic control-plane evaluation. This does not measure an LLM's semantic quality.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CASES="$AGENCY_ROOT/evaluations/route-cases.tsv"
STRICT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --strict) STRICT=1; shift;;
    --cases) CASES="${2:-}"; shift 2;;
    -h|--help)
      echo "用法: agency evaluate [--strict] [--cases <route-cases.tsv>]"
      echo "运行确定性路由评估；不代表真实 LLM 行为评估。"
      exit 0;;
    *) echo "未知参数: $1" >&2; exit 2;;
  esac
done
[ -f "$CASES" ] || { echo "评估用例文件不存在: $CASES" >&2; exit 1; }

has_csv_item() {
  local csv="$1" wanted="$2" rest item
  rest="$csv,"
  while [ -n "$rest" ]; do
    item="${rest%%,*}"; rest="${rest#*,}"
    [ "$item" = "$wanted" ] && return 0
  done
  return 1
}

TOTAL=0
PASSED=0
FAILED=0
while IFS= read -r line || [ -n "$line" ]; do
  # Git for Windows may check TSV files out with CRLF; remove the record terminator before parsing fields.
  line="${line%$'\r'}"
  case "$line" in ''|\#*) continue;; esac
  IFS='|' read -r id task files stack expected_ids expected_risk required_rule <<EOF_CASE
$line
EOF_CASE
  TOTAL=$((TOTAL + 1))
  args=(--dir "$AGENCY_ROOT" --task "$task" --stack "$stack")
  [ -z "$files" ] || args+=(--files "$files")
  if ! report="$(bash "$SCRIPT_DIR/route.sh" "${args[@]}")"; then
    echo "FAIL $id: route command returned non-zero"
    FAILED=$((FAILED + 1))
    continue
  fi
  receipt="$(printf '%s\n' "$report" | grep -m1 '^agency-route:' || true)"
  actual_ids="$(printf '%s\n' "$receipt" | sed -n 's/.*matched=\([^ ]*\).*/\1/p')"
  actual_risk="$(printf '%s\n' "$receipt" | sed -n 's/.* risk=\([^ ]*\).*/\1/p')"
  actual_rules="$(printf '%s\n' "$receipt" | sed -n 's/.* rules=\([^ ]*\).*/\1/p')"
  case_fail=0
  for expected_id in $(printf '%s' "$expected_ids" | tr ',' ' '); do
    if ! has_csv_item "$actual_ids" "$expected_id"; then
      echo "  missing route id: $expected_id (actual: ${actual_ids:-none})"
      case_fail=1
    fi
  done
  if [ -n "$expected_risk" ] && [ "$actual_risk" != "$expected_risk" ]; then
    echo "  risk mismatch: expected $expected_risk, actual ${actual_risk:-missing}"
    case_fail=1
  fi
  if [ -n "$required_rule" ] && ! has_csv_item "$actual_rules" "$required_rule"; then
    echo "  missing rule: $required_rule (actual: ${actual_rules:-none})"
    case_fail=1
  fi
  if [ "$case_fail" -eq 0 ]; then
    echo "PASS $id matched=$actual_ids risk=$actual_risk"
    PASSED=$((PASSED + 1))
  else
    echo "FAIL $id"
    FAILED=$((FAILED + 1))
  fi
done < "$CASES"

if [ "$TOTAL" -eq 0 ]; then
  echo "评估用例为空: $CASES" >&2
  exit 1
fi
ACCURACY="$(awk -v p="$PASSED" -v t="$TOTAL" 'BEGIN { printf "%.4f", p/t }')"
PERCENT="$(awk -v p="$PASSED" -v t="$TOTAL" 'BEGIN { printf "%.1f", (p/t)*100 }')"
echo "EVAL_RESULT: {\"schema_version\":1,\"suite\":\"agency-routing\",\"cases_total\":$TOTAL,\"cases_passed\":$PASSED,\"cases_failed\":$FAILED,\"accuracy\":$ACCURACY}"
echo "Evaluation accuracy: $PERCENT% ($PASSED/$TOTAL)"
if [ "$STRICT" -eq 1 ] && [ "$FAILED" -gt 0 ]; then exit 1; fi
[ "$FAILED" -eq 0 ]
