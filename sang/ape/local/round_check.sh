#!/bin/sh
# Quick checks for a round of work in the current worktree: the given tests, ruff, import contracts, and an em-dash scan of the
# diff against HEAD and of new untracked files. Run from the worktree root; pass pytest paths as arguments (none: skip pytest).
#   /Users/sangit/src/japes/scripts/local/round_check.sh tests/authority tests/test_authority.py
V=/Users/sangit/src/japes/.venv/bin
[ -d jazzx_sdk ] || { echo "run from a japes worktree root" >&2; exit 1; }
if [ "$#" -gt 0 ]; then
  $V/python -m pytest "$@" -q -p no:cacheprovider 2>&1 | tail -8
fi
$V/ruff check jazzx_sdk plato tests | tail -3
$V/lint-imports 2>&1 | tail -3
dash=$(printf '\342\200\224')
count=$( { git diff HEAD -U0 | grep '^+'; git ls-files -o --exclude-standard | xargs cat 2>/dev/null; } | grep -c "$dash")
echo "em-dashes added: $count"
git status --short
