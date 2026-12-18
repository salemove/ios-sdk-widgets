#!/bin/bash
# .claude/hooks/pre-commit-check.sh
#
# PreToolUse hook for Bash. When Claude is about to run `git commit` and the
# working tree has code changes, runs scripts/check.sh first and blocks the
# commit if it fails.
#
# A working tree that already passed is not checked again, so several commits
# made from one verified state cost one run. Commits made by people in their
# own terminal do not come through here.

input=$(cat)
command=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2> /dev/null)
printf '%s' "$command" \
  | grep -Eq '(^|[;&|(]|[[:space:]])git( -C [^ ]+)? commit([[:space:]]|$)' || exit 0

cd "$CLAUDE_PROJECT_DIR" || exit 0

# Only code can break the checks; documentation and settings commits pass.
git status --porcelain \
  | grep -Eq '\.(swift|pbxproj|xcscheme|xctestplan|xcconfig|strings|stencil|plist)$|\.xcassets/|Package\.(swift|resolved)$|\.swiftlint\.yml$|scripts/check\.sh$' \
  || exit 0

# Identify the working tree by the tree object it would make, without touching
# the real index.
index=$(mktemp "${TMPDIR:-/tmp}/check-index.XXXXXX")
cp "$(git rev-parse --git-path index)" "$index"
tree=$(GIT_INDEX_FILE="$index" git add -A > /dev/null 2>&1 && GIT_INDEX_FILE="$index" git write-tree)
rm -f "$index"

stamp=.build/check/last-passed-tree
if [ -n "$tree" ] && [ "$(cat "$stamp" 2> /dev/null)" = "$tree" ]; then
  exit 0
fi

mkdir -p .build/check/logs
log=.build/check/logs/pre-commit.log
if bash scripts/check.sh > "$log" 2>&1 < /dev/null; then
  echo "$tree" > "$stamp"
  exit 0
fi

echo "scripts/check.sh failed, so the commit was not made:" >&2
tail -n 80 "$log" | tail -c 8000 >&2
echo "Fix the failure and commit again. If a check is wrong or you can't reach something, don't work around it. Say what's blocking you." >&2
exit 2
