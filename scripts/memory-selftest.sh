#!/usr/bin/env bash
# Project memory CLI regression tests; no external services or user project data.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLI="$ROOT/scripts/memory.sh"
fail() { echo "FAIL: $*" >&2; exit 1; }
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
PROJ="$TMP/project"
mkdir -p "$PROJ"
git init -q "$PROJ"
"$CLI" init "$PROJ" >/dev/null

MEM="$PROJ/.ai/memory"
[ -f "$MEM/WORKSPACE_MEMORY.md" ] || fail "init did not create index"
[ -f "$MEM/.gitignore" ] || fail "init did not create local ignore file"
[ -x "$MEM/bin/agency-memory.sh" ] || fail "init did not install local runtime"
git -C "$PROJ" check-ignore -q .ai/memory/WORKSPACE_MEMORY.md || fail "memory index is not ignored by Git"

out="$("$CLI" save --type decision --title "Use SQL Server as source of truth" --status verified --content "The application persists rule configuration in SQL Server. Redis is a cache only; current schema and integration tests were inspected." --source "memory-selftest" --dir "$PROJ")"
printf "%s" "$out" | grep -q "^saved: .ai/memory/records/decision/" || fail "save did not return a record path: $out"
record="$(printf "%s\n" "$out" | sed -n "s/^saved: //p")"
[ -f "$PROJ/$record" ] || fail "record file missing: $PROJ/$record (CLI reported: $record)"
grep -q "^status: verified$" "$PROJ/$record" || fail "record status missing"
grep -q "SQL Server" "$MEM/WORKSPACE_MEMORY.md" || fail "index does not include record summary"

dup="$("$CLI" save --type decision --title "Duplicate" --status verified --content "The application persists rule configuration in SQL Server. Redis is a cache only; current schema and integration tests were inspected." --dir "$PROJ")"
printf "%s" "$dup" | grep -q "^duplicate: " || fail "identical record was not deduplicated: $dup"
count="$(find "$MEM/records" -type f -name "*.md" | wc -l | tr -d " ")"
[ "$count" = "1" ] || fail "dedup created extra records"

# The same claim with a different verification state must not be collapsed.
promoted="$("$CLI" save --type decision --title "Same claim unverified" --status unverified --content "The application persists rule configuration in SQL Server. Redis is a cache only; current schema and integration tests were inspected." --dir "$PROJ")"
printf "%s" "$promoted" | grep -q "^saved: " || fail "different verification state was incorrectly deduplicated"
count="$(find "$MEM/records" -type f -name "*.md" | wc -l | tr -d " ")"
[ "$count" = "2" ] || fail "verification-state record was not kept separately"

"$CLI" save --type constraint --title "Do not commit local memory" --status verified --content "Local project memory may contain internal design details and must remain untracked." --dir "$PROJ" >/dev/null
"$CLI" search "untracked" "$PROJ" | grep -q "constraint/" || fail "search did not find saved content"
context="$("$CLI" context "$PROJ")" || fail "context command failed"
if ! printf "%s" "$context" | grep -q "Use SQL Server"; then
  echo "WORKSPACE_MEMORY index:" >&2
  cat "$MEM/WORKSPACE_MEMORY.md" >&2
  echo "CONTEXT output:" >&2
  printf "%s\n" "$context" >&2
  fail "context did not expose memory index"
fi
status_output="$("$CLI" status "$PROJ")"
if ! printf "%s\n" "$status_output" | grep -q "records: 3"; then
  echo "Status output: $status_output" >&2
  echo "Record files:" >&2
  find "$MEM/records" -type f -name "*.md" -print >&2
  fail "status record count is incorrect"
fi
"$CLI" compact "$PROJ" >/dev/null

# Concurrent agents persisting the same knowledge must produce only one record.
for i in 1 2 3 4 5; do
  "$CLI" save --type workflow --title "Concurrent save" --status verified --content "Concurrent save test: the same record must be written exactly once." --dir "$PROJ" >"$TMP/concurrent-$i.out" &
done
wait
count="$(find "$MEM/records" -type f -name "*.md" | wc -l | tr -d " ")"
if [ "$count" != "4" ]; then
  for output in "$TMP"/concurrent-*.out; do
    echo "Concurrent CLI output ($output): $(cat "$output")" >&2
  done
  for record_file in "$MEM"/records/workflow/*.md; do
    echo "Concurrent record ($record_file):" >&2
    grep -E "^(type|status|fingerprint):" "$record_file" >&2 || true
  done
  fail "concurrent duplicate writes created extra records (count=$count)"
fi

if "$CLI" save --type fact --title "ghp_123456789012345678901234567890" --content "harmless content" --dir "$PROJ" >/dev/null 2>&1; then
  fail "secret-like title was accepted"
fi
if "$CLI" save --type fact --title "Secret must be rejected" --content "ghp_123456789012345678901234567890" --dir "$PROJ" >/dev/null 2>&1; then
  fail "obvious access token was accepted"
fi
[ "$("$CLI" status "$PROJ" | sed -n "s/^records: //p")" = "4" ] || fail "rejected secret created a record"

# Verify the per-project runtime is self-contained and callable after the central CLI is absent.
"$MEM/bin/agency-memory.sh" search "SQL Server" "$PROJ" | grep -q "decision/" || fail "installed local runtime cannot search"
if command -v python3 >/dev/null 2>&1; then
  hook="$("$CLI" hook-start "$PROJ")"
  printf "%s" "$hook" | python3 -c "import json,sys; x=json.load(sys.stdin); assert 'additional_context' in x and 'SQL Server' in x['additional_context']" || fail "sessionStart hook did not return valid JSON context"
fi

echo "memory-selftest OK"
