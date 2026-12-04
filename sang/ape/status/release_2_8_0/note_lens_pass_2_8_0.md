# Lens pass on 2.8.0 (opus-xrepo, 2026-11-29)

Range: origin/plato abc53fc4 to v280 795fc8eb. Tools: the public-surface diff script (read-only), imports run against the v280 worktree, grep of the sibling repos' checkouts (jaci, k9, macer, jazzx-assistant and its JAPES-V2-12112026 branch, jeio-poc, kernel-lab, assistant, juno, eval-service).

## Public surface

- Ten module files removed under `jazzx_sdk/evaluation`: nine flat scorer modules are gone with no alias (the guide says so and lists the new paths, held by a test); `scorers` is now a package and still imports.
- `jazzx_plato_client.client.PlatoError` and `.retryable` moved to `jazzx_plato_client.errors`; `from jazzx_plato_client import PlatoError` and `from jazzx_plato_client.client import PlatoError` both still work.
- Nine signature changes, all additive keyword-only parameters with defaults: `read_ontology(import_map)`, `ProposalStore.record(only_if_status)` (three implementations), `ProseSettings.components(document_kinds)`, `authoring_service(llm_for, strict, auth)`, `PolicyExtractionService.submit(layers, document_kinds)`, `default_components(knowledge)`, `create_vocabulary_review_router(layer_writable_for, layer_tier_for)`. No positional shift.

## Consumer import check

No sibling checkout imports a removed scorer module, and none implements `ProposalStore`. jaci's client imports (`PlatoClient`, `PlatoError`, `ASSISTANT_ENTITY`, `TURN_METADATA_KEY`, `turn_feedback`, `packs`) all resolve at the v280 tip.

## Guide against the surface

Named in the guide: `import_map`, `document_kinds`, `PlatoError`, the scorer table, ids, typed rules, the rolling-deploy rule.
Not named: `ProposalStore.record(only_if_status)` (a custom store that does not accept the keyword fails in the T11 matching and version paths, which pass it), `layer_writable_for` and `layer_tier_for`, `llm_for`, `strict` and `auth` on `authoring_service`. Additive and optional, so low; the first deserves one line (a custom ProposalStore must accept `only_if_status`).

## Result

No removed name a known host imports; nothing breaks for the checked consumers. One guide line owed (ProposalStore keyword), two optional.
