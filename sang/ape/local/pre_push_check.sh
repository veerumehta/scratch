#!/usr/bin/env bash
# Run what CI runs, before pushing — so a red PR is something you chose, not something you found out.
#
# Author: Virendra Mehta <virendra.mehta@jazzx.ai>
#
# Mirrors .github/workflows/tests.yml, which is the only check in this repo that a laptop can
# reproduce: CodeQL, the security scan and the code-review bot are org-level workflows with no
# local equivalent, so a green run here means "the suite and the lock are fine", not "the PR will
# be green".
#
# Four things, cheapest first:
#   1. lock consistency   — pyproject changed without re-locking fails `poetry install` in CI
#                           before a single test runs, and nothing local notices
#   2. environment drift  — CI installs from poetry.lock with a fixed extras set; a laptop that
#                           has drifted runs a different suite than CI will
#   3. the suite          — `pytest -q -rfs`, the exact invocation from tests.yml
#   4. adversarial review — a second pass over the diff for the case the author did not think
#                           of; see scripts/local/adversarial_review.sh
#
# Install as a hook (opt-in, per clone — nobody else is forced into it):
#   ln -sf ../../scripts/local/pre_push_check.sh .git/hooks/pre-push
# Remove it with `rm .git/hooks/pre-push`. Bypass once with `git push --no-verify`, or
# `JAPES_SKIP_PREPUSH=1 git push`.
#
# Run it by hand any time:
#   ./scripts/local/pre_push_check.sh              # lock + drift + suite
#   ./scripts/local/pre_push_check.sh --quick      # lock + drift only, no suite, no review
#   JAPES_SKIP_SUITE=1 git push                    # skip the suite, keep the review
#   JAPES_SKIP_REVIEW=1 git push                   # keep the suite, skip the review
#   ./scripts/local/pre_push_check.sh --ci-versions  # suite against the versions the lock pins
#
# Step 4 is `adversarial_review.sh`, which stands alone and works in any repo:
#   ./scripts/local/adversarial_review.sh
#   cd ../common && ~/src/japes/scripts/local/adversarial_review.sh common

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1
# A hook run from a linked worktree is handed GIT_DIR and friends; a test that makes its own scratch directory and asks git
# about it ("is this a repository?") would otherwise be answered by this one. The throwaway-worktree branch below clears the same.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX

# The suite run prints each failing test's id as it fails (scripts/local/prepush_failures.py),
# besides the -rfs summary at the end.
PREPUSH_PLUGINS="$(git rev-parse --show-toplevel)/scripts/local"

if [[ "${JAPES_SKIP_PREPUSH:-}" == "1" ]]; then
    echo "pre-push: skipped (JAPES_SKIP_PREPUSH=1)"
    exit 0
fi

# git hands a pre-push hook one line per pushed ref on stdin ("local_ref local_sha remote_ref
# remote_sha"). Read it before anything else can consume it: steps 2e and 2f check the range being pushed,
# not whatever happens to be checked out. A run by hand has a terminal on stdin and no refs.
PUSH_REFS=""
[[ -t 0 ]] || PUSH_REFS=$(cat)
export PUSH_REFS

# A push that changes only handoff/ files (the shared cloud channel) has nothing to check.
if [[ -n "$PUSH_REFS" ]]; then
    only_handoff=1
    while read -r _ lsha _ rsha; do
        [[ "$rsha" == 0000000000000000000000000000000000000000 ]] && { only_handoff=0; break; }
        files=$(git diff --name-only "$rsha" "$lsha") || { only_handoff=0; break; }
        [[ -n "$files" ]] && ! grep -qv '^handoff/' <<<"$files" || { only_handoff=0; break; }
    done <<<"$PUSH_REFS"
    if (( only_handoff )); then echo "pre-push: only handoff/ files changed, nothing to check"; exit 0; fi
fi

