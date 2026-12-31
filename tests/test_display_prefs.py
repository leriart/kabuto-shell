import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LAYOUT = REPOSITORY_ROOT / "theme" / "ShellLayout.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"
TOGGLE = REPOSITORY_ROOT / "modules" / "secondmenu" / "ToggleRow.qml"


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función sin cerrar en ShellLayout.qml: {name}")


def test_the_options_live_in_display_json() -> None:
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "display.json" in contents
    assert "property bool barOnSecondary: true" in contents
    assert "property bool dockOnSecondary: true" in contents


def test_the_primary_screen_comes_from_kabuto_wm() -> None:
    """El principal lo resuelve kabuto-wm (kscreen vive dentro del CLI)."""
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "kscreen-doctor" not in contents
    assert '"kabuto-wm"' in contents
    assert '"primary-output"' in contents
    assert "root.primaryName" in contents


def test_screens_are_filtered_by_the_options() -> None:
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "function screensFor(onPrimary, onSecondary)" in contents
    assert "function barShownFor(screen)" in contents
    assert "return root.barOnSecondary" in contents
    assert "root.screensFor(root.dockOnPrimary, root.dockOnSecondary)" in contents


def test_the_bar_never_disappears_completely() -> None:
    """Sin barra no hay acceso al panel: siempre queda en una pantalla."""
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "readonly property bool barPrimaryCanTurnOff" in contents
    assert "if (!value && !root.barPrimaryCanTurnOff)" in contents
    assert "return !root.hasSecondaryScreen || !root.barOnSecondary" in contents


def test_the_shell_uses_the_filtered_screen_lists() -> None:
    contents = SHELL.read_text(encoding="utf-8")

    assert "model: Quickshell.screens" in contents
    assert "shown: ShellLayout.barShownFor(modelData)" in contents
    assert "model: ShellLayout.dockScreens" in contents


def test_the_primary_probe_can_be_refreshed_after_an_apply() -> None:
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "function refreshPrimary()" in contents
    assert "probe.running = true" in contents


def test_the_panel_offers_the_four_switches() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "Barra en el monitor principal" in contents
    assert "Barra en monitores secundarios" in contents
    assert "Dock en el monitor principal" in contents
    assert "Dock en monitores secundarios" in contents
    assert "ShellLayout.setBarOnPrimary" in contents
    assert "ShellLayout.setBarOnSecondary" in contents
    assert "ShellLayout.setDockOnPrimary" in contents
    assert "ShellLayout.setDockOnSecondary" in contents


def test_the_switch_row_reacts_to_the_value() -> None:
    contents = TOGGLE.read_text(encoding="utf-8")

    assert "property bool value: false" in contents
    assert "signal toggled()" in contents
    assert "onClicked: root.toggled()" in contents
    assert "property bool available: true" in contents
    assert "enabled: root.available" in contents


def test_layout_writes_are_queued_and_marea_switch_saves_once() -> None:
    contents = LAYOUT.read_text(encoding="utf-8")
    for marker in (
        "property bool savePending: false",
        "function flushSave()",
        "if (writer.running)",
        "root.savePending = true",
        "saveTimer.restart()",
        "id: saveTimer",
        "onTriggered: root.flushSave()",
        "if (root.savePending)",
        "root.flushSave()",
    ):
        assert marker in contents, marker

    switch = _extract_function(contents, "applyMareaSwitch")
    assert "root.syncing = true;" in switch
    assert "root.barWidth = root.savedBarWidth;" in switch
    assert switch.index("root.barWidth = root.savedBarWidth;") < switch.index(
        "root.syncing = false;")
    assert switch.count("root.save()") == 1
    assert switch.index("root.syncing = false;") < switch.index("root.save()")

    dock_position = _extract_function(contents, "setDockPosition")
    assert 'if (root.mareaActive && value === "top")' in dock_position
    assert 'if (root.mareaOn && value === "top")' in dock_position


