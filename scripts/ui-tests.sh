#!/bin/bash
# Uses the real app on synthetic files, through its interface. Usage: scripts/ui-tests.sh [build]
# Runs only on GitHub's Macs: it takes over the pointer and moves files to the Trash.
# With `build` it only compiles the tests, which is safe anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p build
common=(-project Hydrant.xcodeproj -scheme Hydrant -derivedDataPath build/DerivedData -destination 'platform=macOS,arch=arm64')
if [ "${1:-}" = build ]; then
    xcodebuild build-for-testing "${common[@]}" >build/ui-tests.txt 2>&1 || { grep -m10 "error:" build/ui-tests.txt; exit 1; }
    echo "UI tests compile"; exit 0
fi
[ "${CI:-}" = true ] || { echo "This takes over the screen, so it runs only in CI." >&2; exit 2; }
trial="$HOME/hydrant-trial"
scripts/make-fixture.py "$trial"
if ! TEST_RUNNER_HYDRANT_TEST_HOME="$trial/home" xcodebuild test "${common[@]}" -resultBundlePath build/ui-tests.xcresult >build/ui-tests.txt 2>&1; then
    # Annotations are public, logs are not: say what went wrong there.
    grep -m3 -A60 "error:" build/ui-tests.txt | head -150 | awk 'BEGIN{printf "::error::"} {gsub(/%/,"%25"); printf "%s%%0A",$0} END{print ""}'
    exit 1
fi
grep "AUDIT" build/ui-tests.txt | sort -u | head -40 | awk '{gsub(/%/,"%25"); printf "%s%%0A",$0; n++} END{if(n) print ""}' | sed 's/^/::warning::/' || true
grep -E "Executed .* test" build/ui-tests.txt | tail -1
