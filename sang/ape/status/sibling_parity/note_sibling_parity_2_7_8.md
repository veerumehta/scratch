# Sibling parity pass for 2.7.8 (read-only)

Method: each sibling commit read with `git -C <repo> show`; the japes side read on `v278` (eed8a60b) by grep and file read. Nothing was edited, run against a provider or fetched. One behavior was measured by importing `jazzx_sdk.failures` with bytecode writing off. Sibling code is v1-shaped; the verdicts say what japes should absorb in its own shape. No sibling is named in SDK code or comments.

## Verdicts

| # | Lead | Verdict | Size | 2.7.8 |
|---|---|---|---|---|
| 1 | kernel 279d50de: redact credentials in tool output on spans | **Real gap** (partial machinery exists) | S | yes |
| 2 | kernel 0369a604: drop params the card rejects | Covered; two cosmetic differences | none | no |
| 3 | macer 6a419482, 0e51a36d, 4e041450: cost | **Real gap** (per-request tier) plus a small gap (cost breakdown on spans) | S | yes |
| 4a | eval-service b31b544: not-scored class in comparison | Covered | none | no |
| 4b | eval-service 12e4731: optimized prompt equals original | Covered; one partial | XS | optional |
| 4c | eval-service a3de019: SME approves a policy fix | Covered by the guidance lifecycle; one small gap (stale-base guard) | S | no, with the learning plans |
| 5 | assistant f17e231, bb67bd3; juno SKILL.md | Not SDK material; juno item stays as the verdicts note has it | none | no |
| 6 | other activity (14 days) | Nothing new worth a line beyond what is below | none | no |

## 1. Credentials in tool output on spans: real gap, S

**What the sibling did.** Tool output is redacted before it is put on a span: JSON output has sensitive keys redacted and is re-serialized, then every output has credential-shaped values replaced (JWTs, Google, `sk-`/`rk-`/`pk-` keys, GitHub tokens, Slack tokens, AWS access key ids, `Authorization`/`Set-Cookie`/`x-api-key` header lines, `Bearer`/`Basic`/`Token` followed by a credential-looking string). The tool result the agent sees is untouched. Messages recorded on spans get the same pass.

**japes today.** The tool span records `truncate_for_span(tool_output)` (`jazzx_sdk/observability/agent_hooks.py:240`) and the tool arguments as `inputs` (`agent_hooks.py:226`): neither is redacted. The scrubber exists (`redact_secrets`, `jazzx_sdk/failures.py:121`, exported from `jazzx_sdk/__init__.py:135`) and is used for tool error text (`failures.py` `tool_error_text`), `cost_tracker.py:199` and `llm/embeddings/errors.py:17`, but not for what a span records. So a tool that echoes a credential writes it to the trace store.

**Measured against `redact_secrets` on v278** (input, then output):

- `api_key=abc123def` became `api_key=[redacted]` (covered).
- `{"api_key": "abc123def"}` was **not** redacted: `_KEY_VALUE_RE` needs the key, optional space, then `:` or `=`, and the closing quote of a JSON key sits between them. Structured tool output is JSON, so this is the common shape.
- `sk-ant-api03-...`, `ghp_...`, `AKIA...`, `AIza...` (provider key shapes) were **not** redacted.
- `Set-Cookie: sid=abc` and `x-api-key: abcdef123456` header lines were **not** redacted (`authorization` is covered by the key list, `x-api-key` and cookies are not).

**Consumer-neutral shape.** (a) Extend `redact_secrets` with the quoted-key JSON form, a short fixed list of provider key shapes, and header lines for `x-api-key`, `cookie`, `set-cookie` (it says "add a pattern here deliberately if a new shape shows up", which is exactly this). (b) Add a span-side helper that redacts a tool's recorded input and output: for a dict or JSON text, redact string values deeply (so keys named in `SENSITIVE_KEY_NAMES` have their values replaced), then run `redact_secrets` on the text; apply it in `on_tool_start`/`on_tool_end` before `truncate_for_span`, and in the MLflow backend's `set_outputs`/`set_attributes` for a tool span only if a caller bypasses the hooks. Redact before truncating, so a credential cut at the limit is not left as a prefix.

**Placement (rule 7).** The patterns stay in `jazzx_sdk/failures.py` (the existing home, one scrubber); the span helper goes beside `truncate_for_span` in `jazzx_sdk/observability/agent_hooks.py`, no new module. Tests under `tests/observability/` for the hook and `tests/` next to the existing `redact_secrets` tests for the patterns.

**Risk.** Over-redaction changes trace text, and `redact_secrets` runs on every tool span (short strings, cost negligible). The `Bearer/Basic/Token + word` rule in the sibling over-matches prose ("Basic address validation" needed a special case there); japes' existing `_BEARER_RE` requires 8 or more token characters and has the same prose risk, so keep its shape. Retention policy still wins: a zero-retention tool is already replaced whole (`tools/retention.py`).

