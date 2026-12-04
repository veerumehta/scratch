# Design: typed rules, rule links, comparison across sources, impact analysis (T11; sonnet-packs, 2026-11-28)

Answers `plans/plan_2_8_0_rule_knowledge_algebra.md`. Design only, no code. Sources read: the plan, `status/cortex/note_cortex_vs_plato_and_sdk.md`, Cortex PRD C2 and C3 with 3.3.3 and 3.3.4, agents 5, 8, 9, `impact_agentic.py`, and in v280: `pack/rules/rows.py`, `fabric/graph/proposal.py`, `proposal_store.py`, `categorize.py`, `agents/graph/agent.py` and `judge.py`, `pack/vocab_compare.py`, `pack/release_report.py`, `pack/rules/merge.py`, `fabric/canonical/policy.py` (Rule). Nothing was run; line counts are estimates, not measurements.

## 1. Summary

- **Smallest design that closes the gap:** rules gain a pack-declared type and typed links, kept in `domain_extensions["knowledge"]` with a typed read view. A rule match is a **proposal of a link** (new `Proposal.kind == "link"`), decided by the existing admission policies, stored in the existing proposal store, reviewed on the existing surface. A match version is a stored snapshot (a `knowledge_set` row), and so is every operation result. No parallel review UI, no match-set store, no new matcher family.
- **Scope shrinks from the plan in three places** (section 2): dependency edges partly exist already (`derived:` reads, `replaces`), so R1's traversal starts with no new data; overlay override (open question 4) needs no link type; the PRD's six tables reduce to one.
- **First slice:** taxonomy file, lint, default taxonomy, two fixtures, traversal over existing plus typed edges. No extractor, no routes. About 600 lines with tests (section 10).

## 2. What exists (reuse) and what is added

| Need | Reused as is | Added |
|---|---|---|
| Review queue, held, archive, tiers | `ProposalStore`, `put_set`/`record`, review routes, `archive_run` | `link` kind rendered in the queue |
| Decide a match | `KGAgent.decide` loop, `AdmissionPolicy` (`review`, `judged`, `floor`, `trusted`), `admit` guard values | nothing; a link is admitted exactly as a concept is |
| A person overrides a model | `record` overrides stored status; `put_set` keeps a decided status through re-extraction; fix chain (`derived_from`, `superseded_by`, `~n` ids) | nothing; the override survives because the id is the pair, not the run |
| Cut a frozen version | `ACCEPTED -> MERGED` ("included in a new version") | `cut_match_version`: digest over the merged links, stored on the operation |
| Scoring a proposal | `ReasoningProposalJudge` shape (fail means no score, stays proposed) | `RuleLinkJudge`: same pattern, structured verdict (relation, conflict type, confidence, reason) |
| Candidate pairs | `pack/text_similarity.py` (tokens, tfidf, cosine, jaccard), `llm/embeddings` service | blocking by rule type, top-k above a floor (both config) |
| Write accepted rules to a pack | `merge_rules_into_draft` | nothing; a union result's rules go to a draft this way |
| Version compare shape | `diff_items`, `CompareReport`, `release_report._scalar_diff`/`ItemChange` | rule type and links in `rule_rows`, so a changed link shows in the report |
| Extraction of a document | `pipelines/policy/extract.py` and its proposal sets | taxonomy hints in the prompt, type and links in the output |

What KGAgent and `categorize.py` do **not** cover, so the gap is real: `categorize.py` matches a name against one vocabulary (concepts and relationships only; `ProposalConflict.field` is `parent|kind|target`, concept-shaped). `KGAgent.merge` writes a vocabulary. Nothing compares two independent sources, nothing relates one rule to another, nothing takes an external document against rules.

What already covers part of R1 (scope shrinks):
1. **Implicit dependency edges.** A rule that reads `derived:<rule_id>` depends on that rule's result (`DERIVED_READ_PREFIX`, `Rule.determines`). Verified in slice 1: `derived_reads_of` (`experts/policy/determinations.py`) reads them from the evidence contract fields, and the graph reuses it.
2. **Override across packs.** `Rule.replaces` plus the `depends_on` closure is open question 4 already. No `overrides` link type; the traversal reads `replaces` as an edge of a built-in `replaces` kind.
3. **Concept side.** Untouched, as opus-xrepo confirmed.

## 3. Name collisions to avoid

