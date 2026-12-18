#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EVIDENCE="$ROOT/scripts/evidence.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PROJECT="$TMP/project"
mkdir -p "$PROJECT"
fail() { echo "FAIL: $*" >&2; exit 1; }
"$EVIDENCE" record --task-id 20261218-01 --title "evidence selftest" --status success --risk L2 --agents 2 --parallel-agents 1 --interventions 1 --duration-seconds 90 --cost-usd 0.125 --checks-total 4 --checks-passed 4 --review pass "$PROJECT" >/dev/null
[ -f "$PROJECT/.ai/evidence/tasks/20261218-01.tsv" ] || fail "record file missing"
"$EVIDENCE" check --task-id 20261218-01 --project "$PROJECT" >/dev/null || fail "valid record check failed"
cp "$PROJECT/.ai/evidence/tasks/20261218-01.tsv" "$TMP/valid-record.tsv"
sed 's/success/broken/' "$TMP/valid-record.tsv" > "$PROJECT/.ai/evidence/tasks/20261218-01.tsv"
if "$EVIDENCE" check --task-id 20261218-01 --project "$PROJECT" >/dev/null 2>&1; then fail "invalid status must be rejected"; fi
cp "$TMP/valid-record.tsv" "$PROJECT/.ai/evidence/tasks/20261218-01.tsv"
if "$EVIDENCE" record --task-id 20261218-01 --status success "$PROJECT" >/dev/null 2>&1; then fail "duplicate task id must be rejected"; fi
if "$EVIDENCE" record --task-id ../escape --status success "$PROJECT" >/dev/null 2>&1; then fail "path traversal id must be rejected"; fi
if "$EVIDENCE" record --task-id invalid-risk --status success --risk L4 "$PROJECT" >/dev/null 2>&1; then fail "invalid risk must be rejected"; fi
if "$EVIDENCE" record --task-id bad-count --status success --checks-total 2 --checks-passed 3 "$PROJECT" >/dev/null 2>&1; then fail "passed checks greater than total must be rejected"; fi
if "$EVIDENCE" record --task-id zero-agents --status success --agents 0 "$PROJECT" >/dev/null 2>&1; then fail "zero agent count must be rejected"; fi
"$EVIDENCE" record --task-id unknown-metrics --status partial --review not-run "$PROJECT" >/dev/null
[ -f "$PROJECT/.ai/evidence/tasks/unknown-metrics.tsv" ] || fail "optional metrics should allow unknown values"
report="$("$EVIDENCE" report "$PROJECT")"
printf '%s\n' "$report" | grep -q '记录任务数: 2' || fail "report task count missing"
printf '%s\n' "$report" | grep -q 'Review 覆盖率: 50.0%' || fail "review coverage calculation failed"
printf '%s\n' "$report" | grep -q '验证通过率: 100.0%' || fail "check pass rate calculation failed"
printf '%s\n' "$report" | grep -q '估算成本合计: $0.1250' || fail "cost aggregation failed"
printf '%s\n' "$report" | grep -q '平均耗时: 90.0 秒（有数据的任务 1 个）' || fail "duration should average only known records"
echo "PASS evidence record, validation, immutability and report"
