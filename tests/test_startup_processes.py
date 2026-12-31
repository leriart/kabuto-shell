"""Coste de arranque: un ensure-many y coordinadores compartidos.

Fija los ahorros de la auditoría de arranque:

- shell.qml asegura los defaults de estado con un único
  `kabuto-state ensure-many` (manifiesto por stdin) y lanza el bootstrap de
  escritorios desacoplado, sin un Process extra al arranque.
- Los Clock comparten el sondeo de `kabuto-wm record status` mediante
  RecordCoordinator: un solo propietario consulta y difunde al resto, en vez
  de un proceso por monitor.
- Las bandejas comparten el `ensure` de tray.json mediante TrayEnsure: un
  solo Tray visible asegura el archivo y difunde la recarga al resto.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend, go_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SHELL = REPOSITORY_ROOT / "shell.qml"
CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"
TRAY = REPOSITORY_ROOT / "modules" / "bar" / "Tray.qml"
RECORD_COORDINATOR = REPOSITORY_ROOT / "modules" / "bar" / "RecordCoordinator.js"
TRAY_ENSURE = REPOSITORY_ROOT / "modules" / "bar" / "TrayEnsure.js"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _run_node_json(script: str) -> dict[str, object]:
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def _js_library(path: Path) -> str:
    source = contents(path)
    if source.startswith(".pragma library"):
        source = source.split("\n", 1)[1]
    return source


def test_shell_uses_one_startup_ensure_many_manifest() -> None:
    shell = contents(SHELL)

    assert '"kabuto-state", "ensure-many", "/dev/stdin"' in shell
    assert "stdinEnabled: true" in shell
    assert "startupEnsure.write(shellRoot.startupEnsureManifest);" in shell
    assert "startupEnsure.stdinEnabled = false;" in shell
    assert "JSON.stringify(shellRoot.startupDefaults)" in shell
    # El ensure suelto de sound.json ya no corre como proceso aparte.
    assert "id: soundPrefsInit" not in shell
    assert '"kabuto-state", "ensure"' not in shell

    manifest = shell[
        shell.index("readonly property var startupDefaults:"):
        shell.index("readonly property string startupEnsureManifest:")
    ]
    assert manifest.count('"path":') == 10
    for marker in (
        'ThemeStyle.configDir + "/sound.json"',
        '"enabled": true, "notificationVolume": 100',
        'ThemeStyle.configDir + "/meters.json"',
        '"hidden": []',
        'shellRoot.startupCacheDir + "/clipboard-history.json"',
        '"items": []',
        'ThemeStyle.configDir + "/clipboard.json"',
        'ThemeStyle.configDir + "/local-events.json"',
        '"events": []',
        'ThemeStyle.configDir + "/pomodoro.json"',
        '"workMinutes": 25, "breakMinutes": 5',
        '"remaining": 1500, "endsAt": 0',
        'ThemeStyle.configDir + "/style.json"',
        '"style": "material", "profile": "kabuto"',
        'ThemeStyle.configDir + "/bar.json"',
        "BarConfig.serialize(BarConfig.defaults())",
        'ThemeStyle.configDir + "/display.json"',
        '"barPrimary": true',
        '"savedBarWidth": 0.88',
        'ThemeStyle.configDir + "/wallpaper.json"',
        '"scheme": "scheme-tonal-spot"',
        '"perScreen": {}',
    ):
        assert marker in manifest, marker


def test_shell_keeps_startup_processes_bounded() -> None:
    shell = contents(SHELL)

    # ensure-many, load-history y load-quick: nada más con running: true.
    running = [line.strip() for line in shell.splitlines()
               if "running: true" in line]
    assert len(running) == 3
    bridge_line = next(
        line for line in shell.splitlines()
        if "kabuto-desktops-bootstrap.sh" in line
    )
    assert "Quickshell.execDetached(" in bridge_line
    assert 'Quickshell.env("XDG_BIN_HOME")' in bridge_line
    assert 'Quickshell.env("HOME") + "/.local/bin"' in bridge_line
    assert "id: desktopBridge" not in shell


def test_ensure_many_reads_the_manifest_from_stdin(tmp_path: Path) -> None:
    try:
        go_binary()
    except Exception:
        pytest.skip("Go no disponible para compilar kabuto-state")
    binary = build_backend("kabuto-state", tmp_path / "built")

    config = tmp_path / "xdg" / "kabuto"
    cache = tmp_path / "cache" / "kabuto"
    manifest = [
        {"path": str(config / "sound.json"),
         "default": {"enabled": True, "notificationVolume": 100}},
        {"path": str(config / "pomodoro.json"),
         "default": {"workMinutes": 25, "breakMinutes": 5,
                     "phase": "work", "running": False,
                     "remaining": 1500, "endsAt": 0}},
        {"path": str(cache / "clipboard-history.json"),
         "default": {"items": []}},
    ]
    existing = config / "sound.json"
    existing.parent.mkdir(parents=True)
    existing.write_text('{"enabled":false,"notificationVolume":20}',
                        encoding="utf-8")
    env = os.environ | {
        "HOME": str(tmp_path / "home"),
        "XDG_CONFIG_HOME": str(tmp_path / "xdg"),
        "XDG_CACHE_HOME": str(tmp_path / "cache"),
    }
    payload = json.dumps(manifest)

    first = subprocess.run(
        [str(binary), "ensure-many", "/dev/stdin"],
        input=payload,
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert first.returncode == 0, first.stderr
    results = json.loads(first.stdout)
    assert len(results) == len(manifest)
    created = {item["path"]: item["created"] for item in results}
    assert created[str(existing)] is False
    assert created[str(config / "pomodoro.json")] is True
    assert created[str(cache / "clipboard-history.json")] is True

    # Lo existente no se pisa y los defaults nuevos son JSON válido.
    assert json.loads(existing.read_text(encoding="utf-8")) == {
        "enabled": False, "notificationVolume": 20,
    }
    assert json.loads(
        (config / "pomodoro.json").read_text(encoding="utf-8")
    )["workMinutes"] == 25
    assert json.loads(
        (cache / "clipboard-history.json").read_text(encoding="utf-8")
    ) == {"items": []}

    second = subprocess.run(
        [str(binary), "ensure-many", "/dev/stdin"],
        input=payload,
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert second.returncode == 0, second.stderr
    assert all(item["created"] is False for item in json.loads(second.stdout))


def test_record_coordinator_elects_one_owner_and_broadcasts() -> None:
    source = _js_library(RECORD_COORDINATOR)
    script = source + """