**2.7.8.** Yes: it is a data-handling fix, small, and the machinery exists. Pick 1.

## 2. Model-card rejected params: covered

`strip_unsupported_params` (`jazzx_sdk/llm/model_cards.py:259`) drops any key listed in the card's `unsupported_request_params`, and the OpenAI, Anthropic, gateway and agents Anthropic providers call it before the request (`providers/openai.py:290,450`, `providers/anthropic.py:128,262`, `providers/anthropic_gateway.py:102`, `agents/anthropic_provider.py:276`). Uncarded reasoning-tier ids get a fixed fallback set (`model_cards.py:211`).

Two differences, neither a gap to chase:

- The sibling drops `reasoning_effort`, `text_verbosity` and `reasoning_mode` when the card says the feature is unsupported or the level is not allowed. japes drops only the keys a card lists as rejected, and checks the effort value **advisorily** (`unsupported_reasoning_effort`, `model_cards.py:243`: warn and send, "the API is the authority, and this card may be stale"). That is a deliberate choice (tolerant first); a stale card must not silently remove a parameter a newer model accepts. Keep it.
- The Gemini provider does not call `strip_unsupported_params`. Nothing is carded as rejected for Gemini today, so there is nothing to strip; revisit if a Gemini card gains `unsupported_request_params`.

## 3. Cost: per-request tier is a real gap; breakdown on spans is a small gap

**Covered.** Long-context tiers by prompt size (`llm/cost.py:458`, `ModelPricing.for_prompt_size`, cache reads and writes counted toward the threshold), one-hour cache writes, rates in force by date, and **unrounded** run cost: the run root records `cost_usd` unrounded with a comment saying so (`observability/agent_hooks.py:125-129`). Model names are not normalized into dots (`llm/model_identity.py` owns identity).

**Real gap: tier priced on the summed run, not per request.** The agent hooks add every LLM call's usage into one counter per model (`agent_hooks.py:208-214`, `self._by_model`) and price the totals at the end (`llm/cost.py:497`, `cost_by_model` calls `compute_cost_from_metrics`, which calls `for_prompt_size(input + cached + cache_writes)` once on the **sum**). A run of ten calls with 50k-token prompts is therefore priced as one 500k-token prompt and lands in the long-context tier, overstating cost for every model that has a tier. The sibling's fix prices each call on its own and sums the costs. `cost_tracker.py` records cost per call already (`cost_usd` per record), so the loop path is right; the agent-hooks path is where the sum is priced.

**Small gap: per-span cost breakdown.** The sibling sets the MLflow `mlflow.llm.cost` attribute (`input_cost`, `output_cost`, `total_cost`) on the root so MLflow's trace view sums it, and `cost_usd` on each LLM span but not the cost attribute there (MLflow would count it twice). japes has `compute_cost` returning only a total (`llm/cost.py:426`) and LLM spans carry usage only (`agent_hooks.py:219-221`); the cost breakdown dict exists in `cost_tracker.py:440-454` but is not on spans.

**Consumer-neutral shape.** Add `compute_cost_breakdown` (input, output, total; `compute_cost` becomes its total) in `llm/cost.py`; in `on_llm_end` price the call with it, add `cost_usd` to the LLM span and accumulate the breakdown; at the root set `cost_usd` (unrounded) and the breakdown attribute from the accumulated per-call sums instead of `cost_by_model` on totals. Keep `cost_by_model` for the callers that only have totals and say so in its docstring.

**Placement.** `jazzx_sdk/llm/cost.py` and `jazzx_sdk/observability/agent_hooks.py`; no new file. Tests in the existing cost and agent-hooks test areas, including one that fails on the old code: many calls each under the threshold whose sum is over it.

**Risk.** Reported cost drops for tiered models on multi-call runs (it was overstated), so a pass bar or a budget that was tuned against the old numbers moves. The change log must say so. `RunTrace` consumers that read `cost_usd` keep the same key.

**2.7.8.** Yes for the per-request tier (a correctness fix), S. The breakdown attribute can ride along (XS) or wait. Pick 2.

## 4. eval-service

**4a. Not-scored as its own class: covered.** japes' experiment comparison already counts cases with no score or a scorer that did not apply apart as `unscored` (`evaluation/experiment_comparison.py:8,34,86`), `_score` returns None for a skipped run (`:118`), and `match_rate` divides only over scored pairs (`:107-110`). The sibling's extra step is leaving not-scored pairs out of **both** pass rates in paired mode and reporting per-side counts; japes has per-side skipped counts (`:64-65`). Worth a look only if a scorer *error* (as opposed to skipped) can leave a run with a stored partial score: no evidence in the code that it can, so no action.

