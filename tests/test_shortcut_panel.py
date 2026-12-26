"""Contrato de la categoría «Atajos y gestos» del menú secundario.

La chuleta es QML puro (sin QtQuick.Controls), vive dentro del Flickable
único del panel y busca por texto y por teclas sin distinguir mayúsculas ni
acentos. Los datos y el filtro se prueban con node; el panel y su cableado
con el menú secundario se comprueban de forma estática.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShortcutPanel.qml"
DATA = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShortcutsData.js"
LINE_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


NODE_SCRIPT = r"""
"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync(process.argv[1], "utf8");
const sandbox = { module: { exports: {} }, exports: {} };
vm.createContext(sandbox);
vm.runInContext(source, sandbox);
const D = sandbox.module.exports;

function items(sections) {
    const out = [];
    for (const section of sections) {
        for (const item of section.items) {
            out.push({
                section: section.title,
                id: item.id,
                keys: item.keys,
                label: item.label
            });
        }
    }
    return out;
}

function titles(sections) {
    return sections.map((section) => section.title);
}

function ids(query) {
    return items(D.filterSections(query)).map((item) => item.id);
}

const full = D.filterSections("");
const emptySpace = D.filterSections("   ");
const upper = D.filterSections("META");
const accentLower = D.filterSections("microfono");
const accentUpper = D.filterSections("MICRÓFONO");
const sectionAccent = D.filterSections("tactil");
const keyCombo = D.filterSections("CTRL+H");
const altF4 = D.filterSections("Alt+F4");
const prefixes = {
    "<": ids("<"),
    "=": ids("="),
    "/": ids("/"),
    ">": ids(">")
};
const unmatched = D.filterSections("zzzz-no-existe");
const mutated = D.filterSections("Meta");
mutated[0].items[0].keys.push("Inventada");
const afterMutation = D.filterSections("Inventada");

