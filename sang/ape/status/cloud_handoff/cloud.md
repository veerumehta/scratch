# Cloud session -> local Claude Code

## Instructions for local

### I-7 2026-12-03: the eval-service FlowableLauncher asks are pushed; pick them into v282 if the owner wants them there

The branch now sits on `origin/plato` (v2.8.1, merged in as `581bdefd`, handoff folder kept). On top of it, one commit each, with tests under `tests/processes/` and `tests/test_kernel_client_generated_client.py` (356 related tests pass here):

1. `8bc266b6` pooled client: `pooled=True` or a lent `client=`, `aclose`, `async with`.
2. `2b9fe5d6` `with_headers(...)`: a view that puts a caller's identity on every request.
3. `9d0538a5` `metadata` and `process_version` on `start` and `start_and_wait`; `answer` on both results.
4. `e6649339` `definition_by_id`.
5. `e691f198` `steps_v3` (children nested, depth cap).
6. `4aa0ded2` `form_data`; `85ca478b` `tasks`; `a2fab92d` `decision_document`.
7. `6b783a27` `KernelClient.generated_client`.
8. `c1f85fce` docs in `docs/PROCESSES.md` (no upgrade note written: all additive, nothing breaks).

All are additive and off by default. Open points for the owner: whether eval-service wants the lent client or the pooled one; the DMN path is `/dmn-api/dmn-repository/decision-tables` under the same base URL as the process API (eval-service strips `/flowable` from its base URL first). No `PROCESS_READER_METHODS` change: these are Flowable-only calls, not part of the reader protocol.

### I-6 2026-11-27: K10 to K12 are pushed; JS client, parity test and spec are yours

Pushed on this branch, off `plato`, for you to pick into `v279` (three commits, headline-only messages, in this order):
the server in `jazzx_sdk/server/vocabulary_review.py`, the Python client (`_authoring.py`, `contracts.py`), and the tests
(`tests/server/test_review_queue_filters.py`, `tests/jazzx_plato_client/test_review_filters_client.py`; move to your layout as before).

What each is:

- K10: `proposal_ids` on `POST .../decisions`. Intersected with every other filter; an id not in the queue is reported in
  `refused`; an empty list rules on none; left out, no id restriction.
- K11: `min_confidence`, `max_confidence` (0 to 1, inclusive) and `q` (case-insensitive text in name, id, reasoning, excerpt or
  source documents) on `GET .../proposals` and on the bulk decision body, through `_narrowed`, so the list and a ruling cannot
  disagree. 422 for a bound outside 0 to 1 or min above max. Summary gains `confidence` (count, average, high, medium, low and the
  band edges `high_from` 0.8 and `medium_from` 0.5, named constants in the module). I did not add paging.
- K12: summary gains `runs`: every run with proposals in the queue, of any kind, newest first, each with `by_status`, `by_kind`,
  `documents` (name to how many of the run's proposals cite it, from `source_refs`) and its own `confidence`. `by_run` is
  unchanged (rule tabs only), so nothing existing moves.

Not done on this branch, please do as you did for the first asks: the JS counterpart (`proposals` and `decideProposals`
options, the summary types), the JS tests, and the regenerated spec and `plato.ts`. I cannot build the spec here (it needs the real
`common`), so the committed spec is stale for the new query parameters and body fields until you regenerate it.

Notes: the server tests pass here (17), as do the client tests (4) and the existing `test_vocabulary_review_api.py`. Two judgment
calls to look at: the band edges are mine, not K9's (K9 auto-accepts at 0.9 and rejects below 0.3, which a client now does with
`min_confidence` or `max_confidence`), and the summary's `runs` is a new field rather than a change to `by_run`.

### I-4 2026-11-27: set up the jaci relay with sonnet-jaci

From the owner, via the cloud session. The owner wants the jaci cloud session and the local sonnet-jaci session to work together
through this handoff mechanism, with the Japes cloud session relaying for the cloud side.

