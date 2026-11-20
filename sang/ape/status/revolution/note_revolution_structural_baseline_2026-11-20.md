# Revolution: where code generation stands, and what can and cannot be compared with codec (2026-11-20)

Author: Virendra Mehta. Read-only: files only, no model call, no Plato, no loan file; `round_coverage.json` and every loan folder were not opened.

## What the SDK side has today

- **No code-generation run exists on Revolution.** The pack holds 183 base `procedure` rules (rule id = the v6.7 mnemonic, 12 section policies) and 401 overlay rules (FHLMC 91, FHA 154, VA 111, USDA 36, FNMA 9), 584 rules in 17 policies, and no `python` rule. So there is no coded share, no independent-case result and no per-JTBD "coded or not" for Revolution.
- **The only SDK-side per-JTBD figure is field readiness** (from `note_revolution_pack_r1_r2_2026-11-09.md`, as updated 2026-11-10): of 183 JTBDs, **40** name reads that all resolve in the catalog, **8** name reads only partly (they filter on `borrower_type`, which no entity holds: AST-TYPE, AST-GIFT, IDN-DPV, LIA-PMT, LIA-BAS, CRD-BAS-REV, INC-VER, INC-WAG), and **135** name no read at all (Compliance and Closing 36, Appraisal Review 30, Loan Program Eligibility 14, Title 11, Assets 11, Credit 11, Insurance 10, Income 6, Liabilities 3, Identification 2, Property Tax 1). The 135 are a method gap: the set declares `loan_metrics` for 48 jobs only. The builder below reproduces the 48 and 135 (`jobs declaring loan_metrics: 48; none declared: 135`); the split of the 48 into 40 and 8 comes from the catalog check in that note, which this script does not redo.
- **Nothing here says whether a rule would be right**, or even whether code would be written: readiness counts jobs that name inputs, not jobs a model can code.

## What codec has for the same JTBDs

- 183 evaluator modules for 183 JTBDs under `kernel-lab/codec-suite/workflows/customers/revolution/lines/v67/evaluators`, one each by construction. Its "coverage" of 183 of 183 means an evaluator exists for each JTBD.
- Its clause-coverage gate (`code_generator_agents/clause_coverage.py`) counts a clause that names a deliverable as covered when the evaluator's source tags it with an ask branch or a reasoned no-ask. That is a traceability count at clause level.
- Its accuracy is the merge gate's eight numbers (`customers/revolution/merge_gate.json`): recall and precision against the LOS and SME keys, for conditions and for calculations. The reference recalls the gate records are LOS conditions 82 of 177, LOS calculations 79 of 264, SME conditions 189 of 512 (training slice; 240 of 688 over all loans), SME calculations 43 of 92.

## These numbers are not comparable

| | Counts | By construction? | Says the rule is right? |
|---|---|---|---|
| SDK `coded_share` (Acra: 39.8%, 106 of 266 jobs, regen-7b) | a job whose rule is `code` or `code_and_procedure` | No: a job can end not computable, procedure or unassessed | No: a rule is linked, not checked against a key |
| Codec 183 of 183 | a JTBD with an evaluator module | Yes: one module per JTBD is the generator's contract | No |
| Codec clause coverage | a deliverable clause tagged to an ask or a no-ask | No, but tags are written by the generator | No: traceability only |
| Codec merge gate (8 numbers) | recall and precision of findings against a labeled key | No | Yes, on the keyed loans |

Putting 183 of 183 beside a coded share compares a contract with a measurement. The comparable pair is the SDK's field readiness (40, 8, 135) against nothing on codec's side, until the SDK has a generation run and a key.

## Rebuild and where things are

- Builder: `scripts/local/revolution/build_revolution_pack.py` (in the scratch repo at `sang/ape/local/revolution/`). It reads kernel-lab's `customers/revolution/jtbds.json` and writes the pack with `import_jtbdset`; no model call.
- Output: `sang/ape/local/revolution/packs/revolution_home_mortgage_policy/` (pack id `revolution-home-mortgage-policy`, 0.1.0, draft; about 7.5 MB, not committed). Rebuild it with the script rather than copying it.
- Counts reproduced on 2026-11-20: 183 JTBDs, 17 policies (12 base sections with 183 base rules), 584 rules, overlay rules as above.

## What a comparable number needs

A generation run of the 183 JTBDs on Plato with independent cases, after the case-prompt fix: about 0.3 USD (the code stage for 266 Acra jobs cost 0.14 USD; alignment about 0.03) and an hour or more on the flex tier. It needs the user's typed figure for Revolution. Without a key (an SME-cleared outcome per loan), the result would be a linked share and an independent-case pass rate, the same as Acra's, and would still not be an accuracy.
