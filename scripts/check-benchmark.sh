#!/usr/bin/env bash
# Reproducible baseline benchmark for agency check's current rule-by-line scanner.
# Usage: AGENCY_BENCH_FILE_COUNTS="5 15 30" AGENCY_BENCH_LINES=100 bash scripts/check-benchmark.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CHECK="$ROOT/scripts/check.sh"
FILE_COUNTS="${AGENCY_BENCH_FILE_COUNTS:-5 15 30}"
LINES_PER_FILE="${AGENCY_BENCH_LINES:-100}"
command -v python3 >/dev/null 2>&1 || { echo "python3 is required" >&2; exit 2; }
[ -f "$CHECK" ] || { echo "missing scanner: $CHECK" >&2; exit 2; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "agency-check benchmark baseline"
echo "files_per_case=$FILE_COUNTS lines_per_file=$LINES_PER_FILE"
echo "Note: --all is used to make each generated snapshot deterministic."
echo

for file_count in $FILE_COUNTS; do
  case "$file_count" in
    ''|*[!0-9]*) echo "invalid file count: $file_count" >&2; exit 2;;
  esac
  [ "$file_count" -gt 0 ] || { echo "file count must be positive" >&2; exit 2; }
  PROJECT="$TMP/project-$file_count"
  mkdir -p "$PROJECT/src/main/java/bench"
  git init -q "$PROJECT"
  python3 - "$PROJECT" "$file_count" "$LINES_PER_FILE" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
file_count = int(sys.argv[2])
line_count = int(sys.argv[3])
if line_count <= 0:
    raise SystemExit("lines per file must be positive")
for file_index in range(file_count):
    path = root / "src/main/java/bench" / f"Generated{file_index:04d}.java"
    lines = [
        f'    private String field_{line_index:04d} = "value_{file_index}_{line_index}";'
        for line_index in range(line_count)
    ]
    path.write_text(
        "package bench;\npublic class Generated" + str(file_index) + " {\n"
        + "\n".join(lines) + "\n}\n",
        encoding="utf-8",
    )
PY
  git -C "$PROJECT" add src
  python3 - "$CHECK" "$PROJECT" "$file_count" "$LINES_PER_FILE" <<'PY'
import re
import subprocess
import sys
import time

check, project, files, lines = sys.argv[1:]
start = time.perf_counter()
proc = subprocess.run(
    ["bash", check, "--all", project],
    text=True,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
)
elapsed = time.perf_counter() - start
summary = next(
    (line for line in proc.stdout.splitlines() if line.startswith("agency-check:")),
    "",
)
if proc.returncode != 0:
    print(proc.stdout, end="")
    print(proc.stderr, file=sys.stderr, end="")
    raise SystemExit(f"benchmark scan failed with exit code {proc.returncode}")
if not summary:
    raise SystemExit("scanner summary line was not emitted")
print(f"files={files} lines_per_file={lines} elapsed_s={elapsed:.3f}")
print(f"  {summary}")
PY
done
