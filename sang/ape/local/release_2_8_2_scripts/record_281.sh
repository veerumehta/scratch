#!/usr/bin/env bash
# Record the 2.8.1 squashes (dev and main) as merged, on dev and then on plato, so the next releases start from shared history.
# Run by the owner: it PUSHES dev and plato. Every tree stays equal to df5a566a (main, dev and plato are the same tree), so the suite,
# the review and the consumer-imports gate are skipped as they were for the 2.8.0 records.
#   1. dev:   merge -s ours origin/main   (scripts/local/record_squash_on_main.sh, in the dev worktree), push dev
#   2. plato: merge -s ours origin/dev    (scripts/local/record_dev_squash_on_plato.sh, in the main checkout), push plato
# Each step refuses unless there is nothing to lose; nothing is forced.
set -euo pipefail
MAIN=/Users/sangit/src/japes
DEV=/Users/sangit/src/japes-dev
export ALLOW_PUSH=1 JAPES_SKIP_SUITE=1 JAPES_SKIP_REVIEW=1 JAPES_SKIP_CONSUMER_IMPORTS=1
TREE=df5a566a

git -C "$MAIN" fetch origin
for r in main dev plato; do
  t=$(git -C "$MAIN" rev-parse --short "refs/remotes/origin/$r^{tree}")
  [ "$t" = "$TREE" ] || { echo "refusing: origin/$r tree is $t, expected $TREE" >&2; exit 1; }
done

echo "== 1. record main on dev"
[ "$(git -C "$DEV" branch --show-current)" = dev ] || { echo "refusing: $DEV is not on dev" >&2; exit 1; }
[ -z "$(git -C "$DEV" status --porcelain --untracked-files=no)" ] || { echo "refusing: $DEV has tracked changes" >&2; exit 1; }
git -C "$DEV" merge-base --is-ancestor refs/remotes/origin/dev HEAD || { echo "refusing: origin/dev is not an ancestor of the dev worktree" >&2; exit 1; }
if git -C "$DEV" merge-base --is-ancestor refs/remotes/origin/main HEAD; then
  echo "main is already an ancestor of dev"
else
  JAPES_REPO="$DEV" bash "$MAIN/scripts/local/record_squash_on_main.sh" --apply
fi
( cd "$DEV" && git push origin refs/heads/dev:refs/heads/dev 2>&1 | tee /tmp/record_281_dev_out.txt )

echo "== 2. record dev on plato"
git -C "$MAIN" fetch origin
[ "$(git -C "$MAIN" branch --show-current)" = plato ] || { echo "refusing: $MAIN is not on plato" >&2; exit 1; }
[ -z "$(git -C "$MAIN" status --porcelain --untracked-files=no)" ] || { echo "refusing: $MAIN has tracked changes" >&2; exit 1; }
( cd "$MAIN" && bash scripts/local/record_dev_squash_on_plato.sh --apply )
git -C "$MAIN" merge-base --is-ancestor refs/remotes/origin/main refs/heads/plato || { echo "refusing: origin/main is not in plato's history" >&2; exit 1; }
git -C "$MAIN" merge-base --is-ancestor refs/remotes/origin/dev refs/heads/plato || { echo "refusing: origin/dev is not in plato's history" >&2; exit 1; }
git -C "$MAIN" log --oneline refs/remotes/origin/plato..refs/heads/plato
( cd "$MAIN" && git push origin refs/heads/plato:refs/heads/plato 2>&1 | tee /tmp/record_281_plato_out.txt )
echo "done: dev and plato record the 2.8.1 squashes; tell opus-xrepo so v282 is rebuilt on the new plato tip"
