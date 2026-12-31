"""Contrato del calendario de Google en la categoría Calendario."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarService.qml"
SETTINGS = REPOSITORY_ROOT / "modules" / "secondmenu" / "PanelSettings.qml"
DAY_EVENTS = REPOSITORY_ROOT / "modules" / "secondmenu" / "DayEvents.qml"
DIALOG = REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarLinkDialog.qml"
CALENDAR_PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarPanel.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"


def contents(path: Path) -> str:
    """Devuelve el contenido de un archivo del repositorio."""
    return path.read_text(encoding="utf-8")


def test_the_service_invokes_the_script_with_its_range() -> None:
    """El servicio llama a kabuto-gcal events con --from y --to."""
    service = contents(SERVICE)
    assert "kabuto-gcal" in service
    assert "gcal.py" not in service
    assert "python3" not in service
    assert '"events"' in service
    assert '"--from"' in service
    assert '"--to"' in service


def test_the_service_parses_stdout_with_a_collector() -> None:
    """Sigue el molde de WeatherService: Process + StdioCollector."""
    service = contents(SERVICE)
    assert "StdioCollector" in service
    assert "JSON.parse" in service


def test_the_service_exposes_the_contract() -> None:
    """Las propiedades y funciones que consumen el panel y el diálogo."""
    service = contents(SERVICE)
    for name in (
        "property var calendars",
        "property var byDay",
        "property bool linked",
        "property bool stale",
        "function refresh",
        "function setRange",
        "function eventsForDay",
        "function calendarIds",
    ):
        assert name in service


def test_the_view_is_remembered_in_config() -> None:
    """La preferencia vive en ~/.config/kabuto (no en la caché)."""
    settings = contents(SETTINGS)
    assert "XDG_CONFIG_HOME" in settings
    assert ".config/kabuto" in settings
    # Se migra una copia antigua de la caché si existe.
    assert "legacyPath" in settings
    assert ".cache" in settings
    assert "secondmenu.json" in settings
    assert "property string view" in settings
    assert "notifications" in settings
    assert '"events"' in settings


def test_the_setting_is_written_atomically() -> None:
    """kabuto-state fusiona con rename atómico, sin dejar el JSON a medias."""
    settings = contents(SETTINGS)
    assert '"kabuto-state", "merge", root.settingsPath, root.payload()' in settings


def test_the_setting_serializes_consecutive_saves() -> None:
    """Togglear vista y tarjetas seguidas no pierde el último cambio."""
    settings = contents(SETTINGS)
    assert "property bool savePending: false" in settings
    assert "function flushSave()" in settings
    assert "if (!root.loaded || !root.savePending || writer.running)" in settings
    assert "root.savePending = false;" in settings
    assert "root.savePending = true;" in settings
    assert "if (root.savePending)" in settings
    assert "root.flushSave();" in settings


def test_only_the_two_views_are_accepted() -> None:
    """Nada más que notificaciones o eventos puede guardarse."""
    settings = contents(SETTINGS)
    assert 'value !== "events" && value !== "notifications"' in settings


def test_the_day_list_shows_hour_calendar_and_title() -> None:
    """Cada fila lleva hora, nombre del calendario y título."""
    panel = contents(DAY_EVENTS)
    assert "property var events" in panel
    assert "calendar_name" in panel
    assert "all_day" in panel
    assert "Todo el día" in panel


def test_the_day_list_has_an_empty_state() -> None:
    """Un día sin eventos no deja la columna en blanco."""
    assert "Sin eventos este día" in contents(DAY_EVENTS)


def test_the_day_list_uses_the_calendar_colour() -> None:
    """El punto de la fila toma el color del evento."""
    panel = contents(DAY_EVENTS)
    assert "color" in panel
    assert "radius: 4" in panel


def test_the_dialog_pastes_and_saves_the_url() -> None:
    """El diálogo usa TextInput, wl-paste y kabuto-gcal set-url."""
    dialog = contents(DIALOG)
    assert "TextInput" in dialog
    assert "wl-paste" in dialog
    assert "kabuto-gcal" in dialog
    assert "gcal.py" not in dialog
    assert "python3" not in dialog
    assert '"set-url"' in dialog
    assert "xdg-open" in dialog


def test_the_dialog_manages_linked_calendars() -> None:
    """Se pueden quitar, activar, renombrar y recolorear."""
    dialog = contents(DIALOG)
    for command in ('"remove"', '"set-enabled"', '"set-name"', '"set-color"'):
        assert command in dialog


def test_the_dialog_never_shows_the_full_url() -> None:
    """De la credencial sólo se muestran los últimos caracteres."""
    dialog = contents(DIALOG)
    assert "ical_tail" in dialog
    assert "ical_url" not in dialog


def test_the_dialog_scales_for_touch_and_keeps_a_scrollable_list() -> None:
    """En modo touch el diálogo crece, los campos son altos y la lista scrollea."""
    dialog = contents(DIALOG)
    assert "readonly property bool touchUi: HandheldMode.enabled" in dialog
    assert "width: root.touchUi ? Math.min(Screen.width - 24, 520) : 380" in dialog
    assert "height: root.touchUi ? 44 : 20" in dialog  # botón cerrar
    assert "width: root.touchUi ? 44 : 20" in dialog
    assert "height: root.touchUi ? 48 : 26" in dialog  # fila de calendario
    assert "height: Math.min(contentHeight, root.touchUi ? 144 : 130)" in dialog
    assert "clip: true" in dialog
    assert "width: root.touchUi ? 36 : 18" in dialog  # swatch de paleta
    assert "height: root.touchUi ? 44 : 16" in dialog  # campos de texto
    assert dialog.count("height: root.touchUi ? 44 : 16") >= 2
    assert "height: root.touchUi ? 40 : implicitHeight" in dialog  # nombre en fila
    assert "font.pixelSize: root.touchUi ? 13 : 10" in dialog
    assert "height: root.touchUi ? 44 : 26" in dialog  # Pegar/Guardar/Abrir
    assert dialog.count("height: root.touchUi ? 44 : 26") >= 3
    assert "inputMethodHints: Qt.ImhNoPredictiveText" in dialog
    assert "Qt.ImhUrlCharactersOnly" in dialog


def test_the_dialog_shows_the_message_of_the_script() -> None:
    """El error que devuelve kabuto-gcal se muestra tal cual."""
    dialog = contents(DIALOG)
    assert "data.error" in dialog
    assert "root.statusText" in dialog


def test_the_dialog_keeps_the_url_when_the_clipboard_is_empty() -> None:
    """Pegar con el portapapeles vacío o wl-paste fallando no borra el campo."""
    dialog = contents(DIALOG)
    paste = dialog[dialog.index("id: paste"):dialog.index("id: openSettings")]
    assert "const pasted = String(text || \"\").trim();" in paste
    assert "if (pasted.length === 0)" in paste
    assert "urlField.text = pasted;" in paste


def test_the_dialog_distinguishes_success_from_error_status() -> None:
    """Sólo los fallos se pintan en rojo; el éxito usa el tono secundario."""
    dialog = contents(DIALOG)
    assert "property bool statusError: false" in dialog
    assert "color: root.statusError ? Theme.m3Error : Theme.textDim" in dialog

    run_script = dialog.split("function runScript", 1)[1].split(
        "function saveNew", 1
    )[0]
    save_new = dialog.split("function saveNew", 1)[1].split(
        "function toggleEnabled", 1
    )[0]
    results = dialog.split("id: runner", 1)[1]

    assert "root.statusError = false;" in run_script
    assert "root.statusError = true;" in save_new
    assert "root.statusError = false;" in results
    # Error del script y JSON inválido marcan el estado como error.
    assert results.count("root.statusError = true;") >= 2
    assert "root.statusError = false;" in results.split("if (data && data.ok)", 1)[1]


def test_the_column_switches_between_history_and_events() -> None:
    """Las flechitas cambian la vista y la etiqueta lo dice."""
    panel = contents(CALENDAR_PANEL)
    assert "PanelSettings" in panel
    assert "NotificationHistory" in panel
    assert "DayEvents" in panel
    assert '"Eventos"' in panel
    assert '"Notificaciones"' in panel


def test_the_view_is_remembered_and_not_written_by_hand() -> None:
    """El panel delega en PanelSettings la memoria de la vista."""
    panel = contents(CALENDAR_PANEL)
    assert "settings.setView(value)" in panel
    assert "onLoadedChanged" in panel
    assert "root.view = settings.view" in panel


def test_the_grid_selects_a_day() -> None:
    """Clic en una celda selecciona el día, con marca distinta de hoy."""
    panel = contents(CALENDAR_PANEL)
    assert "selectDay" in panel
    assert "selectedDay" in panel
    assert "border.color: Theme.m3Primary" in panel


def test_the_grid_draws_colour_dots() -> None:
    """Los días con eventos llevan puntos de color, con tope de tres."""
    panel = contents(CALENDAR_PANEL)
    assert "colorsForDay" in panel
    assert "length > 3" in panel


def test_the_google_badge_opens_the_dialog() -> None:
    """El badge G vive en la fila del mes y abre el diálogo."""
    panel = contents(CALENDAR_PANEL)
    assert "CalendarLinkDialog" in panel
    assert "overlayChanged" in panel
    assert 'text: "G"' in panel


def test_the_calendar_controls_have_a_touch_variant() -> None:
    """En touch la cabecera y el conmutador crecen y muestran su fondo."""
    panel = contents(CALENDAR_PANEL)
    assert "readonly property bool touchUi: HandheldMode.enabled" in panel
    assert "height: root.touchUi ? 44 : 30" in panel  # cabecera del mes
    assert "width: root.touchUi ? 40 : 24" in panel  # badge G y flechas
    assert "height: root.touchUi ? 40 : 24" in panel
    assert "width: root.touchUi ? 52 : 44" in panel  # Hoy
    assert "opacity: root.touchUi || prevHover.hovered ? 1 : 0" in panel
    assert "opacity: root.touchUi || nextHover.hovered ? 1 : 0" in panel
    assert "height: root.touchUi ? 44 : 28" in panel  # Notificaciones/Eventos


def test_the_panel_asks_the_service_for_the_visible_month() -> None:
    """El rango que se pide cubre el mes visible y sus vecinos."""
    panel = contents(CALENDAR_PANEL)
    assert "updateRange" in panel
    assert "calendar.setRange" in panel


def test_escape_closes_the_dialog_before_the_menu() -> None:
    """Con el overlay abierto, Escape cierra el diálogo y no el menú."""
    menu = contents(SECOND_MENU)
    assert "overlayOpen" in menu
    assert "enabled: root.active && !root.overlayOpen" in menu
    assert "onOverlayChanged: (open) => root.overlayOpen = open" in menu
    assert 'sequence: "Escape"' in contents(DIALOG)


def test_the_calendar_backend_is_go() -> None:
    """Las recurrencias viven en kabuto-gcal, sin dateutil de Python."""
    assert (
        REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-gcal" / "main.go"
    ).is_file()
    assert (
        REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-gcal" / "ics.go"
    ).is_file()
    assert (
        REPOSITORY_ROOT / "modules" / "secondmenu" / "gcal.py"
    ).exists() is False
