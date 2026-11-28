# Visual pass: the v280-ui pages (owner checklist)

Start it with these two commands (the server is stopped until you do; the second can be run again to reset the data). To try the
ontology file section you also want rdflib (see section 4); run `install_rdflib.sh` once before the first command if you do:

    /Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui/start_local.sh
    /Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui/setup_demo.sh

The Knowledge page (`/api/v1/knowledge/ui?pack=kn-demo-a`) lives on branch `v280-ui2` (worktree `/Users/sangit/src/japes-v280-ui2`, off
`v280-rules`), a different tree from the vocabulary page above, until both are merged into v280. Until then run the two commands with
`WT=/Users/sangit/src/japes-v280-ui2` in front to see the Knowledge page (the vocabulary demo data is seeded too, but its page is not in that
tree), and without it for the vocabulary page. After the merge, one tree shows both; point `WT` at it.

Then open http://localhost:8765/api/v1/vocabulary/ui?pack=vocab-demo-ontology . Stop it with `.../visual_pass_v280_ui/stop_local.sh`.

Branch `v280-ui` (worktree `/Users/sangit/src/japes-v280-ui`, tip `ead025ae`, over a merge of v280 that includes T4b). Everything here is on
`/api/v1/vocabulary/ui`; the Ontology page's review panel was refactored onto the same shared script. Node tests with a fake
DOM pass, but nobody has looked at these pages in a browser. Synthetic data only; no provider key is set, so no provider is called.

## 1. Start it (never touches :8000 or Postgres :55432)

The scripts live in `/Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui/` (copy or run in place):

    cd /Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui
    ./start_local.sh          # a throwaway Plato from the v280-ui worktree on :8765, its own sqlite in /tmp/plato-visual-v280-ui
    ./setup_demo.sh           # the bundled sample packs, three drafts: `vocab-demo-base` (invented; one entity, Party), `vocab-demo-ontology` (invented; depends on the base pack, owns the tier `standards` through it, declares an ontology file with two entities and one relationship, and has document kinds `policy`, `form` and `default`), and the bundled `mortgage-vocabulary-demo` (declares a catalog). The last two get 11 made-up proposals each, in 2 runs
    open "http://localhost:8765/api/v1/vocabulary/ui?pack=mortgage-vocabulary-demo"
    ./stop_local.sh           # stops only a listener whose working directory is the v280-ui worktree

`start_local.sh` refuses a taken port (pass another as the first argument), starts from an empty env file (never the checkout's `.env`,
so no database URL, no keys), migrates its own sqlite, and serves as tenant `demo`. `setup_demo.sh` can be run again: it resets the
proposals to their filed states. Delete `/tmp/plato-visual-v280-ui` for a clean start.

## 2. What to open and what each should do

Pick the draft `vocab-demo-ontology` in each section's picker (the link above preselects it in Review). It is a demo pack made up for this pass, not real data.

