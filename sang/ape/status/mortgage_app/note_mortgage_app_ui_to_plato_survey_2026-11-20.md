# How the mortgage-app UIs could call Plato (survey, 2026-11-20)

Read-only survey of `/Users/sangit/src/mortgage-app` (commit 95ce5dbe08; `fulfilment-ui`, `salesai-ui`, `deploy/`, `jstack-setup/`,
`fulfilment-process/`, `salesai-process/`) against japes `plato` v0.3.6 (live `/openapi.json` on the pinned :8000, GET only). Source and
config only; no loan data opened, no model call, nothing changed outside this note.

## Short answer

- **Plato has no Knowledge Hub-shaped surface.** None of `/api/v1/reasoning/entities*`, `/api/v1/global-config`, `/api/v1/collections*`
  exists on Plato (the live OpenAPI has 255 paths and none of these). The UIs' KH calls cannot be pointed at Plato by changing a base URL.
- **`fabric.entities`, `fabric.global_config` and `fabric.collections` are facades over a KH client** (`EntityStore(kh_client)`,
  `GlobalConfigStore(kh_client)`, `CollectionsStore(kh_client)`), not storage. They could back a Plato route only by proxying a real KH.
  Plato's own persistence is its `fabric.db` tables.
- **The sound first use** is the UIs calling Plato for what Plato owns (packs, case runs, chat, documents, feedback, assessment results),
  beside the KH client, not instead of it.
- **Identity needs a gateway that Plato trusts**: a deployed Plato believes the headers it is sent (details in section 2), so a browser
  must never reach it directly.

## 1. Knowledge Hub calls in the UIs

Verified: each UI has one `knowledgehub(endpoint, method, data)` function over an axios instance on `${INSTANCE_URL}/knowledge_hub`. The
call sites build most endpoint strings in a variable, so the counts below are `knowledgehub(` call sites and endpoint-string occurrences in
the files that import it (tests excluded), not an exact request tally.

- Call sites: fulfilment-ui 48, salesai-ui 14.
- Endpoint strings, fulfilment-ui / salesai-ui: `/api/v1/reasoning/entities` 38+6 / 21+8 (GET list by `entity_type`, `collection_id`, OData
  `filter`, `orderby`; POST create; PATCH; DELETE), `/entities/filter` POST 15 / 0, `/entities/{id}/json` PATCH 1 / 2, `/global-config/?name=`
  8 / 0, `/api/v2/collections/documents/...` (upload, preview) 1 / 1, `/api/v1/collections/...` (documents, download) 1 / 3,
  `team_memberships`, `teams`, `projects_user`, `user`, `user/role`, `resources`, `keto/relation-tuples`, `assistant_fetch_users` 1-2 each.
- `/api/v1/invocation/start-and-wait` and `/start` (the biggest literal counts) are called through the `assistant` and `flowable` clients,
  not `knowledgehub`; they are not KH calls.
- Entity types (by `entity_type` literal count): Borrower 77, LoanCore 43, LoanApplication 24, Task 20, SubjectProperty 19, Condition 19,
  IncomeSource 16, ClassifiedDocument 16, ApplicationChecklist 14, Liability 13, then about 35 more with 1-11 each (LoanProject, FileContact,
  CoBorrowerInvitation, ThirdPartyRun, SourceDocument, Finding, DisclosurePackage, ...).
- Global configs read: `APP_CONFIG`, `THIRD_PARTY_SERVICES_CONFIG`, `JazzAssessmentSectionList`, `ExternalClassificationMappingList`, plus
  names taken from variables. Collections are addressed by two fixed collection UUIDs in config (`COLLECTION_ID`).

Mapping to Plato (nothing exists today in the first two columns):

