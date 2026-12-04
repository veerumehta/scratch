#!/usr/bin/env bash
# A second pass over the outgoing diff, looking for the case the author did not think of.
#
# Author: Virendra Mehta <virendra.mehta@jazzx.ai>
#
# The check the others structurally cannot make. The suite proves the cases I thought of; ruff
# proves the mechanical rules; neither reads the code looking for the case I did not think of.
# Every defect the PR reviewer has found here was of that kind -- an excluded input
# (`range(1, 24)` where 0 was the bug), a comment claiming a guarantee the code did not enforce, a
# handler enumerating three exception types and missing the fourth. Same model as the author, but a
# different job: reviewing a diff with no memory of writing it is not the same task as re-reading
# your own work, and that framing is where the findings come from.
#
# Its own script rather than a step inside `pre_push_check.sh`, because it is the one part of that
# check that is not japes-specific: the other steps read poetry.lock, a fixed CI extras set and a
# hardcoded Dependabot slug, while this one reads a diff. Every git command here is cwd-relative,
# so it reviews whatever checkout it is run from.
#
#   ./scripts/local/adversarial_review.sh                 # this repo, against its upstream
#   cd ../common && ~/src/japes/scripts/local/adversarial_review.sh common
#
# The name is optional -- it defaults to the checkout's directory -- and only keeps two repos' temp
# files apart and says which one is being reviewed.
#
# Exits 1 when the review reports a defect, 0 otherwise (including when it cannot run: a missing
# reviewer CLI, an empty diff, or an inconclusive review are not failures). Exits 3 when the spend
# cap stopped it before every slice was reviewed: that is not a PASS, and the slices left out are
# named. Exits 2 for a bad setting, or for an engine whose cost it cannot measure (below).
#
# SPEND. `REVIEW_MAX_USD` (default 35, the user's standing authorization per review: see the spend
# note) caps what one run may spend. Slices run in waves of `REVIEW_PARALLEL` (default 8, so all at
# once). Before anything is spent each slice is estimated (its lines times `REVIEW_USD_PER_LINE`,
# default 0.0008); an estimated total over the cap stops the run with exit 3 and nothing spent. Each
# slice then runs under its own `--max-budget-usd`: its estimate times `REVIEW_HEADROOM` (default 2),
# scaled so the budgets sum to at most the cap, so the cap holds however the slices overlap. A slice
# its budget stops returns no verdict (inconclusive, not a PASS) and its spend is counted. The cost
# of each slice comes back with its verdict (claude: `total_cost_usd`) and is summed after the wave.
# Codex reports no cost and takes no budget, so the cap cannot be enforced there: it is refused
# unless `REVIEW_UNMETERED_OK=1` (the slice cap still applies).
# `REVIEW_DRY_RUN=1` runs the whole loop with no provider call, taking each slice's cost from the
# comma-separated `REVIEW_DRY_RUN_COSTS` by slice number (the last repeats), to prove the stop.
#
# `REVIEW_ENGINE` picks the reviewer: `claude` (the default) or `codex`. Both read the same prompt
# and diff on stdin, run read-only against the checkout, and must end with the same VERDICT line.

set -uo pipefail
# Live lines (findings as the reviewer writes them) go to the run's own stdout, which a slice's captured output does not reach.
exec 3>&1

cd "$(git rev-parse --show-toplevel)" || exit 1

REPO="${1:-$(basename "$(git rev-parse --show-toplevel)")}"
# A diff this size does not fit one useful pass, and a review that skims is worse than none.
MAX_LINES="${REVIEW_MAX_LINES:-4000}"
REVIEW_ENGINE="${REVIEW_ENGINE:-claude}"
# Claude is pinned to the top tier at high effort: see the invocation in `review_one` for why this
# is not left to the CLI's own config. A full model name, not an alias, for the same reason: an
# alias moves when a new model ships. Codex takes its own configured default unless overridden.
case "$REVIEW_ENGINE" in
    claude) default_model="claude-opus-5-5"; default_effort="high" ;;
    codex)  default_model=""; default_effort="" ;;
    *) echo "  ! REVIEW_ENGINE must be claude or codex, not '$REVIEW_ENGINE'"; exit 2 ;;
esac
# The most one run may spend on the reviewer, in USD; see SPEND above. One named setting, not a literal below.
MAX_USD="${REVIEW_MAX_USD:-35}"
# Slices run in waves of this many at once; every slice is bounded by its own budget, so the waves cannot overspend.
PARALLEL="${REVIEW_PARALLEL:-8}"
# What one diff line costs the reviewer, in USD: about 3 USD for a 4000-line slice in past runs. A slice's
# estimate is its lines times this; the estimates are summed before anything is spent.
USD_PER_LINE="${REVIEW_USD_PER_LINE:-0.0008}"
# A slice's own budget is its estimate times this (and then scaled so the budgets sum to at most MAX_USD).
HEADROOM="${REVIEW_HEADROOM:-2}"
# Tenths of a second to wait for the session-file lock before treating it as stale (10 seconds).
LOCK_TRIES=100
DRY_RUN="${REVIEW_DRY_RUN:-}"
spent_usd=0
REVIEW_MODEL="${REVIEW_MODEL:-$default_model}"
REVIEW_EFFORT="${REVIEW_EFFORT:-$default_effort}"

say() { printf '\n\033[1m%s\033[0m\n' "$1"; }

say "adversarial review of what is being pushed ($REPO, $REVIEW_ENGINE ${REVIEW_MODEL:-default model})"

if [[ -z "$DRY_RUN" ]] && ! command -v "$REVIEW_ENGINE" >/dev/null 2>&1; then
    echo "  ! $REVIEW_ENGINE not on PATH — skipping the review"
    exit 0
fi
if [[ -z "$DRY_RUN" && "$REVIEW_ENGINE" == codex && -z "${REVIEW_UNMETERED_OK:-}" ]]; then
    echo "  ! codex reports no cost, so REVIEW_MAX_USD ($MAX_USD) cannot be enforced; not running."
    echo "    Set REVIEW_UNMETERED_OK=1 to run it anyway (only the slice cap, $((${REVIEW_MAX_SLICES:-8})) slices, applies)."
    exit 2
fi

# `REVIEW_UPSTREAM` to review an arbitrary range -- a already-pushed commit, or a slice plan you
# want to see -- without moving the branch.
upstream="${REVIEW_UPSTREAM:-$(git rev-parse --abbrev-ref '@{upstream}' 2>/dev/null || echo "origin/$(git rev-parse --abbrev-ref HEAD)")}"
if ! git rev-parse --verify -q "$upstream" >/dev/null; then
    echo "  ! no upstream ($upstream) — reviewing the last commit instead"
    upstream="HEAD~1"
fi

# `REVIEW_EXCLUDE`: space-separated paths (files or directories) left out of the diff, the line count
# and the slices. For generated output (a client spec, a lockfile) that no reviewer can judge and that
# would take whole slices. The files stay in the tree; only their diff is dropped. Empty by default.
xspec=()
for excluded in ${REVIEW_EXCLUDE:-}; do xspec+=(":(exclude)$excluded"); done
[[ "${#xspec[@]}" -gt 0 ]] && echo "  excluding from the diff: ${REVIEW_EXCLUDE}"

