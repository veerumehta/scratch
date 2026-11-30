# Knowledge Hub port groundwork: implementation brief

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

This is a work brief for Claude Code. It describes four changes to make in this repository
(`japes`). Read it fully before starting, then work through the parts in order. Each part is one
commit. Parts 1 to 4 are the groundwork. Parts 5 to 8 make japes' calls to the Knowledge Hub fewer
and cheaper, and depend on the groundwork being in place.

## Status

**Parts 1 to 4 are reported done on the local branch `v281` (head `579e8958`), not yet pushed.**
This comes from the session that works on that branch, on 30 Nov 2026. The author of this brief
has not seen the code, so treat the details below as reported until the branch is on the remote.
**Parts 5 to 8 are not started.**

What is reported on `v281`:

| Part | Where | Notes |
|---|---|---|
| 1. Typed protocol | `jazzx_sdk/clients/kh_protocol.py`, `tests/test_kh_protocol.py` | Per-port protocols and a signature guard. Adds `get_document_metadata`, `get_collection`, `in_workspace`, `strict`, `close`. |
| 2. Contract suite | `jazzx_sdk/clients/kh_contract.py`, `tests/contracts/` | Runs on the mock and on the HTTP client over `ASGITransport`, plus a fabric smoke. 10 strict xfails and capability skips, each with a reason. |
| 3. Backend by name | `jazzx_sdk/clients/kh_backends.py`, `config/backend_names.py`, `client_layer.py`, `fabric/config.py`, `fabric/fabric.py` | `JAPES_KH_BACKEND`, default `auto`; built-ins `http` and `mock`; entry-point group `jazzx_sdk.kh_backends`. |
| 4. Timing and counting | `jazzx_sdk/clients/kh_metering.py`, `tests/contracts/test_kh_call_baseline.py` | `MeteredKnowledgeHub` wrapper, spans named `kh.<method>`, histogram `jazzx.kh.call.duration`, `KhCallTally` collector, pinned baseline counts. |

Reported departures from this brief:

- **Mock ids are UUIDs now** (entity, collection, ontology, document). Code that reads mock ids
  is affected; the 2.8.1 upgrade note lists it as breaking.
- **`is_mock` is not a protocol member.** A data member makes `issubclass` raise on a
  `runtime_checkable` protocol, so it stays a documented attribute.
- **Part 1 step 7 was skipped:** fabric stores are not annotated with the narrowest port.
- **The mock HTTP app serves about 7 routes,** so most of the contract suite's `http` column is
  capability skips. The HTTP client's behaviour is therefore much less pinned than the mock's.
- **mypy is not a gate** on this tree; it was not clean before the work.
- **`ClientLayer.knowledge_hub` now returns the metered wrapper,** which the upgrade note lists
  as breaking for code that checks the client's class.

What this means for Parts 5 to 8:

- Start from `v281` once it is pushed, not from `dev`.
- The baseline to lower is the one in `tests/contracts/test_kh_call_baseline.py` on that branch.
- "Keep the contract suite green for every implementation" is a weak guard on the HTTP side
  while the mock app serves so few routes. Before Part 7 changes how `get`, `list` and triples
  are filtered, extend the mock app to the routes those calls use, so the HTTP path is tested.

For reference, the last state checked directly: `main` at the `v2.8.0` tag (commit `18fca1a`),
where none of this exists.

The branch carrying this brief has `dev` at 2.8.0 merged in. Three things
2.8.0 changed that this work has to respect:

- **Service URLs are logged without credentials.** `ClientLayer.knowledge_hub` and the mock
  clients now pass URLs through `jazzx_sdk.failures.without_userinfo` before logging. When Part 3
  moves the construction code into registry factories, the moved log lines keep that call.
- **The mock's collection-name bookkeeping changed** for workspace copies (`mocks.py`: a copy
  carries its base's name, and only the base drops it). Part 2's workspace cases must pin the
  2.8.0 behaviour.
- **Router factories are the established way to serve routes from the SDK.** 2.8.0 added
  `jazzx_sdk/server/routes/ontology_api.py` and `knowledge_api.py`, each exposing
  `create_*_router` functions. Nothing in this brief adds routes, but later work that serves the
  fabric over HTTP should follow that shape.

## Why

