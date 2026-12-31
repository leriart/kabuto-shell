"""Regresiones de rendimiento al abrir el menú secundario.

El menú secundario instancia una categoría por vez. Al abrir Configs o
Configs rápidas (y al cambiar de categoría) no deben crearse de golpe los
controles ocultos, los paneles plegados, los diálogos cerrados ni los
procesos externos de secciones que el usuario aún no ha abierto. Estas
pruebas fijan la carga perezosa, el diferido tras el primer fotograma y que
los procesos externos sólo arranquen cuando el panel está activo.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"


def contents(name: str) -> str:
    return (SECOND_MENU / name).read_text(encoding="utf-8")


def test_shell_config_cards_load_per_section_and_keep_visited_warm() -> None:
    panel = contents("ShellConfigPanel.qml")

    assert "property var visitedSections: ({ apariencia: true })" in panel
    assert "function onSectionChanged()" in panel
    assert "root.visitedSections = next;" in panel
    assert "root.loadSectionFiles(root.section);" in panel
    # Las ocho tarjetas del tablero viven tras un Loader que sólo se activa
    # al abrir su sección (y se conserva al volver).
    assert panel.count("sourceComponent: Component {") == 8
    for section in ("interfaz", "musica", "sistema"):
        assert re.search(
            rf'active: root\.section === "{section}"\s*\n'
            rf'\s*\|\| root\.visitedSections\.{section} === true',
            panel,
        ), section

    # Los FileView de escala, sonido, portapapeles y kdeglobals ya no leen al
    # construir el panel: se cargan al visitar su sección.
    assert "Component.onCompleted: data()" not in panel
    load = panel[
        panel.index("function loadSectionFiles(key)"):
        panel.index("Component.onCompleted:")
    ]
    assert "scaleFile.data();" in load
    assert "soundPrefsFile.data();" in load
    assert "clipboardPrefsFile.data();" in load
    assert "kdeGlobalsFile.data();" in load
    # Mantener la sección visitada activa mientras se navega entre pestañas.
    assert "visible: root.section === \"musica\"" in panel


def test_appearance_palette_reads_are_deferred_after_first_frame() -> None:
    panel = contents("AppearancePanel.qml")
    assert panel.count(
        "Component.onCompleted: Qt.callLater(function() { data() })"
    ) == 5
    assert "Component.onCompleted: data()" not in panel


def test_collapsed_form_panels_do_not_build_their_canvas_grids() -> None:
    panel = contents("FormaPanel.qml")
    assert panel.count("sourceComponent: Component {") == 2
    assert "active: shapePanel.dockExpanded || dockBlock.progress > 0.01" in panel
    assert "active: shapePanel.notchExpanded || notchBlock.progress > 0.01" in panel
    # La barra sigue visible con sus vistas previas.
    assert panel.count("model: shapePanel.barOptions") == 1
    assert "ThemeStyle.setShapeBar(key)" in panel


def test_bar_and_dock_collapsed_blocks_and_hidden_tab_are_lazy() -> None:
    panel = contents("BarDockPanel.qml")
    assert panel.count("sourceComponent: Component {") == 4
    assert "active: root.extraExpanded || extraBlock.progress > 0.01" in panel
    assert "active: root.modulesExpanded || modulesBlock.progress > 0.01" in panel
    assert "active: root.pinnedExpanded || pinnedBlock.progress > 0.01" in panel
    assert "property bool dockTabVisited: false" in panel
    assert 'active: root.configuring === "dock" || root.dockTabVisited' in panel
    assert "Component.onCompleted: data()" not in panel
    assert "Component.onCompleted: Qt.callLater(function() { data() })" in panel


def test_quick_settings_does_not_spawn_processes_when_opened() -> None:
    panel = contents("QuickSettingsPanel.qml")

    assert "running: true" not in panel
    assert "quickSettingsInit" not in panel
    assert "Component.onCompleted: data()" not in panel
    assert "property bool quickSettingsRead: false" in panel
    assert "quickSettingsFile.data();" in panel
    assert "onLoadFailed: root.quickSettingsLoaded = true" in panel

    # Las lecturas de estado van en UNA invocación batch (`kabuto-wm status`
    # con --parts): ya no hacen falta tandas de 80 ms al abrir ni procesos de
    # lectura sueltos; `refresh()` lanza el batch y las dos lecturas aparte
    # (record settings y actividades).
    assert "function refreshStatus(parts)" in panel
    assert "id: statusQuery" in panel
    assert 'id: statusRefresh' in panel
    assert "refreshStage" not in panel
    assert "refreshStages" not in panel
    assert "runRefreshStage" not in panel
    for query in ("brightnessQuery", "profileQuery", "recordStatus",
                  "steamosQuery", "nightLightQuery"):
        assert f"id: {query}" not in panel, query
    refresh = panel[
        panel.index("function refresh()"):
        panel.index("Component.onCompleted:")
    ]
    assert "root.refreshStatus();" in refresh
    assert "recordSettingsQuery.running = true;" in refresh
    assert "root.activitiesService.refresh();" in refresh
    assert "triggeredOnStart: true" not in panel
    assert "statusRefresh.running = false;" in panel

    # Los seis menús flotantes y las dos vistas alternas del héroe se
    # construyen sólo al abrirse, no al montar el panel.
    assert panel.count("FloatingMenu {") == 6
    assert panel.count("sourceComponent: Component {") == 8
    assert "active: menu.open || menu.visible" in panel
    assert "active: root.heroCardShowsRings || ringsView.visible" in panel
    assert "active: root.phraseCardShowsMusic || musicView.visible" in panel


def test_pomodoro_popup_is_built_on_open() -> None:
    card = contents("PomodoroCard.qml")
    assert "active: root.menuOpen || popup.visible" in card
    assert "sourceComponent: Component {" in card
    # El estado de la píldora y el temporizador siguen vivos.
    assert "PomodoroTimer.timeText" in card
    assert "PomodoroTimer.toggle()" in card
    # El Loader no fija una altura explícita que recorte el menú a 0: el
    # popup mide el contenido cargado y la raíz declara su altura intrínseca.
    loader = card[card.index("Loader {"):card.index("sourceComponent: Component {")]
    assert "height:" not in loader
    assert "height: implicitHeight" in card


def test_calendar_defers_services_and_link_dialog() -> None:
    panel = contents("CalendarPanel.qml")
    assert "property bool active: false" in panel
    assert "property bool started: false" in panel
    assert "property bool servicesStarted: false" in panel
    assert "id: startupTimer" in panel
    assert "id: servicesTimer" in panel
    assert "function startUp()" in panel
    assert "if (!root.started)\n            return;" in panel
    assert "active: root.servicesStarted" in panel
    assert "active: root.started" in panel
    assert "id: linkDialogLoader" in panel
    assert "active: false" in panel[panel.index("id: linkDialogLoader"):]
    assert panel.count("CalendarLinkDialog {") == 1
    assert "linkDialogLoader.active = true;" in panel
    assert "Component.onCompleted: root.updateRange()" not in panel
    # La vista de Eventos (oculta tras Notificaciones) no crea su ListView
    # hasta que se abre.
    assert "active: root.view === \"events\"" in panel
    assert "id: eventsCard" in panel

    second = contents("SecondMenu.qml")
    calendar_component = second[
        second.index("id: calendarComponent"):
        second.index("id: musicComponent")
    ]
    assert "active: root.active" in calendar_component


def test_services_expose_active_and_start_only_when_enabled() -> None:
    service = contents("SessionService.qml")
    assert "property bool active: true" in service
    assert "running: root.active" in service
    assert "onActiveChanged: if (root.active) root.refresh()" in service
    assert "Component.onCompleted: if (root.active) root.refresh()" in service

    # El clima es un singleton compartido por barras y Calendario: un solo
    # proceso/temporizador en vez de uno por instancia.
    weather = (REPOSITORY_ROOT / "theme" / "WeatherService.qml").read_text(
        encoding="utf-8")
    assert "pragma Singleton" in weather
    assert "property bool active: true" in weather
    assert "running: root.active" in weather
    assert "onActiveChanged: if (root.active) root.refresh()" in weather
    assert "Component.onCompleted: if (root.active) root.refresh()" in weather
    assert "singleton WeatherService 1.0 WeatherService.qml" in (
        REPOSITORY_ROOT / "theme" / "qmldir").read_text(encoding="utf-8")
    assert not (SECOND_MENU / "WeatherService.qml").exists()

    calendar = contents("CalendarService.qml")
    assert "property bool active: true" in calendar
    assert "running: root.active" in calendar


def test_panel_and_sound_settings_do_not_run_bash_on_creation() -> None:
    for name in ("PanelSettings.qml", "NotificationSoundSettings.qml"):
        settings = contents(name)
        assert "ensureFile" not in settings
        assert "running: true" not in settings
        assert "Component.onCompleted: data()" not in settings
        assert (
            "Component.onCompleted: Qt.callLater(function() { root.load() })"
            in settings
        )
        assert "function load()" in settings
        assert "onLoadFailed:" in settings

    panel_settings = contents("PanelSettings.qml")
    # La migración desde la caché se lee sólo si falta la configuración.
    assert "legacyFile.data();" in panel_settings
    assert '"kabuto-state", "merge", root.settingsPath, root.payload()' in panel_settings
    # La serialización de escrituras se conserva.
    assert "if (!root.loaded || !root.savePending || writer.running)" in panel_settings
    assert "root.savePending = true;" in panel_settings
    sound = contents("NotificationSoundSettings.qml")
    assert '"kabuto-state", "set", root.settingsPath' in sound


def test_music_lyrics_wait_until_the_panel_is_active_and_visible() -> None:
    panel = contents("MusicPanel.qml")
    timer = panel[
        panel.index("id: lyricsDebounce"):
        panel.index("// Quita marcas de tiempo")
    ]
    assert "if (!root.active || !root.visible)" in timer
    assert "return;" in timer
    assert "onActiveChanged: {" in panel
    assert "lyricsService.fetchFor(" in panel
    # Los disparadores de cambio de pista siguen existiendo.
    assert "onRawAlbumChanged: lyricsDebounce.restart()" in panel
    assert "running: root.playing && root.hasWords && root.visible && root.active" in panel


def test_kde_desktop_cards_defer_their_cli_reads() -> None:
    for name in ("MonitorsPanel.qml", "KeyboardLayoutPanel.qml",
                 "WindowBehaviorPanel.qml"):
        panel = contents(name)
        assert "Component.onCompleted: load.running = true" not in panel
        assert (
            "Component.onCompleted: Qt.callLater(function() { load.running = true })"
            in panel
        )
        assert "load.running = true" in panel
