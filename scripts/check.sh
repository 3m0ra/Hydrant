#!/bin/bash
# Everything that must pass before a commit. Usage: scripts/check.sh
# Independent parts run side by side; any failure fails the whole check.
set -uo pipefail
cd "$(dirname "$0")/.."; mkdir -p build
failed=0
pair() {
    local pids=() logs=() i
    for i in 1 2; do
        logs+=("build/check-$i.txt")
        bash -c "${!i}" >"build/check-$i.txt" 2>&1 & pids+=($!)
    done
    for i in 0 1; do wait "${pids[$i]}" || failed=1; cat "${logs[$i]}"; done
}
pair scripts/lint.sh scripts/test.sh
pair "scripts/build.sh debug" "python3 scripts/check-strings.py"
[ $failed = 0 ] && echo "All checks passed" || echo "Checks failed" >&2
exit $failed
