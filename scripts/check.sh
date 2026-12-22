#!/usr/bin/env bash
# ============================================================
# agency check — 增量规范门禁（只卡 diff 新增行）
#
# 用法：
#   agency check [dir]
#   agency check --staged [dir]
#   agency check --base <ref> [dir]
#   agency check --all [dir]
#   agency check --install [dir]
#   agency check --list [dir]
#   agency check --enable <id> --disable <id>
#
# 设计：
#   注入 ≠ 遵守。本命令给 git hook / CI 用，默认只看新增行。
#   不要拿 --all 当提交门禁。
# ============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# 源码树：scripts/check.sh → ../checks/catalog.tsv
# 业务仓副本：.agency-check/check.sh → ./catalog.tsv
if [ -f "$SCRIPT_DIR/catalog.tsv" ]; then
  CATALOG="$SCRIPT_DIR/catalog.tsv"
  AGENCY_ROOT="${AGENCY_ROOT:-}"
  if [ -z "$AGENCY_ROOT" ] && [ -f "$SCRIPT_DIR/../AGENTS.md" ]; then
    AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
  fi
elif [ -f "$SCRIPT_DIR/../checks/catalog.tsv" ]; then
  CATALOG="$SCRIPT_DIR/../checks/catalog.tsv"
  AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
else
  echo "找不到 checks/catalog.tsv" >&2
  exit 2
fi

usage() { sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'; }

# ---------- bash 3.2 工具 ----------

# 纯 bash 去空白。不要改成 `sed` —— 本函数在「每行 × 每个检查项 × 每个 glob」
# 的热路径上被调用几十万次，每次 fork 一个 sed 会让一次提交检查从毫秒级变成分钟级。
trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

csv_has() {
  local csv="$1" item="$2" x rest
  [ -z "$csv" ] && return 1
  rest="$csv,"
  while [ -n "$rest" ]; do
    x="${rest%%,*}"; rest="${rest#*,}"
    x="$(trim "$x")"
    [ "$x" = "$item" ] && return 0
  done
  return 1
}

add_csv() {
  local csv="$1" item="$2"
  csv_has "$csv" "$item" && { printf '%s' "$csv"; return; }
  [ -z "$csv" ] && { printf '%s' "$item"; return; }
  printf '%s,%s' "$csv" "$item"
}

file_matches_glob() {
  local path="$1" glob="$2"
  local base="${path##*/}"
  glob="$(trim "$glob")"
  [ -z "$glob" ] && return 1
  case "$glob" in
    */*)
      case "$path" in
        $glob) return 0;;
      esac
      ;;
  esac
  case "$base" in
    $glob) return 0;;
  esac
  return 1
}

file_matches_any_glob() {
  local path="$1" patterns="$2" rest p
  rest="$patterns,"
  while [ -n "$rest" ]; do
    p="${rest%%,*}"; rest="${rest#*,}"
    p="$(trim "$p")"
    [ -z "$p" ] && continue
    file_matches_glob "$path" "$p" && return 0
  done
  return 1
}

lstrip_ws() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  printf '%s' "$s"
}

is_comment_or_import() {
  local s
  s="$(lstrip_ws "$1")"
  case "$s" in
    "") return 0;;
    import[[:space:]]*|package[[:space:]]*) return 0;;
    //*|\#*) return 0;;
    --*) return 0;;
    /\**|\**|\*/) return 0;;
    \<!--*) return 0;;
  esac
  return 1
}

