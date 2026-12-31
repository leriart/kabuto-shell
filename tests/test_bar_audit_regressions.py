"""Regresiones de la auditoría de widgets y lógica de la barra.

Cubren estados que se pisaban (lecturas de procesos en vuelo, cola de
notificaciones con expireTimeout 0, guardado de la bandeja), tamaños
implícitos en la barra vertical, tooltip de ahorro en SteamOS, rueda lateral
del volumen, sombra de menús de bandeja, normalización multi-pantalla de
escritorios, proximidad con inset de forma y cambio de escritorio al enfocar
una ventana.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR_DIR = REPOSITORY_ROOT / "modules" / "bar"


def contents(name: str) -> str:
    return (BAR_DIR / name).read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    in_string: str | None = None
    char = ""
    escaped = False
    for index in range(opening, len(source)):
        current = source[index]
        if in_string is not None:
            if escaped:
                escaped = False
            elif current == "\\":
                escaped = True
            elif current == in_string:
                in_string = None
            continue
        if current in ('"', "'"):
            in_string = current
            char = current
            continue
        if current == "{":
            depth += 1
        elif current == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def test_active_window_fallback_polls_until_watcher_is_ready() -> None:
    service = contents("ActiveWindowService.qml")
    block = service[service.index("Respaldo inicial:"):service.index("Component.onCompleted:")]
    assert "interval: 3000" in block
    assert "repeat: true" in block
    assert "running: !root.watcherReady" in block
    # Una consulta de respaldo que llega tarde no pisa al watcher.
    fetch = service[service.index("id: fetch"):service.index("Timer {")]
    assert "if (root.watcherReady)" in fetch


def test_power_profile_ignores_stale_query_and_labels_low_power() -> None:
    profile = contents("PowerProfile.qml")
    query = profile[profile.index("id: query"):profile.index("Timer {")]
    assert "if (setter.running" in query
    assert "root.queryGeneration !== root.profileGeneration" in query
    assert "root.profileGeneration += 1;" in profile
    assert 'root.displayProfile === "low-power"' in profile
    assert '"Energía: Ahorro"' in profile


def test_volume_chip_ignores_horizontal_wheel() -> None:
    volume = contents("VolumeChip.qml")
    wheel = volume[volume.index("onWheel: function (wheel)"):]
    wheel = wheel[: wheel.index("}\n    }") + len("}\n    }")]
    assert "if (wheel.angleDelta.y === 0)" in wheel
    guard = wheel.index("if (wheel.angleDelta.y === 0)")
    step = wheel.index("const step =")
    assert guard < step


def test_notification_queue_restarts_zero_timeout_rotation_on_new_notice() -> None:
    chip = contents("NotificationChip.qml")
    block = chip[chip.index("onQueueCountChanged: {"):chip.index("HoverHandler {")]
    assert "const wasEmpty = root.previousQueueCount === 0;" in block
    assert "const previous = root.previousQueueCount;" in block
    assert "if (wasEmpty && root.queueCount === 1)" in block
    assert "Number(root.notification.expireTimeout) === 0" in block
    assert "!expireTimer.running" in block
    assert "root.restartExpireTimer();" in block


def test_update_chip_declares_implicit_size_for_vertical_layout() -> None:
    chip = contents("UpdateChip.qml")
    assert "width: shown ? (root.vertical ? Theme.barHeight : 26) : 0" in chip
    assert "implicitWidth: shown ? (root.vertical ? Theme.barHeight : 26) : 0" in chip
    assert "implicitHeight: Theme.barHeight" in chip
    # El carril vertical usa ColumnLayout: el chip debe medir por implícito.
    bar = contents("Bar.qml")
    vertical = bar[bar.index("id: verticalCenter"):bar.index("id: verticalStatusIcons")]
    assert "UpdateChip {" in vertical
    assert "Layout.fillWidth: false" in vertical


def test_vertical_status_loaders_hide_when_their_widget_hides() -> None:
    bar = contents("Bar.qml")
    block = bar[
        bar.index("model: BarLayout.statusModules"):
        bar.index("// En vertical «Listo»")
    ]
    assert "visible: item ? item.visible !== false : false" in block
    # La proximidad de la barra también conoce su inset de forma.
    assert "edgeInset: bar.shapeEdgeInset" in bar


def test_tray_save_is_serialized_and_skips_stale_reloads() -> None:
    tray = contents("Tray.qml")
    assert "property bool savePending: false" in tray
    assert "function flushSave()" in tray
    assert "if (writer.running) {" in tray
    assert "root.savePending = true;" in tray
    assert "if (root.savePending) {" in tray
    assert "root.flushSave();" in tray
    loaded = tray[tray.index("function onLoaded()"):tray.index("// Cápsula común")]
    assert "if (writer.running || root.savePending)" in loaded
    assert "menusAbove: root.menusAbove" in tray


def test_tray_menu_shadow_flips_with_menus_above() -> None:
    menu = contents("TrayMenu.qml")
    assert "shadowVerticalOffset: root.vertical\n                        ? 0 : (root.menusAbove ? -3 : 3)" in menu


def test_workspaces_service_normalizes_screens_and_keeps_optimistic_scope() -> None:
    service = contents("WorkspacesService.qml")
    functions = "\n".join(
        _extract_function(service, name)
        for name in (
            "normalizeScreenName",
            "occupiedLookup",
            "desksForScreen",
            "screenCurrentId",
            "screenFocused",
            "noteOptimisticTarget",
        )
    )
    script = f"""
