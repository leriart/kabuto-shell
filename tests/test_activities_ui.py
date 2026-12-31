"""Contrato de Actividades de KDE y accesos rápidos KDE en Configs rápidas.

El panel no habla D-Bus directamente: ``ActivitiesService`` consume
``kabuto-wm activities status|next|prev|set`` bajo demanda (sin polling) y
serializa las acciones en una cola. La UI muestra la actividad actual, abre
una lista flotante y ofrece KRunner, Vista general y los ajustes de
actividades de KDE.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
SERVICE = SECOND_MENU / "ActivitiesService.qml"
PANEL = SECOND_MENU / "QuickSettingsPanel.qml"
LINE_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"

HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def slice_between(text: str, start: str, end: str) -> str:
    assert start in text, f"falta {start!r}"
    block = text[text.index(start):]
    assert end in block, f"falta {end!r} tras {start!r}"
    return block[:block.index(end)]


def test_activities_service_uses_the_closed_cli() -> None:
    assert SERVICE.is_file(), "falta modules/secondmenu/ActivitiesService.qml"
    service = contents(SERVICE)

    assert "import Quickshell" in service
    assert "import Quickshell.Io" in service
    assert "import QtQuick" in service
    assert "Process {" in service
    assert "StdioCollector {" in service

    assert '["kabuto-wm", "activities", "status"]' in service
    assert '["kabuto-wm", "activities", "next"]' in service
    assert '["kabuto-wm", "activities", "prev"]' in service
    assert '["kabuto-wm", "activities", "set", value]' in service
    assert "function refresh()" in service
    assert "function next()" in service
    assert "function prev()" in service
    assert "function setActivity(id)" in service

    # Nada de shell arbitraria ni D-Bus desde QML.
    assert "bash" not in service
    assert '"sh"' not in service
    assert "qdbus" not in service
    assert "org.kde" not in service
    assert "QtQuick.Controls" not in service
    assert HEX_COLOR.search(service) is None


def test_activities_service_exposes_state_and_tolerant_parsing() -> None:
    service = contents(SERVICE)

    for prop in (
        "property bool available: false",
        "property string current: \"\"",
        "property string currentName: \"\"",
        "property var activities: []",
        "property bool loaded: false",
    ):
        assert prop in service, prop

    assert "function sanitizeStatus(payload)" in service
    assert "function parseStatus(raw)" in service
    assert "function applyStatus(raw)" in service
    assert "JSON.parse(" in service
    assert "try {" in service
    assert "} catch" in service
    # Tolera respuestas vacías, corruptas, tipos inesperados y entradas rotas.
    assert 'String(raw || "").trim()' in service
    assert "if (text.length === 0)" in service
    assert "Array.isArray(payload.activities)" in service
    assert "!payload || typeof payload !== \"object\"" in service
    assert "Array.isArray(payload)" in service
    assert "typeof entry.id === \"string\"" in service
    assert "typeof entry.name === \"string\"" in service
    assert "seen[id]" in service
    assert "result.activities.push({ id: id, name: name })" in service
    assert "root.loaded = true;" in service

    # Si falta currentName, se resuelve desde la lista por id.
    assert "result.activities[j].id === result.current" in service
    assert "result.currentName = result.activities[j].name" in service


def test_activities_actions_are_serialized_and_refresh_without_polling() -> None:
    service = contents(SERVICE)

    # Un único worker para estatus/acciones (más la sonda puntual de
    # systemsettings): las acciones se encolan y nunca se solapan.
    assert service.count("Process {") == 2
    worker = slice_between(service, "Process {\n        id: worker", "Process {\n        id: settingsProbe")
    assert "property var actionQueue: []" in service
    assert "function startAction(command)" in service
    assert "function queueAction(command)" in service
    assert "function startStatus()" in service
    assert "if (root.actionRunning ||" in service
    assert "queue.push(command)" in service
    assert "root.actionQueue = queue" in service
    assert "root.actionQueue.length > 0" in service
    assert "const nextCommand = root.actionQueue[0]" in service
    assert "root.actionQueue = root.actionQueue.slice(1)" in service
    assert "root.startAction(nextCommand)" in service

    # Al vaciarse la cola de acciones se consulta el estado real.
    assert "root.actionRunning = false;" in worker
    assert "root.actionQueue = [];" in worker
    assert "root.pendingRefresh = false;" in worker
    assert "root.startStatus();" in worker
    # El handler de salida declara su parámetro (Qt 6 sin inyección implícita).
    assert "onExited: (exitCode) =>" in worker

    # Sin polling incondicional ni arranque automático al crear el servicio.
    assert "Timer {" not in service
    assert "interval:" not in service
    assert "running: true" not in service
    assert "Component.onCompleted" not in service

    # El refresh externo pide status (o marca pendingRefresh) y no lanza una
    # acción ni reinicia un proceso vivo.
    refresh = slice_between(service, "function refresh()", "function next()")
    assert "root.startStatus();" in refresh
    assert "root.actionRunning || root.actionQueue.length > 0" in refresh
    assert "worker.running" in refresh
    assert "root.workerKind === \"status\"" in refresh
    assert "root.pendingRefresh = true;" in refresh


def test_activities_service_validates_ids_and_checks_systemsettings() -> None:
    service = contents(SERVICE)

    setter = slice_between(service, "function setActivity(id)", "function checkSettingsTool()")
    assert "String(id || \"\").trim()" in service
    assert r"/^[A-Za-z0-9][A-Za-z0-9-]{0,127}$/" in setter
    assert "root.queueAction([\"kabuto-wm\", \"activities\", \"set\", value])" in service

    assert 'command: ["which", "systemsettings"]' in service
    assert "property bool settingsAvailable: false" in service
    assert "function checkSettingsTool()" in service
    assert "if (root.settingsChecked || settingsProbe.running)" in service
    settings = slice_between(service, "function openSettings()", "Process {\n        id: worker")
    assert "if (!root.settingsAvailable)" in settings
    assert '"systemd-run", "--user", "--scope", "--collect"' in settings
    assert '"systemsettings", "kcm_activities"' in settings
    assert "bash" not in settings


def test_panel_instantiates_service_and_has_activities_tile_and_menu() -> None:
    panel = contents(PANEL)

    assert "ActivitiesService {" in panel
    assert "id: activitiesBackend" in panel
    assert "readonly property ActivitiesService activitiesService: activitiesBackend" in panel
    assert "target: root.activitiesService" in panel
    assert "property bool activitiesMenuOpen: false" in panel
    assert "root.activitiesService.refresh();" in panel

    assert "id: activitiesTile" in panel
    tile = slice_between(panel, "id: activitiesTile", "id: activitiesMenu")
    assert "Layout.columnSpan: 2" in tile
    assert "Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)" in tile
    assert "QuickTile {" in tile
    assert "available: root.activitiesService.available" in tile
    assert 'lineIconName: "workspaces"' in tile
    assert 'title: "Actividades"' in tile
    assert "subtitle: root.activitiesService.currentName" in tile
    assert "expandable: true" in tile
    assert "expanded: root.activitiesMenuOpen" in tile
    assert 'onToggled: root.toggleMenu("activities")' in tile
    assert 'onActivated: root.toggleMenu("activities")' in tile
    assert "z: root.activitiesMenuOpen ? 30 : 0" in tile

    menu = slice_between(panel, "id: activitiesMenu", "// Accesos rápidos de KDE")
    assert "open: root.activitiesMenuOpen" in menu
    assert "FloatingMenu {" in panel
    assert "Repeater {" in menu
    assert "model: root.activitiesService.activities" in menu
    assert "required property var modelData" in menu
    assert "root.activitiesService.current" in menu
    assert "modelData.id" in menu
    assert "activityRow.modelData.name" in menu
    assert "activityRow.modelData.id" in menu
    assert 'name: "check"' in menu
    assert "LineIcon {" in menu
    assert "root.selectActivity(" in menu
    assert "root.activitiesService.setActivity(activity.id)" in panel
    assert 'height: 44 + (HandheldMode.enabled ? 14 : 0)' in menu

    # Anterior / Siguiente sólo con varias actividades; listas táctiles.
    assert 'text: "Anterior"' in menu
    assert 'text: "Siguiente"' in menu
    assert "visible: root.activitiesService.hasMultiple" in menu
    assert "root.stepActivity(-1)" in menu
    assert "root.stepActivity(1)" in menu
    assert "root.activitiesService.prev();" in panel
    assert "root.activitiesService.next();" in panel
    assert "height: 40 + (HandheldMode.enabled ? 10 : 0)" in menu

    # Ajustes de KDE: acción discreta, oculta si no hay systemsettings.
    assert "Ajustes de actividades" in menu
    assert "visible: root.activitiesService.settingsAvailable" in menu
    assert "root.openActivitiesSettings()" in menu
    assert "root.activitiesService.settingsAvailable" in panel
    assert "root.activitiesService.openSettings();" in panel
    assert '"No disponible"' not in panel.replace(
        'unavailableText: "No disponible"', "")


def test_panel_has_kde_quick_accesses_in_the_grid() -> None:
    panel = contents(PANEL)

    assert 'title: "KRunner"' in panel
    assert 'title: "Vista general"' in panel
    assert 'lineIconName: "search"' in panel
    assert 'lineIconName: "grid"' in panel
    assert "onActivated: root.openKrunner()" in panel
    assert "onActivated: root.openOverview()" in panel

    krunner = slice_between(panel, "function openKrunner()", "function openOverview()")
    assert "root.closeMenus();" in krunner
    assert 'Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"])' in krunner
    assert 'Quickshell.execDetached(["kabuto-wm", "krunner", "toggle"])' in krunner
    assert "bash" not in krunner

    overview = slice_between(panel, "function openOverview()", "// ── Paleta")
    assert "root.closeMenus();" in overview
    assert 'Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"])' in overview
    assert 'Quickshell.execDetached(["kabuto-wm", "overview"])' in overview
    assert "bash" not in overview

    settings = slice_between(panel, "function openActivitiesSettings()", "// KRunner y la Vista general")
    assert "if (!root.activitiesService.settingsAvailable)" in settings
    assert "root.closeMenus();" in settings
    assert 'Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"])' in settings
    assert "root.activitiesService.openSettings();" in settings


def test_panel_menu_bookkeeping_includes_activities() -> None:
    panel = contents(PANEL)

    any_open = slice_between(panel, "readonly property bool anyMenuOpen", "function closeMenus")
    for flag in ("showSinks", "showSources", "bluetoothMenuOpen",
                 "networkMenuOpen", "recordOptionsOpen", "pomodoroMenuOpen",
                 "activitiesMenuOpen"):
        assert flag in any_open, flag

    close = slice_between(panel, "function closeMenus()", "function itemContains")
    for flag in ("showSinks", "showSources", "bluetoothMenuOpen",
                 "networkMenuOpen", "recordOptionsOpen", "pomodoroMenuOpen",
                 "activitiesMenuOpen"):
        assert f"root.{flag} = false;" in close, flag

    inside = slice_between(panel, "function pointInsideOpenMenu", "function toggleMenu")
    assert "root.activitiesMenuOpen" in inside
    assert "root.menuContains(activitiesMenu, sx, sy)" in inside
    assert "root.itemContains(activitiesTile, sx, sy)" in inside

    toggle = slice_between(panel, "function toggleMenu", "component HeroMediaButton")
    assert toggle.index("root.closeMenus();") < toggle.index('root.activitiesMenuOpen = true;')
    assert 'name === "activities" ? root.activitiesMenuOpen' in toggle
    assert 'name === "activities")' in toggle
    assert "root.activitiesMenuOpen = true;" in toggle
    assert "root.activitiesService.refresh();" in toggle
    # El menú se integra en la misma pulsación exterior pasiva.
    assert "enabled: root.anyMenuOpen" in panel
    assert "root.pointInsideOpenMenu(point.scenePosition.x," in panel
    # Sin temporizador de polling para actividades en el panel.
    assert "activitiesPoll" not in panel
    assert "activitiesTimer" not in panel


def test_panel_keeps_material_style_without_qtquick_controls_or_hex() -> None:
    panel = contents(PANEL)

    for text in (panel, contents(SERVICE)):
        assert "QtQuick.Controls" not in text
        assert HEX_COLOR.search(text) is None

    block = slice_between(panel, "id: activitiesTile", "// Accesos rápidos de KDE")
    assert "StyledSurface {" in block
    assert "LineIcon {" in block
    assert "Theme.radius" in block
    assert "Theme.m3Primary" in block
    assert "Theme.textDim" in block
    assert "Theme.iconTint" in block
    assert "HandheldMode.enabled" in block


def test_activities_ui_icons_exist_in_the_line_catalogue() -> None:
    icons_js = contents(LINE_ICONS)
    block = icons_js[icons_js.index("var ICONS = {"):icons_js.index("};", icons_js.index("var ICONS = {"))]
    names = set(re.findall(r'"([a-z0-9-]+)"\s*:', block))

    panel = contents(PANEL)
    for icon in ("workspaces", "check", "chevron-left", "chevron-right",
                 "settings", "search", "grid"):
        assert icon in names, f"icono lineal no registrado: {icon}"
        assert f'"{icon}"' in panel, f"el panel no usa el icono {icon}"
