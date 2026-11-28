# Replay 2 (2.7.8 range) extras triage

Verified against the v280 worktree (`/Users/sangit/src/japes-v280`, tip 68fcffaa) and, where noted, `plato`. Scored findings (estimate_cost, retry removal, private slots, unsigned cards, fireworks, per-request cost, settle-wait, page-token, waiting-query, input-split-clamp, moved modules, unguided-change lists) are excluded. The transcript carries no entries for three of the four ROUTED slugs (child-start, run-tags, workbook-iteration); they are listed as routed on the caller's word.

## REAL-OPEN (no high; sorted by severity)

| Sev | file:line (v280) | slug | Trigger a caller can reach | Owner area |
|---|---|---|---|---|
| medium | observability/agents_tracing.py:110 | cache-write-input-overlap | Native Anthropic adapter reports `input_tokens = input + read + written` (anthropic_native.py:613-614); the extractor subtracts only reads, then also reports writes as `cache_creation_tokens`, so a cache-write call bills the written tokens twice in trace `cost_usd`. | observability |
| medium | observability/introspection.py:253 | kh-url-userinfo-published | `knowledge_hub_url` with userinfo is copied verbatim into `config_info`, which Plato `/info` returns; `redact_secrets` (failures.py:172) is not applied. | observability |
| medium | pipelines/document/prose_vocabulary.py:360 (default at prose_extractor.py:78) | omitted-kind-reads-conflicting | An extraction draft that omits `is_property` becomes `concept_kind="class"`; `VocabularyIndex.concept` (fabric/graph/categorize.py:66) compares kind unconditionally, so a known property concept is filed `conflicting`. | pipelines-docs |
| low | server/plumbing/gates.py:30 | read-gate-posture-frozen | `withholding(...)` is evaluated once at router build while `write_gate` evaluates per call; flipping strict at runtime (settings store writes `os.environ`) moves the write gate only. | server |
| low | llm/embeddings/adapters/openai.py:61 | host-client-replaced-by-gateway | `OpenAIEmbeddingAdapter(client=host)` with the gateway route on: `via_gateway=False` makes `gateway_routing_stale` true, so the first `_current()` discards the host client, against the class docstring. | sdk runtime |
| low | pipelines/document/prose_vocabulary.py:426 | proposal-id-spelling-dependent | The id is `min` over the spellings seen in this run; two runs that see different spelling subsets of one candidate file different ids. | pipelines-docs |
| low | evaluation/experiment/path_comparison.py:198 | empty-path-read-unreadable | A run whose steps are all skipped has `path_of(...) == []` and is counted `unreadable`, though the docstring says only missing steps do. | evaluation |
| low | config/envvars.py:119 | inf-passes-nan-guard | `env_number` rejects `nan` only; `JAPES_..._TIMEOUT=inf` parses, survives the floor and becomes an unbounded wait (for example knowledge_hub_client.py:290). | sdk runtime |
| low | processes/temporal.py:506 | parent-unreadable-fails-history | `_parent_instance` catches only `RPCError`; a timeout on the parent `describe` fails the whole `history()` as an error instead of answering `parent_instance_id=None` as its docstring says. | processes |
| low | server/plumbing/sse.py:22 | splitlines-wider-than-sse | `frame()` uses `str.splitlines()`, which also breaks on `\x0b`, `\x0c`, `\x85`, ` `; non-JSON text deltas containing them reach the client with `\n` in their place. | server |
| low | scripts/local (build_document_registry.py:28, acra/regen/acra_bundle.py:255, acra/e2e/acra_e2e_packs.py:24, acra/documents/acra_taxonomy_report.py:25, acra_full_package_split.py:40) | scratch-scripts-old-paths | These still import `jazzx_sdk.pack.document_registry`, `jtbdset_export`, `jtbd_import`, `document_reference`, none of which exist at v280. Local tooling only. | processes/packs (user's local scripts) |

## FIXED

None. Every finding below that reproduced does so at v280; nothing was found fixed at the plato tip or in v280.

## NOISE

- negative-retries-returns-none (anthropic_common.py:55): every caller passes the `DEFAULT_MAX_RETRIES` constant; a negative value is unreachable.
- nano-deprecated-unsourced (model_data.json:783): 11 other OpenAI/Claude models are equally bare `deprecated: true`; a data-sourcing nit, no behavior.
- missing-file-not-valueerror (tenant_directory.py:75-76): a missing file raises loudly at first use, not silently; docstring nit.
- report-docstring-overclaims (prose_vocabulary.py:229): `ProseReport` docstring wording only; the lists are correct.
- label-match-files-under-label (prose_vocabulary.py:459): `categorize` never passes `label=` to `VocabularyIndex.concept` (line 360), so a label match is unreachable in this pipeline.
- flowable-catch-overstated (processes/wait.py:18): docstring wording only; Flowable catches `_ENGINE_ERRORS`, the wait loop's behavior is as documented.
- tool-count-docstring-stale (server/authoring/assistant.py:36): "five" vs nine `TOOL_NAMES`; docstring nit.
- api-404-only-for-get (server/plumbing/web.py:73): `StaticFiles` serves GET/HEAD only, so other methods get 405 from Starlette; docstring nit.
- root-prefix-reads-as-default (server/plumbing/prefix.py:35): `/` falling back to `/api/v1` is the deliberate fallback; a docstring nit.

## ROUTED (already sent to the code owner, not triaged here)

- processes/temporal.py: child-start-failed-never-ends
- observability (mlflow tracer.py:141): run-tags-not-scrubbed
- agents/turn.py: messages-not-validated / messages-shape-not-checked
- pack/documents/reference.py: workbook-iteration-errors-escape

## Counts

REAL-OPEN 11 (high 0, medium 3, low 8), FIXED 0, NOISE 9, ROUTED 4, UNVERIFIED 0.