**Review proposals** (the third section)
- Strip: Total 11, Pending 10, Matched 1, and High/Medium/Low at 80 and 50 percent (the server's bands). Counts cover both kinds.
- Kind select: Entities (8 proposals over two runs) and Relationships (3). Category select narrows to Matched, New or Conflicting.
- Cards grouped Conflicting, New, Matched with counts. Rate is the conflict: two columns "The vocabulary has Loan" and "The document says Account"
  (field `parent`). Lien is matched: "The vocabulary's name for it: Property.lien". Open Source for excerpt and reasoning, Comments to add one.
- Accept or reject a card: its status line changes and the strip updates. Buttons come from each proposal's `available_triggers`.
- Run select: labelled by document and date (`note_a.md ...`). Choosing a run shows Accept all, Reject all and Delete for it.
- Quick actions tab: accept at or above 0.9 shows its count before the press (2 for Entities: Borrower and Appraiser; 1 for Relationships); reject below 0.3 shows 1 (Misc). Neither
  takes the conflict. Analytics tab: entity, relationship and overall averages.
- Accepted bar (sticky, bottom): appears once something is accepted. Accept Borrower and Appraiser, then Apply to draft: it should say
  "Applied 2 to vocab-demo-ontology (ontology.yaml). Publish the draft from the Packs page." with a "Changes to vocab-demo-ontology"
  diff to open. Export afterwards shows 4 concepts (2 before). Run `setup_demo.sh` again to reset. On the other draft,
  `mortgage-vocabulary-demo`, Apply answers 409 ("declares a catalog, not an ontology file") in the red error box, which is the
  expected refusal for a catalog pack.
- Export vocabulary: pack YAML or Turtle download for the chosen draft (2 concepts, 1 relationship for the demo pack; 18 and 49 for
  `mortgage-vocabulary-demo`); the note under it gives the counts. Turtle may report what it has no place for (tiers).

**Extract from documents** (first section)
- Choose files: a list with sizes in MB and a count. With `vocab-demo-ontology` the layers box lists `vocab-demo-base (draft 0.1.0,
  tiers standards)`: ticking it narrows what the model is shown; it comes from `GET .../ontology/{pack}/closure`.
- A kind picker appears for `vocab-demo-ontology` (Auto-detect the kind, policy, form, default (default)); it is hidden for
  `mortgage-vocabulary-demo`, which declares none. Auto-detect sends nothing; a choice is sent for every chosen file.
- Extract with no budget: "name a spend ceiling ... per file". With a budget and the three demo files from
  `plato/data/seed_packs/mortgage_vocabulary_demo/demo/documents/`: each file becomes a run. With no key, expect each run to fail and the
  summary to say Failed 3 with the reasons under Failed files; the bar and "Processing i of n: name" should move. Do NOT add a provider
  key to see a success: that spends money and is the owner's call.

**Ontology files to proposals** (second section; needs rdflib, see section 4)
- Choose `demo_core.ttl` and `demo_base.ttl` (in this folder). Each gets a row: give `demo_base.ttl` the tier `standards` and the
  import IRI `http://example.test/demo/base`; leave `demo_core.ttl`'s empty (it imports the base). Pick `vocab-demo-ontology`.
  File as proposals: expect one request, a card per file with concepts, relationships and new, matched, conflicting and held counts,
  the import read ("http://example.test/demo/base (demo_base.ttl)"), the summary pills (Files, Proposals, Run, Set), and the filed
  proposals appearing in Review proposals below (it refreshes; the run select then lists the new run). I could not run this path (no rdflib here), so the counts are my
  expectation, not something I saw: `Loan` and `Account` matched (the demo pack has them), `Escrow` and `Borrower` new.
- Without rdflib: the red error box shows the 501 "needs the 'ontology' extra" and no cards. Leave the import IRI empty for
  `demo_base.ttl` and the base file is read on its own instead of as an import (expect its entities counted in its own card).
- Held cannot be shown here: a proposal is held when its tier belongs to a pack the caller cannot write, and a local Plato lets you write
  every draft, so the Held count stays 0.

**Ontology page** (`/api/v1/ontology/ui`): its proposal cards were moved onto the shared script. Open the draft, check the Proposals
section still renders groups and buttons as before (no catalog proposals are seeded, so it shows "No catalog proposals ..."; compare
against `:8000`'s page if you want to see cards).

## 3. What I expect to look wrong

- Layout never seen in a browser: the two-column conflict grid, the sticky accepted bar (it may overlap the last section's text), the
  progress bars, tab buttons (pressed state is a border only), narrow widths, dark mode. Spacing is inline style, so expect rough edges.
- The Review section sits below the two upload sections and the page has one long scroll; a tab or anchor bar may be wanted.
- The Quick-actions counts and the strip re-fetch the whole queue on each change (fine here, slow on a big queue; no paging yet).
- Quick-action thresholds are two page inputs (0.9, 0.3), not settings; bands come from the server (0.8 and 0.5), so they differ from
  K9's strip until a pack profile sets them. No "auto-accepted" count exists.
- The demo pack's proposals are invented names; the cards say "The document defines X in its own words" and cite note_a.md and note_b.md,
  which do not exist.
- No YAML download of a read file any more: the section files proposals instead; Export vocabulary still downloads a pack's closure.
- The Ontology page's own errors are unchanged; only the card code moved.

## 4. What needs rdflib (the `ontology` extra), and what to install

Only the ontology file section needs it: without it the route answers 501 and every file fails with that message. Everything else here
works without it. The repo venv does not have it. Two ways, your choice (I installed nothing):

- `install_rdflib.sh` in this folder: `pip install --target /tmp/plato-visual-v280-ui/site rdflib` (a download from PyPI), which
  `start_local.sh` then puts on the throwaway server's path. The repo venv stays untouched. Stop and start the server after.
- Or install it into the venv yourself: `/Users/sangit/src/japes/.venv/bin/python -m pip install rdflib` (the extra is
  `japes[ontology]`, which is `rdflib` alone); that changes the venv every local Plato here runs from.

The 501 itself is a good thing to look at once: the page should show the server's sentence in the red box and file nothing.

## 5. Knowledge page (branch v280-ui2; start with `WT=/Users/sangit/src/japes-v280-ui2`)

Open `http://localhost:8765/api/v1/knowledge/ui?pack=kn-demo-a`. The data is invented food-safety rules: drafts `kn-demo-a` (three rules
citing `haccp.md`) and `kn-demo-b` (another kitchen's: a different cooking limit and a cooling rule A lacks), the food-safety taxonomy the knowledge
tests ship, six link proposals, one reissued document (run `run_kn_doc1`), and the stored results `setup_demo.sh` computed (a match version, a
contradictions set, an impact set). Nothing calls a model.

- **Taxonomy:** note says "declares its own taxonomy"; lists rule types (`critical_limit`, `corrective_action`, `record_keeping`), link
  types, relations with roles, conflict types by weight (`limit_conflict (3)`), severity `minor, major, critical`, the impact table.
  Every label on the page comes from here, none from the page.
- **Match versions:** one listed. "Cut a match version" snapshots the decided links again (5 links); it marks accepted ones merged.
- **Contradictions:** the stored set `kn-demo-a + kn-demo-b` has two rows in this order: cooking limit (rank 3, 2, 3: weight, dependents, strength; the strength shows as a
  number because this taxonomy declares no labels) and the discard/cooling pair (3, 0, 0). Each shows its two
  rules, the reason, confidence and its link proposal: `accepted` with a **revise** button (the setup puts the two conflict links back to
  accepted after cutting; a cut marks them merged, which leaves no button), and an "Assign or comment" box that posts a comment on the link
  proposal. A fourth link (temp_log against cooling_time) is still `proposed` and waits in the review queue (kind link); it is not in the set
  because a version holds decided links only. "Find contradictions" re-runs it: sources `draft:kn-demo-a, draft:kn-demo-b`, the version in the list.
- **Impact:** pack side prefilled `draft:kn-demo-a`; the run list offers only succeeded runs (none here: the demo run `run_kn_doc1` has
  proposals but no run record, so the list is empty and Analyze cannot be used from the form; the stored result is opened from the second list).
  The stored result: summary pills (modified 1, removed 1, added 1, unchanged 1), a table ranked as served: `cooking_temp` modified
  (severity `critical`, red, blast radius 2 dependents, diff `condition.value: 165 -> 170`), `discard_batch` removed (critical, red), `cooling_time` added
  (`major`, amber), unchanged hidden unless "Everything" is picked. Severity colors come from the position on the scale (top red, middle amber).
  No incomplete-extraction warning shows because the demo has no run record (`notes.document` is empty); the warning appears when a real run
  failed or lost segments.
- **Rule graph:** rule `haccp/cooking_temp` in a draft pack: Dependents lists `discard_batch` and `temp_log` with edge type, strength and origin;
  Cycles says none; Lint lists whatever the draft's lint finds (I did not check what it reports for this pack).

Expect to look wrong: the page has never been seen in a browser (tables with inline styles, details/summary for blast radius, a `cols` grid for the
taxonomy); strength words show as numbers when a taxonomy declares no labels; the impact form's run list is empty for seeded runs; "Assign" is a
comment on the link proposal, not an assignment field; finding matches (the model step) is not on the page at all (it spends money).
