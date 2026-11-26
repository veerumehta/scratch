# Cell-to-asset model (learned-knowledge plan, first item)

Author: Virendra Mehta <virendra.mehta@jazzx.ai>. Owner of the draft: sonnet-docs; build owner when approved: sonnet-runtime (SDK) with sonnet-packs (pack format). Status: design only, 2.7.9 Tier 3; no code. Anchors read on `v279` (adba9a16). Parent plans: `plan_JAPES_LEARNED_KNOWLEDGE_AND_AUTHORITY.md` (the order: cell-to-asset model, then the citation index, then recertification) and `plan_JAPES_2_7_1_KNOWLEDGE_LOOP_CHANGE_CLASSES.md` (P4 and P6, deferred 2026-11-09).

## Status and modifications

- 2026-11-26 drafted from the code; nothing built, nothing run.

## Problem

"Recertify the cells that cite this note" is not computable: an `AuthorityCell` (`fabric/canonical/authority.py`) carries `evidence_floor` (a list of evidence kinds such as a document type), `accountable_human`, `promotion_criteria` and `notes`, and no field that names a guidance asset. So a change to an interpretation note cannot find the cells it affects, the change gates' `recertify_cells` test has nothing to run, and the learned-knowledge authority score has no structural citation input (only recorded usage).

## What exists (checked)

- `AuthorityCell` is frozen, pack data; a matrix loads from records or a register CSV (`AuthorityMatrixV2.from_records`, `from_csv`); `evidence_floor` is split from `a;b|c` text. Nothing reads a cell's `notes` or `promotion_criteria` for assets.
- `GuidanceAsset` (`fabric/guidance/schema.py`) has `asset_id`, a content-hash `version`, `supersedes`, `asset_type: GuidanceKind` (2.7.7), `consumed_by_modes`, `owner`, `change_class` and `applicability` with the pack-defined `decision_class` dimension (`DECISION_CLASS_DIMENSION`).
- **A superseding version is a new asset id**: `GuidanceLifecycle.supersede(old_id, new_asset)` links `supersedes=old_id`, deploys the new asset and deactivates the old. Versions of one id are content hashes in the store (`versions(asset_id)`); a supersede starts a new chain. So a reference to `asset_id` goes stale at the first supersede unless the index follows `supersedes`.
- The decision-class link already exists on the asset side: `applicability["decision_class"]` can equal a cell's `decision_class_id`. It selects which assets are retrieved for a class; it does not say which assets a cell depends on.
- Usage is recorded: `GuidanceRef`s on case decisions and `GuidanceReference` on Expert answers. Usage is not citation (a cell that depends on a note is a declaration; a retrieval is an event).

## Design

1. **Declared reference on the cell.** `AuthorityCell.asset_refs: list[AssetRef]` (default empty, so every existing matrix loads unchanged and no version moves). `AssetRef` is `{asset_id: str, kind: GuidanceKind | None, pin: str | None}`. `asset_id` names the lineage head the author meant; `pin` is a content `version` when the cell is certified against one exact text, else unset (follows the lineage). `role` is deliberately absent: one meaning, "this cell's decision rests on this asset", is enough until a second is needed.
2. **Lineage resolution in the index, not in the cell.** The cell names an id once; the index resolves `asset_id -> every id in its supersedes chain -> the current deployed asset`. A cell never needs editing because a note was revised. A pinned reference resolves to exactly that version and reports "stale pin" when a newer deployed version exists.
3. **CSV form.** Register CSVs gain an optional `asset_refs` column, `id` or `id@version`, separated like `evidence_floor` (`;`, `,`, `|`). A CSV without the column loads as today.
4. **Index (`authority/citations.py`, the 2.7.1 P4 module).** Built at pack load, pure: `cells_citing(asset_id) -> list[cell_id]` (lineage-aware) and `assets_cited_by(cell_id)`. Two consumers: the `recertify_cells` gate test (run the cited cells' bound evaluations against a candidate version) and the authority score's citation in-degree (counted once per cell, never per retrieval).
5. **Validation at pack load** (reported, never silent): a reference to an asset id the pack does not hold, a pin that names no stored version, a reference to a deactivated asset with no successor, and a cell that names an asset whose `consumed_by_modes` excludes every mode the cell's action runs in.
6. **Not part of this item:** per-asset gold cases and the recertification run (2.7.1 P6), the authority score (learned-knowledge Phase 4), the directive impact report (`directives_citing`). The model addition and the index are the unblock.

## Decisions to make before building

- Whether `asset_refs` belongs on `AuthorityCell` or on a separate pack table keyed by `cell_id` (a table keeps the frozen cell model and the register CSV untouched, at the price of a second file to keep in step). Recommendation: on the cell, since the register CSV is already the authoring surface and a second file is how references rot.
- Whether a pin is allowed at all. Recommendation: yes, optional; certification against an exact text is a real compliance need, and an unset pin costs nothing.
- Whether the typed clients and OpenAPI spec change: a new optional field on a pack record that a route returns regenerates them (check which routes serialize `AuthorityCell`).

## Tests (fail first)

- A matrix with no `asset_refs` loads, round-trips and resolves exactly as before (version-stable).
- A cell naming an asset: after `supersede`, `cells_citing(new_id)` and `cells_citing(old_id)` both return the cell.
- A pinned reference resolves to its version and reports a stale pin after a newer version deploys.
- Every validation in 5 produces one report row and no exception.
- The CSV column parses `id`, `id@version` and mixed separators.

## Ownership and sequence

Model field and CSV column: sonnet-packs (pack format) with sonnet-runtime. Index and validation: sonnet-runtime. Seed-pack cells gain references only when a pack author names real assets. Ordering is the parent plan's: this item, then the index with per-asset cases and recertification, then Phases 1 and 2 after the gate decision.

## Unknowns

- Which routes and typed clients serialize `AuthorityCell` (not traced).
- Whether any pack's real register already names assets in `notes` text (not read); a one-time extraction from `notes` would be a migration, not a design input.
