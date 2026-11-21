# Plan: a JavaScript client for Plato

Status: proposal for the user's decisions; nothing built. Inputs: `status/mortgage_app/note_mortgage_app_ui_to_plato_survey_2026-11-20.md`,
the Python client (`jazzx_plato_client`, about 4,100 lines, 98 public methods across `client.py`, `_authoring.py`, `_eval.py`,
`_feedback.py`), `js/japes-client` (206 lines), `plato/static/shared.js`, the live `/openapi.json` of the pinned Plato (255 paths,
187 schemas). Grep of `docs/plans` and `docs/status` for a JS or TypeScript Plato client found nothing prior.

## Goal

A browser and Node client that lets a UI such as mortgage-app's call Plato for case runs, chat and packs with the same method names,
headers and error convention as `PlatoClient`, typed from the served OpenAPI, with the caller's identity supplied by a provider the host
owns. Not a replacement for the UI's Knowledge Hub client; Plato has no KH routes (survey section 1).

## Findings that change the proposal

1. **`js/japes-client` does not fit Plato's streams.** It tails `GET /stream/{id}` and decodes `JapesEvent` frames (`event_type`,
   terminal `done` or `invocation_end`). Plato's chat stream is `POST /assistants/{id}/chat/stream` (a body, so `EventSource` is out) and
   its frames are `{"run": {...}}` then `{"seq", "event"}` journal entries ending in a `ChatStreamEnd`; a case run is
   `GET /runs/{id}/stream?from_seq=n` with the same journal frames and its own terminal (`done` or `suspended`). `parseFrame` in
   japes-client is private and typed to `JapesEvent`. So: plato-client carries its own small reader (about 40 lines: `fetch`, a
   `ReadableStream` line splitter, `event:` and `data:` fields, `{event: frame}` when a name is present, exactly as the Python
   `_stream` yields). It does not depend on japes-client; the two share an idea, not code. `follow_case_run` (reconnect from the last
   `seq`) is ported because a gateway closing an SSE stream is the expected failure.
2. **npm cannot install from a git subdirectory** (pip's `#subdirectory=` has no npm equivalent), so the Python client's distribution
   line does not carry over. See Packaging.
3. **Versions:** this checkout's `plato/_version.py` says 0.3.5, the pinned local Plato serves 0.3.6, `jazzx_plato_client` is 0.3.5.
   The plan tracks Plato's version at build time; the numbers move before any release.
4. mortgage-app's registry scope is `@jazzx-llc` (`@jazzx-llc/design-system`, `design-tokens`); japes-client is named `@jazzx/...` and is
   unpublished. Which scope the org's registry serves is unverified; the package name should follow it.

## Design

**Package:** `js/plato-client`, beside `js/japes-client`. Zero runtime dependencies, global `fetch`, ES2020 target, strict TypeScript,
`moduleResolution: bundler` (what both UIs use).

```ts
const plato = new PlatoClient("https://gw.example/plato", {
  tenantId: "acme",
  headers: () => ({ "x-user-id": session.userId }),   // or async () => ({ Authorization: `Bearer ${await token()}` })
});
const run = await plato.submitCaseRun("dscr", inputs);
for await (const frame of plato.followCaseRun(run.run_id)) { ... }
```

- **Hand-written core** (one `client.ts`, about 300 lines): request plumbing, `X-Tenant-Id`, a fresh `X-Trace-Id` per call,
  `Idempotency-Key` on every non-GET unless the caller passes one (reused across retries), `PlatoError` carrying `status`, `detail` and
  `attempts`, message `Plato answered 409: <detail>` where detail is the server's `detail` field or the raw body (the
  `shared.js` and Python convention), and an opt-in `RetryPolicy` matching `_retry.py` (GET on 429, 502, 503, 504 and connection
  failure; a write only on 429, 503 or a failure before send; `Retry-After` honored; never on by default).
- **Method names:** camelCase of the Python names (`submit_case_run` becomes `submitCaseRun`), arguments as one options object after the
  required ones, answers typed from the OpenAPI where a schema exists and `unknown`-bounded records where it does not. The mapping is
  mechanical so a test can pin it (Tests).
