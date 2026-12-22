#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT_DIR=""
WITH_GATE=0
for arg in "$@"; do
  case "$arg" in
    --with-gate|--gate) WITH_GATE=1;;
    -h|--help) echo "用法: $0 <项目目录> [--with-gate]"; exit 0;;
    -*) echo "错误：未知参数 $arg" >&2; exit 1;;
    *) if [ -n "$PROJECT_DIR" ]; then echo "错误：只能指定一个项目目录" >&2; exit 1; fi; PROJECT_DIR="$arg";;
  esac
done
[ -n "$PROJECT_DIR" ] || PROJECT_DIR="$(pwd)"
PROJECT_DIR="$(cd "$PROJECT_DIR" 2>/dev/null && pwd)" || { echo "错误：项目目录不存在：$PROJECT_DIR" >&2; exit 1; }
[ "$PROJECT_DIR" = "$AGENCY_ROOT" ] && { echo "错误：不能初始化 AI-Development-Agency 自己"; exit 1; }

# 软链接建在 .ai/ 里，相对路径必须从 .ai/ 起算；项目可位于 workspace 任意深度（init-all.sh RECURSIVE=1）
# 纯参数展开实现，不依赖 here-string / 临时文件，兼容 bash 3.2
relpath() {
  local from="$1" to="$2" up=""
  while [ "$from" != "/" ]; do
    case "$to" in
      "$from"/*) printf '%s' "${up}${to#"$from"/}"; return 0;;
      "$from")   printf '%s' "${up%/}"; return 0;;
    esac
    from="${from%/*}"; [ -n "$from" ] || from="/"
    up="../$up"
  done
  printf '%s' "${up}${to#/}"
}

# agency: Windows 上 Git Bash 的 ln 对中文路径可能 ENOENT。失败时用 PowerShell 建绝对符号链接。
# 升级路径：Git Bash 的 ln 能稳定处理该路径后，删掉 MINGW 分支，只留相对链接。
link_agency() {
  local target="$1" link="$2" spec win_spec
  case "$(uname -s 2>/dev/null || echo unknown)" in
    MINGW*|MSYS*|CYGWIN*) ;;
    *) ln -s "$target" "$link"; return ;;
  esac
  if ln -s "$target" "$link" 2>/dev/null; then
    return 0
  fi
  spec="$(mktemp)"
  win_spec="$(cygpath -w "$spec")"
  {
    cygpath -w "$link"
    cygpath -w "$AGENCY_ROOT"
  } > "$spec"
  if AGENCY_LINK_SPEC="$win_spec" powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '$lines = Get-Content -LiteralPath $env:AGENCY_LINK_SPEC -Encoding UTF8; New-Item -ItemType SymbolicLink -LiteralPath $lines[0].Trim() -Target $lines[1].Trim() | Out-Null'; then
    rm -f "$spec"
    return 0
  fi
  rm -f "$spec"
  echo "错误：无法创建符号链接 $link -> $AGENCY_ROOT" >&2
  return 1
}

# Install Agency-managed Cursor subagents into the workspace root.
# Cursor discovers project subagents only from <workspaceRoot>/.cursor/agents.
# Preserve user-owned files; refresh only files carrying the Agency marker.
install_cursor_agents() {
  local source_dir="$AGENCY_ROOT/.cursor/agents"
  local target_dir="$PROJECT_DIR/.cursor/agents"
  local source_file target_file name
  [ -d "$source_dir" ] || return 0
  mkdir -p "$target_dir"
  for source_file in "$source_dir"/*.md; do
    [ -f "$source_file" ] || continue
    name="$(basename "$source_file")"
    target_file="$target_dir/$name"
    if [ ! -e "$target_file" ]; then
      cp "$source_file" "$target_file"
      echo "✓ 安装 Cursor 子 Agent：.cursor/agents/$name"
    elif grep -q 'agency-managed: cursor-agent' "$target_file"; then
      cp "$source_file" "$target_file"
      echo "✓ 更新 Agency 管理的 Cursor 子 Agent：.cursor/agents/$name"
    else
      echo "提示：保留已有自定义 Agent：.cursor/agents/$name（如需 Agency 版本，请手工合并）"
    fi
  done
}

AI_DIR="$PROJECT_DIR/.ai"; LINK_PATH="$AI_DIR/agency"; REL="$(relpath "$AI_DIR" "$AGENCY_ROOT")"
mkdir -p "$AI_DIR"
echo "==> 初始化项目：$PROJECT_DIR"
if [ -L "$LINK_PATH" ]; then
  CURRENT="$(readlink "$LINK_PATH")"
  if [ "$CURRENT" != "$REL" ]; then rm "$LINK_PATH"; link_agency "$REL" "$LINK_PATH"; echo "✓ 修复 .ai/agency -> $REL"; else echo "✓ .ai/agency 已正确指向当前 Agency"; fi
elif [ -e "$LINK_PATH" ]; then
  echo "错误：$LINK_PATH 已存在且不是软链接，请手工处理"; exit 1
else
  link_agency "$REL" "$LINK_PATH"; echo "✓ 创建 .ai/agency -> $REL"
fi
# 不要在这里先复制模板再 install：detect_stack 会读 AGENTS.md 兜底，
# 而模板罗列了全部技术栈示例（连"检测技术栈：java,vue,..."这行都在），
# 先复制会让首次 init 的技术栈永远检测成全量，摘要失去裁剪意义。
# route.sh --install 自己会创建 AGENTS.md 并写入路由段，顺序交给它即可。
if [ -f "$PROJECT_DIR/AGENTS.md" ]; then
  echo "✓ 已存在 AGENTS.md，不覆盖正文（路由段由下一步刷新）"
fi
"$SCRIPT_DIR/route.sh" --install "$PROJECT_DIR"

install_cursor_agents

# 门禁会 git config core.hooksPath 并写入 CI，属于"改变提交行为"的强制项，
# 因此不默认绑进 init——但给了 --with-gate 一键装全，避免"以为装完了其实没门禁"。
if [ "$WITH_GATE" = "1" ]; then
  echo
  "$SCRIPT_DIR/check.sh" --install "$PROJECT_DIR"
else
  echo "提示：门禁未安装。补装请跑 agency check --install（只卡增量），或用 agency init --with-gate 一步到位。"
fi
echo "完成：$PROJECT_DIR"
