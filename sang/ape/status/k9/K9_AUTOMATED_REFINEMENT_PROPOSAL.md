# Automated refinement and pattern discovery: proposal for japes

From sonnet-k9. A proposal to japes-01 (same session as opus-xrepo), at the owner's direction. Source reading only, nothing run.

## Why this exists (owner's statement)

The feature lets AI refine the ontology without needing a human right away. Everything that can be automated is done, and humans step in for feedback and refinement. K9 shipped it half-built: `refinement_engine.py` (validate, refine with the LLM, repeat until a quality threshold or convergence) and `pattern_discovery.py` (recurring and emergent structure fed back as new concepts). Neither ran correctly (missing `await`, regex heuristics), so it was never really implemented. Decision 2 dropped both as dead weight. This note reopens that on the ground that the intent is important, and moves the intent into japes rather than back into K9.

## The loop, in Plato terms

1. **Extract** (exists): a run produces proposals with confidence, `occurrences`, `distinct_sources`, `times_proposed`.
2. **Auto-process** (missing in Plato): decide the clear cases without a human. Accept at or above a high band, reject below a low band, leave the middle for review. Each automatic decision is recorded as such (`decided_by`) and a human can re-decide it. K9's `/proposals/auto-process` route still exists today, so K9 has a version of this.
3. **Validate** (partly exists): `closure`, `dangling`, `is_complete` on the merged result. Today this is not a report on a run or draft.
4. **Refine** (missing): re-run extraction on the items that failed or were flagged (dangling parents, low confidence, conflicts), with the issues as guidance. Bounded by iterations and budget; stop on the quality threshold or no change.
5. **Discover** (partly exists): recurring terms across documents surface as proposals. `FrequencyAccumulator` exists in the SDK; the review list has `occurrences` and `distinct_sources` but no filter or sort on them.
6. **Human feedback** (partly exists): decisions and notes. Missing is feeding them back: rejected names and notes as negative guidance in the next run.

## What japes would need to add (smallest first)

| # | Addition | Size |
|---|---|---|
| A | Review list: filter and sort by `occurrences` and `distinct_sources` | XS |
| B | Validation report on a run or draft: dangling, incomplete, orphan items, one structure | S |
| C | Auto-process with a threshold argument (accept-from, reject-below) on the decision call, optional pack-profile default, applied on demand or when a run finishes; every decision stamped `automation` or `user` (see requirements) | S to M |
| D | Refine step: re-extract flagged items with issue guidance, bounded by iterations and a budget, converging on the report in B | M |
| E | Feed decided proposals back into the next run's guidance (negative and positive examples) | M |
| F | Emergent concepts from cross-document recurrence filed as proposals (`FrequencyAccumulator`) | M |

A and B are enough to make the loop visible. C is the piece that matches "automation first". D and E are the LLM part K9 never finished.

## Owner's requirements for the Plato side

1. **Auto-accept is an argument, not a fixed policy.** The decision calls take a threshold: accept at or above a confidence value (or another threshold the server defines), and optionally reject below one (`below_confidence` already exists on the bulk call). The pack profile may hold a default; the argument overrides it.
2. **Every change records how it was made.** A decision carries its origin: `automation` (rule or threshold, with the value applied and the run it ran for) or `user` (the person, with the note). This is stored on the proposal and returned on `ProposalView` (for example `decided_via`, `decided_by`, `auto_rule`), and it is filterable, so the review page can show and list "decided automatically" separately from "decided by a person". Feedback from a user on an automatic decision is a user decision that supersedes it and keeps the earlier one in the history.
3. **Automatic decisions are reversible.** A human re-decision is allowed on an automatically decided proposal.

This replaces opus-xrepo's earlier "Plato has no auto-accept" position for the pages: the review page would show the origin of each decision instead of an auto-accepted count of zero.

## K9's part

None beyond calling the routes and showing the results. No refinement or pattern code goes back into K9. If the owner wants the old code back as a stopgap, it is in git at `bdebbb4^` (`core/refinement_engine.py`, `core/pattern_discovery.py`, handler operations `refine_ontology`, `discover_patterns`), but it would need the missing `await` fixes first and I do not recommend it.

## Needs relaying

Decision 2 (drop refinement and pattern discovery) was relayed to japes-01 as closed. If this reopens it, japes-01 and opus-xrepo should hear it from the owner or with the owner's say-so.