| UI call | Plato route today | Missing, or SDK-backed |
|---|---|---|
| entities CRUD, `/filter`, `/json` PATCH | none | missing; `fabric.entities` is a KH proxy (`create/ensure/get/update/update_json/filter/list`) |
| `/global-config/?name=` | none (`/api/v1/config` is Plato's own runtime config, not KH rows) | missing; `fabric.global_config` is a KH proxy (`get/value/list/ensure/update/delete`) |
| collections, documents upload, preview, download | `/api/v1/documents` (GET, POST, PATCH, `/content`, `/read`) is Plato's own document store, a different contract | missing for KH shapes; `fabric.collections` is `list/get_by_name/ensure` only |
| teams, projects, keto, user, roles | `/api/v1/users`, `/reviewers` (directory) cover a small slice | missing |
| assessment results (Finding, Condition, LoanFindingsSummary) | `/api/v1/runs`, `/runs/{id}` and `/api/v1/packs/...` (case runs, figures, guidance) hold Plato's version | different model: a Case run, not KH entities; a mapping layer is a design decision |

Reading: a thin KH-compatible shim on Plato would be a large new surface for no gain, since a real KH already serves it. The UIs gain
from Plato where Plato produces the data (case runs, conditions, assessments, chat), which the UIs would read from new routes or from KH
entities Plato writes (`fabric.entities` writing to KH, which the mortgage flows already read).

## 2. Identity: how a deployed Plato verifies the caller

Verified in code (`plato/wiring/default.py`, `jazzx_sdk/server/app.py`, `jazzx_sdk/authority/principal.py`, `jazzx_sdk/identity.py`,
`jazzx_sdk/safety/oidc.py`):

- **Tenant**: `tenant_from_request` takes the `X-Tenant-Id` header (stripped). Deployed (a posture is set) it is required: no default tenant,
  a missing header is a 400 on tenant routes. **It is not checked against an allow-list**: `PLATO_TENANTS` only picks the local default
  tenant, and the `tenant_name` directory check applies only when a tenant directory is configured. A caller that can set the header can
  address any tenant.
- **Identity**: with `JAPES_REQUIRE_IDENTITY` on (forced on in strict postures) every request except `/health` must carry identity or gets a
  401; identity is `x-security-context` (base64 JSON) or `x-user-*` headers, read by `HeaderPrincipalSource`. **Plato trusts those headers
  as sent.** It does not verify a JWT by default. `OidcPrincipalSource` (verified bearer token, `jazzx_sdk/safety/oidc.py`) exists, and when
  used identity headers are ignored, but nothing in `plato/` wires it (`principal_source` is never set in Plato); turning it on is code,
  not config.
- **Roles**: authoring and review roles come from the `x-user-roles` header (`AuthoringRoles`; header name and role names are env). Same trust.
- **Reads vs writes**: in strict posture reads need required identity or an `auth` dependency, and writes need an `auth` dependency (the
  gates in `jazzx_sdk/server/gates.py` and `config/posture.py`). A gateway-only deployment with `JAPES_REQUIRE_IDENTITY` allows reads and
  withholds the config-style writes.
- **Where a browser could set its own identity**: everywhere, if it reaches Plato without a gateway that strips and re-injects
  `x-user-id`, `x-user-roles`, `x-security-context` and `X-Tenant-Id`. Plato's own pages do exactly that: `shared.js` sends `X-Tenant-Id`
  and `x-user-id` from two input boxes in `localStorage`, no bearer token, same origin. Approver names in a body are taken as claimed only
  when identity is neither required nor implied by a deployed posture (`acting_approver`).
- **CORS**: `ServerSettings.cors_origins` defaults to `["*"]` with credentials off; Plato does not override it (no CORS setting found in
  `plato/`). With `*`, a cross-origin browser call works only without credentials, which is fine for header-based identity and wrong for
  cookies.

What mortgage-app would have to send, assuming its existing gateway (below) fronts Plato: the gateway verifies the Bearer JWT, then injects
`x-user-id` (plus `x-user-name`, `x-user-email`, `x-user-roles`, or a ready `x-security-context`) and `X-Tenant-Id` from the token, and
strips the same headers from the inbound request. The UI would still send its Bearer, `x-user-id`, `x-user-session-id` and `X-Trace-Id`
(its interceptor already does), and would add `Idempotency-Key` on writes (Plato's own pages do; the UI interceptor does not today).
**Unverified**: whether the JazzX gateway strips client-supplied identity headers (no gateway config is in this repo), and which token
claim carries the tenant.

## 3. Routing and CORS

- Verified: every UI service is `${VITE_INSTANCE_URL}/<service>` (`/knowledge_hub`, `/assistant`, `/flowable`, and so on); CI sets
  `VITE_INSTANCE_URL` to `https://qa-gw.jazzx.dev` (salesai-ui QA workflow), and the Vite dev server proxies `/api/knowledge_hub` and
  `/api/assistant` to a `*-gw.jazzx.dev` host with a path rewrite. `jstack-setup` names the gateway nginx as `jaxi_nginx` with prefixes such
  as `/integration-hub` and `/mock-server`.
- So the gateway is path-prefix routing to services. A Plato route needs a `/plato` prefix in that nginx (strip the prefix; Plato's own
  `prefix` setting then must match or be empty), the gateway to inject the identity headers, and a Plato deployment (the Plato image exists
  in this estate's CI; the cloud deploy thread is open, see `plato-cloud-deploy-open-threads` in memory).
- CORS is moot when the browser calls the gateway origin, same as the other services. It matters only for a dev server hitting a gateway
  directly; the Vite proxy already avoids it.
- **Not verified**: the nginx config itself (it lives in `terraform-azure-jaxi*` or the jstack repo, not read), and the SSE behavior
  through it for Plato's streaming routes (`/runs/{id}/stream`, chat).

## 4. A Plato client in their style

Their pattern: `base.client.ts` makes an axios instance with interceptors; `knowledgeHub.client.ts` is a 50-line file exporting one
function `(endpoint, method, data, signal)` returning `StandardApiResponse`. A Plato client would be `plato.client.ts` beside it:

- `createBaseClient(`${INSTANCE_URL}/plato`, 'Plato')`, one exported `plato(endpoint, method, data, signal)`, plus `X-Tenant-Id` from the
  session. The shared interceptor already sets Bearer, `x-user-id` and `X-Trace-Id`; the StandardApiResponse normalizer would need a check
  against Plato's error shape (`{"detail": ...}` with 4xx; the KH shape differs).
- salesai-ui's base client adds axios-retry on GETs only; a Plato client inherits that, which is right (Plato writes need an
  `Idempotency-Key` instead, and a retried POST without one is a double write).
- SSE (chat, run streams) is not axios: use `@jazzx/japes-client` (`/Users/sangit/src/japes/js/japes-client`, zero dependency, `invoke`,
  `stream`, `run` over fetch) or fetch directly, because axios does not stream. It targets a `/invoke` and `/stream` server-mode contract,
  which Plato's `/invoke` and `/stream` paths provide; the Plato chat routes' own shapes are separate and unchecked here.
- **Types**: generate from the running Plato's `/openapi.json` (255 paths, one source of truth), not by hand. Commands (not run here, no
  generator is installed in japes or mortgage-app today; `openapi-typescript` is the usual choice and is an addition to their
  `devDependencies`):
  `npx openapi-typescript https://<gateway>/plato/openapi.json -o src/services/types/plato.generated.ts`, and a package script
  `"gen:plato-types"`. The spec is served at `/openapi.json` (confirmed live, version 0.3.6) and `/docs`. Generate types only; keep the
  axios function hand-written so the StandardApiResponse and session-expiry interceptors stay in force. Pin the generated file to the Plato
  version in its header and regenerate on a Plato bump (the Python client is versioned with Plato for the same reason).

## 5. Server side: Flowable and the Python tool resources

- **Verified: nothing in mortgage-app imports japes, `jazzx_sdk`, `jazzx_plato_client` or `plato`.** A grep of Python imports across the
  repo finds none; the only text hit is a macer constant naming a setting (`japes_knowledge_hub_url`) in `automation/macer`.
- The tool resources (`fulfilment-process/common/resources/tools/*.py`, `salesai-process/common/resources/tools/*.py`) are plain async
  functions with a docstring header (`description`, `type: knowledge_hub`, `executable`, `code_params`) that call KH over `aiohttp` through
  `app.settings` and `common.utils`. They run inside the JazzX tool executor's runtime, not in a repo with its own dependencies.
  `jstack-setup` and `automation` carry their own `pyproject.toml`/`requirements.txt` with no japes entry.
- **Could they call Plato?** Yes, in two ways, both decisions for the owners:
  1. `jazzx_plato_client` (httpx, pydantic, pyyaml, no SDK dependency; `PlatoClient(url, tenant_id=...)`) imported by a tool function.
     It needs to be installed in the executor image, and the identity headers must be forwarded: the tools already take a `headers`
     argument and `merge_context_headers_parameter`, which is the seam for passing the caller's identity through.
  2. A plain `aiohttp` call to a Plato route from the tool, as they do for KH, with no new dependency. Smaller, but it repeats the
     retry, idempotency key and error handling the client already has.
- Flowable service tasks call the tools through the process engine; a BPMN flow reaching Plato goes through a tool resource, so the same
  two options apply. **Not verified**: which Python version and dependency set the executor image has (not in this repo), so whether the
  client's `python >=3.12` floor is met.

## What I could not verify

- The gateway (`jaxi_nginx`) config: whether `/plato` can be added, whether it strips inbound identity headers, whether it passes SSE.
- Which JWT claim carries user, roles and tenant, and who validates the JWT today (the UI sends it; the services behind the gateway get
  headers).
- The executor image's Python version and installed packages.
- Whether a deployed Plato exists to point a UI at (the open cloud-deploy thread), and its `JAPES_REQUIRE_IDENTITY` and posture.
- Exact request counts per endpoint (endpoint strings are built in variables; the counts are string occurrences and call sites).
- The Plato chat and run-stream wire shapes against `@jazzx/japes-client`.

## Open design questions for the user

1. Which Plato data would the UIs actually show first (conditions and findings from case runs, chat, pack status)? That decides new
   routes versus entities Plato writes to KH.
2. Should Plato verify the bearer itself (wire `OidcPrincipalSource`, a small code change in `plato/`) or stay behind a trusted gateway?
   A tenant allow-list is missing either way.
