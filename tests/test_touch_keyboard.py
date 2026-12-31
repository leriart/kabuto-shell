"""Teclado virtual automático y regresiones táctiles de barra/dock."""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
KEYBOARD = REPOSITORY_ROOT / "theme" / "VirtualKeyboard.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
APPMENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
SECONDMENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
SHORTCUT = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShortcutPanel.qml"
WIFI = REPOSITORY_ROOT / "modules" / "secondmenu" / "WifiNetworkMenu.qml"
CALENDAR = REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarLinkDialog.qml"
STEPPER = REPOSITORY_ROOT / "modules" / "secondmenu" / "StepperInput.qml"
VIZHEX = REPOSITORY_ROOT / "modules" / "music" / "visualizer" / "VizHexField.qml"
WALLPAPER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
HOVER_CHIP = REPOSITORY_ROOT / "components" / "HoverChip.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_virtual_keyboard_singleton_uses_the_backend_and_has_smart_lifecycle() -> None:
    qml = contents(KEYBOARD)
    qmldir = contents(QMLDIR)

    assert "singleton VirtualKeyboard 1.0 VirtualKeyboard.qml" in qmldir
    assert "pragma Singleton" in qml
    assert "Process {" in qml
    assert '"kabuto-wm", "keyboard", root.inflightAction' in qml
    for snippet in (
        "function focusSilently(",
        "function fieldFocused(",
        "function fieldBlurred(",
        "function notePointerPress(",
        "function requestShow(",
        "function requestHide(",
        "function hideSoon(",
        "function toggle(",
        "property bool autoShow: true",
        "root.suppressFocusShow",
        "HandheldMode.enabled",
        "root.activeField.mapFromItem(",
        "root.wanted === root.applied",
        "id: showTimer",
        "id: hideTimer",
    ):
        assert snippet in qml, snippet
    # La UI no habla D-Bus/KConfig con KWin directamente.
    for forbidden in ("qdbus", "gdbus", "busctl", "dbus-send", "kwriteconfig",
                      "QtQuick.Controls", "PanelWindow"):
        assert forbidden not in qml, forbidden


def test_all_text_inputs_touch_focus_and_keyboard_signals() -> None:
    files = (
        APPMENU, SHORTCUT, WIFI, CALENDAR, STEPPER, VIZHEX, WALLPAPER,
    )
    total_inputs = 0
    for path in files:
        source = contents(path)
        inputs = re.findall(r"\bTextInput\s*\{", source)
        if not inputs:
            continue
        total_inputs += len(inputs)
        for block in source.split("TextInput {")[1:]:
            # Primeras propiedades del campo, antes de cerrar el bloque.
            head = block[:1400]
            assert "activeFocusOnPress: true" in head, path.name
    assert total_inputs == 11

    appmenu = contents(APPMENU)
    assert "searchInput.forceActiveFocus" not in appmenu
    assert "VirtualKeyboard.focusSilently(searchInput)" in appmenu
    assert "VirtualKeyboard.fieldFocused(searchInput)" in appmenu
    assert "VirtualKeyboard.hide()" in appmenu
    # Un único handler raíz onActiveChanged: duplicarlo impide cargar QML.
    assert appmenu.count("\n    onActiveChanged:") == 1
    active_block = appmenu[
        appmenu.index("\n    onActiveChanged:"):
        appmenu.index("\n    readonly property var queryInfo", appmenu.index("\n    onActiveChanged:"))
    ]
    assert "VirtualKeyboard.hide();" in active_block
    assert "VirtualKeyboard.notePointerPress(" in appmenu
    assert "Qt.ImhNoPredictiveText" in appmenu

    second = contents(SECONDMENU)
    assert "VirtualKeyboard.hide()" in second
    assert "VirtualKeyboard.notePointerPress(" in second
    assert "root.overlayOpen = false;" in second
    assert "VirtualKeyboard.hide();" in second.split("onCategoryChanged:")[1]

    shortcut = contents(SHORTCUT)
    assert "VirtualKeyboard.fieldFocused(searchInput)" in shortcut
    assert "Qt.ImhNoPredictiveText" in shortcut

    wifi = contents(WIFI)
    assert "VirtualKeyboard.fieldFocused(passwordInput)" in wifi
    assert "VirtualKeyboard.fieldBlurred(passwordInput)" in wifi
    assert "Qt.ImhSensitiveData" in wifi

    calendar = contents(CALENDAR)
    assert "VirtualKeyboard.fieldFocused(nameInput)" in calendar
    assert "VirtualKeyboard.fieldFocused(nameField)" in calendar
    assert "VirtualKeyboard.fieldFocused(urlField)" in calendar
    assert "VirtualKeyboard.hide()" in calendar
    assert "Qt.ImhUrlCharactersOnly" in calendar

    stepper = contents(STEPPER)
    assert "VirtualKeyboard.fieldFocused(field)" in stepper
    assert "VirtualKeyboard.fieldBlurred(field)" in stepper
    assert "Qt.ImhFormattedNumbersOnly" in stepper
    assert "onEditingFinished: root.commitText()" in stepper

    viz = contents(VIZHEX)
    assert "Connections {" in viz
    assert "VirtualKeyboard.fieldFocused(input)" in viz
    assert "VirtualKeyboard.fieldBlurred(input)" in viz
    # El contrato existente del campo hex se conserva intacto.
    assert "onActiveFocusChanged: if (!activeFocus) root.commitText()" in viz

    wallpaper = contents(WALLPAPER)
    assert "VirtualKeyboard.fieldFocused(onlineSearchInput)" in wallpaper
    assert "VirtualKeyboard.fieldBlurred(onlineSearchInput)" in wallpaper