# Resolved once, here. Everything downstream -- the diff, the transcript header, the baseline the
# next round reads -- has to name the same commit, and `HEAD` does not stand still: this loop
# commits and amends while a review is running, so a later `git rev-parse HEAD` answers about a
# tree this pass never saw.
reviewed_head="$(git rev-parse HEAD)"

# `.$$` on every working file: two reviews at once -- a push while a loop round is running, or
# two repos pushed together -- otherwise share these paths and read each other's diff.
run="${TMPDIR:-/tmp}/$REPO-push-review.$$"
# Swept on the way out: the findings live in the transcript below, so the diff, the prompt and the
# per-slice replies are scratch. Without this the pid that stops them colliding also stops them
# ever being reused, so they pile up one set per push.
# The state records what this run *saw*, not what it approved, so a BLOCK still narrows the next
# round -- the findings are carried forward with it. Set later, once `$transcript` exists; both
# handlers run on the same EXIT.
save_state() {
    # A round that reached a verdict, not one that merely started. `-s` was the first version and
    # it is satisfied by the five-line header, so an interrupted run left a baseline naming a
    # transcript with no findings -- and the next round then diffed nothing against it and skipped
    # itself with "nothing changed since the last review". A killed round must cost a re-run, not
    # a silently skipped one.
    [[ -z "$DRY_RUN" ]] || return 0          # a dry run's PASS is not a verdict anyone reviewed
    [[ -n "${transcript:-}" ]] && grep -q '^VERDICT:' "$transcript" 2>/dev/null || return 0
    # The commit that was *reviewed*, not `HEAD` as it stands at exit. A fix committed or amended
    # while the pass was still running moves HEAD, and a baseline naming a commit these findings
    # were never about is worse than no baseline: the next round then diffs from a tree nobody
    # reviewed, and silently calls the result "since the last review".
    printf '%s\t%s\t%s\n' "$upstream" "$reviewed_head" "$transcript" > "$state_file"
}
trap 'rm -rf "$run".* 2>/dev/null || :; save_state' EXIT

# What this loop already reviewed, so a round costs the change rather than the branch. The state
# is the HEAD it last saw against this upstream; the diff below is then `<that>..HEAD`, which is a
# two-tree diff and so survives the `--amend` every round of this loop performs.
#
# The full range still gets reviewed: `pre_push_check` reviews `@{upstream}...HEAD` with no state
# to narrow it, and `REVIEW_FULL=1` forces it here. That matters, because a defect in code this
# round did not touch cannot be found by an incremental pass -- the previous findings are carried
# in below so it can at least tell what its own last pass concluded.
state_dir="$(git rev-parse --show-toplevel)/scripts/local/.reviews"
# A dry run keeps its transcript and state in scratch, swept on exit: a fake PASS must never become the baseline a real
# round narrows against.
[[ -n "$DRY_RUN" ]] && state_dir="$run.state"
mkdir -p "$state_dir"
state_file="$state_dir/.state"
prior_head=""
prior_transcript=""
if [[ -z "${REVIEW_FULL:-}" ]]; then
    if [[ -r "$state_file" ]]; then
        # `upstream<TAB>head<TAB>transcript`, so a different range does not inherit the wrong
        # state.
        IFS=$'\t' read -r saved_upstream saved_head saved_transcript < "$state_file" || :
    else
        # No state yet, but the transcripts have been kept all along: the newest one records the
        # commit it reviewed and the range it used, so the first run after this feature starts
        # narrow instead of paying one more full pass to bootstrap itself.
        # Newest transcript that reached a verdict, for the same reason `save_state` checks:
        # an interrupted round leaves a header-only file, and taking that as the baseline would
        # skip the round it was supposed to seed.
        saved_transcript="$(grep -l '^VERDICT:' $(ls -t "$state_dir"/*.md 2>/dev/null) \
                            </dev/null 2>/dev/null | head -1)"
        if [[ -r "${saved_transcript:-}" ]]; then
            header="$(sed -n 's/^- range: \(.*\) (\([0-9a-f][0-9a-f]*\))$/\1\t\2/p' \
                      "$saved_transcript" | head -1)"
            saved_upstream="${header%%$'\t'*}"
            saved_head="${header##*$'\t'}"
            # Only the plain `<upstream>...HEAD` form: a sliced or `since the last review` label
            # does not name a base this can diff from.
            [[ "$saved_upstream" == *"...HEAD" ]] && saved_upstream="${saved_upstream%...HEAD}" \
                || saved_upstream=""
        fi
    fi
    # What the baseline has to support is `git diff <saved_head> <reviewed_head>`, which is a
    # two-tree diff: it reads both trees and does not care how their histories relate. The
    # ancestry between them is therefore the wrong question, and asking it was the bug -- this
    # loop amends every round, an amended commit is NOT an ancestor of its replacement, and the
    # same-tree fallback cannot rescue it because the round's whole purpose is to change the
    # tree. So every round fell through to the full range, and the incremental mode this state
    # exists to drive had never once run.
    #
    # What is still worth checking is that the baseline belongs to the work being reviewed rather
    # than to some other branch, so that the two trees are two versions of one change and not two
    # unrelated ones. That is an ancestry test on the *upstream*, not on the head: whatever
    # `saved_head` is now, it grew from the same base.
    #
    # An identical tree needs no special case: the diff below comes out empty and the run already
    # reports "nothing changed since the last review" and exits.
    if [[ -n "${saved_head:-}" && "${saved_upstream:-}" == "$upstream" ]] \
       && git cat-file -e "$saved_head^{commit}" 2>/dev/null; then
        if git merge-base --is-ancestor "$upstream" "$saved_head" 2>/dev/null; then
            prior_head="$saved_head"
            [[ -r "${saved_transcript:-}" ]] && prior_transcript="$saved_transcript"
        else
            echo "  --  state names $(git rev-parse --short "$saved_head"), which did not grow" \
                 "from $upstream; reviewing the full range"
        fi
    fi
fi

diff_file="$run.diff"
if [[ -n "$prior_head" ]]; then
    git diff "$prior_head" "$reviewed_head" -- . ${xspec[@]+"${xspec[@]}"} > "$diff_file" 2>/dev/null || : > "$diff_file"
    if [[ ! -s "$diff_file" ]]; then
        echo "  ok  nothing changed since the last review ($(basename "${prior_transcript:-none}"))"
        exit 0
    fi
    # The upstream check above says the baseline grew from the same base; it cannot say it is a
    # version of *this* work, because `.state` is keyed by the upstream's label and two branches
    # can share one. The trees answer it: a real prior round is nearer to HEAD than the upstream
    # is, so a "delta" bigger than the whole branch is two unrelated changes held against each
    # other. Prefer the full range, which is at least true.
    narrow_lines=$(wc -l < "$diff_file" | tr -d ' ')
    full_lines=$(git diff "$upstream...$reviewed_head" -- . ${xspec[@]+"${xspec[@]}"} 2>/dev/null | wc -l | tr -d ' ')
    if [[ "$narrow_lines" -gt "$full_lines" ]]; then
        echo "  --  state names $(git rev-parse --short "$prior_head"), whose delta against HEAD" \
             "($narrow_lines lines) is larger than the whole branch ($full_lines); it is not a"
        echo "      prior round of this work — reviewing the full range"
        prior_head=""
        prior_transcript=""
    fi
