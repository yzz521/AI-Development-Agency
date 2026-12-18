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

# Exercise the complete task-sheet -> audit -> evidence-check loop.
mkdir -p "$PROJECT/.ai/tasks" "$PROJECT/src"
ln -s "$ROOT" "$PROJECT/.ai/agency"
printf 'fixture\n' > "$PROJECT/src/Foo.java"
cat > "$PROJECT/.ai/tasks/20261218-01.md" <<'TASK'
# Evidence audit selftest

- 任务 ID：20261218-01
- 日期：2026-12-18
- 项目：evidence selftest
- 标题：Evidence audit integration
- 任务级别：L2
- 使用 Agent：selftest
- 使用 Workflow：selftest
- 涉及规则：rules/communication.md

## 实际读取的文件

- [ ] `src/Foo.java`

## 实际修改的文件

- [ ] `src/Foo.java`

## 验证

- 命令：bash scripts/evidence-selftest.sh
- 结果：PASS

## Code Review

- 命令：agency check
- 结果：result=PASS
- Decision：APPROVE
- 报告：

## 执行证据

- 记录文件：`.ai/evidence/tasks/20261218-01.tsv`

## 规则反馈

- kind：无
TASK
if ! bash "$ROOT/scripts/audit.sh" "$PROJECT" > "$TMP/audit-valid.log" 2>&1; then
  cat "$TMP/audit-valid.log" >&2
  fail "audit must accept a valid referenced evidence record"
fi
sed 's/success/broken/' "$TMP/valid-record.tsv" > "$PROJECT/.ai/evidence/tasks/20261218-01.tsv"
if bash "$ROOT/scripts/audit.sh" "$PROJECT" > "$TMP/audit-invalid.log" 2>&1; then
  cat "$TMP/audit-invalid.log" >&2
  fail "audit must reject corrupted evidence"
fi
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
