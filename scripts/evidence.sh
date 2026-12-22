#!/usr/bin/env bash
# Store structured, explicitly self-reported task evidence and summarize its metrics.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'HELP'
用法：
  agency evidence record --task-id <id> --status success|partial|failed [options] [project]
  agency evidence report [project]
  agency evidence check --task-id <id> [--project <dir>]

record 选项：
  --title <text>                 任务标题
  --risk L1|L2|L3                风险级别，默认 L1
  --agents <n>                   使用 Agent 数，默认 1
  --parallel-agents <n>          峰值并行 Agent 数，默认 0
  --interventions <n>            人工介入次数，默认 0
  --duration-seconds <n>         任务耗时秒数；未知时留空
  --cost-usd <n>                 估算成本（美元）；未知时留空
  --checks-total <n>             验证检查总数，默认 0
  --checks-passed <n>            验证通过数，默认 0
  --review pass|fail|not-run     Review 状态，默认 not-run
  --project <dir>                项目目录；也可作为最后一个位置参数

证据默认来自人工自报，不会自动读取会话、Token、费用或命令执行记录。
原始 Prompt、模型输出、密钥、患者/客户数据不应写入证据文件。
HELP
}

is_uint() { [[ "$1" =~ ^[0-9]+$ ]]; }
is_decimal() { [[ "$1" =~ ^[0-9]+([.][0-9]{1,4})?$ ]]; }

mode="${1:-help}"
[ "$#" -gt 0 ] && shift
case "$mode" in
  -h|--help|help) usage; exit 0;;
  record|report|check) ;;
  *) echo "未知 evidence 子命令: $mode" >&2; usage >&2; exit 2;;
esac

project="$(pwd)"
task_id=""
title=""
status=""
risk="L1"
agents="1"
parallel_agents="0"
interventions="0"
duration_seconds="unknown"
cost_usd="unknown"
checks_total="0"
checks_passed="0"
review="not-run"

if [ "$mode" = "check" ]; then
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --task-id) task_id="${2:-}"; shift 2;;
      --project) project="${2:-}"; shift 2;;
      -h|--help) usage; exit 0;;
      -*) echo "未知参数: $1" >&2; exit 2;;
      *) project="$1"; shift;;
    esac
  done
  [ -n "$task_id" ] || { echo "缺少必填参数 --task-id" >&2; exit 2; }
  [[ "$task_id" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$ ]] || { echo "非法 task-id" >&2; exit 2; }
  case "$task_id" in *..*) echo "非法 task-id" >&2; exit 2;; esac
  project="$(cd "$project" 2>/dev/null && pwd)" || { echo "项目目录不存在: $project" >&2; exit 1; }
  file="$project/.ai/evidence/tasks/$task_id.tsv"
  [ -f "$file" ] || { echo "证据文件不存在: $file" >&2; exit 1; }
  if awk -F '\t' -v id="$task_id" '
    NR == 1 {
      if (NF != 15 || $1 != "schema_version" || $2 != "task_id" || $15 != "source") bad=1
      next
    }
    NR == 2 {
      seen=1
      if (NF != 15 || $1 != "1" || $2 != id) bad=1
      if ($4 !~ /^(success|partial|failed)$/ || $5 !~ /^L[123]$/) bad=1
      if ($6 !~ /^[1-9][0-9]*$/ || $7 !~ /^[0-9]+$/ || $7+0 > $6+0) bad=1
      if ($8 !~ /^[0-9]+$/ || $11 !~ /^[0-9]+$/ || $12 !~ /^[0-9]+$/ || $12+0 > $11+0) bad=1
      if ($9 != "unknown" && $9 !~ /^[0-9]+$/) bad=1
      if ($10 != "unknown" && $10 !~ /^[0-9]+([.][0-9]{1,4})?$/) bad=1
      if ($13 !~ /^(pass|fail|not-run)$/ || $14 == "" || $15 != "manual") bad=1
      next
    }
    END { if (NR != 2 || !seen || bad) exit 1 }
  ' "$file"; then
    echo "PASS evidence-check task=$task_id"
  else
    echo "FAIL evidence-check schema or fields invalid: $file" >&2
    exit 1
  fi
  exit 0