fi
if [[ -n "$prior_head" ]]; then
    base="$prior_head"
    range_label="$(git rev-parse --short "$prior_head")..HEAD (since the last review)"
    diff_range="$prior_head $reviewed_head"
else
    base="$upstream..."
    range_label="$upstream...HEAD"
    diff_range="$upstream...$reviewed_head"
    git diff $diff_range -- . ${xspec[@]+"${xspec[@]}"} > "$diff_file" 2>/dev/null || : > "$diff_file"
fi
lines=$(wc -l < "$diff_file" | tr -d ' ')

if [[ "$lines" -eq 0 ]]; then
    echo "  ok  nothing to review"
    exit 0
fi
review_out="$run.out"

# A transcript per run, so findings survive the push that produced them and can be read back
# later ("the hook found something") without re-running the review. Kept, not overwritten: two
# pushes in a row would otherwise leave only the second, and the first is the one that blocked.
# `.last-review.md` points at the newest for the common case.
review_dir="$(git rev-parse --show-toplevel)/scripts/local/.reviews"
mkdir -p "$review_dir"
transcript="$review_dir/$(date -u '+%Y%m%dT%H%M%SZ')-$$.md"
: > "$transcript"
ln -sf "$transcript" "$(git rev-parse --show-toplevel)/scripts/local/.last-review.md"

