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

echo "managed-resource-selftest OK"
