# jeio-poc's japes harness against japes 2.7.8

Author: Virendra Mehta. Read-only survey of `/Users/sangit/src/jeio-poc` (commit `97a26a0`, author Dheeraj-Jazzx) against `v278` (`41ec407d`). jeio-poc pins japes `061b29ad` (2.6.4) with the `mcp` extra. Nothing was installed, run or edited on either side: every statement below comes from reading source and diffs, and says so where it is a guess.

Files read: `src/runtime/harness/{japes,definitions,kagent}.py`, `src/runtime/flows/orchestrate.py`, `examples/definitions/planner.json`, `examples/teams/customer-ops.json`, `docs/PLATFORM_SDK.md`; on our side the diffs of the four consumed modules from `061b29ad` to `HEAD`, `jazzx_sdk/clients/_header_hooks.py`, `jazzx_sdk/processes/{temporal,reader,spec}.py` and the 2.8.0 supervision plan.

## 1. Every jazzx_sdk symbol it uses

The harness uses four symbols, all in `harness/japes.py`; `definitions.py` uses `AgentDefinition` again for validation only; `kagent.py` reaches japes only through `load_spec` and `run_spec`.

| Symbol (deep import) | At 2.7.8 | What changed since 2.6.4 |
|---|---|---|
| `agents.definition_store.AgentDefinition` | Present; `git diff 061b29ad HEAD` on the file is empty. `model_validate`, `.backend`, `.spec`, `.name` all as before. | Nothing. |
| `agents.interactive.spec.InteractiveAgentSpec` | Present; `model_validate` of an old JSON still works, every new field has a default. | Added: `processes` (a list of `ProcessSpec`, each giving `start_<name>` and `<name>_status` tools), `max_questions`, `rerun_approved`, `guidance_mode`, `lifecycle.gate.model`, ground-source `max_attempts`, preliminary `dedupe`; `from_profile` reads `processes.yaml`. |
| `agents.interactive.agent.InteractiveAgent` | Present. Constructor still `(spec, *, agents, ...)`, keyword-only, with more optional keywords. `respond(messages, scope=, session_id=, persist=)` still takes those names with the same meaning. | `respond` and `respond_stream` gained `context=` and `run_config=` (appended after `persona_suffix`); `persona_suffix` may now be a callable; `respond_stream(on_event=)`; per-turn question desk sized by `max_questions`; a carried card reply returns early when `interaction` is on; server-side rerun of approved calls (needs a host `ReplayStore` plus tenant and conversation keys in `scope`). |
| `agents.service.AgentExecutionService` | Present. `AgentExecutionService(default_model=...)` still valid (the constructor also takes `llm_manager`). | `run()` first awaits `prepare_gateway_route()`; the OpenAI and Anthropic providers are rebuilt when the gateway route flips; Claude goes through the AI Gateway provider when the route flag is on; a `fireworks/...` or `accounts/...` id is no longer inferred as OpenAI or Anthropic; results carry `flex_downgraded` and `tier_unconfirmed`. |

Cross-cutting changes that touch these paths, none of which change a signature the harness calls: model cards and input-only embedding rows (`ModelCard.kind`, `list_model_cards` is chat-only by default, `LLMManager.embed`), per-call `request_headers=` and the fail-closed `RequestIdentityError` (Kernel clients, Kernel admin, embeddings, the Temporal launcher), served tenants and scope claims (Plato and server layer), the AI Gateway route, and Fireworks and flex tiers.

## 2. What breaks, what changes silently, what it would gain

**Breaks.** Nothing found by reading. Every imported name exists, the constructor and `respond` calls use only keywords that still exist with the same meaning, and `AgentDefinition.model_validate` takes the same fields. Not verified: an install of 2.7.8 into jeio-poc's environment and a test run (out of scope for a read-only pass). The `mcp` extra the pin names still exists, and openai-agents' floor in the lock moved only within its own constraint (`>=0.22.0`).

