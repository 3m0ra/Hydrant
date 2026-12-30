#!/bin/bash
# Builds Hydrant.app into build/. Usage: scripts/build.sh [debug|release] [--verbose]
# Uses Xcode when it works; otherwise compiles with the Swift toolchain alone.
set -euo pipefail
cd "$(dirname "$0")/.."
config=debug; verbose=0
for arg in "$@"; do case "$arg" in debug|release) config=$arg ;; --verbose) verbose=1 ;; *) echo "unknown: $arg" >&2; exit 2 ;; esac; done
mkdir -p build
log=build/build-output.txt
app=build/Hydrant.app
run() { if [ $verbose = 1 ]; then "$@" 2>&1 | tee "$log"; else "$@" >"$log" 2>&1; fi || { grep -m5 -E "error:|error " "$log" || tail -5 "$log"; echo "Build failed. Details: $log" >&2; exit 1; }; }

if xcodebuild -version >/dev/null 2>&1 && xcodebuild -list -project Hydrant.xcodeproj >/dev/null 2>&1; then
    name="$(tr '[:lower:]' '[:upper:]' <<<"${config:0:1}")${config:1}"
    run xcodebuild -project Hydrant.xcodeproj -scheme Hydrant -configuration "$name" -derivedDataPath build/DerivedData build
    rm -rf "$app"; ditto "build/DerivedData/Build/Products/$name/Hydrant.app" "$app"
    echo "Built $app ($config, Xcode)"
    exit 0
fi

echo "note: xcodebuild is not usable, falling back to swiftc (run: sudo xcodebuild -runFirstLaunch)" >&2
package=Packages/HydrantCore
run swift build --package-path $package -c $config --product HydrantCore
bin=$(swift build --package-path $package -c $config --show-bin-path)
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/strings
find Hydrant -name '*.swift' > build/sources.txt
flags=(-Onone -D DEBUG); [ $config = release ] && flags=(-O -whole-module-optimization)
run swiftc "${flags[@]}" -swift-version 6 -parse-as-library -module-name Hydrant \
    -target arm64-apple-macos14.0 -sdk "$(xcrun --show-sdk-path)" -I "$bin/Modules" \
    @build/sources.txt "$bin"/HydrantCore.build/*.o -o "$app/Contents/MacOS/Hydrant"
for catalog in Hydrant/Resources/*.xcstrings; do
    run xcrun xcstringstool compile "$catalog" --output-directory "$app/Contents/Resources"
done
cp Brand/AppIcon/AppIcon.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Hydrant</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>io.github.hydrant.Hydrant</string>
<key>CFBundleName</key><string>Hydrant</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
run codesign --force --sign - --options runtime --entitlements Configuration/Hydrant.entitlements "$app"
echo "Built $app ($config, swiftc)"