# Every step checks the pushed commit, not whatever is checked out: a ref whose tree differs from
# a clean HEAD (another branch, or uncommitted edits in the tree) is re-run here in a throwaway
# worktree at its sha. The inner run sees HEAD == the pushed sha, so the range logic below is
# unchanged, and stamps land in the main checkout's directory.
ZERO_SHA=0000000000000000000000000000000000000000
if [[ -z "${JAPES_PREPUSH_IN_WORKTREE:-}" && -n "$PUSH_REFS" ]]; then
    root=$(git rev-parse --show-toplevel)
    needs_worktree=0
    while read -r _ lsha _ _; do
        [[ -z "${lsha:-}" || "$lsha" == "$ZERO_SHA" ]] && continue
        if [[ "$(git rev-parse "$lsha^{tree}")" != "$(git rev-parse 'HEAD^{tree}')" ]] || ! git diff --quiet HEAD --; then
            needs_worktree=1
        fi
    done <<< "$PUSH_REFS"
    if [[ "$needs_worktree" == "1" ]]; then
        outer_fail=0
        while read -r lref lsha rref rsha; do
            [[ -z "${lsha:-}" || "$lsha" == "$ZERO_SHA" ]] && continue
            wt=$(mktemp -d "${TMPDIR:-/tmp}/pre-push.XXXXXX")
            if ! git worktree add -q --detach "$wt" "$lsha"; then
                echo "pre-push: could not check out $lsha"
                outer_fail=1
                continue
            fi
            echo "pre-push: checking ${lsha:0:8} (${lref}) in a throwaway worktree"
            mkdir -p "$wt/scripts"
            ln -s "$root/scripts/local" "$wt/scripts/local"
            (
                cd "$wt" || exit 1
                unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
                export JAPES_PREPUSH_IN_WORKTREE=1
                export STAMP_DIR="$(cd "$root" && cd "$(git rev-parse --git-common-dir)" && pwd)/japes-prepush"
                export PYTHONPATH="$wt/jazzx_plato_client:$wt${PYTHONPATH:+:$PYTHONPATH}"
                scripts/local/pre_push_check.sh "$@" <<< "$lref $lsha $rref $rsha"
            ) || outer_fail=1
            git worktree remove --force "$wt"
        done <<< "$PUSH_REFS"
        exit "$outer_fail"
    fi
fi

QUICK=0
CI_VERSIONS=0
# A pass is recorded against the exact commit it verified. `git push` opens its connection to the
# remote *before* running this hook, so a hook that re-runs a 2-minute suite leaves that connection
# idle long enough for github to close it -- the checks pass and the push dies anyway. Running the
# script by hand and then pushing is the normal workflow, and the second run has nothing new to
# look at: same commit, same tree, same answer.
STAMP_DIR="${STAMP_DIR:-$(git rev-parse --git-dir)/japes-prepush}"
mkdir -p "$STAMP_DIR"
for arg in "$@"; do
    case "$arg" in
        --quick) QUICK=1 ;;
        --ci-versions) CI_VERSIONS=1 ;;
        -h|--help) sed -n '2,32p' "$0" | sed -E 's/^# ?//'; exit 0 ;;
    esac
done

# CI's extras, verbatim from tests.yml. mlflow/litellm/gemini/streaming/azure are deliberately out
# there, so a test needing one of them skips in CI and may well run here.
CI_EXTRAS="mcp templating finance pptx mlflow gemini formal plato azure ontology"
# Repo the Dependabot alerts are read from (step 2c).
REPO_SLUG="JazzX-LLC/japes"
fail=0
warn=0

say() { printf '\n\033[1m%s\033[0m\n' "$1"; }

head_sha=$(git rev-parse HEAD 2>/dev/null || echo none)
dirty=$(git status --porcelain 2>/dev/null | md5 2>/dev/null || git status --porcelain | md5sum | cut -d" " -f1)
stamp="$STAMP_DIR/$head_sha-${dirty:-clean}"

if [[ -f "$stamp" && "${JAPES_FORCE_PREPUSH:-}" != "1" ]]; then
    echo "pre-push: already verified $(git rev-parse --short HEAD) with this tree ($(cat "$stamp"))."
    echo "          re-run with JAPES_FORCE_PREPUSH=1 to check again."
    exit 0
fi

# ── 1. lock consistency ───────────────────────────────────────────────────────
say "1/4  poetry.lock vs pyproject.toml"
if ! command -v poetry >/dev/null 2>&1; then
    echo "  ! poetry not on PATH — skipping (CI installs with it, so this check is worth having)"
    warn=1
elif poetry check --lock >/dev/null 2>&1; then
    echo "  ok  lock is consistent with pyproject"
