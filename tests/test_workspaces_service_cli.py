"""Contrato: WorkspacesService habla con kabuto-wm, no con KWin."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "WorkspacesService.qml"


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    in_string: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if in_string is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == in_string:
                in_string = None
            continue
        if char in {'"', "'"}:
            in_string = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def test_workspaces_service_uses_cli() -> None:
    contents = SERVICE.read_text(encoding="utf-8")
    assert '"kabuto-wm"' in contents
    assert '"workspaces"' in contents
    assert '"watch-workspaces"' in contents


def test_workspaces_service_has_no_kwin_direct() -> None:
    contents = SERVICE.read_text(encoding="utf-8")
    assert "org.kde.KWin" not in contents
    assert "dbus-monitor" not in contents
    assert "VirtualDesktopManager" not in contents


def test_the_service_only_falls_back_to_the_cache_when_the_cli_failed() -> None:
    """El caché local es para cuando el CLI falla, no para pisar su estado.

    Sin esta puerta, una sesión de niri cuyo CLI responde vacío pintaba los
    seis escritorios que el daemon de KDE dejó hace días en el caché.

    La vía caliente es el watcher: el caché sólo despierta el CLI cuando
    el watcher no entregó o está caído (ver test_workspaces_event_flow.py).
    """
    contents = SERVICE.read_text(encoding="utf-8")

    assert "property bool queryOk: false" in contents
    assert "root.queryOk = true" in contents
    assert "(root.queryOk ? [] : stateAdapter.desktops)" in contents
    assert '(root.queryOk ? "" : stateAdapter.current)' in contents
    assert "property bool watcherDelivered: false" in contents
    assert "root.watcherDelivered = true" in contents
    assert "function cacheShouldRefresh(watcherRunning, watcherDelivered)" in contents
    assert "if (root.cacheShouldRefresh(watcher.running, root.watcherDelivered))" in contents


def test_workspaces_service_keeps_public_api() -> None:
    contents = SERVICE.read_text(encoding="utf-8")
    assert "readonly property var desks" in contents
    assert "readonly property string currentId" in contents
    assert "function occupiedIds(" in contents
    assert "function screenCurrentId(" in contents
    assert "function refresh(" in contents


def test_workspaces_service_exposes_desktops_for_screen() -> None:
    contents = SERVICE.read_text(encoding="utf-8")
    assert "function desksForScreen(" in contents
    assert "perOutputDesktops" in contents


def test_workspaces_watcher_restarts_with_backoff_after_exit() -> None:
    contents = SERVICE.read_text(encoding="utf-8")
    watcher = contents[contents.index("id: watcher\n"):]

    assert "id: watcherRestart" in contents
    assert "property int watcherRetryDelay: 1000" in contents
    assert "repeat: false" in contents
    assert "onExited:" in watcher
    assert "watcherRestart.restart()" in watcher
    assert "Math.min(root.watcherRetryDelay * 2, 30000)" in watcher
    assert "watcher.running = true" in contents


def test_workspaces_pager_uses_screen_desktops() -> None:
    pager = (REPOSITORY_ROOT / "modules" / "bar" / "Workspaces.qml").read_text(
        encoding="utf-8"
    )
    assert "service.desksForScreen(root.screenName)" in pager


def test_occupied_ids_never_leaks_another_screens_occupancy() -> None:
    """Un mapa per-output sin la salida consultada no cae al global."""
    source = SERVICE.read_text(encoding="utf-8")
    functions = "\n".join(
        _extract_function(source, name)
        for name in ("normalizeScreenName", "occupiedLookup", "occupiedIds")
    )

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    cases = {
        "missingScreen": {
            "queryOk": True,
            "queriedOccupiedPerOutput": {"eDP-1": ["1"], "HDMI-A-1": ["2"]},
            "queriedOccupied": ["1", "2"],
            "screenName": "DP-2",
        },
        "normalizedScreen": {
            "queryOk": True,
            "queriedOccupiedPerOutput": {"eDP-1": ["1"]},
            "queriedOccupied": ["1", "2"],
            "screenName": " edp-1 ",
        },
        "emptyMapUsesGlobal": {
            "queryOk": True,
            "queriedOccupiedPerOutput": {},
            "queriedOccupied": ["1", "2"],
            "screenName": "DP-2",
        },
        "noScreenNameUsesGlobal": {
            "queryOk": True,
            "queriedOccupiedPerOutput": {"eDP-1": ["1"]},
            "queriedOccupied": ["1", "2"],
            "screenName": "",
        },
        "missingScreenQueryOk": {
            "queryOk": True,
            "queriedOccupiedPerOutput": {"eDP-1": ["1"]},
            "queriedOccupied": [],
            "screenName": "DP-2",
        },
        "cacheMissingScreen": {
            "queryOk": False,
            "queriedOccupiedPerOutput": {},
            "queriedOccupied": [],
            "stateAdapter": {
                "occupied": ["1", "2"],
                "occupiedPerOutput": {"eDP-1": ["1"]},
            },
            "screenName": "DP-2",
        },
        "cacheEmptyMapUsesGlobal": {
            "queryOk": False,
            "queriedOccupiedPerOutput": {},
            "queriedOccupied": [],
            "stateAdapter": {
                "occupied": ["1"],
                "occupiedPerOutput": {},
            },
            "screenName": "DP-2",
        },
        "cacheNormalizedScreen": {
            "queryOk": False,
            "queriedOccupiedPerOutput": {},
            "queriedOccupied": [],
            "stateAdapter": {
                "occupied": [],
                "occupiedPerOutput": {"HDMI-A-1": ["2"]},
            },
            "screenName": " hdmi-a-1 ",
        },
    }
    script = f"""
const vm = require("node:vm");
const functions = {json.dumps(functions)};
const cases = {json.dumps(cases)};
const results = {{}};
for (const [name, state] of Object.entries(cases)) {{
    const ctx = {{
        root: {{ queryOk: state.queryOk === true }},
        stateAdapter: state.stateAdapter || {{
            occupied: [],
            occupiedPerOutput: {{}}
        }},
        queriedOccupiedPerOutput: state.queriedOccupiedPerOutput || {{}},
        queriedOccupied: state.queriedOccupied || []
    }};
    const code = functions
        + "\\nroot.normalizeScreenName = normalizeScreenName;"
        + "\\nroot.occupiedLookup = occupiedLookup;"
        + "\\nresult = occupiedIds(" + JSON.stringify(state.screenName) + ");";
    vm.runInNewContext(code, ctx);
    results[name] = ctx.result;
}}
process.stdout.write(JSON.stringify(results));
"""
    result = subprocess.run(
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    assert payload["missingScreen"] == []
    assert payload["normalizedScreen"] == ["1"]
    assert payload["emptyMapUsesGlobal"] == ["1", "2"]
    assert payload["noScreenNameUsesGlobal"] == ["1", "2"]
    assert payload["missingScreenQueryOk"] == []
    assert payload["cacheMissingScreen"] == []
    assert payload["cacheEmptyMapUsesGlobal"] == ["1"]
    assert payload["cacheNormalizedScreen"] == ["2"]
