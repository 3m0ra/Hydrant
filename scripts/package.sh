#!/bin/bash
# Builds a release and wraps it in dist/Hydrant-<version>.dmg. Publishes nothing.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh release
app=build/Hydrant.app
# Debug symbols carry the paths, and so the user name, of the Mac that built the app.
strip -S -x "$app/Contents/MacOS/Hydrant"
codesign --force --sign - --options runtime --entitlements Configuration/Hydrant.entitlements "$app" 2>/dev/null
codesign --verify --strict "$app"
if grep -rlaE "/Users/|$(id -un)/" "$app"; then echo "The app contains paths of this Mac: not packaged" >&2; exit 1; fi
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' build/Hydrant.app/Contents/Info.plist)
stage=build/dmg; rm -rf "$stage"; mkdir -p "$stage" dist
ditto build/Hydrant.app "$stage/Hydrant.app"; ln -s /Applications "$stage/Applications"; cp LICENSE "$stage/"
hdiutil create -quiet -ov -volname Hydrant -srcfolder "$stage" -format UDZO "dist/Hydrant-$version.dmg"
(cd dist && shasum -a 256 "Hydrant-$version.dmg" | tee "Hydrant-$version.dmg.sha256")