- `rule_rows()["kind"]` is the **condition** kind (`python`, `jtbd` and so on). The rule's semantic type is therefore `rule_type`, never `kind`.
- `Proposal.category` is `matched|new|conflicting|reusable|alias`. Do not reuse the word for rule types.
- Manifest `depends_on` is pack dependency. Rule-to-rule links are `links`, never `depends_on`. (The plan's R1 wording says `depends_on`; rename.)

## 4. Open questions, with recommendations

**Q1. One new rule field or `domain_extensions`?** `domain_extensions["knowledge"] = {"rule_type": ..., "links": [...]}`, with a typed view `RuleKnowledge` in `pack/rules/knowledge.py` that parses and validates it (precedent: `domain_extensions["jtbd"]` read in `rows.py`). Reason: `rule_rows` digests `rule.model_dump(mode="json")`, which includes a new default-valued field, so adding a field to the canonical `Rule` would change the digest of every unchanged rule in every pack and light up every release report. The typed view gives the compare, digest and lint code the same safety a field would. The JS spec need not change. Revisit a real field only if a third consumer needs it.

**Q2. Where the match set lives.** In proposals. A match is `Proposal(kind="link", link={...})`:
```
link = {left: "<source>::<policy_id>/<rule_id>", right: "...", relation: "equivalent",
        conflict_type: "", similarity: 0.0-1.0, strength: null}
```
The `link` payload is a dict, like `catalog`, `document`, `figure`, and a validator requires both ends. **The id is its own function in the link module, not `proposal_id_for`:** `prop_` plus `content_digest({"kind": "link", "pair": [left, right]})` of the **exact** sorted pair. `proposal_id_for` compares names through `normalize_name`, which deletes case, punctuation and underscores, so `r-12`, `r_12` and `R12` would share one link and one ruling, and `a::p/r1` would collide with `ap/r1`. One proposal per pair; the relation is a field, so a rerun that proposes the same pair with another relation updates an **undecided** row in place and leaves a decided one alone (`put_set` keeps a decided status and payload). For an `order` relation the sorted pair is the id and `left`/`right` carry the direction; a change of direction, like a change of relation, is a fix-chain override (`derived_from`/`superseded_by`, `~n` ids), keeping the model's assertion and the person's as history.
Admission: merge-role relations may auto-admit through `judged` (score is the verdict confidence); conflict-role and order-role relations get no judge score, enforced in the judge's caller (a test: a judged high-confidence `contradictory` verdict leaves the link `proposed`), so they stay `proposed` and form the review queue. `floor` stays out of a link ladder: a floor rejection is a decision and stands through every rerun, so a pair rejected at a low similarity under one embedding model would never be looked at again. Links are filed under the `pack_id` of the matching run; operands resolve inside the tenant's own stores.
Rolling deploys: `DbProposalStore.list` validates every row of a pack, so one `kind = "link"` row breaks that pack's queue on a replica that predates the kind (during a rolling update, or after a rollback). R2a therefore lands the kind, the `link` field and validator, the `Proposal.name` branch (the pair as `left -> right`, so a link does not sort and show blank) and the `ProposalView.of` copy (and the hand-kept Python `contracts.ProposalView` field), and **files no links**; links are filed only from R2b's routes, which no running deploy can reach before the upgrade. The 2.8.0 release note and the rollback section say it. `Proposal.kind` and the new field change the OpenAPI `Proposal` model, so the Python and JS clients regenerate.

**Q3. Does a KnowledgeSet need its own store?** Operands need none: a pack version's rules, an extraction run's decided rule proposals (`ProposalSet.run_id`), or an earlier result. Results need persistence, for closure, and so do match versions (section 8). One table, **migration 0047** (the head is 0046), `knowledge_set`, key `(tenant_id, set_id)`, declared through the store class like `ProposalRecord`, added to the plato migration by hand. Columns beside the JSON `members`: `pack_id`, `op` (`union`, `intersection`, `difference`, `contradictions`, `impact`, `match_version`), `match_version`, `member_count`, `digest` (`content_digest` of the canonical body), `created_by`, `created_at`; a listing does not load `members`. `set_id` is the digest of `(ALGORITHM_VERSION, op, inputs, params, match_version, operands)`, where `operands` is a digest of the (ref, digest) pairs the inputs held when it ran: the same request over the same rules is the same row, a rule that moved or a changed algorithm is a new row, and the old one stays readable and `stale_members` explains it; two concurrent identical requests race on the key, so the insert is get, else insert, on `IntegrityError` read. The order of `inputs` is part of the id (`union(A, B)` and `union(B, A)` pick different canonical units). A member is `unit_ref`, the unit's digest (the `rule_rows` digest) and `reason` (class joined, assertions that placed it): run operands and retired pack versions are mutable or gone, so a read of a stored set reports a member whose source is gone or whose digest moved. `run:` operands are restricted to decided rule proposals, with digests recorded. A result that should become rules goes to a pack draft through `merge_rules_into_draft`.

**Q4. Links across packs.** Covered (section 2, item 2): `replaces` plus the closure. A typed link may name a rule id in a pack of the closure; lint resolves against the merged policies of the closure, not the single pack.

**Q5. Neutral default taxonomy.** The SDK ships a small neutral default (section 6), used only when a pack declares no taxonomy; lint reports `default-taxonomy-in-use` as info, since a pack that extracts types should choose its own. A pack's file **replaces** the default wholesale (no merge rules to learn) unless it sets `extend: default`. Nothing mortgage-shaped ships in the SDK.

## 5. Rule extension

```yaml
# a rule in a pack policy file
- rule_id: r-12
  ...
  domain_extensions:
    knowledge:
      rule_type: threshold
      links:
        - {to: r-07, type: requires, strength: 3}
        - {to: other-policy/r-03, type: exception_to}
```
`to` is `rule_id` in the same policy or `policy_id/rule_id`. `strength` is an integer on the taxonomy's scale (default: the scale's middle). Rows: `rule_rows` adds `rule_type` and `links` (sorted) from the view, so `diff_items` reports a changed link; the release report's `_rules` carries them as fields of the item change. Rules without the key behave as today.