else
    # `poetry check` also emits style warnings that are not lock problems; only the lock line fails.
    if poetry check --lock 2>&1 | grep -qi "lock file.*not consistent\|outdated"; then
        echo "  FAIL  lock is stale — CI's \`poetry install\` will fail before any test runs."
        echo "        fix: poetry lock   (then commit poetry.lock)"
        fail=1
    else
        echo "  ok  lock is consistent (pyproject style warnings ignored)"
    fi
fi

# ── 2. environment drift ──────────────────────────────────────────────────────
say "2/4  local environment vs what CI installs"
python - "$CI_EXTRAS" <<'PY'
import re, sys, pathlib, importlib.metadata as md

ci_extras = set(sys.argv[1].split())
lock = pathlib.Path("poetry.lock")
if not lock.exists():
    print("  ! no poetry.lock — skipping"); raise SystemExit(0)

# Parse each `[[package]]` block for its name, version and source type. Deliberately not a TOML load: the lock is large and
# this only needs three fields, so a dependency-free scan keeps the hook fast to start. A path, directory or git source is
# the checkout's own code, not a release CI downloads, so it is not compared.
text = lock.read_text()
pinned = {}
for block in text.split("[[package]]")[1:]:
    name = re.search(r'^name = "([^"]+)"', block, re.M)
    version = re.search(r'^version = "([^"]+)"', block, re.M)
    source = re.search(r'^\[package\.source\]\ntype = "([^"]+)"', block, re.M)
    if name and version and not (source and source.group(1) in ("directory", "file", "git", "url")):
        pinned[name.group(1)] = version.group(1)

# Behind the lock is what hides a failure: CI runs the newer release, so a green run here says nothing about it. Ahead is
# reported once, as a count, because a newer release is usually harmless; the packages whose behavior has changed a test
# result before are named so a jump in one of them is not lost in the count.
MATTERS = ("packaging", "sqlalchemy", "sqlmodel", "starlette", "pydantic", "pydantic-core", "openai", "openai-agents",
           "anthropic", "pytest", "pytest-asyncio")
MAJOR_JUMPS_SHOWN = 5
from packaging.version import InvalidVersion, Version

behind, ahead = [], []
for name, want in sorted(pinned.items()):
    try:
        have = md.version(name)
    except md.PackageNotFoundError:
        continue                      # an extra this environment does not install
    try:
        order = (Version(have) > Version(want)) - (Version(have) < Version(want))
    except InvalidVersion:
        order = 0 if have == want else None
    if order is None or order == 0:
        continue
    (ahead if order > 0 else behind).append((name, want, have))

if behind:
    print(f"  FAIL  {len(behind)} package(s) are BEHIND poetry.lock (CI installs the newer release; a green run here proves nothing about it):")
    for name, want, have in behind:
        print(f"      {name:34} lock {want:14} local {have}")
    print("    raise them to the lock's pins, or run --ci-versions to test against the pins.")
if ahead:
    jumps = [(name, want, have) for name, want, have in ahead if Version(have).major > Version(want).major]
    named = [(name, want, have) for name, want, have in ahead if name in MATTERS and (name, want, have) not in jumps]
    print(f"  !  {len(ahead)} package(s) are ahead of poetry.lock; CI runs the older release.")
    for name, want, have in (jumps[:MAJOR_JUMPS_SHOWN] + named):
        print(f"      {name:34} lock {want:14} local {have}" + ("   (major)" if (name, want, have) in jumps else ""))
    if len(jumps) > MAJOR_JUMPS_SHOWN:
        print(f"      ... and {len(jumps) - MAJOR_JUMPS_SHOWN} more major jump(s)")
if not behind and not ahead:
    print("  ok  every locked package matches the lock")

# Extras CI does not install: a test needing one skips there and runs here, so a local pass can
# cover ground CI never sees.
EXTRA_PKGS = {"mlflow": "mlflow", "litellm": "litellm", "gemini": "google-genai",
              "azure": "azure-ai-documentintelligence"}


def installed(pkg: str) -> bool:
    try:
        md.version(pkg)
        return True
    except md.PackageNotFoundError:
        return False


present = [e for e, pkg in EXTRA_PKGS.items() if e not in ci_extras and installed(pkg)]
if present:
    print(f"  ! installed beyond CI's extras: {', '.join(sorted(present))}")
    print("    tests that skip in CI will run here — a local pass may cover more than CI does.")
