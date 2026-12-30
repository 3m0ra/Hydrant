#!/bin/bash
# Runs complete tasks with the app's own model on synthetic files, without a window. Usage: scripts/trial.sh
# It moves synthetic files to the Trash and puts them back.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p build .scratch
work=$(mktemp -d "$PWD/.scratch/model.XXXXXX")
# The preferences of the trial program, which macOS keeps outside the folder.
trap 'rm -rf "$work"; defaults delete hydrant-trial >/dev/null 2>&1 || true' EXIT
base="$work/trial"; scripts/make-fixture.py "$base" >/dev/null
swift build --package-path Packages/HydrantCore >build/trial.txt 2>&1 || { grep "error:" build/trial.txt; exit 1; }
bin=$(swift build --package-path Packages/HydrantCore --show-bin-path)
find Hydrant -name '*.swift' ! -name HydrantApp.swift >build/trial-sources.txt
swiftc -swift-version 6 -module-name Trial -target arm64-apple-macos14.0 -I "$bin/Modules" \
    @build/trial-sources.txt Tests/Trial/main.swift "$bin"/HydrantCore.build/*.o -o build/hydrant-trial
# History stays inside the trial folder too.
mkdir -p "$base/container"
CFFIXED_USER_HOME="$base/container" HYDRANT_TEST_HOME="$base/home" build/hydrant-trial "$base"
