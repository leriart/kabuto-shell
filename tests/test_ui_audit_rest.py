"""Regresiones de la auditoría de UI fuera de los paneles de Configs.

Cubre desbordes reales (OSD con bucle de binding, fila destacada del
spotlight, dock vertical expandido), cierres atascados al montar el selector
de ventanas durante el fundido, teclado sin scroll en menús largos de dock y
bandeja, objetivos táctiles por debajo de 36 px y recortes de la bandeja que
seguían robando clics fuera de la cápsula.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]

OSD = REPOSITORY_ROOT / "modules" / "osd" / "OsdWindow.qml"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
GALLERY = REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
WALLPAPER_PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
SWITCHER = REPOSITORY_ROOT / "modules" / "touch" / "WindowSwitcher.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
DOCK_FIT = REPOSITORY_ROOT / "modules" / "dock" / "DockFit.js"
DOCK_MENU = REPOSITORY_ROOT / "modules" / "dock" / "DockMenu.qml"
TRAY = REPOSITORY_ROOT / "modules" / "bar" / "Tray.qml"
TRAY_MENU = REPOSITORY_ROOT / "modules" / "bar" / "TrayMenu.qml"
CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def extract_function(source: str, name: str) -> str:
    """Extrae una función QML/JS completa contando llaves."""
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    in_string: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if in_string is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == in_string:
                in_string = None
            continue
        if char in {'"', "'"}:
            in_string = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_osd_width_uses_text_metrics_instead_of_a_row_width_loop() -> None:
    osd = contents(OSD)
    card = osd[osd.index("id: card"):osd.index("Row {", osd.index("Behavior on opacity"))]

    assert "TextMetrics {" in card
    assert "id: labelMetrics" in card
    assert "readonly property real maxTextWidth:" in card
    assert "readonly property real labelWidth: Math.min(labelMetrics.width" in card
    assert "contentRow.implicitWidth" not in card
    assert "Math.ceil(card.labelWidth) + 61" in card
    assert "implicitHeight: OsdState.hasValue ? 58 : 44" in card
    assert "width: card.labelWidth" in osd


def test_spotlight_best_result_reserves_both_row_spacings_and_action() -> None:
    menu = contents(APP_MENU)
    row = menu.split("delegate: Rectangle {\n                            id: spotlightRow", 1)[1]
    column = row.split("Column {\n                                    anchors.verticalCenter", 1)[1]
    column = column.split("Text {", 1)[0]

    assert "parent.width - spotlightRow.iconSlotWidth" in column
    assert "spotlightRow.actionWidth + 12" in column


def test_window_switcher_mounted_while_closing_still_finishes_close() -> None:
    switcher = contents(SWITCHER)
    completed = switcher[switcher.index("Component.onCompleted:"):switcher.index("Timer {")]

    assert "} else if (root.menuState && root.menuState.closing) {" in completed
    close_branch = completed.split(
        "} else if (root.menuState && root.menuState.closing) {", 1
    )[1]
    assert "root.closing = true;" in close_branch
    assert "closeTimer.restart();" in close_branch


def test_vertical_dock_position_clamps_expanded_card_inside_screen() -> None:
    fit = contents(DOCK_FIT)
    assert "function verticalPosition(monitorHeight, collapsedLength, dockLength)" in fit
    assert "verticalPosition: verticalPosition" in fit

    script = f"""
const D = require({json.dumps(str(DOCK_FIT))});
console.log(JSON.stringify({{
    centered: D.verticalPosition(1080, 400, 400),
    clamped: D.verticalPosition(1080, 940, 1030),
    fitsWithExpansion: D.verticalPosition(1920, 500, 1000),
    invalid: D.verticalPosition(0, 400, 400),
    negative: D.verticalPosition(720, 0, -50)
}}));
"""
    result = subprocess.run(
        [_node(), "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["centered"] == 340
    assert payload["clamped"] == 50
    assert payload["fitsWithExpansion"] == 710
    assert payload["invalid"] == 0
    assert payload["negative"] == 360

    dock = contents(DOCK)
    assert "readonly property int verticalSurfaceY: dock.vertical" in dock
    assert "DockFit.verticalPosition(dock.dockWindowHeight," in dock
    assert "readonly property int verticalCenteredY: dock.vertical" in dock
    assert "Math.round((parent.height - dock.collapsedLength) / 2)" in dock
    assert "DockFit.clampVertical(verticalCenteredY, parent.height," in dock
    assert "y: dock.vertical\n            ? verticalSurfaceY" in dock
    body = dock[dock.index("readonly property var bodyWindowRect"):]
    body = body[:body.index("readonly property var smartMaskRect")]
    assert "dock.verticalSurfaceY" in body


def test_dock_menu_keyboard_scroll_keeps_selection_visible_and_resets_on_open() -> None:
    menu = contents(DOCK_MENU)
    function = extract_function(menu, "ensureSelectedVisible")
    assert "flick.contentY" in function
    assert "root.rowHeight" in function

    move = extract_function(menu, "moveSelection")
    assert "root.ensureSelectedVisible();" in move
    opened = menu[menu.index("function open()"):menu.index("function close()")]
    assert "flick.contentY = 0;" in opened

    script = f"""
