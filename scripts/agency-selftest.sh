#!/usr/bin/env bash
# 防止 agency CLI 再次出现帮助文本误执行、参数丢失和 Shell 语法回归。
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CLI="$SCRIPT_DIR/agency.sh"

PASS=0
FAIL=0
ok() { echo "✓ $1"; PASS=$((PASS+1)); }
fail() { echo "✗ $1" >&2; FAIL=$((FAIL+1)); }

echo "== Agency CLI regression self-test =="

# 1. 帮助区域只能包含注释，避免示例命令被 Bash 当作顶层命令执行。
if awk '
  /^# 用法：$/ { in_usage=1; next }
  in_usage && /^# ===/ { found_end=1; exit }
  in_usage && /^[[:space:]]*$/ { next }
  in_usage && !/^[[:space:]]*#/ { print "未注释的帮助文本: " NR ": " $0; bad=1 }
  END { if (!found_end) { print "未找到帮助区域结束标记"; bad=1 } exit bad }
' "$CLI"; then
  ok "CLI 帮助区域全部为注释"
else
  fail "CLI 帮助区域存在可执行文本或结构异常"
fi

# 2. agency.sh 顶层不得出现裸 agency 命令，防止脚本启动时递归调用自身。
if grep -nE '^[[:space:]]*agency([[:space:]]|$)' "$CLI"; then
  fail "agency.sh 存在未注释的裸 agency 命令"
else
  ok "agency.sh 不含顶层裸 agency 命令"
fi

# 3. init 分发和 cmd_init 必须完整透传参数。
if grep -Eq '^[[:space:]]*init\)[[:space:]]+cmd_init "\$@"' "$CLI"; then
  ok "init 命令分发完整透传参数"
else
  fail 'init 命令分发未使用 cmd_init "$@"'
fi

if grep -Eq 'init-project\.sh" "\$@"' "$CLI"; then
  ok 'cmd_init 完整透传参数到 init-project.sh'
else
  fail 'cmd_init 未将 "$@" 完整传递给 init-project.sh'
fi

# 4. 增量 sync 命令：CLI 必须公开并透传到路由安装器。
if grep -q 'agency sync \[dir\]' "$CLI" \
  && grep -q 'cmd_sync()' "$CLI" \
  && grep -Eq 'sync\)[[:space:]]+cmd_sync "\$@"' "$CLI" \
  && grep -q -- '--supplement' "$SCRIPT_DIR/route.sh" \
  && grep -q 'agency_install_missing_dir' "$SCRIPT_DIR/managed-resource.sh" \
  && grep -q 'agency_install_missing_cursor_agents' "$SCRIPT_DIR/managed-resource.sh"; then
  ok "agency sync 增量补充命令 wiring"
else
  fail "agency sync 增量补充命令 wiring 不完整"
fi

# 4. 检查 scripts/ 下所有 Shell 脚本语法（兼容 macOS 自带 Bash 3.2）。
syntax_bad=0
syntax_count=0
while IFS= read -r file; do
  syntax_count=$((syntax_count+1))
  if ! bash -n "$file" 2> /tmp/agency-shell-syntax.err; then
    fail "Shell 语法错误: ${file#$AGENCY_ROOT/}"
    cat /tmp/agency-shell-syntax.err >&2
    syntax_bad=$((syntax_bad+1))
  fi
done < <(find "$SCRIPT_DIR" -type f -name '*.sh' -print)

if [ "$syntax_bad" -eq 0 ]; then
  ok "Shell 语法检查通过（$syntax_count 个脚本）"
else
  fail "$syntax_bad/$syntax_count 个 Shell 脚本存在语法错误"
fi
rm -f /tmp/agency-shell-syntax.err

# 5. Windows 启动器只转发到 agency.sh，不复制业务命令。
if [ -f "$SCRIPT_DIR/agency.cmd" ] && grep -q 'agency.sh' "$SCRIPT_DIR/agency.cmd" && grep -q 'git-scm.com/download/win' "$SCRIPT_DIR/agency.cmd"; then
  ok "agency.cmd 转发到 agency.sh，并提示安装 Git Bash"
