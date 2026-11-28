# Plato client: coverage, quality, and what k9-ui and jaci need

Read-only analysis on v280 (`1deb50d5`, client 0.4.0), 2026-11-27. No provider call, no server started, no repository edited.
Method: the OpenAPI spec and a real `create_plato_app` (the fixture of `tests/test_plato_client_routes.py`, run from a script) against the Python
client's recorded calls and a parse of the JS client's `src/methods`. Not run: the three repo tests named below (I read them), the live
contract run (`tests/js/test_plato_client_contract.py`), and any consumer. The k9-ui and jaci mapping in section 4 is mine, from their code;
sonnet-k9's route map and sonnet-jaci's inventory were not written yet (`status/k9/` holds two older notes, `status/jaci/` does not exist).

## Verdict

Coverage is complete and kept honest by tests; quality is that of an internal client: raw dicts, one error class, async only. A second
consumer that is a Streamlit app (sync, rerun-per-click, end-user error text) will hit four gaps first: no sync facade, no typed
returns, no end-user error text, and a headers provider that cannot be async. None of the four needs a breaking change if added beside what exists.
The larger gap for k9-ui is on the server: K9's regulation, knowledge-graph, provenance and ontology-file features have no Plato route at all.

## 1. Coverage on v280

| Measure | Count |
|---|---|
| Routes a real Plato serves under `/api/v1` (verb + path) | 323 |
| Of those, HTML pages (`.../ui`) | 31 |
| Operator routes the route test exempts (config, database, logs, metrics, models overlay, samples, initialize, and the pages) | 36 |
| Caller-facing routes with no Python method | **0** |
| Python public methods (recorded calls) | 294, reaching 287 routes |
| JS methods | 262 (one more than Python: `health`, which Python also has outside the recorder) |
| Routes in the committed OpenAPI spec | 297 operations on 259 paths |
| Caller-facing routes with no JS call | **0** (the 23 unmatched are all operator routes; 8 more are built through a helper whose path literal is present) |

Routes with no client method in either language, all operator surfaces by design: `GET/PATCH /config`, `GET /config/tenants`,
`GET /database`, `GET /database/tables/{table}`, `POST /database/migrate`, `GET /logs`, `GET /metrics`, `GET/POST /models/overlay`,
`POST /packs/initialize`, `GET /packs/samples`, `POST /packs/samples/{name}`. Note `PATCH /config` is also how `PLATO_TENANTS` is written; a
consumer that provisions tenants has no client call for it (the `python -m plato tenants` command needs the database).

Spec versus served: five spec operations did not match a served template in my comparison (`/health`, `/invoke`, `/stream/{id}`, and two
whose served template carries a `{path:path}` converter, `GET /prompts/{name}` and `GET /guidelines/{set_id}/versions/{number}/files/{path}`); the
two with converters are my matcher, the other three are root routes outside the prefix. 31 served routes are not in the spec: the pages.

Route-shape drift between the two clients: none found by verb and path (every JS call is a served route; every Python call is a served route).
I could not check query names or body shapes mechanically, and a first pass reported 23 "drifts" that were all my matcher letting a recorded
dummy path match two templates (for example `/packs/{x}/{x}`); that ambiguity is also in the repo test (below).

### What the tests guarantee

| Test | Guarantees | Does not guarantee |
|---|---|---|
| `tests/test_plato_client_routes.py` | Each public Python method, called with dummy arguments over a recorder, hits a verb+path some served route matches; every served route outside `OPERATOR_ROUTES` is hit by some method; paths sit under the prefix | Query parameter names, body fields, response shape, headers; the match is by regex over templates, so a call that lands on the wrong template of the same verb passes if another template matches; the dummy-argument pass skips `run_extraction` and swallows `TypeError`/`ValueError`, so a method that refuses its dummies is not reached |
| `tests/js/test_plato_client_method_parity.py` | Python and JS offer the same method names (camelCase), with a written reason for each exception | Same arguments, same routes, same return; it parses `src/methods` with a regex |
| `tests/js/test_plato_client_drift.py` | The committed OpenAPI spec equals what Plato serves, and `generated/plato.ts` equals the generator's output (skipped without `node_modules`) | That any JS method uses those types: only `chat.ts` (2) and `meta.ts` (1) reference `components[...]`; methods return `JsonObject` |
| `js/plato-client/test/*.test.ts` | Per-method request shape (verb, url, query, body) for the files that exist (ops: a 63-row table; eval, feedback, authoring, streams, retries) | Python parity of the same shapes |
| `tests/js/test_plato_client_contract.py` + `contract/run.mjs` | Three scenarios (packs, runs, chat) against a live local Plato | The other ~250 methods against a real server |

