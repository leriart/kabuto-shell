"""Contrato de la categoría "Configs rápidas" del menú secundario.

El panel es QML puro: no se puede levantar en los tests, así que aquí se
comprueba lo que no debe volver por descuido: que la categoría exista y sea la
primera, que el botón de engranaje de la barra la abra, que el panel hable con
`kabuto-wm` (y no con D-Bus de KDE), que el brillo use el CLI, que "no
molestar" suppresses el chip de notificaciones y que "mantener despierto" use
el protocolo Wayland de inactividad.
"""

from __future__ import annotations

import re
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]

SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
SLIDER = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSlider.qml"
TILE = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickTile.qml"
MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "AudioDeviceMenu.qml"
EXPANDABLE = REPOSITORY_ROOT / "modules" / "secondmenu" / "ExpandableBlock.qml"
BLUETOOTH_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "BluetoothDeviceMenu.qml"
BLUETOOTH_HELPERS = REPOSITORY_ROOT / "modules" / "secondmenu" / "BluetoothDevice.js"
MINI_TILE = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickMiniTile.qml"
BUTTON = REPOSITORY_ROOT / "modules" / "bar" / "QuickSettingsButton.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
CHIP = REPOSITORY_ROOT / "modules" / "bar" / "NotificationChip.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
BAR_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "BarIcons.js"

BASE_CATEGORIES = re.compile(
    r"baseCategories:\s*\[(.*?)\]",
    re.DOTALL,
)


def base_categories() -> str:
    """Cuerpo de la lista de categorías del menú secundario."""
    contents = SECOND_MENU.read_text(encoding="utf-8")
    match = BASE_CATEGORIES.search(contents)

    assert match is not None, "SecondMenu.qml no declara baseCategories"
    return match.group(1)


def test_the_quick_settings_category_is_the_first_one() -> None:
    """La categoría nueva va primera: es la que se abre desde el engranaje."""
    categories = base_categories()
    first = re.search(r"\{(.*?)\}", categories, re.DOTALL)

    assert first is not None
    assert 'key: "rapidas"' in first.group(1)


def test_the_quick_settings_category_has_its_label_and_icon() -> None:
    categories = base_categories()

    assert 'label: "Configs rápidas"' in categories
    assert 'icon: "preferences-system"' in categories


def test_the_second_menu_loads_the_quick_settings_panel() -> None:
    """El raíl tiene que saber qué panel pintar para esa categoría."""
    contents = SECOND_MENU.read_text(encoding="utf-8")

    assert 'root.category === "rapidas"' in contents
    assert "quickComponent" in contents
    assert "QuickSettingsPanel" in contents


def test_the_second_menu_relays_the_power_request() -> None:
    """El tile de sesión pide el menú de energía: lo propaga hacia arriba."""
    contents = SECOND_MENU.read_text(encoding="utf-8")

    assert "signal powerRequested()" in contents
    assert "onPowerRequested: root.powerRequested()" in contents


def test_the_quick_settings_panel_uses_the_cli() -> None:
    """Brillo, captura y grabación pasan por `kabuto-wm`."""
    contents = PANEL.read_text(encoding="utf-8")

    assert '"kabuto-wm"' in contents
    assert '"brightness"' in contents
    assert '"screenshot"' in contents
    assert '"record"' in contents


def test_the_quick_settings_panel_does_not_talk_to_kde_directly() -> None:
    """El panel es agnóstico: nada de D-Bus de KDE."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "qdbus6" not in contents
    assert "org.kde" not in contents


def test_the_quick_settings_panel_uses_pipewire_for_the_audio_sliders() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "Pipewire.defaultAudioSink" in contents
    assert "Pipewire.defaultAudioSource" in contents


def test_the_quick_settings_panel_uses_quickshell_for_the_radios() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "Networking.wifiEnabled" in contents
    assert "Bluetooth.defaultAdapter" in contents


def test_the_quick_settings_panel_marks_the_session_tile() -> None:
    """El tile de sesión es el que abre el menú de energía."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "signal powerRequested()" in contents
    assert "root.powerRequested()" in contents


def test_the_panel_names_every_slider() -> None:
    """Volumen, micrófono y brillo se identifican en el propio control."""
    contents = PANEL.read_text(encoding="utf-8")

    assert 'label: "Volumen"' in contents
    assert 'label: "Micrófono"' in contents
    assert 'label: "Brillo"' in contents


def test_the_radio_tiles_are_always_shown() -> None:
    """Red y Bluetooth siempre están: sin radio se muestran apagados."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "visible: root.hasWifi" not in contents
    assert "visible: root.hasBluetooth" not in contents
    assert "No disponible" in contents


def test_the_power_tile_is_filled_on_performance() -> None:
    """El perfil de energía en performance se pinta entero."""
    contents = PANEL.read_text(encoding="utf-8")

    assert 'active: root.powerProfile === "performance"' in contents


def test_the_session_tile_shares_the_grid() -> None:
    """Sesión es un cuadrado más de la rejilla, no una fila aparte."""
    contents = PANEL.read_text(encoding="utf-8")

    assert 'title: "Sesión"' in contents
    assert "title: \"Sesión\"" in contents


def test_the_clock_uses_a_twelve_hour_format() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    # Hora y minutos se calculan en 12 horas: "hh" de Qt sin ap daría 24 h.
    assert "clock.date.getHours() % 12" in contents
    assert "hour === 0 ? 12 : hour" in contents
    assert "clock.date.getMinutes()" in contents
    assert "text: root.clockHourText" in contents
    assert "text: root.clockMinuteText" in contents
    assert 'toString(clock.date, "ap")' in contents
    assert '"hh:mm AP"' not in contents


def test_the_slider_marks_the_overdrive_range() -> None:
    """El tramo 100–150 % del volumen va en el color de exceso."""
    contents = SLIDER.read_text(encoding="utf-8")

    assert "Qt.darker(Theme.m3Primary, 1.6)" in contents
    assert "normalMaximum" in contents
    # La marca del 100 % y el tramo de exceso sólo se pintan si el tope
    # supera el 100 % (volumen); en micro y brillo no aplican.
    mark = contents[contents.index("Marca del 100 %"):contents.index("MouseArea {")]
    assert "visible: root.maximum > root.normalMaximum" in mark
    excess = contents[contents.index("Tramo de exceso"):contents.index("Asa: marca")]
    assert "visible: root.maximum > root.normalMaximum" in excess


def test_the_slider_reports_the_percentage() -> None:
    contents = SLIDER.read_text(encoding="utf-8")

    assert "signal moved(real value)" in contents
    assert "percent" in contents


def test_the_slider_measures_the_percentage_from_the_normal_maximum() -> None:
    """El 100 % del volumen es 1.0, no el tope de 1.5: si no, marca 67 %."""
    contents = SLIDER.read_text(encoding="utf-8")

    assert "readonly property real percent: root.normalMaximum > 0" in contents
    assert "Math.round((root.shownValue / root.normalMaximum) * 100)" in contents


def test_the_slider_carries_a_label() -> None:
    """Cada slider dice qué controla: sin eso no hay identificativo."""
    contents = SLIDER.read_text(encoding="utf-8")

    assert "property string label" in contents
    assert "root.label" in contents


def test_the_tile_paints_its_active_state() -> None:
    contents = TILE.read_text(encoding="utf-8")

    assert "StyledSurface {" in contents
    assert "variant: root.accented" in contents
    assert '? "primary"' in contents
    assert 'hover.hovered ? "focus" : "chip"' in contents
    assert 'Theme.surfaceItemColor("primary")' in contents
    assert "Theme.iconTint" in contents
    assert "Theme.text" in contents


def test_the_expandable_block_fades_its_content_in() -> None:
    """Al abrir, el alto crece y el contenido se funde: no aparece de golpe.

    Con ``visible`` atado al estado, al cerrar el bloque se corta en seco y
    al abrir el contenido salta dentro de un hueco que ya está abierto.
    """
    contents = EXPANDABLE.read_text(encoding="utf-8")

    assert "property bool expanded: false" in contents
    assert "property real progress:" in contents
    assert "Behavior on progress" in contents
    assert "height: holder.implicitHeight * root.progress" in contents
    assert "opacity: root.progress" in contents
    assert "clip: true" in contents


def test_every_dropdown_of_the_panel_uses_a_floating_menu() -> None:
    """Los seis desplegables (audio, micrófono, Bluetooth, grabación, redes y
    Actividades) flotan sobre el contenido en vez de empujar las tiles."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "component FloatingMenu: Item" in contents
    floating_menu = contents[
        contents.index("component FloatingMenu"):
        contents.index("Flickable {")
    ]
    assert "StyledSurface {" in floating_menu
    assert 'variant: "popup"' in floating_menu
    assert contents.count("FloatingMenu {") == 6
    assert "open: root.showSinks" in contents
    assert "open: root.showSources" in contents
    assert "open: root.recordOptionsOpen" in contents
    assert "open: root.bluetoothMenuOpen" in contents
    assert "open: root.networkMenuOpen" in contents
    assert "open: root.activitiesMenuOpen" in contents


