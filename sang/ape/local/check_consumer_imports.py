"""Fails when a name a sibling repository imports from jazzx_sdk no longer resolves in this tree.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

    python scripts/local/check_consumer_imports.py [--root DIR] [--repos a,b,c] [--src DIR]

An AST pass over every tracked ``.py`` of each consumer (default juno, assistant, macer, jazzx-assistant, jaci, k9, under the
parent of this checkout, or ``--src``) collecting ``from jazzx_sdk.x import name`` and ``import jazzx_sdk.x``. Each module is
looked up as ``x.py`` or ``x/__init__.py`` under ``--root`` (default: the current checkout), each name as a top-level
definition, assignment, import or ``__all__`` entry of that module, or as a submodule. Nothing is imported, so the check runs
without the SDK's dependencies and in a push range with a half-moved tree. A name removed or moved by the range is unresolved
and exits 1; a consumer repository that is not checked out is skipped with a note. ``JAPES_SKIP_CONSUMER_IMPORTS=1`` skips.

A module with a module-level ``__getattr__`` serves its string constants lazily, so those count as names.

Limits: a module that does ``from x import *`` resolves any name it could re-export (reported as "star" in ``--verbose``); a
dynamic import is not seen; a consumer on another branch than its checkout is not covered.
"""

from __future__ import annotations

import argparse
import ast
import os
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

PACKAGE = "jazzx_sdk"
DEFAULT_CONSUMERS = ("juno", "assistant", "macer", "jazzx-assistant", "jaci", "k9")
SKIP_DIRS = {".venv", "venv", "node_modules", ".git", "__pycache__", "site-packages", ".tox", "build", "dist"}
EXIT_UNRESOLVED = 1
EXIT_CANNOT_CHECK = 2


def _tracked_python(repo: Path) -> list[Path]:
    """Tracked ``.py`` files when the repository is git, else a walk that skips virtualenvs."""
    out = subprocess.run(["git", "-C", str(repo), "ls-files", "*.py"], capture_output=True, text=True)
    if out.returncode == 0 and out.stdout.strip():
        return [repo / line for line in out.stdout.splitlines()]
    return [p for p in repo.rglob("*.py") if not SKIP_DIRS.intersection(p.parts)]


def collect_imports(repo: Path) -> dict[tuple[str, str | None], list[str]]:
    """``(module, name or None)`` -> ``file:line`` sites, for every jazzx_sdk import in ``repo``."""
    found: dict[tuple[str, str | None], list[str]] = defaultdict(list)
    for path in _tracked_python(repo):
        try:
            tree = ast.parse(path.read_text(encoding="utf-8"))
        except (SyntaxError, UnicodeDecodeError, OSError):
            continue
        where = path.relative_to(repo)
        for node in ast.walk(tree):
            if isinstance(node, ast.ImportFrom) and node.level == 0 and node.module \
                    and (node.module == PACKAGE or node.module.startswith(PACKAGE + ".")):
                for alias in node.names:
                    found[(node.module, alias.name)].append(f"{where}:{node.lineno}")
            elif isinstance(node, ast.Import):
                for alias in node.names:
                    if alias.name == PACKAGE or alias.name.startswith(PACKAGE + "."):
                        found[(alias.name, None)].append(f"{where}:{node.lineno}")
    return found


