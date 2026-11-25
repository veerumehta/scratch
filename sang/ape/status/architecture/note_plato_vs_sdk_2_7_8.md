# Plato versus the SDK, part 1 (read-only, v278)

Read on `v278` (tip 5cf0982d) by grep and file read; nothing was edited or run against a provider. One finding rests on a tool measurement made earlier (span redaction, see the parity note). Sibling and customer names stay out of every proposed SDK name.

**Overall.** Plato is already a shell over the SDK. `plato/` is 13.4k lines; the big route modules (`api/packs.py` 2096, `api/assistants.py` 1007, `api/pack_review.py` 645, `api/runs.py` 543) are route handlers that call `jazzx_sdk.pack.*`, `jazzx_sdk.runs`, `jazzx_sdk.processes` and the chat lifecycle, with refusals mapped to HTTP codes. What is left in Plato that a second host would have to rewrite is small and listed below. Counts: A 9 items (3 real gaps, 5 partial, 1 deliberately kept), B 9 items (3 worth doing, 1 later, 5 no), C 5 items, D 6 checks (4 covered, 2 partial).

## A. Logic in `plato/` that belongs in `jazzx_sdk`

| # | Where | Verdict | Size | SDK shape (rule 7) |
|---|---|---|---|---|
| A1 | `plato/wiring/default.py:659-702` `resolved_db_backend`, `connection_string_complaint` | **Real gap** | XS-S | `jazzx_sdk/fabric/db/connection.py`: `connection_string_complaint(value, *, backend, name)`; Plato keeps the env names |
| A2 | `plato/wiring/default.py:545-560` (tenant from request), `plato/wiring/served_tenants.py:43-160` (`parse_tenants`, `check_tenants`, `ServedTenants`) | **Real gap** | M | `jazzx_sdk/fabric/tenancy.py`: `header_tenant_resolver(header, allowed, *, deployed, default)`; `jazzx_sdk/server/served_tenants.py`: `check_tenants`, `ServedTenants(store, key)` over the existing settings store |
| A3 | `plato/api/packs.py:136-192` (`_persist_active_pack`, `_stored_active`, `_durably_active`, `_expected_active`), `plato/wiring/default.py:183` (`pinned_version`), `with_active_pack` | Partial | S-M | `jazzx_sdk/pack/activation.py` (it already has `pack_references`, `parse_pack_reference`): add `with_active_pack` and an `ActivePacks` store over the settings table |
| A4 | `plato/api/runs.py:201-224` `_correct` and `:431-472` `resume_run` | Partial | S | `jazzx_sdk/pack/corrections.py`: `record_and_sync(...)` returning the report with `case_sync` |
| A5 | `plato/api/packs.py:87-96` `is_library_version` | **Real gap** (small) | XS | `jazzx_sdk/rules/library_view.py` beside `library_versions()` |
| A6 | `plato/api/assistants.py:446-473` and `:573-620` (blocking and streamed turn repeat trace, prepare, cost record) | Partial, inside Plato | S | one helper in Plato first; SDK only if a second host streams |
| A7 | `plato/api/database.py:28-160` `describe_database`, `read_table` | Partial | M | `jazzx_sdk/fabric/db/inspect.py`; no second consumer shown |
| A8 | `plato/wiring/default.py:317-366` `missing_config`, `:714-737` `pack_archive_complaints` | Kept in Plato | none | the rules name Plato's env variables and a host's list differs |
| A9 | `plato/api/formal.py:41-57` `_inline_generated_definitions` | Partial | XS | `jazzx_sdk/formal/`: `inline_definitions(schema)`; take it when a second need appears |

**A1.** The validator reads quoted values, placeholders, libpq and ADO strings and the wrong driver scheme, and never echoes the value. The SDK has only `_ensure_async_driver` (`jazzx_sdk/fabric/db/engine.py:25`), which rewrites a scheme and complains of nothing. Any host on `fabric.db` hits the same deployment mistakes. Test and docs move with it.

**A2.** The rule "trim the header, refuse a tenant the list lacks (403), require the header when deployed, default tenant locally, warn when no list is set" is a deployment rule, not a Plato one. The SDK holds the pieces (`TenantNotAllowed`, `tenant_of`, `is_tenant_id`, `DbSettingsStore`); Plato composes them. The timer-refreshed list read on every request is the part a second host would have to write again. Plato keeps `PLATO_TENANTS` as the key name.