- **Identity (question 1): a header provider, nothing hard-coded.** `headers` is a function (sync or async) called per request, whose
  result is merged under the client's own headers (`X-Tenant-Id`, `X-Trace-Id`, `Idempotency-Key` win; a provider cannot override them).
  The three options are all the same call with different providers:
  - A, headers behind a trusted gateway: provider returns `x-user-id` (and roles if the gateway does not inject them), or nothing when
    the gateway derives everything from the Bearer; the UI's own interceptor already adds the Bearer on its axios path.
  - B, a bearer Plato verifies: provider returns `Authorization: Bearer ...`; no client change.
  - C, B on deployed tiers: the host chooses the provider by environment.
  The client never reads `localStorage`, cookies or a global, sends no identity unless a provider gives one, and ships no login UI. A
  provider that throws fails the call (the Python client logs and sends without; for a browser an unauthenticated send is worse than a
  visible error). `whoami()` is in scope so a host can show which tenant and identity Plato resolved.
- **Credentials and CORS:** `fetch` is called with `credentials: "omit"` by default (Plato's CORS is `*` with credentials off); an
  option sets `"include"` for a cookie-bearing gateway, which then needs an explicit origin list on Plato (a deployment setting).
- **Idempotency in a browser:** the key is `crypto.randomUUID()` with the same fallback `shared.js` uses (an insecure origin has none).

### First-release scope

In (about 40 of 98 methods), chosen from the survey's mortgage-app needs:

| Area | Python methods |
|---|---|
| packs (read, publish, activate) | `list_packs`, `check_pack`, `publish_pack`, `activate_pack`, `active_pack`, `describe_pack`, `pack_history`, `pack_rule`, `pack_contents`, `pack_alignment` |
| assess and documents | `assess`, `upload_document`, `classify_document`, `read_document`, `documents`, `document`, `document_content`, `label_document` |
| case runs | `submit_case_run`, `case_run`, `case_runs`, `stream_case_run`, `follow_case_run`, `stop_case_run`, `resume_case_run`, `record_outcome`, `case_run_outcome`, `correct_case_run`, `case_run_chain` |
| chat | `assistants`, `assistant`, `create_session`, `get_session`, `close_session`, `chat`, `stream_chat`, `resume_run`, `stop_run`, `list_conversations`, `get_conversation` |
| feedback and meta | `submit_feedback`, `turn_feedback` (helper), `whoami`, `server_info`, `models`, `health` |

Out of the first release, with the reason:
- **Authoring** (`_authoring.py`, about 60 methods: extraction, drafts, proposals, reviews, lint, guidance, catalogs, blueprints,
  document references, vocabulary): an operator tool surface that Plato's own pages cover, needs reviewer roles the first consumer does
  not have, and is the largest block to type and test. A second release if a consumer asks.
- **Eval** (`_eval.py`, about 25: datasets, experiments, scorers, optimizations): operator-only, large payloads.
- **Feedback administration** (`feedback_list`, `process_feedback`, `review_feedback`, aggregates, configs): operator-only; only
  `submit_feedback` is in.
- **Corrections import and export sheets, demos, model overlays, pricing, prompts, processes** (`start_process`, `process_callback`),
  **`invoke_skill`, `start_skill_action`, `assistant_openapi`, `trace`, `operation`**: server-to-server or operator surfaces. Process
  callbacks are called by an engine, not a browser; the rest have no mortgage-app consumer named in the survey.
- **Binary and spreadsheet downloads** (`*_xlsx`, `pack_archive`, `blueprint_bundle`, `export_*`): need a Blob return convention; deferred
  with the authoring block.
- **CLI** (`cli.py`): not applicable to a browser package.

### Types

- `openapi-typescript` (devDependency) generates `src/generated/plato.d.ts` (types only, no runtime) from a spec file committed beside it
  as `openapi/plato.openapi.json`. The spec is produced by a small Python script that imports `create_plato_app` with the repo's test
  wiring and writes `app.openapi()` with sorted keys, so no running server or database is needed. Commands, in `package.json`:
  `gen:spec` (the Python script), `gen:types` (`openapi-typescript openapi/plato.openapi.json -o src/generated/plato.d.ts`), `gen`
  (both). Regeneration happens on a Plato bump and whenever a route or model changes; a Plato commit that changes the served schema
  without regenerating fails the check below.
- **Drift check** (a Python test in `tests/plato/static/` or a `tests/js/` folder, not a JS test, because the source of truth is Python):
  builds the app's OpenAPI in-process, serializes it as the generator script does, and asserts it equals the committed spec file; a second
  assertion runs the type generator when `node` and the lockfile are present and compares to the committed `.d.ts` (skipped, and said so,
  when node is absent). A failure message names the one command that fixes it.
- Hand-written method signatures reference generated types by name (`components["schemas"]["CaseRunRequest"]`), so a removed or renamed
  schema is a compile error in the client's own typecheck, not a runtime surprise.
- Known weakness to check first: how many in-scope answers are typed as free-form dicts in the OpenAPI (FastAPI routes returning
  `dict`). Those stay loose; the plan does not add response models to Plato routes as a side effect (separate, owner: sonnet-runtime).

### Packaging (question 2)

- **Built `dist/`, not source TypeScript.** japes-client ships source and leaves compilation to the consumer's bundler. That works for
  Vite apps that compile files in `node_modules`, but it ties the consumer's TypeScript settings to ours and fails under vitest's
  externalization or a plain Node consumer. plato-client builds ESM plus `.d.ts` with `tsc` (no bundler: one file per module, `exports`
  pointing at `dist`, `sideEffects: false`). Both UIs target ES2020 with `moduleResolution: bundler`, so ESM with no CommonJS output is
  enough; add CJS only if a consumer needs it.
- **Distribution:** not a git dependency (npm has no subdirectory form). Options, in order: (1) the org's npm registry under the scope
  the UIs already install from (`@jazzx-llc`, host unverified), published by the user's own script, since the plan never writes to
  GitHub; (2) until then, a tarball from `npm pack` committed nowhere and handed to the UI as `file:` or a release URL. The package name
  follows whichever scope is chosen; the survey's scope question is open.
- **What mortgage-app needs:** nothing beyond what it has. No axios dependency (the client uses `fetch`; axios's interceptors stay for
  their other services). A `plato.client.ts` in their style is a 15-line wrapper that constructs `PlatoClient` with
  `${INSTANCE_URL}/plato`, `tenantId` and a `headers` provider reading `getJwtToken()` and `getUserId()` from their `@/utils`, so the
  Bearer and `x-user-id` come from the same place their interceptor reads them. Errors: their interceptor normalizes axios errors to
  `StandardApiResponse`; the wrapper catches `PlatoError` and throws the same normalized `Error` shape, including the 401 session-expired
  event, so callers do not learn a second error type. Tests in the UI mock `fetch` or inject the `fetch` option, as japes-client allows.
  `createBaseClient` is not used (it builds axios).
- **Credit:** the structure (constructor options, injectable `fetch`, header merge) is re-expressed from japes-client, which has the same
  author (git log: both commits by the user), so the docstring carries `Author: Virendra Mehta <virendra.mehta@jazzx.ai>` and no
  derivation line; mortgage-app's clients are not copied, only their header names are matched; the SSE reader is new.

### Tests (question 3)

1. **Unit** (`node --test` like japes-client, or vitest if the UI toolchain should match; recommend `node --test` to stay zero-dependency):
   header merge and precedence, key reuse across retries, `PlatoError` message, retry matrix, SSE reader on split chunks and a
   multi-line `data:`, `followCaseRun` reconnect from the last `seq` and the terminal rule.
2. **Contract against a real local Plato** (Python `pytest`, because the server fixture is Python): `tests/js/test_plato_client_contract.py`
   starts `create_plato_app` in a uvicorn thread on a free port with its own temp SQLite, `ScriptedLLM` and the mock KH (the
   `test_plato_recorded_session.py` wiring, which already runs the demo pack with a scripted LLM), sets no provider or database variable,
   then runs the compiled client's contract script with `node` (stdin, never `node -e`) over: `serverInfo`, `whoami`, publish and activate
   a pack, `assess`, `submitCaseRun` then `followCaseRun`, a chat turn through `streamChat` and `resumeRun` from a middle `seq`, and an
   error whose message equals the server's `detail`. Skips with a stated reason when node or the build is absent. No provider call, no
   spend; never the pinned :8000 Plato or the shared Postgres.
3. **Method-list pin** (Python, no node): `tests/js/test_plato_client_method_parity.py` parses the TS source's exported method names and
   asserts, for the in-scope set, `camel(python_name)` exists in JS and `PlatoClient` has it; and for the Python methods left out, that
   each is named in an `OUT_OF_SCOPE` list with a reason (so a new Python method fails until someone puts it in scope or lists it). The
   scope table above becomes that list's seed.
4. **Typecheck** in CI of the package (`tsc --noEmit`) and the drift check from Types.

### Should Plato's pages adopt it later? (question 4)

Cost, not built: pages inline their script under `page_csp` (`script-src 'self' 'unsafe-inline'`), and `shared.js` is spliced into each
page by the server rather than served as a file. Adopting means (a) a build step in `plato/` (today pages need none) producing a bundle
the image carries, (b) serving it as a file from `'self'`, which the current CSP already allows, so the CSP change is small and is the
opposite of what was feared: the pages could drop `'unsafe-inline'` only after all inline script moves to files, a much larger change,
(c) rewriting `call`, `headers` and the error convention onto the client, with the pages' `X-Tenant-Id` and `x-user-id` input boxes
becoming the header provider, (d) every page fetch must still carry `X-Trace-Id` and a tenant, and the guards in
`test_plato_page_trace_header.py` and `tests/plato/static/test_tenant_header.py` read the page source for `fetch`, so they would move to
the client, and the plan's own rule (keep `fetch` in the page) is reversed. Benefit is one tested implementation; the pages are a
dozen files with a working convention. Recommendation: do not, until a second consumer proves the client and the build step exists for
another reason.

### Before the tenant allow-list and bearer verification land (question 5)

Work queued with sonnet-runtime (tenant allow-list, optional `OidcPrincipalSource` wiring). Until it does, the client must not:
- imply that a `tenantId` or `x-user-id` is verified, or document a header provider as authentication; the README says identity is
  whatever the gateway enforces;
- be pointed at a Plato reachable by a browser without a gateway that strips and re-injects `x-user-id`, `x-user-roles`,
  `x-security-context` and `X-Tenant-Id` (it cannot detect this);
- default `credentials` to `"include"`, or send a cookie-borne identity;
- hard-code `x-user-id`, a role header or a tenant claim name (a provider decides; the allow-list work may change what is trusted);
- cache or persist tokens or identity (no storage in the client);
- carry an `approver` or `claimed` identity in a body, because Plato reads those as claims only where identity is not required;
- ship a release tagged as production-ready against a deployed Plato; the first release is versioned with Plato and says so.
After they land: a `tenantId` the allow-list refuses is a 4xx the client already surfaces; a bearer provider needs no client change;
the README then states the supported identity options.

## Steps, when approved

1. `js/plato-client` scaffold: `package.json`, `tsconfig`, README with the identity warning above, Author lines. (+about 120 lines)
2. Spec script, committed spec, generated types, drift test. (+about 90 lines plus generated)
3. Core, errors, retry, SSE reader with unit tests. (+about 450 lines)
4. In-scope methods grouped by area, parity test. (+about 500 lines)
5. Contract test against the local app. (+about 200 lines)
6. CHANGELOG entry; one consolidated commit round on the working branch. Never push, never bump a version.

## Decisions needed from the user

1. Identity option A, B or C is not the client's decision (the provider hook serves all three), but the README text and the first
   consumer's wrapper depend on it.
2. Package scope and registry (`@jazzx-llc` versus `@jazzx`), and whether a tarball is acceptable until a registry is chosen.
3. First-release scope above (about 40 of 98 methods), in particular whether authoring belongs in a second release.
4. Contract test location: `tests/js/` (new folder, per the placement rule) is proposed.

## Not verified

- The org's npm registry and who publishes to it; whether the UIs' CI can install from it.
- Whether Plato's chat and run streams survive the gateway's SSE handling (also open in the survey).
- How many in-scope responses are untyped in the OpenAPI.
- That a Vite 6 dev server and vitest 4 resolve a `dist` ESM package from `file:` without extra config (expected; not run).
