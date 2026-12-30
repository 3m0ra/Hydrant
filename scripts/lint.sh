#!/bin/bash
# Enforces the safety and privacy rules that a machine can check. Usage: scripts/lint.sh
set -uo pipefail
cd "$(dirname "$0")/.."
failed=0
report() { [ -z "$2" ] || { echo "✘ $1"; echo "$2" | head -10; failed=1; }; }
code=(Hydrant Packages/HydrantCore/Sources)

report "File changes outside the Safety Engine" "$(/usr/bin/grep -rnE 'removeItem|trashItem|moveItem|replaceItem|\b(unlink|unlinkat|rmdir|rename|renamex_np|renameatx_np|truncate|removefile)\(|\.recycle\(' "${code[@]}" --include='*.swift' | /usr/bin/grep -vE 'SafetyEngine/SafetyEngine\.swift|// hydrant:own-file')"
report "Process execution" "$(/usr/bin/grep -rnE '\bProcess\(|NSTask|posix_spawn|\bsystem\(|NSAppleScript|dlopen' "${code[@]}" --include='*.swift')"
report "Network code" "$(/usr/bin/grep -rnE 'URLSession|import (Network|WebKit|CFNetwork)|NWConnection|CFStream|\bsocket\(' "${code[@]}" --include='*.swift')"
entitlements=$(plutil -convert json -o - Configuration/Hydrant.entitlements)
report "Unexpected entitlements" "$(echo "$entitlements" | /usr/bin/grep -oE 'com\.apple[a-zA-Z.-]+' | /usr/bin/grep -vxE 'com\.apple\.security\.(app-sandbox|files\.user-selected\.read-write|files\.bookmarks\.app-scope)')"
[[ "$entitlements" == *'app-sandbox":true'* ]] || { echo "✘ App Sandbox is off"; failed=1; }

# Everything that git would publish.
files=$(git ls-files -co --exclude-standard)
personal="$HOME"; email=$(git config --global user.email || true); [ -z "$email" ] || personal="$personal|$email"
report "Personal data" "$(echo "$files" | tr '\n' '\0' | xargs -0 /usr/bin/grep -InE "$personal|/Users/[a-z0-9._-]+/" 2>/dev/null | /usr/bin/grep -vE '/Users/(test|test2|other)/')"
report "Possible secrets" "$(echo "$files" | tr '\n' '\0' | xargs -0 /usr/bin/grep -InE 'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9-]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY' 2>/dev/null)"
[ $failed = 0 ] && echo "Lint passed"
exit $failed