# Bounded, so a long session does not accumulate them without limit. `+N` starts printing AT the
# Nth, so the bare `REVIEW_KEEP` deleted the newest-but-29 and kept one fewer than it advertised --
# which bites exactly when a long loop makes the older rounds worth reading.
ls -t "$review_dir"/*.md 2>/dev/null | tail -n +"$(( ${REVIEW_KEEP:-30} + 1 ))" \
    | xargs rm -f 2>/dev/null || :
{
    echo "# adversarial review -- $REPO"
    echo
    echo "- when: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    echo "- range: $range_label ($(git rev-parse --short "$reviewed_head"))"
    echo "- diff: $lines lines"
    echo
} >> "$transcript"

# The diff arrives with the instructions on stdin. The reviewer runs read-only (see
# `run_reviewer`) so it can inspect the checkout without altering the tree it is judging.
prompt_file="$run.prompt"
cat > "$prompt_file" <<'PROMPT'
You are reviewing a diff that is about to be pushed. Report only defects you can point at in this
diff. No praise, no summary, no style opinions, no suggestions to add documentation, with one
exception: a public name, parameter, default, refusal or number that the diff removes or changes
for a caller needs an alias, a deprecation or an upgrade-guide line, and you say so when it has none.

Weight these highest, because they are what has actually shipped broken here before:
- an input the code excludes: empty, zero, one, None, and the boundary of every range or loop
  (a test sweeping `range(1, N)` when 0 is a valid input is the classic instance)
- a comment, docstring or name that claims a guarantee the code does not enforce
- an exception handler that enumerates types and misses one the block can raise, or that sits
  above the line that actually raises
- an error swallowed so that a caller's mistake is returned as an ordinary result
- a hardcoded absolute path, one machine's layout, or a consumer/repo name in shipped code
- a declared branch condition with no predicate behind it
- a fix applied in one place where a sibling has the same defect
- a knob, guard or capability added to one member of a family and not the others: the clients
  wrapping a service, the fabric stores, the routers an app mounts, the providers behind one
  interface. Check the whole family, not just the nearest sibling -- if three share a shape and
  one got the change, the other two are latent until shown otherwise

More checks, because they are what a diff-local read has missed before. Each is a [DEFECT] when
the trigger is reachable, else a [NOTE]:
- Behavior changes for callers. Find every default, refusal, returned number and timing the diff
  changes, and check each against the upgrade guide and CHANGELOG entry in the diff. Each changed
  default, refusal or number is its own [DEFECT] (a slug naming it, such as `fireworks-refusal-unguided`,
  `per-request-cost-unguided`, `status-poll-extra-query`), not an item in a list: when its trigger is
  reachable by a caller, a changed default or number that no guide line names is a finding even
  when the new behavior is correct. A list of changes is only acceptable for [NOTE]s.
  Two kinds are easy to read past, so check them on purpose: (a) a changed default or constant of a
  time, count or size (a wait, a timeout, a cap, a budget) is compared with the windows in HOST
  CONTRACTS, and one that equals or exceeds a host's own window (a 5 s wait against a 5 s drain
  grace) is a [DEFECT] naming the host, whether or not the diff changed the number; (b) a changed
  retry or backoff rule (what is retried, for how long, with what jitter, what gives up at once) is a
  behavior change however it is worded, and needs a guide line like any other default.
- Host contracts. The HOST CONTRACTS section below says how each known host calls the SDK
  (cancellation windows, poll cadence, which totals it prices itself, retry and timeout settings,
  the names it imports). Judge a change against those facts: a new wait, query, retry or default on
  a path a host calls, a removed or moved name a host imports, a total whose pricing a host does
  itself. Also a new call, query or retry on a read path any caller polls (status, wait, list),
  including the SDK's own wait (`wait_for_process` polling `status`), whether or not a known host
  does: each poll pays it. A new query that can wait a full timeout on every poll is a [DEFECT]
  unless the diff caches the "query unsupported" answer or gates it; name the path and the cadence
  the contracts give, or say the cadence is UNKNOWN.
  Cite the section and line you relied on. Say nothing when the diff touches none.
- A rule widened or narrowed. For a filter, redaction, validation or matching rule the diff changes,
  ask both directions: what does it now let through that it must still block, and what does it
  now block or scrub that it must still allow (a suffix rule that also matches `page_token`,
  a pattern that also catches a benign name). The diff needs a test for each direction; a missing
  one is a finding, naming the input.
- The family of a fix. When the diff fixes or guards one site, or adds a clamp, floor or guard at one
  call site (a negative `input_tokens` clamped where one provider reads usage, say), grep the pattern
  (Grep tool) and list
  every site of the same shape with its state (fixed here, fixed elsewhere, still open). Each site
  still open is its own [DEFECT] naming file:line (for the negative `input_tokens` clamp, the
  provider that subtracts two cache buckets with no floor), not a note about the family; do not
  report any when the diff already covers them all.
- Compatibility paths. A name kept importable from an old path only by a re-export (often
  `# noqa: F401`) needs a comment naming it as the kept path and a test that imports it from both
  locations; without the test a lint cleanup can remove it. A missing test is a [DEFECT]
  (`reexport-unguarded`). Reading the re-export as proof the old path works is not a check.
- Defaults are reviewed. A provider default model whose card has an empty `reviewed_by` or
  `reviewed_on` is a [DEFECT] (slug `unsigned-default-card`): the UNSIGNED DEFAULT CARDS section
  below lists them by script when there are any; a default the diff changes to one of them is the
  trigger, and any listed default is reported once.

Check the placement of every file the diff ADDS (a new-file header in the diff), against the repo's
placement guideline, and report each violation as a [PLACEMENT] finding:
- it lives in the package that owns its subject (a kernel header claim beside the kernel client in
  `jazzx_sdk/clients/`, a guidance record under `jazzx_sdk/fabric/guidance/`), not in a nearby
  package that merely imports it;
- a new module directly in the `jazzx_sdk/` root is only cross-cutting core (models, identity,
  registry, scope claims); anything else there needs a stated reason in its docstring;
- a directory past about 25 modules, or a cluster of five related new files in one directory,
  should be a subpackage;
- a new test goes in a subfolder of `tests/` named for the area it covers, matching the package
  path (`tests/fabric/guidance/` for `jazzx_sdk/fabric/guidance/`), not in the flat `tests/` root,
  unless the commit says why;
- a host-specific or customer-specific name (a claim, a header, a tenant, a lender) is pack or
  host configuration, not an SDK module or a constant in shipped SDK code.
Name the file and the directory it belongs in. Say nothing when every new file is placed correctly.

Tag every finding with exactly one of:

  [DEFECT]  wrong behaviour, and you can name the concrete input or state that produces it. The
            trigger must be something a caller can actually reach, not a hypothetical shape.
  [SYMMETRY] this diff solves something in a place-specific way when the same shape already
            exists elsewhere in THIS repo, and the consistent version is no more code: logic
            duplicated in a caller that belongs in the layer below, a rule stated in a test that
            the library cannot apply, a constant repeated instead of shared, a fix that reads as
            local when the layer could own it.
  [PLACEMENT] a file this diff adds is in the wrong place by the rules above; same line shape as
            the others, slug such as `new-module-in-sdk-root`. Report at most three.
  [NOTE]    everything else: a comment that could be more precise, a claim that is true but
            narrower than stated, a naming or structure preference, a test that could assert more.

A [SYMMETRY] finding must name the specific existing file or symbol it should line up with, and
the generalization must be at least as small as what the diff does. Anything else is speculation:
do not raise it because another repository does it differently, because a future caller might want
it, or because an abstraction would be tidier. A capability nobody has asked for twice is not a
symmetry finding. Report at most two, and say nothing if the diff's shape is already the
consistent one.

Report at most three [NOTE]s and put them after the defects and symmetry findings. Do not raise a
[NOTE] whose only substance is that prose could be worded better -- say nothing instead.

Start every finding on its own line, in exactly this shape and nothing else -- no `#` heading, no
bold, no bullet, nothing at all before the tag:

  [DEFECT] path/to/file.py:120 :: short-slug -- one sentence on the defect

`path:line` is where it lives. `slug` is two to four hyphenated lowercase words naming the defect
itself rather than the file -- `fico-floor-not-encoded`, `naive-as-of-not-coerced`,
`orphaned-wrap-fragments`. Give the same defect the same slug in every round even after its line
moves, and never reuse one slug for two defects in a file: `path :: slug` is the key a later round
matches on to tell "still open" from "new", and it is how a finding can be retired without being
re-argued. Then, on the lines after it, the concrete input or state that triggers it. If you are
not confident it is a real defect, tag it [NOTE] or leave it out.

Do not use `##` headings anywhere in your reply. This reply is concatenated with others into one
transcript and `##` is what separates them.

Then rate every finding, on its own line, as `IMPORTANCE: high|medium|low -- <blast radius>`:

  high    silent wrong data, a credential or identity leak, or a failure a caller cannot see. Fix
          before this lands.
  medium  reachable, but it fails loudly or the caller can work around it. Fix or file, the
          author's call.
  low     no reachable trigger in any shipped configuration, or the cost of hitting it is one
          confusing log line. A `TODO` in the code is a complete response to these.

The blast radius is what you actually checked, not an adjective: name the call sites you
enumerated, the configurations that can reach the code, and whether anything outside this repo
depends on it. "Small blast radius" with nothing behind it is worse than no rating, because the
author will act on it. If you could not establish who reaches the code, say `IMPORTANCE: unknown`
and say what you could not determine -- do not guess low.

A `TODO(...)` already sitting on the code is a claim about blast radius, and it is checkable like
any other. Check it, then act on the result:

  * the claim holds -- say so on one line beginning `CHECKED:` (a plain line, not a heading) and
    do NOT raise it as a finding. The author has weighed it; repeating it costs a round and
    changes nothing.
  * the claim is wrong, or the code is worse than the `TODO` admits -- raise it, rate it, and say
    which part of the deferral does not hold. A `TODO` is not cover for a `high`.

Some findings have already been reported and accepted as they stand -- an extraction artifact in a
vendored corpus nobody will re-run, a shape the author has decided to live with. They arrive below
under `ACCEPTED FINDINGS`, one `path :: slug` per line. Those are settled, and a settled finding is
not a defect this diff introduces. Do not report one again, do not re-argue it, and do not restate
it as a [NOTE]: write `ACCEPTED: <path :: slug>` once, and nothing else about it. The one exception
is the same one that applies to a `TODO`: if the code around it has changed so that it is now worse
than its key describes, raise that as a new finding and say which part of the acceptance stopped
holding.

A test carrying a `skip` marker whose reason names a `TODO` is parked deliberately. Do not raise
findings about it, and do not count it as missing coverage: say `PARKED: <test> (<todo>)` once and
move on. If you believe a parked test hides a defect in *shipped* code, raise that defect on the
code, not on the test.

Test-only findings -- a harness that could be more faithful, an assertion that could be tighter,
duplication between test files -- are `low` unless you can name the shipped-code defect they would
have caught. For those, a `TODO` plus a `skip` is a complete response and the expected one; say so
in the finding rather than asking for the test to be rewritten. Never propose deleting or weakening
a test that currently catches something: name what it catches instead.

Report as you go: the moment you confirm a finding, write it at once as its own message in the shape
above, then keep investigating. Your last message must still carry every finding in full.

The last line of your reply must be exactly `VERDICT: BLOCK` if you reported one or more [DEFECT],
or `VERDICT: PASS` otherwise -- [SYMMETRY], [PLACEMENT] and [NOTE] findings never block, however strongly you
hold them. They are for the author to weigh, not a gate.
PROMPT

# Files a contributor's commit added (a PR or a cherry-pick) are not placed by us: the reviewer skips them for
# [PLACEMENT] and names them once in a single [NOTE].
foreign_added="$(python3 "$(dirname "$0")/commit_authors.py" "$upstream" 2>/dev/null || true)"
if [[ -n "$foreign_added" ]]; then
    {
        printf '\nThese files in the diff were added by other authors (path, author). Do not raise [PLACEMENT] for them; '
        printf 'name them once in one [NOTE] saying their placement was not checked:\n'
        printf '%s\n' "$foreign_added"
    } >> "$prompt_file"
fi

# Layering: logic lives in jazzx_sdk and plato/ is the hosted shell. Asked only when the diff changes Python under plato/.
if git diff --name-only ${diff_range:-} -- plato 2>/dev/null | grep -q '^plato/.*\.py$'; then
    {
        printf '\nThis diff changes Python under plato/. Layering rule: logic lives in jazzx_sdk; plato/ is the hosted shell '
        printf '(routes, page wiring, boot, job entry points, seed and demo data), and jazzx_sdk must not import plato. '
        printf 'Flag new logic added under plato/ that is not hosting-specific (it names no HTTP type, and another host built '
        printf 'on the SDK would plausibly need the same behavior) as a [SYMMETRY] finding: name the jazzx_sdk module that owns '
        printf 'its subject, name the sibling places under plato/ that do the same (the whole family, not one), and cite this rule. '
        printf 'Say nothing for routes, handlers, page wiring, boot and job entry points, or data that only Plato ships.\n'
    } >> "$prompt_file"
fi

# Fabric layering: higher-level abstractions live in the fabric layer. Asked only when the diff adds a method to a service client.
if git diff ${diff_range:-} -- jazzx_sdk/clients 2>/dev/null | grep -qE '^\+\s+(async )?def [a-z]'; then
    {
        printf '\nThis diff adds methods under jazzx_sdk/clients/. Rule: higher-level abstractions live in the fabric layer so '
        printf 'consumers rarely need the client. Flag a new capability exposed only at the client layer, with no fabric-level '
        printf 'abstraction, as a [SYMMETRY] finding: name the fabric module that should expose it (collections, entities, docs, graph, '
        printf 'rag, canonical, global_config, or a new store) and cite the rule, or say why its consumers stand below the fabric '
        printf '(a service that calls the generated client directly is the example). Methods on the Strict and Workspace wrappers, the '
        printf 'mock and kh_protocol.py mirror the client and are not capabilities. Say nothing when each new method has its fabric home '
        printf 'in the same diff.\n'
    } >> "$prompt_file"
fi

# Public surface: names, signatures and OpenAPI elements the range removed or changed, by script (public_surface_diff.py), so the
# reviewer starts from the list instead of finding removals by reading. Each removal must be accounted for.
surface_old="${prior_head:-$(git merge-base "$upstream" "$reviewed_head" 2>/dev/null || true)}"
surface_report=""
if [[ -n "$surface_old" ]]; then
    surface_report="$(python3 "$(dirname "$0")/public_surface_diff.py" "$surface_old" "$reviewed_head" 2>/dev/null || true)"
fi
if [[ -n "$surface_report" && "$surface_report" != public\ surface:* ]]; then
    {
        printf '\nPUBLIC SURFACE: a script diffed the public names, signatures and OpenAPI spec between the base and this head. '
        printf 'Every REMOVED, SIGNATURE, API REMOVED and API CHANGED line below needs an account in the diff or the checkout: an alias '
        printf 'at the old path, a deprecation, a line in the upgrade guide, or an entry in scripts/local/.reviews/accepted.md with a '
        printf 'reason. Report each one with none as a [DEFECT] (slug `unaccounted-removal-<name>`, importance high when a host in the host-contracts note imports it) naming the line; a removal you cannot check is a [NOTE]. MOVED lines are accounted for when the old '
        printf 'path still imports the name. A MODULE REMOVED line is a [DEFECT], one per package group (slug unaccounted-module-moves-PACKAGE), unless the old path still imports or the guide in this diff lists each old path and its replacement; a docs rule allowing no alias holds only when a release note in the diff lists each new path, and a note outside the diff does not count. REMOVED PRIVATE '
        printf 'lines are underscore members of public classes that a host or test may reach: account for them the same way.\n\n%s\n' "$surface_report"
    } > "$run.surface"
    # Slice 1 (or the single pass) gets the whole report; later slices a pointer, so one removal is reported once.
    modules_removed="$(printf '%s\n' "$surface_report" | sed -n 's/^MODULE REMOVED: //p')"
    names_moved="$(printf '%s\n' "$surface_report" | sed -n 's/.*(\([0-9][0-9]*\) names)$/\1/p' | paste -sd+ - | bc 2>/dev/null)"
    printf '\nPUBLIC SURFACE: the removals list went to slice 1 (%s modules removed, %s names moved, none aliased unless the old path still imports). Report a removal only if this slice'"'"'s own diff shows one the list would not.\n' \
        "${modules_removed:-0}" "${names_moved:-0}" > "$run.surface_pointer"
fi

# Provider defaults whose model card is unsigned, by script: a default nobody confirmed.
unsigned_cards="$(python3 "$(dirname "$0")/unsigned_default_cards.py" "$reviewed_head" 2>/dev/null || true)"
if [[ -n "$unsigned_cards" ]]; then
    # Slice 1 (or the single pass) reports each once; later slices get a pointer.
    printf '\nUNSIGNED DEFAULT CARDS (script, at the reviewed head):\n%s\n' "$unsigned_cards" >> "$run.surface"
    printf '\nUNSIGNED DEFAULT CARDS: listed in slice 1, which reports them; do not report them again.\n' >> "$run.surface_pointer"
fi

# Host contracts: how each known host calls the SDK, from their code, so a change is judged against it.
host_contracts="$(dirname "$0")/../status/review_process/note_host_contracts_draft.md"
if [[ -r "$host_contracts" ]]; then
    { printf '\nHOST CONTRACTS (facts from the hosts'"'"' code; UNKNOWN means not established):\n\n'; cat "$host_contracts"; } >> "$prompt_file"
fi

# Findings the author has retired without fixing them. `TODO(...)` on the code and a `skip` marker
# on a test are the only two closures the prompt above offers, and both are code constructs: a row
# in a pack YAML has nowhere to put either, so a corpus finding the author declines can only be
# reported again next round, and again after that. This file is the channel those findings lack --
# one `path :: slug` per line, `#` comments and blank lines ignored.
accepted_file="$state_dir/accepted.md"
if [[ -s "$accepted_file" ]]; then
    # Two plain greps rather than one alternation: `\?` in a BRE is a GNU extension and this
    # script runs wherever the checkout is.
    accepted_keys="$run.accepted"
    grep -v '^[[:space:]]*#' "$accepted_file" | grep -v '^[[:space:]]*$' > "$accepted_keys" || :
    if [[ -s "$accepted_keys" ]]; then
        echo "  --  carrying $(wc -l < "$accepted_keys" | tr -d ' ') accepted finding(s)"
        {
            echo
            echo "── ACCEPTED FINDINGS ─────────────────────────────────────────────────────────"
            echo
            cat "$accepted_keys"
        } >> "$prompt_file"
    fi
fi

# What the last round concluded, appended to the prompt so this one verifies instead of
# re-deriving. Without it an incremental diff is strictly less information than a full one: the
# reviewer would see this round's edits with no idea which finding they answer.
if [[ -n "$prior_transcript" ]]; then
    {
        echo
        echo "── the previous round on this branch ──────────────────────────────────────────────"
        echo
        echo "The diff you were given is ONLY what changed since that round. These were its"
        echo "findings, verbatim:"
        echo
        # 120 was about one slice of a four-slice transcript, so the accounting step below was
        # being asked about findings it had mostly not been shown.
        sed -n '6,'"${REVIEW_PRIOR_LINES:-800}"'p' "$prior_transcript"
        echo
        echo "Do two things, in this order:"
        echo
        echo "1. For each finding above, one line: \`WAS: <path :: slug> --"
        echo "   FIXED | STILL OPEN | REGRESSED\`, and for anything but FIXED say in a clause what"
        echo "   still holds. Judge it against the tree, not against the diff -- a finding can be"
        echo "   fixed by a change this diff does not contain. Do not re-argue a finding the"
        echo "   author declined with a \`TODO\` whose claim checks out; that is CHECKED, not open."
        echo "2. Then review the diff for defects it introduces, under the rules above. A finding"
        echo "   you already reported and marked STILL OPEN is not reported twice -- the line from"
        echo "   step 1 is the whole report for it."
        echo
        echo "You are not being asked to re-review the branch. Code this diff does not touch was"
        echo "covered by the round above and is covered again in full before the push."
    } >> "$prompt_file"
fi

# ── sessions ──────────────────────────────────────────────────────────────────────────────────────
# A fix round on a range this loop already reviewed resumes that range's Claude session instead of
# paying for the whole prompt and the rules again, and the reviewer then still holds what it said.
# What bounds it, so a long loop cannot anchor on its own first pass:
#   * a new range, a full pass (`REVIEW_FULL`) or a range whose baseline is not what the session saw
#     starts a fresh session;
#   * after `REVIEW_MAX_RESUMES` resumed rounds (default 3) the next one starts fresh;
#   * a delta larger than `REVIEW_RESUME_MAX_PERCENT` (default 50) of the whole range is a
#     different review, and starts fresh.
# One line per `upstream<TAB>label<TAB>session<TAB>resumes<TAB>head`: the tree the session last saw.
# Only a round that reached a verdict is recorded, as with `.state`.
sessions_file="$state_dir/.sessions"
MAX_RESUMES="${REVIEW_MAX_RESUMES:-3}"
RESUME_MAX_PERCENT="${REVIEW_RESUME_MAX_PERCENT:-50}"

# `resumable_session <label>`: prints `<session> <resumes so far>` when this round may resume it.
resumable_session() {
    [[ "$REVIEW_ENGINE" == claude && -n "$prior_head" && -r "$sessions_file" ]] || return 1
    local up lbl sid n head
    while IFS=$'\t' read -r up lbl sid n head; do
        [[ "$up" == "$upstream" && "$lbl" == "$1" ]] || continue
        [[ "$head" == "$prior_head" ]] || return 1
        [[ "$n" -lt "$MAX_RESUMES" ]] || return 1
        [[ $(( ${narrow_lines:-0} * 100 )) -le $(( ${full_lines:-0} * RESUME_MAX_PERCENT )) ]] || return 1
        echo "$sid $n"
        return 0
    done < "$sessions_file"
    return 1
}

# `remember_session <label> <session> <resumes>`: the session this range's next fix round resumes.
remember_session() {
    # Slices run at once, each in its own subshell: the file is rewritten under a lock, and the temp name is unique per call (macOS bash 3.2 has no BASHPID).
    local keep lock="$sessions_file.lock" tries=0
    keep="$(mktemp "$sessions_file.XXXXXX")"
    until mkdir "$lock" 2>/dev/null; do
        tries=$((tries + 1))
        [[ "$tries" -le "$LOCK_TRIES" ]] || { rmdir "$lock" 2>/dev/null; tries=0; }   # a lock left by a killed run
        sleep 0.1
    done
    { [[ -r "$sessions_file" ]] && awk -F'\t' -v u="$upstream" -v l="$1" '!($1==u && $2==l)' "$sessions_file"
      printf '%s\t%s\t%s\t%s\t%s\n' "$upstream" "$1" "$2" "$3" "$reviewed_head"
    } > "$keep" && mv "$keep" "$sessions_file"
    rmdir "$lock"
}

# The prompt of a resumed round: the session already holds the rules, the accepted findings and
# what it reported, so this says what is being asked of it now, and the diff follows.
write_resume_prompt() {
    cat > "$1" <<'RESUME'
This is a fix round on the review you gave earlier in this session. The diff below is only what
changed since that round. Keep every rule, the reporting shape and the final VERDICT line from your
first message. Do two things, in this order:

1. For each finding you reported before, one line: `WAS: <path :: slug> -- FIXED | STILL OPEN |
   REGRESSED`, and for anything but FIXED say in a clause what still holds. Judge it against the
   tree, not against the diff: a finding can be fixed by a change this diff does not contain, and a
   change that looks like a fix may not be one. A finding the author declined with a `TODO` whose
   claim checks out is CHECKED, not open.
2. Then review the delta for defects it introduces. A finding you mark STILL OPEN is not reported
   twice: the line from step 1 is the whole report for it.

Write each finding as its own message the moment you confirm it, and the `WAS:` lines as soon as you
have judged them; your last message must still carry everything and the VERDICT line.

You are not re-reviewing the branch; the part this diff does not touch was covered earlier and is
covered again in full before the push.
RESUME
}

# The reviewer CLI: prompt and diff on stdin, the final message into "$1", diagnostics into "$2".
# Read-only either way: Codex by its sandbox; Claude by `dontAsk`, which denies every tool not
# named in `--allowedTools`, with the writing tools also disallowed outright.
run_reviewer() {
    local out="$1" log="$2"
    if [[ -n "$DRY_RUN" ]]; then
        # No provider call: the verdict is a PASS and the cost is the next of REVIEW_DRY_RUN_COSTS (a counter file, since
        # this runs at the end of a pipeline and cannot keep a variable).
        local costs count=0 cost
        IFS=, read -r -a costs <<< "${REVIEW_DRY_RUN_COSTS:-1}"
        if [[ -n "${slice_idx:-}" ]]; then
            count=$((slice_idx - 1))        # slices run at once: the cost is the slice's own, not a shared counter's
        else
            [[ -r "$run.dry-count" ]] && count="$(cat "$run.dry-count")"
            echo $((count + 1)) > "$run.dry-count"
        fi
        cost="${costs[$count]:-${costs[${#costs[@]}-1]}}"
        cat > /dev/null
        printf 'dry run\nVERDICT: PASS\n' > "$out"
        printf 'session= in=0 out=0 cache_read=0 cache_create=0 cost_usd=%s\n' "$cost" > "$out.meta"
        return 0
    fi
    case "$REVIEW_ENGINE" in
        codex)
            # `--output-last-message` keeps Codex progress and diagnostics out of the verdict text.
            local pins=()
            [[ -n "$REVIEW_MODEL" ]] && pins+=(-m "$REVIEW_MODEL")
            [[ -n "$REVIEW_EFFORT" ]] && pins+=(-c model_reasoning_effort="$REVIEW_EFFORT")
            codex -a never exec --sandbox read-only ${pins[@]+"${pins[@]}"} \
                --output-last-message "$out" - > "$log" 2>&1
            ;;
        claude)
            # `--output-format stream-json` so findings can be shown as they are written; its `result` event
            # (kept in `$out.json` by review_stream.py) has the session id and the token usage with the
            # verdict; `$out` is then the verdict text and `$out.meta` the session and usage. The
            # session is kept (no `--no-session-persistence`) so a fix round can resume it.
            # `$3`, when given, is the session to resume.
            rm -f "$out.json"
            local resume=()
            [[ -n "${3:-}" ]] && resume=(--resume "$3")
            # The pass's own spending limit: a hard stop in the CLI, so the run cannot pass its budget.
            local budget=()
            [[ -n "${slice_budget:-}" ]] && budget=(--max-budget-usd "$slice_budget")
            claude -p ${resume[@]+"${resume[@]}"} ${budget[@]+"${budget[@]}"} --model "$REVIEW_MODEL" --effort "$REVIEW_EFFORT" \
                --output-format stream-json --verbose --permission-mode dontAsk \
                --allowedTools Read Grep Glob "Bash(git diff:*)" "Bash(git log:*)" \
                    "Bash(git show:*)" "Bash(git grep:*)" \
                --disallowedTools Edit Write NotebookEdit \
                2> "$log" \
                | python3 "$(dirname "$0")/review_stream.py" "$out.json" "${slice_idx:+slice $slice_idx}" >&3
            [[ -s "$out.json" ]] || return 1
            python3 - "$out.json" "$out" "$out.meta" <<'PY' || return 1
import json, sys
src, text, meta = sys.argv[1:4]
data = json.load(open(src))
use = data.get("usage") or {}
if data.get("is_error") or not isinstance(data.get("result"), str):
    # A run its budget stopped still spent money: record it so the total counts it, then fail.
    open(meta, "w").write(f"session= cost_usd={data.get('total_cost_usd', 0)}\n")
    sys.exit(1)
open(text, "w").write(data["result"])
open(meta, "w").write(" ".join([
    f"session={data.get('session_id', '')}",
    f"in={use.get('input_tokens', 0)}", f"out={use.get('output_tokens', 0)}",
    f"cache_read={use.get('cache_read_input_tokens', 0)}",
    f"cache_create={use.get('cache_creation_input_tokens', 0)}",
    f"cost_usd={data.get('total_cost_usd', 0)}"]) + "\n")
PY
            ;;
    esac
}

# Add the cost a pass reported (in its `.meta`) to the running total; a pass that reported none adds nothing.
add_cost() {
    local cost
    cost="$(sed -n 's/.*cost_usd=\([0-9.eE+-]*\).*/\1/p' "$1" 2>/dev/null | head -1)"
    spent_usd="$(awk -v a="$spent_usd" -v b="${cost:-0}" 'BEGIN { printf "%.4f", a + b }')"
}

