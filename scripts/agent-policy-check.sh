#!/usr/bin/env bash
# Validate that Cursor subagent files match the capability manifest.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENCY_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST="$AGENCY_ROOT/policies/agent-capabilities.tsv"
FAIL=0
PASS=0
ok() { echo "✓ $1"; PASS=$((PASS + 1)); }
fail() { echo "✗ $1" >&2; FAIL=$((FAIL + 1)); }

[ -f "$MANIFEST" ] || { echo "missing capability manifest: $MANIFEST" >&2; exit 1; }

while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in ''|\#*) continue;; esac
  IFS='|' read -r agent capability readonly write_policy <<EOF_ROW
$line
EOF_ROW
  file="$AGENCY_ROOT/.cursor/agents/$agent.md"
  if [ ! -f "$file" ]; then
    fail "$agent missing: .cursor/agents/$agent.md"
    continue
  fi
  frontmatter="$(awk 'NR==1 && $0=="---" {on=1; next} on && $0=="---" {exit} on {print}' "$file")"
  if printf '%s\n' "$frontmatter" | grep -qx "readonly: $readonly"; then
    ok "$agent readonly=$readonly"
  else
    fail "$agent frontmatter must declare readonly: $readonly"
  fi
  case "$capability" in
    reviewer)
      if [ "$readonly" = "true" ] && grep -qiE 'do not (modify|edit)|只读|不得修改|read-only' "$file"; then
        ok "$agent reviewer prompt aligns with read-only capability"
      else
        fail "$agent reviewer prompt/capability mismatch"
      fi
      ;;
    implementer)
      if [ "$readonly" != "false" ]; then
        fail "$agent implementer must declare readonly: false"
      elif [ "$write_policy" = "shared-workspace-default-with-parent-managed-worktree-exception" ]; then
        if grep -qi 'current project workspace by default' "$file" \
          && grep -qi 'file ownership' "$file" \
          && grep -qi 'do not run.*git worktree add' "$file" \
          && grep -qi 'do not commit, push, merge' "$file"; then
          ok "$agent follows shared-workspace default and parent-managed Worktree exception"
        else
          fail "$agent prompt conflicts with shared-workspace / parent-managed Worktree policy"
        fi
      elif [ "$write_policy" = "dedicated-worktree-for-parallel-writes" ]; then
        if grep -qi 'worktree' "$file"; then
          ok "$agent documents dedicated Worktree policy"
        else
          fail "$agent is missing dedicated Worktree instructions"
        fi
      else
        fail "$agent has unknown write policy: $write_policy"
      fi
      ;;
    *) fail "$agent has unknown capability: $capability";;
  esac
done < "$MANIFEST"

for file in "$AGENCY_ROOT"/.cursor/agents/*.md; do
  [ -f "$file" ] || continue
  name="$(basename "$file" .md)"
  if ! grep -q "^$name|" "$MANIFEST"; then
    fail "$name missing from policies/agent-capabilities.tsv"
  fi
done

echo "PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
