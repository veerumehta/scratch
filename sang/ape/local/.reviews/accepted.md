# Findings weighed and closed without a fix (the review loop does not report these again)

Each entry is `path :: slug` as the review names it, then why it stands. A finding with an intent to fix is a `TODO(slug)` in the file instead.

## 2.7.9

- `tests/plato_client/test_client_asks.py :: new-folder-beside-existing-area` -- the user asked for new Plato client tests in `tests/plato_client/` rather than the flat root; `tests/jazzx_plato_client/` does not exist and the older `test_plato_client_*.py` files stay where they are. Blast radius: where one test file lives.
- `tests/pipelines/document/test_prose_vocabulary_budget.py :: env-zero-clamped-file-zero-refused` -- the two behaviors are the two readers' own contracts (`env_int(floor=1)` clamps a bad environment value, the pack file's `ge=1` field refuses a bad authored one); the test pins both on purpose. Blast radius: that test file.
- `jazzx_sdk/clients/mocks.py :: workspace-writes-reach-base (get_entity)` -- `MockKnowledgeHubClient.get_entity(collection_id, name)` answers fabricated content and never read the entity store, so there is no stored row to map to a copy. The other methods the finding named (delete-all, delete-collection, listing, `in_workspace`) are fixed. Blast radius: the mock's fabricated `get_entity`.
