# Plan: LLM PDF reading, cost-aware engine choice, read agreement and an optional page merge (2.8.2, sonnet-docs, 2026-12-01)

Status: plan only; decisions D1 to D6 are made, D7 and D8 are open (section 7). No code, no provider call, no spend, nothing pushed. Targets v282 (v281 is closed to new scope). Everything
about the code below was read on `v281` (`4a15ed45`); everything about the study is the study's own number, untrusted.

Sources: the page-merge study (a Notion series copied into an artifact, 15 parts, fetched 2026-12-01; one to three runs per arm
on two loans, one 424-page and one 549-page set, plus a 712-page file for the merge parts; DocIntel 1-up is the reference but is
not ground truth: in 2 of 9 image-checked samples it was wrong), and `status/release_2_8_2/note_v282_scope_candidates.md`
("Document processing").

## 0. What reading the code changed in the ask

1. **The page-level seam already exists, and it is not `DocumentIntelligenceProvider`.** `tools/documents/pages/readers.py` defines
   `PageReader.read(path, pages) -> list[PageRead]` with two engines behind it: `VisionReader` (a vision model, one rasterized page
   image per call, cost charged to a `VisionBudget`, page cache) and `DocIntelReader` (one single-page PDF per page through a
   provider). `read_with_fallback(primary, fallback, ...)` already re-reads, with the other engine, each page the primary failed or
   left empty, and records what it replaced (`PageRead.fallback_from`). `EngineConfig` (`pages/engine.py`) already carries a
   `default`, a `by_class` map and a `fallback`; `auto` means DocIntel where credentials exist, else vision. `meter_engines`
   (`pipelines/document/reconcile.py`) already reports pages, fallback pages and cost per engine. So item 1 is not a new provider
   with a new fallback: it is a new **input mode of the vision reader** (the original PDF page, not a picture of it), and the
   per-page fallback is the existing one.
2. **`DocumentIntelligenceProvider` is the whole-file seam** (`convert(file_path) -> str`, synchronous, used by `convert_document`
   for scanned PDFs and images, tallied by `billing_model`). An LLM engine can be offered behind it for callers that use
   `convert_document` directly, but that path has no per-page fallback and no cost meter beyond the DocIntel page tally. The plan
   keeps the LLM engine on `PageReader` and adds, at most, a thin provider adapter (section 1.4).
3. **`fallback_sources.py` is not a per-page fallback.** It is a registry of online sources for the canonical digital copy of a
   known document type (a filing), keyed by type slug. What it offers as a model is its shape (an ABC plus a registry keyed by a
   slug, packs register more at bring-up), which fits engine choice by document kind (section 2); the page-level fallback is
   `read_with_fallback`.
4. **The inline-PDF route needs a new content part.** `llm/content.py` has `ImagePart` only; `to_openai_block` maps text and image to
   Responses blocks and leaves everything else as given. There is no file or PDF part, no card flag for PDF input
   (`ModelCard.supports_vision` exists, nothing for PDFs), and the Chat Completions converter (`to_openai_chat_block`) has no file
   block. That is the real new work in item 1.
5. **A correction to the brief.** The 6 to 8 refused or failed pages per loan were measured on the **page-image** route (part 10:
   6 `content_filter` refusals and 2 API connection errors of 549; part 9: one page refused in 3 of 3 attempts, 29 of 30 read). The
   **original-PDF inline** route (part 14, route B) transcribed all 549 pages with no refusal, in one run. The fallback is still
   needed (a model can refuse any page, and one run proves nothing), but it should be sized as insurance, not as a measured 1.5
   percent loss on the PDF route.
6. **`pypdf` is not a dependency.** The study merged with `pypdf`; this repo declares `pymupdf` (the `documents` extra, already
   used by `rasterize.py`, `assess.py` and the single-page extractor) and nothing else for PDFs. A merge utility either uses
   PyMuPDF (page placement and rotation are in its API; not tried here) or adds `pypdf` as a new optional dependency. Owner
   decision D5.

## 1. An LLM PDF-to-markdown engine

### 1.1 Shape

