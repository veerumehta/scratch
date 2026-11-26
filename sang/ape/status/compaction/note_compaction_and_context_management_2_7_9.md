# Compaction and context management (analysis for 2.7.9; read-only, v278)

Method: japes read on v278 (`agents/interactive/memory.py`, `binding.py`, `responses_compaction.py`, `spec.py`, `run_kit.py`, `agents/models.py`, `llm/cost_tracker.py`) and the installed openai-agents 0.24.0 source (read-only); macer read by `git` and file reads; the field survey and the headroom library facts come from public pages read by sub-passes (vendor docs, the library's GitHub and PyPI, one arXiv paper). Web-sourced facts carry the survey's own "unverified" marks where it set them, and exact beta names and fields should be re-checked before anyone codes against them. Nothing was run, no provider was called, nothing was built.

## Verdicts

- **Part A (headroom in macer):** a small use, not a platform. The SDK can offer the equivalent in its own shape without the dependency; an optional extra only if ML or code-aware compression is wanted later.
- **Part B (compaction in the SDK):** the SDK already covers more than its consumers use. The real gaps are (1) an explicit, callable compaction for a japes-bound session, (2) a mask policy that keeps the newest exchange intact so the SDK's auto compaction can still match it (the most likely cause of the masked-history skip), (3) a recall handle wired into runs (the store, a head-and-tail compressor and `read_reference` exist in `tools/agent/tool_compression.py` but no run path used them; elision stubs already name the handle), and (4) Anthropic-native context editing. Nothing here is 2.7.8.

## Part A. What headroom does for macer

**Use (macer, read by git).** `headroom-ai>=0.35.0` is declared at `pyproject.toml:44` with a CVE tag that only marks a floor (the security-fix commits); I could not map the CVE to a public record. It came in with 45ac6142 (Nimar Arora) and 60a564ce (adityapoddar-jazzx). It is used narrowly: only the in-process search compressor from the Rust core, in one module (`src/macer/compression/headroom_store.py`), at one call site: the output of the document-search tool (`tools/documents.py:603`). The reader tool for documents is not compressed. A run-scoped store keeps `{id: original text}` for the life of one agent run, with no eviction; the compressed output ends with a footer telling the model to call a `read_reference("<id>")` tool for the full result, and any failure returns the raw output (never lossy without a recall path). Determinism-sensitive agents (extraction, planner, skip reasons) opt out. Config: a per-file match cap (raised 5 to 10 in a13f7d26), a total cap, a file cap, a minimum size.

**What macer does itself.** Session trimming in `src/macer/input_filter.py` drops the oldest whole reasoning groups when the input exceeds a limit; a366f4f6 (Harish Rangavajhula) makes it trim back only after growing past the limit by a slack (250 KB default) because each trim re-bills the session as uncached input. Per-run prompt cache keys (`utils/cache_key.py`). Limits after a13f7d26: session 1500 KB, document read cap 100 KB (was 10 KB). Trimming is lossy with no recall handle.

**Saves and risks.** The intended saving is fewer tokens re-sent each turn while a large grep output sits in the session. No measurement is recorded: only a worked example (78 matches to 10) and vendor caching claims; the tests check behavior, not savings. Risks: omission (the model must call the recall tool), an extra tool hop, unbounded store growth, an opt-out needed for classifiers. The output is deterministic per call in macer's tests, so it should not hurt cache stability, but no cache test exists.

**The library (public pages).** `headroom-ai`: a context-compression layer (JSON crusher, code compressor, an optional ML text model, a local cache with a retrieve tool); Apache-2.0; Python 3.11 and up; wheels around 16 MB; pre-1.0 with a release about every two weeks; essentially one maintainer; two public advisories (an MCP server file read and a cross-site WebSocket hijack), neither touching an in-process use of one compressor. Its documentation claims small benchmark deltas and does not state lossless or deterministic guarantees. Macer also noted a dependency conflict (it pulls a router package that pinned an HTTP client range against japes') handled by an override.

**Verdict.** macer's real use is a grep-line folder plus a recall store: about 100 lines, deterministic, no Rust wheel, no fast-moving single-maintainer dependency, no CVE-driven floor. The SDK shape is mostly there: `tool_compression.py` has the compressor interface, a head-and-tail `PreviewCompressor`, a content-hash run store and `read_reference`; what it lacked was a bound on the store, a registered recall tool and a run-path switch. Duplicate folding and structured JSON elision are not built (measured on synthetic data only, see the reducer plan). A headroom adapter behind that interface is an optional extra if prose or code compression is ever wanted; its differentiators are not what macer uses. Measure before choosing (see the measurement plan).

## Part B. What the SDK has today

| Piece | Where | What it does |
|---|---|---|
| `CompactionPolicy` | `agents/interactive/spec.py:71` | per-agent policy: strategy name, trigger, `max_messages`, `keep_recent`, `max_chars`, summarizer model, `token_threshold`, mid-flow guard |
| Strategies | `agents/interactive/memory.py` | `summarize`, `drop`, `byte_budget`, `segment_tail`, `reasoning_group_evict`, registered by name (`register_compaction_strategy`, `memory.py:253`); `responses` is handled at the binding |
| `CompactingConversationStore` | `memory.py:313` | runs the strategy after every append (turn end) and supersedes the working view; the raw archive survives (`load_raw`); logs before and after sizes |
| Observation masking | `memory.py:389-479` | `OutputMaskPolicy` replaces tool outputs over 500 characters with a placeholder naming the tool and size (an error keeps a short reason); `MaskingConversationStore` applies it on `load` only |
| Responses compaction | `responses_compaction.py`, `binding.py:121` | wraps the store-backed session in the SDK's compaction session in input mode, with a token trigger sized from the model card's real context window (`resolve_compaction_threshold`), a mid-flow `context_management` guard where the installed SDK supports it, and a context-window-error retry (`run_with_context_window_fallback`) |
| Session as store view | `binding.py:66` | `get_items` serves the working view, `clear_session` is a soft clear, so the archive is never lost |
| Run-time trim | `agents/run_kit.py:425-523` | `elide_tool_outputs` then `evict_reasoning_groups` as an input filter; stateless |
| Read caps | `tools/agent/dir_tools.py`, `agents/adjudication/evidence_scope.py` | a hard read cap that errors rather than truncating, and mounts |
| Cache plumbing | `agents/models.py:534`, `llm/gateway/anthropic_chat.py:59`, `agents/anthropic_native.py:43` | a deterministic `prompt_cache_key`; `cache_control` on the system prompt and the last content block |
| Accounting | `llm/cost_tracker.py` (cached and cache-write token buckets), per-call tier pricing | cached tokens are priced and visible; context windows live on the model card |

Not in the SDK: Anthropic context editing (tool-result and thinking clearing), Anthropic server compaction, the Anthropic memory tool, OpenAI's explicit compaction trigger, a run-path switch for tool-output compression (the store, compressor and `read_reference` function exist), any explicit compact call.

## The two questions from the Juno note (verified on v278)

**Can compaction be explicit and callable at turn end?** For a japes-bound session, yes, and it is nearly there. The store strategy already runs at every append, which is the end of every turn, so "explicit" means exposing the same step: a `compact(session_id)` on `CompactingConversationStore` (load, run the strategy, supersede) and one pass-through on the agent. For the `responses` strategy the SDK's compaction session reads the store and can be asked to compact once (`run_compaction(force=True)` with the trigger turned off); because the japes session is a view over the store and `clear_session` is soft, a manual compaction cannot destroy the archive. Cost S. For a **host-injected session** (`session_factory`, `agent.py:1602`) japes does not own the object, so compaction is the host's call on its own session; the narrow answer does not help that case and the host's repro should say which it is.

**Does a masked history break compaction on 0.23 and later?** Mechanism found in the installed 0.24.0 source (`agents/memory/openai_responses_compaction_session.py`, lines 340-392): automatic compaction digests the stored items and matches them in order against the items of the latest model exchange; if the stored items cannot be matched it logs "Skipped automatic compaction because complete stored history could not be matched to the latest model exchange" and keeps the history. In japes `MaskingConversationStore.load` masks every tool output over 500 characters, including the outputs the model has just produced in this turn. The model saw the raw outputs, but the session's `get_items` now returns the masked ones, so the newest exchange does not match and compaction is skipped. That fits Juno's observation (compaction skipped, error detail dropped). This is an inference from reading the source; no test in japes puts masked history through the compaction path, and 0.22's matching was not readable here (0.22 is the floor, 0.24 the lock). Fix shape: a mask policy that leaves the newest exchange (everything after the last user message) untouched, so only history the model has already moved past is masked; masking stays a pure function of the stored items. The field survey's reading agrees (filter in the input callback, not the stored session, or keep the stored items matching the last exchange), and notes 0.24.0 changed automatic compaction to wait for pending approvals, and that a stateless store needs complete coverage.

## What the field does (late 2026, from vendor docs)

- **OpenAI:** server compaction through `context_management` with `compact_threshold` (an opaque encrypted item is emitted into the stream; chain by appending items, or by `previous_response_id` without pruning), an explicit `compaction_trigger` input item, and a standalone `/responses/compact` for stateless use. Pitfalls: dropping `configuration_update` items loses reasoning effort and text format; pruning under `previous_response_id` breaks the chain; request-level tools must be re-supplied. In the Agents SDK the compaction session blocks the turn's stream until it finishes, and its modes are auto, input and previous-response.
- **Anthropic:** server compaction (two beta forms: on demand, or at an input-token threshold with an instruction override and a pause so recent turns can be re-inserted); context editing (`clear_tool_uses` with trigger, keep, `clear_at_least`, `exclude_tools`; `clear_thinking`), applied per request while the client history stays intact; the memory tool (client-side files under a memory directory, with a warning as the window nears the threshold); prompt caching with up to four breakpoints. Tool-result clearing breaks the cache prefix at the point it clears, so `clear_at_least` is what makes the rewrite worth it; compaction resets the prefix once and the summary block can then be cached. Thinking before a compaction is not carried forward.
- **Vendor-neutral:** observation masking was found to match or slightly beat LLM summarization at about half the cost on a coding-agent benchmark (arXiv 2508.21433), with a hybrid a little better still; masking is deterministic, and stays cache-friendly if done in batches at fixed points. Rolling summaries are lossy and cost a call. Scratchpad files and truncation with a recall handle are recoverable and append-only. Prompt-compression libraries are lossy or reversible depending on the tool and non-reproducible across model versions. Gemini caches implicitly on newer models.

## Capability matrix

| Strategy | SDK support | Consumer need | Cache effect | Lossy |
|---|---|---|---|---|
| Rolling summary (`summarize`) | yes | assistant, chat | prefix reset at each rewrite | yes, archive kept |
| Sliding window, pinning (`drop`, `segment_tail`, `byte_budget`) | yes, no pinning | batch | stable between trims; reset on trim | yes, archive kept |
| Observation masking | yes (`OutputMaskPolicy`), view only | Juno, jaci long runs | stable if deterministic and applied to history only | recoverable from the archive, but the model has no handle |
| Tool-output elision at run time | yes (`run_kit`), stateless | macer-like loops, jaci | shifts the prefix every call near the budget | yes, no handle |
| Cache-stable trim (slack, remembered drops) | no | long loops | the point of it | yes |
| Truncation with recall handle | yes (`PreviewCompressor`, `read_reference`); opt-in in `run_agent` | macer-like, jaci | stable, append-only | no (recoverable) |
| Responses compaction | yes, store-bound | OpenAI-model chat | resets at compaction | yes, opaque |
| Explicit compact at turn end | partly (the append hook) | Juno | n/a | per strategy |
| Anthropic server compaction | no | Claude chat | resets once, summary cacheable | yes |
| Anthropic context editing | no | Claude long loops, jaci | breaks prefix at the clearing point | yes, per request, history intact |
| Anthropic memory tool, scratchpad notes | no | long document runs | stable | no |
| Retrieval-backed memory | no (knowledge hub exists, not wired as memory) | assistant | stable | no |

## Gaps, ranked (consumer-neutral shapes)

1. **Mask policy that leaves the newest exchange intact** (S). `OutputMaskPolicy(keep_after_last_user=True)` as the default, so the SDK's automatic compaction can match the last exchange; test it through a real compaction session on the locked 0.24 and the floor 0.22. Fixes the masked-history skip. Highest value, smallest change.
2. **Explicit `compact(session_id)`** (S): on `CompactingConversationStore` and a pass-through `InteractiveAgent.compact`, returning the before and after sizes the append hook already logs; for the `responses` strategy, a one-shot forced compaction over the bound session. Placement beside the store.
3. **Recall handle wired into runs** (S). The store, `PreviewCompressor` and `read_reference` exist; the store gets a bound, `read_reference` becomes an agent tool with a capped range, and `run_agent` gets an opt-in switch. Elision placeholders already name the handle. Covers Part A's equivalent.
4. **Cache-stable run-time trim** (S): remembered drops and a slack setting in `InputFilter` (the idea noted in the lens review).
5. **Anthropic context editing and server compaction as a policy** (M): a `CompactionPolicy` strategy that sets the beta fields on the native Anthropic path (tool-result clearing with `exclude_tools` and `clear_at_least`; compaction with instructions), logs `applied_edits` and the extra sampling step's usage, and keeps thinking-block rules in one place. Beta, so opt-in.
6. **Pinning** in the window strategies (S): items a policy marks as never dropped (the system context, a task statement).
7. **Notes or memory tool** (M, later): a bounded notes store with a tool, for long document runs; design with the knowledge hub question first.
8. **OpenAI explicit compaction trigger** (XS to S, later): an input item option on the Responses path for turn-end compaction without blocking the stream.

## Placement (rule 7)

`memory.py` and `responses_compaction.py` sit in `agents/interactive`, which the brief counts at about 35 modules, past the point where a cluster of related files gets a subpackage. New code should not add to that pile: put it in a new subpackage `jazzx_sdk/agents/interactive/context/` (reducer interface, run store, recall tool, mask policies, the Anthropic edits policy), with the existing `memory.py` and `responses_compaction.py` moving into it in the phase-2 folder work, which is `sonnet-runtime`'s. Gap 1 and 2 edit `memory.py` in place until that move. Gap 4 stays in `agents/run_kit.py`. Reducer interface and recall tool names stay neutral (a reducer, a run store, a recall tool); no sibling or customer name appears in any of them.

## 2.7.9: take and leave

- **Take:** 1 (mask keeps the newest exchange, with the test through the compaction session), 2 (explicit compact), 4 (cache-stable trim). All S, additive, no new dependency.
- **Take after a measurement:** 3 (wiring the existing recall handle; the extra reducer stays deferred) and 5 (Anthropic context editing), because the savings are unmeasured everywhere we looked.
- **Leave:** a headroom dependency (an adapter later if wanted), pinning, notes tool, retrieval memory, the OpenAI trigger option. Do not build a host-injected-session compaction: it is the host's object.

## Measurement plan (offline, no spend)

1. Collect recorded transcripts from existing traces (the span store already holds tool outputs and `cached_tokens` per call; tool outputs are scrubbed of credentials first).
2. Replay each transcript through each candidate policy offline: masking with and without the newest exchange kept, the reducer with caps, the cache-stable trim, drop and byte-budget.
3. Measure per policy: input tokens per call, the share of the prefix unchanged from the previous call (the cache-stability proxy; compute it by comparing consecutive rendered inputs), items dropped, and recoverability (can a dropped item be fetched). Report with the model card's cached and uncached rates to turn the prefix share into a cost estimate. Quality is the part an offline replay cannot show; a quality check needs a live run, which waits for the user's typed spend figure.
4. For the masked-history question, an offline test with a stub client: run a store-bound session through the SDK compaction session with masking on and off and assert whether compaction ran, on 0.24 and 0.22.

## Credit

Ideas here are re-expressed in the SDK's own shape. If code is ever carried: the existing masking policy is already credited in `memory.py` to its original author; the trim stability idea is Harish Rangavajhula's (a366f4f6) and the recall-store idea Nimar Arora's (45ac6142); take their names from `git log` at the time.
