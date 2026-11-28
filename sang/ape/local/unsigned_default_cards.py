"""Lists the provider default models whose model card has no reviewer or review date, at a git revision.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

    python scripts/local/unsigned_default_cards.py [REV]       (default: HEAD)

Reads ``PROVIDER_DEFAULT_MODEL`` from ``jazzx_sdk/llm/config.py`` and each card's ``provenance`` from
``jazzx_sdk/llm/model_data.json`` with ``git show`` (nothing is imported). A default model is unsigned when its card is missing or
``reviewed_by`` or ``reviewed_on`` is empty. Prints one line per unsigned default and nothing when all are signed; the reviewer
is given the list as input. Exit 0 always (2 when the revision cannot be read).
"""

from __future__ import annotations

import ast
import json
import subprocess
import sys

CONFIG = "jazzx_sdk/llm/config.py"
CARDS = "jazzx_sdk/llm/model_data.json"
#: Service-tier alias prefixes ``parse_model_tier`` strips from a default's model id.
TIER_PREFIXES = ("flex_", "priority_", "batch_")
EXIT_BAD_REVISION = 2


def _show(rev: str, path: str) -> str | None:
    result = subprocess.run(["git", "show", f"{rev}:{path}"], capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else None


def defaults(source: str) -> dict[str, str]:
    for node in ast.parse(source).body:
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == "PROVIDER_DEFAULT_MODEL" for t in node.targets):
            return ast.literal_eval(node.value)
    return {}


def bare_model(model: str) -> str:
    for prefix in TIER_PREFIXES:
        if model.startswith(prefix):
            return model[len(prefix):]
    return model


def unsigned(rev: str) -> list[str] | None:
    config, cards = _show(rev, CONFIG), _show(rev, CARDS)
    if config is None or cards is None:
        return None
    models = json.loads(cards).get("models", {})
    lines = []
    for provider, model in defaults(config).items():
        provenance = models.get(bare_model(model), {}).get("provenance", {})
        if not (provenance.get("reviewed_by") and provenance.get("reviewed_on")):
            lines.append(f"{provider}: default model {bare_model(model)} (jazzx_sdk/llm/config.py) has an unsigned card: "
                         f"reviewed_by={provenance.get('reviewed_by', '')!r} reviewed_on={provenance.get('reviewed_on', '')!r}")
    return lines


def main() -> int:
    rev = sys.argv[1] if len(sys.argv) > 1 else "HEAD"
    lines = unsigned(rev)
    if lines is None:
        print(f"unsigned default cards: cannot read {CONFIG} or {CARDS} at {rev}", file=sys.stderr)
        return EXIT_BAD_REVISION
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