# Whether the running total has reached REVIEW_MAX_USD.
cap_reached() {
    awk -v s="$spent_usd" -v m="$MAX_USD" 'BEGIN { exit !(s >= m) }'
}

# The surface report: whole for slice 1 and the single pass, a one-line pointer for later slices.
surface_part() {
    [[ -s "$run.surface" ]] || return 0
    if [[ -z "${slice_idx:-}" || "$slice_idx" == 1 ]]; then cat "$run.surface"; else cat "$run.surface_pointer"; fi
}

# One pass over one diff. Echoes the findings indented; returns 1 for BLOCK, 2 for no verdict.
review_one() {
    local slice_diff="$1" label="$2" out log
    out="${review_out}.$(echo "$label" | tr -c 'A-Za-z0-9._-' '_')"
    log="$out.log"
    # A failed invocation is inconclusive even if it wrote a partial reply.
    #
    # Claude's model and effort are pinned rather than inherited from the CLI's own config. This
    # is the one task that is paid for by what it does *not* miss, so it takes the top tier and
    # the high effort whatever the interactive default is set to. Codex runs on its configured
    # default unless `REVIEW_MODEL`/`REVIEW_EFFORT` say otherwise.
    local resume_sid="" resumes=0 mode="fresh" found
    if found="$(resumable_session "$label")"; then
        resume_sid="${found%% *}"; resumes="${found##* }"
        resume_prompt="$run.$label.resume-prompt"
        write_resume_prompt "$resume_prompt"
        mode="resumed $((resumes + 1))"
        echo "  --  resuming the $label session (round $((resumes + 1)) of $MAX_RESUMES)"
        if ! { cat "$resume_prompt"; printf '\n\n── DIFF TO REVIEW ──\n'; cat "$slice_diff"; } \
            | run_reviewer "$out" "$log" "$resume_sid"; then
            echo "  --  the session could not be resumed; starting a fresh one"
            resume_sid=""; resumes=0; mode="fresh"
        fi
    fi
    if [[ -z "$resume_sid" ]]; then
        if ! { cat "$prompt_file"; surface_part; printf '\n\n── DIFF TO REVIEW ──\n'; cat "$slice_diff"; } \
            | run_reviewer "$out" "$log"; then
            echo "  ! $REVIEW_ENGINE review did not complete${slice_budget:+ (budget $slice_budget USD)}"
            tail -n 20 "$log"
            add_cost "$out.meta"
            return 2
        fi
    fi
    if [[ ! -s "$out" ]]; then
        echo "  ! $REVIEW_ENGINE returned no review"
        tail -n 20 "$log"
        return 2
    fi
    sed 's/^/    /' "$out"
    add_cost "$out.meta"
    # `<<<` rather than `## $label`: the reviewer emits its own `##` headings, so the slice
    # boundary and the slice content were the same shape and no round could be read back
    # mechanically -- not by the next round, and not by anything counting findings.
    {
        echo; echo "<<<REVIEW $label>>>"; echo
        [[ -s "$out.meta" ]] && echo "USAGE: $(tr -d '\n' < "$out.meta") ($mode)" && echo
        cat "$out"
    } >> "$transcript"
    local verdict=2
    grep -q "^VERDICT: BLOCK" "$out" && verdict=1
    grep -q "^VERDICT: PASS" "$out" && verdict=0
    # A verdict is what makes the session worth resuming; the id comes back with the usage.
    if [[ "$verdict" -ne 2 && -s "$out.meta" ]]; then
        local sid; sid="$(sed -n 's/.*session=\([^ ]*\).*/\1/p' "$out.meta" | head -1)"
        [[ -n "$sid" ]] && remember_session "$label" "$sid" "$([[ "$mode" == fresh ]] && echo 0 || echo $((resumes + 1)))"
    fi
    return "$verdict"
}

