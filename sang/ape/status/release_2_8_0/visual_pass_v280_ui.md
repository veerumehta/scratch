# Visual pass: the v280-ui pages (owner checklist)

Start it with these two commands (the server is stopped until you do; the second can be run again to reset the data):

    /Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui/start_local.sh
    /Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui/setup_demo.sh

Then open http://localhost:8765/api/v1/vocabulary/ui?pack=vocab-demo-ontology . Stop it with `.../visual_pass_v280_ui/stop_local.sh`.

Branch `v280-ui` (worktree `/Users/sangit/src/japes-v280-ui`, tip `6141f15b` over a merge of v280). Everything here is on
`/api/v1/vocabulary/ui`; the Ontology page's review panel was refactored onto the same shared script. Node tests with a fake
DOM pass, but nobody has looked at these pages in a browser. Synthetic data only; no provider key is set, so no provider is called.

## 1. Start it (never touches :8000 or Postgres :55432)

The scripts live in `/Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui/` (copy or run in place):

    cd /Users/sangit/src/.scratch/sang/ape/status/release_2_8_0/visual_pass_v280_ui
    ./start_local.sh          # a throwaway Plato from the v280-ui worktree on :8765, its own sqlite in /tmp/plato-visual-v280-ui
    ./setup_demo.sh           # the bundled sample packs, two drafts (`vocab-demo-ontology`, an invented demo pack whose manifest declares an ontology file with two entities and one relationship, and the bundled `mortgage-vocabulary-demo`, whose manifest declares a catalog) with 11 made-up proposals each, in 2 runs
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
- Choose files: a list with sizes in MB and a count. The layers box stays hidden (neither demo pack depends on another).
- Extract with no budget: "name a spend ceiling ... per file". With a budget and the three demo files from
  `plato/data/seed_packs/mortgage_vocabulary_demo/demo/documents/`: each file becomes a run. With no key, expect each run to fail and the
  summary to say Failed 3 with the reasons under Failed files; the bar and "Processing i of n: name" should move. Do NOT add a provider
  key to see a success: that spends money and is the owner's call.

**Read ontology files** (second section)
- Any .ttl: expect each file to fail with "501 ... needs the 'ontology' extra" because the extra is not installed in the repo venv.
  An unknown extension (for example .txt) fails before any call. To see a real read, `pip install 'japes[ontology]'` into the venv
  (the owner's choice, not done), restart the throwaway Plato, and use `/tmp/plato-visual-v280-ui/demo.ttl` (two classes).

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
- Not built (routed to T4b): per-file new, matched and conflict counts and a set id on the ontology reader, import options, a
  document-type picker, a closure-listing route (the layer picker calls the export route instead).
- The Ontology page's own errors are unchanged; only the card code moved.
