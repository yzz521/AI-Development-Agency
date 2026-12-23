#!/usr/bin/env bash
# Cursor stop hook:
#   1. 有未提交改动时先跑增量门禁，FAIL 则要求修复；
#   2. 对刚完成的研发任务，统一检查 agency-feedback 与 agency-memory 两类收尾回执。
#
# Shell 只负责触发；规则反馈和项目记忆的语义判断由 Agent 完成。
# 不保存原始 transcript，不从对话文本中自动猜测项目事实。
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
  CHECK_FINGERPRINT="$(
    {
      git -C "$ROOT" diff --binary HEAD 2>/dev/null || git -C "$ROOT" diff --binary
      git -C "$ROOT" ls-files --others --exclude-standard -z 2>/dev/null |
        while IFS= read -r -d '' rel; do
          [ -f "$ROOT/$rel" ] || continue
          printf 'UNTRACKED:%s\n' "$rel"
          cksum "$ROOT/$rel"
        done
    } | cksum | awk '{print $1 ":" $2}'
  )"
  ROOT_KEY="$(printf '%s' "$ROOT" | cksum | awk '{print $1}')"
  CACHE_DIR="${TMPDIR:-/tmp}/agency-stop-check"
  mkdir -p "$CACHE_DIR"
  CACHE_FILE="$CACHE_DIR/$ROOT_KEY"
  FAIL_CACHE_FILE="$CACHE_DIR/$ROOT_KEY.fail"
  if [ -f "$CACHE_FILE" ] && [ "$(cat "$CACHE_FILE" 2>/dev/null)" = "$CHECK_FINGERPRINT" ]; then
    echo "[agency-stop] 当前工作区状态已通过增量门禁，跳过重复扫描。" >&2
  elif [ -f "$FAIL_CACHE_FILE" ] && [ "$(cat "$FAIL_CACHE_FILE" 2>/dev/null)" = "$CHECK_FINGERPRINT" ]; then
    # 同一份代码快照已经检查失败；Agent 尚未改变工作区时，不再重复启动昂贵扫描。
    # 首轮 followup 已包含具体 FAIL 行，后续只提醒基于已有结果修复。
    echo "[agency-stop] 当前工作区状态此前已检查失败，跳过相同快照的重复扫描。" >&2
    emit_followup "当前工作区与上一轮门禁失败时完全相同，之前报告的违规尚未通过代码变更解决。请根据上一轮列出的 FAIL 项修复代码；不要重复运行相同检查，也不要通过关闭规则绕过门禁。"
    exit 0
  else
    LOCK_DIR="$CACHE_DIR/$ROOT_KEY.lock"
    if ! mkdir "$LOCK_DIR" 2>/dev/null; then
      LOCK_PID="$(cat "$LOCK_DIR/pid" 2>/dev/null || true)"
      if [ -n "$LOCK_PID" ] && kill -0 "$LOCK_PID" 2>/dev/null; then
        emit_followup "当前项目的 agency check 已有另一个 Stop Hook 正在执行。请等待该检查完成，不要并行重复扫描。"
        exit 0
      fi
      rm -rf "$LOCK_DIR"
      if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        emit_followup "当前项目的 agency check 正在启动，暂时无法取得检查锁。请稍后重试。"
        exit 0
      fi
    fi
    printf '%s\n' "$$" > "$LOCK_DIR/pid"
    trap 'rm -rf "$LOCK_DIR" 2>/dev/null || true' EXIT HUP INT TERM
    echo "[agency-stop] 开始增量门禁；相同工作区状态通过后会缓存结果，避免重复扫描。" >&2
    RC=0
    OUT="$(bash "$CHECK" 2>&1)" || RC=$?
    if [ "$RC" -eq 0 ]; then
      printf '%s' "$CHECK_FINGERPRINT" > "$CACHE_FILE"
      rm -f "$FAIL_CACHE_FILE"
    elif [ "$RC" -eq 1 ]; then
      # 缓存失败快照而非失败内容：不把源代码片段长期写入临时目录。
      # 工作区指纹变化后会自动重新扫描；相同指纹则复用上一轮已发送给 Agent 的 FAIL 结果。
      printf '%s' "$CHECK_FINGERPRINT" > "$FAIL_CACHE_FILE"
      emit_followup "增量门禁（agency check）发现违规，不能就这么结束。请先修复以下问题，再重新运行 agency check 确认清零：

$OUT

若确认是误报，把该行写进 agency-check.conf 关闭对应检查，或说明理由后重跑。"
      exit 0
    else
      emit_followup "增量门禁执行异常（退出码 $RC），检查未能完成。请查看以下诊断并重跑：

$OUT"
      exit 0
    fi
  fi
fi

# 没有改动、也不是刚提交完，视为纯问答，不追加研发收尾自检。
[ "$dirty" -eq 1 ] || [ "$recent_commit" -eq 1 ] || exit 0

tsize=0
tail_text=""
if [ -n "$TRANSCRIPT" ] && [ -f "$TRANSCRIPT" ]; then
  tsize="$(wc -c < "$TRANSCRIPT" | tr -d ' ')"
  tail_text="$(tail -n 12 "$TRANSCRIPT" 2>/dev/null || true)"
fi

feedback_done=0
memory_done=0
printf '%s' "$tail_text" | grep -q 'agency-feedback: checked=yes' && feedback_done=1
printf '%s' "$tail_text" | grep -q 'agency-memory: checked=yes' && memory_done=1
memory_cli="$ROOT/.ai/memory/bin/agency-memory.sh"
memory_enabled=0
[ -x "$memory_cli" ] && memory_enabled=1

need_feedback=0
need_memory=0
[ "$feedback_done" -eq 1 ] || need_feedback=1
[ "$memory_enabled" -eq 1 ] && [ "$memory_done" -eq 0 ] && need_memory=1
[ "$need_feedback" -eq 1 ] || [ "$need_memory" -eq 1 ] || exit 0

MARK_DIR="${TMPDIR:-/tmp}/agency-stop-feedback"
mkdir -p "$MARK_DIR"
safe_conv="$(printf '%s' "$CONV" | tr -c 'A-Za-z0-9_-' '_')"
MARK="$MARK_DIR/$safe_conv"
if [ -f "$MARK" ] && [ "$(cat "$MARK" 2>/dev/null)" = "$tsize" ]; then
  exit 0
fi

msg="本轮研发任务结束前，还缺少以下收尾检查。请你自己完成，不要让用户运行命令："
if [ "$need_feedback" -eq 1 ]; then
  msg="$msg

1. Agency 规则反馈：按 skills/agency-feedback/SKILL.md 检查是否有真实规则缺口、过时、违反或 Workflow / Context 问题。有问题就由 Agent 自行 agency feedback 落盘；没有问题不写反馈。最后给出 agency-feedback: checked=yes recorded=<路径|none>。"
fi
if [ "$need_memory" -eq 1 ]; then
  msg="$msg

2. 项目长期记忆：按 skills/agency-memory/SKILL.md 回看本轮变更、验证结果和用户确认事项。只沉淀未来任务可复用的架构决策、约束、事实、已验证修复或交接；不要保存原始对话、日志、密钥、令牌、患者/客户信息。确有新知识时，直接调用 agency memory save；没有新知识就不写记录。最后给出 agency-memory: checked=yes saved=<.ai/memory/records/...md|none>。"
fi
msg="$msg

两项检查各自给出准确回执；回执必须是最终回复的最后两行，不能声称未发生的写入。"
emit_followup "$msg"
printf '%s' "$tsize" > "$MARK"
exit 0