def test_las_tarjetas_del_heroe_y_bloques_pliegan_solo_con_fundido() -> None:
    """Sin escala ni desplazamiento vertical al alternar tarjetas o pliegues."""
    contents = PANEL.read_text(encoding="utf-8")
    for name in ("calendarView", "ringsView", "phraseView", "musicView"):
        start = contents.index(f"id: {name}")
        block = contents[start:start + 600]
        assert "scale:" not in block, name
        assert "Behavior on scale" not in block, name
    expandable = EXPANDABLE.read_text(encoding="utf-8")
    assert "transform: Translate" not in expandable
    assert "Behavior on opacity" not in expandable
    assert "opacity: root.progress" in expandable
    assert "Behavior on progress" in expandable


def test_the_floating_menu_overlays_without_pushing_the_layout() -> None:
    """El menú se pinta encima (z 30) pegado a su disparador, con borde y
    un MouseArea que se traga los clics para que no crucen a las tiles."""
    contents = PANEL.read_text(encoding="utf-8")
    menu = contents[contents.index("component FloatingMenu"):contents.index("Flickable {")]

    assert "default property alias content: holder.data" in menu
    assert "z: 30" in menu
    assert "opacity: menu.open ? 1 : 0" in menu
    assert "visible: opacity > 0" in menu
    # Transición en fundido puro: sin escala ni deslizamiento desde el disparador.
    assert "Behavior on opacity" in menu
    assert "scale: menu.open ? 1.0 : 0.96" not in menu
    assert "Behavior on scale" not in menu
    assert "transform: Translate" not in menu
    assert "Behavior on y" not in menu
    assert "holder.childrenRect.height, menuLoader.implicitHeight" in menu
    assert "readonly property real desiredHeight: menu.contentHeight + 16" in menu
    assert "y: menu.placedAbove ? -menu.height - 6 : parent.height + 6" in menu
    # El alto se limita al hueco visible y el menú se desplaza con arrastre
    # o rueda si hay más filas de las que caben.
    assert "menu.availableSpace > 0" in menu
    assert "DragHandler {" in menu
    assert "WheelHandler {" in menu
    assert "menu.scrollOffset" in menu
    assert "clip: true" in menu
    assert "StyledSurface {" in menu
    assert "radius: Theme.radius + 4" in menu
    assert 'variant: "popup"' in menu
    assert "showBorder: true" in menu
    assert "MouseArea {" in menu
    assert "anchors.fill: parent" in menu


def test_only_one_floating_menu_opens_at_a_time() -> None:
    """Abrir uno cierra los demás; el fondo cierra el que esté abierto."""
    contents = PANEL.read_text(encoding="utf-8")

    any_open = contents[
        contents.index("readonly property bool anyMenuOpen"):
        contents.index("function closeMenus")
    ]
    for flag in ("showSinks", "showSources", "bluetoothMenuOpen",
                 "networkMenuOpen", "recordOptionsOpen"):
        assert flag in any_open

    close = contents[
        contents.index("function closeMenus"):
        contents.index("function toggleMenu")
    ]
    for flag in ("showSinks", "showSources", "bluetoothMenuOpen",
                 "networkMenuOpen", "recordOptionsOpen"):
        assert f"root.{flag} = false;" in close

    toggle = contents[
        contents.index("function toggleMenu"):
        contents.index("component FloatingMenu")
    ]
    assert toggle.index("root.closeMenus();") < toggle.index("root.showSinks = true")
    assert "root.scanBluetooth();" in toggle

    # Clic fuera de los menús (en el contenido): los cierra.
    assert "enabled: root.anyMenuOpen" in contents
    assert "onClicked: root.closeMenus()" in contents


def test_the_tile_animates_its_icon_and_texts_with_the_background() -> None:
    """El icono saltaba de color mientras el chip se fundía: eso se notaba.

    Sobre todo en la luz nocturna, donde el icono y el subtítulo cambian con
    el nivel y el fondo tarda lo mismo en fundirse.
    """
    contents = TILE.read_text(encoding="utf-8")

    assert "property color iconColor:" in contents
    assert "property color textColor:" in contents
    assert "property color subtitleColor:" in contents
    assert "Behavior on iconColor" in contents
    assert "Behavior on textColor" in contents
    assert "Behavior on subtitleColor" in contents
    assert "colorizationColor: root.iconColor" in contents


def test_the_tile_fades_its_subtitle_when_it_changes() -> None:
    """El subtítulo cambia al cyclar el nivel: se funde en vez de saltar."""
    contents = TILE.read_text(encoding="utf-8")

    assert "onTextChanged:" in contents
    # El fundido se aplica sólo al subtítulo, no al Column entero (título
    # incluido).
    assert "target: subtitle" in contents
    assert 'property: "opacity"' in contents
    assert "NumberAnimation on opacity" not in contents
    assert "subtitleFade.restart()" in contents


def test_the_night_light_applies_the_last_level_and_confirms_at_once() -> None:
    """El nivel no debe volver atrás ni esperar al poll de un segundo.

    Un ``Process`` vivo no reinicia con ``setCommand``: la pulsación se
    perdía y el estado pintado a la espera volvía al anterior.
    """
    contents = PANEL.read_text(encoding="utf-8")

    assert "property string nightLightPending" in contents
    assert "root.nightLightPending = next" in contents
    assert "if (!nightLightSet.running)" in contents
    assert "function applyNightLight(level)" in contents
    assert "root.applyNightLight(root.nightLightPending)" in contents
    assert 'root.refreshStatus("nightlight")' in contents
    # El Proceso de Quickshell avisa con onExited, no con onFinished.
    assert "onExited: (exitCode) =>" in contents