The fabric reaches the Knowledge Hub through one protocol, `KnowledgeHubLike`. Today it has two
implementations: the HTTP client and the in-memory mock. More implementations are planned (one
that runs inside the Knowledge Hub process, one that stores data in `fabric.db`). Before any of
them is written, the protocol has to be strong enough to hold several implementations to the
same behaviour, and we need a way to choose one and to measure it.

Four things are missing:

1. The protocol pins method names only. Every method is `(*args, **kwargs) -> Any`.
2. The contract test checks that the methods exist, nothing about what they do.
3. There is no named way to choose an implementation. `ClientLayer.knowledge_hub` decides from
   whether a URL is set.
4. No call to the Knowledge Hub is timed or counted anywhere in this repository.

## What must not change

- **No behaviour change for any existing caller.** With no new configuration set, every code
  path must build the same client and return the same values as before.
- **`KnowledgeHubLike` keeps its name and import paths** (`jazzx_sdk.clients.KnowledgeHubLike`
  and `jazzx_sdk.clients.kh_protocol.KnowledgeHubLike`). About 56 references use it.
- **No new implementation is written here.** Do not add an in-process or database backend.
- **Parts 1 to 4 do not fix the call patterns** (for example `fabric.graph.traverse` issuing one
  query per subject). Part 4 measures them; Parts 5 to 8 fix them.
- **The Knowledge Hub service is not touched.** This brief is japes only.

## What is true in the code today

Verify each of these before relying on it; line numbers drift.

| Fact | Where |
|---|---|
| Protocol: 42 async methods, all `*args, **kwargs`, `runtime_checkable` | `jazzx_sdk/clients/kh_protocol.py` |
| HTTP client: 56 public methods | `jazzx_sdk/clients/knowledge_hub_client.py`, class `KnowledgeHubClient` |
| Mock: 58 public methods | `jazzx_sdk/clients/mocks.py`, class `MockKnowledgeHubClient` |
| The two already agree on signatures for the methods sampled (`create_entity`, `read_entity`, `read_entities`, `filter_entities`, `find_collection_by_name`, `create_collection`, `bulk_delete_entities`, `read_triples`, `create_triple`) | same files |
| Methods the fabric or server call that are **not** in the protocol: `get_document_metadata` (`fabric/docs/store.py`), `in_workspace` (`fabric/global_config/store.py`), `get_collection` (`server/mock_knowledge_hub_app.py`) | grep to confirm |
| In the HTTP client but not the mock: `generated_client`, `get_document_content`, `get_run_findings`, `read_entities_v2` | same files |
| Contract test: two cases, `issubclass` and the `is_mock` flag | `tests/test_kh_protocol.py` |
| A fabric-versus-raw-call parity test already exists | `tests/test_fabric_kh_parity.py` |
| The mock can be served over HTTP with the real paths, and the real client pointed at it through `httpx.ASGITransport` | `jazzx_sdk/server/mock_knowledge_hub_app.py`; pattern in `tests/clients/test_kh_bulk_delete.py` (search for `ASGITransport`) |
| Client construction: URL set gives the HTTP client, otherwise the mock, with `_refuse_mock_when_strict` guarding deployed postures | `jazzx_sdk/client_layer.py`, property `knowledge_hub` |
| Fabric construction passes `self.knowledge_hub` into `KnowledgeFabric` | `jazzx_sdk/client_layer.py`, property `fabric` |
| Backend names are validated in one place | `jazzx_sdk/config/backend_names.py` (`check_backend`, `*_BACKENDS` tuples) |
| Lookup by name goes through `NamedRegistry` | `jazzx_sdk/_registry.py`; example `tools/documents/templates.py` |
| Existing view wrappers over the client, built with `__getattr__` | `StrictKnowledgeHubClient`, `WorkspaceKnowledgeHubClient` at the end of `knowledge_hub_client.py` |
| Errors that must pass through wrappers untouched | `KH_PASS_THROUGH` in `knowledge_hub_client.py` |
| Workspace behaviour the mock models | `docs/FABRIC_WORKSPACES.md`, `jazzx_sdk/clients/mock_workspace_copies.py` |

## Repository rules that apply

- **Import tiers** (`.importlinter`, contract "jazzx_sdk tiers run one way"). `clients` sits
  below `observability`, `fabric` and `client_layer`. Code in `jazzx_sdk/clients/` must not
  import `jazzx_sdk.observability` or `jazzx_sdk.fabric`. It may import `opentelemetry` (a core
  dependency), `jazzx_sdk.config` and `jazzx_sdk._registry`. Run `lint-imports` after each part.
