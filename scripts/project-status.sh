#!/bin/bash
# Short project summary for the start of a session. Usage: scripts/project-status.sh
cd "$(dirname "$0")/.."
echo "Branch: $(git branch --show-current)"
echo "Last commit: $(git log -1 --format='%h %s (%cr)' 2>/dev/null || echo none)"
echo "Changed files: $(git status --porcelain | wc -l | tr -d ' ')"; git status --porcelain | head -10
grep -m1 '^Milestone' docs/STATUS.md
echo "Last full test, not necessarily of this code: $(cat build/last-test.txt 2>/dev/null || echo 'never run here')"
echo "Open problems:"; grep '^## ' docs/KNOWN_ISSUES.md | sed 's/^## /- /'
