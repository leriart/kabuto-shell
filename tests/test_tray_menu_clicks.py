"""Contrato de clics en los menús de la bandeja (Steam/Vesktop/etc.).

El menú de bandeja es una tarjeta overlay de la pantalla: captura los clics
fuera de la tarjeta con su propio fondo y deja libre la franja de la barra
para cambiar de icono. La barra no lleva una capa modal propia que pudiera
quedar por encima de la tarjeta y bloquear el hover o los clics de sus filas.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
TRAY = REPOSITORY_ROOT / "modules" / "bar" / "Tray.qml"
TRAY_MENU = REPOSITORY_ROOT / "modules" / "bar" / "TrayMenu.qml"


def test_the_bar_does_not_cover_the_tray_popup_with_a_click_catcher() -> None:
    contents = BAR.read_text(encoding="utf-8")

    assert "menuClickCatcher" not in contents
    assert "active: bar.activeTrayMenu !== null" not in contents
    # Las barreras laterales de la propia barra se quedan para cerrar al
    # pulsar otro icono de la barra.
    assert contents.count("onClicked: bar.closeTrayMenu()") >= 2


def test_the_tray_menu_rows_handle_pointer_clicks() -> None:
    contents = TRAY_MENU.read_text(encoding="utf-8")

    assert "acceptedButtons: Qt.LeftButton" in contents
    assert "root.activateEntry(entry.modelData)" in contents
    assert "root.submenuRequested(entry.modelData, entry)" in contents
    assert "onHoveredChanged" in contents
    # El fondo de la tarjeta cierra al pulsar fuera; la máscara deja libre la
    # franja de la barra y la sombra no captura eventos.
    assert "onPressed: root.close()" in contents
    assert "intersection: Intersection.Subtract" in contents
    assert "mouse.accepted = true" in contents


def test_the_tray_opens_and_keeps_the_menu_alive_while_hovered() -> None:
    contents = TRAY.read_text(encoding="utf-8")

    assert "menuState: root.trayMenuState" in contents
    assert "hoverCloseTimer.stop()" in contents
    assert "if (trayHover.hovered || trayMenu.menuHovered" in contents
    assert "onPressAndHold:" in contents


def test_the_tray_menus_are_created_lazily_and_do_not_open_early() -> None:
    """Los TrayMenu (PanelWindow + QsMenuOpener) no viven desde el arranque."""
    tray = TRAY.read_text(encoding="utf-8")
    menu = TRAY_MENU.read_text(encoding="utf-8")

    assert "active: trayItem.menuWanted" in tray
    assert "active: trayItem.submenuWanted" in tray
    assert "id: trayMenuLoader" in tray
    assert "id: submenuLoader" in tray
    # QsMenuOpener no se suscribe al DBusMenu hasta que el menú se abre o
    # se está despidiendo con el fundido de cierre.
    assert "menu: root.opened || root.closing ? root.menuHandle : null" in menu
    assert "menu: root.menuHandle" not in menu


def _loader_section(contents: str, loader_id: str, end_marker: str) -> str:
    start = contents.index(f"id: {loader_id}")
    end = contents.index(end_marker, start)
    return contents[start:end]


def _strip_line_comments(block: str) -> str:
    return re.sub(r"//[^\n]*", "", block)


def test_the_tray_delegate_does_not_shadow_loader_item() -> None:
    """El delegado no puede llamarse `item`: dentro del Loader sería Loader.item.

    El Loader tiene una propiedad `item` que apunta al TrayMenu recién creado;
    un `id: item` en el HoverChip delegado se sombrea dentro del Component
    inline y `anchorItem: item` intentaba asignar el propio PanelWindow a un
    Item, dejando el menú sin crear.
    """
    tray = TRAY.read_text(encoding="utf-8")

    assert re.search(r"delegate:\s*HoverChip\s*\{\s*id:\s*trayItem\b", tray)
    assert not re.search(r"\bid:\s*item\b", tray)
    assert re.search(r"anchorItem:\s*item\b", tray) is None

    root_loader = _loader_section(tray, "trayMenuLoader", "id: submenuLoader")
    submenu_loader = _loader_section(
        tray, "submenuLoader", "Connections {\n                target: trayMenuLoader.item"
    )
    for name, block in (
        ("trayMenuLoader", root_loader),
        ("submenuLoader", submenu_loader),
    ):
        code = _strip_line_comments(block)
        assert not re.search(r"(?<![.\w])item\b", code), (
            f"{name} vuelve a referirse a `item` dentro del Component inline"
        )


def test_the_tray_menu_receives_anchor_and_handle_from_the_loader() -> None:
    """El ancla y el handle salen del delegado, no de Loader.item."""
    tray = TRAY.read_text(encoding="utf-8")
    root_loader = _loader_section(tray, "trayMenuLoader", "id: submenuLoader")

    assert "readonly property Item trayAnchor: trayItem" in root_loader
    assert "readonly property var trayHandle:" in root_loader
    assert "menuHandle: trayMenuLoader.trayHandle" in root_loader
    assert "anchorItem: trayMenuLoader.trayAnchor" in root_loader
    # Además del binding declarativo, el onLoaded refuerza el ancla antes
    # de abrir el menú.
    on_loaded = root_loader[root_loader.index("onLoaded: {"):]
    assert "trayMenuLoader.item.anchorItem = trayItem;" in on_loaded
    assert on_loaded.index("trayMenuLoader.item.anchorItem = trayItem;") < (
        on_loaded.index("trayMenuLoader.item.open();")
    )
    assert "if (!trayItem.menuWanted)" in on_loaded


def test_the_tray_submenu_receives_row_anchor_and_parent_menu() -> None:
    tray = TRAY.read_text(encoding="utf-8")
    submenu_loader = _loader_section(
        tray, "submenuLoader", "Connections {\n                target: trayMenuLoader.item"
    )

    assert "readonly property Item trayAnchor: trayItem" in submenu_loader
    assert "readonly property var trayParentMenu: trayMenuLoader.item" in submenu_loader
    assert "anchorItem: submenuLoader.trayAnchor" in submenu_loader
    assert "parentMenu: submenuLoader.trayParentMenu" in submenu_loader
    assert "submenuLoader.item.parentMenu = trayMenuLoader.item;" in submenu_loader
    assert "onActivated: trayItem.hideTrayMenu()" in submenu_loader
    assert "trayItem.openPendingSubmenu()" in submenu_loader

    root_loader = _loader_section(tray, "trayMenuLoader", "id: submenuLoader")
    assert "onSubmenuRequested: function (handle, anchor)" in root_loader
    assert "trayItem.requestSubmenu(handle, anchor);" in root_loader
    assert "if (!handle || !anchor)" in tray
    assert "sub.menuHandle = handle;" in tray
    assert "sub.anchorItem = anchor;" in tray
    assert "parent.openChild(sub);" in tray


def test_the_tray_menu_refreshes_its_anchor_before_opening() -> None:
    menu = TRAY_MENU.read_text(encoding="utf-8")

    assert "required property Item anchorItem" in menu
    assert "required property var menuHandle" in menu
    assert "function refreshAnchor()" in menu
    assert "if (!root.anchorItem)" in menu

    open_fn = menu[menu.index("function open()"):menu.index("function close()")]
    assert "if (opened || !menuHandle)" in open_fn
    assert open_fn.index("refreshAnchor();") < open_fn.index("opened = true;")
    assert "notifyOpened(menuHandle);" in open_fn

    close_fn = menu[menu.index("function close()"):menu.index("function toggle()")]
    assert "child.close();" in close_fn
    assert "notifyClosed(menuHandle);" in close_fn


def _extract_function(source: str, name: str) -> str:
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


def test_the_tray_submenu_flips_side_and_clamps_to_the_screen() -> None:
    menu = TRAY_MENU.read_text(encoding="utf-8")

    assert "function submenuX()" in menu
    assert "function submenuY()" in menu
    assert "return root.submenuX();" in menu
    assert "return root.submenuY();" in menu
    assert "root.anchorX - root.cardWidth - root.edgeGap" in menu
    assert "root.anchorX + root.anchorW + root.edgeGap" in menu
    assert "root.anchorY + root.anchorH - root.bodyHeight" in menu

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    functions = "\n".join(
        _extract_function(menu, name) for name in ("submenuX", "submenuY")
    )
    cases = {
        "leftFits": {
            "anchorX": 600, "cardWidth": 252, "edgeGap": 6,
            "screenMargin": 12, "screenW": 1920, "anchorW": 252,
            "screenH": 1080, "bodyHeight": 200, "anchorY": 100,
            "anchorH": 40,
        },
        "flipRight": {
            "anchorX": 100, "cardWidth": 252, "edgeGap": 6,
            "screenMargin": 12, "screenW": 1920, "anchorW": 252,
            "screenH": 1080, "bodyHeight": 200, "anchorY": 100,
            "anchorH": 40,
        },
        "clampRight": {
            "anchorX": 80, "cardWidth": 252, "edgeGap": 6,
            "screenMargin": 12, "screenW": 400, "anchorW": 252,
            "screenH": 1080, "bodyHeight": 200, "anchorY": 100,
            "anchorH": 40,
        },
        "flipUp": {
            "anchorX": 600, "cardWidth": 252, "edgeGap": 6,
            "screenMargin": 12, "screenW": 1920, "anchorW": 252,
            "screenH": 1080, "bodyHeight": 200, "anchorY": 950,
            "anchorH": 40,
        },
        "clampTop": {
            "anchorX": 600, "cardWidth": 252, "edgeGap": 6,
            "screenMargin": 12, "screenW": 1920, "anchorW": 252,
            "screenH": 1080, "bodyHeight": 200, "anchorY": -50,
            "anchorH": 40,
        },
    }
    script = f"""
