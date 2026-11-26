# Plan: stage D, a TTL/OWL bridge for `Vocabulary` (sonnet-runtime, 2026-11-26)

Release 2.7.9 (the last 2.7.x). Sources read: `status/k9/K9_ABSORPTION_SURVEY.md` rows 3 to 5 and requests R5, R6; stage D in
`plan_PROSE_TO_VOCABULARY_AND_VOCABULARY_FIELDS.md`; `fabric/graph/vocabulary.py` (`Concept`, `Relationship`, `Vocabulary.imports`, `annotations`,
`merge`); `pipelines/document/prose_vocabulary.py` (`categorize_step`); K9's `scripts/spike_ttl_vocabulary.py` and the files it measures. Nothing here
is started; code waits for the user's go and for the multiple-domains item.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted; awaiting the user's go.

## What it is

An optional module that reads a TTL/OWL file (with its imports) into a `Vocabulary` and writes accepted changes back as an additive overlay, with a
report of what did not survive. One way each direction: TTL stays authoritative where it is (K9's spike measured 42% of triples surviving a round
trip on 2.7.6, mostly labels), and a `Vocabulary` is a projection of it. Plus `propose_from_vocabulary`, the structured-source twin of
`prose_to_vocabulary`, so a file's concepts reach the same review queue as prose candidates.

## The API (consumer-neutral; no K9 name in code or comments)

```python
read_ontology(source: str | Path, *, format: str | None = None, resolve_imports: bool = True, pack_id: str = "") -> OntologyRead
write_overlay(delta: Vocabulary, *, ontology_iri: str, imports: Sequence[str] = ()) -> OverlayWrite
propose_from_vocabulary(candidate: Vocabulary, base: Vocabulary, *, set_id: str, pack_id: str) -> ProposalSet     # R5, no I/O
safe_name(text: str) -> str                                                                                       # one function for IRIs and file names
```

- `OntologyRead(vocabulary, loss: LossReport, closure: tuple[str, ...])`. `LossReport` is per predicate: triples read, kept in the `Vocabulary`, lost,
  plus the dangling references left after the closure. It is what K9's spike prints, as data.
- `OverlayWrite(turtle: str, loss: LossReport)`: the same report for what the overlay could not express.
- `format` is rdflib's name (`turtle`, `xml`, `n3`, `nt`, `json-ld`), guessed from the suffix when omitted. `source` is a path or text; a URL is not read (no
  network in the SDK's readers).

## Rules the K9 work found (each gets a test that fails on the naive version)

1. **One safe-name function** for every IRI and file name minted from a name: a source called "Chart (v3)" produced an invalid file name and IRI. It
   lives in one place; the reader, the writer and the seed lookup all call it.
2. **`owl:imports` is a standalone statement**, appended as its own line, never inserted into an existing one (an insert produced invalid Turtle when
   the seed already had imports).
3. **The import closure is resolved before converting.** A vocabulary built from one file has dangling references into its imports (36 in two of the
   eight files). `resolve_imports=False` keeps them and lists them in `closure` and the loss report.
4. **The seed is found in the domain folder or its `v1/` folder** (a lookup helper over a folder, not a hard-coded layout; the folder names are
   arguments).

## Placement and the extra

- A subpackage `jazzx_sdk/fabric/graph/ontology_io/` (`names.py`, `read.py`, `write.py`, `loss.py`, `imports.py`, `seed.py`): `fabric/graph` holds 13 files,
  and the cluster is six. Its `__init__` imports nothing (the package rule). `propose_from_vocabulary` has no rdflib, so it sits beside `Proposal` in
  `fabric/graph/vocabulary_proposals.py`; the `categorize` it reuses is in `pipelines/document/prose_vocabulary.py`, a higher tier, so the pure function
  moves down to `fabric/graph` and the pipeline step imports it (checked against `.importlinter` before the move).
- rdflib is an optional extra `ontology = ["rdflib>=7"]` (`>=` floor, no cap), imported through `config.extras.require("rdflib", ..., "ontology")` so a
  missing extra says how to install it. Nothing outside `ontology_io` imports it; a test imports every other module with rdflib hidden.
