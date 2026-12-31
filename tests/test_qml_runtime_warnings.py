"""Regresiones de avisos runtime de QML observados en la shell real.

Cubre los bindings con propiedades indefinidas, los parámetros inyectados en
handlers de señal (deprecados en Qt 6) y el `setPaused()` de una animación que
no está corriendo.
"""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
QUICK = ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
CALENDAR = ROOT / "modules" / "secondmenu" / "CalendarPanel.qml"
SECOND_MENU = ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
CASSETTE = ROOT / "modules" / "music" / "CassetteCover.qml"
THEME_STYLE = ROOT / "theme" / "ThemeStyle.qml"


def _text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_quick_settings_hero_radius_is_defined_on_root() -> None:
    """El héroe leía root.heroRadius, pero la propiedad vivía en un botón."""
    panel = _text(QUICK)
    before_button, separator, after_button = panel.partition(
        "component HeroMediaButton: Item")
    assert separator, "falta el componente HeroMediaButton"

    assert "readonly property int heroRadius:" in before_button
    assert "(Theme.roundness === 0 || Theme.cutCorners) ? 0 : 28" in before_button
    component = after_button.split("component FloatingMenu", 1)[0]
    assert "heroRadius" not in component


def test_quick_settings_media_button_uses_its_own_touch_flag() -> None:
    """Dentro del componente, touchUi es de btn, no de root."""
    panel = _text(QUICK)
    component = panel.split("component HeroMediaButton: Item", 1)[1].split(
        "component FloatingMenu", 1)[0]
    assert "root.touchUi" not in component
    assert "width: btn.touchUi ? (filled ? 44 : 40) : (filled ? 30 : 24)" in component
    assert "implicitSize: btn.touchUi" in component


def test_quick_settings_audio_wave_stops_when_idle() -> None:
    """Sin reproducción la onda no mantiene el timer de 33 ms ni el sampler."""
    panel = _text(QUICK)
    block = panel[panel.index("id: cardWaves"):]
    block = block[:block.index("opacity: 0.72")]
    assert "active: root.active" in block
    assert "&& (root.mediaPlaying || cardWaves.hasActivity)" in block
    record_poll = panel[panel.index("id: recordPoll"):panel.index("id: brightnessDebounce")]
    assert "running: root.active && root.recording" in record_poll


def test_music_panels_release_the_sampler_when_idle() -> None:
    """Compacto y Marea no mantienen el sampler cuando no hay reproducción."""
    panel = _text(ROOT / "modules" / "secondmenu" / "MusicPanel.qml")
    marea = _text(ROOT / "modules" / "music" / "MareaVisualizer.qml")
    assert "active: root.compact && root.active" in panel
    assert "&& (root.playing || spectrum.hasActivity)" in panel
    assert "active: root.playing || wave.hasActivity" in marea
    assert "onCyclePlayer: (delta) => root.cyclePlayer(delta)" in panel


def test_notification_activated_handlers_declare_entry() -> None:
    """Qt 6 avisa si el handler de señal inyecta `entry` sin declararlo."""
    calendar = _text(CALENDAR)
    second_menu = _text(SECOND_MENU)
    assert re.search(
        r"onNotificationActivated:\s*\(entry\)\s*=>\s*"
        r"root\.notificationActivated\(entry\)",
        calendar,
    )
    assert re.search(
        r"onNotificationActivated:\s*\(entry\)\s*=>\s*"
        r"root\.openNotificationApp\(entry\)",
        second_menu,
    )


def test_cassette_only_pauses_spin_while_it_is_running() -> None:
    """setPaused(true) con la animación detenida avisa en Qt 6."""
    cover = _text(CASSETTE)
    assert "id: spinAnimation" in cover
    assert "paused: spinAnimation.running && !root.playing" in cover
    assert "paused: !root.playing || !root.visible || !root.active" not in cover


def test_spectrum_feed_checks_its_stop_process_by_id() -> None:
    """Dentro del proyecto, el Process hijo se referencia por su id."""
    feed = _text(ROOT / "theme" / "SpectrumFeed.qml")

    assert "if (!stopProcess.running) {" in feed
    assert "root.stopProcess" not in feed


def test_theme_style_rices_writer_declares_exit_code() -> None:
    """El handler onExited no puede depender de la inyección de exitCode."""
    style = _text(THEME_STYLE)
    assert re.search(
        r"Process\s*\{\s*id: ricesWriter\b[\s\S]*?onStarted:[\s\S]*?onExited:\s*\(exitCode\)\s*=>\s*\{",
        style,
    )


def test_second_menu_uses_plain_menu_screen_copy() -> None:
    """No se lee la propiedad base `screen`, que se re-resuelve al mapear."""
    menu = _text(SECOND_MENU)
    assert "required property var screen" not in menu
    assert "menuState.activeScreen === root.menuScreen" in menu
    assert "(screen ? screen.width" not in menu
    assert "(screen ? screen.height" not in menu

    for path in (
        ROOT / "modules" / "appmenu" / "AppMenu.qml",
        ROOT / "modules" / "bar" / "PowerMenu.qml",
        ROOT / "modules" / "touch" / "WindowSwitcher.qml",
    ):
        contents = _text(path)
        assert "required property var screen" not in contents, path.name
        assert "menuState.activeScreen === root.menuScreen" in contents, path.name
        assert "=== screen" not in contents, path.name
        assert "(screen ? screen." not in contents, path.name
