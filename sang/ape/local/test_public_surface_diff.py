"""Tests for public_surface_diff: signature and OpenAPI judgments.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>
"""

import ast

import public_surface_diff as p


def _sig(src: str) -> dict:
    return p._signature(ast.parse(src).body[0])


def test_a_new_optional_parameter_is_not_a_break_and_a_removed_one_is():
    assert p._signature_change(_sig("def f(a): ..."), _sig("def f(a, b=1): ...")) is None
    assert "removed" in p._signature_change(_sig("def f(a, b): ..."), _sig("def f(a): ..."))
    assert p._signature_change(_sig("def f(a, **kw): ..."), _sig("def f(a, **kw): ...")) is None


def test_required_default_and_order_changes_are_reported():
    assert "new required" in p._signature_change(_sig("def f(a): ..."), _sig("def f(a, b): ..."))
    assert "became required" in p._signature_change(_sig("def f(a=1): ..."), _sig("def f(a): ..."))
    assert "default changed" in p._signature_change(_sig("def f(a=1): ..."), _sig("def f(a=2): ..."))
    assert "order" in p._signature_change(_sig("def f(a, b): ..."), _sig("def f(b, a): ..."))


def test_the_spec_diff_reports_removed_paths_properties_required_and_enum_values():
    old = {"paths": {"/a": {"get": {}, "post": {}}, "/b": {"get": {}}},
           "components": {"schemas": {"S": {"properties": {"x": {"type": "string"}, "y": {"enum": ["p", "q"]}}, "required": []}}}}
    new = {"paths": {"/a": {"get": {}}},
           "components": {"schemas": {"S": {"properties": {"y": {"enum": ["p"]}, "z": {}}, "required": ["y"]}}}}

    report = p.api_report(old, new)

    assert set(report["API REMOVED"]) == {"path /b", "operation POST /a", "property S.x"}
    assert any("became required" in line for line in report["API CHANGED"])
    assert any("lost" in line for line in report["API CHANGED"])
    assert p.api_report(old, None) == {}


def test_private_slots_and_methods_of_a_public_class_are_collected():
    fn = ast.parse("class C:\n    def m(self):\n        self._slot: int | None = None\n        self.public = 1\n        self.__dunder = 2\n").body[0].body[0]

    assert p._self_attributes(fn) == {"_slot"}