**Silent changes** (behavior differs with no error):

- A Claude model with the gateway route on now runs through the gateway provider, not the native Anthropic one. jeio-poc's egress model (the actor reaches only its model, tools and the controller) makes this matter: the route is an environment flag the harness does not set or inspect.
- `fireworks/...` ids now resolve to no provider by inference. A definition that names one needs the explicit provider on the service, which the harness never passes (it sets only `default_model` from `HARNESS_DEFAULT_MODEL`).
- A spec that declares `processes` gains `start_<name>` and `<name>_status` tools, and the harness passes no process launchers. What `InteractiveAgent` does when the tools are called with no backend wired was not traced; treat it as unverified before shipping a definition that uses `processes`.
- `InteractiveResponse` JSON may carry more keys than at 2.6.4 (the harness dumps the whole model with `exclude_none`); `kagent.py` reads only `answer` and `output`, so it is tolerant.
- `run_spec` builds a new `AgentExecutionService` and `InteractiveAgent` on every turn and passes no `store`, so japes keeps no history. `persist=bool(session_id)` has no effect without a store; the kagent executor keeps its own history dict per A2A context. This is unchanged since 2.6.4.

**Gains from moving.**

- `context=` and `run_config=` on `respond` (2.7.7): the harness could pass a host context carrying the caller's identity and trace to tools and hooks. It has no seam for identity today: `scope` is passed through verbatim from the run input.
- `respond_stream(on_event=)`: the kagent executor emits WORKING and then one final artifact. Streaming would let it forward text deltas as A2A status updates.
- Per-call `request_headers=` and the fail-closed hook apply to `KernelClient`, Kernel admin, embeddings and the Temporal launcher. There is no `request_headers` argument on `respond`, so an agent turn's own model calls carry none; identity for those comes from the client layer's provider. Moving gains headers only for Kernel and process calls made from a tool, not for the turn itself.
- `TemporalLauncher` (client only): a spec's `processes:` entry with a Temporal backend can start a jeio-poc flow as a tool, with the workflow id as the idempotency key and `<workflow id>@<first run id>` as the instance id. Fit to check: the launcher sends one JSON dict as the single argument, and jeio-poc flows take a dataclass input through `platform_sdk`; whether that deserializes as one dict was not tested.
- Process reads: `ProcessReader` has `history`, `definition` and `steps`, with Conductor and Flowable backends and no Temporal reader. jeio-poc's strength is its recorded steps; they are not readable through `ProcessReader`.
- Model cards and the corrected provider handling, the gateway route and flex or Fireworks tier accounting come for free on the agent path.

## 3. A documented harness entrypoint so a host does not deep-import

What already exists, checked in `jazzx_sdk/agents/__init__.py`:

- Eager exports: `AgentDefinition`, `AgentDefinitionStore`, `InProcessAgentDefinitionStore`, `AgentExecutionService`.
- Lazy exports (the module `__getattr__`): `InteractiveAgent`, `InteractiveAgentSpec`, `build_interactive_agent`, `CompactionPolicy` and the conversation stores.
- `build_interactive_agent(spec, *, fabric, llm_manager, tools, guardrails, **extra)` wires an `AgentExecutionService`.

So the four deep imports are unnecessary today: `from jazzx_sdk.agents import AgentDefinition, AgentExecutionService, InteractiveAgent, InteractiveAgentSpec` resolves all four. `docs/DOMAIN_PACK_QUICKSTART.md` mentions `build_interactive_agent` or the package import; no guide names the host-turn shape.

What a host actually repeats is the glue in `harness/japes.py`: accept a definition (`AgentDefinition` JSON with `backend: "japes"`, or a bare spec), reject a non-japes backend, normalize `message` or `messages`, run one turn with `scope`, `session_id` and `persist`, and dump the response as JSON.

