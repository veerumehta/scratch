# Sibling lens review for 2.7.9 (read-only, v278)

Method: three read-only passes (macer; the evaluation service; the agent platform, Kernel, Knowledge Hub and the two assistant repos), each reading `git -C <sibling>` and grepping japes v278 before classifying. I re-read the code behind the claims I rank highest (marked "checked"); the rest is as the passes reported it and says so where a pass flagged it unverified. Nothing was run. Nothing here is 2.7.8 material: none of it is a tiny fix with a security payoff, and the one correctness candidate (DocIntel re-submit) needs a stubbed-poller test. Everything below is for 2.7.9. Sibling code is v1-shaped; each shape below is japes' own, with no sibling or customer in a name. Credit lines are listed for anything worth copying, per the credit rule.

This note does not repeat the first parity pass (span redaction, per-call pricing, card-rejected params, seed-equal proposals, not-scored class, stale-base guard, process readers).

## Verdicts per lens

| Lens | One line |
|---|---|
| 1. macer | At parity with two real gaps: a cache-stable input trim (S) and a locate-then-validate evidence pass (M). The REPL deadline is not applicable (no REPL tool in japes); japes is ahead on tool-output elision, read caps and provider coverage. Macer has no adjudication agent of its own to compare function for function (its JTBD path was not diffed). |
| 2. evaluation service | japes is ahead on comparison statistics and guidance uplift; real gaps are stop-a-running-experiment (S), run-level aggregators (M, needs a plan), comparison interpretation (S), optimizer seed reuse (M), plus smaller partials. Several named items (learning, scorer sync, process overrides) are on unmerged branches there and are sibling-specific. |
| 3a. juno | Everything recent is copilot or service behavior and sibling-specific; one XS partial (exact component count through the Kernel client). |
| 3b. kernel | One real client-side gap (DocIntel re-submits on a 429) and one cache bug in japes' own Kernel client (agent id cached forever); the rest is service code. |
| 3c. knowledge hub | One XS partial (workspace id format); queue creation covered; migrations are service code. |
| 3d. assistant repos | Service code (team closure, soft-delete uniqueness); the validation pattern it uses already calls japes' Kernel client. Nothing to absorb. |

## Real gaps and partials

### 1. DocIntel poll-429 re-submits the document (S, medium risk) - checked

`DocIntelAzure.analyze` retries the whole `_analyze_once` on a 429 (`tools/documents/docintel_azure.py:323-354`), and `_analyze_once` calls `begin_analyze_document` again. If the 429 comes from the poll (`poller.result()`), each retry starts a new billed analysis of the same document. Kernel resumes a poll-429 from the poller's continuation token and re-submits only a submit-429. Whether Azure's client surfaces a poll 429 after its own three retries is not verified. Shape: in the same class, hold the poller, resume it on a poll-429 and retry only the submit as a new call, with the existing `RetryPolicy`. Placement: `tools/documents/docintel_azure.py`. A stubbed-poller test that counts submits is the proof. Credit if a pattern is carried: the sibling's author is Dheeraj-Jazzx (`azure_client.py`); the idea is cheap enough to re-express without copying.

### 2. Agent id cached forever in the Kernel client (XS) - checked

`KernelClient._agent_id` caches name to id per workspace and never drops it (`clients/kernel_client.py:278-291`). Kernel now answers 404 for an unknown or soft-deleted agent on invoke, so a delete then a re-create under one name leaves a stale id and a 404 until the process restarts. Shape: drop the cache entry on a 404 from invoke and retry the lookup once. Placement: the same method. This is a bug in japes' own client, so it ranks above the sibling-driven items.

### 3. Cache-stable input trim (S)

`InputFilter.__call__` recomputes from scratch each call (`agents/run_kit.py:511-523`; checked), so once a session sits at its budget the early prefix shifts on nearly every call and the provider re-bills it uncached. Macer remembers what it dropped, re-drops the same items, and trims again only past the limit plus a slack, in one step. Shape: remembered state on the filter (evicted group indices and elided tool outputs) and a named slack setting; one filter per run or per session, documented. Placement: `agents/run_kit.py`. This combines japes' tool-output elision with the stability idea, so it improves on the sibling. Credit if carried: Harish Rangavajhula (a366f4f6).

### 4. Stop a running experiment (S) - checked

`ExperimentStatus` has no stopped state (`evaluation/experiments.py:52`) and there is no cancel route in Plato or the eval API. Shape: `ExperimentRunner.cancel(experiment_id, actor_id)`, a `cancelled` status, a check between cases, in-flight invocations finishing with results dropped, the existing run token fencing a late finish. Placement: `evaluation/experiments.py`, `experiments_db.py`, one route in `server/eval_api.py` and `plato/api/eval.py`. Risk: the status widening touches `summarize` and the pages; do not copy the creator-only refusal without an authority decision. Credit if carried: ArunKumar Patange (1d8bb08).

### 5. Comparison interpretation (S)

`ExperimentComparison` has noise floor and McNemar but no verdict on what a difference means. The sibling adds a dotted-path diff of the two experiments' config and an interpretation (isolated, combined, repeatability, confounded), with an optional list of expected changes. Shape: `config_changes` and `interpretation` on `ExperimentComparison`, with `_changed_paths` (`experiment_comparison.py:170`) as the start. Additive and low risk. Placement: `evaluation/experiment_comparison.py`.