const vm = require("node:vm");
const functions = {json.dumps(functions)};
const cases = {json.dumps(cases)};
const results = {{}};
for (const [name, root] of Object.entries(cases)) {{
    const ctx = {{ root, value: null }};
    vm.runInNewContext(
        functions + "\\nvalue = [submenuX(), submenuY()];", ctx);
    results[name] = ctx.value;
}}
process.stdout.write(JSON.stringify(results));
"""
    result = subprocess.run(
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    assert payload["leftFits"] == [342, 100]
    assert payload["flipRight"] == [358, 100]
    assert payload["clampRight"] == [136, 100]
    # Cerca del borde inferior el submenú se voltea hacia arriba.
    assert payload["flipUp"] == [342, 790]
    assert payload["clampTop"] == [342, 12]


def test_the_tray_menu_takes_keyboard_focus_and_handles_navigation() -> None:
    menu = TRAY_MENU.read_text(encoding="utf-8")

    assert "readonly property bool keyboardActive: root.opened && !root.hasOpenChild" in menu
    assert "focusable: root.keyboardActive" in menu
    assert "WlrLayershell.keyboardFocus: root.keyboardActive" in menu
    assert "WlrKeyboardFocus.Exclusive" in menu
    assert "WlrKeyboardFocus.None" in menu
    assert "FocusScope {" in menu
    assert "id: content" in menu
    assert "focus: root.keyboardActive" in menu
    assert "Keys.onUpPressed" in menu
    assert "Keys.onDownPressed" in menu
    assert "Keys.onTabPressed" in menu
    assert "Keys.onReturnPressed" in menu
    assert "Keys.onEscapePressed" in menu
    assert "root.activateSelection();" in menu
    assert "root.closeAll();" in menu
    assert "function closeAll()" in menu
    assert "function ensureSelection()" in menu
    assert "function nextSelectable(from, delta)" in menu
    assert "entriesRepeater.itemAt(" in menu
    assert "content.forceActiveFocus();" in menu
    assert "Accessible.role: Accessible.Button" in menu
    assert 'Accessible.name: modelData' in menu
    assert 'sequence: "Escape"' in menu
    assert "enabled: root.keyboardActive" in menu
    # El foco de teclado no cambia capa ni scope KWin.
    assert "WlrLayershell.layer: WlrLayer.Top" in menu
    assert 'WlrLayershell.namespace: "utility"' in menu