- **Eager import path.** `tests/test_import_boundary.py::test_no_backend_on_the_eager_path` and
  `docs/_importtime_baseline.txt` guard what `import jazzx_sdk` loads. Nothing added here may
  import `pytest`, `fastapi` or a backend at module scope on that path.
- **Contracts** (`docs/ARCHITECTURE.md`, "Choosing a contract"): a port with several backends is
  a `typing.Protocol`, backends conform structurally, a shared contract suite proves it, and
  lookup by name uses a `NamedRegistry` subclass. Prefer a wrapper around the port to a deeper
  hierarchy.
- **Module placement** (same doc): do not split a cohesive module into a package. Keep the
  protocol in `kh_protocol.py`.
- **Deprecation:** a renamed or moved public symbol keeps a delegating alias for one minor
  version. Nothing here should need one; say so if it does.
- **File headers:** new files carry a module docstring and the `Author:` line used across the
  repository.
- **Style:** line length 100 (black and ruff). mypy is strict.

## Part 1: type the protocol

**Goal.** `KnowledgeHubLike` states each method's parameters and return type, grouped by port,
and a test fails when an implementation's signature drifts.

**Steps.**

1. In `jazzx_sdk/clients/kh_protocol.py`, define one `Protocol` per port, each
   `runtime_checkable`: entities, documents, triples, ontologies, global config, collections.
   The existing comment headers in the file already mark the groups.
2. For every method, copy the signature and return annotation from `KnowledgeHubClient`. Where
   the client's annotation is `Any` but its docstring and code make the shape clear, write the
   real type (`dict[str, Any] | None`, `list[dict[str, Any]]`, `bool`, `BulkDeleteResult`).
   Leave `Any` only where the shape really varies, with a one-line comment saying why.
3. Add the three methods the fabric and server already call: `get_document_metadata`,
   `get_collection`, and `in_workspace`. `in_workspace` and `strict` are synchronous and return a
   view; put them with `close` in a small lifecycle protocol.
4. Make `KnowledgeHubLike` inherit from all the port protocols. Keep it `runtime_checkable`.
   Keep `is_mock` as a documented class attribute, default `False`.
5. Compare every protocol method against `MockKnowledgeHubClient`. Where the mock differs from
   the HTTP client, change the mock to match and note it in the commit message. If matching would
   change what an existing test expects, stop and list the case in the final report.
6. Replace the body of `tests/test_kh_protocol.py` with a signature guard: for each protocol
   method and each implementation, compare `inspect.signature` parameter names, kinds and
   defaults. Keep the two existing assertions.
7. Annotate fabric stores with the narrowest port they use where that is a one-line change
   (for example a store that only touches entities). Do not restructure stores.

**Done when.** The signature guard passes for both implementations, mypy passes, and the
methods-outside-the-protocol grep in the table above finds nothing in `jazzx_sdk/fabric/` or
`jazzx_sdk/server/`.

## Part 2: a behavioural contract suite

**Goal.** One suite of tests that any implementation can be run through, including
implementations that live in other repositories.

**Design.**

- Put the suite in the package so other repositories can import it:
  `jazzx_sdk/clients/kh_contract.py`. It imports `pytest`, so it must never be imported from
  `jazzx_sdk/clients/__init__.py` or anything on the eager path.
- The suite is a set of test classes that take a `kh` fixture. A consumer provides the fixture
  and a set of capability names; the suite skips, with a stated reason, any test whose
  capability the implementation does not declare.
- In this repository, `tests/contracts/test_kh_contract.py` runs the suite against two
  implementations:
  - `mock`: `MockKnowledgeHubClient()`.
  - `http`: `KnowledgeHubClient` pointed through `httpx.ASGITransport` at
    `create_knowledge_hub_mock_app(mock, require_security_context=False)`. This exercises the
    generated client and the route layer.

**What to pin.** Derive each expectation from what the two implementations do today. Where they
disagree, do not pick a winner silently: mark the case `xfail(strict=True)` for the
implementation that differs, with the reason, and list it in the final report.

