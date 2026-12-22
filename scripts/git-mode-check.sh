#!/usr/bin/env bash
# Verify executable bits for scripts and hooks that are launched directly.
# Check the Git index (the mode that will be committed), not the local filesystem.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

EXPECTED_EXECUTABLE_FILES=(
  scripts/agency-selftest.sh
  scripts/agency.sh
  scripts/agent-policy-check.sh
  scripts/audit.sh
  scripts/check-selftest.sh
  scripts/check.sh
  scripts/debt.sh
  scripts/doctor.sh
  scripts/evaluate-selftest.sh
  scripts/evaluate.sh
  scripts/evidence-selftest.sh
  scripts/evidence.sh
  scripts/feedback.sh
  scripts/git-hook-selftest.sh
  scripts/init-all.sh
  scripts/init-project.sh
  scripts/install-cli.sh
  scripts/memory-selftest.sh
  scripts/memory.sh
  scripts/propose.sh
  scripts/remove-link.sh
  scripts/requirement.sh
  scripts/review.sh
  scripts/route.sh
  scripts/stop-hook-selftest.sh
  scripts/task.sh
  scripts/validate.sh
  templates/cursor-hooks/agency-memory-start.sh
  templates/cursor-hooks/agency-stop.sh
  templates/githooks/commit-msg
  templates/githooks/pre-commit
)

failures=0
for path in "${EXPECTED_EXECUTABLE_FILES[@]}"; do
  mode="$(git ls-files --stage -- "$path" | awk 'NR == 1 { print $1 }')"
  if [ "$mode" != "100755" ]; then
    printf 'FAIL: %s expected Git mode 100755, got %s\n' "$path" "${mode:-<untracked>}" >&2
    failures=$((failures + 1))
  fi
done

if [ "$failures" -gt 0 ]; then
  printf 'Git executable mode check failed: %s file(s)\n' "$failures" >&2
  exit 1
fi

printf 'Git executable mode check passed (%s files)\n' "${#EXPECTED_EXECUTABLE_FILES[@]}"