skip_path() {
  local path="$1" base="${1##*/}"
  case "$path" in
    .git/*|*/.git/*) return 0;;
    node_modules/*|*/node_modules/*) return 0;;
    target/*|*/target/*) return 0;;
    dist/*|*/dist/*) return 0;;
    build/*|*/build/*) return 0;;
    .agency-check/*|*/.agency-check/*) return 0;;
    docs/*|*/docs/*) return 0;;
  esac
  case "$base" in
    *.md) return 0;;
    *example*|*sample*|*template*) return 0;;
    *.jar|*.class|*.png|*.jpg|*.jpeg|*.gif|*.webp|*.pdf|*.zip|*.gz|*.woff|*.woff2|*.ico)
      return 0;;
  esac
  return 1
}

# ---------- catalog / conf ----------

load_conf() {
  local file="$1"
  CONF_BASE=""
  CONF_ON=""
  CONF_OFF=""
  [ -f "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in \#*|"") continue;; esac
    line="$(trim "$line")"
    case "$line" in
      base=*) CONF_BASE="${line#base=}";;
      *=on)
        CONF_ON="$(add_csv "$CONF_ON" "${line%=on}")";;
      *=off)
        CONF_OFF="$(add_csv "$CONF_OFF" "${line%=off}")";;
    esac
  done < "$file"
}

catalog_field() {
  # id → print one TSV row
  local want="$1" id default severity globs engine rule message
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in \#*|"") continue;; esac
    IFS='|' read -r id default severity globs engine rule message <<EOF
$line
EOF
    [ "$id" = "$want" ] && { printf '%s\n' "$line"; return 0; }
  done < "$CATALOG"
  return 1
}

check_enabled() {
  local id="$1" default="$2"
  csv_has "$CLI_DISABLE" "$id" && return 1
  csv_has "$CLI_ENABLE" "$id" && return 0
  csv_has "$CONF_OFF" "$id" && return 1
  csv_has "$CONF_ON" "$id" && return 0
  [ "$default" = "on" ]
}

list_checks() {
  local id default severity globs engine rule message state
  printf '%-24s %-8s %-8s %s\n' "ID" "STATE" "SEV" "GLOBS"
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in \#*|"") continue;; esac
    IFS='|' read -r id default severity globs engine rule message <<EOF
$line
EOF
    if check_enabled "$id" "$default"; then state="on"; else state="off"; fi
    printf '%-24s %-8s %-8s %s\n' "$id" "$state" "$severity" "$globs"
  done < "$CATALOG"
}

# ---------- 引擎 ----------

hit_java_map() {
  printf '%s' "$1" | grep -qE '(Map|MutableMap|HashMap|LinkedHashMap|ConcurrentHashMap|TreeMap)[[:space:]]*<[[:space:]]*String[[:space:]]*,[[:space:]]*(Object|Any)[[:space:]]*\??[[:space:]]*>'
}

hit_select_star() {
  printf '%s' "$1" | grep -qiE 'select[[:space:]]+\*'
}

hit_sql_limit() {
  printf '%s' "$1" | grep -qiE 'limit[[:space:]]+([0-9?]|#\{|\$\{)'
}

hit_sql_backtick() {
  printf '%s' "$1" | grep -qE '`[A-Za-z_]'
}

hit_pathvariable() {
  printf '%s' "$1" | grep -q '@PathVariable'
}

hit_fqcn() {
  printf '%s' "$1" | grep -qE '([^[:alnum:]_.]|^)java\.(lang|util|io|sql|time|math|net|nio|text|beans|awt)\.[A-Z][A-Za-z0-9_]+'
}

hit_requestbody_valid() {
  printf '%s' "$1" | grep -q '@RequestBody' || return 1
  printf '%s' "$1" | grep -qE '@Valid|@Validated' && return 1
  return 0
}

hit_sensitive_log() {
  printf '%s' "$1" | grep -qiE 'log\.(info|debug|warn|error|trace|printf)' || return 1
  printf '%s' "$1" | grep -qiE 'idcard|id_card|身份证|patientname|patient_name|病历号|病案号|住院号|手机号|phone_number'
}

secret_key_line() {
  printf '%s' "$1" | grep -qiE '(^|[^A-Za-z0-9_])(password|secret|api[-_]?key|access[-_]?key|private[-_]?key|client[-_]?secret|aws[-_]?secret[-_]?access[-_]?key)[[:space:]]*[:=]'
}

secret_key_is_name() {
  local s="$1"
  printf '%s' "$s" | grep -qiE 'secret(name|ref|keyref)|password(file|path|encoder|hash)|secretsmanager'
}

secret_value_ok() {
  local v="$1"
  v="$(trim "$v")"
  v="${v#\'}"; v="${v%\'}"
  v="${v#\"}"; v="${v%\"}"
  v="$(trim "$v")"
  [ -z "$v" ] && return 0
  case "$v" in
    null|NULL|nil|None|undefined|~) return 0;;
    '<'*'>') return 0;;
    '{{'*'}}') return 0;;
    ENC\(*\)) return 0;;
    vault:*|ssm:*|aws:kms:*|arn:aws:*) return 0;;
  esac
  # ${FOO} ${FOO:} ${FOO:-}
  printf '%s' "$v" | grep -qE '^\$\{[A-Za-z_][A-Za-z0-9_.]*(:-?)?\}$' && return 0
  return 1
}

hit_secret() {
  local line="$1" val
  secret_key_line "$line" || return 1
  secret_key_is_name "$line" && return 1
  val="$(printf '%s' "$line" | sed -E 's/^[^=:]*[:=][[:space:]]*//; s/[[:space:]]+#.*$//; s/[[:space:]]*$//')"
  if secret_value_ok "$val"; then
    return 1
  fi
  return 0
}

