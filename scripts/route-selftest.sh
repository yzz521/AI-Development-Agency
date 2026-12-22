#!/usr/bin/env bash
# 规范路由自测：不依赖业务仓库，只验证匹配与摘要抽取。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ROUTE="$ROOT/scripts/route.sh"
fail() { echo "FAIL: $*" >&2; exit 1; }
assert_has() { printf '%s\n' "$1" | grep -q "$2" || fail "missing [$2] in output"; }
assert_no() { printf '%s\n' "$1" | grep -q "$2" && fail "unexpected [$2] in output" || true; }

chmod +x "$ROUTE"

out="$("$ROUTE" --dir "$ROOT" --task "x" --files Foo.java --stack java)"
assert_has "$out" "rules/java.md"
assert_has "$out" "java-developer"
assert_has "$out" "agency-route: matched=core,java"
assert_has "$out" "opened=suggest:"
assert_has "$out" "Controller 接收完整 DTO"
assert_no "$out" "rules/react.md"
assert_no "$out" "rules/vue.md"

out="$("$ROUTE" --dir "$ROOT" --task "x" --files App.vue --stack vue)"
assert_has "$out" "rules/vue.md"
assert_has "$out" "vue-developer"
assert_no "$out" "rules/java.md"

out="$("$ROUTE" --dir "$ROOT" --task "x" --files src/main/resources/application-prod.yml --stack java)"
assert_has "$out" "spring-boot-configuration.md"

out="$("$ROUTE" --dir "$ROOT" --task "给医保审核加 DRG 分组查询" --files Foo.java --stack java,healthcare)"
assert_has "$out" "rules/healthcare.md"
assert_has "$out" "rules/java.md"
assert_has "$out" "risk: L3"

out="$("$ROUTE" --dir "$ROOT" --task "修一个 NPE bug" --stack java)"
assert_has "$out" "matched: core,bug,java"
assert_has "$out" "bug-fixing.md"

out="$("$ROUTE" --dir "$ROOT" --task "无关闲聊" --stack java)"
assert_has "$out" "rules/global.md"
assert_has "$out" "rules/java.md"
assert_no "$out" "rules/git.md"

out="$("$ROUTE" --dir "$ROOT" --task "统一 commit message 和分支命名" --stack java)"
assert_has "$out" "rules/git.md"
assert_has "$out" "agency-route: matched=core,git,java"

# 二次 install 不得因路由段里出现 Vue/React 字样而把全栈摘要写进去
tmp="$(mktemp -d)"
echo '<project></project>' > "$tmp/pom.xml"
printf '%s\n' '# demo' '后端：Java Spring Boot' > "$tmp/AGENTS.md"
"$ROUTE" --install "$tmp" >/dev/null
"$ROUTE" --install "$tmp" >/dev/null
grep -q '^### rules/java.md$' "$tmp/AGENTS.md" || { rm -rf "$tmp"; fail "install 未写入 java 摘要"; }
grep -q '^### rules/git.md$' "$tmp/AGENTS.md" || { rm -rf "$tmp"; fail "java 项目也应写入 git 摘要（stack=any）"; }
[ -f "$tmp/.agents/skills/git-commit/SKILL.md" ] || { rm -rf "$tmp"; fail "install 未写入 git-commit 技能"; }
[ -f "$tmp/.ai/memory/WORKSPACE_MEMORY.md" ] || { rm -rf "$tmp"; fail "install 未初始化项目记忆"; }
[ -f "$tmp/.ai/memory/bin/agency-memory.sh" ] || { rm -rf "$tmp"; fail "install 未部署本地记忆 CLI"; }
[ -f "$tmp/.agents/skills/agency-memory/SKILL.md" ] || { rm -rf "$tmp"; fail "install 未写入 agency-memory 技能"; }
git -C "$tmp" init -q
git -C "$tmp" check-ignore -q .ai/memory/WORKSPACE_MEMORY.md || { rm -rf "$tmp"; fail "项目记忆未默认排除 Git"; }
if grep -q '^### rules/react.md$' "$tmp/AGENTS.md"; then rm -rf "$tmp"; fail "java 项目不该写入 react 摘要"; fi
if grep -q '^### rules/vue.md$' "$tmp/AGENTS.md"; then rm -rf "$tmp"; fail "java 项目不该写入 vue 摘要"; fi
grep -q '检测技术栈：java$' "$tmp/AGENTS.md" || { rm -rf "$tmp"; fail "二次 install 技术栈被路由段污染"; }
grep -q 'agency-pin:begin' "$tmp/AGENTS.md" || { rm -rf "$tmp"; fail "install 未写入钉死段"; }
pin_n="$(grep -n 'agency-pin:begin' "$tmp/AGENTS.md" | head -1 | cut -d: -f1)"
rt_n="$(grep -n 'agency-router:begin' "$tmp/AGENTS.md" | head -1 | cut -d: -f1)"
[ -n "$pin_n" ] && [ -n "$rt_n" ] && [ "$pin_n" -lt "$rt_n" ] \
  || { rm -rf "$tmp"; fail "钉死段应在路由段之前"; }
