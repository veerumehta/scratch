"""What a git range removed or changed in the public surface: Python names and signatures, and the OpenAPI spec.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

    python scripts/local/public_surface_diff.py OLD NEW [--roots jazzx_sdk,plato,jazzx_plato_client] [--spec PATH] [--summary]

Run from the checkout. OLD and NEW are git revisions (a three-dot range: pass its merge base as OLD). Read-only: ``git show`` and
``git ls-tree`` only. The Python part is an AST diff of each public (no leading underscore) module-level function, class, method
and variable under the roots; the OpenAPI part diffs the spec's paths, operations, schema properties, required lists, enums and
types. Each line is a removal or a change that can break a caller:

    MODULE REMOVED    a file under a root is gone (a name inside it is reported as moved when it appears elsewhere)
    REMOVED           a public name is gone from a module that remains
    REMOVED PRIVATE   an underscore method or ``self._x`` attribute of a public class is gone from the whole tree
    MOVED             the name is gone from its module and defined in another module of the new tree
    SIGNATURE         a parameter was removed, renamed, reordered, made required, or a default changed
    API REMOVED       a path, operation, schema, or property is gone from the OpenAPI spec
    API CHANGED       a property became required, an enum lost a value, or a type changed

Additions and a new optional parameter are not reported. A package ``__init__`` re-export is not followed: a name moved to a new
module and re-exported at the old path still shows as MOVED, so the reviewer checks the old path. The reviewer accounts for each
removal (alias, deprecation, guide line, or an accepted entry with a reason); ``--summary`` prints counts only. Exit 0 always
(2 when a revision cannot be read).
"""

from __future__ import annotations

import argparse
import ast
import json
import subprocess
import sys
from collections import defaultdict

DEFAULT_ROOTS = ("jazzx_sdk", "plato", "jazzx_plato_client")
DEFAULT_SPEC = "js/plato-client/openapi/plato.openapi.json"
HTTP_METHODS = {"get", "put", "post", "delete", "options", "head", "patch", "trace"}
EXIT_BAD_REVISION = 2
MAX_LINES_PER_KIND = 400


