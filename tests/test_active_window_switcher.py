"""Centro de ventanas desde el chip de ventana activa de la barra.

Un clic en ActiveWindow abre el overlay WindowSwitcher existente (la misma
tarjeta que lista ventanas visibles y enfoca/restaura con kabuto-wm
window-focus), sin añadir backends nuevos.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
ACTIVE_WINDOW = REPOSITORY_ROOT / "modules" / "bar" / "ActiveWindow.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
SWITCHER = REPOSITORY_ROOT / "modules" / "touch" / "WindowSwitcher.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_active_window_chip_emits_activation_on_click() -> None:
    source = contents(ACTIVE_WINDOW)
    assert "signal activated()" in source
    assert "MouseArea {" in source
    assert "onClicked: root.activated()" in source
    assert "cursorShape: Qt.PointingHandCursor" in source


def test_bar_opens_and_toggles_window_switcher_from_active_window_chip() -> None:
    bar = contents(BAR)
    shell = contents(SHELL)
    switcher = contents(SWITCHER)

    assert "function openWindowSwitcher()" in bar
    block = bar.split("function openWindowSwitcher()", 1)[1].split(
        "function openPowerMenu()", 1
    )[0]
    assert "closeTrayMenu();" in block
    assert "if (!windowSwitcherState)" in block
    assert "windowSwitcherState.opened" in block
    assert "windowSwitcherState.close();" in block
    assert "appMenuState.close();" in block
    assert "secondMenuState.close();" in block
    assert "windowSwitcherState.open(bar.screen);" in block

    # Los tres sitios donde se instancia ActiveWindow (carril horizontal,
    # vertical y componente de estado) abren el selector al pulsarse.
    assert bar.count("onActivated: bar.openWindowSwitcher()") >= 3

    assert "windowSwitcherState: shellRoot.windowSwitcherState" in shell
    assert 'focusProc.command = ["kabuto-wm", "window-focus", id]' in switcher