hit_java_empty_catch() {
  printf '%s' "$1" | grep -qE 'catch[[:space:]]*\([^)]*\)[[:space:]]*\{[[:space:]]*\}'
}

# SQL 关键字 + 字符串拼接：两个条件都要满足，单条 ERE 表达不了 AND，故分两步
hit_java_sql_concat() {
  printf '%s' "$1" | grep -qiE '(select|insert|update|delete)[[:space:]]' || return 1
  printf '%s' "$1" | grep -qE '"[[:space:]]*\+' && return 0
  printf '%s' "$1" | grep -qE '\+[[:space:]]*"' && return 0
  return 1
}

hit_java_createstatement() {
  printf '%s' "$1" | grep -qE '\.createStatement[[:space:]]*\('
}

# 只判「单行内以分号结束」的 UPDATE/DELETE，多行语句会漏检但不会误报。
# 多行无 WHERE 的语句靠 code-review 语义审查兜。
hit_sql_no_where() {
  local s="$1"
  printf '%s' "$s" | grep -qiE '(^|[^[:alnum:]_])(update|delete)[[:space:]]' || return 1
  printf '%s' "$s" | grep -qiE 'update[[:space:]]+statistics' && return 1
  printf '%s' "$s" | grep -qi 'where' && return 1
  printf '%s' "$s" | grep -q ';' || return 1
  return 0
}

hit_sql_dynamic_concat() {
  printf '%s' "$1" | grep -qiE "(exec[[:space:]]*\([[:space:]]*['\"]|sp_executesql[[:space:]]+@[[:alnum:]_]+[[:space:]]*\+|@sql[[:space:]]*=[^;]*\+)"
}

hit_vue_purple_gradient() {
  printf '%s' "$1" | grep -qiE 'gradient[^;]*(indigo|purple|violet|blue)-[0-9]{3}|gradient[^;]*#(6366f1|8b5cf6|7c3aed|a855f7|4f46e5|3b82f6|818cf8|a78bfa)'
}

hit_java_magic_number() {
  printf '%s' "$1" | grep -qE '((==|!=)[[:space:]]*-?[0-9]{2,}|case[[:space:]]+[0-9]{2,}[[:space:]]*:)'
}

hit_vue_options_api() {
  printf '%s' "$1" | grep -qE 'export[[:space:]]+default[[:space:]]*\{'
}

hit_vue_any() {
  printf '%s' "$1" | grep -qE '(:[[:space:]]*any[^[:alnum:]_]|<any>|as[[:space:]]+any)'
}

# ---- Python ----
# 裸 except：没有异常类型，连 KeyboardInterrupt / SystemExit 一起吞
hit_py_bare_except() {
  printf '%s' "$1" | grep -qE '^[[:space:]]*except[[:space:]]*:'
}

# 可变默认参数：默认值在函数定义时求值一次，所有调用共享同一实例
# 用 [(] 与 [{][}] 而非 \( \{ \}：本机 grep 是 toybox，不支持 GNU 转义
hit_py_mutable_default() {
  printf '%s' "$1" | grep -qE 'def[[:space:]]+[[:alnum:]_]+[[:space:]]*[(].*=[[:space:]]*(\[\]|[{][}])'
}

# eval/exec 动态执行。排除 .eval( —— PyTorch 的 model.eval() 是标准写法，不是代码注入
hit_py_eval_exec() {
  printf '%s' "$1" | grep -qE '(^|[^.[:alnum:]_])(eval|exec)[[:space:]]*[(]'
}

# ---- Java 并发与异常 ----
# 自建线程/线程池：绕过容器管理，队列与拒绝策略不可控
hit_java_new_thread() {
  printf '%s' "$1" | grep -qE '(new[[:space:]]+Thread[[:space:]]*[(]|Executors[.]new)'
}

# static SimpleDateFormat：非线程安全，并发解析会出错乱日期
hit_java_static_simpledateformat() {
  printf '%s' "$1" | grep -qE 'static[^;=]*SimpleDateFormat'
}

# catch 后 return null：把"出错了"伪装成"没数据"
# 只判单行 catch 块（catch (...) { return null; }）；跨行写法会漏，宁可漏报不误报
hit_java_catch_return_null() {
  printf '%s' "$1" | grep -qE 'catch[[:space:]]*[(][^)]*[)][^}]*return[[:space:]]+null'
}

