#!/bin/bash
# Renders the main screens to build/snapshots. It opens real windows beyond the edge of the screen: ask before
# running it on a Mac someone is using. Usage: scripts/snapshots.sh <folder> [en|it]
# The folder comes from scripts/make-fixture.py.
# The images show this Mac's disk size: do not publish them without checking.
set -euo pipefail
cd "$(dirname "$0")/.."
fixture=$(cd "${1:?folder with synthetic files}" && pwd); lang=${2:-it}
scripts/build.sh debug >/dev/null 2>&1
app=build/Snapshots.app; out=$PWD/build/snapshots
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$out"
cp -R build/Hydrant.app/Contents/Resources "$app/Contents/"
sed 's/io.github.3m0ra.Hydrant/io.github.3m0ra.snapshots/; s/<string>Hydrant</<string>Snapshots</' build/Hydrant.app/Contents/Info.plist > "$app/Contents/Info.plist"
bin=$(swift build --package-path Packages/HydrantCore --show-bin-path)
find Hydrant -name '*.swift' ! -name HydrantApp.swift > build/snapshot-sources.txt
swiftc -wmo -num-threads "$(sysctl -n hw.activecpu)" -swift-version 6 -D DEBUG -module-name Snapshots -target arm64-apple-macos14.0 -I "$bin/Modules" \
    @build/snapshot-sources.txt Tests/Snapshots/main.swift "$bin"/HydrantCore.build/*.o -o "$app/Contents/MacOS/Snapshots"
HYDRANT_TEST_HOME="$fixture/home" "$app/Contents/MacOS/Snapshots" "$fixture" "$out" -AppleLanguages "($lang)" 2>build/snapshot-log.txt
ls "$out"