(function () {
    function makeClock(name) {
        return {
            name: name,
            applied: [],
            refreshes: 0,
            applyRecordPayload: function (payload) {
                this.applied.push(payload);
            },
            refreshRecordStatus: function () {
                this.refreshes += 1;
            },
        };
    }
    var a = makeClock("a");
    var b = makeClock("b");
    var c = makeClock("c");
    var out = {};
    out.firstOwner = register(a);
    out.secondOwner = register(b);
    out.thirdOwner = register(c);
    out.ownerA = isOwner(a);
    var firstRequest = beginStatus(a);
    out.firstRequest = firstRequest;
    out.secondRequest = beginStatus(b);
    out.secondCanRequest = canRequestStatus(b);
    out.firstComplete = completeStatus(a, firstRequest, { recording: true });
    out.broadcastToB = b.applied.length;
    out.broadcastToC = c.applied.length;
    out.ownerNotSelfApplied = a.applied.length;
    beginCommand(b);
    out.blockedByCommand = beginStatus(a);
    completeCommand(b, { recording: true, paused: true });
    out.commandBroadcastToA = a.applied.length;
    out.commandBroadcastToC = c.applied.length;
    var afterCommand = beginStatus(a);
    out.requestAfterCommand = afterCommand;
    releaseStatus(a, afterCommand);
    unregister(a);
    out.promotedOwnerB = isOwner(b);
    out.newOwnerRefreshed = b.refreshes;
    out.promotedCanQuery = canRequestStatus(b);
    reset();
    process.stdout.write(JSON.stringify(out));
})();
"""
    payload = _run_node_json(script)
    assert payload["firstOwner"] is True
    assert payload["secondOwner"] is False
    assert payload["thirdOwner"] is False
    assert payload["ownerA"] is True
    assert payload["firstRequest"] == 0
    assert payload["secondRequest"] == -1
    assert payload["secondCanRequest"] is False
    assert payload["firstComplete"] is True
    assert payload["broadcastToB"] == 1
    assert payload["broadcastToC"] == 1
    assert payload["ownerNotSelfApplied"] == 0
    assert payload["blockedByCommand"] == -1
    assert payload["commandBroadcastToA"] == 1
    assert payload["commandBroadcastToC"] == 2
    assert payload["requestAfterCommand"] == 1
    assert payload["promotedOwnerB"] is True
    assert payload["newOwnerRefreshed"] == 1
    assert payload["promotedCanQuery"] is True


def test_clock_shares_record_status_instead_of_one_process_per_monitor() -> None:
    clock = contents(CLOCK)

    assert 'import "RecordCoordinator.js" as RecordCoordinator' in clock
    completed = clock[
        clock.index("Component.onCompleted: {"):
        clock.index("Component.onDestruction:")
    ]
    assert "RecordCoordinator.register(root);" in completed
    assert "root.recordStateFileLoaded" in completed
    assert "root.refreshRecordStatus();" in completed
    assert "root.recordStateFileLoaded = true;" in clock
    assert "RecordCoordinator.unregister(root);" in clock
    assert "RecordCoordinator.canRequestStatus(root)" in clock
    assert "RecordCoordinator.beginStatus(root)" in clock
    assert "RecordCoordinator.completeStatus(" in clock
    assert "RecordCoordinator.beginCommand(root);" in clock
    assert "RecordCoordinator.completeCommand(root, payload);" in clock
    assert "RecordCoordinator.endCommand(root)" in clock
    # Un solo Process/FileView por instancia y ninguno arranca en reposo.
    assert clock.count("id: recordStatus") == 1
    assert clock.count("id: recordStateFile") == 1
    assert "running: true" not in clock
    # El estado local sigue alimentando la misma UI y el sondeo acotado.
    assert "running: root.captureMode || root.recording" in clock


def test_tray_ensure_is_shared_across_monitors() -> None:
    source = _js_library(TRAY_ENSURE)
    script = source + """
