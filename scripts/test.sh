#!/bin/bash
# Runs the core tests, on temporary files only. Usage: scripts/test.sh [safety] [--verbose]
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p build
args=(); verbose=0
for a in "$@"; do case "$a" in safety) args=(--filter 'Safety|CleanupEngine|alwaysKeepsOneCopy') ;; --verbose) verbose=1 ;; *) echo "unknown: $a" >&2; exit 2 ;; esac; done
log=build/test-output.txt; status=0
swift test --package-path Packages/HydrantCore ${args[@]+"${args[@]}"} >"$log" 2>&1 || status=$?
if [ $verbose = 1 ]; then cat "$log"; else grep -E "error:|✘|Test run with" "$log" | head -20 || true; fi
[ ${#args[@]} -gt 0 ] || echo "$(date '+%Y-%m-%d %H:%M') exit=$status $(grep -E 'Test run with' "$log" | tail -1 || true)" > build/last-test.txt
exit $status
