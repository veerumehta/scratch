"""Pytest plugin for the pre-push suite run: print each failing test's id the moment it fails.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

`pytest -q -rfs` names the failures only in its closing summary, after the whole run (about 17
minutes). This prints one `FAILED <test id> (<phase>)` line as each test fails, so a push can be
judged while the suite is still running; the closing summary is unchanged.

Loaded with `-p prepush_failures`, with this directory on PYTHONPATH (pre_push_check.sh does both).
"""

from __future__ import annotations

import pytest

_PHASES = ("setup", "call", "teardown")


@pytest.hookimpl(trylast=True)
def pytest_runtest_logreport(report: pytest.TestReport) -> None:
    """Write the failing test's id on its own line, between the progress dots."""
    if not report.failed or report.when not in _PHASES:
        return
    terminal = _TERMINAL.get("reporter")
    if terminal is None:
        return
    terminal.write_line("")
    terminal.write_line(f"FAILED {report.nodeid} ({report.when})", red=True, bold=True)


_TERMINAL: dict[str, object] = {}


def pytest_sessionstart(session: pytest.Session) -> None:
    """Keep the terminal reporter for the hook above (it is registered after configure)."""
    _TERMINAL["reporter"] = session.config.pluginmanager.get_plugin("terminalreporter")
