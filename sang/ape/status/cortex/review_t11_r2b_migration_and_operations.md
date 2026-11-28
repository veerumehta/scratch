# Review of T11 R2b: migration 0047, the knowledge_set stores, match versions and operations (sonnet-runtime, 2026-11-28)

Read at `v280-rules` 66e4dae2 (e77ccd6e and 530aa907): `plato/migrations/versions/0047_knowledge_set.py`, `pack/knowledge/{sets,sets_db,versions,operations,operands,algebra}.py`. Nothing was run beyond reading; the tests named are the ones I looked for.

## Verdict

Consistent with my store review: the match version is a stored snapshot (a set of `op = match_version`), live links are read through the fix chain, a conflict pair inside a class flags it, members carry unit digests, `stale_members` reads a stored set against its sources again, one match version per expression, `set_id` is a digest of the request, and the insert race is handled. Two gaps are real because they break the determinism claim; the rest are small.

## Must change

1. **The taxonomy is not pinned.** `matches_of(version.members, taxonomy)` gives each relation its **role** from the taxonomy (`merge`, `order`, `conflict`, `none`) and `contradictions` ranks by its conflict-type **weights**, but neither is in `set_id`, `params` or the digest. A pack that moves `refines` from `merge` to `order` (or reweights a conflict type) and asks for the same operation gets the stored row back unchanged (the id is the same, `put` returns what is there), or, once the row is gone, a different result under the same match version. Put a digest of the roles map and the weights in the request: either in the match version's `params` (the roles are how its links are read, so they belong to the snapshot) and refuse an operation whose taxonomy digest differs from the version's, or in each operation's `params`. I prefer the first: a match version then says how to read itself.
2. **The same id can hide a different result.** `put` returns the stored row whenever the id exists, so anything outside the id that changes the members is silently ignored: a run operand's proposals moved, a rule's digest changed (a pack draft operand), or the algorithm changed between releases. The id should include a digest of the operands' `(ref, digest)` pairs (so a moved rule is a new set, and the old one stays readable and `stale_members` still explains it) and a named `ALGORITHM_VERSION` constant. Without that, "the same request is the same row" reads as "the same answer" and is not.

## Should change

3. **The cut can overwrite a concurrent ruling.** `cut_match_version` lists the live links, stores the snapshot, then `admit(...)`s each accepted row to `merged` and calls `proposals.record(pack_id, merged)`. `record` takes the incoming status as the decision (that is its contract: a reviewer reversing themselves is legitimate), so a link a reviewer sent back (`revise`) or superseded between the list and the record is overwritten with `merged` built from the stale row. The window includes the `await sets.put`. Fix: a conditional record (`record(..., only_if_status=ACCEPTED)` as a compare-and-swap on status inside the store's `_written`, which exists now), or re-read each row and skip it unless it is still `accepted` and not superseded. The snapshot is unaffected either way (it was taken from the rows as listed); only the `merged` mark is.
4. **`strip_nulls` changes what the digest was computed from.** `put` stores `strip_nulls(members)` (and `notes`) but `KnowledgeSet.of` computed `digest` over the unstripped members, so a reason containing a NUL byte (model text) stores members whose digest no longer matches. Strip before building the set (in `of`), and strip `inputs` and `params` too (Postgres `json` refuses a NUL there as well).
5. **Migration 0047 has no up and down test.** 0046 has one (SQLite always, Postgres skipped with its reason): add the same for 0047 (table and index exist after `upgrade`, gone after `downgrade`, `alembic` head 0047) and list the Postgres variant in the owner items.

## Checked and fine

- Numbering 0047 with `down_revision` 0046; `upgrade` and `downgrade` are inverses; the `pack_id` index name `ix_knowledge_set_pack_id` is what `index=True` on the model produces (no drift); columns `member_count`, `digest`, `match_version`, `created_by`, `created_at` beside the JSON `request` and `members`; a listing selects every column but `members`.
- `put` is get, else insert, and on `IntegrityError` reads the winner and re-raises when there is none (a NOT NULL failure is not swallowed); `test_knowledge_sets.py` runs four concurrent identical puts. `InProcessKnowledgeSetStore.put` is `setdefault`, the same contract.
- Tenant key `(tenant_id, set_id)`; `set_id` 16 hex digits is enough for a tenant's sets; `created_at` and `notes` stay outside id and digest.
- A set used as an operand takes its source label from the set id, so `intersection(min_sources)` counts a stored set as one source: correct for composition, worth one sentence in the docs.
- A link whose latest fix is still `proposed` drops out of the next cut until decided (its older, superseded row is skipped): consistent, and should be said in the route's docstring.

## Order of work

Items 1 and 2 change the id and the stored request: do them before the first row is written anywhere (nothing files links yet, so no migration of stored sets). 3 to 5 are independent.
