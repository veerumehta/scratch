## PR
#139 v2.8.0 (plato v0.4.0): closure vocabulary and pack ontology files; held proposals and review queue; rules, matches and impact analysis; typed clients and review pages; header-forwarding auth [OPEN] dev -> main, virendra-jazzx, +25384/-3469, 293 files

v2.8.0 (plato v0.4.0). Migrations 0045 to 0048: migrate before rollout. See docs/UPGRADING_2_8_0.md.

Knowledge Studio and K9

* Closure vocabulary; pack ontology files and upload route
* Held proposals; review queue (bulk accept, archive runs, apply to draft)
* Typed rules, matches and impact analysis
* Document kinds as pack data
* Vocabulary and knowledge pages

Assistant and Plato hosts

* Header-forwarding auth; auth now on every authoring router
* Python client: PlatoClientSync, PlatoError subclasses, typed results
* Proposal ids normalized (migration 0048 re-keys existing ones)

Juno

* Cost split on spans (mlflow.llm.cost); cache-write and Anthropic/Gemini token count fixes
* More secret shapes redacted in traces and logs

Temporal hosts

* A child workflow whose start failed now ends its step

General

* Breaking: scorer modules moved into jazzx_sdk.evaluation.scorers
* Fixes from the 2.7.9 review and two pre-push reviews

## Inline
### tests/observability/test_url_userinfo.py:45 (github-advanced-security[bot], 2026-11-30T01:47:16Z)
## CodeQL / Incomplete URL substring sanitization

The string [kh.example.com](1) may be at an arbitrary position in the sanitized URL.