**A3.** The activated pack per tenant is persisted as an env-shaped string in the settings table, merged by a read-merge-write that the code itself marks `TODO(activation-merge-lost-update)` (`packs.py:147`). Parsing is in the SDK, composing is in Plato, so the fix for the lost update needs both. Moving it lets the SDK own one transactional update.

**A4.** `_correct` writes the corrections, syncs the gold case, and reports a failed sync inside the answer; `resume_run` orders check, approver, corrections, resume. A host that resumes runs repeats the order. Partial because the SDK service already holds `record_corrections` and `check_resume`; the missing piece is the two-step composition.

**A5.** A 10-line predicate for a rules-library version name that sits two modules away from the function that lists the versions.

**A6.** The same 25 lines (trace observe, prepare, lifecycle, cost record, `terminal` fields) appear in the blocking and the streamed path. That is duplication inside Plato first; fix it there with one helper, and move it to the SDK only when another host streams a turn.

**A7 to A9 and what is kept.** A7 and A9 are real code a host could use but nobody else has asked; classify and defer (CLAUDE.md "don't generalize unhit"). A8 stays: the complaints name Plato's env variables and the readiness list is each host's own. `plato/demos.py` (demo manifests, validators) and `plato/guide_*` are Plato's own product surface and stay.

## B. Recent SDK additions Plato does not yet use

| # | SDK addition | Plato surface | Size | Worth it |
|---|---|---|---|---|
| B1 | `ProcessReader` (`processes/reader.py`: `history`, `steps`, `definition`; `reader_for` on the registry) for Flowable, Temporal, conductor | `GET processes/{name}/instances/{id}/history` and `/steps`, `GET processes/{name}/definition`, behind the owner check `owned_status` already does (`plato/api/processes.py:115-127`); both clients get methods | S-M | **Yes**: today a person sees only state and outcome, and the process evals the readers serve are SDK-only |
| B2 | `wait_for_process` (`processes/wait.py`) | no route (a long request is wrong); a client helper `wait_process(name, instance_id, timeout)` polling `process_status`, in both clients | XS-S | Yes, small; the routes already exist |
| B3 | `prose_to_vocabulary` pipeline, `Vocabulary` fields and `merge` | a draft route that runs the pipeline over a stored document and writes a draft vocabulary for review; the Vocabulary page already shows concepts. There is no generic "run a registered pipeline" route in Plato (grep `load_pipeline` finds none in `plato/api`) | M | **Later**: after B5 of the vocabulary plan lands and has a reviewer flow; building the route before the review step invites unreviewed vocabulary |
| B4 | Embeddings (`LLMManager.embed`, embedding cards) | `GET models/pricing` already lists embedding cards (`pricing_table` calls `list_model_cards(kind=None)`, `model_overlay_db.py:354`) but its rows carry no `kind`, so the page cannot label them | XS | Yes: add `kind` to the row and a column or filter on the Models page. No embeddings route: Plato is not an embedding service |
| B5 | `run_turn`, `spec_from_definition` (`agents/turn.py`) | none: it runs a stored agent definition for a worker; Plato's assistant path goes through the chat lifecycle | none | No |
| B6 | `ClientLayer.kernel_for`, `shared_kernel_url` | none: Plato wiring builds its layer in `_client_layer` and never calls a per-workspace Kernel (grep `kernel_for` in `plato/` is empty) | none | No |
| B7 | Per-call tier pricing, span redaction | automatic: Plato's turn costs come from `turn_cost_records` and its traces from the SDK hooks | none | Nothing to build; the Plato guide's observability page could say span text is scrubbed |
| B8 | Kernel admin invocation and step context | Plato does not use the Kernel admin client | none | No |
| B9 | Request headers on embeddings, tenants | tenants is A2; the request-header work reaches Plato through the SDK clients with no Plato change | none | No |

**B1 evidence.** The process routes call `start_and_record` and `owned_status` only; no file under `plato/` mentions `reader_for` or `ProcessReader`. The registry already hands the reader out, so a route is `registry.reader_for(spec)` then the owner check, then the answer.