rm -rf "$tmp"

out="$("$ROUTE" --dir "$ROOT" --task "优化页面交互手感、视觉质量和无障碍体验" --stack vue)"
assert_has "$out" "rules/ui-ux-design.md"
assert_has "$out" "ui-designer"
assert_has "$out" "design-reviewer"
assert_has "$out" "risk: L2"

out="$("$ROUTE" --dir "$ROOT" --task "无关闲聊" --stack java)"
assert_no "$out" "rules/ui-ux-design.md"

out="$("$ROUTE" --dir "$ROOT" --task "build a service endpoint" --stack java)"
assert_no "$out" "rules/ui-ux-design.md"

out="$("$ROUTE" --dir "$ROOT" --task "慢查询优化执行计划" --stack java)"
assert_has "$out" "rules/performance.md"

sql_tmp="$(mktemp -d)"
mkdir -p "$sql_tmp/generic" "$sql_tmp/sqlserver"
touch "$sql_tmp/generic/query.sql"
printf '%s\\n' '# project' 'Database: not specified' > "$sql_tmp/generic/AGENTS.md"
generic_out="$("$ROUTE" --dir "$sql_tmp/generic" --files query.sql)"
assert_has "$generic_out" "rules/database/sql-general.md"
assert_no "$generic_out" "rules/sqlserver.md"
touch "$sql_tmp/sqlserver/query.sql"
printf '%s\\n' '# project' 'Database: SQL Server' > "$sql_tmp/sqlserver/AGENTS.md"
sqlserver_out="$("$ROUTE" --dir "$sql_tmp/sqlserver" --files query.sql)"
assert_has "$sqlserver_out" "rules/database/sql-general.md"
assert_has "$sqlserver_out" "rules/sqlserver.md"
rm -rf "$sql_tmp"

out="$("$ROUTE" --dir "$ROOT" --task "评估 DDD 领域模型、模块边界和依赖方向" --stack java)"
assert_has "$out" "rules/architecture.md"
assert_has "$out" "software-architect"

out="$("$ROUTE" --dir "$ROOT" --task "设计 OpenAPI 契约、接口幂等键和统一错误码" --stack java)"
assert_has "$out" "rules/api.md"
assert_has "$out" "api-designer"

out="$("$ROUTE" --dir "$ROOT" --task "排查 Redis 缓存击穿、分布式锁和背压" --stack java)"
assert_has "$out" "rules/caching-concurrency.md"
assert_has "$out" "sqlserver-performance"

out="$("$ROUTE" --dir "$ROOT" --task "设计熔断降级、指数退避重试和优雅停机" --stack java)"
assert_has "$out" "rules/reliability.md"
assert_has "$out" "software-architect"

