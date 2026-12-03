#!/usr/bin/env bash
# ============================================================
# Cursor stop hook —— Agent 想结束一轮时：
#   1. 有未提交改动就跑增量门禁，FAIL 则拽回来修（优先）
#   2. 门禁通过或没有可跑的 check，但这是一次刚改完/刚提交的任务，
#      且最终回复没有 agency-feedback 回执，则再拽回来做一次收尾自检
#
# 由 `agency check --install` 写入项目 .cursor/hooks/。
# 依赖项目内 .agency-check/check.sh（--install 已写入，可提交）。没有该脚本时仍做第 2 步。
#
# 设计取舍：
#   - 用 followup_message 而不是 exit 2：让 Agent 收到指令并继续，而不是硬失败。
#   - 只有 check 返回 1（有违规）才介入门禁；环境错误（返回 2）不挡反馈自检。
#   - 纯问答不打扰：工作区干净，且 HEAD 提交早于 AGENCY_RECENT_COMMIT_SEC（默认 900 秒），不发反馈。
#   - 回执已在转录最后一条里则不再发。同一转录大小只发一次，避免 hook 重入打两遍。
#   - 反馈是语义判断，shell 不能代写；这里只负责把「收尾自检」变成结束时真的会发生的一次操作。
#   - 循环上限由 .cursor/hooks.json 的 loop_limit 控制（至少 3：一次门禁修复 + 一次反馈自检）。
# ============================================================
set -uo pipefail

ROOT="${CURSOR_PROJECT_DIR:-$(pwd)}"
RECENT_COMMIT_SEC="${AGENCY_RECENT_COMMIT_SEC:-900}"

INPUT="$(cat 2>/dev/null || true)"
FLAT="$(printf '%s' "$INPUT" | tr '\n' ' ')"

field_str() {
  printf '%s' "$FLAT" | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n 1
}

STATUS="$(field_str status)"
CONV="$(field_str conversation_id)"
TRANSCRIPT="$(field_str transcript_path)"
[ -n "$CONV" ] || CONV="none"

case "$STATUS" in
  aborted|error) exit 0;;
esac

emit_followup() {
  local msg="$1"
  local esc
  esc="$(printf '%s' "$msg" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{printf "%s\\n", $0}')"
  printf '{"followup_message":"%s"}\n' "$esc"
}

CHECK=""
if [ -f "$ROOT/.agency-check/check.sh" ]; then
  CHECK="$ROOT/.agency-check/check.sh"
elif [ -f "$ROOT/.ai/agency/scripts/check.sh" ]; then
  CHECK="$ROOT/.ai/agency/scripts/check.sh"
fi

dirty=0
recent_commit=0
if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  [ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ] && dirty=1
  ct="$(git -C "$ROOT" log -1 --format=%ct 2>/dev/null || true)"
  if [ -n "$ct" ]; then
    now="$(date +%s)"
    if [ $((now - ct)) -lt "$RECENT_COMMIT_SEC" ]; then
      recent_commit=1
    fi
  fi
fi

if [ -n "$CHECK" ] && [ "$dirty" -eq 1 ]; then
  RC=0
  OUT="$(bash "$CHECK" 2>&1)" || RC=$?
  if [ "$RC" -eq 1 ]; then
    emit_followup "增量门禁（agency check）发现违规，不能就这么结束。请先修复以下问题，再重新运行 agency check 确认清零：

$OUT

若确认是误报，把该行写进 agency-check.conf 关闭对应检查，或在此说明理由后重跑。"
    exit 0
  fi
fi

# 没有改动、也不是刚提交完，视为纯问答，不追加反馈自检。
[ "$dirty" -eq 1 ] || [ "$recent_commit" -eq 1 ] || exit 0

tsize=0
if [ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ]; then
  tsize="$(wc -c < "$TRANSCRIPT" | tr -d ' ')"
  if tail -n 1 "$TRANSCRIPT" | grep -q 'agency-feedback:'; then
    exit 0
  fi
fi

MARK_DIR="${TMPDIR:-/tmp}/agency-stop-feedback"
mkdir -p "$MARK_DIR"
safe_conv="$(printf '%s' "$CONV" | tr -c 'A-Za-z0-9_-' '_')"
MARK="$MARK_DIR/$safe_conv"
if [ -f "$MARK" ] && [ "$(cat "$MARK" 2>/dev/null)" = "$tsize" ]; then
  exit 0
fi

emit_followup "任务收尾还缺 agency-feedback 自检，不能就这么结束。请按 skills/agency-feedback/SKILL.md 检查本次是否有真实的规则缺口、过时、违反、Workflow 或 Context 问题。
- 有问题：直接运行 agency feedback（命令不存在时用规范库 scripts/feedback.sh）落盘，不要把命令丢给用户。
- 没有问题：不要写 feedback 文件，也不要写 rule_applied。
最后一行必须给出回执，确认自检已经发生：
agency-feedback: checked=yes recorded=<evolution/feedback/日期.md 或 none>"

printf '%s' "$tsize" > "$MARK"
exit 0