Sketch, not built. Candidate home `jazzx_sdk/agents/interactive/turn.py` (the interactive package holds `factory.py`, `session.py`, `response.py`), exported through the existing lazy list in `agents/__init__.py` (the agents package already uses lazy exports for the interactive subsystem; the empty-`__init__` rule is the pipelines' rule):

```python
def load_spec(definition: str | dict | AgentDefinition | InteractiveAgentSpec) -> InteractiveAgentSpec:
    """A spec from an AgentDefinition (japes backend only), a bare spec, or their JSON."""

async def run_turn(spec, turn_input: dict, *, agents=None, default_model=None, **agent_kwargs) -> InteractiveResponse:
    """One turn: `message` or `messages`, optional `scope`, `session_id`, `context`, `run_config`."""
```

Both are thin over `build_interactive_agent`; the typed refusals (non-japes backend, no message) would be `AuthoredValueError`-style errors a host maps to its own non-retryable class. Names stay consumer-neutral: no host or customer words, no kagent or Substrate types. A guide entry in `docs/` would carry the input and output shapes.

## 4. Overlap with our plans

jeio-poc's `orchestrate` flow, per team round: the planner agent (one more japes definition) returns one JSON action; code validates it (`call` or `finish` with an answer, member in the team, not already called, rounds left, non-empty message); an invalid action is fed back to the planner as history; a valid `call` goes to an agent (over kagent) or to a sub-team as a child flow. Temporal records each step, so a crash resumes mid-loop without asking anyone again. Allowed members and the round limit are enforced in code, not in the prompt.

Our 2.8.0 supervision plan (Phase 2): a coordinator is a co-worker cast in a role, an `InteractiveAgentSpec` or pipeline whose cells are `plan`, `assign`, `replan`, `request_review`, `escalate`, `approve_routine`; the code rules are that the coordinator cannot hold a protected cell, and every work item has an owner and a next step inside that owner's authority. The plan's open question is pipeline or agent, defaulting to a pipeline for queue and portfolio coordinators and an agent for the case coordinator. The plan validates a work plan; jeio-poc validates one action per round. They are the same idea at different grain, not the same object.

| | jeio-poc | us |
|---|---|---|
| Runs today | Yes, with durable replay | Plan only (2.8.0) |
| Validation | Member known, not repeated, rounds left; no authority notion | Owner, next step inside the owner's earned cells, protected cells excluded, maker-checker |
| Planner output | Free text parsed from the first `{` to the last `}`; invalid replies fed back | Can use `output_schema` on `respond` (exists today) |
| Nesting | Sub-team as a child flow | Pipelines on the Conductor; no team nesting in the plan |
| Audit | The workflow history | Canonical events, supersession, forum records |
| Processes | One engine | Conductor, Flowable and Temporal launchers behind one protocol |

Where jeio-poc is ahead: a running, replayable loop; nested teams as child flows; and the validate-then-feed-back step as a small pure function.

Where we are ahead: an authority model (earned cells, protected cells, maker-checker), audit records, three process backends behind one protocol, structured output for the planner's reply, and per-call identity.

Absorb: the per-round `validate(action, members, called, rounds_left) -> action or reason` shape as the deterministic check a coordinator's planning step runs, with the reason fed back to the planner (a pure function, tested without a model). Take it into Phase 2's coordinator, with our authority checks added to the same function.

Leave alone: the Temporal step-replay loop and kagent hosting. They are runtime concerns; our contribution is the launcher client, so a jeio-poc flow can be started by a spec's `processes:` entry rather than re-implemented.

## Open items

- No install or test run of 2.7.8 inside jeio-poc; a compatibility run belongs to whoever owns that repo.
- What an agent does when a `processes` tool is called with no launcher wired.
- Whether a `platform_sdk` dataclass input deserializes through `TemporalLauncher`'s one-JSON-dict argument.
- Whether jeio-poc's pin move needs a lock refresh beyond the commit (its `uv.lock` pins the old commit).
