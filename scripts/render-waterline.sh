#!/bin/bash
# Draws the overview with invented data into build/waterline, without opening any window. Usage: scripts/render-waterline.sh
set -euo pipefail
cd "$(dirname "$0")/.."; out=build/waterline; mkdir -p "$out"
app=build/Render.app; rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swift build --package-path Packages/HydrantCore >build/render.txt 2>&1 || { grep "error:" build/render.txt; exit 1; }
bin=$(swift build --package-path Packages/HydrantCore --show-bin-path)
find Hydrant -name '*.swift' ! -name HydrantApp.swift >build/render-sources.txt
swiftc -wmo -num-threads "$(sysctl -n hw.activecpu)" -swift-version 6 -D DEBUG -module-name Render -target arm64-apple-macos14.0 -I "$bin/Modules" \
    @build/render-sources.txt Tests/Render/main.swift "$bin"/HydrantCore.build/*.o -o "$app/Contents/MacOS/Render" 2>build/render.txt \
    || { grep "error:" build/render.txt | head; exit 1; }
for catalog in Hydrant/Resources/*.xcstrings; do xcrun xcstringstool compile "$catalog" --output-directory "$app/Contents/Resources"; done
cat >"$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Render</string>
<key>CFBundleIdentifier</key><string>io.github.3m0ra.render</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
<key>LSUIElement</key><true/>
</dict></plist>
P
"$app/Contents/MacOS/Render" "$out" Brand/AppIcon/AppIcon.icns -AppleLanguages "(it)" 2>>build/render.txt
ls "$out" | wc -l