const fn = new Function("root", "flick", {json.dumps(function)}
    + "; return ensureSelectedVisible;");
function run(selected, contentY, height, contentHeight) {{
    const root = {{
        selectedIndex: selected, entryCount: 8, rowHeight: 40,
        flick: {{ height: height, contentY: contentY, contentHeight: contentHeight }}
    }};
    fn(root, root.flick)();
    return root.flick.contentY;
}}
console.log(JSON.stringify({{
    down: run(7, 0, 200, 332),
    up: run(0, 120, 200, 332),
    visible: run(2, 0, 200, 332),
    bottomClamp: run(7, 0, 200, 212)
}}));
"""
    result = subprocess.run(
        [_node(), "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["down"] == 132
    assert payload["up"] == 0
    assert payload["visible"] == 0
    assert payload["bottomClamp"] == 12


def test_tray_menu_keyboard_scroll_keeps_selection_visible_and_resets_on_open() -> None:
    menu = contents(TRAY_MENU)
    function = extract_function(menu, "ensureSelectionVisible")
    assert "entriesRepeater.itemAt(root.selectedIndex)" in function
    assert "menuColumn.y + item.y" in function

    move = extract_function(menu, "moveSelection")
    assert "root.ensureSelectionVisible();" in move
    opened = menu[menu.index("function open()"):menu.index("function close()")]
    assert "flick.contentY = 0;" in opened

    script = f"""
const fn = new Function("root", "flick", "entriesRepeater", "menuColumn",
    {json.dumps(function)} + "; return ensureSelectionVisible;");
function run(selected, contentY, items) {{
    const root = {{
        selectedIndex: selected,
        menuColumn: {{ y: 6 }},
        entriesRepeater: {{ itemAt: i => items[i] || null }},
        flick: {{ height: 160, contentY: contentY, contentHeight: 406 }}
    }};
    fn(root, root.flick, root.entriesRepeater, root.menuColumn)();
    return root.flick.contentY;
}}
const items = Array.from({{ length: 10 }}, (_, i) => ({{ y: i * 40, height: 40 }}));
console.log(JSON.stringify({{
    down: run(9, 0, items),
    up: run(0, 200, items),
    visible: run(2, 0, items),
    missing: run(9, 0, [null])
}}));
"""
    result = subprocess.run(
        [_node(), "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["down"] == 246
    assert payload["up"] == 0
    assert payload["visible"] == 0
    assert payload["missing"] == 0


def test_touch_controls_in_rest_of_ui_meet_minimum_hit_size() -> None:
    gallery = contents(GALLERY)
    panel = contents(WALLPAPER_PANEL)
    app_menu = contents(APP_MENU)
    clock = contents(CLOCK)

    assert "height: root.touchLayout ? 36 : 24" in gallery  # chip de fuente online
    assert gallery.count("width: root.touchLayout ? 36 : 26") >= 2  # paginación
    assert "width: root.touchLayout ? 36 : 24" in gallery  # estrella de tarjeta
    assert gallery.count("height: root.touchLayout ? 40 : 30") >= 2  # reintentar
    assert "width: root.touchUi ? 36 : 24" in panel  # estrella del panel
    assert "height: root.touchLayout ? 36 : 26" in app_menu  # categoría emoji
    assert clock.count("height: HandheldMode.enabled ? 40 : 30") >= 2


def test_clipped_tray_icons_do_not_steal_input_outside_capsule() -> None:
    tray = contents(TRAY)
    delegate = tray[tray.index("delegate: HoverChip {"):tray.index("MouseArea {", tray.index("delegate: HoverChip {"))]

    assert "readonly property bool insideCapsule:" in delegate
    assert "enabled: !root.collapsed && trayItem.insideCapsule" in delegate
    assert "enabled: !HandheldMode.enabled && trayItem.insideCapsule" in delegate
    assert "enabled: trayItem.insideCapsule" in tray
