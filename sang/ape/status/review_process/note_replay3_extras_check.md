# Replay 3 extras check (2.7.8 range), against japes-v280-docs (4829be37)

| Slug | Class | Evidence |
|---|---|---|
| unaccounted-removal-blobstore-private | NOISE | Private attributes only; reviewer itself rated low, no caller outside tests. |
| sse-frame-splitlines-overbroad | REAL-OPEN | `jazzx_sdk/server/plumbing/sse.py:22` uses `data.splitlines()`; `policy_extract_api.py:914,918` sends `current.model_dump_json()` (pydantic emits U+2028/NEL raw), so a run field holding one yields a raw line break inside a JSON string and the client's `JSON.parse` fails. |
| gemini-thoughts-not-billed | REAL-OPEN | `jazzx_sdk/llm/providers/gemini.py:224-244` reads no `thoughts_token_count` (grep: none in `llm/`); any `LLMManager` Gemini 3.x call under-reports output tokens and cost. Sibling `agents/adapters/gemini_provider.py:147-156` counts them. |
| gemini-cached-input-unguided | NOISE | The number is now right (`gemini.py:226-244`, `fresh_input` plus `cached_tokens` priced via `compute_cost`); the guide's per-request pricing section (`UPGRADING_2_7_8_AND_2_7_9.md:46-49`) names cached terms. Only a missing explicit line; not a defect in code. |
| guideline-diff-valueerror-uncaught | REAL-OPEN | `pack/guidance/guidelines.py:~312` catches only `LookupError`; `guidelines_db.py:253-263` `read_text` (via `texts`, called from `diff` at :273) raises `ValueError` on a missing or altered blob; `release_report_between` (`pack/release_report.py:328`) does not catch it, so the Plato release-report route (`plato/api/packs.py:1825`) errors for a pack pinned to such a guideline version. `extract.py:106` already catches `(LookupError, ValueError)`. |
| set-switch-reads-unchanged | REAL-OPEN | `guidelines.py:~308` `if before.set_id != after.set_id or before.version == after.version: return {**named, "changed_sections": {}}`; a re-certification from `acra@G3` to `other@G1` (or another set at the same number) reports `changed_sections: {}` naming only the new set. |
| module-path-now-empty-package | NOISE | Deliberate and guided: `pack/lint/__init__.py` is docstring only (144 bytes, no re-exports), so `from jazzx_sdk.pack.lint import lint_pack` raises ImportError (verified), but `UPGRADING_2_7_8_AND_2_7_9.md:62-64,117` states no alias is left and the former contents are in `core` (`pack.lint.core`); same for `pack.catalog`. |
| relationship-target-compared-raw | REAL-OPEN | See below. |

## relationship-target-compared-raw detail

Path is no longer `categorize_step`'s own `satisfies` call: `prose_vocabulary.py:348-370` delegates to `VocabularyIndex.relationship(candidate.name, domains=[candidate.source], targets=[candidate.target])` (`fabric/graph/categorize.py:70-87`). Predicate and domain are compared through `normalize_name` (lines 72-76: index keys). The target is raw: line 82 `satisfies_any(t, known.targets)` goes to `fabric/graph/vocabulary.py:235-246` `satisfies`, which compares `kind` equal and `name` by exact `==` (plus a `_DERIVED_FROM` pair table). No normalization.

Verified by running: `satisfies(TypeRef(kind="concept", name="borrower"), TypeRef(kind="concept", name="Borrower"))` is False, and an empty `TypeRef()` (untyped) against a concept target is False.

So yes: a candidate whose predicate and source match but whose target differs from the declared target only in case (or punctuation/underscore/whitespace, since none is normalized) is filed `CONFLICTING` (field "target"), not matched, and never reaches `report.matched`. An omitted target (`TypeRef()` default, kind untyped) also conflicts, unlike concepts where commit 4829be37 made an omitted kind claim none. Trigger: `LLMConceptExtractor` returns `target: "borrower"` for a vocabulary relationship `has_borrower(Loan -> Borrower)`.
