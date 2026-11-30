# Findings weighed and closed with no intent to fix; one `path :: slug` per line.

# The owner placed the Knowledge Hub contract suite in tests/contracts (a folder of its own, named by the 2.8.1 brief), and the call baseline beside it; blast radius is test layout only.
tests/contracts/test_kh_contract.py :: contract-tests-outside-area-folder

# 409 from the demos router now also means "try again"; the replay's "nothing recorded" 409 keeps its own detail text, and the upgrade guide tells clients to read it. Blast radius: the demo routes only.
plato/api/demos.py :: demo-409-two-meanings