So a renamed query parameter or a changed response field passes every test unless a JS unit test or the contract run happens to touch it. The
route test is the strongest guard and it is verb+path only.

## 2. Client quality

| Area | Python (`jazzx_plato_client`) | JS (`@jazzx-llc/plato-client`) | Verdict |
|---|---|---|---|
| Return types | Every method returns `dict[str, Any]`/`list`/`bytes`. `contracts.py` has 86 pydantic models (`CaseResult`, `ChatReply`, `ExpertServed`, ...), all `_Open` (extras allowed), but **no client method returns or validates one** (0 `model_validate` in the client); the README says "Methods answer dicts; contracts types them" | `JsonObject = Record<string, unknown>`; generated `components`/`paths` types are exported but unused by methods | Weak for both. A consumer re-types by hand and finds a changed field at run time |
| Errors | One `PlatoError(status_code, detail, attempts)`, `.retryable`; `PlatoIdentityError` when the headers provider raised; `ExtractionFailed`. Subclasses `httpx.HTTPError` | `PlatoError(status, detail, attempts)`, `StreamDropped`, `ExtractionFailed` | One class for 401, 403, 404, 409, 422 and 503: callers switch on a number. Message is `Plato answered 409: {dict repr}`, not end-user text. Python says `status_code`, JS `status` |
| Retries and idempotency | Opt-in `RetryPolicy` (default none): GET on connection error and 429/502/503/504; a mutating call only where the request cannot have been taken (connect failure, 429, 503); honors `Retry-After`; the **same** `Idempotency-Key` across attempts. Every mutating call gets a fresh key unless one is passed | Same policy and semantics | Good and well thought out. Not applied to streams (a stream reconnects through `follow_case_run`, not the policy) |
| Streaming | `stream_chat`, `resume_run`, `stream_case_run`, `follow_case_run` (reconnects from the last `seq`, 5 times, backoff), `stream_extraction_run`; hand-rolled SSE parse of `event:`/`data:`, 300 s read timeout | `streamChat`, `streamCaseRun`, `followCaseRun`, same reconnect; `parseFrames`; idle timeout 300 s; `AbortSignal` | Good. Frames are dicts. Async generators only |
| Uploads | `check_pack`/`publish_pack`/`upload_document`/`upload_document_reference` take `bytes` (whole file in memory), multipart | `Uint8Array`/`Blob` | Fine for pack archives and documents; no progress, no file object or path |
| Downloads | `pack_archive`, the `*_xlsx` methods return `bytes` | `Uint8Array` | Fine; whole body in memory |
| Pagination | `proposals_page(limit, offset)` returns `{items, total}` from `X-Total-Count` and raises if the header is missing. It is the only route that sends the header (`vocabulary_review.py`); other lists are plain arrays, some with `limit` | `proposalsPage` the same | Inconsistent: one paged surface, the rest unpaged or `limit` only. No iterator over pages |
| Identity and tenant | `tenant_id` required keyword (None allowed); `X-Tenant-Id`, fresh `X-Trace-Id`; `request_headers_provider: Callable[[], dict]` **synchronous**, called per request; a provider raising fails the call before it is sent; the provider cannot override the client's own tenant, trace or idempotency headers (`setdefault`) | `headers` as a map or a (sync or async) provider; `credentials` option | The Python provider cannot await a token refresh; JS can. Per-call trace id and idempotency key are keyword arguments on mutating methods |
| Timeouts | One client-wide `timeout=30.0`; streams 300 s read | `timeoutMs`, `streamIdleTimeoutMs`; `signal` per call | Python has no per-call timeout; long reads (xlsx, export) share the 30 s |
| Versioning | Lockstep with Plato (0.4.0 for 2.8.0), `__version__`, `server_info()` reports the server's; no check at connect, no tolerance policy documented | Same version, `engines.node >= 22.6` | A consumer cannot ask "is this server one my client understands" without comparing strings itself |
| Pinning and packaging | `jazzx_plato_client/` has its own `pyproject.toml` (httpx, pydantic, pyyaml; Python >= 3.12), but the root wheel bundles it (`pyproject.toml` includes `jazzx_plato_client` and `jazzx_eval_contracts`), and jaci installs `japes[server,documents] @ git+...@plato`: **the whole SDK and server extras to get the client, pinned to a branch, not a tag or version**. The jaci pyproject says naming the client separately makes pip refuse (two distributions own one directory) | npm package, `publishConfig` to the GitHub registry, `files: [dist, README]` | The standalone design is not what a consumer gets. No version a consumer can pin without the SDK |
| Standalone | `tests/test_plato_client_standalone.py` imports the client and CLI in a fresh interpreter and asserts none of `jazzx_sdk, plato, common, fastapi, sqlalchemy, openai, anthropic` loaded. Its own TODO says it runs in the full dev environment, so it proves "does not import the SDK", not "installs with only its declared dependencies" | n/a | Half proven |
| Docs and examples | README 80 lines (one chat example, pack publish, dicts-and-contracts note, reactions); `docs/DOMAIN_PACK_QUICKSTART.md` mentions the client; no method reference, no streaming, upload, retry or pagination example; no Plato guide section for client authors | README 118 lines | Thin for 294 methods |
| Sync | none (`asyncio.run` appears only in the CLI) | n/a (promises) | See section 3 |