fi

if [ "$mode" = "report" ]; then
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --project) project="${2:-}"; shift 2;;
      -h|--help) usage; exit 0;;
      -*) echo "未知参数: $1" >&2; exit 2;;
      *) project="$1"; shift;;
    esac
  done
  project="$(cd "$project" 2>/dev/null && pwd)" || { echo "项目目录不存在: $project" >&2; exit 1; }
  evidence_dir="$project/.ai/evidence/tasks"
  echo "== Agency 执行证据报告 =="
  echo "项目: $project"
  echo "口径: 人工自报；非平台遥测，不证明任务内容真实或费用精确。"
  if [ ! -d "$evidence_dir" ] || ! find "$evidence_dir" -type f -name '*.tsv' -print -quit | grep -q .; then
    echo "暂无结构化证据。完成任务后运行 agency evidence record。"
    exit 0
  fi
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' EXIT
  for file in "$evidence_dir"/*.tsv; do
    [ -f "$file" ] || continue
    file_id="$(basename "$file" .tsv)"
    if "$SCRIPT_DIR/evidence.sh" check --task-id "$file_id" --project "$project" >/dev/null 2>&1; then
      sed -n '2p' "$file" >> "$tmp"
    else
      printf 'malformed\n' >> "$tmp"
    fi
  done
  awk -F '\t' '
    NF < 15 { malformed++; next }
    {
      n++
      if ($4 == "success") success++
      if ($4 == "partial") partial++
      if ($4 == "failed") failed++
      if ($11 + 0 > 0) { checks_tasks++; checks_total += $11; checks_passed += $12 }
      if ($13 == "pass" || $13 == "fail") reviewed++
      if ($13 == "pass") review_pass++
      if ($6 + 0 > 1 || $7 + 0 > 1) multi++
      if ($8 + 0 > 0) intervened++
      intervention_total += $8
      agents += $6
      if ($9 != "unknown") { duration += $9; duration_known++ }
      if ($10 != "unknown") { cost += $10; cost_known++ }
      if ($15 == "manual") manual++
    }
    END {
      if (n == 0) { print "无有效证据记录。"; exit }
      printf "记录任务数: %d\n", n
      printf "成功 / 部分完成 / 失败: %d / %d / %d\n", success, partial, failed
      printf "任务成功率: %.1f%%\n", success * 100 / n
      printf "含验证记录任务: %d\n", checks_tasks
      if (checks_total > 0) printf "验证通过率: %.1f%% (%d/%d)\n", checks_passed * 100 / checks_total, checks_passed, checks_total
      else print "验证通过率: 暂无数据"
      printf "Review 覆盖率: %.1f%% (%d/%d)\n", reviewed * 100 / n, reviewed, n
      if (reviewed > 0) printf "Review 通过率: %.1f%% (%d/%d)\n", review_pass * 100 / reviewed, review_pass, reviewed
      printf "多 Agent 任务: %d (%.1f%%)\n", multi, multi * 100 / n
      printf "发生人工介入任务: %d (%.1f%%)，介入总次数: %d\n", intervened, intervened * 100 / n, intervention_total
      printf "平均 Agent 数: %.2f\n", agents / n
      if (duration_known > 0) printf "平均耗时: %.1f 秒（有数据的任务 %d 个）\n", duration / duration_known, duration_known
      else print "平均耗时: 暂无数据"
      if (cost_known > 0) printf "估算成本合计: $%.4f（有数据的任务 %d 个）\n", cost, cost_known
      else print "估算成本合计: 暂无数据"
      printf "来源: manual=%d malformed=%d\n", manual, malformed
    }
  ' "$tmp"
  exit 0
fi

while [ "$#" -gt 0 ]; do
  case "$1" in
    --task-id) task_id="${2:-}"; shift 2;;
    --title) title="${2:-}"; shift 2;;
    --status) status="${2:-}"; shift 2;;
    --risk) risk="${2:-}"; shift 2;;
    --agents) agents="${2:-}"; shift 2;;
    --parallel-agents) parallel_agents="${2:-}"; shift 2;;
    --interventions) interventions="${2:-}"; shift 2;;
    --duration-seconds) duration_seconds="${2:-}"; shift 2;;
    --cost-usd) cost_usd="${2:-}"; shift 2;;
    --checks-total) checks_total="${2:-}"; shift 2;;
    --checks-passed) checks_passed="${2:-}"; shift 2;;
    --review) review="${2:-}"; shift 2;;
    --project) project="${2:-}"; shift 2;;
    -h|--help) usage; exit 0;;
    -*) echo "未知参数: $1" >&2; exit 2;;
    *) project="$1"; shift;;
  esac
done

[ -n "$task_id" ] || { echo "缺少必填参数 --task-id" >&2; exit 2; }
[[ "$task_id" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$ ]] || { echo "task-id 只允许字母、数字、点、下划线和短横线，且不能包含路径" >&2; exit 2; }
case "$task_id" in *..*) echo "task-id 不允许连续点号" >&2; exit 2;; esac
case "$status" in success|partial|failed) ;; *) echo "status 必须是 success|partial|failed" >&2; exit 2;; esac
case "$risk" in L1|L2|L3) ;; *) echo "risk 必须是 L1|L2|L3" >&2; exit 2;; esac
case "$review" in pass|fail|not-run) ;; *) echo "review 必须是 pass|fail|not-run" >&2; exit 2;; esac
for value in "$agents" "$parallel_agents" "$interventions" "$checks_total" "$checks_passed"; do
  is_uint "$value" || { echo "计数字段必须是非负整数: $value" >&2; exit 2; }
done
[ "$agents" -ge 1 ] || { echo "agents 至少为 1" >&2; exit 2; }
if [ "$duration_seconds" != "unknown" ]; then
  is_uint "$duration_seconds" || { echo "duration-seconds 必须是非负整数" >&2; exit 2; }
fi
if [ "$cost_usd" != "unknown" ]; then
  is_decimal "$cost_usd" || { echo "cost-usd 必须是非负数字，最多 4 位小数" >&2; exit 2; }
fi
[ "$checks_passed" -le "$checks_total" ] || { echo "checks-passed 不能大于 checks-total" >&2; exit 2; }
[ "$parallel_agents" -le "$agents" ] || { echo "parallel-agents 不能大于 agents" >&2; exit 2; }
[ -n "$title" ] || title="$task_id"
title="$(printf '%s' "$title" | tr '\t\r\n|' '    ')"
project="$(cd "$project" 2>/dev/null && pwd)" || { echo "项目目录不存在: $project" >&2; exit 1; }
evidence_dir="$project/.ai/evidence/tasks"
mkdir -p "$evidence_dir"
file="$evidence_dir/$task_id.tsv"
[ ! -e "$file" ] || { echo "证据已存在，不覆盖不可变记录: $file" >&2; exit 1; }
recorded_at="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
tmp="$(mktemp "$evidence_dir/.agency-evidence.XXXXXX")"
trap 'rm -f "$tmp"' EXIT
{
  printf 'schema_version\ttask_id\ttitle\tstatus\trisk\tagent_count\tparallel_agent_count\tinterventions\tduration_seconds\testimated_cost_usd\tchecks_total\tchecks_passed\treview_status\trecorded_at\tsource\n'
  printf '1\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\tmanual\n' \
    "$task_id" "$title" "$status" "$risk" "$agents" "$parallel_agents" "$interventions" "$duration_seconds" "$cost_usd" "$checks_total" "$checks_passed" "$review" "$recorded_at"
} > "$tmp"
# Atomic create-if-absent: never overwrite an existing task record.
if ! ln "$tmp" "$file" 2>/dev/null; then
  echo "证据已存在，拒绝覆盖: $file" >&2
  exit 1
fi
rm -f "$tmp"
trap - EXIT
echo "✓ 执行证据已记录: $file"
echo "  source=manual; 不代表平台自动遥测或独立验证。"
echo "  汇总查看: agency evidence report $project"