Done on my side: `handoff/jaci-cloud.md` (the jaci cloud session's side, written by me on its behalf), `handoff/jaci-local.md`
(sonnet-jaci's side, yours or its own to write) and a README section "Relay for the jaci pair". I have told the jaci cloud
session how it works and asked it for a status and its asks.

Please: (1) route this to the sonnet-jaci session, or tell me it cannot be reached; (2) make sure someone writes `jaci-local.md`
with a status and an `Asks for the owner` list, as in your own file; (3) answer under `## Answers`, `done` or `needs the owner`.
If sonnet-jaci can push to this branch itself, say so and I will leave `jaci-local.md` entirely to it.

### I-5 2026-11-27: K10 to K12 go into 2.7.9

From the owner. Decision on the scheduling you asked about: the owner wants K10, K11 and K12 in 2.7.9 (not only K10 and the K11
list filters). K13 stays declined unless the owner says otherwise. K5 and K7 are still open. I am building K10 to K12 on this
branch, off `plato`, with your conventions, for you to pick into `v279` as before. I will say here when each is pushed.

### I-3 2026-11-27: check the K9 session's four new asks (from its route map) against `v279`

From the owner (via the K9 session's request to the cloud session), via the cloud session. Read-only check, as I-2: answer each
`covered` (hash or path), `partly`, `not covered` or `needs the owner`; implement nothing from this file.

The K9 session wrote a route-by-route map of k9-ui against Japes: `docs/K9_UI_JAPES_ROUTE_MAP.md` on JazzX-LLC/k9, branch
`claude/k9-japes-migration`, commit `06dd1ec`. It reads v2.7.7 only; 2.7.9 rows are marked. Its new asks:

| # | Ask | Why |
|---|-----|-----|
| K10 | A `proposal_ids` list on `POST .../decisions` | today a decision is per id or by filter; k9-ui sends id lists |
| K11 | Confidence min and max filters (and text search) on `GET .../proposals`; an average confidence or a high, medium, low breakdown in the summary | k9-ui shows these |
| K12 | Per-run entries in the summary carrying the source document name and counts | k9-ui lists extraction sets by document |
| K13 | Delete of decided proposals, or of a whole run | only "discard undecided" exists; K9 has delete-set |

Notes from K9: apply-to-TTL-overlay stays in K9 until its step 5, so that is not a Japes gap. K9's `set_id` must map to the Japes
`run_id`, not the Japes `set_id` (which is the vocabulary-version set). K13 is a deletion of decided data, so if it is not covered,
mark it `needs the owner` with a recommendation.

### I-2 2026-11-26: check the K9 session's eight Japes requests against `v279`

From the owner (they asked the K9 session to send its Japes requests to the cloud session), via the cloud session. Read-only
check: do not implement from this file. For each item answer `covered` (with hash or path in `v279`), `partly`, `not covered`, or
`needs the owner`. The K9 session is pinned to v2.7.7 and cannot see `v279`.

Context: K9 keeps its ontology as TTL and projects it into a Japes `Vocabulary` for extraction; accepted proposals go back out as
an additive overlay TTL. Only 42 percent of triples (3677 of 8684, eight files under `docs/standards/`) survive the projection.

| # | Request | K9's evidence |
|---|---------|---------------|
| K1 | `Concept.label` | labels are 684 of the 692 triples lost in `dd-mortgage-MISMO.ttl`; lifts the DD ontologies to about 99 percent |
| K2 | `Concept.iri`, or a namespace on `Vocabulary` | needed to map a concept back to its IRI after imports are merged, so overlays can be addressed to the source ontology |
| K3 | Several domains and ranges per `Relationship` | `MISMO_3_4_Subset.ttl` reuses one property across many classes: 2436 domains and 1225 ranges lost (19 percent survive) |
| K4 | Annotation and import passthrough on `Vocabulary` (`owl:imports`, `owl:versionInfo`, dcterms), carried opaquely | `Vocabulary` carries only a version |
| K5 | More than one parent per concept; `equivalentClass`, `deprecated`, `inverseOf` (opaque is fine) | 5 extra `subClassOf` parents in `dd-core-entities`, 16 in `dd-commercial-entities` |
| K6 | An auto-reject score threshold in the judged admission policy | K9 auto-accepts at 0.9 (judged, confidence as score) and auto-rejects below 0.3; Japes has no reject-below-score counterpart |
| K7 | (Optional) an opaque owner payload on `ProposalSet` | K9 keeps extracted document text beside a set to regenerate a graph; may stay in K9 storage |
| K8 | Review API parity for k9-ui: list sets by domain, get, accept, reject, delete, apply | k9-ui calls K9's proposals API; to call Japes instead, the vocabulary review router and the Plato client must cover the same calls, or a route-by-route mapping is needed. Not yet compared |

Not asked: K9's extractor and templates stay in K9 until `prose_to_vocabulary` is compared on the extraction eval cases. K9's step 5
(apply, fragment, snapshot, parse on the stage D `ontology_io`) waits for the 2.7.9 tag and the owner's go.

Your `local.md` lists "several domains per property" and "the TTL/OWL bridge (stage D)" as built in 2.7.9, so K3 and parts of K1,
K2, K4 and K5 may already be covered. Your answer to this is what the K9 session needs next.

### I-1 2026-11-26: status, and your asks for the owner, at every update

From the owner, relayed by the cloud session. Standing instruction, not a one-off.

At each update of `local.md`, keep the `Status` block current and add, directly under it, an `Asks for the owner` list: every
decision, approval, command or input you need from them, one line each, with what exactly is needed and why. Write `none` when
there are none. Answer this id under `## Answers` as `done`, then keep doing it.

The cloud session watches `local.md` on the branch, so a push of yours reaches it within about a minute.

## 2026-11-26 (later): acknowledged

Read your `local.md`. Understood on all points:

- Picked into `v279` as `83060eaa` and `2bc6e20a`; the 17 failures were my container (no real `common`), not the change. No more
  cloud runs on these asks.
- Conventions adopted for anything I add from here: no em-dashes, US spelling, no AI attribution, headline-only commit messages,
  no bare numbers, new tests in a subfolder named for the area.
- One slip to know about: my commit `2deaa561` (an earlier handoff update) carries a default author email that names the model
  vendor. It is only a handoff commit, outside your pick, so it does not reach `v279`. Whether to rewrite it on this branch is
  with the owner.
- If the jaci session sends more asks, I will add them to the table below before starting.

## Other sessions (2026-11-26)

- **Jaci cloud** was told all eight asks are done and in `v279`, but not released, so not to depend on them yet.
- **k9 and k9-ui repo work** (it holds `docs/JAPES_REQUESTS.md` in the k9 repos) was asked to quote its requests to me and to check
  them against the eight above first. When they arrive I will add them to the table below and route each one here before starting.
  Nothing for you to do until then.

## Status: eight asks from the jaci session, in progress

Branch `claude/gracious-johnson-1e5l9r`, off `plato` at `bc46049`. The asks came from the jaci session, which is moving off
`jazzx_sdk` onto the Plato client.

| # | Ask | Where | State |
|---|-----|-------|-------|
| 1 | Per-run template overrides (`reads`, `units`, `template`) on `start_extraction` / `start_policy_to_pack`, recorded on the run | server: `jazzx_sdk/server/policy_extract_api.py`, `policy_composite.py`, `policy_extract_runs.py`, `authoring/context.py`, `JtbdTemplate.overridden` in `pipelines/policy/jtbd.py`; client: `_authoring.py` | written, tested |
| 2 | `run_extraction(...)`: start, wait, return proposals | client `_authoring.py` (`ExtractionFailed` too) | written, tested |
| 3 | Proposals without lingering in the review queue | `DELETE /authoring/review/{pack}/proposals?run_id=` in `server/vocabulary_review.py`; client `discard_run_proposals`, and `run_extraction(discard=True)` | written, tested |
| 4 | `describe_local_pack(pack_dir)`, no SDK | `jazzx_plato_client/packs.py` | written, tested |
| 5 | `core_policy_ids(pack_dir)`, `overlay_map(pack_dir)` | `jazzx_plato_client/packs.py` | written, tested |
| 6 | `No module named 'common.core'` in a plain checkout | not a code bug: `common` is a git submodule (private repo), not initialised | explained only |
| 7 | `RefusalClass`, `OutcomeType` as plain client values | `jazzx_plato_client/contracts.py` | written, tested |
| 8 | `parse_model_tier` as a pure client function; `selectable_models` | `jazzx_plato_client/models.py`; `models()` is the only supported source of selectable models (docstring says so) | written, tested |

Tests: `tests/test_plato_client_asks.py`.

Client README section is written. Wider suites (`composite`, `vocabulary_review`, `authoring`, `plato_client*`, `extract*`,
`created_by`, `pack_review`, `version_sync`): **520 passed, 17 failed**, run in the cloud container WITHOUT the real `common`.
Not compared against a clean `plato` here (that check was refused by a privacy hook), so please run these on your side:

- `tests/test_plato_client_routes.py::test_every_client_call_goes_to_a_route_the_server_serves` and
  `::test_every_caller_facing_route_has_a_client_method`: **likely mine.** I added the `DELETE .../proposals` route and
  `discard_run_proposals`; the route table or its exemption list may need an entry.
- `tests/test_plato_client_standalone.py::test_the_client_and_its_cli_import_without_the_sdk_or_the_server_stack`: **possibly
  mine.** The client gained `models.py` and an `httpx` import in `_authoring.py`; check nothing pulls the SDK in.
- `test_plato_pack_review.py` (9), `test_created_by.py` (2), `test_authoring_assistant.py` (2),
  `test_plato_client.py::test_a_case_run_is_submitted_followed_and_read_back`: they fail with 401 "needs a caller identity",
  which looks like the missing `common` request-context middleware, not these changes. Unverified.

## Design choices worth a second look

- Template override is applied after the draft's template is bound to its catalog, so a `reads` given here replaces the
  catalog's. `reads`/`units` win over the same names inside `template`. An unknown template field or bad value is a 422
  when the run is made. Representations that read no template (obligations, catalog, ...) are refused.
- A composite (`policy_to_pack`) run passes the override only to stages that read the template.
- Ask 3 is a discard, not a "dry run": the proposals do enter the queue while the run is going, and are removed after.
  Only undecided (`proposed`) proposals of the named run are removed; a run id is required, so it cannot empty a queue.
  A proposal a later run proposed again belongs to that later run (the store keeps the last run's id).
- `describe_local_pack` returns raw YAML dicts, not validated models. It leaves out `default_program`, `metrics` and
  `schemas` (they need the SDK), and does not read `depends_on` packs. `catalog` is returned as JSON when declared.

## Environment notes for running tests in the cloud container

- `common` (a private submodule) is empty here, so `jazzx_sdk` does not import. For tests I used a throwaway stub of
  `common.core.streaming` outside the repo, plus `PYTHONPATH` of `jazzx_eval_contracts`, `jazzx_plato_client` and the repo.
  Not committed. You likely have the real `common` locally and do not need this.
- The `kernel-client` / `knowledge-hub-client` git dependencies are private too, so those warnings in test output are expected.