out="$("$ROUTE" --dir "$ROOT" --task "补充端到端 E2E、契约测试和压力测试" --stack java)"
assert_has "$out" "rules/testing.md"
assert_has "$out" "qa-engineer"

out="$("$ROUTE" --dir "$ROOT" --task "完善结构化日志、TraceID 链路追踪和 SLO 告警" --stack java)"
assert_has "$out" "rules/observability.md"
assert_has "$out" "security-reviewer"


# Incremental supplement only adds missing resources and refreshes Agency-managed routing blocks.
sync_tmp="$(mktemp -d)"
sync_project="$sync_tmp/sync-project"
mkdir -p "$sync_project/.ai" "$sync_project/.agents/skills/agency-route" "$sync_project/.cursor/agents"
if ln -s "$ROOT" "$sync_project/.ai/agency" 2>/dev/null && [ -L "$sync_project/.ai/agency" ]; then
  ln -s "$ROOT" "$sync_project/.ai/agency"
  printf '# sync demo\n技术栈：Java Spring Boot\n' > "$sync_project/AGENTS.md"
  printf 'local agency-route skill\n' > "$sync_project/.agents/skills/agency-route/SKILL.md"
  printf 'custom backend role\n' > "$sync_project/.cursor/agents/backend-implementer.md"
  bash "$ROOT/scripts/agency.sh" sync "$sync_project" > "$sync_tmp/supplement-first.log"
  grep -q 'agency-router:begin' "$sync_project/AGENTS.md" || { rm -rf "$sync_tmp"; fail "sync 未刷新 AGENTS 路由区块"; }
  [ -f "$sync_project/.cursor/rules/agency-router.mdc" ] || { rm -rf "$sync_tmp"; fail "sync 未补充 Cursor 路由规则"; }
  [ -f "$sync_project/.agents/skills/agency-task/SKILL.md" ] || { rm -rf "$sync_tmp"; fail "sync 未补充缺失 Skill"; }
  [ -f "$sync_project/.cursor/agents/code-reviewer.md" ] || { rm -rf "$sync_tmp"; fail "sync 未补充缺失 Cursor Agent"; }
  grep -q 'local agency-route skill' "$sync_project/.agents/skills/agency-route/SKILL.md" || { rm -rf "$sync_tmp"; fail "sync 覆盖了已有 Skill"; }
  grep -q 'custom backend role' "$sync_project/.cursor/agents/backend-implementer.md" || { rm -rf "$sync_tmp"; fail "sync 覆盖了自定义 Cursor Agent"; }
  printf 'user edited skill\n' >> "$sync_project/.agents/skills/agency-task/SKILL.md"
  printf 'user edited reviewer\n' >> "$sync_project/.cursor/agents/code-reviewer.md"
  bash "$ROOT/scripts/agency.sh" sync "$sync_project" > "$sync_tmp/supplement-second.log"
  grep -q 'user edited skill' "$sync_project/.agents/skills/agency-task/SKILL.md" || { rm -rf "$sync_tmp"; fail "二次 sync 覆盖了已有 Skill"; }
  grep -q 'user edited reviewer' "$sync_project/.cursor/agents/code-reviewer.md" || { rm -rf "$sync_tmp"; fail "二次 sync 覆盖了已有 Cursor Agent"; }
  [ ! -e "$sync_project/.githooks" ] || { rm -rf "$sync_tmp"; fail "sync 不应安装 Git hooks"; }
  [ ! -e "$sync_project/.agency-check" ] || { rm -rf "$sync_tmp"; fail "sync 不应安装门禁"; }
  
  
else
  echo "SKIP: 当前 Windows 环境不支持创建 Bash 原生符号链接，agency sync 集成测试由 Unix CI 覆盖。"
fi

rm -rf "$sync_tmp"

echo "route-selftest OK"
