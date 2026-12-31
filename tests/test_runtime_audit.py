"""Regresiones de runtime de la auditoría: overlays, Escape y estado en disco."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SHELL = REPOSITORY_ROOT / "shell.qml"
TRAY_MENU = REPOSITORY_ROOT / "modules" / "bar" / "TrayMenu.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
SYSTEM_MONITOR = REPOSITORY_ROOT / "modules" / "secondmenu" / "SystemMonitorPanel.qml"
LOCAL_EVENTS = REPOSITORY_ROOT / "theme" / "LocalEvents.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_every_overlay_opener_closes_the_tray_menu() -> None:
    shell = contents(SHELL)
    helper = shell.split("function closeActiveTrayMenu()", 1)[1].split(
        "property QtObject appMenuState:", 1
    )[0]
    assert "const activeTray = trayMenuState ? trayMenuState.active : null;" in helper
    assert "top.close();" in helper
    assert "trayMenuState.active = null;" in helper

    blocks = {
        "appMenuState": shell.split("property QtObject appMenuState:", 1)[1].split(
            "property QtObject secondMenuState:", 1
        )[0],
        "secondMenuState": shell.split("property QtObject secondMenuState:", 1)[1].split(
            "property QtObject windowSwitcherState:", 1
        )[0],
        "windowSwitcherState": shell.split("property QtObject windowSwitcherState:", 1)[1].split(
            "property QtObject quickState:", 1
        )[0],
        "powerMenuState": shell.split("property QtObject powerMenuState:", 1)[1].split(
            "property QtObject appMenuState:", 1
        )[0],
    }
    for name, block in blocks.items():
        assert "shellRoot.closeActiveTrayMenu();" in block, name


def test_tray_menu_unregisters_when_destroyed() -> None:
    menu = contents(TRAY_MENU)
    destruction = menu.split("Component.onDestruction:", 1)[1].split("signal activated()", 1)[0]
    assert "root.menuState.deactivate(root)" in destruction
    assert "root.notifyClosed(root.menuHandle)" in destruction
    assert "root.opened = false" in destruction


def test_escape_closes_inner_overlays_before_the_secondary_menu() -> None:
    menu = contents(SECOND_MENU)
    assert "function closeInnerOverlay()" in menu
    assert "root.Window.activeFocusItem" in menu
    assert "focused.open === true" in menu
    assert "if (root.closeInnerOverlay())" in menu
    assert menu.index("if (root.closeInnerOverlay())") < menu.index(
        "if (root.closeQuickMenus())"
    )
    monitor = contents(SYSTEM_MONITOR)
    assert "readonly property bool overlayOpen: root.barMenuOpen" in monitor
    assert "function closeOverlay()" in monitor


def test_local_events_serializes_saves_and_uses_kabuto_state() -> None:
    events = contents(LOCAL_EVENTS)
    assert "property bool savePending: false" in events
    assert "if (writer.running)" in events
    assert "root.savePending = true;" in events
    assert '"kabuto-state", "merge", root.configPath' in events
    assert '"kabuto-state", "ensure", root.configPath' in events
    writer = events.split("property Process writer: Process {", 1)[1].split("}", 1)[0]
    assert "if (root.savePending)" in writer
    assert "root.save();" in writer


def test_quick_state_starts_watching_after_initial_load() -> None:
    shell = contents(SHELL)
    loader = shell.split("id: quickStateLoader", 1)[1].split("Process {", 1)[0]
    assert "quickStateFile.reload();" in loader