- Not in `jazzx_sdk/` root. Layer check: `fabric/graph` may import `fabric.graph.vocabulary`, `proposal` and `util`; no pack, pipeline or server import.

## Depends on

- **Multiple domains and ranges per property** (Tier 3, design approved, first). `Relationship.source` is one name, so a property with several
  `rdfs:domain`s loses all but one: 2,436 of the 3,905 triples lost in `MISMO_3_4_Subset`. Until it lands the reader keeps the first domain and
  reports the rest as lost per predicate, so D is useful and honest before the list form exists; after it, the same reader fills the list and the
  loss falls. D is built after that item and measured after it.
- Shipped: `label`, `iri`, `imports`, `annotations` on the vocabulary (stage A).

## Acceptance (measured, not asserted)

K9's `scripts/spike_ttl_vocabulary.py` on the same eight standards files (`docs/standards/ontologies/*`, `docs/standards/mismo/*`), run on K9 `dev` against
this checkout. Record before and after per file and per predicate. Target: no file below its 2.7.6 figure, the DD files up sharply (labels were most of the
loss), `MISMO_3_4_Subset` (19%) up by the `rdfs:domain` share once multiple domains land. The user fixes the floor after the first measurement; I will not
promise a number I have not seen. The eight files are K9's, so the run is a local script outside CI; the suite tests small TTL fixtures that reproduce each
rule above.

## Open design questions (a lean for each; the user decides)

1. **Does a `Vocabulary` hold individuals and rules?** Lean: no. They stay in a TTL layer beside it, read and written by the same module but not carried
   in `Vocabulary`, until after D; the loss report names them as `not modeled` so nothing disappears silently. Adding them to the model is a digest and
   merge change with no consumer asking.
2. **Proposal ids for R5.** Lean: derived from the candidate's shape (kind plus its safe name, plus the predicate and source for a relationship), so
   reading the same file twice yields the same ids and the queue's own dedupe works; the alternative is a random id and a dedupe pass. Checked at build
   against how `prose_to_vocabulary` mints ids, so the two sources collide on the same name, which is the point.
3. **Overlay file placement** (K9 wrote a tier file beside `seed.ttl`, regenerated a snapshot with imports inlined, and rebuilt source-document graphs).
   Lean: the SDK returns the Turtle text and the loss report and writes nothing; applying a tier file and the snapshot are host I/O (K9 keeps them).
   The applied-ids ledger is already `merged` on a proposal (`KGAgent.merge`).

## Credit

K9's spike and its file handling were written by Virendra Mehta (git name Veeru, two addresses) and, for the upload path, ArunKumar Patange (`05865b6`,
`e9c778d`, `ad4f515`). The spike is the user's own work, so a module that carries its logic keeps our `Author:` line; I check the per-file git log
before writing each module, and any code adapted from a file with another author's commits carries that credit and the commit a `Co-authored-by:` trailer.
Ideas re-expressed in japes' shape are not named. No K9 name appears in code or comments.

## Slices (each: tests that fail on the old code, CHANGELOG entry with line counts, no push)

1. `ontology` extra, `safe_name`, `LossReport` (XS).
2. `read_ontology` over rdflib with the import closure and the loss report, per-predicate; first domain kept, the rest reported lost (M).
3. `write_overlay`: additive Turtle for a delta, standalone `owl:imports`, safe names, its own loss report (S to M).
4. `propose_from_vocabulary` and the `categorize` move (S).
5. Seed lookup (domain folder, `v1/`) (XS).
6. After multiple domains: the reader fills the list; re-measure with the K9 spike and write the numbers into the CHANGELOG (S).

Size: about 600 lines of code with tests, as estimated in the earlier plan; the larger part is the reader and its loss report.

## Not in this plan

The RDFS XML form the Knowledge Hub client takes (variant 3 of the earlier plan: no consumer yet), tier files and snapshots on disk, rebuilding source-document
graphs, and individuals and rules in `Vocabulary`.
