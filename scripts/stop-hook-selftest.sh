#!/usr/bin/env bash
# Cursor stop hook 自测：门禁优先，任务结束才追问 agency-feedback，纯问答不打扰。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK="$ROOT/templates/cursor-hooks/agency-stop.sh"
fail() { echo "FAIL: $*" >&2; exit 1; }

[ -f "$HOOK" ] || fail "missing $HOOK"
grep -q '"loop_limit": 3' "$ROOT/templates/cursor-hooks/hooks.json" || fail "hooks.json loop_limit 应为 3"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/tmp"

PROJ="$TMP/proj"
git init -q "$PROJ"
git -C "$PROJ" config user.email "stop@test.local"
git -C "$PROJ" config user.name "stop-selftest"
printf 'a\n' > "$PROJ/a.txt"
git -C "$PROJ" add a.txt
GIT_AUTHOR_DATE="2020-01-01T00:00:00" GIT_COMMITTER_DATE="2020-01-01T00:00:00" \
  git -C "$PROJ" commit -q -m 'chore: init'

stop() {
  printf '%s' "$1" | CURSOR_PROJECT_DIR="$PROJ" TMPDIR="$TMP/tmp" bash "$HOOK"
}

expect_empty() {
  local out
  out="$(stop "$2")"
  [ -z "$out" ] || fail "$1: expected empty, got: $out"
}

expect_feedback() {
  local out
  out="$(stop "$2")"
  if ! printf '%s' "$out" | grep -q 'followup_message'; then
    fail "$1: expected followup json, got: $out"
  fi
  if ! printf '%s' "$out" | grep -q 'agency-feedback: checked=yes'; then
    fail "$1: expected feedback nudge, got: $out"
  fi
}
expect_check_error() {
  local out
  out="$(stop "$2")"
  if ! printf '%s' "$out" | grep -q '增量门禁执行异常'; then
    fail "$1: expected check execution diagnostic, got: $out"
  fi
}

expect_check() {
  local out
  out="$(stop "$2")"
  if ! printf '%s' "$out" | grep -q '增量门禁'; then
    fail "$1: expected check nudge, got: $out"
  fi
  if printf '%s' "$out" | grep -q 'agency-feedback: checked=yes'; then
    fail "$1: check failure must not also ask for feedback"
  fi
}
expect_memory() {
  local out
  out="$(stop "$2")"
  if ! printf '%s' "$out" | grep -q 'agency-memory: checked=yes'; then
    fail "$1: expected memory closeout nudge, got: $out"
  fi
}

json() {
  printf '{"status":"%s","conversation_id":"%s"%s}' "$1" "$2" "${3:-}"
}

# 1) 旧提交、工作区干净：纯问答，不追问
expect_empty "clean old commit" "$(json completed clean-old)"

# 2) 有改动但本轮被中止或出错：不追问
printf 'b\n' >> "$PROJ/a.txt"
expect_empty "aborted" "$(json aborted abort-1)"
expect_empty "error" "$(json error error-1)"

# 3) 有改动且正常结束：追问一次；同一转录大小重入不再追问
expect_feedback "dirty completed" "$(json completed dirty-1)"
expect_empty "same transcript size" "$(json completed dirty-1)"
expect_feedback "another conversation" "$(json completed dirty-2)"

# 4) 转录最后一条已有回执则不追问；没有就追问。补上回执后停止。
TRANS="$TMP/none.jsonl"
printf '%s\n' '{"role":"assistant","text":"改完了，但没写回执"}' > "$TRANS"
expect_feedback "transcript without receipt" "$(json completed no-receipt ",\"transcript_path\":\"$TRANS\"")"
printf '%s\n' '{"role":"assistant","text":"agency-feedback: checked=yes recorded=none"}' >> "$TRANS"
expect_empty "transcript with receipt" "$(json completed no-receipt ",\"transcript_path\":\"$TRANS\"")"

# 5) 刚提交完、工作区干净：仍然追问。此时即使 check 会 FAIL 也不跑门禁。
mkdir -p "$PROJ/.agency-check"
cat > "$PROJ/.agency-check/check.sh" <<'EOF'
#!/bin/bash
echo "FAIL secret-hardcoded  a.txt:1  hardcoded"
exit 1
EOF
chmod +x "$PROJ/.agency-check/check.sh"
git -C "$PROJ" add a.txt .agency-check/check.sh
git -C "$PROJ" commit -q -m 'chore: finish task'
expect_feedback "recent commit skips check" "$(json completed recent-1)"

# 6) 再次改动且门禁 FAIL：只拽去修，不写反馈追问标记
printf 'c\n' >> "$PROJ/a.txt"
expect_check "check fail priority" "$(json completed gate)"
cat > "$PROJ/.agency-check/check.sh" <<EOF
#!/bin/bash
echo run >> "$TMP/check-count"
echo "result=FAIL"
echo "FAIL demo-rule  a.txt:2  test finding"
exit 1
EOF
chmod +x "$PROJ/.agency-check/check.sh"
expect_check "first check failure" "$(json completed gate-fail-1)"
expect_check "same failed snapshot reuses result" "$(json completed gate-fail-2)"
[ "$(wc -l < "$TMP/check-count" | tr -d ' ')" = "1" ] || fail "failed check was repeated for an unchanged worktree"

cat > "$PROJ/.agency-check/check.sh" <<EOF
#!/bin/bash
echo run >> "$TMP/check-count"
echo "result=PASS"
exit 0
EOF
chmod +x "$PROJ/.agency-check/check.sh"
expect_feedback "changed worktree reruns and passes" "$(json completed gate-pass)"
# Same worktree fingerprint must reuse the previous PASS rather than execute the gate again.
expect_feedback "same worktree reuses successful check" "$(json completed gate-repeat)"
[ "$(wc -l < "$TMP/check-count" | tr -d ' ')" = "2" ] || fail "check was repeated for an unchanged worktree after PASS"

# 7) 门禁环境错误不挡住反馈自检
cat > "$PROJ/.agency-check/check.sh" <<'EOF'
#!/bin/bash
echo "usage error" >&2
exit 2
EOF
chmod +x "$PROJ/.agency-check/check.sh"
expect_check_error "check env error" "$(json completed env-1)"

# 后续用例不再测试门禁异常，移除故障门禁，避免污染反馈回执场景。
rm -f "$PROJ/.agency-check/check.sh"

# 8) 多行 JSON 仍能读到 status
PRETTY="$TMP/pretty.json"
cat > "$PRETTY" <<'EOF'
{
  "status": "completed",
  "conversation_id": "pretty-1"
}
EOF
expect_feedback "pretty json" "$(cat "$PRETTY")"

# 9) 项目已启用本地记忆时，反馈回执不能替代项目记忆回执。
mkdir -p "$PROJ/.ai/memory/bin"
cat > "$PROJ/.ai/memory/bin/agency-memory.sh" <<'EOF'
#!/bin/bash
exit 0
EOF
chmod +x "$PROJ/.ai/memory/bin/agency-memory.sh"
BOTH="$TMP/both-receipts.jsonl"
printf '%s\n' '{"role":"assistant","text":"agency-feedback: checked=yes recorded=none"}' > "$BOTH"
expect_memory "feedback receipt still requires memory" "$(json completed memory-needed ",\"transcript_path\":\"$BOTH\"")"
printf '%s\n' '{"role":"assistant","text":"agency-memory: checked=yes saved=none"}' >> "$BOTH"
expect_empty "both receipts present" "$(json completed memory-needed ",\"transcript_path\":\"$BOTH\"")"

echo "stop-hook-selftest OK"
