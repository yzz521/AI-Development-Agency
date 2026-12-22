#!/usr/bin/env bash
# Safely sync Agency-owned directories into a project.
# A target is updated only while its recorded content fingerprint is unchanged.
# Legacy unmarked copies are adopted only when their content matches exactly.
set -euo pipefail

agency_resource_fingerprint() {
  local dir="$1"
  [ -d "$dir" ] || return 1
  (
    cd "$dir"
    find . -type f ! -name '.agency-managed' -print |
      LC_ALL=C sort |
      while IFS= read -r file; do cksum "$file"; done
  ) | cksum | awk '{print $1 ":" $2}'
}

agency_sync_managed_dir() {
  local source="$1" target="$2" label="${3:-managed resource}"
  local parent base expected actual backup temp source_fp target_fp
  [ -d "$source" ] || { echo "✗ Agency source directory missing: $source" >&2; return 1; }

  parent="$(dirname "$target")"
  base="$(basename "$target")"
  mkdir -p "$parent"

  if [ -L "$target" ]; then
    echo "⚠ 保留用户符号链接（不覆盖）: $label -> $target"
    return 0
  fi
  if [ -e "$target" ] && [ ! -d "$target" ]; then
    echo "⚠ 保留同名非目录资源（不覆盖）: $label -> $target"
    return 0
  fi

  if [ -d "$target" ]; then
    if [ -f "$target/.agency-managed" ]; then
      expected="$(sed -n 's/^fingerprint=//p' "$target/.agency-managed" | head -1)"
      actual="$(agency_resource_fingerprint "$target")"
      if [ -z "$expected" ] || [ "$actual" != "$expected" ]; then
        echo "⚠ 检测到用户修改，保留现有资源: $label -> $target"
        echo "  Agency 不会覆盖本地修改；请先备份并手工合并升级差异。"
        return 0
      fi
    else
      source_fp="$(agency_resource_fingerprint "$source")"
      target_fp="$(agency_resource_fingerprint "$target")"
      if [ "$source_fp" != "$target_fp" ]; then
        echo "⚠ 保留未标记或已定制资源: $label -> $target"
        echo "  Agency 不会覆盖本地修改；请先备份并手工合并升级差异。"
        return 0
      fi
    fi
  fi

  temp="$(mktemp -d "$parent/.${base}.agency.XXXXXX")"
  if ! cp -R "$source/." "$temp/"; then
    rm -rf "$temp"
    echo "✗ 复制 Agency 资源失败: $label" >&2
    return 1
  fi
  actual="$(agency_resource_fingerprint "$temp")"
  printf 'fingerprint=%s\nsource=AI-Development-Agency\n' "$actual" > "$temp/.agency-managed"

  backup=""
  if [ -d "$target" ]; then
    backup="$parent/.${base}.agency-backup.$$"
    if ! mv "$target" "$backup"; then
      rm -rf "$temp"
      echo "✗ 无法备份旧资源: $target" >&2
      return 1
    fi
  fi

  if mv "$temp" "$target"; then
    [ -z "$backup" ] || rm -rf "$backup"
    echo "✓ 安装/更新 Agency 管理资源: $label"
    return 0
  fi

  [ -z "$backup" ] || mv "$backup" "$target"
  rm -rf "$temp"
  echo "✗ 替换 Agency 资源失败: $label" >&2
  return 1
}

# Install a directory only when the destination does not exist.
# Unlike agency_sync_managed_dir, this never refreshes an existing installation.
agency_install_missing_dir() {
  local source="$1" target="$2" label="${3:-managed resource}"
  local parent base temp actual

  [ -d "$source" ] || { echo "✗ Agency source directory missing: $source" >&2; return 1; }

  if [ -e "$target" ] || [ -L "$target" ]; then
    echo "↷ 保留已存在资源（增量模式不更新）: $label -> $target"
    return 0
  fi

  parent="$(dirname "$target")"
  base="$(basename "$target")"
  mkdir -p "$parent"
  temp="$(mktemp -d "$parent/.${base}.agency-new.XXXXXX")"
  if ! cp -R "$source/." "$temp/"; then
    rm -rf "$temp"
    echo "✗ 复制新增 Agency 资源失败: $label" >&2
    return 1
  fi

  actual="$(agency_resource_fingerprint "$temp")"
  printf 'fingerprint=%s\nsource=AI-Development-Agency\n' "$actual" > "$temp/.agency-managed"
  if mv "$temp" "$target"; then
    echo "✓ 补装新增 Agency 资源: $label"
    return 0
  fi

  rm -rf "$temp"
  echo "✗ 安装新增 Agency 资源失败: $target" >&2
  return 1
}

# Install only missing Cursor agent definitions. Existing managed and user-owned
# files are both left untouched in additive mode.
agency_install_missing_cursor_agents() {
  local source_dir="$1" target_dir="$2"
  local source_file target_file name
  [ -d "$source_dir" ] || return 0
  if [ -L "$target_dir" ]; then
    echo "⚠ 保留 Cursor Agent 目录符号链接（不写入）: $target_dir"
    return 0
  fi
  if [ -e "$target_dir" ] && [ ! -d "$target_dir" ]; then
    echo "⚠ 保留同名非目录资源（不写入）: $target_dir"
    return 0
  fi
  mkdir -p "$target_dir"

  for source_file in "$source_dir"/*.md; do
    [ -f "$source_file" ] || continue
    name="$(basename "$source_file")"
    target_file="$target_dir/$name"
    if [ -e "$target_file" ] || [ -L "$target_file" ]; then
      echo "↷ 保留已存在 Cursor Agent（增量模式不更新）: .cursor/agents/$name"
      continue
    fi
    cp "$source_file" "$target_file"
    echo "✓ 补装新增 Cursor Agent: .cursor/agents/$name"
  done
}
