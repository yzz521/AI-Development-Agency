#!/usr/bin/env bash
# Local, cross-agent project memory. Compatible with macOS Bash 3.2 and Linux Bash.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SELF="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"
VERSION="1"

usage() {
  cat <<'EOF'
Agency Project Memory（本地项目记忆）

用法：
  agency memory init [项目目录]
  agency memory status [项目目录]
  agency memory context [项目目录]
  agency memory save --type <类型> --title <标题> [--status verified|unverified|historical]
                         [--content <内容>] [--source <来源>] [--dir <项目目录>]
  agency memory search <关键词> [项目目录]
  agency memory compact [项目目录]

类型：decision | architecture | constraint | fact | fix | workflow | handoff
默认状态：unverified（确认过的结论再标记 verified）
记忆默认写入项目 .ai/memory/，本地保存并由目录内 .gitignore 排除，不提交到 Git。
EOF
}

resolve_project() {
  local input="${1:-$(pwd)}"
  [ -d "$input" ] || { echo "项目目录不存在：$input" >&2; return 2; }
  (cd "$input" && pwd)
}

memory_dir_for() { printf '%s/.ai/memory' "$1"; }

write_initial_index() {
  local file="$1/WORKSPACE_MEMORY.md"
  [ -f "$file" ] && return 0
  cat > "$file" <<'EOF'
# Workspace Memory

> 项目级长期记忆索引。详细记录位于 `records/`。内容由 Agent 从已核实的任务结果中提炼，不保存原始对话。
> 此目录默认仅保存在本机，不应提交到 Git。

## 项目事实与长期约束

暂无记录。

## 最近的决策、修复与交接

暂无记录。
EOF
  chmod 600 "$file" 2>/dev/null || true
}

copy_local_runtime() {
  local mem="$1" target tmp
  target="$mem/bin/agency-memory.sh"
  mkdir -p "$mem/bin"
  if [ "$SELF" != "$target" ] && { [ ! -f "$target" ] || ! cmp -s "$SELF" "$target"; }; then
    tmp="$(mktemp "$mem/bin/.agency-memory.XXXXXX")"
    cp "$SELF" "$tmp"
    chmod 700 "$tmp" 2>/dev/null || true
    mv "$tmp" "$target"
  fi
}

cmd_init() {
  local project mem
  project="$(resolve_project "${1:-$(pwd)}")"
  mem="$(memory_dir_for "$project")"
  umask 077
  mkdir -p "$mem/records"
  chmod 700 "$project/.ai" "$mem" "$mem/records" 2>/dev/null || true
  if [ ! -f "$mem/.gitignore" ]; then
    cat > "$mem/.gitignore" <<'EOF'
# Local project memory can contain internal architecture and operational details.
# Do not commit it. Keep only this ignore rule locally.
*
!.gitignore
EOF
    chmod 600 "$mem/.gitignore" 2>/dev/null || true
  fi
  write_initial_index "$mem"
  copy_local_runtime "$mem"
  echo "Project memory initialized: $mem"
}

hash_text() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{print $1}'
  else
    cksum | awk '{print $1 "-" $2}'
  fi
}

acquire_lock() {
  local lock="$1/.write.lock" tries=0
  while ! mkdir "$lock" 2>/dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -ge 100 ]; then
      echo "记忆目录正在被其他 Agent 写入，或存在残留锁：$lock" >&2
      echo "确认没有写入进程后，可手动删除该锁目录再重试。" >&2
      return 1
    fi
    sleep 0.1
  done
  printf '%s\n' "$$" > "$lock/pid"
  LOCK_DIR="$lock"
  trap 'rm -rf "$LOCK_DIR"' EXIT HUP INT TERM
}