# 组件内直接 import axios/fetch：应统一走项目请求层
hit_vue_component_axios() {
  printf '%s' "$1" | grep -qE '^import[[:space:]]+.*[[:space:]]from[[:space:]]+.(axios|node-fetch|cross-fetch).'
}

# async def 内同步阻塞调用：requests/time.sleep 会卡死事件循环
# 只判同一行内同时出现 async def 和同步阻塞调用的情况
hit_py_async_sync_call() {
  printf '%s' "$1" | grep -qE 'async[[:space:]]+def[[:space:]]+' || return 1
  printf '%s' "$1" | grep -qE '(requests\.(get|post|put|delete|patch|head|request)|time\.sleep)' && return 0
  return 1
}

# 异常日志只打 e.getMessage()：丢掉堆栈，排查时看不到出错位置
# 两步法：先确认是日志调用里带 e.getMessage()，再排除把异常对象当最后参数传入的合规写法
hit_java_log_getmessage() {
  printf '%s' "$1" | grep -qE 'log\.(info|debug|warn|error|trace)[[:space:]]*\(.*\.getMessage[[:space:]]*\([[:space:]]*\)' || return 1
  printf '%s' "$1" | grep -qE ',[[:space:]]*(e|ex|ex[0-9]|exception|throwable)[[:space:]]*\)' && return 1
  return 0
}

# 直接给 props 成员赋值：子组件改 props 会触发 Vue 警告，且父组件重渲染后修改丢失
# 只判直接赋值；props.xxx.push() 这类间接修改判不出来（宁可漏报不误报）
hit_vue_props_mutation() {
  printf '%s' "$1" | grep -qE '(^|[^[:alnum:]_.])props\.[[:alnum:]_]+[[:space:]]*=[^=]'
}

# 模板内硬编码角色判断：权限应走路由守卫或权限指令
# 只判 v-if/v-else-if/v-show 属性值里出现 role 的情况；v-if="isAdmin" 这类已抽成计算属性的写法不命中
hit_vue_template_role() {
  printf '%s' "$1" | grep -qE 'v-(if|else-if|show)="[^"]*role'
}

run_engine() {
  local engine="$1" text="$2"
  case "$engine" in
    java-map-object) hit_java_map "$text" ;;
    sql-select-star) hit_select_star "$text" ;;
    secret-hardcoded) hit_secret "$text" ;;
    java-pathvariable) hit_pathvariable "$text" ;;
    sql-limit) hit_sql_limit "$text" ;;
    sql-backtick) hit_sql_backtick "$text" ;;
    java-fqcn) hit_fqcn "$text" ;;
    java-requestbody-valid) hit_requestbody_valid "$text" ;;
    java-sensitive-log) hit_sensitive_log "$text" ;;
    java-empty-catch) hit_java_empty_catch "$text" ;;
    java-sql-concat) hit_java_sql_concat "$text" ;;
    java-createstatement) hit_java_createstatement "$text" ;;
    sql-no-where) hit_sql_no_where "$text" ;;
    sql-dynamic-concat) hit_sql_dynamic_concat "$text" ;;
    vue-purple-gradient) hit_vue_purple_gradient "$text" ;;
    java-magic-number) hit_java_magic_number "$text" ;;
    vue-options-api) hit_vue_options_api "$text" ;;
    vue-any) hit_vue_any "$text" ;;
    py-bare-except) hit_py_bare_except "$text" ;;
    py-mutable-default) hit_py_mutable_default "$text" ;;
    py-eval-exec) hit_py_eval_exec "$text" ;;
    java-new-thread) hit_java_new_thread "$text" ;;
    java-static-simpledateformat) hit_java_static_simpledateformat "$text" ;;
    java-catch-return-null) hit_java_catch_return_null "$text" ;;
    vue-component-axios) hit_vue_component_axios "$text" ;;
    py-async-sync-call) hit_py_async_sync_call "$text" ;;
    java-log-getmessage) hit_java_log_getmessage "$text" ;;
    vue-props-mutation) hit_vue_props_mutation "$text" ;;
    vue-template-role) hit_vue_template_role "$text" ;;
    *) echo "未知 engine: $engine" >&2; return 1 ;;
  esac
}

# ---------- 收集新增行 ----------

# 输出：path<TAB>lineno<TAB>text
emit_file_lines() {
  local path="$1" file="$2"
  local n=0 line
  [ -f "$file" ] || return 0
  [ -s "$file" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n+1))
    line="${line%$'\r'}"
    printf '%s\t%s\t%s\n' "$path" "$n" "$line"
  done < "$file"
}