- `jazzx_sdk/llm/content.py`: a `PdfPart(data: bytes, filename: str)`, frozen like `ImagePart`, with `to_openai` (Responses
  `input_file` carrying a data URI), `to_anthropic` (a `document` block, base64), `to_gemini` (`inline_data`,
  `application/pdf`), a size cap checked in `__post_init__`, and `to_openai_block`/`prepare_messages` handling it. The wire formats
  are from the providers' public documents, not from this repo; each needs a recorded live check (section 5) before it is
  trusted. `to_openai_chat_block` raises `UnsupportedContentError` for it (the agent tier uses Responses; the llm tier is not on
  this path).
- `ModelCard.supports_pdf` (default false), set only where a card is reviewed; `check_pdf_supported(model)` mirrors
  `check_vision_supported` (refuse only when a card says no; an uncarded model passes with the existing warning).
- `pages/readers.py`: `VisionReader(input="image" | "pdf")`. In `pdf` mode each page is sent as a **single-page PDF** (the
  helper `_extract_single_page_pdf_bytes` in `conversion.py` already cuts one), with the same instructions prompt, schema
  (`PageTranscript`), cache key (add the input mode to the key), `VisionBudget` charge from `trace.cost_usd`, and
  failure-tolerant per-page handling as the image mode. One page per call keeps page attribution and failure isolation, which
  the study's whole-file calls could not guarantee (its part 14 route C paired and skipped pages with no error signal).
- Engine names: `vision` stays the image mode; the PDF mode is `vision:pdf`. `parse_engine` already splits on `:` for
  `docintel:<model>`, so this is one more prefix, and `EngineConfig` validators (a fallback must be a text engine) already accept
  it once `parse_engine` returns an `Engine("vision", "pdf")`. `Engine.name` and the `by_engine` meter row become `vision:pdf`,
  so the cost of the two vision modes is reported separately. `meter_engines` currently assigns the whole `vision_budget` spend to
  the row named `vision`; it must map spend per mode (D4 below says whether a mode gets its own budget object).

### 1.2 Per-page fallback

No new mechanism. `read_with_fallback(primary=VisionReader(pdf), fallback=DocIntelReader, ...)` already re-reads a failed or empty
page and sets `fallback_from`. Two additions only:

- A refusal is a failure with a reason code the page record carries (`content_filter`, `connection`, `budget`), so a run can
  count refusals separately from errors. `VisionReader` today stores `str(exc)[:200]`; the plan classifies the provider's
  refusal error type, not the text.
- A whole-document failure (the provider is down) already makes the fallback read every page; this stays.

### 1.3 Cost counted in the run's meter

Already true for the vision modes: `trace.cost_usd` is charged to the `VisionBudget` and surfaced by `meter_engines`; DocIntel
pages are tallied per model (including the `+ocrHighResolution` add-on) and priced by `page_pricing`. What needs checking before
the first live read: that `trace.cost_usd` prices a **file input** correctly for the model (a PDF is billed as the extracted text
plus page images; the study's 0.56 USD is from the provider's usage, one run). If a card has no rate for file tokens the cost
must be reported as an upper bound, not zero (the `page_pricing` rule: an unknown is never a zero).

### 1.4 `DocumentIntelligenceProvider` adapter (optional, last)

A `PdfLlmProvider(DocumentIntelligenceProvider)` whose `convert(file_path)` reads every page through the same reader and joins
them with the existing page markers. Worth building only if a caller that uses `convert_document` directly needs it; the document
agent already goes through `PageReader`. Recommendation: do not build it in 2.8.2 (D1).

### 1.5 Measured versus inferred

