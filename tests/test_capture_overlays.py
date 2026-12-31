"""Los overlays de la shell se apartan antes de la captura de Spectacle."""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SHELL = REPOSITORY_ROOT / "shell.qml"
CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"
QUICK = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"


def test_shell_closes_overlays_when_capture_app_is_active() -> None:
    contents = SHELL.read_text(encoding="utf-8")

    assert "function isCaptureApp(" in contents
    assert 'text.indexOf("spectacle") >= 0' in contents
    assert "function closeOverlaysForCapture()" in contents
    assert "state.opened = false;" in contents
    assert "state.closing = false;" in contents
    assert "state.activeScreen = null;" in contents
    assert "shellRoot.closeOverlaysForCapture()" in contents
    assert 'target: "overlays"' in contents
    assert "function close(): void" in contents
    assert "trayMenuState.active = null;" in contents


def test_capture_triggers_close_overlays_before_launching_spectacle() -> None:
    clock = CLOCK.read_text(encoding="utf-8")
    quick = QUICK.read_text(encoding="utf-8")

    assert 'Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"])' in clock
    assert "screenshotLaunchTimer.restart()" in clock
    assert "id: screenshotLaunchTimer" in clock
    assert 'Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"])' in quick
    assert "screenshotLaunchTimer.restart()" in quick
    assert "id: screenshotLaunchTimer" in quick
    # El contrato exige esperar ~0.25 s tras cerrar overlays antes de capturar.
    timer = re.search(
        r"id: screenshotLaunchTimer\s*\n\s*(?://[^\n]*\n\s*)*interval: (\d+)",
        quick,
    )
    assert timer is not None
    assert 250 <= int(timer.group(1)) <= 260
    # El comando de captura sigue siendo el mismo contrato.
    assert 'command: ["kabuto-wm", "screenshot"]' in quick


def test_record_start_closes_the_shell_overlays_before_capturing() -> None:
    record = (
        REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "record.go"
    ).read_text(encoding="utf-8")

    assert '"overlays", "close"' in record
    assert "kabuto-shell-ipc" in record
    assert record.index("\trecordCloseOverlays()\n") < record.index(
        "spawnRecord(command)"
    )


def test_clock_record_status_uses_direct_argv() -> None:
    """El estado de grabación se pide con argv directo, sin `sh -c`.

    `kabuto-wm record status` ya devuelve {"recording": false} cuando no
    hay record.json (recordStatusLocked en record.go), así que el reloj ya
    no necesita envolverlo en un shell ni comprobar la existencia del
    archivo antes de lanzar el proceso.
    """
    clock = CLOCK.read_text(encoding="utf-8")

    assert 'command: ["kabuto-wm", "record", "status"]' in clock
    assert '"sh", "-c"' not in clock.split("id: recordStatus", 1)[1].split(
        "id: recordPoll", 1
    )[0]
    # El sondeo de respaldo sigue acotado a grabación/modo captura.
    assert "id: recordPoll" in clock
    assert "running: root.captureMode || root.recording" in clock


def test_configs_links_to_the_single_bar_dock_panel() -> None:
    panel = (REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml").read_text(
        encoding="utf-8"
    )
    menu = SECOND_MENU.read_text(encoding="utf-8")

    assert "signal openBarDockRequested()" in panel
    assert "Abrir Barra y dock" in panel
    assert "onOpenBarDockRequested" in menu
    assert 'root.menuState.category = "barra-dock"' in menu
    # Las opciones de barra/dock ya no se duplican en Configs.
    assert "ShellLayout.setBarPosition(" not in panel
    assert "setDockAnchored(" not in panel
    assert "barPositionRows" not in panel