| Port | Behaviours |
|---|---|
| Entities | Create then read round trip. Read of an unknown id answers `None`, not an error. Creating a second entity with the same name in one collection. `read_entities` with `skip`, `limit`, `orderby`, `order_direction`, and the OData shapes the fabric sends (`name eq '…' and entity_type eq '…'`, and a `collection_id` filter). `filter_entities` with each operator the fabric uses, plus `total`. Update, JSON partial update, delete answering a bool, bulk delete result shape including `dry_run`, delete all. |
| Collections | Find by name answering `None` when absent, create, list, get by name, get by id. |
| Triples | Create, bulk create, `read_triples` with `section`, `subject` and `predicate` filters, and that a triple is readable as an entity by id. |
| Ontologies | Create, read, list, update, delete, upload, `resolve_current_ontology`. Entity validation against an ontology schema where the implementation declares the capability. |
| Global config | List, get, create, update, delete. |
| Documents | Create, get, list, metadata, update, delete, retrieve by metadata. Search, download and bulk download behind capabilities. |
| Outage | Default mode answers `[]`, `None` or `False`; `strict()` raises `KnowledgeHubUnavailableError`. `KH_PASS_THROUGH` errors are never swallowed. HTTP-only capability. |
| Workspaces | The rules in `docs/FABRIC_WORKSPACES.md`: first write copies, ids resolve, the base is unchanged. Capability-gated; `tests/fabric/entities/test_workspace_copy_on_write.py` has the cases. |

Add one fabric-level smoke per implementation, in `tests/contracts/`: build a `KnowledgeFabric`
over it and run `canonical` put, get, find and list for the five record types (policy, evidence,
decision, trace, outcome), and `graph` add, query and traverse. This proves the protocol is
sufficient for the stores, not only that its methods behave.

**Done when.** The suite runs green for `mock` and `http` with every skip and xfail carrying a
reason, and a short section at the top of `kh_contract.py` shows how another repository runs it
against its own implementation.

## Part 3: choose the implementation by name

**Goal.** A deployment names its Knowledge Hub implementation. Unset, behaviour is exactly as
today.

**Steps.**

1. Add a registry in `jazzx_sdk/clients/` as a `NamedRegistry` subclass. It maps a name to a
   factory that receives the settings `ClientLayer` already holds (URL, bearer token, header
   provider, timeout, limits, bulk-download notify configs, mock data directory) and returns a
   `KnowledgeHubLike`.
2. Register two built-in names: `http` and `mock`. Each factory contains the construction code
   that is in `ClientLayer.knowledge_hub` today, moved, not rewritten.
3. Let other packages register a name through an entry-point group (`register_installed` on the
   registry). Name the group `jazzx_sdk.kh_backends`. Document the name reserved for the
   implementation that will run inside the Knowledge Hub, `in_process`; do not register it.
4. Add `KH_BACKENDS` handling to `jazzx_sdk/config/backend_names.py`. The recognized set is
   `auto` plus whatever the registry holds, so it cannot be a fixed tuple; follow the module's
   existing `check_backend` shape.
5. Add the setting `JAPES_KH_BACKEND`, default `auto`, read through `jazzx_sdk.config.envvars`.
   `auto` means today's rule: a URL selects `http`, no URL selects `mock`.
6. Change `ClientLayer.knowledge_hub` to resolve the name and call the registry.
   `_refuse_mock_when_strict` must still run on every path that ends in the mock, including when
   `mock` is named explicitly.
7. An unrecognized name: in a deployed strict posture, raise. Otherwise warn through
   `check_backend` and fall back to `auto`. The module docstring in `backend_names.py` explains
   why a silent fallback is dangerous for data backends; this is the place to be stricter.
8. Expose the resolved name: add `kh_backend` to `FabricConfig` (for `describe()`), and add a
   `backend` key to the dict `KnowledgeFabric.kh_status()` returns.
9. Add the variable to `docs/DEPLOYMENT_ENV.md` and `docs/SETTINGS_CONFIGURATION.md`.

**Tests.** Unset gives the same class as before for both the URL and no-URL cases. Each explicit
name gives its implementation. An unknown name raises in strict posture and falls back
otherwise. A factory registered in a test is selectable by name. The strict-posture mock refusal
still fires. Existing tests `tests/test_client_layer_strict_mock.py` and
`tests/test_kh_unavailable_strict.py` pass unchanged.