[Show more details](https://github.com/JazzX-LLC/japes/security/code-scanning/55)

### tests/observability/test_url_userinfo.py:45 (github-advanced-security[bot], 2026-11-30T01:47:16Z)
## CodeQL / Incomplete URL substring sanitization

The string [kernel.example.com](1) may be at an arbitrary position in the sanitized URL.

[Show more details](https://github.com/JazzX-LLC/japes/security/code-scanning/56)

### tests/observability/test_url_userinfo.py:58 (github-advanced-security[bot], 2026-11-30T01:47:17Z)
## CodeQL / Incomplete URL substring sanitization

The string [kh.example.com](1) may be at an arbitrary position in the sanitized URL.

[Show more details](https://github.com/JazzX-LLC/japes/security/code-scanning/57)

### tests/observability/test_url_userinfo.py:58 (github-advanced-security[bot], 2026-11-30T01:47:17Z)
## CodeQL / Incomplete URL substring sanitization

The string [flipt.example.com](1) may be at an arbitrary position in the sanitized URL.

[Show more details](https://github.com/JazzX-LLC/japes/security/code-scanning/58)

### tests/observability/test_url_userinfo.py:70 (github-advanced-security[bot], 2026-11-30T01:47:17Z)
## CodeQL / Incomplete URL substring sanitization

The string [kernel.example.com](1) may be at an arbitrary position in the sanitized URL.

[Show more details](https://github.com/JazzX-LLC/japes/security/code-scanning/59)

### tests/observability/test_url_userinfo.py:70 (github-advanced-security[bot], 2026-11-30T01:47:18Z)
## CodeQL / Incomplete URL substring sanitization

The string [process.example.com](1) may be at an arbitrary position in the sanitized URL.

[Show more details](https://github.com/JazzX-LLC/japes/security/code-scanning/60)

### jazzx_sdk/pack/ontology_proposals.py:140 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
**High: an upload can make the server read any file it can read, and the 422 echoes a snippet of it.** This second read leaves `resolve_imports=True`, so an `owl:imports` the import map does not name falls through `_mapped_resolver` to `_default_resolver` (`ontology_io/read.py:93-105`). `_file_path` turns `file:///etc/x` into `/etc/x` (and `folder / "/etc/x"` is `/etc/x`), and `file://../x` walks out of the temp folder, as its docstring says. The file is parsed as RDF: a non-RDF file raises rdflib's `BadSyntax`, whose message carries ~60 characters around the error position, and line 144 wraps it in the `ValueError` the route serves as a 422 (`policy_extract_api.py`, the `file_ontology_files` handler). Reproduced locally with a Turtle upload importing `file:///tmp/x/secret.txt`: the answer was `main.ttl: the ontology does not read: BadSyntax: at line 1 of <>: Bad syntax (...) at ^ in: "b''^b'this is a secret line: TOKEN=[redacted]` (`reason()` redacts only secret-shaped pairs; the rest of the line is echoed). A file that is valid RDF (a materialized pack, another tenant's export on shared disk) is merged into the proposals with no error at all. Precondition is the author role, so this is an authenticated author, which under `PLATO_AUTH_MODE=headers` is anyone the front end forwards with that role.

The same rdflib (7.6.0) fetches a remote `@context` for `format=json-ld` (`rdflib.plugins.shared.jsonld.context._fetch_context`), so this route and `POST /authoring/ontology/read` (which sets `resolve_imports=False` but cannot switch that off) can be pointed at internal hosts. Not executed.

Suggested fix: pass `resolve=lambda iri: None` here so only the import map resolves; make `_default_resolver` refuse a `file:` candidate whose `resolve()` is not `is_relative_to(folder.resolve())` (the check `figure_merge.read_version_figures` already does); and either drop `json-ld` from the two routes or pre-parse the JSON and refuse a string-valued `@context`. Tests: an import of `file:///` outside the folder is a 422 that carries none of the file's text; a JSON-LD body with a URL context is refused. (#135 L-4 described the resolver when it was library-only.)

### tests/observability/test_url_userinfo.py:45 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
**Medium: this file is why the PR's CodeQL check is red.** Six new `py/incomplete-url-substring-sanitization` alerts (#55-#60), two each on lines 45, 58 and 70: CodeQL reads `"kh.example.com" in caplog.text` as a host-name sanitization check. The check run reports "6 new alerts including 6 high severity" and the PR's CodeQL status is `fail` while every other check passes. Either assert in a form CodeQL does not read as a URL check (parse the record and compare `urlparse(url).hostname == "kh.example.com"`, or count the host once with `caplog.text.count(...)`) or dismiss the six as test-only before merging, so main does not go in red.

### jazzx_sdk/fabric/graph/proposal_store_db.py:123 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
**Medium: a run's filing is all-or-nothing here, so a busy review queue can fail a run after its model spend.** `put_set` wraps the whole set in one `work(s)`: a single `_Changed` (a ruling committed on any row of the set since this attempt's read) restarts the entire set, and after five attempts `ProposalWriteConflict` is raised. A prose or vocabulary run files at its end (`propose_step`, `vocabulary_extract._RunStore.put_set`), so the exception marks the run failed after every model call was paid for, and on the review routes it is an unmapped `RuntimeError` (a 500). Each attempt is milliseconds, so five consecutive collisions need an active reviewer on the same pack, but a few-hundred-row rerun during a review session is the case the revision column was built for. Suggest retrying per row inside `put_set` (the folds are pure, as the module docstring says), and in any case mapping `ProposalWriteConflict` to a 409 on the routes and to `failure_reasons` on a run.

### jazzx_sdk/server/authoring/context.py:240 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
**Medium: on Plato this builds a new `LLMManager` per vocabulary run.** Plato's `create_authoring_router` calls `authoring_service` without `llm_for` (`plato/api/authoring.py:102`), so every `_vocabulary` context gets its own `_LazyLlm`, and the first call makes a fresh `LLMManager()`: new provider objects and httpx clients that nothing closes, a new `HealthMonitor` and a new `CostTracker` for each run, `document-kinds` read and ontology-files call. The run's spend reaches the run meter through `_MeteredLlm`, but not Plato's shared tracker, so the Cost page and `get_cost_by_token_type` never see vocabulary runs. Suggest Plato pass `llm_for=lambda: wiring.llm` (the manager the rest of the app uses) and, in the SDK, keep one `_LazyLlm` per `authoring_service` rather than per context.

### plato/api/authoring.py:102 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
Cross-reference for the `_LazyLlm` comment on `jazzx_sdk/server/authoring/context.py:240`: no `llm_for` is passed here, so each vocabulary run on Plato builds its own `LLMManager` and tracks its cost in a tracker nothing else reads. `llm_for=lambda: wiring.llm` (or whatever the app's shared manager is) is the one-line fix. Also noting, as a plus the guide does not mention: `pack_store_for` is now passed through, so a `catalog` run on Plato can classify against a published `pack:<id>` reference where before `pack_store_for` was `None`.

### docs/UPGRADING_2_8_0.md:161 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
**Medium: this entry under-states what `from_pack_ontology` now reads, so the "a pack that authors neither key is unchanged" sentence is not true.** Besides the field-level `description` and `tier`, `Vocabulary.from_pack_ontology` now reads `parent` and `tier` on every entity and on every `concept_graph` entry (`fabric/graph/vocabulary.py:347, 353`), a `properties:` map (`:354`), and `imports` and `annotations` (`:385-386`). A pack that already authored any of those keys (they were silently ignored through 2.7.9) gets a different `digest()` and `vocabulary_version`, new `parent` edges in its closure, and tier holds that start applying to its entities. The "pack ontology format" entry above presents these keys as new rather than as newly read. Same shape of gap as the 2.7.9 notes had (#135 M-B): please list each authored key whose presence now changes the digest, and who is affected.

### jazzx_sdk/fabric/graph/vocabulary.py:347 (AdityaPoddar2410, 2026-11-30T02:50:26Z)
Cross-reference for the guide comment on `docs/UPGRADING_2_8_0.md:161`: `parent` and `tier` are now read on entities (here), on `concept_graph` entries (line 353) and the new `properties:` map (line 354), and `imports`/`annotations` at the end of the method. A pack that authored any of these keys before 2.8.0 changes digest with no change to its file; the guide only says so for a field's `description`/`tier`.

## Reviews
## Conversation
### comment (github-actions[bot], 2026-11-30T01:42:24Z)
<!-- security-gate-v2 -->
## ✅ Security Gate v2: passed

**This PR adds no vulnerabilities. 11 high/critical alert(s) remain open, none past its fix deadline.**

<details><summary>Open, fix deadline coming up (11)</summary>

- [codeql #52](https://github.com/JazzX-LLC/japes/security/code-scanning/52) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #51](https://github.com/JazzX-LLC/japes/security/code-scanning/51) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #50](https://github.com/JazzX-LLC/japes/security/code-scanning/50) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #49](https://github.com/JazzX-LLC/japes/security/code-scanning/49) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #48](https://github.com/JazzX-LLC/japes/security/code-scanning/48) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #47](https://github.com/JazzX-LLC/japes/security/code-scanning/47) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #46](https://github.com/JazzX-LLC/japes/security/code-scanning/46) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #45](https://github.com/JazzX-LLC/japes/security/code-scanning/45) high: Incomplete URL substring sanitization, due 2026-12-15
- [codeql #29](https://github.com/JazzX-LLC/japes/security/code-scanning/29) high: Bad HTML filtering regexp, due 2026-12-15
- [codeql #27](https://github.com/JazzX-LLC/japes/security/code-scanning/27) high: Bad HTML filtering regexp, due 2026-12-15
- [codeql #26](https://github.com/JazzX-LLC/japes/security/code-scanning/26) high: Bad HTML filtering regexp, due 2026-12-15

</details>


<sub>Head 30e1a37 · gate main · mode enforce (default) · deadlines 7/30 days from 2026-11-15 · medium/low never block</sub>

