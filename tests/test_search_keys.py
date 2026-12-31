"""Atajos Readline para el buscador del lanzador (idea de Noctalia)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
MODULE = REPOSITORY_ROOT / "modules" / "appmenu" / "SearchKeys.js"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_search_keys_apply_readline_movements_and_edits() -> None:
    script = f"""
const S = require({json.dumps(str(MODULE))});
const K = S.KEY;
function run(text, cursor, key, mods, start, end) {{
  const result = S.apply(text, cursor,
    start === undefined ? cursor : start,
    end === undefined ? cursor : end,
    key, mods || 0);
  return result.handled ? result : {{handled: false}};
}}
const text = "hola mundo cruel";
const out = {{
  ctrlA: run(text, 5, K.A, S.CTRL),
  ctrlE: run(text, 5, K.E, S.CTRL),
  ctrlB: run(text, 5, K.B, S.CTRL),
  ctrlF: run(text, 0, K.F, S.CTRL),
  ctrlK: run(text, 5, K.K, S.CTRL),
  ctrlU: run(text, 5, K.U, S.CTRL),
  ctrlW: run(text, 10, K.W, S.CTRL),
  ctrlH: run(text, 5, K.H, S.CTRL),
  ctrlD: run(text, 5, K.D, S.CTRL),
  ctrlBackspace: run(text, 10, K.BACKSPACE, S.CTRL),
  ctrlDelete: run(text, 5, K.DELETE, S.CTRL),
  altB: run(text, 10, K.B, S.ALT),
  altF: run(text, 0, K.F, S.ALT),
  ctrlLeft: run(text, 10, K.LEFT, S.CTRL),
  ctrlRight: run(text, 0, K.RIGHT, S.CTRL),
  selectionDelete: run(text, 5, K.D, S.CTRL, 0, 4),
  selectionKill: run(text, 5, K.K, S.CTRL, 0, 4),
  selectionU: run(text, 5, K.U, S.CTRL, 0, 4),
  plainKey: run(text, 5, K.A, 0),
  plainLeft: run(text, 5, K.LEFT, 0),
  shiftKey: run(text, 5, K.A, S.CTRL | S.SHIFT),
  metaKey: run(text, 5, K.A, S.CTRL | S.META),
  unknown: run(text, 5, K.A, S.CTRL | S.ALT)
}};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(
        [_node(), "-e", script], capture_output=True, text=True, timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)

    assert data["ctrlA"]["cursorPosition"] == 0
    assert data["ctrlE"]["cursorPosition"] == len("hola mundo cruel")
    assert data["ctrlB"]["cursorPosition"] == 4
    assert data["ctrlF"]["cursorPosition"] == 1
    assert data["ctrlK"]["text"] == "hola "
    assert data["ctrlU"]["text"] == "mundo cruel"
    assert data["ctrlW"]["text"] == "hola  cruel"
    assert data["ctrlH"]["text"] == "holamundo cruel"
    assert data["ctrlD"]["text"] == "hola undo cruel"
    assert data["ctrlBackspace"]["text"] == "hola  cruel"
    assert data["ctrlDelete"]["text"] == "hola cruel"
    assert data["altB"]["cursorPosition"] == 5
    assert data["altF"]["cursorPosition"] == 5
    assert data["ctrlLeft"]["cursorPosition"] == 5
    assert data["ctrlRight"]["cursorPosition"] == 5
    assert data["selectionDelete"]["text"] == " mundo cruel"
    assert data["selectionKill"]["text"] == " mundo cruel"
    assert data["selectionU"]["text"] == " mundo cruel"
    assert data["plainKey"] == {"handled": False}
    assert data["plainLeft"] == {"handled": False}
    assert data["shiftKey"] == {"handled": False}
    assert data["metaKey"] == {"handled": False}
    assert data["unknown"] == {"handled": False}


def test_app_menu_wires_readline_keys_into_search_input() -> None:
    menu = APP_MENU.read_text(encoding="utf-8")

    assert 'import "SearchKeys.js" as SearchKeys' in menu
    assert "SearchKeys.apply(searchInput.text," in menu
    assert "searchInput.cursorPosition, searchInput.selectionStart," in menu
    assert "searchInput.selectionEnd, event.key, event.modifiers);" in menu

    helper = menu[menu.index("function applySearchKey(event)"):]
    helper = helper[: helper.index("\n    }") + len("\n    }")]
    assert "if (!result || result.handled !== true)" in helper
    assert "return false;" in helper
    # Sólo se reasigna text si cambió: no duplica onTextChanged/filtros.
    assert "if (result.text !== searchInput.text)" in helper
    assert "searchInput.text = result.text;" in helper
    assert "searchInput.select(result.selectionStart, result.selectionEnd);" in helper
    assert "searchInput.deselect();" in helper
    assert "searchInput.cursorPosition = result.cursorPosition;" in helper
    assert "return true;" in helper

    input_keys = menu[menu.index("Keys.onPressed: function(event)"):]
    input_keys = input_keys[: input_keys.index("Keys.onEscapePressed:")]
    assert "if (root.applySearchKey(event))" in input_keys
    assert "event.accepted = true;" in input_keys
    assert "event.accepted = false;" in input_keys

    # Izquierda/derecha interceptan Ctrl+Alt de palabra sin perder la
    # navegación normal por apps o el cursor del TextInput.
    left = menu[menu.index("Keys.onLeftPressed: function(event)"):]
    left = left[: left.index("Keys.onRightPressed:")]
    assert "if (root.applySearchKey(event))" in left
    assert "root.moveAppSelection(\"left\");" in left
    right = menu[menu.index("Keys.onRightPressed: function(event)"):]
    right = right[: right.index("Keys.onReturnPressed:")]
    assert "if (root.applySearchKey(event))" in right
    assert "root.moveAppSelection(\"right\");" in right

    # Las teclas y atajos existentes del buscador siguen declarados.
    for marker in (
        "Keys.onEscapePressed: root.dismiss()",
        "Keys.onDownPressed:",
        "Keys.onUpPressed: function(event)",
        "Keys.onReturnPressed: root.activateSelection()",
        "Keys.onEnterPressed: root.activateSelection()",
        'sequence: "Ctrl+H"',
    ):
        assert marker in menu, marker