| Claim | Status |
|---|---|
| Original PDFs inline cost 0.56 USD for 549 pages against 5.49 for DocIntel 1-up | measured by the study, one run, whole-file calls |
| 99.85% dollar recall against DocIntel 1-up, no refusals on that route | measured, one run; DocIntel is not ground truth |
| The same cost holds for **one page per call** | **inferred**: per-page instructions and call overhead are not in the study; to measure (section 5) |
| PDF input fixes the page-image route's digit slips (22 of 23) | measured, one run |
| A fallback is needed | inferred from 8 of 549 and 1 of 30 on the image route, and one 3-of-3 refusal |
| Latency (387 s for the loan at the study's concurrency against 170 s for DocIntel) | measured, one run; concurrency limits differ from `TRANSCRIBE_CONCURRENCY = 4` |

## 2. Provider choice by document kind or pack config, cost-aware routing as config

Most of the config surface exists: `EngineConfig.default`, `by_class` (document class to engine), `fallback`, and a per-step or
per-run override. Two gaps:

1. **By document kind and page character.** `by_class` keys on the classified class, which is known only after the first read
   for a scanned file. The plan adds an optional `routes:` list to `EngineConfig`, each `{when: {class | page_kind}, engine}`,
   where `page_kind` is the existing `PageKind` (`digital`, `scanned`, `bad_text`) from `assess_pages`. A pack can then say
   "bad-text pages go to the PDF engine, scanned images to DocIntel high resolution". Default empty, so nothing changes.
2. **Cost-aware routing.** Config only, never hard-wired: `EngineConfig.budget` names a dollar cap per run and a
   `prefer: cheapest | accuracy` hint; the engine order is computed from `page_price` (DocIntel, per page) and the model card's
   rates (LLM, a per-page estimate from `render` size, never a promise). When `VisionBudget` is exhausted the existing
   behavior (remaining pages come back failed with the budget reason) is replaced, only if configured, by "read the rest with the
   fallback engine". A live price check is not part of routing: rates come from `model_data.json`, which already carries
   `verified` dates.

Not proposed: choosing an engine from a measured accuracy score at run time. The study has no per-kind accuracy table to key on,
and two loans cannot support one.

Pack config lives in the document agent's `engine:` block (`document_agent.yaml`), a pack-author file; the SDK ships no
customer-specific route.

## 3. A two-provider number-agreement check

**What it is.** For a page read by two engines, extract the dollar amounts and numbers from each text with one deterministic
extractor and compare the multisets. The study did exactly this offline (dollar recall, number recall, missing and changed
amounts); the plan moves it into the reader layer. Output: `PageAgreement(page, only_in_a, only_in_b, changed, score)` on the page
record.

**Where it sits.**

- Not `agents/document/completeness.py`: that module reconciles classified document types against a required-type checklist
  (package level, pure). It never sees page text.
- Not `pipelines/document/reconcile.py` as it is: that module reconciles what **several documents** say (precedence, single-copy
  conflicts, `same_value` on field values) and reports per-engine cost. It needs a page-level sibling, not a change.
- New: `tools/documents/pages/agreement.py` (the number extractor, the comparison, `PageAgreement`), run by a `PageReader`
  wrapper `CheckedReader(primary, checker, policy)` in `readers.py`, so the agreement is computed where both reads are available.
- Consumers: (a) `review_reasons` (`pipelines/document/review.py`) gets one new reason kind, `read_disagreement`, next to
  `flagged_pages`, naming the document and pages; (b) the high-resolution re-read: a page below the agreement threshold is read
  again by the DocIntel provider with `ocr_high_resolution=True` (the v281 option), and the better-agreeing read wins or the page
  stays flagged. The second step is config, off by default.

**Cost, which decides the policy.** Reading every page twice is the DocIntel bill again: the LLM route is 0.56 USD and DocIntel
1-up is 5.49 USD per 549 pages (study), so a check of every page on top of the LLM erases the saving. The checker therefore runs on
a configured subset: pages the primary marked `low_confidence`, pages whose text holds more than N dollar amounts, and a sampled
share (default 0, an explicit number when on). The expected cost is the subset share times the second engine's page price
(`page_price`, 0.010 USD per layout page, 0.016 with the add-on, per the committed table). Nothing here is measured; the
study has no page-level agreement data between an LLM and DocIntel beyond the aggregate recalls.

**Known limits to state in the code and the guide.** Agreement is not accuracy: the study found DocIntel wrong where the LLM was
right (52 to 23 on image-checked disagreements, part 10) and the reverse. A flag means "a person or a third read should look",
never "the LLM is wrong". Numbers that appear once in a source and are re-laid by one engine (a table re-flowed) can disagree on
position and agree on value; compare values, not positions.

## 4. An optional, off-by-default page-merge utility

**Is it worth building? Decided: not in 2.8.2 (D3).** The study's own answer: on DocIntel it saves 12 percent (the 424-page set, $3.73 against $4.24 with
high resolution) to 20 percent (the 712-page file, $5.70 against $7.12) with a loss of exactly the risk it creates (a lost or
changed dollar value in small print, mitigated only by the add-on and by side-by-side layout). On the LLM route it saves
nothing: 1.03 against 1.12 USD per 1,000 pages, and the merged PDFs were skipped and mixed (18 pairs and 9 pages in one run, no
error signal). Once the LLM engine is the default the merge is a saving only for a deployment that keeps DocIntel as its primary.
Recommendation: **do not build it in 2.8.2**; keep it as a candidate, built only if the owner confirms a DocIntel-primary
deployment with a measured volume (D3). The spec below exists so it can be built in a day if wanted.