parse_unified_diff() {
  local file="" new_line=0 line t path
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in
      diff\ --git\ *)
        file=""
        ;;
      +++\ /dev/null)
        file=""
        ;;
      +++\ *)
        path="${line#+++ }"
        path="${path#b/}"
        # 去掉可能的 tab 后旧时间戳
        path="${path%%$'\t'*}"
        case "$path" in
          /dev/null) file="";;
          *) file="$path";;
        esac
        ;;
      @@\ *)
        t="${line#@@ }"
        t="${t#*+}"
        t="${t%% *}"
        new_line="${t%%,*}"
        [ -n "$new_line" ] || new_line=0
        ;;
      +*)
        [ -n "$file" ] || continue
        printf '%s\t%s\t%s\n' "$file" "$new_line" "${line#+}"
        new_line=$((new_line+1))
        ;;
      -*)
        ;;
      \ *)
        [ -n "$file" ] || continue
        new_line=$((new_line+1))
        ;;
    esac
  done
}

git_in() {
  git -C "$GIT_ROOT" "$@"
}

collect_added() {
  local out="$1"
  : > "$out"
  case "$MODE" in
    all)
      if [ -n "$GIT_ROOT" ]; then
        git_in ls-files -z | while IFS= read -r -d '' rel; do
          skip_path "$rel" && continue
          emit_file_lines "$rel" "$GIT_ROOT/$rel"
        done >> "$out"
      else
        (cd "$PROJECT_DIR" && find . -type f ! -path './.git/*' | sed 's|^\./||') | while IFS= read -r rel; do
          skip_path "$rel" && continue
          emit_file_lines "$rel" "$PROJECT_DIR/$rel"
        done >> "$out"
      fi
      ;;
    staged)
      git_in diff --cached -U0 --diff-filter=ACMR --src-prefix=a/ --dst-prefix=b/ | parse_unified_diff >> "$out"
      ;;
    base)
      git_in diff -U0 --diff-filter=ACMR --src-prefix=a/ --dst-prefix=b/ "$BASE"...HEAD | parse_unified_diff >> "$out"
      ;;
    work)
      # 空仓库（还没有任何 commit）时 HEAD 不存在，`git diff HEAD` 会失败。
      # 此时没有"已跟踪文件的改动"，只需扫未跟踪文件即可。
      if git_in rev-parse --verify HEAD >/dev/null 2>&1; then
        git_in diff -U0 --diff-filter=ACMR --src-prefix=a/ --dst-prefix=b/ HEAD | parse_unified_diff >> "$out"
      fi
      git_in ls-files --others --exclude-standard -z | while IFS= read -r -d '' rel; do
        skip_path "$rel" && continue
        emit_file_lines "$rel" "$GIT_ROOT/$rel"
      done >> "$out"
      ;;
  esac
}

# ---------- 扫描 ----------

# 路径排除与注释过滤只做一次，避免在「规则 × 新增行」热循环中重复计算。
prepare_scan_lines() {
  local input="$1" output="$2"
  local path lineno text
  while IFS=$'\t' read -r path lineno text || [ -n "$path" ]; do
    [ -n "$path" ] || continue
    skip_path "$path" && continue
    is_comment_or_import "$text" && continue
    printf '%s\t%s\t%s\n' "$path" "$lineno" "$text"
  done < "$input" > "$output"
}

scan() {
  local lines_file="$1"
  local id default severity globs engine rule message
  local path lineno text rule_index=0
  FAIL_N=0
  HIT_IDS=""
  ENABLED_IDS=""

  while IFS= read -r crow || [ -n "$crow" ]; do
    case "$crow" in \#*|"") continue;; esac
    IFS='|' read -r id default severity globs engine rule message <<EOF
$crow
EOF
    check_enabled "$id" "$default" || continue
    ENABLED_IDS="$(add_csv "$ENABLED_IDS" "$id")"
    rule_index=$((rule_index+1))
    printf '[agency-check] 规则 %s：%s\n' "$rule_index" "$id" >&2
    while IFS=$'\t' read -r path lineno text || [ -n "$path" ]; do
      [ -n "$path" ] || continue
      file_matches_any_glob "$path" "$globs" || continue
      if run_engine "$engine" "$text"; then
        FAIL_N=$((FAIL_N+1))
        HIT_IDS="$(add_csv "$HIT_IDS" "$id")"
        printf 'FAIL %s  %s:%s  %s\n' "$id" "$path" "$lineno" "$message"
        printf '     %s\n' "$(lstrip_ws "$text" | cut -c1-200)"
      fi
    done < "$lines_file"
  done < "$CATALOG"
}