## 6. Pack taxonomy file and lint

Manifest key `knowledge: knowledge_taxonomy.yaml` (assets path relative to the manifest, like the other keys). Fragment kind `knowledge` joins `FRAGMENT_KINDS` so a dependent pack can import it.

```yaml
extend: default            # optional; omitted means this file replaces the default
rule_types:
  - {name: requirement, description: "Something that must hold.", hints: ["must", "shall", "is required to"]}
  - {name: prohibition, description: "Something that must not happen.", hints: ["must not", "may not"]}
link_types:
  - {name: requires, description: "Applies only if the target holds.", directed: true}
  - {name: exception_to, directed: true}
strength: {min: 1, max: 3, default: 2, labels: {1: weak, 2: normal, 3: strong}}
relations:                   # between rules of different sources
  - {name: identical,    role: merge}
  - {name: equivalent,   role: merge}
  - {name: refines,      role: merge}
  - {name: subsumes,     role: order}
  - {name: contradictory, role: conflict}
  - {name: unrelated,    role: none}
conflict_types:
  - {name: value_conflict, weight: 3}
  - {name: scope_conflict, weight: 2}
severity: [cosmetic, material, breaking]     # ordered low to high
impact:                       # change kind and rule type to severity; "*" matches any type
  - {change: removed,  rule_type: "*", severity: breaking}
  - {change: modified, rule_type: threshold, severity: material}
  - {change: modified, rule_type: "*", severity: cosmetic}
  - {change: added, rule_type: "*", severity: material}
```
**Roles are the only fixed vocabulary.** `merge`, `order`, `conflict`, `none` are what the operations read (section 8); every relation name, type name, scale and severity label is the pack's. Hints feed the extractor prompt only; nothing matches on them in code.

**Neutral default (SDK):** rule types `requirement`, `prohibition`, `threshold`, `timeframe`, `procedure`, `definition`, `exception`; link types `requires`, `refines`, `exception_to`, `references`; strength 1 to 3; the six relations above; conflict types `value_conflict`, `scope_conflict`, `timeframe_conflict`, `policy_conflict`; severity `cosmetic`, `material`, `breaking`; impact table as above.

**Lint** (`lint_knowledge(pack)` in `pack/knowledge/lint.py`, `PackLintFinding` objects with remedies in `remedies.py`, readiness through the existing `readiness`):
`knowledge-malformed`, `unknown-rule-type`, `unknown-link-type`, `link-target-missing` (resolved over the closure), `link-self`, `strength-out-of-scale`, `taxonomy-duplicate-name`, `impact-unknown-severity`, `impact-unknown-rule-type` (all errors); `relation-without-merge-role`, `impact-gap` (a change kind with no severity for some rule type), `link-cycle` (with the loop listed, from `util.loops`) (warnings); `default-taxonomy-in-use` (info). An export profile may raise severities as it does for the JTBD set.