## C. Reverse leaks: Plato code the SDK already has

1. **`_tenant` helper copied 14 times** (`async def _tenant` in 14 route modules; 12 bodies are `return await tenant_of(request, tenant_from_request)`), plus `_idempotency` in several of them (assistants, processes, runs and others). SDK shape: `GovernedRouter` takes the resolver and gives routes a `tenant` dependency. XS-S, mechanical, removes the chance of one router forgetting the allow-list answer.
2. **`_upload_cap` three times** (`packs.py:67`, `documents.py:29`, `document_references.py:47`): the same env-int-with-default around the SDK's `read_capped` (`server/uploads.py:18`). XS; an `env_cap` argument on `read_capped` removes them.
3. **Client `pack_archive`** (`jazzx_plato_client/packs.py:61`) restates the SDK's (`pack/store.py:78`). Deliberate: the client has no SDK dependency, and `tests/test_plato_client_packs.py:86` asserts byte equality. Covered.
4. **`_day` and `_moment`** (`guidelines.py:30`, `stats.py:26`): `_day` delegates to `parse_iso_day`; `_moment` parses an epoch or ISO text locally. The SDK has no epoch-or-ISO parser, so leave it (one use).
5. **`refuse_ephemeral_blobs`** (`packs.py:119`) is posture plus A8's complaint; it follows A8 and stays.

## D. The OpenAPI spec and the two clients

- **Method names, Python against JS: covered.** `tests/js/test_plato_client_method_parity.py` fails when a public method exists on one side only, with `aclose` as the single excused entry.
- **Routes against the Python client: covered.** `tests/test_plato_client_routes.py` calls every public method against a recorder and compares with the routes of a real app; the only unwrapped routes are the explicit `OPERATOR_ROUTES` (settings, database, logs, metrics, overlays, seeding, pages).
- **JS client against a live Plato: covered** (`tests/js/test_plato_client_contract.py` builds the package and runs scenarios over a socket).
- **Versions: covered** (`tests/js/test_plato_client_drift.py`).
- **Partial: free functions.** The Python client ships `pack_archive`, `publish_pack`, `discover_root`, `resolve_pack_root` and a CLI (`jazzx_plato_client/packs.py`, `cli.py`) with no JS twin and no entry saying why; the method parity test sees only class methods. Reasonable (they read the file system), but the exclusion is unrecorded. XS: list the free exports in the parity test with reasons.
- **Partial: SDK host routes.** `POST /invoke` and `GET /stream/{run}` from the SDK server appear in the spec (outside the prefix) and in neither client. Symmetric, and the chat and run routes cover the same ground; no action.

New operator routes from this release (`GET config/tenants`, `PATCH config`) are in `OPERATOR_ROUTES`, so neither client has them. If scripts need to set the served list, a `served_tenants()`/`set_served_tenants()` pair is XS in both clients; the CLI `python -m plato tenants` covers operators today. Not recommended yet.

## Top 8 by value

1. **A2 served tenants and the tenant resolver to the SDK** (M): the multi-tenant rule every host needs, and the most recent churn.
2. **B1 `ProcessReader` routes and client methods** (S-M): the one new SDK capability that has no Plato surface and a clear user (people debugging a process).
3. **A3 activated-pack persistence to `pack/activation.py`** (S-M): removes a marked lost-update race by giving it one owner.
4. **A1 `connection_string_complaint` to the SDK** (XS-S): small, pure, tested, protects every host's first deployment.
5. **C1 one tenant dependency instead of 14 `_tenant` copies** (XS-S): drift prevention on the allow-list path.
6. **A4 `record_and_sync` for corrections** (S): one ordering, one place.
7. **B4 `kind` on pricing rows and the Models page** (XS) with **A5 `is_library_version` move** (XS): two tidy small items for one commit each.
8. **B2 `wait_process` helper in both clients** (XS-S): rides on routes that exist.

**Pushed back (not worth doing now):** A7, A8, A9 (no second consumer, or host-specific rules); B5 to B9 (no Plato surface: `run_turn`, `kernel_for`, Kernel admin context, embeddings route); B3 until the vocabulary review step exists; a tenants method in the clients.