# ---------- install ----------

cmd_install() {
  local dir="$1"
  [ -d "$dir" ] || { echo "项目目录不存在: $dir" >&2; exit 2; }
  dir="$(cd "$dir" && pwd)"
  if [ -n "$AGENCY_ROOT" ] && [ "$dir" = "$AGENCY_ROOT" ]; then
    echo "规范库自身请用 scripts/validate.sh，不要 agency check --install 自己。" >&2
    exit 2
  fi
  [ -n "$AGENCY_ROOT" ] || { echo "--install 需要完整规范库（templates/）。请用 agency check --install，不要用业务仓里的 .agency-check/check.sh。" >&2; exit 2; }

  mkdir -p "$dir/.agency-check" "$dir/.githooks" "$dir/.github/workflows" "$dir/.agents/skills"
  [ -f "$AGENCY_ROOT/scripts/managed-resource.sh" ] || {
    echo "缺少 scripts/managed-resource.sh，请更新中央 Agency 后重试。" >&2
    exit 2
  }
  . "$AGENCY_ROOT/scripts/managed-resource.sh"

  # 本地记忆不提交 Git；初始化只补缺失文件，不覆盖已有项目记录。
  if [ -f "$AGENCY_ROOT/scripts/memory.sh" ]; then
    bash "$AGENCY_ROOT/scripts/memory.sh" init "$dir"
  fi
  agency_sync_managed_dir "$AGENCY_ROOT/skills/agency-memory" "$dir/.agents/skills/agency-memory" "Skill agency-memory"

  cp "$AGENCY_ROOT/scripts/check.sh" "$dir/.agency-check/check.sh"
  cp "$AGENCY_ROOT/checks/catalog.tsv" "$dir/.agency-check/catalog.tsv"
  chmod +x "$dir/.agency-check/check.sh"
  echo "✓ 写入 $dir/.agency-check/（可提交，CI/hook 不依赖 .ai/agency）"

  cp "$AGENCY_ROOT/templates/githooks/pre-commit" "$dir/.githooks/pre-commit"
  chmod +x "$dir/.githooks/pre-commit"
  echo "✓ 写入 $dir/.githooks/pre-commit"
  cp "$AGENCY_ROOT/templates/githooks/commit-msg" "$dir/.githooks/commit-msg"
  chmod +x "$dir/.githooks/commit-msg"
  echo "✓ 写入 $dir/.githooks/commit-msg"

  if [ -f "$dir/agency-check.conf" ] && [ "$FORCE" != "1" ]; then
    echo "✓ 保留已有 $dir/agency-check.conf"
  else
    cp "$AGENCY_ROOT/templates/agency-check.conf" "$dir/agency-check.conf"
    echo "✓ 写入 $dir/agency-check.conf"
  fi

  if [ -f "$dir/.github/workflows/agency-check.yml" ] && [ "$FORCE" != "1" ]; then
    echo "✓ 保留已有 $dir/.github/workflows/agency-check.yml"
  else
    cp "$AGENCY_ROOT/templates/github-workflows/agency-check.yml" "$dir/.github/workflows/agency-check.yml"
    echo "✓ 写入 $dir/.github/workflows/agency-check.yml"
  fi

  agency_sync_managed_dir "$AGENCY_ROOT/skills/agency-check" "$dir/.agents/skills/agency-check" "Skill agency-check"

  # code-review 与门禁同属审查侧：机器门禁先行，FAIL 就停，机器过了才做语义审查。
  # 装在这里而不是 route --install，是因为它依赖 agency check 的产出格式。
  agency_sync_managed_dir "$AGENCY_ROOT/skills/code-review" "$dir/.agents/skills/code-review" "Skill code-review"

  # Cursor 生命周期 hook：会话开始注入本地记忆；任务结束统一检查记忆与规则反馈回执。
  # 已有 hooks.json 用 Python 标准库合并，保留用户其它 hook，不覆盖整个配置。
  mkdir -p "$dir/.cursor/hooks"
  cp "$AGENCY_ROOT/templates/cursor-hooks/agency-stop.sh" "$dir/.cursor/hooks/agency-stop.sh"
  cp "$AGENCY_ROOT/templates/cursor-hooks/agency-memory-start.sh" "$dir/.cursor/hooks/agency-memory-start.sh"
  chmod +x "$dir/.cursor/hooks/agency-stop.sh" "$dir/.cursor/hooks/agency-memory-start.sh"
  if [ ! -f "$dir/.cursor/hooks.json" ]; then
    cp "$AGENCY_ROOT/templates/cursor-hooks/hooks.json" "$dir/.cursor/hooks.json"
    echo "✓ 写入 $dir/.cursor/hooks.json（sessionStart 读取记忆 + stop 自动收尾）"
  elif command -v python3 >/dev/null 2>&1; then
    if python3 - "$dir/.cursor/hooks.json" <<'PY'
import json
import os
import sys
import tempfile

path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)
if not isinstance(data, dict):
    raise SystemExit("hooks.json 根节点必须是 JSON object")