## 7. Traversal (R1)

`pack/knowledge/graph.py`: `RuleGraph.of(pack)` builds edges from typed `links`, `derived:` reads and `replaces`, each edge `(from, to, type, strength, origin)`. `dependents(rule, depth=None, min_strength=None, types=None)`, `dependencies(...)`, `k_hop`, `cycles()`; all deterministic order (strength descending, then id). Plato read route and client methods in section 9.

## 8. Operations (R2)

Operands: `pack:<id>@<version>`, `run:<set_id>` (decided rule proposals of a run), `set:<id>`. A unit's `unit_ref` is `<operand source>::<policy_id>/<rule_id>`.

**A match version is a snapshot.** `cut_match_version` (under the pack's taxonomy) writes a `knowledge_set` row with `op = "match_version"` whose members are the live links (left, right, relation, conflict type, reason, strength), sorted; the `merge` transition only marks which proposals were cut. `MERGED` is terminal, version N+1 sees N's rows, and a rerun refreshes a decided proposal's reasoning and confidence, so the live rows cannot reproduce a result later; operations read the snapshot, never the live proposals. The version also records how the taxonomy reads its links (a digest of each relation's role and each conflict type's weight, in its `params`), and an operation under another reading is refused: moving `refines` from merge to order would change every class. The marking re-reads each row and skips one a reviewer has sent back or superseded since the listing; a link whose latest fix is still proposed is not in the version until decided.

1. **Candidates.** Pairs across different operands only, blocked by `rule_type`, top-k by `text_similarity` or embeddings above a floor (named constants, config). Text is the rule description plus the condition's evidence fields.
2. **Match resolution.** From the pinned snapshot. A pair absent from it is sent to `RuleLinkJudge` and filed as a new link proposal, and joins the result only in a later match version. Resolution follows the fix chain: a row with `superseded_by` set is skipped and the live row of a chain is used (an overridden link does not resurrect the superseded assertion). The result reports the count of pairs with no decided link.
3. **Classes.** Union-find over `merge`-role relations. `order`-role relations are hierarchy edges that do not merge. `conflict`-role relations never merge, but union-find is transitive, so a `conflict` pair can sit **inside** a class (a equivalent b, b equivalent c, a contradicts c): the operation detects it, flags the class, and `union` keeps the members side by side without choosing a canonical unit.
4. **Operations** over classes: `union` (one canonical unit per unflagged class: the first operand's, ties by `unit_ref`; the rest listed with reasons; conflicting attributes kept side by side and flagged); `intersection(min_sources=n)` (classes with members in at least `min_sources` operands; default all); `difference` (classes in the first operand and in no other; order matters); `contradictions` (the `conflict` pairs plus in-class conflicts, typed by `conflict_types`, ranked by `(type weight, dependent count, max link strength)` descending, ties by `unit_ref`; a relation set persisted as a knowledge set whose members are pairs).
5. **Induced links** are not carried into a result: it lists units, and the links among them stay in the match version it was made under and in the rule graph.
6. **Persist** one `knowledge_set` row (Q3). **One `match_version` per composed expression:** an operation refuses a `set:<id>` input that records a different one, and every result stores its `match_version`.

Determinism is a digest claim: the same snapshot, inputs, params and operand digests give the same `digest` (canonical JSON, members sorted, no timestamps inside it, NUL bytes stripped before it is made), tested by comparing digests across two runs, not the column text. A stored set used as an operand counts as one source for `min_sources`. Overrides: a person's decision on a link proposal is a stored status that `put_set` keeps through re-extraction, and proposal writes are compare-and-swap (migration 0046), so a judge run filing links while a reviewer rules does not lose the ruling (an interleave test covers link writes).

## 9. Impact analysis (R3) and routes

**Impact.** Inputs: an extraction run of the incoming document (the existing extraction, so its budget caps, review and audit apply), a pack side (`pack:<id>@<version>` or `draft:<id>`), a pinned match version and optionally a `source_ref`. The document side is the run's rule proposals that are not rejected (the document has just been read, so undecided ones count; `matches` reads a `run:` operand the same way, while `algebra` keeps decided rules only). A run that proposed no rules is refused, and the run's completeness (status, failed segments) is kept in the result's notes, so a reviewer sees that `removed` is only as complete as the extraction. The pack side is restricted to rules that **cite `source_ref`** (a citation equal to it or `<source_ref>#<place>`); without it `removed` is not computed, since a rule absent from an unrelated document is not removed. Matching is read from the pinned match version (matches are filed and decided first, through `POST matches`). A class of matched rules is `unchanged` when the normative content of its rules agrees (action, condition, applicability; not ids, citations, type or links, which an extraction does not carry) and `modified` otherwise, with a field-level diff; a document rule in no class with a pack rule is `added`; a cited pack rule in no class with a document rule is `removed`. For a modified or removed rule its dependents (R1 traversal) are the blast radius. Severity is the taxonomy's `impact` table by change and rule type (its digest, and the rule graph's edges, are in the set's id), so it is deterministic and the changes are ranked by severity on the pack's scale, then dependent count. The model writes only match judgments (the link judge) and an optional brief, which is a note on the result outside its digest; a failed brief leaves the result valid, and the brief is asked for only when the set is new. The result is a `knowledge_set` with `op: impact`.

**Routes** (a host-mounted router; tenant, write gate and roles come in as arguments; the Plato mount also puts the author check ahead of body validation on every POST):
- Reads: `GET .../knowledge/{pack}/taxonomy`, `graph/dependents`, `graph/dependencies`, `graph/cycles`, `lint`, `sets` (filter `op`, no members) and `sets/{id}` (`check` re-reads each unit against its source).
- Writes: `POST .../matches` (judge candidate pairs across operands and file the verdicts as link proposals; `auto_admit_min`, `budget_usd`, `max_pairs`; the only place links enter the store), `POST .../matches/versions` (cut a match version), `POST .../algebra` (`op`, `inputs`, `match_version`, `min_sources`), `POST .../impact` (`pack`, `run_id`, `match_version`, `source_ref`, `brief`, `budget_usd`).
The contradiction queue is `GET sets?op=contradictions`; deciding, overriding and fixing a link are the existing proposal routes. Python and JS client methods mirror each route. One page section (the contradiction queue and an impact table in the existing review page) remains for sonnet-ui.

## 10. Placement, sizes, first slice

Code lives in a new `jazzx_sdk/pack/knowledge/` subpackage (`taxonomy.py`, `lint.py`, `graph.py`, later `links.py`, `algebra.py`, `impact.py`), `pack/rules/knowledge.py` (the view), `agents/graph/link_judge.py`, a `link` kind in `fabric/graph/proposal.py`, table plus migration for `knowledge_set`, `server/routes/knowledge_api.py`. Import-linter contracts to check at slice 1: `pack` importing `fabric` is existing; `agents` importing `pack` must be avoided (the judge takes plain values).

| Part | Code | Tests | Notes |
|---|---|---|---|
| R1a taxonomy, default, view, lint, traversal | ~450 | ~350 | first slice |
| R1b extractor hints and output, rows and release report, routes, clients | ~350 | ~300 | clients regenerate with the `Proposal` change |
| R2a `link` kind (model, id, validator, name and view branches; files no links), link judge, candidates | ~400 | ~350 | regenerates clients; includes the interleave test |
| R2b `knowledge_set` table (0047), match version snapshot, operations, routes (the only place links are filed), clients | ~500 | ~450 | the largest part |
| R3 impact, routes, clients | ~300 | ~250 | last; first to move to 2.8.1 |
| Review page section (sonnet-ui) | ~200 | ~100 | after R2b and R3 routes |

**First slice (R1a), branch `v280-rules` off `v280`, no bump:** `Taxonomy` model and loader, neutral default, the manifest key and fragment kind, `RuleKnowledge` view, `lint_knowledge`, `RuleGraph` with `dependents/dependencies/k_hop/cycles` over typed links plus `derived:` reads plus `replaces`. Fixtures: a mortgage-shaped taxonomy (test files only) and a non-mortgage one (food-safety inspection: rule types `critical_limit`, `corrective_action`, `record_keeping`; link types `triggers`, `verifies`; severity `minor`, `major`, `critical`). Gate: both fixtures load through the same code with different taxonomies, lint is clean on each and reports each seeded fault by code, and the traversal returns the dependents of a changed rule in each.

## 11. Risks and unknowns

- Rule text quality from extraction: a rule without a description matches poorly; the candidate step skips and reports it.
- Judge cost: one call per candidate pair, so a large pair count needs the blocking floor; the run reports the pair count before judging and obeys the existing budget cap.
- Rule identity is `policy_id/rule_id`, unique per pack version; two sources that share ids are disambiguated by the operand prefix.
- The `Proposal` model change regenerates both typed clients; sonnet-runtime owns that step.
