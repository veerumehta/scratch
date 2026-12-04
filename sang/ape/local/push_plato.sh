#!/usr/bin/env bash
# Push local plato (the squash of the current version branch) and open the PR plato -> dev.
# `-y` (or PUSH_PLATO_YES=1) answers both prompts yes, for a run that has no terminal to type into.
set -euo pipefail
cd /Users/sangit/src/japes
YES="${PUSH_PLATO_YES:-}"
[ "${1:-}" = "-y" ] && YES=1
confirm() { [ -n "$YES" ] && { echo "$1 y (-y)"; return 0; }; read -r -p "$1 [y/N] " ok; [ "$ok" = "y" ]; }
git fetch origin
git merge-base --is-ancestor refs/remotes/origin/plato refs/heads/plato \
  || { echo "refusing: origin/plato is not an ancestor of local plato" >&2; exit 1; }
git merge-base --is-ancestor refs/remotes/origin/dev refs/heads/plato \
  || { echo "refusing: origin/dev is not in plato's history" >&2; exit 1; }
echo "plato $(git rev-parse --short refs/heads/plato): $(git log -1 --format=%s refs/heads/plato)"
echo "Open Dependabot alerts on main:"
gh api repos/JazzX-LLC/japes/dependabot/alerts \
  -q '.[] | select(.state=="open") | "\(.number) \(.security_advisory.severity) \(.dependency.package.name)"' || true
confirm "Push plato?" || { echo "not pushed."; exit 0; }
git push origin refs/heads/plato:refs/heads/plato
confirm "Open the PR plato -> dev?" || exit 0
subject="$(git log -1 --format=%s refs/heads/plato)"
gh pr create --repo JazzX-LLC/japes --base dev --head plato \
  --title "$subject" \
  --body "$subject"
