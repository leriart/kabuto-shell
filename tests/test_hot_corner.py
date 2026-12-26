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
    assert '\\"hotCorner\\":false' in layout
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
    assert "WlrLayershell.layer: WlrLayer.Overlay" in corner
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in corner
    assert 'WlrLayershell.namespace: "utility"' in corner
    assert "property int holdMs: 160" in corner
    assert "hoverEnabled: true" in corner
    assert "onEntered:" in corner
    assert "onExited:" in corner
    assert "root.armed = false;" in corner
    assert "root.armed = true;" in corner
    assert "signal triggered()" in corner
    assert "QtQuick.Controls" not in corner


def test_shell_opens_the_app_menu_on_the_triggering_screen() -> None:
    shell = contents(SHELL)

    assert "delegate: CornerTrigger {" in shell
    assert "enabled: ShellLayout.hotCorner" in shell
    assert "!shellRoot.appMenuState.opened" in shell
    assert "!shellRoot.secondMenuState.opened" in shell
    assert "!shellRoot.powerMenuState.opened" in shell
    assert "!shellRoot.isCaptureApp(" in shell
    assert "shellRoot.appMenuState.open(modelData);" in shell