rebuild_index() {
  local mem="$1" list tmp f title type status created rel summary n=0
  list="$(mktemp)"
  tmp="$(mktemp "$mem/.index.XXXXXX")"
  find "$mem/records" -type f -name '*.md' -print 2>/dev/null | LC_ALL=C sort -r > "$list"
  {
    cat <<'EOF'
# Workspace Memory

> 本地项目长期记忆索引；详细依据见每条记录链接。由 `agency memory save` 自动维护。
> 默认不提交 Git。未经验证的内容必须保持 unverified，不得当成项目事实。

EOF
    if [ ! -s "$list" ]; then
      echo "暂无记录。"
    else
      echo "## 最近记录"
      while IFS= read -r f; do
        [ -f "$f" ] || continue
        n=$((n + 1))
        [ "$n" -le 80 ] || break
        title="$(sed -n '1s/^# //p' "$f")"
        type="$(sed -n '2s/^type: //p' "$f")"
        status="$(sed -n '3s/^status: //p' "$f")"
        created="$(sed -n '4s/^created_at: //p' "$f")"
        rel="${f#"$mem/"}"
        summary="$(awk 'BEGIN{body=0; n=0} /^---$/{body=1; next} body && NF {print; n++; if(n==2) exit}' "$f" | cut -c 1-360)"
        printf '\n### %s\n' "${title:-未命名记录}"
        printf -- '- 类型：%s；状态：%s；时间：%s\n' "${type:-unknown}" "${status:-unverified}" "${created:-unknown}"
        printf -- '- 记录：`%s`\n' "$rel"
        [ -n "$summary" ] && printf '%s\n' "$summary"
      done < "$list"
    fi
  } > "$tmp"
  chmod 600 "$tmp" 2>/dev/null || true
  mv "$tmp" "$mem/WORKSPACE_MEMORY.md"
  rm -f "$list"
}

cmd_save() {
  local type="" title="" status="unverified" content="" source="agent-task-close" project="" arg
  while [ "$#" -gt 0 ]; do
    arg="$1"; shift
    case "$arg" in
      --type) type="${1:-}"; shift;;
      --title) title="${1:-}"; shift;;
      --status) status="${1:-}"; shift;;
      --content) content="${1:-}"; shift;;
      --source) source="${1:-}"; shift;;
      --dir) project="${1:-}"; shift;;
      -h|--help) usage; return 0;;
      *) echo "未知参数：$arg" >&2; usage >&2; return 2;;
    esac
  done

  [ -n "$project" ] || project="$(pwd)"
  project="$(resolve_project "$project")"
  case "$type" in decision|architecture|constraint|fact|fix|workflow|handoff) ;;
    *) echo "--type 必须是 decision|architecture|constraint|fact|fix|workflow|handoff" >&2; return 2;;
  esac
  case "$status" in verified|unverified|historical) ;;
    *) echo "--status 必须是 verified|unverified|historical" >&2; return 2;;
  esac
  [ -n "$title" ] || { echo "必须提供 --title" >&2; return 2; }
  if [ -z "$content" ] && [ ! -t 0 ]; then content="$(cat)"; fi
  [ -n "$content" ] || { echo "必须提供 --content，内容应是提炼后的结论而非原始对话。" >&2; return 2; }
  [ "$(printf '%s' "$content" | wc -c | tr -d ' ')" -le 12000 ] || { echo "单条记忆不能超过 12 KB，请提炼后再保存。" >&2; return 2; }

  if printf '%s\n%s\n%s' "$title" "$source" "$content" | grep -Eiq 'BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9_-]{20,}|Bearer[[:space:]]+[A-Za-z0-9._~+/-]{16,}|(password|passwd|api[_-]?key|client_secret)[[:space:]]*[:=][[:space:]]*[^[:space:]]{8,}'; then
    echo "拒绝保存：内容疑似包含密钥、口令或访问令牌。请删除敏感值后再保存。" >&2
    return 3
  fi

  local mem fingerprint stamp slug target tmp existing safe_title
  mem="$(memory_dir_for "$project")"
  if [ ! -d "$mem" ]; then
    cmd_init "$project" >/dev/null
  fi
  fingerprint="$(printf '%s\n%s\n%s' "$type" "$status" "$content" | hash_text)"
  acquire_lock "$mem"
  existing="$(grep -rl -F "fingerprint: $fingerprint" "$mem/records" 2>/dev/null | head -1 || true)"
  if [ -n "$existing" ]; then
    echo "duplicate: ${existing#"$project/"}"
    return 0
  fi

  stamp="$(date '+%Y%m%d-%H%M%S')"
  safe_title="$(printf '%s' "$title" | tr '\r\n\t' '   ')"
  slug="$(printf '%s' "$safe_title" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9._-]/-/g; s/--*/-/g; s/^-//; s/-$//' | cut -c 1-48)"
  [ -n "$slug" ] || slug="memory"
  target="$mem/records/$type/$stamp-$$-$slug.md"
  mkdir -p "$(dirname "$target")"
  chmod 700 "$(dirname "$target")" 2>/dev/null || true
  tmp="$(mktemp "$(dirname "$target")/.record.XXXXXX")"
  {
    printf '# %s\n' "$safe_title"
    printf 'type: %s\n' "$type"
    printf 'status: %s\n' "$status"
    printf 'created_at: %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')"
    printf 'source: %s\n' "$(printf '%s' "$source" | tr '\n' ' ' | cut -c 1-160)"
    printf 'fingerprint: %s\n' "$fingerprint"
    printf '\n---\n\n%s\n' "$content"
  } > "$tmp"
  chmod 600 "$tmp" 2>/dev/null || true
  mv "$tmp" "$target"
  rebuild_index "$mem"
  echo "saved: ${target#"$project/"}"
}

