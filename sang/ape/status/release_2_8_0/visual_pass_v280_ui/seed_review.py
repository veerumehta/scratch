"""Files synthetic vocabulary proposals into the local visual-pass Plato's sqlite queue. No provider is called."""
import asyncio
import sys

from jazzx_sdk.fabric.db import DbStore
from jazzx_sdk.fabric.graph import Concept, Proposal, ProposalEvidence, ProposalSet, Relationship
from jazzx_sdk.fabric.graph.proposal import MATCHED_STATUS, ProposalConflict
from jazzx_sdk.fabric.graph.vocabulary import TypeRef
from jazzx_sdk.fabric.graph.proposal_store_db import DbProposalStore

PACK, TENANT, SQLITE = sys.argv[1], sys.argv[2], sys.argv[3]


def concept(name, confidence, *, source, category=None, status=None, matched_to="", conflict=None, description=""):
    extra = {}
    if matched_to:
        extra["category"] = "matched"
    if conflict:
        extra["category"] = "conflicting"
    if status:
        extra["status"] = status
    if matched_to:
        extra["matched_to"] = matched_to
    if conflict:
        extra["conflict"] = conflict
    return Proposal(proposal_id=f"concept-{name.lower()}", kind="concept", concept=Concept(name=name, description=description),
                    confidence=confidence, reasoning=f"The document defines {name} in its own words.",
                    evidence=ProposalEvidence(occurrences=2, distinct_sources=1, source_refs=[source],
                                              excerpt=f"... the {name.lower()} is the party named in the note ..."), **extra)


def relationship(source, predicate, target, confidence, doc):
    return Proposal(proposal_id=f"rel-{source.lower()}-{predicate}-{target.lower()}", kind="relationship",
                    relationship=Relationship(source=source, predicate=predicate, target=TypeRef(kind="concept", name=target)), confidence=confidence,
                    reasoning=f"{source} {predicate} {target}.", evidence=ProposalEvidence(
                        occurrences=1, distinct_sources=1, source_refs=[doc], excerpt=f"the {source.lower()} {predicate} the {target.lower()}"))


RUN_A = [
    concept("Borrower", 0.96, source="note_a.md", description="The party who owes the loan"),
    concept("Guarantor", 0.88, source="note_a.md"),
    concept("Escrow", 0.74, source="note_a.md"),
    concept("Lien", 0.66, source="note_a.md", matched_to="Property.lien", status=MATCHED_STATUS),
    concept("Rate", 0.55, source="note_a.md", conflict=ProposalConflict(
        with_name="Rate", field="parent", vocabulary_value="Loan", proposed_value="Account")),
    concept("Misc", 0.22, source="note_a.md"),
    relationship("Borrower", "owes", "Lender", 0.91, "note_a.md"),
    relationship("Guarantor", "backs", "Borrower", 0.45, "note_a.md"),
]
RUN_B = [concept("Appraiser", 0.93, source="note_b.md"), concept("Servicer", 0.71, source="note_b.md"),
         relationship("Servicer", "collects_from", "Borrower", 0.8, "note_b.md")]


async def main():
    db = DbStore(backend="sqlite", sqlite_path=SQLITE)
    store = DbProposalStore(db, tenant_id=TENANT)
    for rows in (RUN_A, RUN_B):
        for row in rows:
            await store.delete(PACK, row.proposal_id)   # a rerun starts from the filed states
    for run, rows in (("run_a0001", RUN_A), ("run_b0001", RUN_B)):
        await store.put_set(ProposalSet(set_id="set_" + run, pack_id=PACK, vocabulary_version="1", run_id=run,
                                        representation="vocabulary", proposals=rows))
    print("filed", len(RUN_A) + len(RUN_B), "proposals for", PACK, "as tenant", TENANT)
    await db.dispose()


asyncio.run(main())
