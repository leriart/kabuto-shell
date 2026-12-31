"""Sincronización del pager de escritorios con KWin y cambios por pantalla."""

from __future__ import annotations

import json
import os
import shutil
import stat
import subprocess
from pathlib import Path

from tests.support.backend import backend_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "WorkspacesService.qml"
PAGER = REPOSITORY_ROOT / "modules" / "bar" / "Workspaces.qml"
WORKSPACE_JS = REPOSITORY_ROOT / "modules" / "bar" / "KWinWorkspaceAction.js"
MAIN_GO = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "main.go"
WINDOWS_GO = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "windows.go"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        import pytest

        pytest.skip("node no disponible")
    return node


def test_service_reloads_the_cli_when_the_bridge_cache_changes() -> None:
    service = contents(SERVICE)
    pager = contents(PAGER)

    # El caché del puente ya no es la vía caliente: el watcher emite desde
    # el mismo caché sin forkear busctl. El FileView queda como fallback
    # frío y sólo relee el CLI si el watcher no entregó o está caído;
    # así pulsar un escritorio no lanza un proceso por cada aviso.
    assert "onFileChanged: {" in service
    assert "cacheRefresh.restart();" in service
    assert "id: cacheRefresh" in service
    assert "onTriggered: root.refresh()" in service
    assert "function cacheShouldRefresh(watcherRunning, watcherDelivered)" in service
    assert "if (root.cacheShouldRefresh(watcher.running, root.watcherDelivered))" in service
    assert "watchChanges: !root.watcherAlive" in service
    assert "running: !root.watcherAlive" in service

    # El foco usa el current recién leído de KWin antes que un perOutput viejo.
    block = service[
        service.index("function screenCurrentId("):
        service.index("function noteOptimisticTarget(")
    ]
    assert "const focused = queriedFocusedScreen" in block
    assert "focused === screenName" in block
    assert "if (root.currentId.length > 0" in block
    assert "return root.currentId;" in block

    # El clic y el gesto resaltan el destino al instante y pasan la pantalla.
    assert "function noteOptimisticTarget(screenName, targetIndex)" in service
    assert "root.queriedCurrentId = String(chosen.id);" in service
    assert "next[screenName] = String(chosen.id);" in service
    assert "root.noteOptimisticTarget(screenName, wanted);" in service
    assert '"kabuto-wm", "workspace-switch"' in service

    # F1: el watcher repite el mismo estado en cada evento; applyState no
    # debe reasignar contenido idéntico (disparaba bindings del pager).
    assert "function sameValue(a, b)" in service
    apply_state = service[
        service.index("function applyState("):
        service.index("Process {", service.index("function applyState("))
    ]
    assert "!root.sameValue(root.queriedDesks, doc.desktops)" in apply_state
    assert "!root.sameValue(root.queriedOccupied, doc.occupied)" in apply_state
    assert "!root.sameValue(root.queriedPerOutput, doc.perOutput)" in apply_state
    assert "doc.current !== root.queriedCurrentId" in apply_state
    assert "doc.focusedScreen !== root.queriedFocusedScreen" in apply_state
    assert "command.push(String(screenName));" in service

    assert 'root.service.noteOptimisticTarget(root.screenName, target);' in pager
    assert "String(target)" in pager
    assert "command.push(root.screenName);" in pager
    assert "http" not in pager


def test_backend_and_kwin_script_switch_the_requested_output() -> None:
    main_go = contents(MAIN_GO)
    windows_go = contents(WINDOWS_GO)
    script = contents(WORKSPACE_JS)

    assert "workspace-switch <indice-1-based> [salida]" in main_go
    assert "return workspaceSwitch(index, output)" in main_go
    assert "func workspaceSwitch(index int, output string) int" in windows_go
    assert "KWinWorkspaceAction.js" in windows_go
    assert '"__INDEX__":  strconv.Itoa(index)' in windows_go
    assert '"__OUTPUT__": output' in windows_go
    assert "org.kde.KWin.setCurrentDesktop" in windows_go
    assert "function outputByName(name)" in script
    assert "workspace.setCurrentDesktopForScreen(desktop, output)" in script
    assert "workspace.currentDesktop = desktop" in script
    assert "KABUTO_WORKSPACE_SWITCH" in script


