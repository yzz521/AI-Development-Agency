#!/usr/bin/env bash
# Cursor sessionStart hook: inject a bounded, local project-memory summary.
set -u
ROOT="${CURSOR_PROJECT_DIR:-$(pwd)}"
CLI="$ROOT/.ai/memory/bin/agency-memory.sh"
[ -x "$CLI" ] || exit 0
"$CLI" hook-start "$ROOT" 2>/dev/null || exit 0