hooks = data.setdefault("hooks", {})
if not isinstance(hooks, dict):
    raise SystemExit("hooks.json 的 hooks 必须是 JSON object")

def merge(event, command, defaults):
    entries = hooks.setdefault(event, [])
    if not isinstance(entries, list):
        raise SystemExit(f"hooks.{event} 必须是数组")
    for item in entries:
        if isinstance(item, dict) and item.get("command") == command:
            item.update(defaults)
            return
    entries.append({"command": command, **defaults})

data.setdefault("version", 1)
merge("sessionStart", ".cursor/hooks/agency-memory-start.sh", {"timeout": 10})
merge("stop", ".cursor/hooks/agency-stop.sh", {"timeout": 120, "loop_limit": 3})
fd, tmp = tempfile.mkstemp(prefix=".hooks.", dir=os.path.dirname(path), text=True)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.replace(tmp, path)
except Exception:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
PY
    then
      echo "✓ 已合并 .cursor/hooks.json（保留其它 hook 配置）"
    else
      echo "⚠ hooks.json 合并失败，原配置已保留；请手工合并模板中的 sessionStart 与 stop 项。"
    fi
  else
    echo "⚠ 未覆盖已有 .cursor/hooks.json（未检测到 Python 3）。请手工合并模板中的 sessionStart 与 stop 项。"
  fi

  if [ -d "$dir/.git" ] || git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    if [ -f "$dir/.husky/pre-commit" ] || [ -f "$dir/.husky/commit-msg" ]; then
      echo "⚠ 检测到 husky，未设置 core.hooksPath。请把 .githooks/pre-commit 与 .githooks/commit-msg 中的调用并进对应 husky 钩子。"
    else
      git -C "$dir" config core.hooksPath .githooks
      echo "✓ 本 clone 已 git config core.hooksPath .githooks"
    fi
  fi

  echo
  echo "完成。请提交："
  echo "  agency-check.conf .agency-check/ .githooks/ .cursor/ .github/workflows/agency-check.yml .agents/skills/agency-check/ .agents/skills/code-review/ .agents/skills/agency-memory/"
  echo "同事 clone 后（可选本机 hook）：git config core.hooksPath .githooks"
  echo "未设 hook 时仍靠 CI 强制。不要用 --all 当提交门禁。"
  echo "Cursor 用户：stop hook 需在 trusted workspace 中生效，可在 Customize → Hooks 查看加载状态。"
}

# ---------- 参数 ----------

MODE=""
PROJECT_DIR=""
BASE=""
CLI_ENABLE=""
CLI_DISABLE=""
FORCE=0
DO_INSTALL=0
DO_LIST=0

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0;;
    --dir)
      PROJECT_DIR="${2:-}"; shift 2;;
    --staged) MODE="staged"; shift;;
    --base)
      MODE="base"; BASE="${2:-}"; shift 2;;
    --all) MODE="all"; shift;;
    --enable)
      CLI_ENABLE="$(add_csv "$CLI_ENABLE" "${2:-}")"; shift 2;;
    --disable)
      CLI_DISABLE="$(add_csv "$CLI_DISABLE" "${2:-}")"; shift 2;;
    --install)
      DO_INSTALL=1
      if [ -n "${2:-}" ] && [ "${2#--}" = "$2" ]; then
        PROJECT_DIR="$2"; shift 2
      else
        shift
      fi
      ;;
    --force) FORCE=1; shift;;
    --list) DO_LIST=1; shift;;
    --)
      shift; break;;
    -*)
      echo "未知参数: $1" >&2; usage >&2; exit 2;;
    *)
      if [ -z "$PROJECT_DIR" ]; then
        PROJECT_DIR="$1"; shift
      else
        echo "多余参数: $1" >&2; exit 2
      fi
      ;;
  esac
done

