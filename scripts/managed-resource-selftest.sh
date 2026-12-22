#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/managed-resource.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
SRC="$TMP/source skill"
TARGET="$TMP/project/.agents/skills/demo"
mkdir -p "$SRC"
printf 'version one\n' > "$SRC/SKILL.md"

agency_sync_managed_dir "$SRC" "$TARGET" "demo skill" >/dev/null
[ -f "$TARGET/.agency-managed" ] || { echo "FAIL: ownership marker missing" >&2; exit 1; }
grep -q 'version one' "$TARGET/SKILL.md" || { echo "FAIL: initial install missing content" >&2; exit 1; }

printf 'version two\n' > "$SRC/SKILL.md"
agency_sync_managed_dir "$SRC" "$TARGET" "demo skill" >/dev/null
grep -q 'version two' "$TARGET/SKILL.md" || { echo "FAIL: clean managed resource did not update" >&2; exit 1; }

printf 'user customization\n' >> "$TARGET/SKILL.md"
printf 'version three\n' > "$SRC/SKILL.md"
agency_sync_managed_dir "$SRC" "$TARGET" "demo skill" > "$TMP/modified.out"
grep -q '用户修改' "$TMP/modified.out" || { echo "FAIL: modified resource was not reported" >&2; exit 1; }
grep -q 'user customization' "$TARGET/SKILL.md" || { echo "FAIL: user modification was overwritten" >&2; exit 1; }

CUSTOM="$TMP/project/.agents/skills/custom"
mkdir -p "$CUSTOM"
printf 'owned by user\n' > "$CUSTOM/SKILL.md"
agency_sync_managed_dir "$SRC" "$CUSTOM" "custom skill" >/dev/null
grep -q 'owned by user' "$CUSTOM/SKILL.md" || { echo "FAIL: custom resource was overwritten" >&2; exit 1; }

LEGACY="$TMP/project/.agents/skills/legacy"
mkdir -p "$LEGACY"
cp "$SRC/SKILL.md" "$LEGACY/SKILL.md"
agency_sync_managed_dir "$SRC" "$LEGACY" "legacy skill" >/dev/null
[ -f "$LEGACY/.agency-managed" ] || { echo "FAIL: identical legacy copy was not adopted" >&2; exit 1; }


# Additive mode installs a new resource once and never refreshes an existing target.
NEW_SRC="$TMP/new source"
NEW_TARGET="$TMP/project/.agents/skills/new-skill"
mkdir -p "$NEW_SRC"
printf 'new version one\n' > "$NEW_SRC/SKILL.md"
agency_install_missing_dir "$NEW_SRC" "$NEW_TARGET" "new skill" >/dev/null
grep -q 'new version one' "$NEW_TARGET/SKILL.md" || { echo "FAIL: additive install missing initial content" >&2; exit 1; }
printf 'new version two\n' > "$NEW_SRC/SKILL.md"
printf 'local edit\n' >> "$NEW_TARGET/SKILL.md"
agency_install_missing_dir "$NEW_SRC" "$NEW_TARGET" "new skill" >/dev/null
grep -q 'new version one' "$NEW_TARGET/SKILL.md" || { echo "FAIL: additive mode refreshed an existing resource" >&2; exit 1; }
grep -q 'local edit' "$NEW_TARGET/SKILL.md" || { echo "FAIL: additive mode overwrote a local edit" >&2; exit 1; }

# Cursor agent additive mode installs new role files while preserving same-name files.
AGENT_SRC="$TMP/agent source"
AGENT_TARGET="$TMP/project/.cursor/agents"
mkdir -p "$AGENT_SRC" "$AGENT_TARGET"
printf 'user custom agent\n' > "$AGENT_TARGET/custom.md"
printf 'agency agent v1\n' > "$AGENT_SRC/new-agent.md"
printf 'central v1\n' > "$AGENT_SRC/custom.md"
agency_install_missing_cursor_agents "$AGENT_SRC" "$AGENT_TARGET" >/dev/null
grep -q 'agency agent v1' "$AGENT_TARGET/new-agent.md" || { echo "FAIL: missing Cursor agent was not installed" >&2; exit 1; }
grep -q 'user custom agent' "$AGENT_TARGET/custom.md" || { echo "FAIL: custom Cursor agent was overwritten" >&2; exit 1; }
printf 'agency agent v2\n' > "$AGENT_SRC/new-agent.md"
agency_install_missing_cursor_agents "$AGENT_SRC" "$AGENT_TARGET" >/dev/null
grep -q 'agency agent v1' "$AGENT_TARGET/new-agent.md" || { echo "FAIL: existing Cursor agent was refreshed in additive mode" >&2; exit 1; }

echo "managed-resource-selftest OK"