const vm = require("node:vm");
const functions = {json.dumps(functions)};
const allDesks = [
    {{ pos: 0, id: "d1", name: "Uno" }},
    {{ pos: 1, id: "d2", name: "Dos" }},
    {{ pos: 2, id: "d3", name: "Tres" }},
];
const shortDesks = allDesks.slice(0, 2);
const stateAdapter = {{
    occupied: [], occupiedPerOutput: {{}}, perOutput: {{}},
    perOutputDesktops: {{}}, focusedScreen: "",
    desktops: allDesks, current: "d1",
}};
const root = {{
    queryOk: true,
    queriedCurrentId: "d1",
    queriedOccupied: [],
    queriedOccupiedPerOutput: {{}},
    queriedPerOutput: {{ "eDP-1": "d1", "DP-2": "d1" }},
    queriedPerOutputDesktops: {{ "eDP-1": shortDesks, "DP-2": allDesks }},
    queriedFocusedScreen: "DP-2",
    get desks() {{ return allDesks; }},
    get currentId() {{ return this.queriedCurrentId; }},
}};
const ctx = {{ root, stateAdapter, console }};
for (const name of [
    "queriedCurrentId", "queriedOccupied", "queriedOccupiedPerOutput",
    "queriedPerOutput", "queriedPerOutputDesktops", "queriedFocusedScreen",
]) {{
    Object.defineProperty(ctx, name, {{
        get() {{ return root[name]; }},
        set(value) {{ root[name] = value; }},
    }});
}}
const code = functions + `
root.normalizeScreenName = normalizeScreenName;
root.occupiedLookup = occupiedLookup;
root.desksForScreen = desksForScreen;
root.screenCurrentId = screenCurrentId;
root.screenFocused = screenFocused;
root.noteOptimisticTarget = noteOptimisticTarget;
`;
vm.runInNewContext(code, ctx);
const before = {{
    normalizedDesks: root.desksForScreen(" edp-1 ").length,
    normalizedCurrent: root.screenCurrentId(" eDP-1 "),
    focusedOther: root.screenFocused("edp-1"),
    focusedSecondary: root.screenFocused(" dp-2 "),
}};
// Cambiar el escritorio en una pantalla secundaria no pisa el actual global.
root.noteOptimisticTarget("eDP-1", 2);
const after = {{
    globalCurrent: root.queriedCurrentId,
    perOutput: root.queriedPerOutput,
    secondaryCurrent: root.screenCurrentId("eDP-1"),
}};
process.stdout.write(JSON.stringify({{ before, after }}));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["before"] == {
        "normalizedDesks": 2,
        "normalizedCurrent": "d1",
        "focusedOther": False,
        "focusedSecondary": True,
    }
    assert payload["after"]["globalCurrent"] == "d1"
    assert payload["after"]["perOutput"]["eDP-1"] == "d2"
    assert payload["after"]["secondaryCurrent"] == "d2"


