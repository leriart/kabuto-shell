"""Rutas XDG en QML y timers que se detienen al terminar.

Kabuto escribe su estado con XDG_CONFIG_HOME/XDG_CACHE_HOME cuando están
definidos; los lectores QML deben usar las mismas rutas para no perder
preferencias, espectro o avisos de actualización.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]

XDG_FILES = {
    "theme/UpdateStatus.qml": 'Quickshell.env("XDG_CONFIG_HOME")',
    "theme/SpectrumFeed.qml": 'Quickshell.env("XDG_CACHE_HOME")',
    "modules/music/MusicSettings.qml": 'Quickshell.env("XDG_CACHE_HOME")',
    # Spectrum consume SpectrumFeed.spec: la única ruta XDG de waves vive
    # en el singleton, ya no se duplica en cada consumidor.
    "modules/music/visualizer/VisualizerFeed.qml": 'Quickshell.env("XDG_CACHE_HOME")',
    # PanelSettings guarda preferencias de usuario en config; conserva
    # además la ruta antigua de caché para migrarla.
    "modules/secondmenu/PanelSettings.qml": 'Quickshell.env("XDG_CONFIG_HOME")',
    "theme/PomodoroTimer.qml": 'Quickshell.env("XDG_CONFIG_HOME")',
    "modules/bar/Tray.qml": 'Quickshell.env("XDG_CONFIG_HOME")',
}


def test_qml_state_readers_respect_xdg_homes() -> None:
    for relative, marker in XDG_FILES.items():
        contents = (REPOSITORY_ROOT / relative).read_text(encoding="utf-8")
        assert marker in contents, relative
        # Conserva el respaldo clásico cuando la variable no existe.
        assert ("/kabuto" in contents), relative


def test_cassette_color_poll_stops_when_finished_or_failed() -> None:
    contents = (
        REPOSITORY_ROOT / "modules" / "music" / "CassetteCover.qml"
    ).read_text(encoding="utf-8")
    timer = contents[contents.index("id: poll"):contents.index("    // Carrete:")]

    assert "poll.stop();" in timer
    assert "sampler.attempts > 25" in timer
    assert "root._target = root.fallbackColor;" in timer
