"""Files synthetic link proposals and one run's rule proposals into the visual-pass Plato's sqlite queue, for the Knowledge page.
Calls no provider. Usage: seed_knowledge.py <tenant> <sqlite path>"""
import asyncio
import os
import sys
from datetime import date
from pathlib import Path

import yaml

from jazzx_sdk.fabric.canonical.policy import ComparisonOperator, Expression, Rule, RuleAction
from jazzx_sdk.fabric.db import DbStore
from jazzx_sdk.fabric.graph import Proposal, ProposalSet
from jazzx_sdk.fabric.graph.proposal import ACCEPTED
from jazzx_sdk.fabric.graph.proposal_store_db import DbProposalStore
from jazzx_sdk.pack.knowledge import Taxonomy
from jazzx_sdk.pack.knowledge.links import link_proposal

TENANT, SQLITE = sys.argv[1], sys.argv[2]
#: `after-cut`: put the two conflict links back to accepted (cutting a match version marks them merged, which leaves a reviewer no button).
AFTER_CUT = len(sys.argv) > 3 and sys.argv[3] == "after-cut"
PACK, RUN = "kn-demo-a", "run_kn_doc1"
TAXONOMY = Taxonomy.parse(yaml.safe_load(Path(os.environ.get("WT", "/Users/sangit/src/japes-v280-ui2"), "tests/fixtures/knowledge/food_safety/taxonomy.yaml").read_text()))
A, B, R = "draft:kn-demo-a::haccp/", "draft:kn-demo-b::haccp/", f"run:{RUN}::haccp/"


def decided(proposal):
    return proposal.model_copy(update={"status": ACCEPTED})


def rule_proposal(rule_id, value):
    rule = Rule(rule_id=rule_id, description=f"{rule_id} at {value}", action=RuleAction.DENY,
                condition=Expression(field="temp", operator=ComparisonOperator.LTE, value=value),
                domain_extensions={"knowledge": {"rule_type": "critical_limit"}})
    return Proposal(proposal_id=f"haccp:{rule_id}", kind="rule", rule=rule, status=ACCEPTED, confidence=0.9)


async def main():
    db = DbStore(backend="sqlite", sqlite_path=SQLITE)
    store = DbProposalStore(db, tenant_id=TENANT)
    if AFTER_CUT:
        for row in await store.list(PACK):
            if row.proposal.kind == "link" and row.proposal.link["relation"] == "conflicting" and row.status != "proposed":
                await store.record(PACK, row.proposal.model_copy(update={"status": ACCEPTED}))
        print("conflict links put back to accepted")
        await db.dispose()
        return
    links = [
        # two conflicts, decided: they form the contradiction queue
        decided(link_proposal(TAXONOMY, left=A + "cooking_temp", right=B + "cooking_temp", relation="conflicting", conflict_type="limit_conflict",
                              confidence=0.93, reasoning="165 against 155 degrees for the same step", strength=3)),
        decided(link_proposal(TAXONOMY, left=A + "discard_batch", right=B + "cooling_time", relation="conflicting", conflict_type="limit_conflict",
                              confidence=0.55, reasoning="a discard limit and a cooling window disagree", strength=1)),
        # the reissue's rules joined to pack A's, for the impact analysis (discard_batch has no counterpart: it reads as removed)
        decided(link_proposal(TAXONOMY, left=A + "cooking_temp", right=R + "cooking_temp", relation="duplicate", confidence=0.99)),
        decided(link_proposal(TAXONOMY, left=A + "temp_log", right=R + "temp_log", relation="duplicate", confidence=0.99)),
        # a merge-role match, decided
        decided(link_proposal(TAXONOMY, left=A + "temp_log", right=B + "temp_log", relation="duplicate", confidence=0.97, reasoning="same log rule")),
        # one still waiting for a person: not in a match version until decided
        link_proposal(TAXONOMY, left=A + "temp_log", right=B + "cooling_time", relation="conflicting", conflict_type="limit_conflict",
                      confidence=0.4, reasoning="a weak guess for a person to rule on"),
    ]
    for link in links:
        await store.record(PACK, link)
    # The reissue the impact analysis reads: the cooking limit changed, the log did not, one rule is new.
    rows = [rule_proposal("cooking_temp", 170), rule_proposal("temp_log", 5), rule_proposal("cooling_time", 120)]
    await store.put_set(ProposalSet(set_id="set_" + RUN, pack_id=PACK, vocabulary_version="1", run_id=RUN, representation="jtbd", proposals=rows))
    print("filed", len(links), "links and", len(rows), "rule proposals for", PACK, "as tenant", TENANT)
    await db.dispose()


asyncio.run(main())