PY

# ── 2b. workstation paths in tracked files ────────────────────────────────────
say "2b/4  absolute home paths in tracked files"
# A path like /Users/<someone>/src leaks one machine's layout into the shared tree, and where it
# guards a test it makes that test silently no-op for everyone else -- which the suite cannot
# report, because a test that never runs never fails. Tracked files only: scripts/local/ is
# gitignored and is exactly where such a path belongs.
leaks=$(git ls-files -z -- '*.py' '*.toml' '*.yaml' '*.yml' '*.cfg' \
        | xargs -0 grep -nE '"/(Users|home)/[a-z]|'"'"'/(Users|home)/[a-z]' 2>/dev/null)
if [[ -n "$leaks" ]]; then
    echo "  FAIL  workstation path in a tracked file:"
    echo "$leaks" | sed 's/^/        /'
    echo "        drive it from an environment variable, or move the file to scripts/local/"
    fail=1
else
    echo "  ok  no workstation paths in tracked files"
fi

# ── 2c. open dependency vulnerabilities ───────────────────────────────────────
say "2c/4  open Dependabot alerts on the default branch"
# Alerts are computed against the DEFAULT branch's dependency graph, not the branch being pushed,
# so nothing about a feature branch surfaces them -- they are easy to carry for weeks without
# noticing. The distinction that matters is whether upstream has shipped a fix:
#   * a patched version exists  -> actionable now, blocks the push
#   * no patched version yet    -> nothing to bump to, warn and move on
# Never fails on tooling: no gh, no auth, or no network means "not checked", not "blocked". A
# security gate that stops you working offline gets disabled, and then it checks nothing at all.
if ! command -v gh >/dev/null 2>&1; then
    echo "  --  skipped (gh not installed)"
elif ! alerts=$(gh api "repos/$REPO_SLUG/dependabot/alerts" --paginate \
        -q '.[] | select(.state=="open") | [.security_advisory.severity, .dependency.package.name, (.security_vulnerability.first_patched_version.identifier // "none"), .security_advisory.ghsa_id] | @tsv' 2>/dev/null); then
    echo "  --  skipped (gh cannot reach the API -- offline, or not authenticated)"
else
    actionable=$(printf '%s\n' "$alerts" | awk -F'\t' 'NF && $3 != "none"')
    unpatched=$(printf '%s\n' "$alerts" | awk -F'\t' 'NF && $3 == "none"')
    if [[ -n "$actionable" ]]; then
        echo "  FAIL  open alert with a fix available:"
        printf '%s\n' "$actionable" | awk -F'\t' '{printf "        %-8s %-24s -> %s  (%s)\n", $1, $2, $3, $4}'
        echo "        bump the floor in pyproject.toml and relock, or dismiss the alert with a reason"
        fail=1
    fi
    if [[ -n "$unpatched" ]]; then
        echo "  warn  open alert with no fixed version upstream (nothing to bump to):"
        printf '%s\n' "$unpatched" | awk -F'\t' '{printf "        %-8s %-24s  (%s)\n", $1, $2, $4}'
        echo "        confirm the vulnerable code path is unreachable from japes, and record why"
        warn=1
    fi
    [[ -z "$actionable$unpatched" ]] && echo "  ok  no open Dependabot alerts"
fi

# ── 2d. models the providers serve that we do not track ───────────────────────
# One cheap list call per provider (about two seconds, cached for a day), never a failure: no key,
# no network or a provider error is "not checked". On a terminal it offers to ignore what it
# found. The price diff (`scripts/update_model_pricing.py`) takes about a minute, so it is not run
# here: this only reminds when it has not been run for a week.
say "2d/4  models the providers serve that model_data.json does not track"
if [[ "${JAPES_SKIP_MODEL_CHECK:-}" == "1" ]]; then
    echo "  --  skipped (JAPES_SKIP_MODEL_CHECK=1)"
else
    model_started=$(date +%s)
    python scripts/check_new_models.py --cache "$STAMP_DIR/models-cache.json" || echo "  --  model check failed to run (ignored)"
    echo "  ($(( $(date +%s) - model_started ))s)"
    price_stamp="$STAMP_DIR/price-diff-last-run"
    if [[ ! -f "$price_stamp" || -n "$(find "$price_stamp" -mtime +7 2>/dev/null)" ]]; then
        echo "  --  prices not compared against the vendors' pages for over a week:"
        echo "      python scripts/update_model_pricing.py && touch \"$price_stamp\""
    fi
