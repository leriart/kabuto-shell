"""El volumen de las notificaciones se elige en Calendario y persiste.

La categoría Calendario (notificaciones/eventos) esconde el volumen tras un
botón de altavoz en el título del historial: al pulsarlo se despliega un
deslizador compacto. La elección se guarda en ~/.config/kabuto/sound.json,
junto al interruptor de sonidos, y shell.qml la lee en cada notificación.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CALENDAR = REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarPanel.qml"
HISTORY = REPOSITORY_ROOT / "modules" / "secondmenu" / "NotificationHistory.qml"
SETTINGS = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "NotificationSoundSettings.qml"
)
SHELL_QML = REPOSITORY_ROOT / "shell.qml"


def test_calendar_offers_a_hidden_notification_volume_slider() -> None:
    panel = CALENDAR.read_text(encoding="utf-8")
    history = HISTORY.read_text(encoding="utf-8")

    assert "NotificationSoundSettings" in panel
    assert "DropdownChoice" not in panel, "el volumen ya no es un desplegable"
    assert "showVolumeControl: true" in panel
    assert "volume: notificationSound.volume" in panel
    assert "notificationSound.setVolume(value)" in panel
    # El control vive escondido en el historial, no como fila fija del panel.
    assert "soundRow" not in panel
    assert "- switchRow.height\n                    - 2 * rightColumn.spacing" in panel

    assert "property bool volumeOpen: false" in history
    assert "id: volumeButton" in history
    assert "onClicked: root.volumeOpen = !root.volumeOpen" in history
    assert "id: volumeRow" in history
    assert "height: root.volumeOpen ? (root.touchUi ? 40 : 28) : 0" in history
    assert "opacity: root.volumeOpen ? 1 : 0" in history
    assert "Behavior on height" in history
    assert "Behavior on opacity" in history
    assert "duration: 180" in history, "el desplegable se anima al aparecer"
    assert "SettingSlider" in history
    assert 'label: "Volumen"' in history
    assert "suffix: \" %\"" in history
    assert "onCommitted:" in history
    assert "anchors.top: volumeRow.bottom" in history, (
        "la lista debe dejar sitio al deslizador cuando se abre"
    )


def between(source: str, start: str, end: str) -> str:
    begin = source.index(start)
    finish = source.index(end, begin)
    return source[begin:finish]


def test_the_volume_button_is_touchable_and_discoverable() -> None:
    history = HISTORY.read_text(encoding="utf-8")
    title_row = between(history, "id: titleRow", "Row {")
    button = between(history, "id: volumeButton", "id: volumeRow")

    # Objetivo táctil de 32 px normal y 44 px en touch; la fila del título
    # crece para alojarlo.
    assert "height: root.touchUi ? 44 : 32" in title_row
    assert "width: root.touchUi ? 44 : 32" in button
    assert "height: root.touchUi ? 44 : 32" in button
    assert "radius: root.touchUi ? 22 : 16" in button
    # En reposo sigue visible (0.65) y se enciende al hover o al abrir; en
    # touch permanece siempre visible.
    assert "opacity: root.volumeOpen || volumeHover.hovered" in button
    assert "|| root.touchUi ? 1 : 0.65" in button
    assert "Behavior on opacity" in button
    # El deslizador sigue plegado por defecto.
    assert "property bool volumeOpen: false" in history


def test_notification_history_scales_for_touch() -> None:
    """En touch el volumen y las acciones tienen objetivos y texto legibles."""
    history = HISTORY.read_text(encoding="utf-8")

    assert "readonly property bool touchUi: HandheldMode.enabled" in history
    assert "readonly property int rowHeight: root.touchUi ? 72 : 60" in history

    title_row = between(history, "id: titleRow", "Row {")
    assert "height: root.touchUi ? 44 : 32" in title_row

    volume_row = between(history, "id: volumeRow", "Behavior on height")
    assert "height: root.volumeOpen ? (root.touchUi ? 40 : 28) : 0" in volume_row

    action_row = between(history, "id: actionRow", "Row {")
    assert "height: root.touchUi ? 44 : 34" in action_row

    live_row = between(history, "id: liveActionRow", "Row {")
    assert "height: root.hasLiveActions ? (root.touchUi ? 44 : 28) : 0" in live_row
    assert "height: root.touchUi ? 44 : 28" in history

    expand_row = between(history, "id: expandRow", "Text {")
    assert "height: root.hasMore ? (root.touchUi ? 44 : 28) : 0" in expand_row

    assert "font.pixelSize: root.touchUi ? 12 : 10" in history
    assert "font.pixelSize: root.touchUi ? 13 : 11" in history
    assert "height: root.touchUi ? 44 : 34" in history
    assert "root.maxCollapsed * root.rowHeight" in history


def test_clear_is_disabled_when_there_are_no_notifications() -> None:
    history = HISTORY.read_text(encoding="utf-8")
    clear = between(history, "id: clearButton", "id: liveActionRow")

    assert "Limpiar" in clear
    assert "enabled: root.count > 0" in clear
    assert "opacity: root.count > 0 ? 1 : 0.45" in clear
    assert "root.model.clear()" in clear


def test_history_chrome_uses_line_icons_with_theme_fallbacks() -> None:
    history = HISTORY.read_text(encoding="utf-8")

    assert 'import "../icons/BarIcons.js" as BarIcons' in history
    assert "LineIcon {" in history
    # Volumen, No molestar, Limpiar y el estado vacío usan la familia lineal.
    assert "name: BarIcons.volumeLineName(" in history
    assert 'name: "dnd"' in history
    assert 'name: "trash"' in history
    assert 'name: "notifications"' in history
    assert "size: 24" in history
    assert "visible: !volumeLineIcon.available" in history
    assert "visible: !dndLineIcon.available" in history
    assert "visible: !clearLineIcon.available" in history
    assert "visible: !emptyLineIcon.available" in history
    # Conserva el respaldo temático con IconResolver.firstOf.
    assert history.count("IconResolver.firstOf(") >= 4
    # «Todo al día» ya no lleva una opacidad inventada.
    assert "opacity: 0.7" not in history
    assert 'text: "Todo al día"' in history


def test_clear_line_icon_tints_use_icon_tokens_not_text() -> None:
    history = HISTORY.read_text(encoding="utf-8")
    clear_line = between(history, "id: clearLineIcon", "IconImage {")

    assert 'name: "trash"' in clear_line
    assert "Theme.m3Error" in clear_line
    assert "Theme.iconTintHover" in clear_line
    assert "Theme.iconTint" in clear_line
    assert "Theme.text" not in clear_line
    assert "Theme.textDim" not in clear_line


def test_the_volume_lives_in_the_shared_sound_config() -> None:
    settings = SETTINGS.read_text(encoding="utf-8")

    assert 'ThemeStyle.configDir + "/sound.json"' in settings
    assert "notificationVolume" in settings
    assert "property int volume: 100" in settings
    assert '"kabuto-state", "set", root.settingsPath' in settings, (
        "la escritura atómica conserva enabled y claves futuras vía backend"
    )
    assert "python3" not in settings
    assert "watchChanges: true" in settings
    assert "Math.max(0, Math.min(100, number))" in settings, (
        "el volumen se limita a 0..100"
    )


def test_the_hidden_volume_slider_does_not_capture_input_when_collapsed() -> None:
    """El deslizador plegado no intercepta clics ni foco del historial."""
    history = HISTORY.read_text(encoding="utf-8")
    row = between(history, "id: volumeRow", "Behavior on height")

    assert "enabled: root.volumeOpen" in row
    assert "visible: root.volumeOpen || opacity > 0" in row


def test_the_volume_writes_are_serialized_without_losing_the_latest_value() -> None:
    """Dos cambios seguidos no pisan el proceso de escritura en marcha."""
    settings = SETTINGS.read_text(encoding="utf-8")

    assert "property bool savePending: false" in settings
    assert "function flushSave()" in settings
    assert "if (!root.loaded || !root.savePending || writer.running)" in settings
    assert "root.savePending = false;" in settings
    assert "root.savePending = true;" in settings
    assert "if (root.savePending)" in settings
    assert "root.flushSave();" in settings


def test_the_shell_plays_notifications_at_the_saved_volume() -> None:
    contents = SHELL_QML.read_text(encoding="utf-8")

    assert "property int notificationVolume: 100" in contents
    assert "soundPrefs.notificationVolume" in contents
    assert '"message-new-instant"' in contents
    assert '"dialog-warning"' in contents
    # Los demás sonidos siguen al 100 %: playEventSound no recibe volumen.
    assert '"audio-volume-change"' in contents
