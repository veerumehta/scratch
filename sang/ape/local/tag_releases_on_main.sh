#!/usr/bin/env bash
# Tag released versions as vX.Y.Z, so services can pin a tag instead of a hash. Tags stay local until
# you push them; this script never pushes.
#
# Two modes.
#
# BACKFILL (no --version): every first-parent commit of origin/main that changes jazzx_sdk/_version.py
# is a release, and the tag goes on that commit. A tag that already exists is left alone.
#
#   ./tag_releases_on_main.sh                 list what would be tagged
#   ./tag_releases_on_main.sh --apply         create the tags locally, print the push command
#   FROM=v2.7.0 ./tag_releases_on_main.sh     only versions from 2.7.0 up (default: every version on main)
#
# ONE VERSION (--version X.Y.Z --ref REF): tag REF as vX.Y.Z while the release is still on its way to
# main (the plato push, the dev merge, the main merge), so a consumer can pin the name from the first push.
#
#   ./tag_releases_on_main.sh --version 2.7.6 --ref origin/dev            tag it (dry run)
#   ./tag_releases_on_main.sh --version 2.7.6 --ref origin/main --move    move it to main's commit
#   add --apply to create or move the local tag; the push command is printed for you to run.
#
# THE MOVE RULE. A tag may move until the release is on origin/main, and never after:
#   - an existing tag needs --move to go anywhere else (without it the script refuses);
#   - a tag whose commit is an ancestor of origin/main is final and is never moved;
#   - REF must carry the same version in jazzx_sdk/_version.py, so the wrong commit is never tagged;
#   - when the old and new commits differ in content (a further push of the same version), the move is
#     printed with CONTENT DIFFERS and the file count: consumers that re-lock then get different code;
#   - a tree-identical move (the same release as a plato, dev and main commit) changes only the history
#     the tag sits in.
# Moving a pushed tag takes a forced push (a repository tag rule may forbid it), and a clone that already
# fetched the tag keeps the old one until `git fetch --tags --force`. A lock file records the commit,
# so a consumer follows a move only when it re-locks.
set -euo pipefail

REPO="${JAPES_REPO:-/Users/sangit/src/japes}"
BASE="${BASE:-origin/main}"
VERSION_FILE="jazzx_sdk/_version.py"
FROM="${FROM:-}"
APPLY=0 MOVE=0 VERSION="" REF=""
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1; shift ;;
    --move) MOVE=1; shift ;;
    --version) VERSION="${2:?--version needs X.Y.Z}"; shift 2 ;;
    --ref) REF="${2:?--ref needs a ref}"; shift 2 ;;
    -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done

cd "$REPO"
git fetch origin --tags --quiet
git rev-parse --verify --quiet "$BASE" >/dev/null || { echo "refusing: $BASE not found" >&2; exit 1; }

version_at() { git show "$1:$VERSION_FILE" 2>/dev/null | sed -n 's/^__version__ = "\(.*\)"$/\1/p'; }

if [ -n "$VERSION" ]; then
  version="${VERSION#v}"
  tag="v$version"
  [ -n "$REF" ] || { echo "refusing: --version needs --ref" >&2; exit 2; }
  commit="$(git rev-parse --verify --quiet "$REF^{commit}")" || { echo "refusing: $REF not found" >&2; exit 1; }
  found="$(version_at "$commit")"
  [ "$found" = "$version" ] || { echo "refusing: $REF carries version '${found:-none}', not $version" >&2; exit 1; }

  if git rev-parse --verify --quiet "refs/tags/$tag" >/dev/null; then
    old="$(git rev-parse "refs/tags/$tag^{commit}")"
    if [ "$old" = "$commit" ]; then
      echo "already  $tag -> $(git rev-parse --short "$commit")"
      exit 0
    fi
    [ "$MOVE" = 1 ] || { echo "refusing: $tag exists at $(git rev-parse --short "$old"); pass --move to move it to $(git rev-parse --short "$commit")" >&2; exit 1; }
    if git merge-base --is-ancestor "$old" "$BASE"; then
      echo "refusing: $tag at $(git rev-parse --short "$old") is on $BASE: a tag on main is final and never moves" >&2
      exit 1
    fi
    echo "move     $tag  $(git rev-parse --short "$old") -> $(git rev-parse --short "$commit")  $(git log -1 --format=%s "$commit" | cut -c1-72)"
    if git diff --quiet "$old" "$commit" --; then
      echo "         tree identical: only the history the tag sits in changes"
    else
      echo "         CONTENT DIFFERS: $(git diff --name-only "$old" "$commit" -- | wc -l | tr -d ' ') files; consumers that re-lock get different code"
    fi
    action=move
  else
    echo "tag      $tag -> $(git rev-parse --short "$commit")  $(git log -1 --format=%s "$commit" | cut -c1-72)"
    action=create
  fi

  if [ "$APPLY" != 1 ]; then
    echo
    echo "dry run: nothing changed. Re-run with --apply."
    exit 0
  fi
  git tag -f -a "$tag" "$commit" -m "japes $version" >/dev/null
  echo
  echo "local tag $tag is now at $(git rev-parse --short "$commit"). Push when ready:"
  if [ -n "$(git ls-remote --tags origin "refs/tags/$tag")" ]; then
    echo "  git push --force origin refs/tags/$tag     (origin already has $tag: a forced push; a tag rule may forbid it)"
  else
    echo "  git push origin refs/tags/$tag"
  fi
  [ "$action" = move ] && echo "Clones that fetched the old tag need: git fetch --tags --force"
  exit 0
fi

planned=()
# Oldest first, so the list reads in release order.
for sha in $(git log --first-parent --reverse --format=%H "$BASE" -- "$VERSION_FILE"); do
  version="$(version_at "$sha")"
  [ -n "$version" ] || continue
  tag="v$version"
  if [ -n "$FROM" ] && [ "$(printf '%s\n%s\n' "${FROM#v}" "$version" | sort -V | head -n1)" != "${FROM#v}" ]; then
    continue
  fi
  if git rev-parse --verify --quiet "refs/tags/$tag" >/dev/null; then
    echo "exists   $tag -> $(git rev-parse --short "refs/tags/$tag^{commit}")"
    continue
  fi
  # A version that appears on two main commits (a revert, a re-bump) keeps its first commit.
  case " ${planned[*]:-} " in *" $tag "*) echo "repeat   $tag at $(git rev-parse --short "$sha") skipped"; continue ;; esac
  planned+=("$tag")
  echo "tag      $tag -> $(git rev-parse --short "$sha")  $(git log -1 --format=%s "$sha" | cut -c1-72)"
  if [ "$APPLY" = 1 ]; then
    git tag -a "$tag" "$sha" -m "japes $version"
  fi
done

[ "${#planned[@]}" -gt 0 ] || { echo "nothing to tag"; exit 0; }
if [ "$APPLY" = 1 ]; then
  echo
  echo "created ${#planned[@]} local tags. Push when ready:"
  echo "  git push origin ${planned[*]/#/refs/tags/}"
else
  echo
  echo "dry run: ${#planned[@]} tags would be created. Re-run with --apply."
fi
