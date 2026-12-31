"""Pestañas superiores de Configs de Kabuto Shell (4 secciones).

Contrato: el panel mantiene un único Flickable y separa Apariencia, Interfaz,
Música y Sistema en un SegmentedChoice con visibilidad exclusiva, abriendo en
Apariencia. El visualizador de audio arranca con sus secciones plegadas.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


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


def _block_for_id(text: str, element_id: str) -> str:
    marker = f"id: {element_id}"
    position = text.index(marker)
    brace = text.rfind("{", 0, position)
    assert brace >= 0, element_id
    return _braced_block(text, brace)


def _text_block(text: str, label: str) -> str:
    marker = f'text: "{label}"'
    position = text.index(marker)
    start = text.rfind("Text {", 0, position)
    assert start >= 0, label
    brace = text.index("{", start)
    return _braced_block(text, brace)


def _compact(text: str) -> str:
    return re.sub(r"\s+", " ", text)


def test_shell_panel_has_four_section_tabs_defaulting_to_appearance() -> None:
    panel = contents(PANEL)

    assert 'property string section: "apariencia"' in panel
    assert "readonly property var sectionRows: [" in panel
    for key, label in (
        ("apariencia", "Apariencia"),
        ("interfaz", "Interfaz"),
        ("musica", "Música"),
        ("sistema", "Sistema"),
    ):
        assert f'{{ key: "{key}", label: "{label}" }}' in panel, key
    # El selector vive en el cuerpo, antes de la tarjeta de Apariencia.
    body = panel.index("id: body")
    tabs = panel.index("id: sectionTabs\n")
    appearance = panel.index("id: appearanceSection")
    assert body < tabs < appearance
    segmented_start = panel.rfind("SegmentedChoice {", 0, tabs)
    assert segmented_start > body
    segmented = _braced_block(panel, panel.index("{", segmented_start))
    assert "width: body.width" in segmented
    assert "compact: !root.touchLayout" in segmented
    assert "options: root.sectionRows" in segmented
    assert "value: root.section" in segmented
    assert "onPicked: (key) => root.section = key" in segmented
    # Al cambiar de pestaña el scroll vuelve arriba.
    assert "onSectionChanged: root.contentY = 0" in panel


def test_sections_are_mutually_exclusive_and_keep_their_cards() -> None:
    panel = contents(PANEL)

    appearance = _block_for_id(panel, "appearanceSection")
    dashboard = _block_for_id(panel, "dashboard")
    assert 'visible: root.section === "apariencia"' in appearance
    assert 'visible: root.section !== "apariencia"' in dashboard

    expected = {
        "handheldCard": "interfaz",
        "layoutCard": "interfaz",
        "scaleCard": "interfaz",
        "musicCard": "musica",
        "visualizerCard": "musica",
        "batteryCard": "sistema",
        "shellCard": "sistema",
        "clipboardCard": "sistema",
    }
    for card_id, section in expected.items():
        block = _compact(_block_for_id(panel, card_id))
        assert f'visible: root.section === "{section}"' in block, card_id

    # El visualizador sólo aparece en Música.
    visualizer = _compact(_block_for_id(panel, "visualizerCard"))
    assert 'visible: root.section === "musica"' in visualizer
    assert 'visible: root.section === "sistema"' not in visualizer
    assert 'visible: root.section === "interfaz"' not in visualizer

    # La columna derecha se oculta cuando no tiene tarjetas (Música).
    right = _compact(_block_for_id(panel, "rightColumn"))
    assert (
        'visible: root.section === "interfaz" || root.section === "sistema"'
        in right
    )
    # En touch no se suma el hueco de una columna derecha oculta.
    assert "rightColumn.visible" in dashboard


def test_section_headers_are_hidden_without_cards() -> None:
    panel = contents(PANEL)

    expected = {
        "Escritorio y entrada": 'visible: root.section === "interfaz"',
        "Multimedia y energía": (
            'visible: root.section === "musica" || '
            'root.section === "sistema"'
        ),
        "Sistema": 'visible: root.section === "sistema"',
        "Datos y privacidad": 'visible: root.section === "sistema"',
    }
    for label, visibility in expected.items():
        block = _compact(_text_block(panel, label))
        assert visibility in block, label


def test_visualizer_sections_start_collapsed_but_can_open() -> None:
    panel = contents(PANEL)

    for prop in (
        "vizPlacementExpanded",
        "vizColorExpanded",
        "vizPlaybackExpanded",
        "vizShapeExpanded",
        "vizAuraExpanded",
    ):
        assert f"property bool {prop}: false" in panel, prop
        assert f"open: root.{prop}" in panel, prop
        assert f"expanded: root.{prop}" in panel, prop
        assert (
            f"onToggled: root.{prop} = !root.{prop}" in panel
        ), prop
        header = panel.index(f"open: root.{prop}")
        expanded = panel.index(f"expanded: root.{prop}")
        assert header < expanded, prop
        header_open = panel.rfind("FoldHeader {", 0, header)
        assert header_open >= 0, prop
        assert header_open > panel.rfind("ExpandableBlock {", 0, header), prop
        between = panel[header:expanded]
        assert "ExpandableBlock {" in between, prop
        assert "FoldHeader {" not in between, prop
    # Las condiciones de estilo del visualizador se conservan.
    assert "visible: !root.vizAura && root.vizStyle !== \"frame\"" in panel
    assert "visible: root.vizAura" in panel


def test_shell_panel_keeps_single_flickable_ids_and_style_tokens() -> None:
    panel = contents(PANEL)

    assert panel.count("Flickable {") == 1
    assert "clip: true" in panel
    assert "contentWidth: width" in panel
    assert "contentHeight: body.implicitHeight" in panel
    assert "boundsBehavior: Flickable.StopAtBounds" in panel
    assert "interactive: contentHeight > height" in panel
    assert "QtQuick.Controls" not in panel
    assert HEX_COLOR.search(panel) is None
    assert "python3" not in panel
    for element_id in (
        "appearanceSection",
        "sectionTabsRow",
        "sectionTabs",
        "dashboard",
        "leftColumn",
        "rightColumn",
        "handheldCard",
        "layoutCard",
        "musicCard",
        "batteryCard",
        "visualizerCard",
        "scaleCard",
        "shellCard",
        "clipboardCard",
        "vizControls",
        "scaleFile",
    ):
        assert f"id: {element_id}" in panel, element_id
    # Se conservan el botón a Barra y dock y su señal.
    assert "signal openBarDockRequested()" in panel
    assert 'text: "Abrir Barra y dock"' in panel
    assert "onClicked: root.openBarDockRequested()" in panel


def test_interfaz_reparte_columnas_y_acota_controles_sin_desborde() -> None:
    panel = contents(PANEL)

    # En Interfaz las dos columnas se reparten a mitades (el resto de
    # secciones conserva la columna lateral estrecha).
    assert "readonly property real halfColumnWidth" in panel
    assert 'root.section === "interfaz"' in panel
    assert "? root.halfColumnWidth" in panel
    assert "text: \"Pantalla y escala\"" in panel
    # La escala es un deslizador continuo que se adapta al ancho de la
    # tarjeta (sin rejilla de chips de porcentaje).
    assert "ScalePicker {" in panel
    assert "from: 0.5" in panel
    assert "to: 1.5" in panel
    assert "step: 0.05" in panel
    assert "scaleChip" not in panel
    assert "columns: scaleCard.width >= 900 ? 7" not in panel
    # El selector de lado del notch se mide contra la tarjeta (no contra el
    # panel) y la descripción de Barra y dock puede encogerse en columnas
    # estrechas sin recortar datos.
    assert "Layout.minimumWidth: 0" in panel
    assert "Math.min(210,\n                                Math.max(140, handheldCard.width - 120))" in panel
    assert "root.width * 0.45" not in panel
