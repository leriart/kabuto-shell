"""Regresiones de conectividad en Configs rápidas (WiFi y Bluetooth).

Cubre el fallo de los menús flotantes que quedaban recortados a 16 px: el
Loader de ``FloatingMenu`` fijaba ``height: item ? item.height : 0`` y eso
obligaba a la raíz cargada (Column/Item sin height explícito) a medir 0, de
modo que el menú se quedaba sin filas visibles y el PointHandler exterior lo
cerraba al pulsar sobre cualquier fila.

También fija que las raíces de los menús midan su contenido real, que los
botones de fila queden por encima de su MouseArea y que las acciones llamen a
las APIs reales de Quickshell.Networking y Quickshell.Bluetooth.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
PANEL = SECOND_MENU / "QuickSettingsPanel.qml"
WIFI_MENU = SECOND_MENU / "WifiNetworkMenu.qml"
BLUETOOTH_MENU = SECOND_MENU / "BluetoothDeviceMenu.qml"
AUDIO_MENU = SECOND_MENU / "AudioDeviceMenu.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def slice_between(text: str, start: str, end: str) -> str:
    assert start in text, f"falta {start!r}"
    block = text[text.index(start):]
    assert end in block, f"falta {end!r} tras {start!r}"
    return block[:block.index(end)]


def brace_block(text: str, start: int) -> str:
    """Devuelve el bloque ``{...}`` que empieza en ``start`` (con llaves)."""
    brace = text.index("{", start)
    depth = 0
    for index in range(brace, len(text)):
        char = text[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return text[start:index + 1]
    raise AssertionError("bloque sin cerrar")


def code_only(text: str) -> str:
    """Quita comentarios de línea para comprobar propiedades reales."""
    return "\n".join(line.split("//", 1)[0] for line in text.splitlines())


def floating_menu(panel: str) -> str:
    return slice_between(panel, "component FloatingMenu", "Flickable {")


def test_floating_menu_loader_lets_content_provide_its_real_height() -> None:
    menu = floating_menu(contents(PANEL))
    menu_code = code_only(menu)

    # El patrón que rompía los menús fijaba height en el Loader y forzaba la
    # raíz cargada a 0 (el Loader explícito manda sobre el item y le quita
    # sus bindings). El Loader debe medirse por su contenido.
    assert "id: menuLoader" in menu
    loader_start = menu.rfind("Loader {", 0, menu.index("id: menuLoader"))
    assert loader_start >= 0
    loader = code_only(brace_block(menu, loader_start))
    assert "width: parent.width" in loader
    assert re.search(r"^\s*height\s*:", loader, re.M) is None
    assert re.search(
        r"^\s*height:\s*item\s*\?\s*item\.height", menu_code, re.M) is None
    assert "active: menu.open || menu.visible" in loader
    assert "sourceComponent: menu.sourceComponent" in loader

    # Alto real del contenido, con implicitHeight del Loader como respaldo.
    assert "readonly property real contentHeight: Math.max(" in menu
    assert "holder.childrenRect.height, menuLoader.implicitHeight" in menu
    assert "readonly property real desiredHeight: menu.contentHeight + 16" in menu
    assert "readonly property real maxScroll: Math.max(0," in menu
    assert "menu.contentHeight - (menu.height - 16)" in menu


def test_floating_menu_content_is_above_click_swallowing_background() -> None:
    menu = floating_menu(contents(PANEL))
    holder = brace_block(menu, menu.index("id: holder") - len("Item {\n            "))
    # El contenedor de filas va por encima del MouseArea que se traga los
    # clics del fondo; si no, las filas no reciben la pulsación.
    assert "z: 1" in holder
    assert menu.index("MouseArea {") < menu.index("id: holder")
    assert "anchors.fill: parent" in menu
    assert "enabled: menu.open" in menu


def test_menu_roots_have_explicit_height_matching_content() -> None:
    wifi = contents(WIFI_MENU)
    bluetooth = contents(BLUETOOTH_MENU)
    audio = contents(AUDIO_MENU)
    panel = contents(PANEL)

    # Raíces de los menús desplegables: height explícito (antes sólo tenían
    # implicitHeight o nada, y el Loader las dejaba en 0).
    assert re.search(r"(?m)^    height: implicitHeight$", wifi)
    assert re.search(r"(?m)^    implicitHeight: column\.implicitHeight$", bluetooth)
    assert re.search(r"(?m)^    height: implicitHeight$", bluetooth)
    assert re.search(r"(?m)^    implicitHeight: list\.implicitHeight$", audio)
    assert re.search(r"(?m)^    height: implicitHeight$", audio)

    # Los menús de grabación y Actividades del panel también miden su Column.
    for marker in ("id: recordMenu", "id: activitiesMenu"):
        index = panel.index(marker)
        start = panel.rfind("FloatingMenu {", 0, index)
        block = code_only(brace_block(panel, start))
        assert re.search(
            r"sourceComponent:\s*Component\s*\{\s*Column\s*\{[^}]*"
            r"height:\s*implicitHeight",
            block,
            re.DOTALL,
        ), marker


def test_floating_menu_stays_inside_host_and_scrolls_when_needed() -> None:
    menu = floating_menu(contents(PANEL))

    # Abre arriba o abajo según el hueco real del Flickable, sin solaparse
    # con el disparador ni salirse del host.
    assert "const below = Math.max(0, origin.y + host.height" in menu
    assert "- menu.parent.height - menu.gap);" in menu
    assert "const above = Math.max(0, -origin.y - menu.gap);" in menu
    assert "menu.placedAbove = menu.above" in menu
    assert "&& above > below);" in menu
    assert "y: menu.placedAbove ? -menu.height - 6 : parent.height + 6" in menu
    assert "height: menu.availableSpace > 0" in menu
    assert "Math.min(menu.desiredHeight, menu.availableSpace)" in menu
    assert "menu.hostFound ? 0 : menu.desiredHeight" in menu
    assert "clip: true" in menu

    # Si el contenido no cabe en el hueco, se desplaza con rueda/arrastre y
    # el arrastre sólo compite con los clics cuando realmente hay scroll.
    assert "WheelHandler {" in menu
    assert "DragHandler {" in menu
    assert "enabled: menu.maxScroll > 0" in menu
    assert "menu.scrollOffset" in menu
    assert "visible: menu.maxScroll > 0" in menu


def test_outside_point_handler_keeps_presses_inside_open_menu_and_trigger() -> None:
    panel = contents(PANEL)

    item_contains = slice_between(
        panel, "function itemContains(item, sx, sy)", "function menuContains")
    assert "item.mapToItem(null, 0, 0)" in item_contains
    assert "sx >= p.x && sx <= p.x + item.width" in item_contains
    assert "sy >= p.y && sy <= p.y + item.height" in item_contains

    menu_contains = slice_between(
        panel, "function menuContains(item, sx, sy)", "function pointInsideOpenMenu")
    assert "item && item.open && root.itemContains(item, sx, sy)" in menu_contains

    inside = slice_between(
        panel, "function pointInsideOpenMenu(sx, sy)", "function toggleMenu")
    for target in (
        "sinksMenu", "sourcesMenu", "bluetoothMenu", "networkMenu",
        "recordMenu", "activitiesMenu",
    ):
        assert f"menuContains({target}, sx, sy)" in inside, target
    for trigger in (
        "volumeSlider", "micSlider", "bluetoothTile", "networkTile",
        "recordPill", "activitiesTile",
    ):
        assert f"itemContains({trigger}, sx, sy)" in inside, trigger
    assert "pomodoroCard.containsScenePoint(sx, sy)" in inside

    handler = slice_between(panel, "PointHandler {", "RowLayout {")
    assert "root.pointInsideOpenMenu(point.scenePosition.x," in handler
    assert "root.closeMenus();" in handler


def test_wifi_rows_and_actions_call_quickshell_networking_apis() -> None:
    panel = contents(PANEL)
    wifi = contents(WIFI_MENU)

    toggle = slice_between(panel, "function toggleNetwork(network)", "// Conectar una red segura")
    assert "if (network.connected)" in toggle
    assert "root.wifiDevice.disconnect();" in toggle
    assert "network.disconnect();" in toggle
    assert "network.connect();" in toggle

    connect = slice_between(
        panel, "function connectWifiNetwork(network, password)", "// Olvidar una red")
    assert "network.connectWithPsk(psk);" in connect
    assert "network.connect();" in connect

    forget = slice_between(
        panel, "function forgetWifiNetwork(network)", "// Conectar una red manual")
    assert "network.forget();" in forget

    manual = slice_between(
        panel, "function connectWifiManual(ssid, password)", "// ── Actividades")
    assert '"nmcli", "device", "wifi", "connect"' in manual
    assert "Quickshell.execDetached(cmd);" in manual

    # Cableado del menú al panel.
    assert "onActivated: (network) => root.toggleNetwork(network)" in panel
    assert "onPskSubmitted: (network, password) => root.connectWifiNetwork(network, password)" in panel
    assert "onForgetRequested: (network) => root.forgetWifiNetwork(network)" in panel
    assert "onManualRequested: (ssid, password) => root.connectWifiManual(ssid, password)" in panel

    # Emisión de señales desde las filas y botones del menú.
    assert "signal activated(var network)" in wifi
    assert "signal pskSubmitted(var network, string password)" in wifi
    assert "signal forgetRequested(var network)" in wifi
    assert "signal manualRequested(string ssid, string password)" in wifi
    assert "root.activated(entry.modelData);" in wifi
    assert "root.handleActivated(entry.modelData)" in wifi
    assert "root.pskSubmitted(network, password)" in wifi
    assert "root.forgetRequested(entry.modelData)" in wifi
    assert "root.manualRequested(ssid, password)" in wifi
    assert "root.submitPassword()" in wifi

    # Los botones Conectar/Desconectar/Olvidar van por encima del MouseArea
    # de la fila (z 2) para que sus clics no abran el formulario ni actúen
    # dos veces.
    row = slice_between(wifi, "StyledSurface {\n                id: row", "Timer {")
    disconnect_button = brace_block(row, row.index("id: disconnectButton") - len("StyledSurface {\n                    "))
    forget_button = brace_block(row, row.index("id: forgetButton") - len("StyledSurface {\n                    "))
    assert "z: 2" in disconnect_button
    assert "z: 2" in forget_button
    assert "anchors.fill: parent" in disconnect_button
    assert "anchors.fill: parent" in forget_button
    assert "onClicked: root.handleActivated(entry.modelData)" in row


def test_bluetooth_rows_and_actions_call_quickshell_bluetooth_apis() -> None:
    panel = contents(PANEL)
    bluetooth = contents(BLUETOOTH_MENU)

    toggle = slice_between(
        panel, "function toggleBluetoothDevice(device)", "// Olvidar (desemparejar)")
    assert "if (device.connected)" in toggle
    assert "device.disconnect();" in toggle
    assert "device.connect();" in toggle

    forget = slice_between(
        panel, "function forgetBluetoothDevice(device)", "// Emparejar un dispositivo")
    assert "device.forget();" in forget

    pair = slice_between(
        panel, "function pairBluetoothDevice(device)", "function scanBluetooth()")
    assert "device.pair();" in pair

    # Cableado del menú al panel y escaneo al abrir.
    assert "onActivated: (device) => root.toggleBluetoothDevice(device)" in panel
    assert "onForgetRequested: (device) => root.forgetBluetoothDevice(device)" in panel
    assert "onPairRequested: (device) => root.pairBluetoothDevice(device)" in panel
    assert "onScanRequested: root.scanBluetooth()" in panel
    assert 'root.toggleMenu("bluetooth")' in panel
    assert "root.scanBluetooth();" in panel

    # Emisión de señales desde filas y botones.
    assert "signal activated(var device)" in bluetooth
    assert "signal scanRequested()" in bluetooth
    assert "signal forgetRequested(var device)" in bluetooth
    assert "signal pairRequested(var device)" in bluetooth
    assert "root.activated(row.modelData)" in bluetooth
    assert "root.pairRequested(row.modelData)" in bluetooth
    assert "root.forgetRequested(row.modelData)" in bluetooth
    assert "root.scanRequested()" in bluetooth

    # Botones Conectar/Desconectar y Olvidar/Emparejar por encima del
    # MouseArea de la fila.
    row = slice_between(bluetooth, "delegate: StyledSurface {", "Timer {")
    connect_button = brace_block(
        row, row.index("id: connectButton") - len("StyledSurface {\n                    "))
    action_button = brace_block(
        row, row.index("id: actionButton") - len("StyledSurface {\n                    "))
    assert "z: 2" in connect_button
    assert "z: 2" in action_button
    assert "anchors.fill: parent" in connect_button
    assert "anchors.fill: parent" in action_button
    assert "onClicked: root.activated(row.modelData)" in row


def test_audio_menu_root_measures_content_and_selects_devices() -> None:
    audio = contents(AUDIO_MENU)
    panel = contents(PANEL)

    assert "height: implicitHeight" in audio
    assert "root.selected(modelData)" in audio
    assert "Pipewire.preferredDefaultAudioSink = node;" in panel
    assert "Pipewire.preferredDefaultAudioSource = node;" in panel
    assert "onSelected: (node) =>" in panel


def test_connectivity_ui_avoids_qtquick_controls_and_hardcoded_colors() -> None:
    for path in (PANEL, WIFI_MENU, BLUETOOTH_MENU, AUDIO_MENU):
        text = contents(path)
        assert "import QtQuick.Controls" not in text, path.name
        assert HEX_COLOR.search(text) is None, path.name