fi

# ── 2e. British spelling in what is being pushed ─────────────────────────────
# The repo is US English. Only added lines and commit messages in the pushed range are checked, so
# words already in the tree stay until someone touches them. `uk-ok` on a line, or
# JAPES_SKIP_SPELLING=1, is the escape for a quoted external name.
say "2e/4  British spelling in what is being pushed"
python "$(git rev-parse --show-toplevel)/scripts/local/check_us_spelling.py"
# 1 is a British spelling added; 2 is "could not check" (no git range), which never blocks a push.
[[ $? -ne 1 ]] || fail=1

# ── 2f. plan references in what is being pushed ──────────────────────────────
# Tracked text must not name a gitignored file (a plan, a status note, the CHANGELOG, the session guide) or use a
# plan's private labels (K3, Phase 4, UAF): the reader cannot open them. File names, paths and the label shapes
# that measured no false positives fail the push; the rest warn. `plan-ref-ok` on a line, or
# JAPES_SKIP_PLAN_REFS=1, is the escape.
say "2f/4  plan references in what is being pushed"
python "$(git rev-parse --show-toplevel)/scripts/local/check_plan_refs.py"
# 1 is a plan reference added; 2 is "could not check" (no git range), which never blocks a push.
[[ $? -ne 1 ]] || fail=1

# ── 2f2. names the sibling repositories import from jazzx_sdk ────────────────────────────────────
# Every `from jazzx_sdk... import name` in juno, assistant, macer, jazzx-assistant, jaci and k9 is looked up in this tree (AST, nothing
# imported). A removed or moved name fails the push: add an alias or a guide line, or JAPES_SKIP_CONSUMER_IMPORTS=1 with the reason in the PR.
say "2f2/4  names the sibling repositories import"
python "$(git rev-parse --show-toplevel)/scripts/local/check_consumer_imports.py" --root "$(git rev-parse --show-toplevel)"
# 1 is an import that no longer resolves; 2 is "could not check", which never blocks a push.
[[ $? -ne 1 ]] || fail=1

# ── 2g. layering: logic added under plato/ that a second host might need ──────────────────────────
# plato/ is the hosted shell (routes, page wiring, boot, job entry points, seed data); logic lives in jazzx_sdk. Lists the
# functions of 15+ lines added under plato/ that name no HTTP type, as questions ("would a second host need it?"). Warn only:
# it never fails the push.
say "2g/4  layering: logic added under plato/ (warn only)"
PUSH_REFS="$PUSH_REFS" python "$(git rev-parse --show-toplevel)/scripts/local/check_plato_layering.py" || true

# ── 2h. layering: client methods added with no abstraction above the client ───────────────────────
# Higher-level abstractions live in the fabric layer so consumers rarely need the client. Lists the public methods a push adds
# to a service client that nothing under jazzx_sdk or plato (outside the clients) calls, as questions: who is the consumer and
# what layer do they stand at (a service calling the generated client directly is a reason to stay at the client)? Warn only.
say "2h/4  layering: client methods with no fabric abstraction (warn only)"
PUSH_REFS="$PUSH_REFS" python "$(git rev-parse --show-toplevel)/scripts/local/check_fabric_layering.py" || true

# ── 3. the suite ──────────────────────────────────────────────────────────────
# `JAPES_SKIP_SUITE=1` keeps the review, which `--quick` does not: the review is the step that
# catches what a green suite does not, and the suite is the slow one. Symmetric with the
# `JAPES_SKIP_REVIEW=1` that already existed for the other direction.
if [[ "$QUICK" == "1" || "${JAPES_SKIP_SUITE:-}" == "1" ]]; then
    if [[ "$QUICK" == "1" ]]; then
        say "3/4  suite skipped (--quick)"
    else
        say "3/4  suite skipped (JAPES_SKIP_SUITE=1) -- the review below still runs"
    fi