**Spec (if built).**

- `tools/documents/page_merge.py`: `merge_side_by_side(source, *, max_longest_side_in=17.0, size_tolerance=0.05) -> MergedPdf`
  (`bytes` plus a page map: sheet n holds source pages a and b, with each source page's rotation recorded).
- Side by side only; stacked, 3-up and 4-up are not offered (the study: longest side 22 and 25.5 in lose small print; recall
  0.856 and 0.924 on dollar amounts).
- Rotation is applied to each page before it is placed (the study's merge ignored it, a known bug).
- Pair only pages of similar size (width and height within `size_tolerance` after rotation); a page with no similar neighbor is
  left single. This is the study's untested fix for the 42 x 56 in photo pages.
- A longest-side guard: refuse a pairing whose sheet exceeds `max_longest_side_in` (the study's quality line is 17 in) **and**
  refuse a merged sheet that `rasterize.dpi_for` would render below `LEGIBILITY_DPI` (72). Note `rasterize.py` caps a page at
  1.15 MP and a 1568 px edge by default and the transcription reader at 4.5 MP and 2200 px; a 17 x 11 in sheet at the
  transcription edge cap renders at 129 dpi against 200 dpi for the letter page alone, so the merge **lowers the rendered resolution from 200 to 129 dpi on
  the vision route** before the model sees it (by `dpi_for`'s own arithmetic, not measured). This is a second reason the merge does not belong on the LLM route.
- Always paired with `ocr_high_resolution` on DocIntel (the study: without it, plain 2-up lost 17 dollar values and changed 5 on the
  424-page set). The utility refuses to run unless the caller says the provider has the add-on.
- The page map makes each read page map back to its source page; `PageRead.page` stays the source page.
- Library: PyMuPDF if it can place a page with rotation (to confirm in the first hour of building), else `pypdf` as a new optional
  dependency (D5). `pdfjam` is not used (the study: it clipped letter pages in its literal form, shrank 69 legal and A4 pages in
  the fixed form, dropped all 639 annotations, and its output failed the upload three times).
- Tests need no loan file: synthetic PDFs with mixed sizes and rotations, built with PyMuPDF in the test (the repo's tests already
  build PDFs that way).

## 5. Fixtures and a measurement plan without loan files

**No loan file is used.** Loan files are real borrower data and stay untouched; nothing here reads, copies or quotes them. The
study's numbers stay the study's.

**Fixtures (all synthetic, committed, small).**

- A generator test helper builds PDFs with PyMuPDF: a digital page, a page with an image of text, a page with a dense table of
  dollar amounts at 5 to 9 pt, a rotated page, an oversized photo page, a mixed-size document. Each page has a known text, so
  the expected markdown numbers are known by construction (this is ground truth, which the study lacks).
- A fake `PageReader` pair for the agreement tests: scripted reads that differ in chosen digits, a refusal, an empty page.
- A fake provider for the PDF mode: records the `PdfPart` it was given (single-page, filename, bytes) and returns scripted
  `PageTranscript`s; a refusing fake raises the provider's refusal type.

**Offline tests (no network).** `PdfPart` wire shapes per provider against recorded fixtures of the documented formats;
`parse_engine("vision:pdf")` and `EngineConfig` validation; `read_with_fallback` with a refusing PDF engine (the page is read by
DocIntel and carries `fallback_from`); `meter_engines` with both vision modes and DocIntel in one run; the agreement extractor on
the dense-table fixture (known numbers in, known `PageAgreement` out); the review reason; every merge rule above on synthetic
sheets.

**Live checks (need the owner's typed figure; none run without it).**

| Check | What it measures | Material | Estimate |
|---|---|---|---|
| L1 wire shape, three providers | each `PdfPart` form is accepted | one synthetic 2-page PDF per provider | well under 0.10 USD |
| L2 cost of per-page calls | cost per 1,000 pages for single-page PDF calls against the study's whole-file 1.03 | a 100-page synthetic document with dense tables, one run, plus a second run for variance | 0.20 USD at the study's rate, a cap of 1 USD |
| L3 refusal handling | that a refused page falls back and is counted | a page designed to trip the filter is **not** attempted; the refusal is simulated with the fake, and a real refusal is only recorded if one occurs | none |
| L4 agreement on a known page set | the check flags planted digit errors | the synthetic dense-table pages read by the LLM and by DocIntel (layout, and with high resolution) | 100 pages: about 1.00 USD for DocIntel at 0.010, 1.60 with the add-on, plus about 0.20 for the LLM |
| L5 merge, only if built | recall of merged against unmerged on synthetic small print | the same pages, merged and not, DocIntel with the add-on | about 3 USD for 100 sheets each way |

The estimates use the study's per-page rates and the committed `document_models` prices; they are inferred, not measured. A live
read of a **real** document (a public filing, not borrower data) is a separate ask and not in this plan.

**What would make the plan wrong.** If L2 shows per-page calls cost more than about 2 USD per 1,000 pages, whole-document calls
with page markers become the design and per-page attribution has to be recovered from the transcript (the study does not say how it
attributed pages in route B: ask before relying on it).

## 6. Order of work and size

1. `PdfPart`, `supports_pdf`, wire shapes, offline tests (llm layer; small).
2. `VisionReader(input="pdf")`, `vision:pdf` engine, meter rows, refusal reason codes (medium).
3. L1 and L2 live checks (typed figure needed).
4. `routes:` and cost-aware config on `EngineConfig` (small to medium; pure config validation).
5. Agreement check, `CheckedReader`, `read_disagreement` review reason, optional high-resolution re-read (medium).
6. L4 live check (typed figure needed).
7. Page merge: deferred (not in 2.8.2).

Each step is its own commit on the v282 branch with its CHANGELOG entry and a guide line for anything a host can see (a new
engine name, a new review reason, a new `EngineConfig` key, a new `ModelCard` field). A custom `PageReader` needs no change.

## 7. Owner decisions

Decided (owner, 2026-12-01):

- **D1.** The LLM PDF engine sits on the existing `PageReader` seam. No `DocumentIntelligenceProvider` adapter in 2.8.2.
- **D2.** The engine name is `vision:pdf`.
- **D3.** The page merge is not built in 2.8.2. Section 4 stays as a deferred spec.
- **D4.** One `VisionBudget` per mode; the meter reports each mode's own spend.
- **D5.** Moot (no merge).
- **D6.** The agreement check is off by default, with the subset policy of section 3.

Open:

- **D7.** Spend for live checks. The owner has typed no figure, so no live check (L1 to L5) and no provider call runs. Suggested
  caps: 1.50 USD for L1 and L2 together, 3 USD for L4.
- **D8.** Which model cards get `supports_pdf` set, and who reviews the card edit (it carries a provenance timestamp and a reviewer).

The build starts on a v282 branch after 2.8.1 is squashed and pushed: sonnet-docs owns it, with sonnet-runtime for the
`llm/content.py` PDF part and the model-card flag.
