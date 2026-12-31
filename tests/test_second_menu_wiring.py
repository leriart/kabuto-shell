"""Contrato del cableado del menú secundario (calendario).

El menú secundario se abre desde el reloj de la barra y es independiente
del menú de aplicaciones. Aquí se comprueba el cableado sin levantar la
shell: señales, estado global, IPC y Loader.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]

CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
SECOND_MENU_DIR = REPOSITORY_ROOT / "modules" / "secondmenu"
SECOND_MENU = SECOND_MENU_DIR / "SecondMenu.qml"
CALENDAR_PANEL = SECOND_MENU_DIR / "CalendarPanel.qml"
NOTIFICATION_HISTORY = SECOND_MENU_DIR / "NotificationHistory.qml"
OPEN_APP = SECOND_MENU_DIR / "openapp.sh"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_clock_emits_activated_signal() -> None:
    """El reloj emite activated para que la barra abra el menú."""
    assert "signal activated()" in contents(CLOCK)


def test_clock_has_mouse_area() -> None:
    """El reloj es clicable mediante un MouseArea."""
    assert "MouseArea" in contents(CLOCK)


def test_bar_has_open_second_menu() -> None:
    """La barra expone openSecondMenu()."""
    assert "openSecondMenu" in contents(BAR)


def test_bar_has_second_menu_loader() -> None:
    """La barra carga SecondMenu en un Loader."""
    assert "SecondMenu" in contents(BAR)


def test_shell_has_second_menu_state() -> None:
    """La shell mantiene el estado global del menú secundario."""
    assert "secondMenuState" in contents(SHELL)


def test_shell_has_menu2_ipc() -> None:
    """Existe un IPC menu2 para atajos de KDE."""
    assert 'target: "menu2"' in contents(SHELL)


def test_app_menu_opening_closes_second_menu() -> None:
    """Abrir el menú de apps cierra el secundario."""
    contents_shell = contents(SHELL)
    assert "secondMenuState.close()" in contents_shell


def test_second_menu_opening_closes_app_menu() -> None:
    """Abrir el menú secundario cierra el de apps."""
    contents_shell = contents(SHELL)
    assert "appMenuState.close()" in contents_shell


def test_shell_keeps_a_notification_history() -> None:
    """La shell guarda un historial porque el servidor sólo retiene la última."""
    assert "notificationHistoryModel" in contents(SHELL)


def test_bar_passes_the_notification_history() -> None:
    """La barra entrega el historial al menú secundario."""
    assert "notificationHistory" in contents(BAR)


def test_history_keeps_the_desktop_entry() -> None:
    """Cada entrada guarda su .desktop para poder abrir la app al pulsarla."""
    assert "desktopEntry: String(notification.desktopEntry" in contents(SHELL)


def test_history_can_be_cleared() -> None:
    """El historial ofrece un botón Limpiar que vacía el modelo."""
    contents_history = contents(NOTIFICATION_HISTORY)
    assert "Limpiar" in contents_history
    assert "root.model.clear()" in contents_history


def test_history_row_activates_its_app() -> None:
    """Pulsar una notificación avisa al menú para abrir la app de origen."""
    assert "signal notificationActivated" in contents(NOTIFICATION_HISTORY)
    assert "onNotificationActivated" in contents(CALENDAR_PANEL)
    assert "openNotificationApp" in contents(SECOND_MENU)


def test_second_menu_category_uses_the_bell_icon() -> None:
    """La categoría del rail se identifica con el icono de notificaciones."""
    assert 'icon: "notifications"' in contents(SECOND_MENU)


def test_the_configs_category_uses_the_menu_kanji() -> None:
    """La categoría de configuración se identifica con el kanji del menú."""
    contents_menu = contents(SECOND_MENU)

    assert 'key: "configs"' in contents_menu
    assert 'glyph: "兜"' in contents_menu
    assert 'root.category === "configs"' in contents_menu
    assert "ShellConfigPanel {" in contents_menu


def test_header_shows_the_current_temperature() -> None:
    """La temperatura actual se muestra en la píldora junto al reloj."""
    panel = contents(CALENDAR_PANEL)
    assert "Math.round(weather.temperature)" in panel
    assert "weatherPill" in panel
    assert "weatherByDay" in panel
    assert "weather.iconFor(cellItem.forecast" in panel
    # Reloj de 12 horas también en la categoría Calendario.
    assert "clock.date.getHours() % 12" in panel
    assert "text: root.clockTime" in panel
    assert 'toString(clock.date, "hh:mm")' not in panel


def test_calendar_receives_the_global_quick_state() -> None:
    """La categoría Calendario puede activar No molestar desde su pie."""
    menu = contents(SECOND_MENU)
    component = menu[menu.index("id: calendarComponent"):
                     menu.index("id: musicComponent")]
    assert "quickState: root.quickState" in component
    assert "quickState: root.quickState" in contents(CALENDAR_PANEL)
    history = contents(NOTIFICATION_HISTORY)
    assert 'text: "No molestar"' in history
    assert "root.quickState.doNotDisturb" in history
    assert "root.model.clear()" in history


def test_notifications_collapse_into_a_see_more_button() -> None:
    """La tarjeta muestra dos avisos y pliega el resto con Ver N más."""
    history = contents(NOTIFICATION_HISTORY)
    assert "maxCollapsed: 2" in history
    assert "root.hiddenCount" in history
    assert '"Ver " + root.hiddenCount + " más"' in history
    assert '"Ver menos"' in history


def test_openapp_script_is_gone_and_second_menu_uses_go_open_app() -> None:
    """openapp.sh fue portado a kabuto-wm open-app: SecondMenu usa el argv Go."""
    assert not OPEN_APP.exists(), (
        "modules/secondmenu/openapp.sh debe borrarse: lo sustituye openapp.go"
    )
    menu = contents(SECOND_MENU)
    assert 'openAppProc.command = ["kabuto-wm", "open-app", entry]' in menu, (
        "openNotificationApp debe lanzar con kabuto-wm open-app"
    )
    assert "openAppScript" not in menu
    assert "openapp.sh" not in menu


def test_openapp_go_rejects_paths() -> None:
    """El id llega de una notificación: el Go lo valida (ni rutas ni metacaracteres)."""
    go_source = (
        REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "openapp.go"
    ).read_text(encoding="utf-8")
    assert "openAppEntryPattern" in go_source
    assert "A-Za-z0-9._-" in go_source
    assert "entrada inválida" in go_source