def test_touch_disables_synthetic_hover_everywhere() -> None:
    qml_files = list((REPOSITORY_ROOT / "modules").rglob("*.qml"))
    qml_files += list((REPOSITORY_ROOT / "components").rglob("*.qml"))
    hover_files = 0
    for path in qml_files:
        source = contents(path)
        if "HoverHandler {" in source:
            hover_files += 1
            assert "HandheldMode.enabled" in source, path.name
        assert "hoverEnabled: true" not in source, path.name
    assert hover_files > 30
    hover_chip = contents(HOVER_CHIP)
    assert "enabled: !HandheldMode.enabled" in hover_chip

    # Los handlers de hover de barra/dock se apagan en touch; los de toque
    # (PointHandler) siguen activos y renuevan la espera táctil.
    bar = contents(BAR)
    dock = contents(DOCK)
    for source in (bar, dock):
        assert "PointHandler {" in source
        assert "acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Pen" in source
        # PointHandler siempre hace passive grab; no tiene propiedad blocking.
        assert "blocking:" not in source
        assert "function noteTouchInteraction()" in source
        assert "bar.noteTouchInteraction()" in source or \
            "dock.noteTouchInteraction()" in source


def test_bar_and_dock_catchers_use_screen_relative_origins() -> None:
    bar = contents(BAR)
    dock = contents(DOCK)

    for source in (bar, dock):
        assert "windowOriginX" in source
        assert "windowOriginY" in source
        assert "bar.x + hitArea.x" not in source
        assert "dock.x + hitArea.x" not in source
        assert "&& !revealArea.pressed" in source
        assert "property bool touchDown: false" in source

    # El hover de barra/dock atiende sólo ratón/trackpad (no el dedo), y la
    # espera táctil no se recorta mientras el ratón siga encima.
    for source in (bar, dock):
        assert "acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad" in source
    assert "if (!bar.menuOpen && !barHover.hovered)" in bar
    assert "if (!dock.menuOpen && !dockHover.hovered)" in dock
    # La franja sensible del borde crece en touch para acertar con el dedo.
    theme = contents(REPOSITORY_ROOT / "theme" / "Theme.qml")
    assert "readonly property int touchHotEdge: 32" in theme
    assert "Theme.touchHotEdge : Theme.barHotEdge" in bar
    assert "Theme.touchHotEdge : Theme.dockHotEdge" in dock

    # Popups locales de la barra mantienen su revelado; el AppMenu global
    # mantiene el dock mientras está abierto o cerrando.
    assert "property var localPopups: ({})" in bar
    assert "bar.localPopupOpen" in bar
    assert 'bar.noteLocalPopup("volume", popupOpen)' in bar
    assert 'bar.noteLocalPopup("mic", popupOpen)' in bar
    assert '"clock", optionsOpen' in bar
    assert "dock.appMenuState !== null" in dock
    assert "dock.appMenuState.opened" in dock
    assert "appMenu.closing" in dock

    # Swipes táctiles también en el dock normal y con reordenación por ratón.
    assert dock.count("swipeEnabled: true") >= 4
    assert dock.count("onSwipeRequested: function(direction)") >= 4
    assert "musicTile.hovering || HandheldMode.enabled" in dock


def test_touch_menus_dismiss_keyboard_outside_and_close_modals() -> None:
    quick = contents(
        REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
    )
    calendar_panel = contents(
        REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarPanel.qml"
    )
    calendar_dialog = contents(CALENDAR)
    pomodoro = contents(
        REPOSITORY_ROOT / "modules" / "secondmenu" / "PomodoroCard.qml"
    )

    # Cierre exterior pasivo: no hay capa con z que tape los FloatingMenu
    # anidados dentro del RowLayout; el PointHandler cierra sólo si el toque
    # cae fuera de todos los menús abiertos.
    assert "z: 20" not in quick
    assert "PointHandler {" in quick
    assert "root.pointInsideOpenMenu(point.scenePosition.x" in quick
    assert "root.closeMenus()" in quick
    assert "onClicked: root.closeMenus()" in quick
    assert "containsScenePoint" in pomodoro
    # El modal de calendario no deja bloqueado el overlay al cambiar de
    # categoría o destruirse el panel.
    assert "Component.onDestruction: root.overlayChanged(false)" in calendar_panel
    assert "Component.onDestruction: {" in calendar_dialog
    assert "VirtualKeyboard.fieldBlurred(null)" in calendar_dialog