# A diff that fits goes in one pass. One that does not is reviewed in slices rather than skipped:
# skipping exits 0, so the gate passed silently on exactly the pushes big enough to need it -- and
# a workflow that squashes several rounds into one commit produces those every time.
if [[ "$lines" -le "$MAX_LINES" ]]; then
    if cap_reached; then
        echo "  ! spending cap REVIEW_MAX_USD=$MAX_USD leaves nothing to spend; the whole diff ($lines lines) was not reviewed."
        exit 3
    fi
    echo "  reviewing $lines lines against $upstream ..."
    slice_budget="$MAX_USD"
    review_one "$diff_file" whole
    verdict=$?
    echo "  spent $spent_usd of $MAX_USD USD"
    cap_reached && echo "  ! this one pass reached the cap (REVIEW_MAX_USD=$MAX_USD); its verdict stands."
    case $verdict in
        1) echo; echo "  FAIL  review found defects (above)."
           echo "        transcript: $transcript"; exit 1 ;;
        0) echo "  ok  no defects reported"; exit 0 ;;
        *) echo "  ! review returned no verdict — treating as inconclusive, not blocking"; exit 0 ;;
    esac
fi

# ── sliced ────────────────────────────────────────────────────────────────────
# Packed by file, greedily, so a slice is a set of whole files: a diff cut mid-hunk asks the
# reviewer to judge code it cannot see. A single file larger than the budget gets its own slice
# and is sent whole -- reviewing it slightly over the line beats not reviewing it.
echo "  diff is $lines lines — reviewing in slices against $upstream"