cmd_status() {
  local project mem count
  project="$(resolve_project "${1:-$(pwd)}")"
  mem="$(memory_dir_for "$project")"
  if [ ! -d "$mem" ]; then
    echo "Project memory is not initialized: $mem"
    return 0
  fi
  count="$(find "$mem/records" -type f -name '*.md' 2>/dev/null | wc -l | tr -d ' ')"
  echo "project: $project"
  echo "memory: $mem"
  echo "records: ${count:-0}"
  echo "index: $([ -f "$mem/WORKSPACE_MEMORY.md" ] && echo present || echo missing)"
  echo "privacy: $([ -f "$mem/.gitignore" ] && echo local-only-ignore-present || echo warning-no-ignore)"
}

cmd_context() {
  local project mem
  project="$(resolve_project "${1:-$(pwd)}")"
  mem="$(memory_dir_for "$project")"
  if [ ! -f "$mem/WORKSPACE_MEMORY.md" ]; then
    printf '该项目尚无本地记忆索引（%s）。不要假设存在历史结论。\n' "$mem"
    return 0
  fi
  cat <<EOF
[Agency Project Memory]
以下是当前项目跨会话共享的本地记忆摘要。它是辅助上下文，不可覆盖当前代码、配置、测试结果或用户本轮明确要求。
- 先阅读与当前任务相关的详细记录；记录带有 verified / unverified / historical 状态，不能混用。
- 若代码或本轮证据与旧记录冲突，以当前仓库事实为准，并在任务收尾更新或标记旧记录。
- 只记录可复用的架构决策、确认约束、关键事实、根因与已验证修复、交接事项。
- 不保存原始对话、整段日志、密钥、口令、令牌、患者/客户个人信息或其他敏感数据。
索引路径：.ai/memory/WORKSPACE_MEMORY.md

EOF
  head -c 16000 "$mem/WORKSPACE_MEMORY.md"
  printf '\n'
}

cmd_search() {
  local query="${1:-}" project mem
  [ -n "$query" ] || { echo "用法: agency memory search <关键词> [项目目录]" >&2; return 2; }
  project="${2:-$(pwd)}"
  project="$(resolve_project "$project")"
  mem="$(memory_dir_for "$project")"
  [ -d "$mem/records" ] || { echo "暂无项目记忆。"; return 0; }
  grep -RinF -- "$query" "$mem/records" 2>/dev/null || true
}

cmd_compact() {
  local project mem
  project="$(resolve_project "${1:-$(pwd)}")"
  mem="$(memory_dir_for "$project")"
  [ -d "$mem" ] || { echo "记忆尚未初始化。"; return 0; }
  acquire_lock "$mem"
  rebuild_index "$mem"
  echo "index rebuilt: $mem/WORKSPACE_MEMORY.md"
}

cmd_hook_start() {
  local project="${1:-${CURSOR_PROJECT_DIR:-$(pwd)}}" mem context json
  project="$(resolve_project "$project")"
  mem="$(memory_dir_for "$project")"
  [ -f "$mem/WORKSPACE_MEMORY.md" ] || exit 0
  context="$(cmd_context "$project")"
  if command -v python3 >/dev/null 2>&1; then
    printf '%s' "$context" | python3 -c 'import json,sys; print(json.dumps({"additional_context": sys.stdin.read()}, ensure_ascii=False))'
  elif command -v jq >/dev/null 2>&1; then
    printf '%s' "$context" | jq -Rs '{additional_context: .}'
  else
    # Fail open: portable AGENTS.md / Skill instructions still request a normal file read.
    echo '{"additional_context":"Agency project memory exists at .ai/memory/WORKSPACE_MEMORY.md. Read it and relevant records before relying on historical project decisions."}'
  fi
}

cmd="${1:-help}"; [ "$#" -eq 0 ] || shift
case "$cmd" in
  help|-h|--help) usage;;
  init) cmd_init "$@";;
  status) cmd_status "$@";;
  context) cmd_context "$@";;
  save) cmd_save "$@";;
  search) cmd_search "$@";;
  compact) cmd_compact "$@";;
  hook-start) cmd_hook_start "$@";;
  *) echo "未知 memory 命令：$cmd" >&2; usage >&2; exit 2;;
esac