def test_layout_queue_and_marea_transition_runtime(tmp_path: Path) -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    source = LAYOUT.read_text(encoding="utf-8")
    names = ("save", "flushSave", "applyMareaSwitch", "setDockPosition")
    functions = "\n".join(_extract_function(source, name) for name in names)
    assignments = "\n".join(f"root.{name} = {name};" for name in names)
    script = r"""
"use strict";
const root = {
    loaded: true, syncing: false, savePending: false,
    barOnPrimary: true, barOnSecondary: true,
    dockOnPrimary: true, dockOnSecondary: true,
    barPosition: "top", dockPosition: "bottom",
    barAnchored: true, clock24h: false, appMenuHover: false,
    hotCorner: false, mareaActive: false, savedBarPosition: "top",
    savedDockPosition: "bottom", savedBarWidth: 0.88, barWidth: 0.88,
    mareaSwitching: false, pendingMareaActive: false, mareaOn: false,
    configPath: "/tmp/display.json"
};
const writer = { running: false, command: [] };
const saveTimer = { restarts: 0, restart() { this.restarts += 1; } };
__FUNCTIONS__
__ASSIGNMENTS__
const out = {};
root.save();
root.save();
out.coalesced = {
    timerRestarts: saveTimer.restarts,
    writerRunning: writer.running
};
root.flushSave();
out.firstWrite = {
    running: writer.running,
    payload: JSON.parse(writer.command[3])
};
root.dockPosition = "left";
root.barWidth = 0.7;
root.flushSave();
out.queued = {
    savePending: root.savePending,
    payloadStillFirst: JSON.parse(writer.command[3]).dockPosition
};
writer.running = false;
if (root.savePending)
    root.flushSave();
out.secondWrite = {
    running: writer.running,
    savePending: root.savePending,
    payload: JSON.parse(writer.command[3])
};

let saves = 0;
root.save = function() { saves += 1; };
root.barPosition = "bottom";
root.dockPosition = "left";
root.barWidth = 0.72;
root.pendingMareaActive = true;
root.mareaSwitching = true;
root.mareaActive = false;
root.syncing = false;
root.applyMareaSwitch();
out.enter = {
    saves, syncing: root.syncing, mareaActive: root.mareaActive,
    mareaSwitching: root.mareaSwitching,
    savedBarPosition: root.savedBarPosition,
    savedDockPosition: root.savedDockPosition,
    savedBarWidth: root.savedBarWidth
};
root.barPosition = "right";
root.barWidth = 0.9;
root.pendingMareaActive = false;
root.mareaSwitching = true;
root.syncing = false;
root.applyMareaSwitch();
out.exit = {
    saves, syncing: root.syncing, mareaActive: root.mareaActive,
    mareaSwitching: root.mareaSwitching,
    barPosition: root.barPosition, dockPosition: root.dockPosition,
    barWidth: root.barWidth
};

root.dockPosition = "left";
root.mareaActive = false;
root.mareaOn = true;
root.mareaSwitching = true;
root.pendingMareaActive = true;
root.setDockPosition("top");
out.rejectPending = root.dockPosition === "left";
root.mareaSwitching = false;
root.mareaActive = true;
root.mareaOn = true;
root.pendingMareaActive = true;
root.setDockPosition("top");
out.rejectActive = root.dockPosition === "left";
root.mareaActive = false;
root.mareaOn = false;
root.setDockPosition("top");
out.acceptIdle = root.dockPosition === "top";
process.stdout.write(JSON.stringify(out));
""".replace("__FUNCTIONS__", functions).replace("__ASSIGNMENTS__", assignments)
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["coalesced"] == {"timerRestarts": 2, "writerRunning": False}
    assert data["firstWrite"]["running"] is True
    assert data["firstWrite"]["payload"]["dockPosition"] == "bottom"
    assert data["queued"] == {"savePending": True, "payloadStillFirst": "bottom"}
    assert data["secondWrite"]["running"] is True
    assert data["secondWrite"]["savePending"] is False
    assert data["secondWrite"]["payload"]["dockPosition"] == "left"
    assert data["secondWrite"]["payload"]["barWidth"] == 0.7
    assert data["enter"] == {
        "saves": 1, "syncing": False, "mareaActive": True,
        "mareaSwitching": False, "savedBarPosition": "bottom",
        "savedDockPosition": "left", "savedBarWidth": 0.72,
    }
    assert data["exit"] == {
        "saves": 2, "syncing": False, "mareaActive": False,
        "mareaSwitching": False, "barPosition": "bottom",
        "dockPosition": "left", "barWidth": 0.72,
    }
    assert data["rejectPending"] is True
    assert data["rejectActive"] is True
    assert data["acceptIdle"] is True


def test_marea_transition_cancelled_does_not_restore_stale_snapshot() -> None:
    """Un doble toque dentro de los 240 ms no debe pisar la posición actual."""
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    source = LAYOUT.read_text(encoding="utf-8")
    names = ("save", "flushSave", "applyMareaSwitch")
    functions = "\n".join(_extract_function(source, name) for name in names)
    assignments = "\n".join(f"root.{name} = {name};" for name in names)
    script = r"""
"use strict";
const root = {
    loaded: true, syncing: false, savePending: false,
    barOnPrimary: true, barOnSecondary: true,
    dockOnPrimary: true, dockOnSecondary: true,
    barPosition: "bottom", dockPosition: "left",
    barAnchored: true, clock24h: false, appMenuHover: false,
    hotCorner: false, mareaActive: false, savedBarPosition: "top",
    savedDockPosition: "bottom", savedBarWidth: 0.88, barWidth: 0.7,
    mareaSwitching: true, pendingMareaActive: false, mareaOn: false,
    configPath: "/tmp/display.json", saves: 0
};
const writer = { running: false, command: [] };
const saveTimer = { restart() {} };
__FUNCTIONS__
__ASSIGNMENTS__
root.save = function() { this.saves += 1; };
const out = {};
// Entrada y cancelación antes de aplicar: conserva las posiciones actuales.
root.applyMareaSwitch();
out.cancelEnter = {
    saves: root.saves, switching: root.mareaSwitching,
    active: root.mareaActive, barPosition: root.barPosition,
    dockPosition: root.dockPosition, barWidth: root.barWidth,
    savedBarPosition: root.savedBarPosition,
    savedDockPosition: root.savedDockPosition,
    savedBarWidth: root.savedBarWidth
};
// Salida y cancelación antes de aplicar: sigue activo sin restaurar nada.
root.mareaActive = true;
root.mareaSwitching = true;
root.pendingMareaActive = true;
root.barPosition = "top";
root.dockPosition = "left";
root.barWidth = 0.9;
root.saves = 0;
root.applyMareaSwitch();
out.cancelExit = {
    saves: root.saves, switching: root.mareaSwitching,
    active: root.mareaActive, barPosition: root.barPosition,
    barWidth: root.barWidth, savedBarWidth: root.savedBarWidth
};
process.stdout.write(JSON.stringify(out));
""".replace("__FUNCTIONS__", functions).replace("__ASSIGNMENTS__", assignments)
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["cancelEnter"] == {
        "saves": 0, "switching": False, "active": False,
        "barPosition": "bottom", "dockPosition": "left", "barWidth": 0.7,
        "savedBarPosition": "top", "savedDockPosition": "bottom",
        "savedBarWidth": 0.88,
    }
    assert data["cancelExit"] == {
        "saves": 0, "switching": False, "active": True,
        "barPosition": "top", "barWidth": 0.9, "savedBarWidth": 0.88,
    }
