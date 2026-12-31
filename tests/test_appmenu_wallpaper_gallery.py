"""Galería de fondos dentro del lanzador y clic derecho en el botón lanzador.

La pestaña Fondos del menú central muestra una galería en rejilla con
desplazamiento vertical de las miniaturas de ``WallpaperSettings.wallpapers``:
nombre, tipo (Imagen/GIF/Vídeo) y marca de fondo activo. Pulsar una tarjeta
llama a ``setCurrent()`` y enciende el motor si hacía falta. El clic derecho en
el botón lanzador de la barra (horizontal, vertical y componente reutilizable)
abre el menú en ese modo.

Estos tests son de contrato estático: la shell no se levanta en pytest.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
GALLERY = REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
LAUNCHER_BUTTON = REPOSITORY_ROOT / "modules" / "bar" / "LauncherButton.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
LINE_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def strip_comments(source: str) -> str:
    without_block = re.sub(r"/\*.*?\*/", "", source, flags=re.DOTALL)
    return re.sub(r"//.*", "", without_block)


def block(source: str, pattern: str) -> str:
    match = re.search(pattern, source, re.DOTALL)
    assert match is not None, pattern
    return match.group(1)


# ── Pestaña Fondos en AppMenu ────────────────────────────────────────────


def test_the_app_menu_has_a_wallpapers_mode_tab() -> None:
    source = contents(APP_MENU)
    tabs = block(
        source,
        r"readonly property var modeTabs:\s*\[(.*?)\n    \]",
    )

    assert 'key: "wallpapers"' in tabs
    assert 'icon: "wallpaper"' in tabs
    assert 'label: "Fondos"' in tabs
    for icon in ("apps", "emoji", "clipboard"):
        assert f'icon: "{icon}"' in tabs


def test_the_app_menu_mounts_the_wallpaper_gallery_in_the_body() -> None:
    source = contents(APP_MENU)

    assert "WallpaperGallery {" in source
    assert "id: wallpaperGallery" in source
    assert 'visible: root.mode === "wallpapers"' in source
    assert 'query: root.mode === "wallpapers" ? searchInput.text : ""' in source
    assert '"Buscar fondos…"' in source


def test_the_app_menu_refreshes_the_scan_on_open_and_mode_enter() -> None:
    source = contents(APP_MENU)
    mode_handler = source.split("onModeChanged:", 1)[1].split(
        "onCategoryChanged:", 1
    )[0]
    opened_handler = source.split("onOpenedChanged:", 1)[1].split(
        "Component.onCompleted:", 1
    )[0]
    completed = source.split("Component.onCompleted:", 1)[1]

    assert "function refreshWallpapers()" in source
    assert "WallpaperSettings.refresh()" in source
    assert 'if (!WallpaperSettings.scanning)' in source
    select_mode = source.split("function selectMode(nextMode)", 1)[1].split(
        "function close()", 1
    )[0]
    assert 'if (nextMode === "wallpapers")' in select_mode
    assert "root.refreshWallpapers();" in select_mode
    assert 'root.mode === "wallpapers"' in mode_handler
    assert "root.refreshWallpapers()" in mode_handler
    assert 'root.mode === "wallpapers"' in opened_handler
    assert "root.refreshWallpapers()" in opened_handler
    assert 'root.mode === "wallpapers"' in completed
    assert "root.refreshWallpapers()" in completed


def test_the_app_menu_navigates_wallpapers_with_keyboard_and_enter() -> None:
    source = contents(APP_MENU)
    keys = source.split("Keys.onDownPressed:", 1)[1].split(
        "Keys.onReturnPressed:", 1
    )[0]
    activate = source.split("function activateSelection()", 1)[1].split(
        "function selectMode", 1
    )[0]

    assert "function moveWallpaperSelection(direction)" in source
    assert "wallpaperGallery.moveSelection(direction);" in source
    assert keys.count('root.mode === "wallpapers"') == 4
    assert keys.count("root.moveWallpaperSelection(") == 4
    # Arriba/abajo mueven por filas y la galería se desplaza en vertical.
    for direction in ("up", "down"):
        assert f'root.moveWallpaperSelection("{direction}")' in keys
    assert 'root.mode === "wallpapers"' in activate
    assert "wallpaperGallery.activateCurrent()" in activate


# ── Componente de la galería ─────────────────────────────────────────────


def test_the_gallery_reads_wallpaper_settings_and_scans_in_hot() -> None:
    source = contents(GALLERY)

    assert 'import "../../theme"' in source
    assert 'import "../../components"' in source
    assert 'import "../icons"' in source
    assert 'import "../wallpaper/WallpaperLogic.js" as WallpaperLogic' in source
    assert "WallpaperSettings.wallpapers" in source
    assert "WallpaperSettings.folders" in source
    assert "WallpaperSettings.current" in source
    assert "WallpaperSettings.scanning" in source
    assert "WallpaperSettings.scanError" in source
    assert "WallpaperSettings.refresh()" in source
    assert "WallpaperSettings.extractError" in source
    assert "WallpaperSettings.setCurrent(" in source
    assert "WallpaperSettings.setEnabled(true)" in source


def test_the_gallery_has_an_active_banner_and_random_action() -> None:
    source = contents(GALLERY)

    assert 'text: root.hasActive ? "FONDO ACTIVO" : "SIN FONDO ACTIVO"' in source
    assert '"Elige un fondo de la galería"' in source
    assert "activePreview" in source
    assert "activeMeta" in source
    assert "Motor Kabuto" in source
    assert "Fondo de KDE" in source
    assert 'key: "random"' in source
    assert 'label: "Aleatorio"' in source
    assert 'icon: "shuffle"' in source
    assert "function applyRandom()" in source
    assert "Math.random()" in source
    assert 'if (key === "panel")' in source
    assert 'if (key === "refresh")' in source
    assert "root.settingsRequested()" in source


def test_the_gallery_offers_an_online_filter_that_downloads_and_applies() -> None:
    source = contents(GALLERY)
    settings = contents(REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml")

    assert '{ key: "online",    label: "Online" }' in source
    assert '{ key: "favorites", label: "Favoritas" }' in source
    assert 'readonly property bool onlineMode' in source
    assert 'readonly property var gridItems' in source
    assert "WallpaperSettings.onlineResults" in source
    assert "WallpaperSettings.onlineSource" in source
    assert "WallpaperSettings.onlineSearching" in source
    assert "WallpaperSettings.onlineDownloading" in source
    assert "WallpaperSettings.onlineError" in source
    assert "WallpaperSettings.searchOnline(" in source
    assert "WallpaperSettings.downloadOnline(" in source
    assert "downloadOnline(item, true)" in source
    assert "function setOnlineSource(key)" in source
    assert "function searchOnlineNow(page)" in source
    assert "function onlineEntered()" in source
    assert "function applyOnline(item)" in source
    assert "onlineDebounce" in source
    assert "pendingOnlineSearch" in source
    assert 'text: "Online"' not in source
    assert '{ key: "wallhaven",  label: "Wallhaven" }' in source
    assert '{ key: "motionbgs",  label: "MotionBGs" }' in source
    assert "onlineSourceRow" in source
    assert "Página " in source
    # El backend recibe la orden de aplicar tras descargar.
    assert "function downloadOnline(item, applyAfter)" in settings
    assert "root.onlineApplyPending = applyAfter === true" in settings
    assert "if (applyAfter)" in settings
    assert "root.setCurrent(parsed.path)" in settings


def test_the_gallery_avoids_stale_online_searches_and_supports_pages() -> None:
    source = contents(GALLERY)
    settings = contents(REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml")

    # Cola y generación en WallpaperSettings: se captura el stdout antes de
    # tocar onlineSearching y se ignoran respuestas superadas.
    assert "function launchOnlineSearch(" in settings
    assert "root.onlineSearchQueued = true" in settings
    assert "const stdout = root.onlineStdout;" in settings
    assert "const superseded = targetSource !== currentSource" in settings
    assert "parsed.page !== targetPage" in settings
    assert "root.launchOnlineSearch(queuedSource, queuedQuery, queuedPage);" in settings
    assert "function cancelQueuedOnlineSearch()" in settings
    assert "copy.path = parsed.path;" in settings
    # La galería limpia pendientes al salir de Online/o ocultarse y pagina.
    assert "WallpaperSettings.cancelQueuedOnlineSearch();" in source
    assert "&& root.onlineMode && root.visible" in source
    assert "root.searchOnlineNow(1)" in source
    assert "WallpaperSettings.onlinePage - 1" in source
    assert "WallpaperSettings.onlinePage + 1" in source
    assert 'id: onlinePrevButton' in source
    assert 'id: onlineNextButton' in source
    assert 'name: "chevron-left"' in source
    assert 'name: "chevron-right"' in source


def test_the_gallery_distinguishes_active_from_remembered_and_gif_key() -> None:
    source = contents(GALLERY)
    panel = contents(REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml")

    assert "readonly property bool hasActive:" in source
    assert "WallpaperSettings.enabled && root.currentPath.length > 0" in source
    assert '{ key: "gif",       label: "GIF" }' in source
    assert 'if (wanted === "gif")' in source
    assert "&& WallpaperSettings.enabled" in source
    assert "wallpaperCard.onlinePath" in source
    assert "WallpaperSettings.colorsFromWallpaper" in panel
    assert "WallpaperSettings.enabled\n                            && WallpaperSettings.current === path" in panel


def test_wallpaper_settings_cancels_kde_sync_and_resets_rotation() -> None:
    settings = contents(REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml")

    assert "function cancelKdeSync()" in settings
    assert "if (kdeSyncProcess.running)" in settings
    assert "if (!root.enabled || !root.plasmaSession)" in settings
    assert "if (root.rotationEnabled && rotationTimer.running)" in settings
    assert "if (!root.colorsFromWallpaper)" in settings
    assert "if (root.enabled && root.colorsFromWallpaper && root.current !== \"\")" in settings


def test_the_gallery_clears_stale_online_results_while_typing() -> None:
    """Una consulta nueva invalida al instante los resultados anteriores.

    Antes, durante el debounce seguían visibles las tarjetas de la consulta
    vieja y Enter podía descargar y aplicar una de ellas. Además, buscar de
    inmediato debe detener el debounce para no relanzar la misma búsqueda.
    """
    source = contents(GALLERY)

    query_block = source.split("onQueryChanged: {", 1)[1].split(
        "onVisibleChanged:", 1
    )[0]
    assert "WallpaperSettings.onlineQuery = String(root.query || \"\").trim();" in query_block
    assert "WallpaperSettings.onlineResults = [];" in query_block
    assert "WallpaperSettings.onlinePage = 1;" in query_block
    assert "WallpaperSettings.onlineLastPage = 1;" in query_block
    assert 'WallpaperSettings.onlineStatus = "";' in query_block
    assert 'WallpaperSettings.onlineError = "";' in query_block
    assert "onlineDebounce.stop();" in query_block
    assert "if (root.visible)\n                onlineDebounce.restart();" in query_block

    search_block = source.split("function searchOnlineNow(page)", 1)[1].split(
        "function onlineEntered()", 1
    )[0]
    assert "onlineDebounce.stop();" in search_block
    assert 'WallpaperSettings.onlineStatus = "";' in search_block
    assert 'WallpaperSettings.onlineError = "";' in search_block
    assert "if (WallpaperSettings.onlineSearching) {" in search_block
    assert "root.pendingOnlineSearch = true;" in search_block

    subtitle = source.split("readonly property string subtitleText:", 1)[1].split(
        "readonly property string emptyMessage:", 1
    )[0]
    assert "WallpaperSettings.onlineSearching || onlineDebounce.running" in subtitle
    footer = source.split("readonly property string footerText:", 1)[1].split(
        "readonly property string footerHint:", 1
    )[0]
    assert "WallpaperSettings.onlineSearching || onlineDebounce.running" in footer

    entered = source.split("function onlineEntered()", 1)[1].split(
        "function refreshCurrent()", 1
    )[0]
    assert "WallpaperSettings.onlineSearchTargetSource" in entered
    assert "if (!sameQuery || !sameSource)" in entered

    empty = source.split("readonly property string emptyMessage:", 1)[1].split(
        "readonly property bool footerError", 1
    )[0]
    assert "WallpaperSettings.onlineSearching || onlineDebounce.running" in empty
    assert "Buscando fondos online…" in empty


def test_the_panel_source_switch_delegates_page_reset_to_search_online() -> None:
    """El panel no debe fijar onlineSource antes de searchOnline.

    Si lo hace, searchOnline cree que la fuente no cambió y conserva la
    página y el estado de la búsqueda anterior.
    """
    panel = contents(REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml")
    picked = panel.split("options: root.onlineSourceOptions", 1)[1].split(
        "RowLayout {", 1
    )[0]
    assert "onPicked: (key) => {" in picked
    assert "WallpaperSettings.searchOnline(source," in picked
    assert "WallpaperSettings.onlineSource = source;" not in picked


def test_the_gallery_filters_and_toggles_favorites() -> None:
    source = contents(GALLERY)

    assert "WallpaperSettings.favorites" in source
    assert 'readonly property var favoriteList' in source
    assert 'if (wanted === "favorites")' in source
    assert 'if (root.activeFilter === "favorites")' in source
    # La dependencia de favoritas sólo se lee en su rama: marcar una estrella
    # en otro filtro no reconstruye toda la rejilla.
    filtered = source.split("readonly property var filteredWallpapers:", 1)[1].split(
        "// La rejilla pinta", 1
    )[0]
    favorites_branch = filtered.split('if (wanted === "favorites") {', 1)[1].split(
        '} else if', 1
    )[0]
    assert "const favorites = root.favoriteList;" in favorites_branch
    assert "const favorites = root.favoriteList;" not in filtered.split(
        'if (wanted === "favorites") {', 1
    )[0]
    assert "Aún no has marcado fondos como favoritos." in source
    assert "function isFavorite(path)" in source
    assert "function toggleFavorite(path)" in source
    assert "WallpaperSettings.toggleFavorite(target)" in source
    assert "Añadida a favoritas: " in source
    assert "Quitada de favoritas: " in source
    assert 'id: cardFavorite' in source
    assert 'name: "star"' in source
    assert "onClicked: root.toggleFavorite(wallpaperCard.path)" in source


def test_the_gallery_exposes_keyboard_and_accessible_controls() -> None:
    source = contents(GALLERY)

    assert "Accessible.role: Accessible.Button" in source
    assert "Accessible.name:" in source
    assert "activeFocusOnTab: true" in source
    assert "Keys.onReturnPressed:" in source
    assert "Keys.onSpacePressed:" in source
    assert "function refreshCurrent()" in source
    assert "function filterLabel(option)" in source
    assert "footerHint" in source
    assert 'root.onlineMode ? "Enter descarga y aplica" : "Enter aplica"' in source


def test_the_gallery_shows_thumbnail_name_type_and_active_badge() -> None:
    source = contents(GALLERY)

    assert "Image {" in source
    assert "WallpaperLogic.fileUrl(" in source
    assert "WallpaperLogic.normalizeKind(" in source
    assert "WallpaperLogic.kindLabel(" in source
    assert "root.itemName(" in source
    assert '"Activo"' in source
    assert "WallpaperSettings.current" in source
    assert "preview" in source
    assert "sourceSize.width" in source
    assert "sourceSize.height" in source
    # El delegado del Repeater recibe su tarjeta del pool y deriva el índice
    # absoluto del slot asignado: sin esto `index` no existe en onClicked y
    # la tarjeta no aplica el fondo correcto tras desplazarse.
    delegate = block(
        source,
        r"delegate: Rectangle \{.*?id: wallpaperCard(.*?)\n                    \}",
    )
    assert "required property var modelData" not in delegate
    assert "readonly property var itemData:" in delegate
    assert "root.itemAtSlot(wallpaperCard.index)" in delegate
    assert "required property int index" in delegate
    assert "readonly property int absoluteIndex:" in delegate
    assert "root.slotIndexAt(wallpaperCard.index)" in delegate
    assert "root.safeIndex === wallpaperCard.absoluteIndex" in delegate
    for handler in (
        "Keys.onReturnPressed:",
        "Keys.onSpacePressed:",
        "onClicked:",
    ):
        block_text = delegate.split(handler, 1)[1].split("\n                        }\n", 1)[0]
        assert "absoluteIndex" in block_text, handler
        assert "root.select(index" not in block_text, handler


def test_the_gallery_has_empty_loading_error_and_retry_states() -> None:
    source = contents(GALLERY)

    assert "emptyMessage" in source
    assert "Buscando fondos" in source
    assert "No se pudieron leer los fondos" in source
    assert "no hay carpetas de fondos" in source.lower()
    assert "No hay fondos en las carpetas" in source
    assert "Ningún fondo coincide con la búsqueda" in source
    assert "No hay fondos de este tipo" in source
    assert '"Recargar"' in source
    assert '"Reintentar"' in source
    assert "WallpaperSettings.refresh()" in source


def test_the_empty_gallery_points_to_the_fondos_panel() -> None:
    source = contents(GALLERY)
    empty = source[
        source.index("Estados vacíos"):source.index("── Pie de estado")
    ]

    assert "signal settingsRequested()" in source
    assert "Aún no hay carpetas de fondos configuradas." in source
    assert "Añádelas en el panel «Fondos»." in source
    assert "Ajustes → Fondos de pantalla" not in source
    assert '"Abrir panel Fondos"' in empty
    assert "visible: !root.onlineMode && !root.hasFolders" in empty
    assert "height: 36" in empty
    assert 'variant: settingsHover.hovered ? "primaryFocus" : "primary"' in empty
    assert "onClicked: root.settingsRequested()" in empty


def test_the_gallery_is_a_single_vertical_scrolling_grid() -> None:
    source = contents(GALLERY)

    assert source.count("Flickable {") == 1
    assert "Flickable.VerticalFlick" in source
    assert "HorizontalFlick" not in source
    assert "boundsBehavior: Flickable.StopAtBounds" in source
    assert "clip: true" in source
    assert "contentWidth: width" in source
    # La altura total sale del catálogo completo (`gridItems`), no del pool:
    # las tarjetas se posicionan en coordenadas absolutas dentro de ese
    # espacio y el Repeater sólo instancia el pool fijo visible (+overscan).
    assert "contentHeight: Math.max(galleryFlick.height," in source
    assert "root.gridContentHeight + 4" in source
    assert "galleryGrid.implicitHeight" not in source
    assert "id: galleryGrid" in source
    assert "model: root.poolSize" in source
    assert "model: root.active ? root.gridItems : []" not in source
    assert "windowItems" not in source
    assert "y: 2 + wallpaperCard.slotRow" in source
    assert "* (root.cardHeight + root.cardSpacing)" in source
    assert "onContentYChanged" in source
    assert "syncVisibleFirstRow" in source
    assert "WheelHandler {" in source
    assert "onWheel:" in source
    assert "event.pixelDelta" in source
    assert "galleryFlick.contentY" in source
    assert "function moveSelection(direction)" in source
    assert "function syncSelectionToView()" in source
    assert "function activateCurrent()" in source
    # Sin carrusel horizontal ni listas/rejillas con scroll anidado.
    assert "galleryRow" not in source
    assert "carouselArea" not in source
    assert "contentX" not in source
    for forbidden in ("ListView {", "GridView {", "ScrollView {", "QtQuick.Controls"):
        assert forbidden not in source


def test_the_gallery_follows_the_material_three_philosophy() -> None:
    source = contents(GALLERY)
    code = strip_comments(source)

    assert "StyledSurface {" in source
    assert "LineIcon {" in source
    assert "IconImage {" in source
    assert "visible: !" in source
    assert "Theme.chip" in source
    assert "Theme.chipHover" in source
    assert "Theme.surfaceItemColor(\"primary\")" in source
    assert "Theme.iconTintMuted" in source
    assert "Behavior on opacity" in source
    assert HEX_COLOR.findall(code) == []
    assert "Qt.rgba(" not in code
    for forbidden in ("ListView", "GridView", "ScrollView", "QtQuick.Controls"):
        assert forbidden not in source


# ── Clic derecho del lanzador ────────────────────────────────────────────


def test_the_launcher_accepts_right_click_and_emits_wallpaper_request() -> None:
    source = contents(LAUNCHER_BUTTON)

    assert "signal activated()" in source
    assert "signal wallpaperRequested()" in source
    assert "acceptedButtons: Qt.LeftButton | Qt.RightButton" in source
    assert "mouse.button === Qt.RightButton" in source
    assert "root.wallpaperRequested()" in source
    assert "root.activated()" in source


def test_the_bar_wires_right_click_in_every_launcher_button() -> None:
    source = contents(BAR)

    assert "function openAppMenu(mode)" in source
    assert 'appMenuState.open(bar.screen, mode || undefined)' in source
    assert 'onWallpaperRequested: bar.openAppMenu("wallpapers")' in source
    assert source.count('onWallpaperRequested: bar.openAppMenu("wallpapers")') == 3
    assert source.count("LauncherButton {") == 3
    # El clic izquierdo sigue abriendo Apps por defecto.
    assert source.count("onActivated: bar.openAppMenu()") == 3


def test_the_bar_switches_mode_if_the_menu_is_already_open() -> None:
    source = contents(BAR)
    opener = source.split("function openAppMenu(mode)", 1)[1].split(
        "function openSecondMenu", 1
    )[0]

    assert 'const wanted = mode ? String(mode) : "apps";' in opener
    assert "if (appMenuState.opened)" in opener
    assert "appMenuState.mode = wanted;" in opener
    assert "appMenuState.close();" in opener


def test_the_shell_menu_open_accepts_an_optional_mode() -> None:
    source = contents(SHELL)
    state = source.split("property QtObject appMenuState:", 1)[1].split(
        "property QtObject secondMenuState:", 1
    )[0]

    assert "function open(screen, wantedMode)" in state
    assert 'const wanted = wantedMode ? String(wantedMode) : "apps";' in state
    assert '"wallpapers"' in state
    assert "mode = valid.indexOf(wanted) !== -1 ? wanted : \"apps\";" in state
    assert "category = \"all\";" in state
    assert "opened = true;" in state


def test_the_wallpaper_line_icon_is_in_the_catalogue() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    script = f"""
"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext(fs.readFileSync({json.dumps(str(LINE_ICONS_JS))}, "utf8"), ctx);
console.log(JSON.stringify({{ name: ctx.lineName("wallpaper") }}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["name"] == "wallpaper"


def test_the_shuffle_line_icon_is_in_the_catalogue() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    script = f"""
"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext(fs.readFileSync({json.dumps(str(LINE_ICONS_JS))}, "utf8"), ctx);
console.log(JSON.stringify({{
  name: ctx.lineName("shuffle"),
  alias: ctx.lineName("media-playlist-shuffle")
}}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["name"] == "shuffle"
    assert payload["alias"] == "shuffle"
    icon = REPOSITORY_ROOT / "assets" / "icons" / "line" / "shuffle.svg"
    assert icon.is_file()