(function () {
    function makeTray(name) {
        return {
            name: name,
            reloads: 0,
            ensureCalls: 0,
            reloadConfig: function () { this.reloads += 1; },
            ensureNow: function () { this.ensureCalls += 1; },
        };
    }
    var a = makeTray("a");
    var b = makeTray("b");
    var out = {};
    out.firstOwner = register(a);
    out.secondOwner = register(b);
    markDone();
    reloadAll();
    out.reloadsA = a.reloads;
    out.reloadsB = b.reloads;
    unregister(a);
    out.afterDonePromotion = b.ensureCalls;
    reset();
    var c = makeTray("c");
    var d = makeTray("d");
    out.firstAgain = register(c);
    out.secondAgain = register(d);
    unregister(c);
    out.ensureOnFailover = d.ensureCalls;
    process.stdout.write(JSON.stringify(out));
})();
"""
    payload = _run_node_json(script)
    assert payload["firstOwner"] is True
    assert payload["secondOwner"] is False
    assert payload["reloadsA"] == 1
    assert payload["reloadsB"] == 1
    assert payload["afterDonePromotion"] == 0
    assert payload["firstAgain"] is True
    assert payload["secondAgain"] is False
    assert payload["ensureOnFailover"] == 1

    tray = contents(TRAY)
    assert 'import "TrayEnsure.js" as TrayEnsure' in tray
    assert "running: root.shown && root.ensureOwner" in tray
    # Contrato de pereza de la bandeja oculta (prefijo de la condición).
    assert "id: ensureFile\n        running: root.shown" in tray
    assert '{"collapsed":false}' in tray
    assert "TrayEnsure.register(root)" in tray
    assert "TrayEnsure.unregister(root)" in tray
    assert "TrayEnsure.reloadAll();" in tray
    assert tray.count('"kabuto-state", "ensure"') == 1
