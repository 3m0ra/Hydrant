#!/bin/bash
# Everything that must pass before a commit. Usage: scripts/check.sh
# Independent parts run side by side; any failure fails the whole check.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p build
failed=0
together() {
    local pids=() i=0 part
    for part in "$@"; do i=$((i + 1)); bash -c "$part" >"build/check-$i.txt" 2>&1 & pids+=($!); done
    i=0
    for part in "${pids[@]}"; do i=$((i + 1)); wait "$part" || failed=1; cat "build/check-$i.txt"; done
}
together scripts/lint.sh scripts/test.sh
together "scripts/build.sh debug" scripts/test-interface.sh "python3 scripts/check-strings.py"
[ $failed = 0 ] && echo "All checks passed" || echo "Checks failed" >&2
exit $failed