**Done when.** `ClientLayer.knowledge_hub` contains no construction logic of its own, and the
existing client-layer tests pass without edits.

## Part 4: time and count every call

**Goal.** Every call through the port is timed and counted the same way whichever
implementation is behind it, so implementations and call patterns can be compared.

**Design.**

- A wrapper class in `jazzx_sdk/clients/` that holds any `KnowledgeHubLike` and forwards to it,
  built with `__getattr__` like `StrictKnowledgeHubClient`. It wraps only the coroutine methods
  named in the protocol; every other attribute passes straight through (including `is_mock`,
  `base_url` and `_raw_client`, which tests reach for).
- `strict()` and `in_workspace()` on the wrapper return the wrapped view, itself wrapped, so
  timing survives taking a view.
- For each call it records: method name, backend name (from Part 3), duration, and an outcome of
  `ok`, `empty` (answered `None`, `[]` or `False`) or the exception class name. Exceptions are
  re-raised unchanged.
- Two outputs:
  - **OpenTelemetry**, using `opentelemetry.trace` and `opentelemetry.metrics` directly (the
    `clients` tier cannot import `jazzx_sdk.observability`). One span per call and one duration
    histogram, with the three attributes above. Check `jazzx_sdk/observability/` for existing
    attribute naming and match it.
  - **An in-process tally**, scoped by a context variable. A caller opens a collector as a
    context manager and reads back per-method counts and total time for everything that ran
    inside it. With no collector open, nothing is tallied. This is what lets a test assert "this
    fabric operation makes N calls".
- Apply the wrapper in one place: where Part 3's registry returns the implementation. Both
  `ClientLayer.knowledge_hub` and `ClientLayer.fabric` then go through it.
- Grep for code that would see through the wrapper wrongly (`isinstance(..., KnowledgeHubClient)`,
  `type(...).__name__`, `__class__` checks) and fix each to use the protocol or `is_mock`.

**Baseline test.** Add `tests/contracts/test_kh_call_baseline.py`. Using the mock and the
collector, record how many calls each of these makes today and assert that exact number, with a
comment that the number is the current behaviour, not a target:

- `fabric.canonical` put and get for one record of each of the five types.
- `fabric.canonical.find` and `list`.
- A first use of each of the 13 canonical stores (each looks up the collection separately).
- `fabric.graph.traverse` over a small graph, two hops, three subjects per hop.
- `fabric.graph.query` with a subject filter.

When the call patterns are fixed later, these numbers are what will be lowered.

**Done when.** The wrapper passes the whole Part 2 suite (run the suite a third time with the
wrapper around the mock), the baseline test passes, and a span and a histogram point are visible
in a test using the in-memory OpenTelemetry exporters.

## Parts 5 to 8: fewer and cheaper calls

Do these only after Parts 1 to 4 are merged. Each one must lower a number in
`tests/contracts/test_kh_call_baseline.py`; change the asserted number in the same commit and say
in the commit message what it was and what it is now. Each must keep the Part 2 contract suite
and the fabric smoke green for every implementation, and return the same results as before for
every caller.

None of these may depend on a Knowledge Hub change. Where the best fix needs a route or an index
the hub does not have, do what is possible in japes and record the rest in the report.

### Part 5: read a graph once per traversal

`KGStore.traverse` (`jazzx_sdk/fabric/graph/store.py`) calls `self.query` once per subject per
hop. Each `query` calls `read_triples`, and `KnowledgeHubClient.read_triples` pages through every
triple in the collection and filters `subject` and `predicate` on the client. So a traversal
reads the whole collection once per subject per hop.

- Read the collection's triples once per traversal and walk the hops in memory.
- Keep the result identical: same triples, same order, same `max_hops`, `predicate_filter` and
  visited-subject behaviour. Add a test that compares old and new output on a graph with a
  cycle, a fan-out and a predicate filter before removing the old path.
- A very large collection makes one full read expensive. Keep the existing per-subject path
  reachable behind a size threshold or an argument, and state the choice in the docstring.

### Part 6: one collection lookup per fabric

Each of the 13 stores built by `CanonicalObjectStore` (`fabric/canonical/store/`) keeps its own
`_collection_id` and calls `find_collection_by_name` on first use, and `find()` keeps another.
All of them look up the same collection, `jazzx-canonical-objects`.