slice_dir="$run.slices"
rm -rf "$slice_dir"; mkdir -p "$slice_dir"

slice=1
slice_lines=0
: > "$slice_dir/1.diff"
while IFS= read -r path; do
    [[ -z "$path" ]] && continue
    file_diff="$slice_dir/.one.diff"
    git diff $diff_range -- "$path" > "$file_diff" 2>/dev/null || continue
    n=$(wc -l < "$file_diff" | tr -d ' ')
    [[ "$n" -eq 0 ]] && continue
    if [[ "$slice_lines" -gt 0 && $((slice_lines + n)) -gt "$MAX_LINES" ]]; then
        slice=$((slice + 1)); slice_lines=0; : > "$slice_dir/$slice.diff"
    fi
    cat "$file_diff" >> "$slice_dir/$slice.diff"
    slice_lines=$((slice_lines + n))
done < <(git diff --name-only $diff_range -- . ${xspec[@]+"${xspec[@]}"})
rm -f "$slice_dir/.one.diff"

total=$slice
# Bounded, so one enormous push cannot spawn an unbounded number of reviews. Slices beyond the cap
# are named rather than passed over in silence.
MAX_SLICES="${REVIEW_MAX_SLICES:-10}"
to_review=$total
if [[ "$total" -gt "$MAX_SLICES" ]]; then
    to_review=$MAX_SLICES
    echo
    echo "  ! $((total - MAX_SLICES)) of $total slices not reviewed (cap $MAX_SLICES). Files:"
    for j in $(seq "$((MAX_SLICES + 1))" "$total"); do
        grep '^+++ b/' "$slice_dir/$j.diff" | sed 's|^+++ b/|        |'
    done
