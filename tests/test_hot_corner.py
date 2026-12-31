"""Esquina activa del lanzador (idea de Ryoku, apagada por defecto)."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LAYOUT = REPOSITORY_ROOT / "theme" / "ShellLayout.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"
CORNER = REPOSITORY_ROOT / "modules" / "appmenu" / "CornerTrigger.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_the_hot_corner_persists_in_display_json() -> None:
    layout = contents(LAYOUT)

    assert "property bool hotCorner: false" in layout
    assert "function setHotCorner(value)" in layout
    assert "onHotCornerChanged: if (!root.syncing) root.save()" in layout
    assert '\\"hotCorner\\":' in layout
    assert '"hotCorner":false' in layout
    assert "root.hotCorner = adapter.hotCorner === true" in layout


def test_bar_and_dock_offer_the_hot_corner_switch() -> None:
    panel = contents(PANEL)

    assert 'label: "Esquina de aplicaciones"' in panel
    assert "value: ShellLayout.hotCorner" in panel
    assert "onToggled: ShellLayout.setHotCorner(!ShellLayout.hotCorner)" in panel


def test_the_corner_surface_is_small_click_through_safe_and_delayed() -> None:
    corner = contents(CORNER)

    assert "PanelWindow {" in corner
    assert "required property var modelData" in corner
    assert "visible: root.enabled" in corner
    assert "implicitWidth: 12" in corner
    assert "implicitHeight: 12" in corner
    assert "exclusiveZone: -2" in corner
    assert "focusable: false" in corner
    assert "WlrLayershell.layer: WlrLayer.Top" in corner
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in corner
    assert 'WlrLayershell.namespace: "utility"' in corner
    assert "property int holdMs: 160" in corner
    assert "hoverEnabled: !HandheldMode.enabled" in corner
    assert "onEntered:" in corner
    assert "onExited:" in corner
    assert "root.armed = false;" in corner
    assert "root.armed = true;" in corner
    # En táctil no hay salida por hover: no se desarma al disparar.
    assert "if (!HandheldMode.enabled)\n            root.armed = false;" in corner
    assert "signal triggered()" in corner
    assert "QtQuick.Controls" not in corner


def test_shell_opens_the_app_menu_on_the_triggering_screen() -> None:
    shell = contents(SHELL)

    assert "id: cornerTriggerLoader" in shell
    assert "active: ShellLayout.loaded && ShellLayout.hotCorner" in shell
    assert "delegate: CornerTrigger {" in shell
    assert "enabled: ShellLayout.hotCorner" in shell
    assert "!shellRoot.appMenuState.opened" in shell
    assert "!shellRoot.secondMenuState.opened" in shell
    assert "!shellRoot.powerMenuState.opened" in shell
    assert "!shellRoot.isCaptureApp(" in shell
    assert "shellRoot.appMenuState.open(modelData);" in shell


def test_overlays_are_mutually_exclusive_and_corner_ignores_other_menus() -> None:
    shell = contents(SHELL)
    state = shell.split("property QtObject appMenuState:", 1)[1].split(
        "property QtObject secondMenuState:", 1
    )[0]
    corner = shell.split("delegate: CornerTrigger {", 1)[1].split("}", 1)[0]

    # Abrir el lanzador cierra el menú de energía y el de bandeja mediante
    # el helper compartido por todos los overlays.
    assert "if (powerMenuState && powerMenuState.opened)" in state
    assert "powerMenuState.close();" in state
    assert "shellRoot.closeActiveTrayMenu();" in state
    helper = shell.split("function closeActiveTrayMenu()", 1)[1].split(
        "property QtObject appMenuState:", 1
    )[0]
    assert "const activeTray = trayMenuState ? trayMenuState.active : null;" in helper
    assert "trayMenuState.active = null;" in helper
    # La esquina activa no se dispara encima de estos overlays.
    assert "!shellRoot.windowSwitcherState.opened" in corner
    assert "!shellRoot.windowSwitcherState.closing" in corner
    assert "!shellRoot.appMenuState.closing" in corner
    assert "!shellRoot.secondMenuState.closing" in corner
    assert "!shellRoot.powerMenuState.closing" in corner
    assert "shellRoot.trayMenuState.active !== null" in corner


def test_opening_power_menu_closes_other_overlays() -> None:
    shell = contents(SHELL)
    power = shell.split("property QtObject powerMenuState:", 1)[1].split(
        "property QtObject appMenuState:", 1
    )[0]
    assert "if (appMenuState && appMenuState.opened)" in power
    assert "if (secondMenuState && secondMenuState.opened)" in power
    assert "if (windowSwitcherState && windowSwitcherState.opened)" in power
    assert "appMenuState.close();" in power
    assert "secondMenuState.close();" in power
    assert "windowSwitcherState.close();" in power

    second = shell.split("property QtObject secondMenuState:", 1)[1].split(
        "property QtObject windowSwitcherState:", 1
    )[0]
    assert "if (powerMenuState && powerMenuState.opened)" in second
    assert "powerMenuState.close();" in second