Small points a second consumer will meet: `follow_case_run` and `stream_*` are async generators, so every consumer writes the same
"collect until terminal event" loop; `wait_process` exists for processes but there is no `wait_case_run` returning the final result; `contracts`
is imported by name so a Streamlit app can validate, but nothing says which method returns which model; the identity provider's
`PlatoIdentityError` is good, but the common 401/403 from the gateway is a plain `PlatoError`.

## 3. What a Streamlit app needs that is not there

k9-ui today (`streamlit_app/utils/api_client.py`, 796 lines): a **synchronous** `requests.Session`, ~40 methods returning dicts, `Content-Type`
set by hand, a mock-data fallback on any failure, `except Exception` with a string, no retries, no tenant header, no identity. The pages use
`st.session_state` (156 uses), `st.error` (102), `st.spinner` (8), `st.progress` (6), `st.file_uploader` (5), and no `st.cache_*`.

| Need | Why Streamlit forces it | Exists? | Size |
|---|---|---|---|
| **Sync facade** (`PlatoSyncClient` or `plato.sync`) | Each rerun is a fresh script run; `asyncio.run` per call works but an `httpx.AsyncClient` is tied to its loop, so a cached client (`st.cache_resource`) breaks on the second run. A facade owns one background loop thread and exposes plain methods and plain iterators | No | M |
| Cacheable results | `st.cache_data` hashes arguments and pickles returns: plain dicts qualify; a client object does not (needs `cache_resource` and a stable `hash_funcs`). A hook for ETag or `ttl` per route is optional; the real need is to say "reads are safe to cache, these routes are not" | Partly (dict returns) | S (docs, plus `PlatoSyncClient` cached by base URL and tenant) |
| File upload | `UploadedFile` gives bytes via `getvalue()` | Yes (`bytes`) | none |
| Progress for long runs | A run is minutes: the page wants a callback per journal event and a final result, not an async generator. `follow_case_run` yields frames; nothing folds them to `(percent, label)` or returns the end state | Frames only | S: `run_and_wait(..., on_event=)` over `follow_case_run`, sync and async |
| End-user error text | `st.error` shows a string. Today it would show `Plato answered 422: {'detail': [...]}` | No | S: `PlatoError.user_message` and subclasses (`PlatoDenied`, `PlatoNotFound`, `PlatoConflict`, `PlatoInvalid`, `PlatoUnavailable`) |
| Identity per user | The signed-in person's id must ride each request; a Streamlit session is per user, so the provider reads `st.session_state` | Sync provider works | none (async provider is for token refresh, S) |
| Offline or mock mode | k9-ui falls back to mock data when the backend is down | `transport=` injection only | S: a documented `httpx.MockTransport` recipe |

## 4. Needs joined to the client (k9-ui from its code; jaci from its imports)