class Tree:
    """The SDK tree under ``root``: module lookup and the names a module defines or re-exports."""

    def __init__(self, root: Path) -> None:
        self.root = root
        self._names: dict[Path, tuple[set[str], bool]] = {}

    def module_file(self, module: str) -> Path | None:
        base = self.root.joinpath(*module.split("."))
        for candidate in (base.with_suffix(".py"), base / "__init__.py"):
            if candidate.is_file():
                return candidate
        return None

    def names(self, path: Path) -> tuple[set[str], bool]:
        """Top-level names of a module and whether it star-imports (so any name may be re-exported)."""
        if path not in self._names:
            names: set[str] = set()
            star = False
            for node in ast.parse(path.read_text(encoding="utf-8")).body:
                if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                    names.add(node.name)
                elif isinstance(node, (ast.Assign, ast.AnnAssign)):
                    for target in node.targets if isinstance(node, ast.Assign) else [node.target]:
                        names.update(n.id for n in ast.walk(target) if isinstance(n, ast.Name))
                        if isinstance(target, ast.Name) and target.id == "__all__" and node.value is not None:
                            names.update(c.value for c in ast.walk(node.value)
                                         if isinstance(c, ast.Constant) and isinstance(c.value, str))
                elif isinstance(node, (ast.Import, ast.ImportFrom)):
                    for alias in node.names:
                        if alias.name == "*":
                            star = True
                        else:
                            names.add((alias.asname or alias.name).split(".")[0])
                elif isinstance(node, (ast.If, ast.Try)):
                    for inner in ast.walk(node):
                        if isinstance(inner, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                            names.add(inner.name)
                        elif isinstance(inner, ast.Name) and isinstance(inner.ctx, ast.Store):
                            names.add(inner.id)
                        elif isinstance(inner, (ast.Import, ast.ImportFrom)):
                            names.update((a.asname or a.name).split(".")[0] for a in inner.names if a.name != "*")
            if "__getattr__" in names:
                # A lazy re-export table: the names a module serves on demand are string constants of the module.
                names.update(c.value for c in ast.walk(ast.parse(path.read_text(encoding="utf-8")))
                             if isinstance(c, ast.Constant) and isinstance(c.value, str) and c.value.isidentifier())
            self._names[path] = (names, star)
        return self._names[path]

    def resolves(self, module: str, name: str | None) -> bool:
        path = self.module_file(module)
        if path is None:
            return False
        if name is None:
            return True
        names, star = self.names(path)
        if name in names or star:
            return True
        return self.module_file(f"{module}.{name}") is not None


def check(root: Path, src: Path, repos: tuple[str, ...]) -> tuple[list[str], list[str], int]:
    """Unresolved import lines, notes about skipped repositories, and the number of distinct imports checked."""
    tree = Tree(root)
    failures: list[str] = []
    notes: list[str] = []
    seen: set[tuple[str, str | None]] = set()
    for repo_name in repos:
        repo = src / repo_name
        if not repo.is_dir():
            notes.append(f"{repo_name}: not checked out under {src}, skipped")
            continue
        for (module, name), sites in sorted(collect_imports(repo).items(), key=lambda kv: (kv[0][0], kv[0][1] or "")):
            seen.add((module, name))
            if not tree.resolves(module, name):
                target = f"{module}.{name}" if name else module
                failures.append(f"{repo_name}: {target} is not in this tree ({', '.join(sites[:3])}"
                                f"{' ...' if len(sites) > 3 else ''})")
    return failures, notes, len(seen)


def main() -> int:
    if os.environ.get("JAPES_SKIP_CONSUMER_IMPORTS") == "1":
        print("consumer imports: skipped (JAPES_SKIP_CONSUMER_IMPORTS=1)")
        return 0
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=".", help="the checkout to resolve against (default: the current directory)")
    parser.add_argument("--src", default=None, help="directory holding the consumer repositories (default: parent of --root)")
    parser.add_argument("--repos", default=",".join(DEFAULT_CONSUMERS))
    args = parser.parse_args()
    root = Path(args.root).resolve()
    if not (root / PACKAGE).is_dir():
        print(f"consumer imports: no {PACKAGE}/ under {root}", file=sys.stderr)
        return EXIT_CANNOT_CHECK
    src = Path(args.src).resolve() if args.src else root.parent
    failures, notes, checked = check(root, src, tuple(r for r in args.repos.split(",") if r))
    for note in notes:
        print(f"  note  {note}")
    if failures:
        print(f"consumer imports: {len(failures)} of {checked} distinct imports no longer resolve; a consumer on the previous "
              "release breaks on upgrade unless an alias or a guide line says otherwise:")
        for line in failures:
            print(f"  FAIL  {line}")
        return EXIT_UNRESOLVED
    print(f"consumer imports: {checked} distinct imports across the consumers, all resolve")
    return 0


if __name__ == "__main__":
    sys.exit(main())