def _git(*args: str) -> str:
    result = subprocess.run(["git", *args], capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else ""


def _python_files(rev: str, root: str) -> list[str]:
    return [f for f in _git("ls-tree", "-r", "--name-only", rev, root).splitlines() if f.endswith(".py")]


def _signature(fn: ast.FunctionDef | ast.AsyncFunctionDef) -> dict:
    a = fn.args
    positional = [x.arg for x in a.posonlyargs + a.args]
    defaults: dict[str, str] = {}
    for name, default in zip(reversed(positional), reversed(a.defaults)):
        defaults[name] = ast.unparse(default)
    keyword = [x.arg for x in a.kwonlyargs]
    for name, default in zip(keyword, a.kw_defaults):
        if default is not None:
            defaults[name] = ast.unparse(default)
    return {"positional": positional, "keyword": keyword, "defaults": defaults,
            "var_positional": a.vararg is not None, "var_keyword": a.kwarg is not None}


def _self_attributes(fn: ast.FunctionDef | ast.AsyncFunctionDef) -> set[str]:
    """Underscore attributes a method assigns on ``self`` (the private slots a host or test may reach)."""
    names: set[str] = set()
    for node in ast.walk(fn):
        targets = node.targets if isinstance(node, ast.Assign) else [node.target] if isinstance(node, ast.AnnAssign) else []
        for target in targets:
            if (isinstance(target, ast.Attribute) and isinstance(target.value, ast.Name) and target.value.id == "self"
                    and target.attr.startswith("_") and not target.attr.startswith("__")):
                names.add(target.attr)
    return names


def _surface(rev: str, path: str) -> dict[str, tuple[str, dict | None]]:
    try:
        tree = ast.parse(_git("show", f"{rev}:{path}"))
    except SyntaxError:
        return {}
    out: dict[str, tuple[str, dict | None]] = {}
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)) and not node.name.startswith("_"):
            out[node.name] = ("func", _signature(node))
        elif isinstance(node, ast.ClassDef) and not node.name.startswith("_"):
            out[node.name] = ("class", None)
            for member in node.body:
                if isinstance(member, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    if not member.name.startswith("_"):
                        out[f"{node.name}.{member.name}"] = ("func", _signature(member))
                    elif not member.name.startswith("__"):
                        out[f"{node.name}.{member.name}"] = ("private", None)
                    for attr in _self_attributes(member):
                        out.setdefault(f"{node.name}.{attr}", ("private", None))
        elif isinstance(node, (ast.Assign, ast.AnnAssign)):
            for target in node.targets if isinstance(node, ast.Assign) else [node.target]:
                if isinstance(target, ast.Name) and not target.id.startswith("_"):
                    out[target.id] = ("var", None)
    return out


def _signature_change(old: dict, new: dict) -> str | None:
    """A reason the new signature can break a call that was valid against the old, else None."""
    reasons: list[str] = []
    old_positional, new_positional = old["positional"], new["positional"]
    removed = [p for p in old_positional + old["keyword"] if p not in new_positional + new["keyword"]]
    if removed and not new["var_keyword"]:
        reasons.append(f"parameter removed or renamed: {', '.join(removed)}")
    shared = [p for p in old_positional if p in new_positional]
    if shared != [p for p in new_positional if p in old_positional]:
        reasons.append("positional order changed")
    newly_required = [p for p in new_positional + new["keyword"]
                      if p not in new["defaults"] and p not in old_positional + old["keyword"]]
    if newly_required:
        reasons.append(f"new required parameter: {', '.join(newly_required)}")
    lost_default = [p for p in old["defaults"] if p in new_positional + new["keyword"] and p not in new["defaults"]]
    if lost_default:
        reasons.append(f"parameter became required: {', '.join(lost_default)}")
    changed_default = [f"{p} {old['defaults'][p]} -> {new['defaults'][p]}" for p in old["defaults"]
                       if p in new["defaults"] and old["defaults"][p] != new["defaults"][p]]
    if changed_default:
        reasons.append(f"default changed: {'; '.join(changed_default)}")
    return "; ".join(reasons) or None


def _classify(report: dict[str, list[str]], moved: dict[tuple[str, str], int], path: str, names: list[str],
              new_defs: dict[str, list[str]], private_old: dict[str, dict]) -> None:
    """A name gone from ``path`` is MOVED when another module of the new tree defines it, else REMOVED; a private
    member (underscore method or ``self`` attribute of a public class) is REMOVED PRIVATE only when no module of the new tree
    still defines it."""
    for name in names:
        where = [p for p in new_defs.get(name, []) if p != path]
        if name in private_old.get(path, {}):
            if name not in new_defs:
                report["REMOVED PRIVATE"].append(f"{path} :: {name}")
        elif where:
            moved[(path, where[0])] += 1
        else:
            report["REMOVED"].append(f"{path} :: {name}")


def _private(surface: dict, path: str) -> dict[str, dict]:
    return {path: {name: True for name, (kind, _) in surface.items() if kind == "private"}}


def python_report(old: str, new: str, roots: tuple[str, ...]) -> dict[str, list[str]]:
    report: dict[str, list[str]] = defaultdict(list)
    new_defs: dict[str, list[str]] = defaultdict(list)
    new_surfaces: dict[str, dict] = {}
    moved: dict[tuple[str, str], int] = defaultdict(int)
    for root in roots:
        for path in _python_files(new, root):
            new_surfaces[path] = _surface(new, path)
            for name in new_surfaces[path]:
                new_defs[name].append(path)
    for root in roots:
        old_files, new_files = set(_python_files(old, root)), set(_python_files(new, root))
        for path in sorted(old_files - new_files):
            report["MODULE REMOVED"].append(path)
            before = _surface(old, path)
            _classify(report, moved, path, sorted(before), new_defs, _private(before, path))
        for path in sorted(old_files & new_files):
            before, after = _surface(old, path), new_surfaces[path]
            _classify(report, moved, path, [n for n in sorted(before) if n not in after], new_defs, _private(before, path))
            for name in sorted(before):
                if name in after and before[name][0] == "func" and after[name][0] == "func":
                    reason = _signature_change(before[name][1], after[name][1])
                    if reason:
                        report["SIGNATURE"].append(f"{path} :: {name}: {reason}")
    report["MOVED"] = [f"{old} -> {new} ({count} names)" for (old, new), count in sorted(moved.items())]
    return report


# ── OpenAPI ───────────────────────────────────────────────────────────────────

def _load_spec(rev: str, spec: str) -> dict | None:
    text = _git("show", f"{rev}:{spec}")
    try:
        return json.loads(text) if text else None
    except ValueError:
        return None


def _schema_type(schema: object) -> str:
    return json.dumps(schema, sort_keys=True) if isinstance(schema, dict) else str(schema)


def api_report(old: dict | None, new: dict | None) -> dict[str, list[str]]:
    report: dict[str, list[str]] = defaultdict(list)
    if old is None or new is None:
        return report
    old_paths, new_paths = old.get("paths", {}), new.get("paths", {})
    for path in sorted(old_paths):
        if path not in new_paths:
            report["API REMOVED"].append(f"path {path}")
            continue
        for method in sorted(m for m in old_paths[path] if m in HTTP_METHODS):
            if method not in new_paths[path]:
                report["API REMOVED"].append(f"operation {method.upper()} {path}")
    old_schemas = old.get("components", {}).get("schemas", {})
    new_schemas = new.get("components", {}).get("schemas", {})
    for name in sorted(old_schemas):
        if name not in new_schemas:
            report["API REMOVED"].append(f"schema {name}")
            continue
        before, after = old_schemas[name], new_schemas[name]
        for prop in sorted(before.get("properties", {})):
            if prop not in after.get("properties", {}):
                report["API REMOVED"].append(f"property {name}.{prop}")
            else:
                b, a = before["properties"][prop], after["properties"][prop]
                if _schema_type(b.get("type", b.get("$ref", b.get("anyOf")))) != _schema_type(a.get("type", a.get("$ref", a.get("anyOf")))):
                    report["API CHANGED"].append(f"type of {name}.{prop} changed")
        for prop in sorted(set(after.get("required", [])) - set(before.get("required", []))):
            report["API CHANGED"].append(f"{name}.{prop} became required")
        lost = sorted(set(before.get("enum", [])) - set(after.get("enum", [])))
        if lost:
            report["API CHANGED"].append(f"enum {name} lost {lost}")
        for prop, definition in before.get("properties", {}).items():
            lost = sorted(set(definition.get("enum", [])) - set(after.get("properties", {}).get(prop, {}).get("enum", definition.get("enum", []))))
            if lost:
                report["API CHANGED"].append(f"enum {name}.{prop} lost {lost}")
    return report


def render(report: dict[str, list[str]], summary: bool) -> str:
    order = ("MODULE REMOVED", "REMOVED", "REMOVED PRIVATE", "MOVED", "SIGNATURE", "API REMOVED", "API CHANGED")
    lines: list[str] = []
    for kind in order:
        items = report.get(kind, [])
        if not items:
            continue
        lines.append(f"{kind}: {len(items)}")
        if not summary:
            lines += [f"  {kind} {item}" for item in items[:MAX_LINES_PER_KIND]]
            if len(items) > MAX_LINES_PER_KIND:
                lines.append(f"  ... {len(items) - MAX_LINES_PER_KIND} more {kind} lines not shown")
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old")
    parser.add_argument("new")
    parser.add_argument("--roots", default=",".join(DEFAULT_ROOTS))
    parser.add_argument("--spec", default=DEFAULT_SPEC)
    parser.add_argument("--summary", action="store_true")
    args = parser.parse_args()
    for rev in (args.old, args.new):
        if not _git("rev-parse", "--verify", f"{rev}^{{commit}}").strip():
            print(f"public surface: cannot read revision {rev}", file=sys.stderr)
            return EXIT_BAD_REVISION
    report = python_report(args.old, args.new, tuple(r for r in args.roots.split(",") if r))
    for kind, items in api_report(_load_spec(args.old, args.spec), _load_spec(args.new, args.spec)).items():
        report[kind] += items
    text = render(report, args.summary)
    print(text if text else "public surface: no name, signature or API element removed or changed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