fi
reviewed=0
blocked=0
inconclusive=0
capped=0

# What the slices will cost is known before any of them runs: a slice's lines are counted, and a line has a
# price. The estimates are summed first, so a run the cap cannot cover says so before it spends anything,
# and each slice then gets its own budget (the estimate with headroom, scaled so the budgets sum to at most
# the cap), which the CLI enforces: slices can run at once and the cap still holds.
est=(); budget=(); sum_est=0; sum_raw=0
for i in $(seq 1 "$to_review"); do
    n=$(wc -l < "$slice_dir/$i.diff" | tr -d ' ')
    est[$i]="$(awk -v n="$n" -v p="$USD_PER_LINE" 'BEGIN { printf "%.4f", n * p }')"
    sum_est="$(awk -v a="$sum_est" -v b="${est[$i]}" 'BEGIN { printf "%.4f", a + b }')"
    sum_raw="$(awk -v a="$sum_raw" -v b="${est[$i]}" -v h="$HEADROOM" 'BEGIN { printf "%.4f", a + b * h }')"
done
echo "  estimated cost $sum_est USD for $to_review slice(s) at $USD_PER_LINE USD a line; cap $MAX_USD USD"
if awk -v s="$sum_est" -v m="$MAX_USD" 'BEGIN { exit !(s > m) }'; then
    capped=1
    echo "  ! the estimate is over the cap (REVIEW_MAX_USD=$MAX_USD); nothing was spent and nothing was reviewed."
    echo "    Raise REVIEW_MAX_USD, or REVIEW_USD_PER_LINE if the estimate is too high, or review a narrower range."
    echo "  NOT A PASS  the spending cap would have stopped the review before every slice was reviewed."
    exit 3
fi
scale="$(awk -v r="$sum_raw" -v m="$MAX_USD" 'BEGIN { s = (r > m) ? m / r : 1; printf "%.6f", s }')"
for i in $(seq 1 "$to_review"); do
    budget[$i]="$(awk -v e="${est[$i]}" -v h="$HEADROOM" -v s="$scale" 'BEGIN { printf "%.4f", e * h * s }')"
done

# One slice in its own subshell: its output, transcript, verdict and cost go to its own files, merged in
# slice order once the wave is done, so nothing shared is written from two slices at once.
run_slice() {
    local i="$1"
    (
        spent_usd=0
        slice_idx="$i"
        slice_budget="${budget[$i]}"
        transcript="$run.t$i"
        review_one "$slice_dir/$i.diff" "slice$i" > "$run.s$i.txt" 2>&1
        echo $? > "$run.s$i.rc"
        echo "$spent_usd" > "$run.s$i.cost"
        progress_line "$i" "$run.s$i.txt" "$(cat "$run.s$i.rc")" "$spent_usd"
    )
}

# One line per finished slice, printed as it ends (the full report is merged in slice order after the
# wave), so a long run shows which slices are done, what they cost and what they found.
progress_line() {
    local i="$1" file="$2" rc="$3" cost="$4" defects
    defects="$(grep -c '^ *\[DEFECT\]' "$file" 2>/dev/null || true)"
    printf '  progress: slice %s/%s done at %s: rc %s, %s defect(s), %s USD\n' "$i" "$total" "$(date +%H:%M:%S)" "$rc" "${defects:-0}" "$cost"
    grep '^ *\[DEFECT\]' "$file" 2>/dev/null | cut -c1-200 | sed 's/^ */      /'
}

first=1
while [[ "$first" -le "$to_review" ]]; do
    last=$((first + PARALLEL - 1))
    [[ "$last" -le "$to_review" ]] || last=$to_review
    for i in $(seq "$first" "$last"); do
        run_slice "$i" &
    done
    echo "  progress: slices $first-$last started at $(date +%H:%M:%S)"
    wait
    for i in $(seq "$first" "$last"); do
        n=$(wc -l < "$slice_dir/$i.diff" | tr -d ' ')
        say "slice $i/$total ($n lines, budget ${budget[$i]} USD)"
        grep '^+++ b/' "$slice_dir/$i.diff" | sed 's|^+++ b/|    · |'
        cat "$run.s$i.txt" 2>/dev/null
        [[ -s "$run.t$i" ]] && cat "$run.t$i" >> "$transcript"
        spent_usd="$(awk -v a="$spent_usd" -v b="$(cat "$run.s$i.cost" 2>/dev/null || echo 0)" 'BEGIN { printf "%.4f", a + b }')"
        case "$(cat "$run.s$i.rc" 2>/dev/null || echo 2)" in
            1) blocked=$((blocked + 1)) ;;
            2) inconclusive=$((inconclusive + 1)) ;;
        esac
        reviewed=$((reviewed + 1))
    done
    first=$((last + 1))
done

echo

echo "  spent $spent_usd of $MAX_USD USD across $reviewed slice(s)"
if [[ "$blocked" -gt 0 ]]; then
    echo "  FAIL  $blocked of $reviewed reviewed slices found defects (above)."
    echo "        transcript: $transcript"
    exit 1
fi
if [[ "$capped" -eq 1 ]]; then
    echo "  NOT A PASS  the spending cap stopped the review before every slice was reviewed (above)."
    exit 3
fi
if [[ "$inconclusive" -gt 0 ]]; then
    echo "  ! $inconclusive of $reviewed slices returned no verdict — inconclusive, not blocking"
    exit 0
fi
echo "  ok  no defects reported across $reviewed slice(s)"
exit 0