- Resolve the collection once per `CanonicalObjectStore` and share it with the stores it builds.
- **Workspaces.** Inside a workspace the hub answers the same name with a different id after the
  first write (`docs/FABRIC_WORKSPACES.md`). The shared value must not be reused across workspace
  scopes or across a first write. If that cannot be made provably safe with the contract suite's
  workspace cases, share the lookup only outside a workspace and say so.
- `PolicyStore` is deliberately not a subclass of `_EntityStore`; give it the shared lookup
  without forcing it into that shape.

### Part 7: filter on the server where the hub can

- **Canonical `get`** (`_EntityStore.get`) queries by `name` and `entity_type` across every
  collection. Add the canonical collection to the filter. Check the workspace cases first: a
  record written before a workspace copy must still be found after it.
- **Canonical `list`** reads up to 500 rows and filters `pack_id` in Python. Where the
  implementation can filter on `pack_id` (through `filter_entities` on an indexed field), do it
  there; otherwise keep the current path. `CanonicalObjectStore.required_indexes()` already names
  the fields that need a hub index, so add `pack_id` there if it is missing.
- **Triples.** `read_triples` filters `subject` and `predicate` on the client. Use
  `filter_entities` for them when the implementation reports those fields as indexed, and fall
  back to today's path when it does not.
- The Knowledge Hub caps indexed entity fields at 5 globally and creates indexes asynchronously,
  as a provisioning step. Do not create indexes at query time. Detect, use if present, fall back
  if not, and list in the report which fields would need an index.

### Part 8: batch reads and writes at the seam

Callers that need several records issue one call each. The hub has no batch entity routes yet,
so this part adds the seam without changing the wire.

- Add helper functions beside the protocol for reading many entities by id and creating many
  entities. Each uses a native batch method when the implementation has one, and otherwise runs
  the single calls concurrently with a small bound.
- Add the two batch methods to the protocol as an optional port, separate from
  `KnowledgeHubLike`, so existing implementations still conform.
- Use the helpers in `CanonicalObjectStore.put_case_file`, which writes several records for one
  case, and anywhere else the baseline shows a loop of single calls.
- Concurrency changes ordering and error behaviour. Results come back in input order, and the
  first failure is raised after the in-flight calls settle; pin both in tests.

## Verifying the work

Run after each part, and all of it before finishing:

```bash
./scripts/run_tests.sh tests/test_kh_protocol.py tests/contracts tests/clients tests/fabric
```

```bash
./scripts/run_tests.sh tests/test_import_boundary.py tests/test_client_layer_strict_mock.py tests/test_kh_unavailable_strict.py tests/test_fabric_kh_parity.py
```

```bash
lint-imports
```

```bash
ruff check jazzx_sdk tests && black --check jazzx_sdk tests && mypy jazzx_sdk/clients
```

Then run the whole suite once:

```bash
./scripts/run_tests.sh
```

If a test outside the files you changed fails, find out whether it failed before your change
before touching it.

## Commits and version

- One commit per part, in order. Each leaves the suite green. Parts 1 to 4 can be reviewed and
  merged before Parts 5 to 8 start.
- Do not bump the version or edit release notes unless asked. If a public symbol changed shape
  (the protocol's signatures did), add a short entry to the upgrading notes in `docs/` describing
  it, following `docs/UPGRADING_2_8_0.md`. 2.8.0 is tagged, so the entry belongs in the
  note for the version this work ships in (2.8.1 or later).
- Do not open a pull request unless asked.

## Report back

When finished, report:

- Every place the mock and the HTTP client disagreed, and what you did about each.
- Every `xfail` and capability skip in the contract suite, with its reason.
- The call counts the baseline test recorded, and for Parts 5 to 8 the before and after numbers.
- Every improvement that is blocked on a Knowledge Hub route or index, and what it needs.
- Anything in this brief that turned out to be wrong about the code.
- Anything you left undone, and why.

## Decisions already made

These are settled for this work. Raise a concern in the report if one looks wrong; do not change
course without asking.

- The protocol stays a single module and a single top-level name.
- The contract suite ships inside the package, not only under `tests/`.
- Selection is by registry and entry point, so an implementation in another repository needs no
  change here.
- `auto` is the default and means today's behaviour.
- Timing is a wrapper around the port, not code inside each implementation.