[ -n "$PROJECT_DIR" ] || PROJECT_DIR="$(pwd)"
[ -d "$PROJECT_DIR" ] || { echo "目录不存在: $PROJECT_DIR" >&2; exit 2; }
PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"

if git -C "$PROJECT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  GIT_ROOT="$(git -C "$PROJECT_DIR" rev-parse --show-toplevel)"
else
  GIT_ROOT=""
fi

load_conf "$PROJECT_DIR/agency-check.conf"

if [ "$DO_INSTALL" = "1" ]; then
  cmd_install "$PROJECT_DIR"
  exit 0
fi

if [ "$DO_LIST" = "1" ]; then
  list_checks
  exit 0
fi

if [ -z "$MODE" ]; then
  if [ -n "$GIT_ROOT" ]; then
    MODE="work"
  else
    echo "不是 git 仓库。指定 --all 做全量扫描，或先 git init。" >&2
    exit 2
  fi
fi

if [ "$MODE" != "all" ] && [ -z "$GIT_ROOT" ]; then
  echo "增量模式需要 git 仓库。" >&2
  exit 2
fi

if [ "$MODE" = "base" ]; then
  [ -n "$BASE" ] || BASE="${CONF_BASE:-origin/main}"
  if ! git_in rev-parse --verify "$BASE" >/dev/null 2>&1; then
    echo "找不到基线 ref: $BASE" >&2
    exit 2
  fi
fi

CHECK_START="$(date +%s)"
TMP="$(mktemp)"
FILTERED="$(mktemp)"
trap 'rm -f "$TMP" "$FILTERED"' EXIT

COLLECT_START="$(date +%s)"
printf '[agency-check] 收集新增代码行（mode=%s）...\n' "$MODE" >&2
collect_added "$TMP"
COLLECT_END="$(date +%s)"
RAW_LINES="$(wc -l < "$TMP" | tr -d ' ')"

printf '[agency-check] 预过滤路径与注释...\n' >&2
prepare_scan_lines "$TMP" "$FILTERED"
FILTERED_LINES="$(wc -l < "$FILTERED" | tr -d ' ')"
FILTERED_FILES="$(cut -f1 "$FILTERED" | sort -u | wc -l | tr -d ' ')"
FILTER_START="$(date +%s)"

printf '[agency-check] 开始规则扫描：%s 行 / %s 个文件\n' "$FILTERED_LINES" "$FILTERED_FILES" >&2
scan "$FILTERED"
SCAN_END="$(date +%s)"
TOTAL_SEC=$((SCAN_END - CHECK_START))
COLLECT_SEC=$((COLLECT_END - COLLECT_START))
FILTER_SEC=$((FILTER_START - COLLECT_END))
SCAN_SEC=$((SCAN_END - FILTER_START))

echo "agency-check: mode=$MODE result=$([ "$FAIL_N" -eq 0 ] && echo PASS || echo FAIL) hits=$FAIL_N checks=$ENABLED_IDS${HIT_IDS:+ hit_ids=$HIT_IDS}${BASE:+ base=$BASE} raw_lines=$RAW_LINES scanned_lines=$FILTERED_LINES files=$FILTERED_FILES collect_s=${COLLECT_SEC} filter_s=${FILTER_SEC} scan_s=${SCAN_SEC} total_s=${TOTAL_SEC}"

# Default worktree checks publish a PASS fingerprint so Cursor Stop Hook can
# reuse a manual check instead of scanning the same unchanged diff again.
if [ "$FAIL_N" -eq 0 ] && [ "$MODE" = "work" ] && [ -n "$GIT_ROOT" ]; then
  CHECK_FINGERPRINT="$(
    {
      git -C "$GIT_ROOT" diff --binary HEAD 2>/dev/null || git -C "$GIT_ROOT" diff --binary
      git -C "$GIT_ROOT" ls-files --others --exclude-standard -z 2>/dev/null |
        while IFS= read -r -d '' rel; do
          [ -f "$GIT_ROOT/$rel" ] || continue
          printf 'UNTRACKED:%s\n' "$rel"
          cksum "$GIT_ROOT/$rel"
        done
    } | cksum | awk '{print $1 ":" $2}'
  )"
  ROOT_KEY="$(printf '%s' "$GIT_ROOT" | cksum | awk '{print $1}')"
  CACHE_DIR="${TMPDIR:-/tmp}/agency-stop-check"
  mkdir -p "$CACHE_DIR"
  printf '%s' "$CHECK_FINGERPRINT" > "$CACHE_DIR/$ROOT_KEY"
fi

[ "$FAIL_N" -eq 0 ]
