#!/bin/bash
# Measures the scanner on synthetic temporary files. Usage: scripts/benchmark.sh [count…]
# One million files takes a few minutes, mostly to create them.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build --package-path Packages/HydrantCore -c release --product hydrant-bench 2>&1 | tail -1
bin=$(swift build --package-path Packages/HydrantCore -c release --show-bin-path)
echo "$(sysctl -n machdep.cpu.brand_string), macOS $(sw_vers -productVersion), $(pmset -g batt | head -1)"
for n in "${@:-10000}"; do "$bin/hydrant-bench" "$n"; done
