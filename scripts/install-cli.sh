#!/usr/bin/env bash
# ============================================================
# install-cli.sh — 把 agency 命令安装到 PATH
#
# 用法：
#   ./scripts/install-cli.sh            # macOS/Linux：~/bin（存在时）或 ~/.local/bin
#   AGENCY_BIN=~/tools ./scripts/install-cli.sh   # 自定义目录
#
# Windows Git Bash 不创建只能在 Bash 里用的符号链接，而是执行
# scripts/install-cli.ps1，安装 agency.cmd 并写入当前用户 PATH。
# ============================================================
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

uname_s="$(uname -s 2>/dev/null || echo unknown)"
case "$uname_s" in
  MINGW*|MSYS*|CYGWIN*)
    echo "检测到 Windows Git Bash。"
    echo "Bash 符号链接不能在 PowerShell 和 CMD 里作为 agency 命令使用。"
    echo "将运行 scripts/install-cli.ps1："
    echo "  安装目录：%LOCALAPPDATA%\\Programs\\AI-Development-Agency\\bin\\agency.cmd"
    echo "  只修改当前用户 PATH，不修改系统 PATH，不需要管理员。"
    echo "  重复安装不会把同一目录追加第二次。"
    echo "安装结束后请新开一个终端，执行：agency version"
    if ! command -v powershell.exe >/dev/null 2>&1; then
      echo "未找到 powershell.exe。请在 PowerShell 中执行：" >&2
      echo "  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\\install-cli.ps1" >&2
      exit 1
    fi
    if ! command -v cygpath >/dev/null 2>&1; then
      echo "未找到 cygpath，无法把仓库路径转换成 Windows 路径。" >&2
      exit 1
    fi
    win_script="$(cygpath -w "$SCRIPT_DIR/install-cli.ps1")"
    if [ -n "${AGENCY_BIN:-}" ]; then
      win_bin="$(cygpath -w "$AGENCY_BIN")"
      powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$win_script" -BinDir "$win_bin"
    else
      powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$win_script"
    fi
    exit $?
    ;;
esac

TARGET_DIR="${AGENCY_BIN:-}"
if [ -z "$TARGET_DIR" ]; then
  if [ -d "$HOME/bin" ]; then TARGET_DIR="$HOME/bin"; else TARGET_DIR="$HOME/.local/bin"; fi
fi
mkdir -p "$TARGET_DIR"
ln -sf "$AGENCY_ROOT/scripts/agency.sh" "$TARGET_DIR/agency"
echo "✓ 已安装: $TARGET_DIR/agency -> $AGENCY_ROOT/scripts/agency.sh"
if [[ ":$PATH:" != *":$TARGET_DIR:"* ]]; then
  echo "⚠ PATH 尚未包含 $TARGET_DIR"
  echo "  临时使用:  export PATH=\"$TARGET_DIR:\$PATH\""
  echo "  永久使用:  将上面这行加入 ~/.zshrc 或 ~/.bashrc"
fi
echo "验证: agency version"