const out = {
    titles: titles(full),
    counts: full.map((section) => section.items.length),
    allIds: items(full).map((item) => item.id),
    allSections: items(full).map((item) => item.section),
    allKeys: items(full).flatMap((item) => item.keys),
    allLabels: items(full).map((item) => item.label).join(" | "),
    emptySame: titles(emptySpace).join(",") === titles(full).join(",")
        && JSON.stringify(emptySpace) === JSON.stringify(full),
    upperTitles: titles(upper),
    upperHasMetaMenu: items(upper).some(
        (item) => item.id === "menu-apps" && item.keys.includes("Meta")),
    accentIdsLower: ids("microfono"),
    accentIdsUpper: items(accentUpper).map((item) => item.id),
    accentHasMicrophone: items(accentLower).some(
        (item) => item.label.includes("micrófono")),
    sectionAccentTitles: titles(sectionAccent),
    sectionAccentCount: items(sectionAccent).length,
    keyComboIds: items(keyCombo).map((item) => item.id),
    altF4Labels: items(altF4).map((item) => item.label),
    prefixes: prefixes,
    unmatched: titles(unmatched),
    afterMutation: titles(afterMutation)
};
process.stdout.write(JSON.stringify(out));
"""


def node_payload() -> dict:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", NODE_SCRIPT, str(DATA)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_shortcuts_data_has_the_three_sections() -> None:
    payload = node_payload()

    assert payload["titles"] == ["Kabuto", "Táctil", "KDE Plasma"]
    assert all(count > 0 for count in payload["counts"])
    assert payload["allSections"].count("Kabuto") >= 1
    assert payload["allSections"].count("Táctil") >= 1
    assert payload["allSections"].count("KDE Plasma") >= 1


def test_shortcuts_data_includes_the_documented_shortcuts() -> None:
    payload = node_payload()
    labels = payload["allLabels"]
    keys = payload["allKeys"]
    ids = payload["allIds"]

    for expected_key in ("Meta", "Esc", "Enter", "Ctrl", "H", "<", "=", "/", ">"):
        assert expected_key in keys, expected_key
    for expected_label in (
        "flechas",
        "ocultas",
        "acciones de una app",
        "emojis",
        "Calcular",
        "archivos",
        "portapapeles",
        "Deslizar arriba",
        "Deslizar abajo",
        "Cambiar de escritorio",
        "Tocar el filo",
        "menú contextual",
        "volumen o el micrófono",
        "modo handheld",
        "Alt",
        "F1",
        "Tab",
        "F4",
        "Impr Pant",
        "Spectacle",
    ):
        haystack = labels + " " + " ".join(keys)
        assert expected_label in haystack, expected_label
    for expected_id in (
        "menu-apps",
        "cerrar-menu",
        "navegar",
        "lanzar",
        "apps-ocultas",
        "acciones-app",
        "swipe-apps",
        "swipe-quick",
        "swipe-workspace",
        "touch-filo",
        "touch-app-menu",
        "touch-volumen",
        "touch-handheld",
        "kde-launcher",
        "kde-alt-tab",
        "kde-alt-f4",
        "kde-lock",
        "kde-capture",
    ):
        assert expected_id in ids, expected_id


def test_filter_sections_is_case_and_accent_insensitive() -> None:
    payload = node_payload()

    assert payload["emptySame"] is True
    assert payload["upperTitles"]
    assert payload["upperHasMetaMenu"] is True
    assert payload["accentIdsLower"] == payload["accentIdsUpper"]
    assert "touch-volumen" in payload["accentIdsLower"]
    assert "touch-handheld" in payload["allIds"]
    assert payload["accentHasMicrophone"] is True
    assert payload["sectionAccentTitles"] == ["Táctil"]
    assert payload["sectionAccentCount"] == 7


def test_filter_sections_matches_keys_combinations_and_prefixes() -> None:
    payload = node_payload()

    assert "apps-ocultas" in payload["keyComboIds"]
    assert "Cerrar la ventana activa" in payload["altF4Labels"]
    assert "prefijo-emoji" in payload["prefixes"]["<"]
    assert "prefijo-calcular" in payload["prefixes"]["="]
    assert "prefijo-archivos" in payload["prefixes"]["/"]
    assert "prefijo-portapapeles" in payload["prefixes"][">"]


def test_filter_sections_handles_empty_and_unmatched_queries() -> None:
    payload = node_payload()

    assert payload["unmatched"] == []
    assert payload["afterMutation"] == []


def test_shortcut_panel_is_a_single_scroll_panel() -> None:
    panel = contents(PANEL)

    assert "Flickable {" in panel
    assert panel.count("Flickable {") == 1
    assert "clip: true" in panel
    assert "contentWidth: width" in panel
    assert "contentHeight: body.implicitHeight" in panel
    assert "boundsBehavior: Flickable.StopAtBounds" in panel
    assert "interactive: contentHeight > height" in panel
    assert "id: body" in panel
    assert "GridView" not in panel
    assert "ListView" not in panel


def test_shortcut_panel_has_search_header_cards_and_states() -> None:
    panel = contents(PANEL)

    assert "ShortcutsData.filterSections(root.query)" in panel
    assert 'import "ShortcutsData.js" as ShortcutsData' in panel
    assert "property string query:" in panel
    assert 'text: "Atajos y gestos"' in panel
    assert "TextInput {" in panel
    assert 'text: "Buscar atajo o gesto…"' in panel
    assert 'variant: "chip"' in panel
    assert 'variant: "card"' in panel
    assert "Grid {" in panel
    assert "columns: root.gridColumns" in panel
    assert "root.width < 460 ? 1 : 2" in panel
    assert 'text: "Sin atajos que coincidan"' in panel
    assert "Configuración del sistema" in panel
    assert "KDE Plasma" in panel
    assert "wrapMode: Text.WordWrap" in panel
    assert "implicitHeight:" in panel


def test_shortcut_panel_uses_line_icons_with_theme_fallback() -> None:
    panel = contents(PANEL)

    assert 'import "../icons"' in panel
    assert "LineIcon {" in panel
    assert 'name: "search"' in panel
    assert "name: sectionColumn.modelData.icon" in panel
    assert "IconImage {" in panel
    assert "visible: !searchLineIcon.available" in panel
    assert "visible: !sectionLineIcon.available" in panel
    assert "IconResolver.firstOf(" in panel
    assert "colorizationColor: Theme.iconTintMuted" in panel
    assert "colorizationColor: Theme.iconTint" in panel
    assert "color: Theme.text" not in panel[panel.index("LineIcon {"):panel.index("Text {", panel.index("LineIcon {"))]


def test_shortcut_panel_is_qml_pure_with_theme_tokens_and_no_shadows() -> None:
    panel = contents(PANEL)

    assert "QtQuick.Controls" not in panel
    assert "QtQuick.Layouts" not in panel
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", panel)
    assert not re.search(r'color\s*:\s*"(?:white|black|red|green|blue|gray|grey)"', panel, re.I)
    assert "Qt.rgba(" not in panel
    assert "shadowEnabled" not in panel
    assert "shadowColor" not in panel
    assert "shadowBlur" not in panel
    assert "shadowOpacity" not in panel
    assert "background" not in panel.lower()
    assert "Theme.m3Primary" in panel
    assert "Theme.textDim" in panel
    assert "Theme.iconTint" in panel
    assert "Theme.surfaceItemColor" in panel
    assert 'import "../../theme"' in panel
    assert 'import "../../components"' in panel
    assert "StyledSurface {" in panel


def test_second_menu_wires_the_shortcuts_category() -> None:
    menu = contents(SECOND_MENU)

    assert 'key: "atajos", icon: "keyboard"' in menu
    assert 'icon: "preferences-desktop-keyboard"' in menu
    assert 'label: "Atajos y gestos"' in menu
    assert 'root.category === "atajos"' in menu
    assert "return shortcutsComponent;" in menu
    assert "id: shortcutsComponent" in menu
    assert "ShortcutPanel {" in menu
    # La categoría sigue viva en el raíl: RailButton recibe su icono y su
    # respaldo temático como el resto.
    assert "delegate: RailButton {" in menu


def test_line_icon_catalogue_has_keyboard_and_theme_alias() -> None:
    icons = contents(LINE_ICONS)

    assert '"keyboard": "keyboard.svg"' in icons
    assert '"preferences-desktop-keyboard": "keyboard"' in icons