**k9-ui to Plato**, my mapping (to be replaced by sonnet-k9's route map):

| k9-ui call (K9 REST) | Plato client method | Status |
|---|---|---|
| `GET /system/info` | `server_info()` | covered |
| `GET /domains`, `/domains/{d}` | `list_packs()`, `describe_pack` | covered, different object (pack, not domain) |
| `POST` document to proposals (`upload_document`, `process_document_with_proposals`) | `start_extraction`, `stream_extraction_run`, `run_extraction` | covered |
| proposals list, stats, sets, categorized, accept, reject, delete set | `proposals`, `proposals_page`, `proposal_summary`, `decide_proposal(s)`, `discard_run_proposals` | covered; K9's "set" is the run (`status/k9/K9_PROPOSALS_API_TO_JAPES_REVIEW_MAP.md`) |
| apply proposals to ontology | `merge_*` | partly (merge is per kind) |
| `GET /ontologies/{d}`, `/hierarchy`, `/stats` | `pack_vocabulary`, `draft_vocabulary` | partly |
| ontology files, `combined`, `snapshot`, `upload_ontology`, delete file | none | **no Plato route** (survey items 4, 5, 13) |
| `/regulations/*` (list, info, rego, evaluate, evaluate-multiple, upload, jobs) | none | **no Plato route** (survey item 10) |
| `/knowledge-graphs/*`, `/provenance/{d}` | none | **no Plato route** (survey items 9 and provenance) |
| `GET /documents/types`, `/config/shared` | none | no equivalent route found |

**jaci to Plato:** it imports `PlatoClient`, `PlatoError`, `turn_feedback`, `ASSISTANT_ENTITY`, `TURN_METADATA_KEY`,
`packs.pack_archive` and `pack_manifest` (tests under `tests/unit/test_plato_glue.py` and the pack tests). That is the pack-publish and chat
path, all covered. It installs the whole SDK to get them. The method-level inventory is sonnet-jaci's note; I did not guess it.

Gap list ranked by consumers needing it (k9-ui, jaci; both need 1 to 3 once a second consumer is a script or a service):

| Rank | Needed | k9-ui | jaci | Client method today |
|---|---|---|---|---|
| 1 | Installable client with a pinnable version, no SDK | yes | yes | bundled; branch pin |
| 2 | Typed returns | yes | yes | dicts |
| 3 | Error classes and end-user text | yes | yes | one class |
| 4 | Sync facade | yes | no | none |
| 5 | Run-and-wait with progress | yes | likely | frames only |
| 6 | Version compatibility check | yes | yes | none |
| 7 | Async headers provider | no (session state) | maybe | sync only |
| 8 | Ontology files, snapshot, upload | yes | no | no route |
| 9 | Regulation extraction and evaluation | yes | no | no route |
| 10 | Knowledge-graph and provenance reads | yes | no | no route |

## 5. Ranked improvements for 2.8.0

Sizes: S under half a day, M one to two days, L more. "Breaking" means an existing caller's code must change.

| # | Change | Size | Breaking |
|---|---|---|---|
| 1 | **Ship the client as its own distribution** (tag per release, `jazzx-plato-client` installable from a tag with no SDK), keep the bundle for the SDK wheel only if pip can be made to accept both, otherwise stop bundling and have the SDK depend on it; add the missing second-environment standalone test (the existing TODO) | M | No for code; a deployment change for jaci (its pin and the pip clash it documents) |
| 2 | **Typed results, opt-in**: `plato.typed` (or `typed=True`) returning `contracts` models for the ~25 methods that have one (`case_run`, `chat`, `whoami`, `server_info`, `expert`, `pack_check`...); keep dicts as the default. JS: use `components` types in the return annotations of the same methods | L (M for the first dozen) | No. Making models the default would break every caller; not recommended |
| 3 | **Error taxonomy**: subclasses of `PlatoError` by status (denied, not found, conflict, invalid, unavailable), `.user_message`, and the same in JS; align `status`/`status_code` with an alias | S | No (subclasses) |
| 4 | **Sync facade** (`PlatoSyncClient`, background loop, plain iterators for streams) | M | No |
| 5 | **`run_and_wait` / `wait_case_run`** with `on_event`, returning the final result and raising on `failed`; the same for chat turns and extraction | S | No |
| 6 | **Compatibility check**: `check_compatible()` comparing `server_info()["version"]` with `__version__` under a stated rule (same minor), optionally on first call | S | No |
| 7 | **Async-capable headers provider in Python** (accept a coroutine function) and a per-call `timeout=` | S | No |
| 8 | **Method-level parity test**: parse JS and Python for query and body keys, or generate both clients' request tables from the spec; widen the live contract run beyond three scenarios; make the route test compare the matched template exactly (most specific wins) | M | No |
| 9 | **One paging shape**: send `X-Total-Count` from every list route that takes `limit`, give the client a `Page` and an `iterate_pages`; today only the review queue does | M server, S client | Additive on the wire; a route that today returns everything must default to a cap, which is breaking for a caller that relied on "all" |
| 10 | **Docs**: a client guide (streaming, uploads, retry, paging, errors, a Streamlit recipe) and one example per area; link it from the Plato guide | M | No |
| 11 | **Plato routes K9 needs**: ontology-file read/write and snapshot (from survey R6, M-L), regulation extraction and evaluation (L), graph and provenance reads (L). These are product decisions for the owner, not client work; each needs a client method and a JS twin the day it lands | L each | No |
| 12 | A client call for `PATCH /config` limited to `PLATO_TENANTS` (provisioning) | S | No |

Order that serves a second consumer first: 1, 3, 5, 6, 4, then 2 (start with ten models), 10; 8 alongside all of it. Items 11 and 12 wait for
the route maps of sonnet-k9 and sonnet-jaci; when those notes land, section 4 should be rebuilt from them (their call lists replace my
inference) and the ranking recounted.

## What would hurt a second consumer most

1. **Installing the client means installing the SDK, the server extras and a branch.** The bundled design and the two-distributions-one-directory clash
   (documented in jaci's pyproject) are the first thing any new repository hits, before any API question.
2. **Dicts everywhere with 86 unused models.** The models exist and nothing says which call returns which; the README concedes dicts. Every consumer
   writes its own thin typed layer, and they will diverge.
3. **Parity is verb+path.** A changed query name or response field ships green. The two clients can drift in what they send while the matrix
   stays complete.
4. **One error class.** A page cannot tell "you may not" from "try again" without reading a number, and cannot show the text to a person.
5. **No sync path**, so the first Streamlit consumer either writes `asyncio.run` per call (and cannot cache the client) or keeps `requests`.

## 6. Mirroring k9-ui as Plato pages (owner question)

Read: `status/k9/K9_FULL_MIGRATION_READINESS.md` 3.2, `plans/plan_2_8_0_big_tickets.md` T1 to T5, and the pages in `plato/static/` on v280.
Decisions taken as given: auth is a bundled header-forwarding dependency (T5); jaci keeps the SDK as a library.

### What Plato's UI has today

- **A vocabulary review page does not exist under that name.** `/vocabulary/ui` (`vocabulary.html`, 233 lines) shows the core catalog, two versions
  compared and a pack's alias file; it reviews nothing.
- **The page that does K9's upload-and-extract flow for a different object is `/ontology/ui` (`ontology.html`, 733 lines, headed "Grow the
  vocabulary from new documents").** Today: pick a tenant and a pack draft; choose files (`<input type=file multiple>`, or "Use the demo
  documents") and a model; "Extract catalog" posts multipart to `authoring/extract/{pack}/runs` with `representation=catalog` and polls the
  run every 2 s, showing the step it is in; proposals (`kind=catalog` only) appear grouped Conflicting, Reusable, Alias, New, Matched, each card with
  confidence, occurrences, source refs and the originating run; "Accept all high-confidence" (a floor input), per-proposal decisions with
  comments, "Merge accepted into draft", "Merge accepted aliases"; reference-catalog upload, a Hub source refresh, and a two-version compare. Publishing
  is on the Packs page. It has no concept or relationship view, no run list or archive, no stats panel, and no delete-a-run (the page does not call
  `summary`, bulk `decisions`, `archive` or `discard`; `packs.html`, the rule review, calls the summary and bulk routes).
- `/extraction/ui` lists every run (representation filter, "Waiting for review" for a paused policy-to-pack run) and links to the proposals.
- `/evaluation/ui` (831 lines): feedback, datasets, experiments, optimization jobs, stability and variants, per-case results.
- `/dashboard` (735 lines): deployment, versions, schema, database, request metrics, logs, configuration (the operator surface).

### Page by page

"Route gap" cites the tickets: T1 dependency-aware vocabulary, T2 pack ontology format and writer, T3 held proposals, T4 prose-to-vocabulary
representation with merge-vocabulary and export, T5 auth. Sizes are for the page side only.

| k9-ui page | Plato page that covers it | Page side missing | Route side missing | Size | Mirror or leave |
|---|---|---|---|---|---|
| proposal_review (778) | `/ontology/ui` Proposals panel (same shape: categories, confidence, accept all high, merge) and `/packs` rule review (summary, bulk decisions) | Concept and relationship kinds beside catalog; a stats strip from `summary`; a run list that stands for K9's "sets" with archive and discard; the `matched_to` and `conflict` view; a held column after T3; bulk filters (`below_confidence` auto-process) | Shipped on v280: `matched_to`, `conflict`, `matched` rows, run archive, bulk filters. Open: merge-vocabulary (T4), held rows (T3) | M | **Mirror** (closest, the pattern exists) |
| document_upload (504) | `/ontology/ui` Extract panel (file input, model, run, step, poll) | A `representation` choice (vocabulary beside catalog), ontology/hierarchy picker, tier selection, the classification result K9 shows | T4 (the `prose_to_vocabulary` representation), T1 (layers closure to read the base vocabulary), K9's `classification{}` result has no route | M | **Mirror** once T1 and T4 land; the page is the same as today's with a second representation |
| ontology_upload (310) | none | A file input for TTL/RDF/OWL, an import strategy select, the same proposal panel as above | `POST .../ontology-files` (readiness 3.3 item 2, S, behind the `ontology` extra); T2 for the format | S | **Mirror**, as a tab of the extraction panel, after the route |
| ontology_browse (646) | `/vocabulary/ui` and the "catalog in this draft" list show a different object (the term chain and aliases) | A concept and relationship tree with tier, files and a combined or snapshot view, a download | Vocabulary export (T4, S); the files, combined and snapshot concepts are K9's storage design, with no Plato analogue (readiness 2.5) | M to L | **Redesign, mirror later**: browse the pack vocabulary by version plus an export link; do not mirror K9's file-tier view |
| provenance (359) | none as a page; proposals carry `source_refs` and `run_id`; `/trace/ui` is a run trace, not document coverage | A per-document view of what it yielded | A "documents to entities" read (readiness: coverage is K9-specific, URLA) | M | **Leave in k9-ui** until a neutral coverage read exists; `source_refs` on the proposal card is the SDK-side answer |
| evaluations (298) | `/evaluation/ui` already covers real data (datasets, experiments, stability, per-case) | none for parity; k9-ui's page is static | none | S (link) | **Drop the k9-ui page**; use Plato's |
| settings (445) | `/dashboard` (config, versions, database) and `/info/ui`; pack creation on `/packs` | Domain creation and sync status as a "new pack from a standard" form | Domain registry mode1/mode2 (readiness 2.4) has no route; `packs/initialize` is an operator route | M | **Leave in k9-ui** for the registry parts; mirror nothing but link to `/dashboard` |

Dropped by decision 2 and not counted: regulation_upload, regulation_browse, knowledge_graph.

### What this says

- Mirror three pages (proposal_review, document_upload, ontology_upload): they are one workflow, and Plato already has the skeleton of it on
  `/ontology/ui`. Page-side work is about M + M + S = roughly a week of page work, almost all of it after T1 and T4; before those land the
  pages can only be built against `catalog`, which is the wrong object for K9's concepts.
- Do not mirror ontology_browse as is; redesign it around versions and an export.
- Leave provenance and settings in k9-ui (K9-specific coverage, domain registry); point evaluations at Plato.
- Because `ontology.html` is 733 lines of inline JS, the second representation is best added by extracting its extract-and-review panel into
  shared page code (`__SHARED_JS__` already exists) before copying it for `concept`; copying the file would give two 700-line pages.
- Page work does not need the client: Plato pages call the routes directly. The client work in sections 1 to 5 is independent of this choice
  and serves jaci and any script either way.

## 7. What jaci's phase 1 found missing (recommendations; none built)

| jaci needs | What exists | Recommendation |
|---|---|---|
| `selectable_models` | `PlatoClient.models()` serves `GET /models` (`ModelOption` each, default first): which models are selectable depends on the deployment's keys | None to build. jaci calls `models()`; no offline counterpart is wanted |
| `get_client_layer` | An SDK helper that builds the Knowledge Hub and kernel clients for host code | Not Plato's job (it is a library object, not a route). Stays an SDK import while jaci keeps `jazzx_sdk` as a dependency |
| `platform_catalog` | `PlatoClient.catalog()` serves `GET /info/catalog` (the kinds a pack may name); the SDK's modes, experts, pipelines and fabric tables are static data | Import it while jaci has the SDK; add a read-only route only if a thin consumer needs the tables live (none does today) |
| document tools | Plato serves `upload_document`, `classify_document`, `read_document`, `documents`, `label_document`, `document`, `document_content`; `tools/documents` itself is in-process code | None to build; a remote jaci uses those methods; the tools stay SDK code |
