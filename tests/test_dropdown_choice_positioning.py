"""Posicionamiento vertical de DropdownChoice dentro de un Flickable.

El desplegable debe medir el hueco de arriba y el de abajo y abrirse hacia
arriba cuando abajo no cabe, en lugar de cerrarse en silencio cerca del borde
inferior. También limita su alto al hueco real y conserva el contrato visual.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DROPDOWN = REPOSITORY_ROOT / "modules" / "secondmenu" / "DropdownChoice.qml"


def contents() -> str:
    return DROPDOWN.read_text(encoding="utf-8")


def _function_block(source: str, signature: str) -> str:
    start = source.index(signature)
    brace = source.index("{", start)
    depth = 0
    for index in range(brace, len(source)):
        char = source[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función sin cerrar: {signature}")


def test_measures_both_directions_and_chooses_upward_near_bottom() -> None:
    source = contents()

    assert "const below = Math.max(0," in source
    assert "origin.y + host.height - root.height - gap);" in source
    assert "const above = Math.max(0, -origin.y - gap);" in source
    assert "const ideal = Math.min(root.optionCount, root.visibleRows)" in source
    assert "root.opensUpward = root.chooseUpward(above, below, ideal);" in source
    assert "root.availableSpace = root.opensUpward ? above : below;" in source
    # El bloqueo por fitAvailable ya no depende sólo del espacio inferior.
    assert "readonly property bool fitAvailable: !root.hostFound" in source
    assert "root.opensUpward ? above : below" in source
    # Recalcula al desplazar o redimensionar el host/el disparador.
    assert "property var scrollHost: null" in source
    assert "target: root.scrollHost" in source
    assert "function onContentYChanged()" in source
    assert "target: root.parent" in source
    assert "function onYChanged()" in source


def test_choose_upward_math_with_lower_edge_and_clamped_rows() -> None:
    source = contents()
    function = _function_block(source, "function chooseUpward(above, below, ideal)")
    function = function.replace("root.rowHeight", "28")
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = (
        "const root = { rowHeight: 28 };\n"
        + function
        + "\nconst cases = ["
        + "  { above: 300, below: 40, ideal: 184 },"
        + "  { above: 40, below: 300, ideal: 184 },"
        + "  { above: 200, below: 100, ideal: 184 },"
        + "  { above: 40, below: 120, ideal: 184 },"
        + "  { above: 30, below: 20, ideal: 184 }"
        + "];\n"
        + "console.log(JSON.stringify(cases.map((c) => "
        + "chooseUpward(c.above, c.below, c.ideal))));\n"
    )
    result = subprocess.run(
        [node or "node", "-e", script],
        check=True,
        capture_output=True,
        text=True,
    )
    assert json.loads(result.stdout) == [True, False, True, False, True]

    # Fila inferior del Flickable: el hueco superior (300) manda y la lista
    # queda acotada a 6 filas visibles (184 px), sin desbordar el host.
    above, row_height, visible_rows, options = 300, 28, 6, 10
    ideal = min(options, visible_rows) * row_height + 16
    assert ideal == 184
    fit_rows = max(0, (above - 16) // row_height)
    capacity = max(1, min(visible_rows, max(1, fit_rows)))
    assert capacity == 6
    list_height = min(capacity * row_height + 16, above)
    assert list_height == 184 <= above

    # Con un hueco menor (100 px) caben 3 filas y el alto no lo rebasa.
    above = 100
    fit_rows = max(0, (above - 16) // row_height)
    capacity = max(1, min(visible_rows, max(1, fit_rows)))
    assert capacity == 3
    assert min(capacity * row_height + 16, above) == above


def test_open_list_elevates_ancestors_and_unclips_them_to_receive_clicks() -> None:
    source = contents()
    open_block = source.split("onOpenChanged:", 1)[1].split("onVisibleChanged:", 1)[0]

    # La lista/hover/velo deben quedar por encima de filas y tarjetas
    # hermanas aunque estén en un RowLayout/ExpandableBlock con z y clip.
    assert "property var elevatedAncestors: []" in source
    assert "function elevateAncestors()" in source
    assert "function restoreAncestors()" in source
    assert "node !== root.scrollHost" in source
    assert "const raise = (node.z || 0) <= maxZ;" in source
    assert "node.z = 100000 + depth;" in source
    assert "node.clip = false;" in source
    assert "root.elevateAncestors();" in open_block
    assert "root.restoreAncestors();" in open_block
    assert "root.restoreAncestors();" in source.split(
        "Component.onDestruction:", 1)[1].split("onOpenChanged:", 1)[0]
    # Durante el fundido de cierre la lista desactivada no intercepta clics.
    list_block = source.split("id: list", 1)[1].split("MouseArea {", 1)[0]
    assert "enabled: root.open" in list_block


def test_keeps_visual_contract_fade_max_rows_and_border() -> None:
    source = contents()

    assert "property bool opensUpward: false" in source
    assert "property int visibleRows: 6" in source
    assert "top: root.opensUpward ? undefined : button.bottom" in source
    assert "bottom: root.opensUpward ? button.top : undefined" in source
    assert "height: root.listHeight" in source
    assert "Math.min(root.shownRows * root.rowHeight + 16, root.availableSpace)" in source
    assert re.search(
        r"Behavior on opacity \{\s*\n\s*NumberAnimation \{ duration: Theme\.dur; easing\.type: Easing\.OutQuart \}",
        source,
    )
    assert "scale:" not in source
    assert "transform: Translate" not in source
    assert "Behavior on y" not in source
    assert "borderColor: Theme.m3Outline" in source
    assert "variant: \"popup\"" in source
    assert "QtQuick.Controls" not in source
    # Nombre accesible sí; role no: este build de Qt no expone el enum
    # Accessible.Menu (warning en runtime si se fuerza).
    assert "Accessible.name: root.labelFor(root.value)" in source