else
  fail "agency.cmd 缺少启动器或 Git Bash 安装提示"
fi
if [ -f "$SCRIPT_DIR/install-cli.ps1" ] \
  && grep -q 'LOCALAPPDATA' "$SCRIPT_DIR/install-cli.ps1" \
  && grep -F -q 'Programs\AI-Development-Agency\bin' "$SCRIPT_DIR/install-cli.ps1" \
  && grep -q 'RegistryValueOptions]::DoNotExpandEnvironmentNames' "$SCRIPT_DIR/install-cli.ps1" \
  && grep -q 'ShowBashMissing' "$SCRIPT_DIR/install-cli.ps1" \
  && grep -q 'invoke-agency.ps1' "$SCRIPT_DIR/install-cli.ps1" \
  && [ -f "$SCRIPT_DIR/invoke-agency.ps1" ] \
  && ! grep -q 'cmd_init' "$SCRIPT_DIR/install-cli.ps1"; then
  ok "install-cli.ps1 安装到用户目录且不复制业务命令"
else
  fail "install-cli.ps1 缺少用户 PATH 安装或混入了业务命令"
fi
win_line="$(grep -n 'MINGW' "$SCRIPT_DIR/install-cli.sh" | head -1 | cut -d: -f1)"
ln_line="$(grep -n 'ln -sf' "$SCRIPT_DIR/install-cli.sh" | head -1 | cut -d: -f1)"
if [ -n "$win_line" ] && [ -n "$ln_line" ] && [ "$win_line" -lt "$ln_line" ]; then
  ok "Windows Git Bash 安装在创建 Unix 符号链接之前返回"
else
  fail "install-cli.sh 的 Windows 分支没有挡在 ln -sf 之前"
fi
if [ -f "$SCRIPT_DIR/win-cli-selftest.ps1" ] \
  && grep -q 'AGENCY_SKIP_BASH_SEARCH' "$SCRIPT_DIR/win-cli-selftest.ps1" \
  && grep -q 'memory save' "$SCRIPT_DIR/win-cli-selftest.ps1" \
  && grep -q 'agency init' "$SCRIPT_DIR/win-cli-selftest.ps1" \
  && grep -q 'powershell.exe' "$SCRIPT_DIR/win-cli-selftest.ps1" \
  && grep -q 'pwsh' "$SCRIPT_DIR/win-cli-selftest.ps1"; then
  ok "Windows CLI 自测覆盖 Bash 缺失、init、memory 和两种 PowerShell"
else
  fail "win-cli-selftest.ps1 缺少 Windows 场景"
fi
if grep -q 'windows-latest' "$AGENCY_ROOT/.github/workflows/validate.yml" \
  && grep -q 'win-cli-selftest.ps1' "$AGENCY_ROOT/.github/workflows/validate.yml"; then
  ok "GitHub Actions 包含 windows-latest CLI 自测"
else
  fail "validate workflow 没有 windows-latest CLI 自测"
fi

# 8. Evaluation / Evidence CLI wiring
if grep -q 'cmd_evidence()' "$CLI" \
  && grep -q 'cmd_evaluate()' "$CLI" \
  && grep -Eq 'evidence\)[[:space:]]+cmd_evidence' "$CLI" \
  && grep -Eq 'evaluate\)[[:space:]]+cmd_evaluate' "$CLI" \
  && [ -x "$SCRIPT_DIR/evidence.sh" ] \
  && [ -x "$SCRIPT_DIR/evaluate.sh" ] \
  && [ -x "$SCRIPT_DIR/agent-policy-check.sh" ]; then
  ok "Evaluation / Evidence CLI wiring"
else
  fail "Evaluation / Evidence CLI wiring is incomplete"
fi
echo
echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