else
    if [[ "$CI_VERSIONS" == "1" ]]; then
        say "3/4  pytest -q -rfs  (against poetry.lock's pins)"
        SHIM="${TMPDIR:-/tmp}/japes-ci-shim"
        # Shadow only the packages whose pins differ, on PYTHONPATH — a venv rebuild takes minutes
        # and this takes seconds, and neither the project venv nor any sibling repo is touched.
        rm -rf "$SHIM"
        pins=$(python - <<'PY'
import re, pathlib, importlib.metadata as md
text = pathlib.Path("poetry.lock").read_text()
pinned = dict(re.findall(r'^name = "([^"]+)"\nversion = "([^"]+)"', text, re.M))
out = []
for name in ("openai", "openai-agents"):
    want = pinned.get(name)
    try:
        have = md.version(name)
    except md.PackageNotFoundError:
        have = None
    if want and have and want != have:
        out.append(f"{name}=={want}")
print(" ".join(out))
PY
)
        if [[ -n "$pins" ]]; then
            echo "  pinning: $pins"
            python -m pip install -q --target "$SHIM" --no-deps $pins || { echo "  FAIL  could not install pins"; exit 1; }
            # Prepended, never replaced: the throwaway worktree puts its own tree and client on PYTHONPATH.
            PYTHONPATH="$SHIM:$PREPUSH_PLUGINS${PYTHONPATH:+:$PYTHONPATH}" python -m pytest -q -rfs -p prepush_failures || fail=1
            rm -rf "$SHIM"
        else
            echo "  local already matches the lock; running normally"
            PYTHONPATH="$PREPUSH_PLUGINS${PYTHONPATH:+:$PYTHONPATH}" python -m pytest -q -rfs -p prepush_failures || fail=1
        fi
    else
        say "3/4  pytest -q -rfs"
        PYTHONPATH="$PREPUSH_PLUGINS${PYTHONPATH:+:$PYTHONPATH}" python -m pytest -q -rfs -p prepush_failures || fail=1
    fi
fi

# ── 4. adversarial review of the outgoing diff ────────────────────────────────
# Lives in its own script: it is the only step here that is not japes-specific -- the others read
# poetry.lock, a fixed CI extras set and a hardcoded Dependabot slug, while this one just reads a
# diff -- so a sibling repo can run it directly:
#
#   cd ../common && ~/src/japes/scripts/local/adversarial_review.sh common
if [[ "$QUICK" == "1" || "${JAPES_SKIP_REVIEW:-}" == "1" ]]; then
    say "4/4  review skipped"
else
    # Repo-relative, not `dirname $0`: the hook is installed as a symlink into .git/hooks, and
    # BASH_SOURCE holds the *symlink* path, so dirname gave .git/hooks and the review never ran.
    # This script already cd'd to the toplevel on line 1, so the path below is well defined.
    # Each pushed ref is reviewed at its own sha (a throwaway worktree when it is not HEAD).
    if ! "$(git rev-parse --show-toplevel)/scripts/local/review_pushed.sh" japes; then
        fail=1
    fi
fi

echo
if [[ "$fail" == "1" ]]; then
    echo "pre-push: FAILED — push blocked. Override with: git push --no-verify"
    exit 1
fi
# Record the pass against this exact commit+tree, and drop stamps for anything else: a stamp for a
# commit that has been amended away is a claim about a tree nobody can check.
# Stamped only by a run that skipped nothing: the stamp is a claim that this commit+tree passed
# the gate, and a run with the suite or the review turned off did not.
if [[ "$QUICK" != "1" && "${JAPES_SKIP_SUITE:-}" != "1" && "${JAPES_SKIP_REVIEW:-}" != "1" ]]; then
    find "$STAMP_DIR" -type f ! -name "$(basename "$stamp")" -delete 2>/dev/null || :
    date -u "+%Y-%m-%dT%H:%M:%SZ" > "$stamp"
fi
# Names what actually ran. The fixed list said "suite + review" whichever of them had been
# skipped, which is a green summary claiming a check nobody performed.
ran="lock + paths + deps"
[[ "$QUICK" == "1" || "${JAPES_SKIP_SUITE:-}" == "1" ]] || ran="$ran + suite"
[[ "$QUICK" == "1" || "${JAPES_SKIP_REVIEW:-}" == "1" ]] || ran="$ran + review"
if [[ "$warn" == "1" ]]; then
    echo "pre-push: ok, with warnings above (see 2c) [$ran]. CodeQL and the security scan still run on the PR."
else
    echo "pre-push: ok ($ran). CodeQL and the security scan still run on the PR."
fi
exit 0
