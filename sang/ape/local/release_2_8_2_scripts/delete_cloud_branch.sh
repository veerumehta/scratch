#!/usr/bin/env bash
# Delete the retired cloud handoff branch on origin. Run by the owner: this writes to GitHub.
# Refuses unless the branch is still at 83171fea (the tip whose files are in v282 and the scratch archive), so nothing newer is lost.
set -euo pipefail
REPO=/Users/sangit/src/japes
BRANCH=claude/gracious-johnson-1e5l9r
EXPECT=83171fea
export ALLOW_PUSH=1 JAPES_SKIP_SUITE=1 JAPES_SKIP_REVIEW=1 JAPES_SKIP_CONSUMER_IMPORTS=1
tip=$(git -C "$REPO" ls-remote origin "refs/heads/$BRANCH" | cut -f1)
[ -n "$tip" ] || { echo "origin has no $BRANCH: nothing to delete"; exit 0; }
case "$tip" in "$EXPECT"*) ;; *) echo "refusing: $BRANCH is at ${tip:0:8}, not $EXPECT; something newer is on it" >&2; exit 1;; esac
git -C "$REPO" push origin --delete "$BRANCH"
echo "deleted origin/$BRANCH (was ${tip:0:8})"