def test_bar_smart_hide_body_rect_accounts_for_shape_inset() -> None:
    mod = REPOSITORY_ROOT / "modules" / "bar" / "BarSmartHide.js"
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext(fs.readFileSync({json.dumps(str(mod))}, "utf8"), ctx);
const metrics = {{
    position: "top", screenWidth: 1920, screenHeight: 1080,
    barThickness: 40, barWidthFrac: 0.8, edgeInset: 4,
}};
process.stdout.write(JSON.stringify({{
    top: ctx.bodyRect(metrics),
    bottom: ctx.bodyRect(Object.assign({{}}, metrics, {{ position: "bottom" }})),
    left: ctx.bodyRect(Object.assign({{}}, metrics, {{ position: "left" }})),
    right: ctx.bodyRect(Object.assign({{}}, metrics, {{ position: "right" }})),
}}));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["top"] == {"x": 192, "y": 4, "width": 1536, "height": 40}
    assert payload["bottom"] == {"x": 192, "y": 1036, "width": 1536, "height": 40}
    assert payload["left"] == {"x": 4, "y": 0, "width": 40, "height": 1080}
    assert payload["right"] == {"x": 1876, "y": 0, "width": 40, "height": 1080}


def test_focus_window_action_switches_desktop_with_property_api() -> None:
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync({json.dumps(str(BAR_DIR / "KWinFocusWindowAction.js"))}, "utf8");
function run(workspace, target) {{
    const logs = [];
    const calls = [];
    workspace.windowList = () => [target];
    workspace.raiseWindow = () => calls.push("raise");
    const ctx = {{
        workspace,
        console: {{ info: (line) => logs.push(String(line)) }},
    }};
    vm.runInNewContext(source.replaceAll("__WINDOW_ID__", "w1"), ctx);
    return {{
        current: workspace.currentDesktop && workspace.currentDesktop.id,
        active: workspace.activeWindow === target,
        calls: calls,
        result: JSON.parse(logs[logs.length - 1].slice(logs[logs.length - 1].indexOf(":") + 1)).result,
    }};
}}
const target1 = {{
    internalId: "w1", deleted: false, minimized: true,
    desktops: [{{ id: "d2" }}],
    activate: function() {{ this.activated = true; }},
}};
const ws1 = {{
    currentDesktop: {{ id: "d1" }},
    activeWindow: null,
}};
const propertyOnly = run(ws1, target1);
propertyOnly.minimized = target1.minimized;

const target2 = {{
    internalId: "w1", deleted: false,
    desktops: [{{ id: "d2" }}],
    output: {{ name: "DP-2" }},
    activate: function() {{ this.activated = true; }},
}};
const calls2 = [];
const ws2 = {{
    currentDesktop: {{ id: "d1" }},
    activeWindow: null,
    currentDesktopForScreen: () => ({{ id: "d1" }}),
    setCurrentDesktopForScreen: (desk, out) => calls2.push([desk.id, out.name]),
}};
const perScreen = run(ws2, target2);
perScreen.calls = calls2;
process.stdout.write(JSON.stringify({{ propertyOnly, perScreen }}));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["propertyOnly"]["result"] == "focused"
    assert payload["propertyOnly"]["current"] == "d2"
    assert payload["propertyOnly"]["active"] is True
    assert payload["propertyOnly"]["minimized"] is False
    assert payload["perScreen"]["result"] == "focused"
    assert payload["perScreen"]["calls"] == [["d2", "DP-2"]]


def test_clock_record_status_does_not_overtake_a_command_in_flight() -> None:
    clock = contents("Clock.qml")
    refresh = clock[
        clock.index("function refreshRecordStatus()"):
        clock.index("function applyRecordPayload")
    ]
    assert "!recordStatus.running && !recordProcess.running" in refresh
    assert "root.recordStatusGeneration += 1;" in clock
    status = clock[clock.index("id: recordStatus"):clock.index("// Respaldo acotado")]
    assert "recordProcess.running" in status
    assert "root.recordStatusRequest" in status
    assert "root.recordStatusGeneration" in status
