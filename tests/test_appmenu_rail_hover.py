"""Categorías sin clic en el menú de aplicaciones (opción de Configs).

Con la opción activa, señalar una categoría del raíl la abre tras una espera
corta; no reacciona al simple hecho de que el menú se abra debajo del puntero
ni cuando hay una búsqueda o un menú flotante de app abierto.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LOGIC = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenuLogic.js"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
RAIL_BUTTON = REPOSITORY_ROOT / "modules" / "appmenu" / "RailButton.qml"
LAYOUT = REPOSITORY_ROOT / "theme" / "ShellLayout.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"


def test_the_option_persists_in_display_json() -> None:
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "property bool appMenuHover: false" in contents
    assert "function setAppMenuHover(value)" in contents
    assert "onAppMenuHoverChanged: if (!root.syncing) root.save()" in contents
    assert '\\"appMenuHover\\":' in contents
    assert '\\"appMenuHover\\":false' in contents
    assert "root.appMenuHover = adapter.appMenuHover === true" in contents


def test_the_panel_offers_the_switch() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert 'label: "Categorías sin clic"' in contents
    assert "value: ShellLayout.appMenuHover" in contents
    assert "onToggled: ShellLayout.setAppMenuHover(!ShellLayout.appMenuHover)" in contents


def test_the_rail_target_logic() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
const fs = require("fs");
const vm = require("vm");
const ctx = {{}};
vm.createContext(ctx);
vm.runInContext(fs.readFileSync({json.dumps(str(LOGIC))}, "utf8")
    + "\\nthis.__railTarget = railTarget;", ctx);
function t(key, state) {{
    return ctx.__railTarget(key, Object.assign({{
        enabled: true, moved: true, mode: "apps",
        current: "all", text: "", menuOpen: false
    }}, state));
}}
const out = {{
    basic: t("games", {{}}),
    disabled: t("games", {{ enabled: false }}),
    notMoved: t("games", {{ moved: false }}),
    same: t("all", {{}}),
    search: t("games", {{ text: "fire" }}),
    menu: t("games", {{ menuOpen: true }}),
    otherMode: t("games", {{ mode: "emoji" }}),
    emptyKey: t("", {{}})
}};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout) == {
        "basic": "games",
        "disabled": "",
        "notMoved": "",
        "same": "",
        "search": "",
        "menu": "",
        "otherMode": "",
        "emptyKey": "",
    }


def test_app_menu_wires_rail_hover_safely() -> None:
    rail = RAIL_BUTTON.read_text(encoding="utf-8")
    assert "readonly property bool hovered: hover.hovered" in rail

    menu = APP_MENU.read_text(encoding="utf-8")
    assert "function noteRailPointer(position)" in menu
    assert "onPointChanged: root.noteRailPointer(point.scenePosition)" in menu
    assert "AppMenuLogic.railTarget(root.railHovered" in menu
    assert "enabled: ShellLayout.appMenuHover && root.active" in menu
    assert "text: searchInput.text" in menu
    assert "menuOpen: root.tileMenuEntry !== null" in menu
    assert "id: railTimer" in menu
    assert "root.railStart = null;" in menu
    assert "root.railMoved = false;" in menu
    assert "onHoveredChanged: {" in menu
    assert "root.railHovered = modelData.key;" in menu