### 6. Locate-then-validate evidence pass (M, opt-in)

A cheap agent maps each requirement to documents, pages and an anchor; a validator checks the map against the files (bad names, pages or anchors go back once, then are dropped); the result is a prompt block. japes has the parts (`ValidatedOutput` in `agents/run_kit.py:297`, page splitting in `pack/ground_kinds.py:40-46`, `agents/adjudication/evidence_scope.py`) but no pass that joins them. Shape: `EvidenceMap` with a generic `EvidenceLocation(source, pages, anchor, lines)`, `validate_locations(map, layouts)` beside the evidence code in `tools/documents/`, and an agent in `agents/adjudication/locator.py`; pack data supplies the prompt. Risk: a missed document costs more than an extra one, so it must stay opt-in with a fallback to the agent's own search. Do not carry the sibling's prompt text (it is domain-specific). Credit if carried: harsh-jazzx (16a96d6d, cb8d00f3).

### 7. Optimizer: reuse seed outputs, a deadline, a reflection effort (M, XS)

The sibling reuses an existing experiment's outputs for the seed pass (config snapshot, case edits and input remaps checked), which saves paying for a prompt already evaluated; japes dataset versions are immutable, so the guard reduces to dataset version, case id and entity-config digest (`evaluation/optimization_jobs.py`; M). It also takes a wall-clock limit and a reflection effort (`OptimizationConfig`, `evaluation/optimization.py:46-60`; XS; the limit a named constant or setting). Credit if carried: Indranil Dutta (5d6c135).

### 8. Smaller partials (XS to S)

- **Exact component count** through the Kernel client: `kernel_admin.py` lists and iterates in pages of 100 with no `count()`; add `count(...)` summing `iter()` with a cap that raises (XS). The sibling's 1000-row page needs a check against the generated client first.
- **MLflow transient errors:** `log_artifact_with_retry` retries any exception (`observability/backends/mlflow/bridge.py:76`); classify transient errors, jitter the backoff, cap search concurrency, name an overload error (S). The sibling pins message texts to an MLflow version; say so in a test. Credit if carried: Indranil Dutta (bd2e4a7, c93392c).
- **Workspace id format** in `WorkspaceKnowledgeHubClient` (`knowledge_hub_client.py:2585-2596`) accepts any non-empty string while the service now refuses a non-UUID (XS; check the Kernel view for the same).
- **Scorer manifest sync:** `ScorerSource(key, name, kind, text)` and `sync_scorers(store, sources)` with an id from the key, a no-op on identical text and a new revision on change; the reader is a protocol the host supplies; scorer text stays running through the Python executor only (S; `evaluation/custom_scorers_sync.py`). Credit if carried: ArunKumar Patange (9e9d6f2, on an unmerged branch).
- **Run-level aggregators** (a sandboxed `aggregate(cases, run)` returning numbers, with preview and replay): M and needs a plan document first; sandbox escape and credential leakage are the risks; the directory is past 25 modules, so it would be a subpackage (`evaluation/aggregation/`).
- **Archived dataset accepted by `create_experiment`**, bulk delete and bulk export: policy questions (retention, whether a run on an archived dataset is allowed); decide before code.

## Covered, sibling-specific or ahead

- **Covered:** per-run prompt cache key (`agents/models.py:534`), retrying model and incomplete-output mapping, `ValidatedOutput`, queued-turn invocation context, compaction (`agents/interactive/responses_compaction.py`), approvals, Kernel discard and its 409 (japes is ahead, `kernel_admin.py:539-580`), Knowledge Hub queue creation, weighted case score with skipped scorers excluded, multi-candidate comparison, path comparison and input overrides.
- **Sibling-specific (service or product code):** team closure seeding and soft-deleted skill uniqueness, Builder Studio instance configs, process-eval detection in copilot tool arguments, role-change requests, the model card UI, Knowledge Hub migrations and cache segments, Kernel's fleet-wide DocIntel admission bucket, the in-process REPL deadline (japes has no REPL tool; if one is ever shipped, a line-event monitor on the agent's code objects is the design to adopt), learning with an external review UI (on an unmerged branch), process sub-agent overrides, the six-execution cap.
- **japes ahead:** comparison statistics (exact McNemar, noise floor, stability, variant matrix), guidance uplift and A/B with pass bars, in-Plato review and approval, tool-output elision before group dropping, hard read caps with mounts, `_pages` stopping on a repeated page, provider coverage.

## Top 8 for 2.7.9

1. Agent id cache invalidation in the Kernel client (XS): a bug in our own client.
2. DocIntel resume-not-resubmit on a poll 429 (S): possible double billing; needs the stubbed-poller test first.
3. Cache-stable input trim (S): saves provider cost on every long session.
4. Stop a running experiment (S): a missing operator control.
5. Comparison interpretation (S): additive, makes a comparison readable.
6. Optimizer seed reuse plus a deadline (M, XS): saves spend and bounds a run.
7. MLflow transient-error classification (S): resilience, and it replaces a blanket retry.
8. Locate-then-validate evidence pass (M, opt-in): the largest quality idea; build after 1 to 7 and keep it opt-in.

Smaller XS items (component count, workspace id format) ride along with the Kernel and Knowledge Hub client work; the scorer sync and aggregators need plans.
