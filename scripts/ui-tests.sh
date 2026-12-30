#!/bin/bash
# Uses the real app on synthetic files, through its interface. Usage: scripts/ui-tests.sh [build]
# Runs only on GitHub's Macs: it takes over the pointer and moves files to the Trash.
# With `build` it only compiles the tests, which is safe anywhere.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p build
common=(-project Hydrant.xcodeproj -scheme Hydrant -derivedDataPath build/DerivedData -destination 'platform=macOS,arch='"$(uname -m)")
if [ "${1:-}" = build ]; then
    xcodebuild build-for-testing "${common[@]}" >build/ui-tests.txt 2>&1 || { grep -m10 "error:" build/ui-tests.txt; exit 1; }
    echo "UI tests compile"; exit 0
fi
[ "${CI:-}" = true ] || { echo "This takes over the screen, so it runs only in CI." >&2; exit 2; }
trial="$HOME/hydrant-trial"
scripts/make-fixture.py "$trial"
annotate() { awk -v kind="$1" '{gsub(/%/,"%25"); text = text $0 "%0A"} END{if (text != "") print "::" kind "::" text}'; }

# The first launch on a fresh Mac can take longer than the test waits, so it happens here.
xcodebuild build-for-testing "${common[@]}" >build/ui-tests.txt 2>&1 || { grep -m10 "error:" build/ui-tests.txt | annotate error; exit 1; }
app=$PWD/build/DerivedData/Build/Products/Debug/Hydrant.app
HYDRANT_TEST_HOME="$trial/home" "$app/Contents/MacOS/Hydrant" -ApplePersistenceIgnoreState YES >build/warm-up.txt 2>&1 & pid=$!
sleep 30
if kill -0 $pid 2>/dev/null; then sample $pid 1 -file build/warm-up-sample.txt >/dev/null 2>&1 || true; kill $pid; else echo "The app quit during the warm-up" >>build/warm-up.txt; fi

if ! TEST_RUNNER_HYDRANT_TEST_HOME="$trial/home" xcodebuild test-without-building "${common[@]}" -resultBundlePath build/ui-tests.xcresult >build/ui-tests.txt 2>&1; then
    # Annotations are public, logs are not: say what went wrong there.
    grep -m3 -A60 "error:" build/ui-tests.txt | head -150 | annotate error || true
    { head -5 build/warm-up.txt; sed -n '/Call graph/,/^$/p' build/warm-up-sample.txt | cut -c1-140 | head -40; } | annotate notice || true
    exit 1
fi
{ grep "AUDIT" build/ui-tests.txt || true; } | sort -u | head -40 | annotate warning
grep -E "Executed .* test" build/ui-tests.txt | tail -1
