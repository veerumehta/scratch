# Import paths moved in 2.7.8: consumer survey

Read-only survey, 2026-11-27, against japes `plato` (4497c8d7). Nothing was edited in any repository.

## Verdict

No sibling repository imports any of the old paths, uses `RetryConfig` or `RetryStrategy` from `jazzx_sdk.llm`, reaches the private provider slots on `AgentExecutionService`, or calls `estimate_cost` on a provider. No consumer breaks, so no one-release alias modules are needed for these paths (`docs/ARCHITECTURE.md` already allows a move with no outside import sites to go without an alias).

## Method

1. Text grep of `*.py`, `*.toml`, `*.md`, `*.yaml`, `*.yml` in eval-service, kernel, juno, knowledge_hub, assistant, macer and jazzx-assistant (virtualenvs, `node_modules`, `.git` excluded) for the old module paths, `RetryConfig`, `RetryStrategy`, the four private slot names and `estimate_cost`.
2. An AST pass over the same repositories collecting every `from jazzx_sdk... import name` and `import jazzx_sdk...`, then importing each module and name against the plato tree: 117 distinct imports, 0 unresolved. This also catches the package-level names (`from jazzx_sdk.pack.catalog import X`) a text grep on module names would miss.

## Per repository

| Repository | Imports jazzx_sdk | Old path hits | Verdict |
|---|---|---|---|
| eval-service | none | none | not a consumer |
| kernel | none | none | not a consumer (three grep hits are test names containing `anthropic_provider` and `openai_provider` words) |
| knowledge_hub | none | none | not a consumer |
| juno | `clients`, `client_layer`, `agents.models`, `agents.interactive`, `agents.run_kit` | none | does not break |
| assistant | `clients`, `agents.interactive`, `streaming`, `scope_claims`, `authority`, `pipelines.chat.engine` | none | does not break |
| macer | `clients`, `llm.model_identity`, `llm.gateway.route`, `llm.gateway.common`, `agents.fireworks`, `llm` (`cost`), `handlers`, top-level names | none (see below) | does not break |
| jazzx-assistant | `streaming`, `agents`, `fabric`, `clients`, `llm.cost`, `llm.manager`, `server` (`ServerSettings`), `runtime`, `queue`, `tools`, top-level names | none | does not break |

Look-alikes that are not hits:

- `macer/src/macer/runtime/config/settings.py:279` defines its own `RetryConfig(Section)`, unrelated to `jazzx_sdk.llm.RetryConfig`; `macer/tests/runtime/test_retry.py:154` is a test class name.
- `macer/src/macer/agents/__init__.py:18` and `macer/tests/test_fireworks_model.py:13` import `jazzx_sdk.agents.fireworks` (`FireworksModel`, `fireworks_client`), which did not move.
- `jazzx_sdk.server` (`ServerSettings`) at `jazzx-assistant/src/jazzx_assistant/ingress/server/app.py:16` is the package name, not one of the moved submodules.

## Per old path

| Old path (2.7.7) | Importer | Breaks |
|---|---|---|
| `jazzx_sdk.server.{governed_http,prefix,sse,gates,settings_api,eval_api,feedback_api}` and the rest of the 83 `server` moves | none | no |
| `jazzx_sdk.pack.{catalog*,lint*,rule_*,document_*,guidelines*,jtbd_*,correction*}` | none | no |
| `jazzx_sdk.evaluation.{experiments,experiments_db}` | none | no |
| `jazzx_sdk.agents.{anthropic_*,gemini_*,openai_provider}` | none | no |
| `jazzx_sdk.{backend_names,introspection,tenant_directory}` | none | no |
| `RetryConfig`, `RetryStrategy` from `jazzx_sdk.llm` | none | no |
| `AgentExecutionService._openai_provider`, `_anthropic_provider`, `_gemini_provider`, `_make_anthropic_provider` | none | no |
| `estimate_cost` on a provider | none | no |

## Limits

- Only the local checkouts under `/Users/sangit/src/<name>` were read, at their current branches. A consumer on another branch, a vendored copy, or a repository not listed is not covered.
- A dynamic import (a module name built at run time) would not show in either pass; the text grep found no such string for these paths.
- The survey says nothing about behavior changes for importers of names that did not move (the Fireworks refusal, per-request `cost_usd`); those are in the upgrade guide.
