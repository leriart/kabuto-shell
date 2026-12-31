"""Precedencia y operaciones de la calculadora del lanzador (Calculator.js)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CALCULATOR = REPOSITORY_ROOT / "modules" / "appmenu" / "Calculator.js"


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _compute(expressions: list[str]) -> dict[str, object]:
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = {{}};
vm.runInNewContext(fs.readFileSync({json.dumps(str(CALCULATOR))}, "utf8"), ctx);
const input = {json.dumps(expressions)};
const out = {{}};
for (const expression of input)
  out[expression] = ctx.compute(expression);
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_unary_minus_has_lower_precedence_than_power() -> None:
    data = _compute([
        "-2^2",
        "-(2^2)",
        "(-2)^2",
        "2^3^2",
        "2^-2",
        "-2^-2",
        "-2^3^2",
        "2*-3",
        "-2*3",
    ])

    assert data["-2^2"]["value"] == -4
    assert data["-2^2"]["text"] == "-4"
    assert data["-(2^2)"]["value"] == -4
    assert data["(-2)^2"]["value"] == 4
    # La potencia es asociativa por la derecha.
    assert data["2^3^2"]["value"] == 512
    assert data["2^-2"]["value"] == 0.25
    assert data["-2^-2"]["value"] == -0.25
    assert data["-2^3^2"]["value"] == -512
    assert data["2*-3"]["value"] == -6
    assert data["-2*3"]["value"] == -6


def test_existing_arithmetic_and_errors_still_work() -> None:
    data = _compute([
        "2+3*4",
        "50%",
        "-50%",
        "10/4",
        "1/0",
        "2^",
        "(",
    ])

    assert data["2+3*4"]["value"] == 14
    assert data["50%"]["value"] == 0.5
    assert data["-50%"]["value"] == -0.5
    assert data["10/4"]["value"] == 2.5
    assert data["1/0"]["ok"] is False
    assert data["2^"]["ok"] is False
    assert data["("]["ok"] is False