def test_the_bluetooth_tile_shows_the_device_and_its_battery() -> None:
    """La tile nombra el dispositivo conectado y lleva su icono."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "subtitle: root.bluetoothSubtitle()" in contents
    assert "subtitleIconSource: root.bluetoothDeviceIcon()" in contents
    assert "expanded: root.bluetoothMenuOpen" in contents
    assert "chevronSource: root.chevronIcon" in contents
    assert "BluetoothDevice.batteryText(" in contents
    assert "BluetoothDevice.iconNames(" in contents


def test_the_bluetooth_menu_scans_connects_and_disconnects() -> None:
    """El menú escanea, conecta y desconecta; el estado del dispositivo manda."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "BluetoothDeviceMenu {" in contents
    assert "onScanRequested: root.scanBluetooth()" in contents
    assert "onActivated: (device) => root.toggleBluetoothDevice(device)" in contents
    assert "device.connect()" in contents
    assert "device.disconnect()" in contents
    assert "root.adapter.discovering = true" in contents
    # Al abrir el menú se escanea: si no, la lista sale vacía.
    assert 'root.toggleMenu("bluetooth")' in contents


def test_the_bluetooth_menu_lists_the_devices_with_their_icon() -> None:
    contents = BLUETOOTH_MENU.read_text(encoding="utf-8")

    assert "BluetoothDevice.batteryText(" in contents
    assert "BluetoothDevice.iconNames(" in contents
    assert "Escanear" in contents
    assert "Escaneando" in contents
    assert "signal activated(var device)" in contents
    assert "signal scanRequested()" in contents


def test_the_tile_accepts_an_icon_next_to_the_subtitle() -> None:
    """El iconito del dispositivo va con el subtítulo, no en su sitio."""
    contents = TILE.read_text(encoding="utf-8")

    assert "property string subtitleIconSource" in contents
    assert "source: root.subtitleIconSource" in contents


def test_the_user_card_carries_the_hour_the_date_and_the_greeting() -> None:
    """El usuario va en una tarjeta con su estilo, no suelto arriba."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "id: userCard" in contents
    assert "Theme.chip" in contents
    # Bordes redondos en kabuto; rectos con perfiles rectos/chaflanados.
    assert "radius: root.heroRadius" in contents
    assert "(Theme.roundness === 0 || Theme.cutCorners) ? 0 : 28" in contents
    assert "Greeting.greeting(clock.date.getHours())" in contents
    assert "Theme.fontJP" in contents
    assert "text: root.clockHourText" in contents
    assert "text: root.clockMinuteText" in contents
    assert 'toString(clock.date, "ap")' in contents
    assert 'toString(clock.date, "dddd")' in contents
    assert 'toString(clock.date, "d MMM yyyy")' in contents


def test_the_user_card_is_on_the_left_and_the_sliders_on_the_right() -> None:
    """El héroe ocupa la izquierda del RowLayout y la derecha se reparte el
    ancho que sobra."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "RowLayout {" in contents
    assert contents.index("id: userCard") < contents.index("id: slidersColumn")
    hero = contents[contents.index("id: userCard"):contents.index("id: recordWrap")]
    assert "Layout.fillHeight: true" in hero
    assert "Math.max(256, Math.min(300, content.width * 0.37))" in contents
    right = contents[contents.index("id: slidersColumn"):]
    assert "Layout.fillWidth: true" in right
    assert "Layout.fillHeight: true" in right


def test_the_tiles_stay_below_the_user_and_the_sliders() -> None:
    """Los sliders van arriba a la derecha y la rejilla debajo; el estado al
    final."""
    contents = PANEL.read_text(encoding="utf-8")

    assert contents.index("id: userCard") < contents.index("id: slidersColumn")
    assert contents.index("id: slidersColumn") < contents.index("id: tilesGrid")
    assert contents.index("id: tilesGrid") < contents.index("id: statusText")


def test_the_normal_tiles_are_small_rectangles() -> None:
    """Las tiles sin desplegable son rectángulos de dos cuadrados de ancho."""
    contents = MINI_TILE.read_text(encoding="utf-8")

    assert "implicitWidth: 128" in contents
    assert "implicitHeight: 56" in contents
    assert "radius: Theme.radius" in contents
    assert "StyledSurface {" in contents
    assert "variant: root.accented" in contents
    assert 'hover.hovered ? "focus" : "chip"' in contents
    assert 'Theme.surfaceItemColor("primary")' in contents
    assert "property string stateText" in contents
    assert "signal activated()" in contents
    # Icono y textos comparten el mismo eje: los Text con margen lateral
    # también se centran, si no quedan corridos a la izquierda.
    assert contents.count("anchors.horizontalCenter: parent.horizontalCenter") >= 3
    assert "horizontalAlignment: Text.AlignHCenter" in contents


def test_the_panel_uses_the_small_tiles_for_the_ones_without_a_dropdown() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    # Diez mini-tiles fijas (incluidas KRunner y Vista general) más el tile
    # condicional de SteamOS (Modo juego).
    assert contents.count("QuickMiniTile {") == 12
    # Las que llevan desplegable siguen siendo rectangulares y anchas.
    assert contents.count("QuickTile {") == 3
    assert "id: tilesGrid" in contents
    assert "columns: 4" in contents


def test_the_style_tile_replaces_the_wifi_one_in_the_grid() -> None:
    """El cambio rápido de estilo ocupa el hueco que dejó el WiFi."""
    contents = PANEL.read_text(encoding="utf-8")

    assert 'title: "Paleta"' in contents
    assert "stateText: StyleCycle.label(ThemeStyle.style)" in contents
    assert "onActivated: root.cycleStyle()" in contents
    # El WiFi ya no está en la rejilla: vive en la fila de las anchas.
    grid = contents[contents.index("id: tilesGrid"):contents.index("id: statusText")]
    assert "title: \"WiFi\"" not in grid


def test_the_wide_tiles_open_the_grid_and_the_small_ones_follow() -> None:
    """La rejilla abre con Bluetooth y Red (dos columnas cada una); las mini-tiles
    ocupan las celdas restantes (la de SteamOS sólo si está disponible)."""
    contents = PANEL.read_text(encoding="utf-8")
    grid = contents[contents.index("id: tilesGrid"):contents.index("id: statusText")]

    assert "GridLayout {" in contents[:contents.index("id: tilesGrid")]
    assert grid.count("Layout.columnSpan: 2") == 3
    assert grid.index("Layout.columnSpan: 2") < grid.index("QuickMiniTile {")
    assert grid.count("QuickMiniTile {") == 12


def test_the_wide_tiles_keep_their_order() -> None:
    """Bluetooth y red en la rejilla; grabación en el héroe."""
    contents = PANEL.read_text(encoding="utf-8")

    assert contents.index('title: "Bluetooth"') < contents.index(
        "title: root.networkTitle()")
    # La grabación vive como control compacto en la esquina del héroe.
    assert contents.index("id: userCard") < contents.index(
        "id: recordPill") < contents.index("id: slidersColumn")


def test_the_tiles_fill_the_width_of_the_category() -> None:
    """La rejilla ocupa todo el ancho y el alto que dejan los sliders."""
    contents = PANEL.read_text(encoding="utf-8")

    block = re.search(
        r"id: tilesGrid\s*\n\s*Layout\.fillWidth: ([^\n]+)\s*\n\s*"
        r"Layout\.fillHeight: ([^\n]+)",
        contents,
    )
    assert block is not None
    assert block.group(1).strip() == "true"
    assert block.group(2).strip() == "true"


def test_the_small_tiles_share_the_width_without_a_cap() -> None:
    """Cuatro columnas uniformes reparten el ancho entero: sin tope de 128."""
    contents = PANEL.read_text(encoding="utf-8")
    grid = contents[contents.index("id: tilesGrid"):contents.index("id: statusText")]

    assert "columns: 4" in grid
    assert "uniformCellWidths: true" in grid
    assert "columnSpacing: 8" in grid
    assert "rowSpacing: 8" in grid
    assert "miniTileWidth" not in contents
    # Cada mini-tile se estira a su celda en vez de fijar un ancho.
    mini = grid[grid.index("QuickMiniTile {"):]
    assert mini.count("Layout.fillWidth: true") == 12


def test_the_small_tiles_grow_to_fill_the_menu() -> None:
    """Las mini-tiles se estiran en alto hasta llenar la categoría."""
    contents = PANEL.read_text(encoding="utf-8")
    grid = contents[contents.index("id: tilesGrid"):contents.index("id: statusText")]

    assert "uniformCellHeights: true" in grid
    assert "miniTileHeight" not in contents
    # Mínimo de 56 px para que no se aplanen si el submenú sale corto.
    assert grid.count('Layout.minimumHeight: 56') == 15
    mini = grid[grid.index("QuickMiniTile {"):]
    assert mini.count("Layout.fillHeight: true") == 12


def test_the_tiles_grid_has_four_columns_and_the_conditional_steamos_tile() -> None:
    """Tres tiles anchas de dos columnas y diez mini-tiles fijas llenan cuatro
    filas; en SteamOS se suma el tile discreto de Modo juego."""
    contents = PANEL.read_text(encoding="utf-8")
    grid = contents[contents.index("id: tilesGrid"):contents.index("id: statusText")]

    assert "columns: 4" in grid
    assert grid.count("Layout.columnSpan: 2") == 3
    assert grid.count("QuickMiniTile {") == 12
    assert "miniTileHeight" not in contents

    marker = grid.index('title: "Modo juego"')
    steamos = grid[grid.rfind("QuickMiniTile {", 0, marker):marker + 300]
    assert "visible: root.steamosAvailable" in steamos
    assert 'lineIconName: "games"' in steamos
    assert "onActivated: root.enterSteamGameMode()" in steamos


def test_the_content_fills_the_menu_with_a_minimum_height() -> None:
    """El contenido reparte el alto disponible y hace scroll si el submenú
    baja del mínimo; las filas no se miden a mano."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "contentHeight: content.height" in contents
    # Cuatro filas de rejilla (la nueva fila de Actividades/KRunner/Vista
    # general) necesitan más alto mínimo que las tres anteriores.
    assert "height: Math.max(scroll.height, HandheldMode.enabled ? 624 : 512)" in contents
    assert "interactive: contentHeight > height" in contents
    assert "fixedHeight" not in contents
    assert "statusReserve" not in contents
    body = contents[contents.index("id: content"):contents.index("id: userCard")]
    assert "RowLayout {" in body
    assert "anchors.fill: parent" in body


def test_the_tile_content_is_centered_vertically() -> None:
    """Con la tile alta, el icono y los textos van en el centro."""
    contents = MINI_TILE.read_text(encoding="utf-8")

    # El contenido no cuelga del borde de arriba: va en un bloque centrado.
    assert "anchors.verticalCenter: parent.verticalCenter" in contents
    # Y ese bloque agrupa icono, título y estado.
    assert "id: content" in contents


def test_the_network_tile_shows_the_wifi_or_the_wired_connection() -> None:
    """El tile de red es el WiFi si lo hay; si no, la conexión por cable."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "readonly property var wiredDevice" in contents
    assert "DeviceType.Wired" in contents
    assert 'return root.hasWifi ? "WiFi" : "Red"' in contents
    assert "return root.wiredConnected ? \"Conectado\" : \"Sin conexión\"" in contents
    # Sin WiFi no hay desplegable: ese tile sólo enciende y apaga.
    assert "expandable: root.hasWifi" in contents


def test_the_network_tile_turns_the_wired_connection_on_and_off() -> None:
    """Con el cable hay que poder apagar y prender la conexión."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "function toggleWired()" in contents
    assert "root.wiredDevice.disconnect()" in contents
    assert "root.wiredNetwork.connect()" in contents


def test_the_wifi_menu_lists_the_networks_and_connects_to_them() -> None:
    """El desplegable del WiFi muestra las redes y se conecta a ellas."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "readonly property var wifiNetworks" in contents
    assert "WifiNetworkMenu {" in contents
    assert "networks: root.wifiNetworks" in contents
    assert "onActivated: (network) => root.toggleNetwork(network)" in contents


def test_the_dropdowns_stay_anchored_to_their_own_trigger() -> None:
    """Cada menú flotante vive dentro de su disparador, después de él y
    abierto por la misma señal que su tile o slider."""
    contents = PANEL.read_text(encoding="utf-8")

    volume = contents[contents.index("// Volumen"):contents.index("// Micrófono")]
    assert volume.index("id: volumeSlider") < volume.index("FloatingMenu {")
    assert "open: root.showSinks" in volume

    mic = contents[contents.index("// Micrófono"):contents.index("// Brillo")]
    assert mic.index("id: micSlider") < mic.index("FloatingMenu {")
    assert "open: root.showSources" in mic

    bluetooth = contents[
        contents.index("// Bluetooth: el menú sale justo debajo."):
        contents.index("// Red: con WiFi abre las redes")
    ]
    assert bluetooth.index("QuickTile {") < bluetooth.index("FloatingMenu {")
    assert "open: root.bluetoothMenuOpen" in bluetooth

    network = contents[
        contents.index("// Red: con WiFi abre las redes"):
        contents.index("QuickMiniTile {")
    ]
    assert network.index("QuickTile {") < network.index("FloatingMenu {")
    assert "open: root.networkMenuOpen" in network

    record = contents[
        contents.index("id: recordWrap"):contents.index("// ── Derecha")
    ]
    assert record.index("id: recordPill") < record.index("FloatingMenu {")
    assert "open: root.recordOptionsOpen" in record
    assert "above: true" in record
    # Los disparadores de los sliders y de las radios usan el mismo toggle.
    assert 'onToggled: root.toggleMenu("sinks")' in contents
    assert 'onToggled: root.toggleMenu("sources")' in contents
    assert 'onToggled: root.toggleMenu("bluetooth")' in contents
    assert 'onToggled: root.toggleMenu("network")' in contents
    assert 'onClicked: root.toggleMenu("record")' in contents


def test_the_hero_groups_profile_clock_and_recording() -> None:
    """El héroe lleva arriba perfil, saludo y reloj, y abajo la grabación;
    su menú de opciones sale hacia arriba por encima de las tiles."""
    contents = PANEL.read_text(encoding="utf-8")
    hero = contents[contents.index("id: userCard"):contents.index("// ── Derecha")]

    assert hero.index("id: userRow") < hero.index("id: clockRow")
    assert hero.index("id: clockRow") < hero.index("id: recordWrap")
    assert "anchors.bottom: parent.bottom" in hero
    assert "z: (root.recordOptionsOpen || root.pomodoroMenuOpen) ? 30 : 0" in contents
    # El menú de grabación puede sobresalir a la derecha del héroe, con
    # tope de 300 px acotado al ancho útil del panel en pantallas estrechas.
    assert "Math.min(300" in hero
    assert "Opciones de grabación" in hero


def test_the_profile_card_fills_the_panel_height() -> None:
    """El héroe y la columna derecha comparten el alto completo del panel."""
    contents = PANEL.read_text(encoding="utf-8")
    hero = contents[contents.index("id: userCard"):contents.index("id: recordWrap")]

    assert "Layout.fillHeight: true" in hero
    right = contents[contents.index("id: slidersColumn"):]
    assert "Layout.fillHeight: true" in right
    # La tarjeta ya no se iguala a mano con los sliders: manda el RowLayout.
    assert "slidersColumn.height" not in contents
    assert "userContent.implicitHeight + 24" not in contents


def test_the_tiles_do_not_repeat_what_the_colour_already_says() -> None:
    """Ni "Inactivo" ni "Activo": el color del chip ya lo dice."""
    contents = PANEL.read_text(encoding="utf-8")

    assert '"Inactivo"' not in contents
    assert '"Activo"' not in contents
    assert '"Apagado"' not in contents
    # "No disponible" sólo queda en el mensaje del slider sin backend.
    assert contents.count('"No disponible"') == 1
    assert "unavailableText" in contents


def test_the_profile_card_uses_the_album_cover_blurred() -> None:
    """El fondo de la tarjeta es la carátula del álbum, desenfocada."""
    contents = PANEL.read_text(encoding="utf-8")

    assert 'import "../music/ArtUrls.js" as ArtUrls' in contents
    assert "root.cardBackgroundSource" in contents
    # F5: decode fijo sin bindings a la geometría (recargar al redimensionar
    # era el coste); 640x360 sobra para ~300 px desenfocados.
    hero = contents[
        contents.index("id: cardBackground"):
        contents.index("id: cardWaves")
    ]
    assert "sourceSize.width: 640" in hero
    assert "sourceSize.height: 360" in hero
    assert "sourceSize.width: Math" not in hero
    assert "blurEnabled: true" in contents
    # El fondo va bien difuso: se lee como color de fondo, no como foto.
    assert "blur: 3.0" in contents
    # Capa de oscurecimiento suave para que el texto resalte sin tapar la
    # foto y las tarjetas translúcidas dejen ver el blur. El tinte sale de
    # Theme.heroTintColor (perfil activo, incluido ReCore) y su opacidad.
    assert "Qt.rgba(Theme.heroTintColor.r, Theme.heroTintColor.g," in contents
    assert "Theme.heroTintColor.b, Theme.heroTintOpacity)" in contents
    assert "Qt.rgba(Theme.surface.r" not in contents
    assert "opacity: Theme.heroImageOpacity" in contents
    assert '"#3D000000"' not in contents


def test_the_hero_cards_use_profile_surfaces() -> None:
    """Las tarjetas internas del héroe y la píldora de grabación usan las
    superficies del perfil activo, sin fondos de cristal fijos."""
    contents = PANEL.read_text(encoding="utf-8")
    insight = contents[
        contents.index("id: heroInsightCard"):
        contents.index("id: calendarView")
    ]
    phrase = contents[
        contents.index("id: phraseCard"):
        contents.index("// El fondo alterna la tarjeta")
    ]

    for card in (insight, phrase):
        assert "radius: Theme.radius" in card
        assert "Rectangle {" in card
        assert "Qt.alpha(Theme.chipHover, 0.94)" in card
        assert "Qt.alpha(Theme.chip, 0.86)" in card
        assert "border.width" not in card
        assert "Theme.m3OnSurface.b, 0.18" not in card
    # Nada de los fondos anteriores tipo vidrio blanco.
    assert "insightHover.hovered ? 0.68 : 0.52" not in contents
    assert "phraseHover.hovered ? 0.68 : 0.52" not in contents
    # La píldora de grabación usa el perfil y conserva su acento de error.
    record_id = contents.index("id: recordPill")
    record = contents[
        contents.rfind("Rectangle {", 0, record_id):
        contents.index("HoverHandler {", record_id)
    ]
    assert "Rectangle {" in record
    assert "Theme.m3ErrorContainer" in record
    assert "Theme.chipHover" in record
    assert "Theme.chip" in record
    assert "border.width" not in record


def test_the_avatar_sits_above_the_clock() -> None:
    """Perfil compacto arriba (nombre y saludo con punto) y reloj en línea
    debajo, con la hora de un lado y los minutos del otro."""
    contents = PANEL.read_text(encoding="utf-8")

    assert contents.index("id: userRow") < contents.index("id: greetingRow")
    assert contents.index("id: greetingRow") < contents.index("id: clockRow")
    # El saludo comparte el bloque del perfil, con su punto de acento.
    profile = contents[
        contents.index("id: userRow"):contents.index("id: clockRow")
    ]
    assert "id: userName" in profile
    assert "id: avatarBox" in profile
    # Anillo circular concéntrico con el recorte del avatar.
    avatar = profile[profile.index("id: avatarBox"):profile.index("id: userName")]
    assert "id: avatarClip" in avatar
    assert "radius: Theme.recorePalette ? 0 : width / 2" in avatar
    assert "width: parent.width - (Theme.recorePalette ? 0 : 4)" in avatar
    # ReCore/ReCore Paper usan avatar cuadrado con borde line de 1 px; el
    # resto conserva el anillo circular sin borde.
    assert "border.width: Theme.recorePalette ? 1 : 0" in avatar
    assert "showBorder: Theme.recorePalette" in contents
    assert "font.pixelSize: 19" in profile
    assert "font.pixelSize: 15" in profile
    assert "color: Theme.m3Primary" in profile
    # Reloj en una sola línea: hora blanca y minutos en acento, ambos a 56
    # px con peso Black, ya no apilados.
    assert "id: clockStack" not in contents
    assert contents.index("id: clockDigits") < contents.index("id: clockHours")
    assert contents.index("id: clockHours") < contents.index("id: clockMinutes")
    assert contents.index("id: clockMinutes") < contents.index("id: clockMeta")
    hours = contents[
        contents.index("id: clockHours"):contents.index("id: clockMinutes")
    ]
    minutes = contents[
        contents.index("id: clockMinutes"):contents.index("id: clockMeta")
    ]
    assert "font.pixelSize: 56" in hours
    assert "font.weight: Font.Black" in hours
    assert "color: Theme.text" in hours
    assert "font.pixelSize: 56" in minutes
    assert "font.weight: Font.Black" in minutes
    assert "color: Theme.m3Primary" in minutes
    # A la derecha: día en mayúsculas, fecha y A.M./P.M. en acento.
    meta = contents[
        contents.index("id: clockMeta"):contents.index("id: heroInsightCard")
    ]
    assert 'toString(clock.date, "dddd")' in meta
    assert 'toString(clock.date, "d MMM yyyy")' in meta
    assert 'toString(clock.date, "ap")' in meta
    assert "color: Theme.m3Primary" in meta
    # Avatar en el perfil compacto.
    assert "width: 64" in contents
    assert "radius: width / 2" in contents
    assert "width: 52" in contents
    assert "height: 30" in contents
    # Bordes bien redondos: ClippingRectangle recorta con el radio (un
    # Rectangle normal sólo recortaría al rectángulo y la carátula del
    # fondo se saldría por las esquinas).
    assert "radius: root.heroRadius" in contents
    # El recorte va en la tarjeta y en su fondo.
    assert contents.count("ClippingRectangle {") >= 2


def test_the_hero_card_swaps_between_calendar_and_system_rings() -> None:
    """La tarjeta bajo el reloj muestra la semana actual y, con un clic,
    cambia a los anillos de CPU, RAM, GPU, swap, red y temperatura."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "property bool heroCardShowsRings: false" in contents
    assert "id: heroInsightCard" in contents
    assert "id: calendarView" in contents
    assert "id: ringsView" in contents
    assert "onClicked: root.toggleHeroCard()" in contents
    assert "panelSettings.setHeroCard(" in contents
    assert "panelSettings.setHeroCard(root.heroCardShowsRings ? \"rings\" : \"calendar\")" in contents
    # Calendario: semana actual y hoy resaltado.
    assert 'readonly property var weekDayLabels: ["L", "M", "M", "J", "V", "S", "D"]' in contents
    assert "readonly property var currentWeekDays:" in contents
    assert "id: calendarMonth" in contents
    assert "isToday" in contents
    assert "text: root.monthTitle" in contents
    assert "modelData.isToday" in contents
    # Anillos: mismas métricas que el monitor del sistema.
    metrics = contents[
        contents.index("readonly property var heroMetrics:"):
        contents.index("readonly property var dailyPhrase:")
    ]
    for label in ("CPU", "RAM", "GPU", "Swap", "Red", "Temp"):
        assert f'label: "{label}"' in metrics
    for prop in ("cpuUsage", "ramUsage", "gpuUsage", "swapUsage",
                 "networkUsage", "temperature"):
        assert f"property int {prop}: 0" in contents
        assert f"root.{prop}" in metrics
    assert "import QtQuick.Shapes" in contents
    assert "PathAngleArc {" in contents
    assert "function metricRingText(metric)" in contents
    assert "text: root.metricRingText(modelData)" in contents
    # Los puntitos indican que la tarjeta se puede alternar.
    assert "root.heroCardShowsRings\n                                        ? Qt.alpha(Theme.m3OnSurface, 0.25)\n                                        : Theme.m3Primary" in contents


def test_the_quick_panel_receives_the_system_metrics() -> None:
    """SecondMenu pasa las métricas globales al panel para los anillos."""
    contents = SECOND_MENU.read_text(encoding="utf-8")
    quick = contents[
        contents.index("id: quickComponent"):
        contents.index("id: desktopConfigsComponent")
    ]

    for prop in ("cpuUsage", "ramUsage", "gpuUsage", "swapUsage",
                 "networkUsage", "temperature"):
        assert f"{prop}: root.{prop}" in quick


def test_the_hero_shows_a_daily_quote() -> None:
    """La tarjeta inferior muestra el anime, la cita y el personaje del día,
    con letra grande para que se lea bien; sin referencia/episodio."""
    contents = PANEL.read_text(encoding="utf-8")
    phrases = (REPOSITORY_ROOT / "modules" / "secondmenu" / "Phrases.js").read_text(
        encoding="utf-8")

    assert 'import "./Phrases.js" as Phrases' in contents
    assert "readonly property var dailyPhrase: Phrases.phraseFor(clock.date)" in contents
    assert "id: phraseCard" in contents
    assert '"Frase del día"' in contents
    assert "text: root.dailyPhrase.series" in contents
    assert "root.dailyPhrase.themes" not in contents
    assert 'text: "«" + root.dailyPhrase.quote + "»"' in contents
    assert "root.dailyPhrase.character" in contents
    assert "root.dailyPhrase.reference" not in contents
    view = contents[
        contents.index("id: phraseView"):
        contents.index("id: musicView")
    ]
    assert "readonly property real phraseQuoteDefaultSize: 14" in contents
    assert "property real phraseQuotePixelSize: phraseQuoteDefaultSize" in contents
    assert "font.pixelSize: root.phraseQuotePixelSize" in view
    assert "maximumLineCount: 4" in view
    assert "height: 124" in contents
    assert "function phraseFor(date)" in phrases
    for text in (
        "Code Geass",
        "Naruto",
        "Anohana",
        "Golden Time",
        "Toradora!",
        "Clockwork Planet",
        "Clannad",
        "Fairy Tail",
        "Shigatsu wa Kimi no Uso",
        "Kiznaiver",
        "Plastic Memories",
        "No tienes que conocer el mañana. ¡Por eso podemos darlo todo hoy!",
        "Gracias por existir",
        "El mundo no cambiará solo con palabras bonitas",
        "Nunca me retracto de mis palabras. ¡Ese es mi camino ninja!",
        "Tengo miedo. No quiero estar sola",
        "Espero que algún día vuelvas a reunirte con la persona que tanto aprecias",
    ):
        assert text in phrases
    assert phrases.count("        quote: ") == 48
    # Barajado por ciclos: sin repetir hasta agotar las 48 frases.
    assert "function rawOrder(cycle)" in phrases
    assert "function orderForCycle(cycle)" in phrases
    assert "function makeRandom(seed)" in phrases
    assert "var day = dayNumber(date)" in phrases
    assert "var cycle = Math.floor(day / count)" in phrases
    assert "orderForCycle(cycle)[position]" in phrases
    assert "reading" not in phrases
    assert "meaning" not in phrases
    assert "themes" not in phrases


def test_the_daily_quote_shrinks_only_when_it_does_not_fit() -> None:
    """La cita conserva los 14 px si cabe; si es demasiado grande se reduce
    sólo lo necesario para caber en su hueco y no tapar el resto."""
    contents = PANEL.read_text(encoding="utf-8")
    view = contents[
        contents.index("id: phraseView"):
        contents.index("id: musicView")
    ]

    assert "function fitPhraseQuote()" in contents
    assert "readonly property real phraseQuoteDefaultSize: 14" in contents
    assert "readonly property real phraseQuoteMinSize: 9" in contents
    # Empieza por el tamaño actual y sólo baja si el texto no cabe o se
    # truncaría; en cuanto cabe se queda con ese tamaño.
    assert "for (let size = root.phraseQuoteDefaultSize;" in contents
    assert "size >= root.phraseQuoteMinSize; size -= 0.25)" in contents
    assert "measure.implicitHeight <= availableHeight" in contents
    assert "!measure.truncated" in contents
    assert "chosen = size;" in contents
    assert "root.phraseQuotePixelSize = chosen;" in contents
    assert "root.phraseQuotePixelSize = root.phraseQuoteDefaultSize;" in contents
    # Medidor invisible con el mismo ajuste que la cita real y reajuste al
    # cambiar el texto o el ancho del hueco.
    assert "id: phraseQuoteMeasure" in view
    assert "id: phraseQuoteSlot" in view
    assert "onTextChanged: root.fitPhraseQuote()" in view
    assert "onWidthChanged: root.fitPhraseQuote()" in view
    assert "onHeightChanged: root.fitPhraseQuote()" in view
    assert "Component.onCompleted: root.fitPhraseQuote()" in view
    # La cita real nunca se sale de su hueco aunque llegue al mínimo.
    assert "font.pixelSize: root.phraseQuotePixelSize" in view
    assert "anchors.fill: parent" in view
    assert "verticalAlignment: Text.AlignVCenter" in view
    assert "clip: true" in view


def test_the_phrase_card_swaps_with_music_info_and_controls() -> None:
    """La tarjeta inferior alterna entre la frase y la música, con
    información de la pista y botones anterior, play/pausa y siguiente."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "property bool phraseCardShowsMusic: false" in contents
    assert "id: phraseView" in contents
    assert "id: musicView" in contents
    assert "onClicked: root.togglePhraseCard()" in contents
    assert "panelSettings.setPhraseCard(" in contents
    assert "panelSettings.setPhraseCard(root.phraseCardShowsMusic ? \"music\" : \"phrase\")" in contents
    # Información de la pista.
    for prop in ("mediaTitle", "mediaArtist", "mediaAlbum", "mediaCover",
                 "mediaTimeText"):
        assert f"root.{prop}" in contents
    # Sin barra de progreso: la tarjeta queda más compacta y limpia.
    assert "mediaProgress" not in contents
    assert "height: 124" in contents
    assert "width: parent.width * root.mediaProgress" not in contents
    # La portada usa la URL resuelta (no `source.length`, que siempre es
    # indefinido en un Image y dejaba la imagen invisible).
    assert "source: root.mediaCover" in contents
    assert "source.length" not in contents
    assert "visible: root.mediaCover.length > 0" in contents
    for token in ("trackTitle", "trackArtist", "trackAlbum", "isPlaying"):
        assert f"albumPlayer.{token}" in contents
    # Controles.
    assert "component HeroMediaButton: Item" in contents
    assert "media-skip-backward-symbolic" in contents
    assert "media-playback-start-symbolic" in contents
    assert "media-playback-pause-symbolic" in contents
    assert "media-skip-forward-symbolic" in contents
    assert "root.albumPlayer.previous()" in contents
    assert "root.albumPlayer.togglePlaying()" in contents
    assert "root.albumPlayer.next()" in contents


def test_the_hero_card_choices_are_remembered() -> None:
    """PanelSettings guarda qué tarjeta se eligió en cada hueco y el panel
    la restaura al cargar, sin reiniciar nada."""
    contents = PANEL.read_text(encoding="utf-8")
    settings = (
        REPOSITORY_ROOT / "modules" / "secondmenu" / "PanelSettings.qml"
    ).read_text(encoding="utf-8")

    assert "PanelSettings {" in contents
    assert "root.heroCardShowsRings = panelSettings.heroCard === \"rings\"" in contents
    assert "root.phraseCardShowsMusic = panelSettings.phraseCard === \"music\"" in contents
    assert "property string heroCard: \"calendar\"" in settings
    assert "property string phraseCard: \"phrase\"" in settings
    assert "function setHeroCard(value)" in settings
    assert "function setPhraseCard(value)" in settings
    assert 'value !== "calendar" && value !== "rings"' in settings
    assert 'value !== "phrase" && value !== "music"' in settings
    assert "JSON.stringify" in settings
    assert "heroCard: root.heroCard === \"rings\" ? \"rings\" : \"calendar\"" in settings
    assert "phraseCard: root.phraseCard === \"music\" ? \"music\" : \"phrase\"" in settings


def test_the_profile_card_has_the_audio_wave_behind() -> None:
    """La onda del audio va detrás del perfil y la hora, sobre el fondo."""
    contents = PANEL.read_text(encoding="utf-8")

    assert 'import "../music"' in contents
    assert "id: cardWaves" in contents
    assert "waveStyle: true" in contents
    # Menos transparente para que se vea bien sobre la capa oscura.
    assert "opacity: 0.72" in contents
    # A todo el ancho de la tarjeta y a media altura, y fuera de la máscara
    # del fondo: dentro, el radio la cortaba por las esquinas.
    assert "anchors.left: parent.left" in contents
    assert "anchors.right: parent.right" in contents
    assert "height: parent.height / 2" in contents
    # Va después del fondo y antes del contenido de la tarjeta.
    assert contents.index("id: cardBackground") < contents.index("id: cardWaves")
    assert contents.index("id: cardWaves") < contents.index("id: userContent")
    # Y dentro del recorte con radio, para no salirse por las esquinas.
    assert contents.index("id: cardWaves") < contents.index("id: userContent")
    assert "radius: root.heroRadius" in contents


def test_the_quick_settings_button_resolves_its_icon_by_theme_name() -> None:
    contents = BUTTON.read_text(encoding="utf-8")

    assert "IconResolver.firstOf(" in contents
    assert "BarIcons.quickSettingsNames()" in contents
    assert "signal activated()" in contents


def test_the_bar_opens_the_quick_settings_from_the_gear_button() -> None:
    """El engranaje de la barra abre la categoría, no el calendario."""
    contents = BAR.read_text(encoding="utf-8")

    assert "QuickSettingsButton" in contents
    assert 'openSecondMenu("rapidas")' in contents


def test_the_gear_button_is_in_both_orientations() -> None:
    """En horizontal y en vertical: el acceso es el mismo."""
    contents = BAR.read_text(encoding="utf-8")

    assert contents.count("QuickSettingsButton {") >= 2
    assert "hQuickSettings" in contents


def test_the_shell_keeps_the_quick_state_globally() -> None:
    """No molestar y mantener despierto son de toda la shell."""
    contents = SHELL.read_text(encoding="utf-8")

    assert "property QtObject quickState" in contents
    assert "property bool doNotDisturb" in contents
    assert "property bool keepAwake" in contents


def test_the_shell_inhibits_the_idle_with_the_wayland_protocol() -> None:
    """Mantener despierto usa IdleInhibitor sobre una ventana auxiliar."""
    contents = SHELL.read_text(encoding="utf-8")

    assert "import Quickshell.Wayland" in contents
    assert "IdleInhibitor" in contents
    assert "implicitWidth: 1" in contents
    assert "implicitHeight: 1" in contents
    assert "visible: shellRoot.quickState.keepAwake" in contents


def test_do_not_disturb_suppresses_the_notification_chip() -> None:
    """El chip se esconde, pero el historial sigue guardando."""
    contents = CHIP.read_text(encoding="utf-8")

    assert "property bool suppressed" in contents
    assert "root.suppressed" in contents


def test_the_bar_passes_the_disturbance_state_to_the_chip() -> None:
    contents = BAR.read_text(encoding="utf-8")

    assert "suppressed:" in contents


def test_the_bar_icons_know_the_quick_settings_gear() -> None:
    contents = BAR_ICONS.read_text(encoding="utf-8")

    assert "function quickSettingsNames()" in contents
    assert "preferences-system" in contents


@pytest.mark.parametrize(
    "path",
    [PANEL, SLIDER, TILE, BUTTON],
    ids=lambda path: path.name,
)
def test_the_new_components_resolve_their_icons_by_theme_name(path: Path) -> None:
    """Ningún icono nuevo puede depender de un glifo o de un tema concreto."""
    contents = path.read_text(encoding="utf-8")

    assert "\\u{F" not in contents
    assert "Theme.fontIcon" not in contents


def test_only_the_panel_in_the_active_screen_queries_the_system() -> None:
    """Hay un menú por monitor: consultar en los dos duplica procesos."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "property bool active: false" in contents
    assert "onActiveChanged" in contents
    assert "function refresh()" in contents


def test_the_status_reads_go_through_one_batch_invocation() -> None:
    """Brillo, perfil, luz nocturna, grabación y SteamOS se leen con una
    sola invocación `kabuto-wm status --parts ... --json`."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "id: statusQuery" in contents
    assert '"kabuto-wm", "status", "--parts"' in contents
    assert '"brightness,power,nightlight,record,steamos"' in contents
    assert '"--json"' in contents
    assert "function refreshStatus(parts)" in contents
    assert "if (!root.active || statusQuery.running)" in contents
    # Ya no existen las invocaciones sueltas de lectura como Process.
    for stale in (
        'command: ["kabuto-wm", "brightness"]',
        'command: ["kabuto-wm", "power-profile"]',
        'command: ["kabuto-wm", "nightlight"]',
        'command: ["kabuto-wm", "record", "status"]',
        'command: ["kabuto-wm", "steamos", "status"]',
        "id: brightnessQuery",
        "id: profileQuery",
        "id: recordStatus",
        "id: nightLightQuery",
        "id: steamosQuery",
    ):
        assert stale not in contents, stale
    # Los setters y acciones manuales siguen siendo comandos propios.
    assert '"brightness", "--set"' in contents
    assert '"nightlight", "--level", level' in contents
    assert '"nightlight", "--off"' in contents
    assert '"record", root.recording ? "stop" : "start"' in contents
    assert 'command: ["kabuto-wm", "record", "settings"]' in contents
    assert 'command: ["kabuto-wm", "steamos", "game-mode"]' in contents
    assert '"kabuto-wm", "power-profile", "--set", next' in contents


def test_the_status_batch_parse_is_tolerant_and_ignores_part_errors() -> None:
    """El JSON de una línea se parsea completo y, si falla, se rescata la
    última línea que empiece por `{`; una parte `{"error": ...}` se ignora
    sin tumbar el resto del batch."""
    contents = PANEL.read_text(encoding="utf-8")

    batch = contents[
        contents.index("function parseBatchStatus(text)"):
        contents.index("function enterSteamGameMode()")
    ]
    assert "JSON.parse(raw)" in batch
    assert 'const lines = raw.split("\\n");' in batch
    assert 'line.charAt(0) !== "{"' in batch
    assert "JSON.parse(line)" in batch
    assert "function isPartError(part)" in contents
    assert "part.available === undefined" in contents
    for part, applier in (
        ("brightness", "applyBrightnessState"),
        ("power", "applyPowerProfileState"),
        ("nightlight", "applyNightLightState"),
        ("record", "applyRecordPayload"),
        ("steamos", "applySteamOSState"),
    ):
        assert f"if (!root.isPartError(doc.{part}))" in batch
        assert f"root.{applier}(doc.{part});" in batch
    # El error de datos de brillo/luz (available presente) no es error de
    # parte: se sigue tratando como antes.
    assert 'if (typeof payload.error === "string" && payload.error.length > 0' in contents
    assert "&& payload.available === undefined)" in contents
    assert 'root.setStatus("No se pudieron leer los estados", true);' in contents
    # El poll de grabación pide sólo su parte; el refresh de 5 s, el batch.
    assert 'root.refreshStatus("record")' in contents
    assert "onTriggered: root.refreshStatus()" in contents
    assert "onTriggered: root.refreshStatus(\"record\")" in contents


def test_the_second_menu_marks_the_panel_as_active_only_when_visible() -> None:
    contents = SECOND_MENU.read_text(encoding="utf-8")

    assert "active: root.active" in contents


def test_the_slider_follows_the_pointer_while_dragging() -> None:
    """El brillo tarda cientos de ms en confirmar: si el asa espera la
    lectura, se queda atrás y pega saltos al soltar."""
    contents = SLIDER.read_text(encoding="utf-8")

    assert "property bool dragging: false" in contents
    assert "readonly property real shownValue" in contents
    assert "root.dragging ? root.dragValue : root.value" in contents
    assert "root.shownValue" in contents


def test_the_slider_stops_animating_while_the_pointer_is_down() -> None:
    contents = SLIDER.read_text(encoding="utf-8")

    assert "enabled: !root.dragging" in contents


def test_the_panel_does_not_let_a_stale_read_pull_the_brightness_back() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "root.brightnessPercent = value" in contents
    assert "!brightnessSlider.dragging" in contents
    assert "!brightnessSet.running" in contents
    assert "!brightnessDebounce.running" in contents


def test_the_slider_can_expand_a_device_list() -> None:
    """Chevron opcional: sólo los sliders de audio lo llevan."""
    contents = SLIDER.read_text(encoding="utf-8")

    assert "property bool expandable: false" in contents
    assert "property bool expanded: false" in contents
    assert "property string chevronSource" in contents
    assert "signal toggled()" in contents
    assert "root.expanded ? 180 : 0" in contents
    assert "root.toggled()" in contents


def test_the_slider_percentage_makes_room_for_the_chevron() -> None:
    contents = SLIDER.read_text(encoding="utf-8")

    assert "anchors.right: root.expandable ? chevron.left : parent.right" in contents


def test_the_device_menu_lists_devices_with_a_check() -> None:
    assert MENU.exists(), "falta modules/secondmenu/AudioDeviceMenu.qml"
    contents = MENU.read_text(encoding="utf-8")

    assert "property var devices" in contents
    assert "property string defaultName" in contents
    assert "signal selected(var node)" in contents
    assert "root.selected(modelData)" in contents
    assert "No hay dispositivos" in contents


def test_the_audio_sliders_offer_the_device_list() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "AudioDeviceMenu {" in contents
    assert "property bool showSinks" in contents
    assert "property bool showSources" in contents
    assert "Pipewire.preferredDefaultAudioSink = node" in contents
    assert "Pipewire.preferredDefaultAudioSource = node" in contents
    # Los dos sliders de audio y las tiles de Bluetooth y Actividades llevan
    # su chevron; la grabación usa su propio control compacto con flecha.
    assert contents.count("expandable: true") == 4


def test_the_device_lists_filter_monitors_and_streams() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert 'endsWith(".monitor")' in contents
    assert "isStream" in contents
    assert "PwNodeType.Audio" in contents
    assert "PwNodeType.Sink" in contents
    assert "PwNodeType.Source" in contents


def test_the_night_light_tile_cycles_levels() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "property string nightLightLevel" in contents
    assert "property var nightLightChoices" in contents
    assert '"nightlight", "--level", level' in contents
    assert '"nightlight", "--off"' in contents
    assert "Luz nocturna" in contents
    assert "available: root.nightLightAvailable" in contents
    assert "BarIcons.nightLightNames()" in contents


def test_the_night_light_poll_only_runs_while_open() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    # La luz nocturna ya no tiene timer propio: va en el refresh unificado de
    # 5 s, que sólo vive con el panel abierto.
    assert "id: nightLightPoll" not in contents
    assert "id: statusRefresh" in contents
    assert "Refresh unificado de 5 s" in contents
    status_refresh = contents[contents.index("id: statusRefresh"):]
    assert "interval: 5000" in status_refresh
    assert "onTriggered: root.refreshStatus()" in contents
    assert "statusRefresh.running = false" in contents


def test_bar_icons_offer_night_light_names() -> None:
    contents = BAR_ICONS.read_text(encoding="utf-8")

    assert "function nightLightNames()" in contents
    assert '"night-light"' in contents


def test_the_unavailable_cards_look_like_the_wifi_tile() -> None:
    """Las tarjetas sin backend se apagan igual que el tile de WiFi."""
    slider = SLIDER.read_text(encoding="utf-8")
    tile = TILE.read_text(encoding="utf-8")

    assert "opacity: root.available ? 1 : 0.55" not in slider
    assert re.search(r"opacity: root\.available \? 1 : 0\.5\b", slider)
    assert re.search(r"opacity: root\.available \? 1 : 0\.5\b", tile)


def test_the_night_light_cli_errors_are_not_swallowed() -> None:
    """Un CLI obsoleto ("comando desconocido") debe verse, no fallar en silencio."""
    contents = PANEL.read_text(encoding="utf-8")

    query = contents[contents.index("id: statusQuery"):contents.index("id: brightnessSet")]
    assert "stderr: StdioCollector" in query
    setter = contents[contents.index("id: nightLightSet"):contents.index("id: recordSettingsQuery")]
    assert "stderr: StdioCollector" in setter


def test_an_unavailable_tile_is_not_painted_as_active() -> None:
    """Sin backend la cápsula se apaga: el "No disponible" se ve como el WiFi."""
    contents = TILE.read_text(encoding="utf-8")

    assert "readonly property bool accented: root.active && root.available" in contents
    assert "StyledSurface {" in contents
    assert "variant: root.accented" in contents
    assert '? "primary"' in contents
    assert "opacity: root.available ? 1 : 0.5" in contents


def test_the_panel_marks_the_unavailable_tiles_with_available() -> None:
    """El panel declara la disponibilidad; el componente la pinta y la bloquea."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "available: root.hasWifi" in contents
    assert "available: root.hasBluetooth" in contents
    assert "available: root.powerChoices.length > 0" in contents
    assert "available: root.hasWifi || root.hasBluetooth" in contents
    assert "available: root.nightLightAvailable" in contents
    assert "enabled: root.hasWifi" not in contents
    assert "enabled: root.nightLightAvailable" not in contents


def test_a_tile_can_have_a_chevron() -> None:
    contents = TILE.read_text(encoding="utf-8")

    assert "property bool expandable: false" in contents
    assert "property bool expanded: false" in contents
    assert "property string chevronSource" in contents
    assert "signal toggled()" in contents
    assert "root.expanded ? 180 : 0" in contents


def test_the_recording_tile_opens_its_options() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert 'command: ["kabuto-wm", "record", "settings"]' in contents
    assert '["kabuto-wm", "record", "set", key, value]' in contents
    assert "recordOptionsOpen" in contents
    assert "Opciones de grabación" in contents


def test_the_recording_control_is_a_discreet_corner_pill() -> None:
    """La grabación es una píldora pequeña en la esquina inferior derecha:
    icono para grabar/detener y flecha para abrir sus opciones."""
    contents = PANEL.read_text(encoding="utf-8")
    record = contents[
        contents.index("id: recordWrap"):
        contents.index("FloatingMenu {", contents.index("id: recordWrap"))
    ]

    assert "id: recordPill" in record
    assert "anchors.right: parent.right" in record
    assert "anchors.bottom: parent.bottom" in record
    assert "width: 52" in record
    assert "height: 30" in record
    assert "radius: 15" in record
    assert "anchors.leftMargin: 9" in record
    assert "implicitSize: 14" in record
    assert "anchors.rightMargin: 8" in record
    assert "implicitSize: 11" in record
    assert "anchors.rightMargin: 26" in record
    assert 'IconResolver.firstOf([\n                                    "media-record", "record"' in record
    assert "id: recordChevron" in record
    assert "rotation: root.recordOptionsOpen ? 180 : 0" in record
    assert "onClicked: root.toggleRecording()" in record
    assert 'onClicked: root.toggleMenu("record")' in record
    # Ya no es una tile ancha de cristal con título y cronómetro.
    assert "QuickTile {" not in record
    assert 'title: "Grabación"' not in contents
    assert "formatElapsed" not in contents
    assert "recordElapsed" not in contents


def test_the_recording_control_reads_state_and_pause_from_the_cli() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "property bool recordPaused: false" in contents
    assert "function applyRecordPayload(payload)" in contents
    assert "root.recordPaused = payload.paused === true;" in contents
    toggle = contents[
        contents.index("id: recordToggle"):contents.index("id: steamosGameMode")
    ]
    assert "root.applyRecordPayload(payload);" in toggle
    # La lectura de grabación va en el batch: su parte aplica el mismo payload.
    assert "root.applyRecordPayload(doc.record);" in contents


def test_the_recording_options_cover_the_agreed_choices() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    for label in ("Nativa", "1080p", "720p", "H.264", "HEVC", "VP9", "AV1",
                  "Sistema", "Micrófono", "Sin audio"):
        assert label in contents
    assert 'root.setRecordOption("cursor"' in contents


def test_the_recording_options_are_queued_and_merged_with_the_current_map() -> None:
    """Dos cambios seguidos no paran/rebasan recordSet ni dejan claves
    undefined: se encolan por clave (gana el último valor) y se fusionan."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "property var recordPendingOptions: ({})" in contents
    set_option = contents[
        contents.index("function setRecordOption(key, value)"):
        contents.index("function flushRecordOption()")
    ]
    assert "recordSet.command" not in set_option
    assert "root.recordPendingOptions = pending;" in set_option
    assert "root.flushRecordOption();" in set_option

    flush = contents[
        contents.index("function flushRecordOption()"):
        contents.index("function applyRecordSettings(payload)")
    ]
    assert "if (recordSet.running)" in flush
    assert 'recordSet.command = ["kabuto-wm", "record", "set", key, value];' in flush
    assert "recordSet.running = true;" in flush
    assert "delete next[key];" in flush

    apply = contents[
        contents.index("function applyRecordSettings(payload)"):
        contents.index("function applyBrightnessState(payload)")
    ]
    assert "Object.assign({}, root.recordOptions, options)" in apply
    assert "root.recordOptions = options;" not in apply
    assert "typeof payload[key] === \"string\"" in apply
    # El siguiente valor pendiente se lanza cuando termina el proceso actual.
    record_set = contents[
        contents.index("id: recordSet"):
        contents.index("id: statusRefresh")
    ]
    assert "onExited:" in record_set
    assert "root.flushRecordOption();" in record_set


def test_the_floating_menu_uses_real_above_and_below_space_and_updates_on_scroll() -> None:
    """El hueco superior se mide con -origin.y (no con origin.y, que daba 0
    con el disparador debajo) y el alto se limita al hueco real sin mínimo
    forzado que desborde el host; se recalcula al desplazar o redimensionar."""
    contents = PANEL.read_text(encoding="utf-8")
    menu = contents[contents.index("component FloatingMenu"):contents.index("Flickable {")]

    assert "const below = Math.max(0, origin.y + host.height" in menu
    assert "const above = Math.max(0, -origin.y - menu.gap);" in menu
    assert "const above = Math.max(0, origin.y - menu.gap);" not in menu
    assert "Math.max(96, menu.availableSpace)" not in menu
    assert "Math.max(96," not in menu
    assert "Math.min(menu.desiredHeight, menu.availableSpace)" in menu
    assert "menu.hostFound ? 0 : menu.desiredHeight" in menu
    # Recalcula con contentY/tamaño del host y del disparador.
    assert "target: menu.scrollHost" in menu
    assert "function onContentYChanged()" in menu
    assert "function onHeightChanged()" in menu
    assert "target: menu.parent" in menu
    assert "function onYChanged()" in menu
    # Los menús flotantes llevan nombre accesible. Este build de Qt no
    # expone el enum Accessible.Menu (warning si se fuerza), así que el role
    # queda fuera y el contrato útil es el nombre.
    assert "Accessible.name: menu.accessibleName" in menu
    assert "accessibleName: \"Menú\"" in menu

    # Comprobación matemática de la geometría corregida con un disparador
    # cerca del borde inferior del Flickable (host de 400 px, disparador a
    # 300 px de su borde superior, 50 px de alto): arriba caben 294 px y
    # abajo sólo 44 px, así que se abre hacia arriba sin recortarse.
    host_height, parent_height, parent_y, gap = 400, 50, 300, 6
    origin_y = -parent_y
    below = max(0, origin_y + host_height - parent_height - gap)
    above = max(0, -origin_y - gap)
    desired_height = 260
    assert (below, above) == (44, 294)
    placed_above = below < min(desired_height, 160) and above > below
    assert placed_above
    available = above if placed_above else below
    assert min(desired_height, available) == desired_height
    assert min(desired_height, available) <= available
    # Cerca del borde superior se mantiene hacia abajo y el alto se limita al
    # hueco real (sin desbordar).
    origin_y = 0
    below = max(0, origin_y + host_height - parent_height - gap)
    above = max(0, -origin_y - gap)
    assert above == 0 and below == 344
    assert min(desired_height, below) == desired_height
    # Si el hueco inferior es menor que el contenido, se acota sin mínimo
    # forzado de 96 px que sobresaldría del host.
    below = 80
    assert min(desired_height, below) == 80 <= below


def test_escape_closes_the_quick_settings_floating_menu_before_the_submenu() -> None:
    contents = PANEL.read_text(encoding="utf-8")
    second = SECOND_MENU.read_text(encoding="utf-8")

    close = contents[
        contents.index("function closeMenus()"):
        contents.index("function itemContains")
    ]
    assert "const hadMenu = root.anyMenuOpen;" in close
    assert "root.pomodoroMenuOpen = false;" in close
    assert "root.activitiesMenuOpen = false;" in close
    assert "return hadMenu;" in close

    assert "readonly property var quickPanel: root.category === \"rapidas\"" in second
    close_quick = second[
        second.index("function closeQuickMenus()"):
        second.index("function openNotificationApp")
    ]
    assert "root.quickPanel.anyMenuOpen" in close_quick
    assert "root.quickPanel.closeMenus()" in close_quick
    shortcut = second[
        second.index("Shortcut {"):
        second.index("MouseArea {", second.index("Shortcut {"))
    ]
    assert 'sequence: "Escape"' in shortcut
    assert "enabled: root.active && !root.overlayOpen" in shortcut
    assert "if (root.closeQuickMenus())" in shortcut
    assert shortcut.index("root.closeQuickMenus()") < shortcut.index("root.close();")


def test_the_capture_timer_waits_for_overlays_to_close() -> None:
    contents = PANEL.read_text(encoding="utf-8")
    start = contents.index("id: screenshotLaunchTimer")
    timer = contents[start:contents.index("id: screenshot", start + 1)]
    assert "interval: 250" in timer
    assert "screenshot.running = true" in timer


def test_the_profile_cover_resets_between_tracks_and_falls_back_to_avatar() -> None:
    """Si fallan todas las carátulas, el fondo usa el avatar y no queda roto.

    Al cambiar de pista el índice vuelve a cero para probar la primera
    candidata de la canción nueva.
    """
    contents = PANEL.read_text(encoding="utf-8")

    assert 'readonly property string artKey: root.artCandidates.join("|")' in contents
    assert "onArtKeyChanged: root.artIndex = 0" in contents
    start = contents.index("function artFailed(url)")
    end = contents.index("readonly property string cardBackgroundSource", start)
    block = contents[start:end]
    assert "if (root.artIndex < root.artCandidates.length - 1)" in block
    assert "root.artIndex += 1;" in block
    assert "root.artIndex = root.artCandidates.length;" in block
    assert "else\n" in block


def test_quick_settings_media_and_mini_tiles_support_keyboard_and_accessibility() -> None:
    contents = PANEL.read_text(encoding="utf-8")
    hero = contents.split("component HeroMediaButton: Item", 1)[1].split(
        "component FloatingMenu", 1
    )[0]
    for snippet in (
        "property string label: \"\"",
        "activeFocusOnTab: btn.available",
        "Accessible.role: Accessible.Button",
        "Accessible.name: btn.label.length > 0 ? btn.label : btn.icon",
        "Accessible.focusable: true",
        "Accessible.onPressAction: btn.clicked()",
        "Keys.onPressed: function(event)",
        "event.key === Qt.Key_Space",
        "border.color: Theme.m3Primary",
        "visible: btn.activeFocus",
        "btn.forceActiveFocus();",
    ):
        assert snippet in hero, snippet
    # Los botones de la tarjeta de música llevan nombre accesible.
    assert 'label: "Anterior"' in contents
    assert 'label: "Siguiente"' in contents
    assert "label: root.mediaPlaying" in contents
    assert 'available: root.mediaHasPlayer\n                                                    && root.albumPlayer' in contents

    mini = MINI_TILE.read_text(encoding="utf-8")
    for snippet in (
        "activeFocusOnTab: root.available",
        "Accessible.role: Accessible.Button",
        "Accessible.name: root.title",
        "Accessible.checkable: true",
        "Accessible.checked: root.active",
        "Accessible.onPressAction: root.activated()",
        "Keys.onPressed: function(event)",
        "event.key === Qt.Key_Space",
        "border.color: Theme.m3Primary",
        "visible: root.activeFocus",
    ):
        assert snippet in mini, snippet


def test_quick_settings_media_bindings_guard_a_missing_player() -> None:
    """Cambiar de reproductor mientras se evalúa un binding no rompe la UI."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "if (list[i] && list[i].isPlaying)" in contents
    assert "readonly property bool mediaHasPlayer: root.albumPlayer !== null\n        && root.albumPlayer !== undefined" in contents
    assert "readonly property bool mediaPlaying: root.mediaHasPlayer && root.albumPlayer\n        ? root.albumPlayer.isPlaying : false" in contents
    assert "readonly property bool mediaHasLength: root.mediaHasPlayer && root.albumPlayer" in contents
    assert "root.mediaPosition = root.mediaHasPlayer && root.albumPlayer" in contents


def test_closed_popups_and_folded_blocks_release_pointer_and_focus() -> None:
    panel = PANEL.read_text(encoding="utf-8")
    assert "enabled: menu.open" in panel

    pomodoro = (PANEL.parent / "PomodoroCard.qml").read_text(encoding="utf-8")
    popup = pomodoro.split("id: popup", 1)[1].split("StyledSurface {", 1)[0]
    assert "enabled: root.menuOpen" in popup

    expandable = EXPANDABLE.read_text(encoding="utf-8")
    assert "enabled: root.expanded" in expandable
