#!/bin/bash
# Checks the logic behind the interface: level, clarity, waves, contrast, states. Usage: scripts/test-interface.sh
# A command line program: it opens no window and reads no user file.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p build
swift build --package-path Packages/HydrantCore >build/test-interface.txt 2>&1 || { grep "error:" build/test-interface.txt; exit 1; }
bin=$(swift build --package-path Packages/HydrantCore --show-bin-path)
find Hydrant -name '*.swift' ! -name HydrantApp.swift >build/interface-sources.txt
swiftc -wmo -num-threads "$(sysctl -n hw.activecpu)" -swift-version 6 -D DEBUG -module-name InterfaceTests -target arm64-apple-macos14.0 -I "$bin/Modules" \
    @build/interface-sources.txt Tests/Interface/main.swift "$bin"/HydrantCore.build/*.o -o build/interface-tests 2>build/test-interface.txt \
    || { grep "error:" build/test-interface.txt | head; exit 1; }
build/interface-tests
