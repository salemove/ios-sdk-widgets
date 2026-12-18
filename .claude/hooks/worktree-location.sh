#!/bin/bash
# .claude/hooks/worktree-location.sh
#
# PreToolUse hook for Bash. Blocks `git worktree add` unless the new worktree
# goes to <folder that holds the main checkout>/worktrees/<task>/<repo name>,
# for example ../worktrees/mob-1234/ios-sdk.
# A new branch must start from origin/development, and the bare form, which
# lets git pick the branch name and the starting commit, is blocked.
#
# One folder per task keeps the worktrees of several repos for one ticket
# together, and keeps `scripts/local-core enable` in ios-sdk-widgets, which
# looks for ../ios-sdk, on the same ticket's Core.
#
# Worktrees that Claude Code makes itself (--worktree, subagent isolation) do
# not come through here.

input=$(cat)
command=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2> /dev/null)
printf '%s' "$command" \
  | grep -Eq '(^|[;&|(]|[[:space:]])git( -C [^ ]+)? worktree add([[:space:]]|$)' || exit 0

# With `git -C <repo>` the worktree belongs to that repo, which can be another
# one than this session's: a ticket often needs ios-sdk and ios-sdk-widgets.
repo=$(printf '%s' "$command" | sed -nE 's/.*git -C ([^ ]+) worktree add.*/\1/p' | tr -d "\"'")
cd "${repo:-$CLAUDE_PROJECT_DIR}" 2> /dev/null || exit 0
main_checkout=$(git worktree list --porcelain 2> /dev/null | sed -n '1s/^worktree //p')
[ -n "$main_checkout" ] || exit 0
repo_name=$(basename "$main_checkout")
worktrees_dir="$(dirname "$main_checkout")/worktrees"

block() {
  echo "Worktree not created: $1" >&2
  echo "Worktrees of $repo_name go to $worktrees_dir/<task>/$repo_name, where <task> is the ticket id in lower case (mob-1234) or a short task name. Give that path in full, with no variables. For another repo, use git -C <its main checkout> worktree add." >&2
  exit 2
}

# The arguments of `worktree add`, up to the end of that command.
arguments=$(printf '%s' "$command" | sed -E 's/.*worktree add//; s/(&&|\|\||[;|]).*//')
case "$arguments" in
  *'$'* | *'`'*) block "the path must be written out, not built from a variable or a command." ;;
esac

# The words that are not options or option values: the path, then the commit
# or branch to start from.
path=""
start=""
new_branch=0
skip_next=0
for word in $arguments; do
  word=${word//\"/}
  word=${word//\'/}
  if [ "$skip_next" = 1 ]; then
    skip_next=0
    continue
  fi
  case "$word" in
    -b | -B)
      new_branch=1
      skip_next=1
      ;;
    --reason) skip_next=1 ;;
    -*) ;;
    *)
      if [ -z "$path" ]; then
        path=$word
      elif [ -z "$start" ]; then
        start=$word
      fi
      ;;
  esac
done
[ -n "$path" ] || block "no path found in the command."

# Without a branch git names one after the folder, and without a start point
# it starts from whatever this checkout has checked out.
base="New work starts from development: git fetch origin development, then git worktree add <path> -b <branch> origin/development. To continue a branch that exists, name it after the path without -b."
if [ "$new_branch" = 1 ] && [ "$start" != origin/development ]; then
  block "a new branch must start from origin/development${start:+, not $start}. $base"
fi
if [ "$new_branch" = 0 ] && [ -z "$start" ]; then
  block "the command names no branch. $base"
fi

case "$path" in
  /*) ;;
  "~"*) block "write the path in full instead of using ~." ;;
  *) block "'$path' is a relative path, which depends on the folder the command runs in." ;;
esac

# Normalise without requiring the folder to exist.
path=$(python3 -c 'import os, sys; print(os.path.normpath(sys.argv[1]))' "$path" 2> /dev/null) \
  || block "the path could not be read."

task=${path#"$worktrees_dir"/}
task=${task%/"$repo_name"}
if [ "$path" != "$worktrees_dir/$task/$repo_name" ] || ! printf '%s' "$task" | grep -Eq '^[a-z0-9][a-z0-9._-]*$'; then
  block "'$path' is not under $worktrees_dir/<task>/$repo_name."
fi
exit 0
