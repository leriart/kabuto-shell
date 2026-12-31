"""Contrato de las pestañas globales Barra | Dock de Barra y dock.

El selector superior gobierna todo el panel: en «Barra» se ven Disposición y
Módulos de la barra; en «Dock» se ven Disposición y Dock. El panel mantiene
un único Flickable y sus pliegues con la cabecera fuera del ExpandableBlock.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"


def _contents() -> str:
    return PANEL.read_text(encoding="utf-8")


def _braced_block(text: str, start: int) -> str:
    """Devuelve el bloque QML desde la llave de apertura en ``start``."""
    depth = 0
    index = start
    in_string = False
    char = ""
    while index < len(text):
        current = text[index]
        if in_string:
            if current == "\\":
                index += 2
                continue
            if current == char:
                in_string = False
        elif current in "\"'":
            in_string = True
            char = current
        elif current == "/" and index + 1 < len(text) and text[index + 1] == "/":
            newline = text.find("\n", index)
            index = len(text) if newline == -1 else newline
            continue
        elif current == "{":
            depth += 1
        elif current == "}":
            depth -= 1
            if depth == 0:
                return text[start : index + 1]
        index += 1
    raise AssertionError("bloque sin cerrar")


def _blocks(text: str, header: str) -> list[str]:
    found: list[str] = []
    cursor = 0
    while True:
        start = text.find(header, cursor)
        if start < 0:
            return found
        brace = text.index("{", start)
        end = brace + len(_braced_block(text, brace))
        found.append(text[start:end])
        cursor = end


def _card(text: str, title: str) -> str:
    marker = f'title: "{title}"'
    title_at = text.index(marker)
    start = text.rfind("ConfigCard {", 0, title_at)
    assert start >= 0, f"no se encuentra la tarjeta {title}"
    brace = text.index("{", start)
    end = brace + len(_braced_block(text, brace))
    return text[start:end]


def _card_header(card: str) -> str:
    """Propiedades de la ConfigCard antes de su primer hijo."""
    match = re.match(r"ConfigCard\s*\{([^{}]*)", card)
    assert match is not None
    return match.group(1)


def test_global_selector_drives_the_whole_panel() -> None:
    text = _contents()
    selectors = [
        block
        for block in _blocks(text, "SegmentedChoice {")
        if 'key: "bar"' in block and 'key: "dock"' in block
    ]
    assert len(selectors) == 1
    selector = selectors[0]
    assert 'label: "Barra"' in selector
    assert 'label: "Dock"' in selector
    assert "value: root.configuring" in selector
    assert "onPicked: (key) => root.configuring = key" in selector
    assert "width: parent.width" in selector

    close_button = text.index('text: "Cerrar"')
    layout_title = text.index('title: "Disposición"')
    assert close_button < text.index(selector) < layout_title


def test_layout_card_has_no_duplicate_header_selector() -> None:
    text = _contents()
    layout = _card(text, "Disposición")
    assert "headerAction" not in layout


def test_sections_are_mutually_exclusive_but_keep_layout_shared() -> None:
    text = _contents()
    layout_header = _card_header(_card(text, "Disposición"))
    modules_header = _card_header(_card(text, "Módulos de la barra"))
    dock_header = _card_header(_card(text, "Dock"))

    assert "id: layoutCard" in layout_header
    assert "visible:" not in layout_header
    assert "id: modulesCard" in modules_header
    assert 'visible: root.configuring === "bar"' in modules_header
    assert "id: dockCard" in dock_header
    assert 'visible: root.configuring === "dock"' in dock_header


def test_fold_headers_stay_outside_collapsed_blocks() -> None:
    text = _contents()
    for block in _blocks(text, "ExpandableBlock {"):
        assert "FoldHeader {" not in block
    for prop in ("extraExpanded", "modulesExpanded", "pinnedExpanded"):
        assert f"property bool {prop}: false" in text, prop
        header = text.index(f"open: root.{prop}")
        expanded = text.index(f"expanded: root.{prop}")
        assert header < expanded, prop
        header_open = text.rfind("FoldHeader {", 0, header)
        assert header_open >= 0, prop
        assert header_open > text.rfind("ExpandableBlock {", 0, header), prop


def test_single_flickable_resets_scroll_between_sections() -> None:
    text = _contents()
    assert text.count("Flickable {") == 1
    assert "clip: true" in text
    assert "contentWidth: width" in text
    assert "contentHeight: body.implicitHeight" in text
    assert "onConfiguringChanged: root.contentY = 0" in text
    assert "QtQuick.Controls" not in text
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", text)


def test_sections_keep_existing_persistence_and_bar_layout_hooks() -> None:
    text = _contents()
    for needle in (
        'property string configuring: "bar"',
        'title: "Disposición"',
        'title: "Módulos de la barra"',
        'title: "Dock"',
        "Cerrar",
        "BarLayout.beginEdit()",
        "BarLayout.endEdit()",
        "BarLayout.moveModule(",
        "BarLayout.hideModule(",
        "BarLayout.showModule(",
        "BarLayout.reset()",
        '"kabuto-state", "set", root.dockPath',
        "function setDockScale(value)",
        "function movePinned(index, delta)",
        "function removePinned(index)",
    ):
        assert needle in text, needle
