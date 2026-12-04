# Lens pass over the 2.7.9 range (opus-xrepo, 2026-11-27)

Range: `d330acc2` (2.7.8 on main) to `26227fb7` (2.7.9 on origin/plato); 206 files, +9,734 / -505. Read-only; no provider calls. Script: an AST diff of public names and signatures (`jazzx_sdk`, `jazzx_plato_client`), a diff of the committed OpenAPI spec, a check of every provider default against its model card, and a read of each 2.7.9 changelog entry against `docs/UPGRADING_2_7_8_AND_2_7_9.md`.

## Public surface
- No module removed or renamed. No public name removed (the three names `ground_kinds` seems to lose, `PAGE_DIGITS`, `PAGE_MARKER`, `split_pages`, are re-exported from `tools/documents/page_markers.py`). One public constant removed: `prose_extractor.VOCABULARY_PROMPT_CHARS` (new in 2.7.8, used only by its own test); `render_vocabulary`'s default `max_chars` changed from that 20,000 cap to `None`.
- 17 signature changes, all additive (new keyword with a default) or a relaxed one (`structured_call` gains `**kwargs`). Not additive in effect: `render_vocabulary` as above; `ingest_step` gains an optional `extractor`.
- Wire: 0 routes removed, 2 added; no parameter removed; no new required parameter; no response field or schema removed; no newly required field.

## Defaults and refusals (behavior inventory)
In the guide: paging tokens kept in traces, settle wait as a setting, Temporal `status()` cheaper, scorer move announced.
**Not in the guide** (each is a changed default or refusal a host can see):
1. `OutputMaskPolicy(keep_after_last_user=True)` is now the default: the newest exchange is no longer masked. A host that relied on the old masking sets it False.
2. `InputFilter` trims `slack_fraction` (0.1) of the budget below the limit and remembers trims (cap 20,000): the trimmed prefix differs from 2.7.8's and the input is smaller after a trim.
3. `WorkspaceKnowledgeHubClient` raises `ValueError` at construction for a non-UUID workspace id. No sibling in `/Users/sangit/src` calls it (the grep hits were unrelated names), so exposure is nil today.
4. `render_vocabulary` has no 20,000-character cap unless the caller passes one (a long vocabulary now fills the prompt).
5. The MLflow artifact upload retries transient failures with jitter and gives up at once on others (worded from the code; 2.7.8's exact behavior was not compared).
6. `Relationship` gains `extra_domains` and `extra_targets` (a row with several domains or ranges); single-valued rows serialize as before.

## Defaults are reviewed
34 of 50 model cards have empty `reviewed_by` and `reviewed_on`, including two of the three provider defaults: OpenAI `flex_gpt-6-luna` (card `gpt-6-luna`) and Anthropic `claude-sonnet-5.5`. Only the Gemini default is signed. Same class as Aditya's Gemini finding, which was fixed for Gemini only. Signing is the owner's act (the sign script, from a verbatim read of the vendor page).

## Rule widening
The credential-token rule now has a test for both directions (`test_paging_and_continuation_tokens_survive_every_scrub_and_credential_tokens_do_not`, plus the `access_token` and `x-api-key` cases). Nothing else widened.

## Host contracts
The stopped-turn wait defaults to 5 s, equal to jazzx-assistant's 5 s drain window. The setting exists, but the default still sits inside that host's grace window until jazzx-assistant sets `JAPES_RUN_SETTLE_SECONDS` below 5. Aditya's finding is closed only when the host sets it.

## Result
No public-surface or wire break. Three things to act on before the dev-to-main PR: the six behavior changes above need an upgrade-guide line (items 1, 2, 4 matter most); the two unsigned provider defaults; and the settle default against jazzx-assistant's window.