**4b. Optimized prompt equals the original: covered, one partial.** The MLflow optimizer backend keeps the seed when the best prompt is the seed or scores no better (`evaluation/backends/mlflow/prompt_optimizers.py:106-125`), and the built-in hill-climb only accepts a candidate whose score is higher than the best (`evaluation/optimization.py:317-330`) and reports `no_improvement` otherwise. Partial: the built-in loop does not skip a proposal whose text equals the seed (or another candidate) apart from whitespace, so a re-score of the seed can win on scorer noise and be reported as an improvement. XS: compare a normalized form (collapse whitespace) before evaluating a proposal. Optional for 2.7.8.

**4c. SME approves a policy fix: covered by the guidance lifecycle; one small gap.** The sibling's flow is orchestration through another service's HTTP API (a project per run, import, review, publish, then a guarded write). japes has this natively: the governed guidance lifecycle with approval steps, forums and change classes (`fabric/guidance/lifecycle.py`, `change_class.py`, `governance.py`), so no new SDK surface. The one idea worth carrying is the **stale-base guard**: the sibling applies the published text only if the live text is unchanged since the candidate was made ("based_on"), otherwise it is a conflict. japes' `supersede` (`lifecycle.py:308-325`) links a new asset to `old_id` and deactivates the old one without checking that `old_id` is still the deployed version. S, and it belongs with the learning-loop plans, not 2.7.8.

## 5. assistant and juno

**f17e231 (harden UAF validation and concurrent team writes)** is service code: a tenant hierarchy closure table serialized with a Postgres advisory lock, READ COMMITTED with retry on SQLSTATE 40001/40P01, and validation that a skill's referenced Kernel agent, Kernel tool and Flowable process exist before it is stored. None of it maps to an SDK module. Two small observations, neither urgent: (a) japes has an advisory-lock helper (`fabric/db/locking.py`) but no generic retry on serialization failure or deadlock (grep for 40001/40P01 finds nothing); a service that needs it writes it, and the SDK need is not shown. (b) `DbAgentDefinitionStore.put` is read-then-merge-then-commit with the revision bumped from the row it read (`agents/definition_store_db.py:73-83`): two concurrent writers of one definition can both write revision n+1 and the second silently wins. That is the same shape of race the assistant fix closes for teams; an optimistic check (`WHERE revision = n`, refuse on mismatch) would close it. XS to S, no consumer has reported it, so classify and defer. **bb67bd3** is an OpenAPI file edit only; nothing to absorb.

**SKILL.md packages (juno ten-comments item 10):** unchanged from the verdicts note: not 2.7.8; a design note comparing the package format with `skills/<name>` first.

## 6. Other activity in the last 14 days

Checked and covered, nothing to do:

- macer 4cb9c045: only `response.incomplete` is a truncation, `response.failed` is not. japes' marker list is `` `response.incomplete` `` and `finish_reason='length'` (`agents/models.py:77`).
- macer 55c3fae1: path containment through resolved `is_relative_to`. The agent directory tools resolve and check `root in candidate.parents` (`tools/agent/dir_tools.py:153-155`) and the rule trial uses a separator-anchored prefix (`pack/rule_trial.py:100`); no bare `startswith(str(path))` remains in `jazzx_sdk` or `plato`.
- macer 481eb889: a run reads agents and prompts from the catalog lock it started on. japes pins a pack version per run (`plato/api/runs.py:240-287`, `pinned_version`); the catalog service itself is a macer concern.

Not pursued (service-specific or outside the SDK): juno copilot cards and role-change work, kernel cache-segment and workspace-discard fixes, knowledge_hub tenant-column migrations and queue creation, macer document locator and python_repl changes, jaci (never from a japes session).

## Top three for 2.7.8

1. **Credentials on tool spans** (lead 1): extend `redact_secrets` (quoted JSON keys, provider key shapes, `x-api-key`/cookie lines) and apply it to tool input and output before they are put on a span. **S.** Measured gap, data-handling risk, machinery exists.
2. **Price each LLM call on its own prompt size** (lead 3): `compute_cost_breakdown`, per-call pricing in `on_llm_end`, unrounded root cost and breakdown attribute. **S.** A correctness fix: multi-call runs on tiered models are overstated today.
3. **Skip a proposal equal to the seed in the built-in prompt optimizer** (lead 4b): normalized compare before evaluating. **XS.** Closes a noise-wins path; take it only if there is room. The stale-base guard on `supersede` (4c, S) and the optimistic revision check on `DbAgentDefinitionStore.put` (5, XS-S) go to the learning-loop and stores backlog.
