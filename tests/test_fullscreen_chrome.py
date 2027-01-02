"""Cromo en pantalla completa: barra, dock y notch se repliegan."""

from __future__ import annotations

from pathlib import Path

REPA = Path(__file__).resolve().parents[1]
BAR = REPA / "modules" / "bar" / "Bar.qml"
DOCK = REPA / "modules" / "dock" / "Dock.qml"
NOTCH = REPA / "modules" / "touch" / "WindowNotch.qml"
CRT = REPA / "components" / "ReCoreCrt.qml"
SHELL = REPA / "shell.qml"
BAR_JS = REPA / "modules" / "bar" / "BarSmartHide.js"
DOCK_JS = REPA / "modules" / "dock" / "DockSmartHide.js"


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_shell_feeds_fullscreen_per_monitor_to_bar_and_dock() -> None:
    shell = read(SHELL)
    assert shell.count(
        "fullscreenHere: activeWindowService.isFullscreenOn(modelData.name)"
    ) == 2
    # Sin `required`: required con inicializador es error de componente en
    # Quickshell C++ (Bar.qml no carga) — el gate lo pone shell.qml igual.
    assert "property bool fullscreenHere: false" in read(BAR)
    assert "property bool fullscreenHere: false" in read(DOCK)
    assert "required property bool fullscreenHere" not in read(BAR)
    assert "required property bool fullscreenHere" not in read(DOCK)


def test_anchored_chrome_loses_its_pin_on_its_own_fullscreen_monitor() -> None:
    bar = read(BAR)
    dock = read(DOCK)
    assert "readonly property bool pinnedHere: bar.anchored && !bar.fullscreenHere" in bar
    assert "readonly property bool pinnedHere: dock.dockPinned && !dock.fullscreenHere" in dock
    # La reserva de franja usa el pin efectivo, no el guardado.
    assert "BarSmartHide.exclusiveZone(bar.pinnedHere, Theme.barHeight," in bar
    assert "DockSmartHide.exclusiveZone(dock.pinnedHere, dock.metrics)" in dock


def test_smart_hide_libraries_treat_fullscreen_as_dynamic() -> None:
    # library-level: anclada + fullscreen sin puntero -> hidden; con puntero -> revealed
    for src in (read(BAR_JS), read(DOCK_JS)):
        assert "function smartStateFor(" in src
        assert "&& !fullscreen" in src
        assert "if (fullscreen) {" in src


def test_every_pinned_gate_uses_the_effective_pin() -> None:
    bar = read(BAR)
    dock = read(DOCK)
    # Sin puntero, entrar en fullscreen repliega (no queda revelada de antes).
    assert "onFullscreenHereChanged:" in bar
    assert "onFullscreenHereChanged:" in dock
    # Táctil y capturador exterior se gobiernan por pinnedHere.
    assert "!bar.pinnedHere && bar.touchRevealActive" in bar
    assert "if (!bar.pinnedHere) {" in bar
    assert "!dock.pinnedHere && !dockHover.hovered" in dock
    assert "!dock.pinnedHere && dock.touchRevealActive" in dock
    # La notificación no impone la barra sobre fullscreen.
    assert "bar.fullscreenHere" in bar.split("readonly property string smartState:")[1].split("readonly property bool wantsReveal:")[0]


def test_bar_settles_hidden_when_it_starts_hidden() -> None:
    """B1: nacer oculta (dinámica con ventana cercana) no pasa por el cambio.

    settledHidden debe inicializarse en onCompleted, espejo del dock.
    """
    bar = read(BAR)
    completed = bar.split("Component.onCompleted: {", 1)[1].split("onDestruction", 1)[0]
    assert "if (!bar.wantsReveal && !bar.menuOpen)" in completed
    assert "bar.settledHidden = true;" in completed


def test_notch_disappears_on_fullscreen_and_saves_its_fbo_when_collapsed() -> None:
    notch = read(NOTCH)
    assert "&& !root.fullScreen" in notch
    assert "layer.enabled: root.shown || opacity > 0" in notch
    assert "layer.enabled: true" not in notch


def test_crt_stops_requesting_frames_in_game_mode() -> None:
    crt = read(CRT)
    assert "updatesEnabled: visible && !GameMode.active" in crt


def test_marea_visualizer_unmounts_on_fullscreen() -> None:
    bar = read(BAR)
    assert "active: bar.marea && bar.shown && !bar.fullscreenHere" in bar