def test_kwin_workspace_script_switches_per_output_and_falls_back() -> None:
    node = _node()
    harness = f"""
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync({json.dumps(str(WORKSPACE_JS))}, "utf8");
function run(index, output, withPerScreen) {{
    const calls = [];
    const dp2 = {{ name: "DP-2" }};
    const edp1 = {{ name: "eDP-1" }};
    const desktops = [{{ id: "d1" }}, {{ id: "d2" }}, {{ id: "d3" }}];
    const workspace = {{
        desktops,
        screens: [dp2, edp1],
        activeScreen: dp2,
        currentDesktop: desktops[0]
    }};
    if (withPerScreen) {{
        workspace.setCurrentDesktopForScreen = function(desk, out) {{
            calls.push(["screen", desk && desk.id, out && out.name]);
            workspace.currentDesktop = desk;
        }};
    }}
    const code = source
        .replaceAll("__INDEX__", String(index))
        .replaceAll("__OUTPUT__", String(output || ""));
    vm.runInNewContext(code, {{
        workspace,
        console: {{ info: (line) => calls.push(["log", line]) }}
    }});
    return {{
        calls,
        current: workspace.currentDesktop && workspace.currentDesktop.id
    }};
}}
process.stdout.write(JSON.stringify({{
    perScreen: run(2, "eDP-1", true),
    missing: run(2, "HDMI-A-1", true),
    global: run(3, "", false),
    invalid: run(9, "DP-2", true)
}}));
"""
    result = subprocess.run(
        [node, "-e", harness],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    per_screen = payload["perScreen"]
    assert per_screen["current"] == "d2"
    assert ["screen", "d2", "eDP-1"] in per_screen["calls"]
    assert ["log", 'KABUTO_WORKSPACE_SWITCH:{"index":2,"output":"eDP-1","result":"per-screen"}'] in per_screen["calls"]

    # La salida no existe en screens: cae al escritorio global.
    missing = payload["missing"]
    assert missing["current"] == "d2"
    assert ["log", 'KABUTO_WORKSPACE_SWITCH:{"index":2,"output":"HDMI-A-1","result":"global"}'] in missing["calls"]

    global_switch = payload["global"]
    assert global_switch["current"] == "d3"
    assert ["log", 'KABUTO_WORKSPACE_SWITCH:{"index":3,"output":"","result":"global"}'] in global_switch["calls"]

    invalid = payload["invalid"]
    assert invalid["current"] == "d1"
    assert ["log", 'KABUTO_WORKSPACE_SWITCH:{"index":9,"output":"DP-2","result":"none"}'] in invalid["calls"]


def test_workspace_switch_cli_loads_the_screen_script(tmp_path: Path) -> None:
    fake_bin = tmp_path / "bin"
    fake_bin.mkdir()
    gdbus = fake_bin / "gdbus"
    gdbus.write_text(
        "#!/bin/sh\n"
        'printf "%s\\n" "$*" >> "$FAKE_GDBUS_LOG"\n'
        'for arg in "$@"; do\n'
        '  case "$arg" in *.js) cp "$arg" "$FAKE_SCRIPT_OUT" 2>/dev/null || true ;; esac\n'
        "done\n"
        "exit 0\n",
        encoding="utf-8",
    )
    gdbus.chmod(gdbus.stat().st_mode | stat.S_IXUSR)
    log = tmp_path / "gdbus.log"
    script_out = tmp_path / "loaded.js"
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    env = os.environ.copy()
    env.update(
        {
            "HOME": str(tmp_path / "home"),
            "XDG_CONFIG_HOME": str(tmp_path / "config"),
            "XDG_RUNTIME_DIR": str(runtime),
            "KABUTO_REPO": str(REPOSITORY_ROOT),
            "FAKE_GDBUS_LOG": str(log),
            "FAKE_SCRIPT_OUT": str(script_out),
            "PATH": f"{fake_bin}:/usr/bin:/bin",
        }
    )
    result = subprocess.run(
        [str(backend_binary("kabuto-wm")), "workspace-switch", "3", "DP-2"],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "unloadScript" in calls
    assert "kabuto-workspace-switch" in calls
    loaded = script_out.read_text(encoding="utf-8")
    assert "var targetIndex = 3;" in loaded
    assert 'var outputName = "DP-2";' in loaded

    result = subprocess.run(
        [str(backend_binary("kabuto-wm")), "workspace-switch", "1", "salida mala"],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 2
