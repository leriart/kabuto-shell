"""Contrato multi-pantalla del auto-ocultado de barra y dock.

Una ventana en DP-2 no puede ocultar la barra ni el dock de eDP-1, y una
ventana sin salida publicada (o una barra/dock sin nombre de salida) nunca
debe provocar un falso positivo. KWin publica geometría local a la salida y
la shell la pasa a coordenadas QML dividiendo por ``QT_SCALE_FACTOR``.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR_SMART = REPOSITORY_ROOT / "modules" / "bar" / "BarSmartHide.js"
DOCK_SMART = REPOSITORY_ROOT / "modules" / "dock" / "DockSmartHide.js"
BRIDGE = (
    REPOSITORY_ROOT
    / "integration"
    / "kwin"
    / "kabutodesktops"
    / "contents"
    / "code"
    / "main.js"
)
LAYOUT = REPOSITORY_ROOT / "theme" / "ShellLayout.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"


def _run_node(script: str) -> object:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_secondary_screen_windows_use_local_geometry_and_output_identity() -> None:
    """Barra y dock de eDP-1 sólo se ocultan con ventanas de eDP-1.

    Se cubren las dos disposiciones habituales (apilada debajo y en
    horizontal), con QT_SCALE_FACTOR=1.5: la geometría local del compositor
    (1920x1080 físico) se compara con la pantalla QML (1280x720).
    """
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");

function load(path) {{
    const context = vm.createContext({{}});
    vm.runInContext(fs.readFileSync(path, "utf8"), context, {{ filename: path }});
    return context;
}}

const modules = {{
    bar: load({json.dumps(str(BAR_SMART))}),
    dock: load({json.dumps(str(DOCK_SMART))}),
}};

const nearNative = {{
    x: 8, y: 8, width: 1904, height: 1064,
    output: "eDP-1", minimized: false, visible: true,
}};
const primaryNative = {{
    x: 0, y: 0, width: 1920, height: 1080,
    output: "DP-2", minimized: false, visible: true,
}};
const farNative = {{
    x: 900, y: 300, width: 400, height: 300,
    output: "eDP-1", minimized: false, visible: true,
}};
const barMetrics = {{
    position: "top",
    screenName: "eDP-1",
    screenWidth: 1280,
    screenHeight: 720,
    barThickness: 40,
    barWidthFrac: 0.8,
    hotEdge: 16,
    shellScale: 1.5,
}};
const dockMetrics = {{
    position: "bottom",
    screenName: "eDP-1",
    screenWidth: 1280,
    screenHeight: 720,
    dockLength: 380,
    dockThickness: 52,
    shadowPad: 12,
    hotEdge: 32,
    bottomGap: 0,
    shellScale: 1.5,
}};

function check(module, metrics) {{
    return {{
        ownNear: module.windowNear(metrics, nearNative, 0),
        ownMaximized: module.windowNear(metrics, {{
            x: 0, y: 0, width: 1920, height: 1080,
            output: "eDP-1", minimized: false, visible: true,
        }}, 0),
        otherScreen: module.windowNear(metrics, primaryNative, 0),
        far: module.windowNear(metrics, farNative, 0),
        emptyMetricsScreen: module.windowNear(
            Object.assign({{}}, metrics, {{ screenName: "" }}), nearNative, 0),
        emptyWindowOutput: module.windowNear(
            metrics, Object.assign({{}}, nearNative, {{ output: "" }}), 0),
        bothEmpty: module.windowNear(
            Object.assign({{}}, metrics, {{ screenName: "" }}),
            Object.assign({{}}, nearNative, {{ output: "" }}), 0),
        normalized: module.windowNear(
            Object.assign({{}}, metrics, {{ screenName: " eDP-1 " }}),
            Object.assign({{}}, nearNative, {{ output: "edp-1" }}), 0),
        noGeometry: module.windowNear(
            Object.assign({{}}, metrics, {{ screenWidth: 0, screenHeight: 0 }}),
            nearNative, 0),
        ownState: module.smartStateFor(
            false, false, module.anyWindowNear(metrics, [nearNative], 0)),
        otherState: module.smartStateFor(
            false, false, module.anyWindowNear(metrics, [primaryNative], 0)),
        pointerReveals: module.smartStateFor(false, true, true),
    }};
}}

console.log(JSON.stringify({{
    barStacked: check(modules.bar, Object.assign({{}}, barMetrics, {{
        screenY: 720,
    }})),
    barSideBySide: check(modules.bar, Object.assign({{}}, barMetrics, {{
        screenX: 1280,
    }})),
    dockStacked: check(modules.dock, Object.assign({{}}, dockMetrics, {{
        screenY: 720,
    }})),
    dockSideBySide: check(modules.dock, Object.assign({{}}, dockMetrics, {{
        screenX: 1280,
    }})),
}}));
"""
    payload = _run_node(script)
    assert isinstance(payload, dict)
    expected = {
        "ownNear": True,
        "ownMaximized": True,
        "otherScreen": False,
        "far": False,
        "emptyMetricsScreen": False,
        "emptyWindowOutput": False,
        "bothEmpty": False,
        "normalized": True,
        "noGeometry": False,
        "ownState": "hidden",
        "otherState": "revealed",
        "pointerReveals": "revealed",
    }
    for name in ("barStacked", "barSideBySide"):
        assert payload[name] == expected, name
    # El dock inferior no toca la ventana centrada lejos ni la de DP-2, pero
    # sí la maximizada de eDP-1 y la que llega al borde inferior.
    assert payload["dockStacked"] == {
        **expected,
        "ownNear": True,
        "ownMaximized": True,
        "far": False,
    }
    assert payload["dockSideBySide"] == payload["dockStacked"]


def test_kwin_bridge_publishes_output_local_geometry_on_every_layout() -> None:
    """El puente resta el origen de la salida apilada, horizontal o negativa."""
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");

const source = fs.readFileSync({json.dumps(str(BRIDGE))}, "utf8");
const start = source.indexOf("function windowGeometry(");
if (start < 0) throw new Error("windowGeometry no encontrada");
const brace = source.indexOf("{{", start);
let depth = 0;
let end = -1;
for (let i = brace; i < source.length; i++) {{
    if (source[i] === "{{") depth += 1;
    else if (source[i] === "}}") {{
        depth -= 1;
        if (depth === 0) {{ end = i + 1; break; }}
    }}
}}
if (end < 0) throw new Error("windowGeometry incompleta");

const context = vm.createContext({{}});
vm.runInContext(source.slice(start, end), context);
const geometry = context.windowGeometry;

function frame(x, y, width, height, ox, oy) {{
    return {{
        frameGeometry: {{ x, y, width, height }},
        output: {{ name: "sec", geometry: {{ x: ox, y: oy }} }},
    }};
}}

console.log(JSON.stringify({{
    stacked: geometry(frame(8, 1088, 1904, 1064, 0, 1080)),
    sideBySide: geometry(frame(1928, 8, 1904, 1064, 1920, 0)),
    negative: geometry(frame(8, -1072, 1904, 1064, 0, -1080)),
    noOutputGeometry: geometry({{
        frameGeometry: {{ x: 10, y: 20, width: 300, height: 200 }},
        output: {{ name: "sec" }},
    }}),
}}));
"""
    payload = _run_node(script)
    expected = {"x": 8, "y": 8, "width": 1904, "height": 1064}
    assert payload["stacked"] == expected
    assert payload["sideBySide"] == expected
    assert payload["negative"] == expected
    assert payload["noOutputGeometry"] == {
        "x": 10,
        "y": 20,
        "width": 300,
        "height": 200,
    }


def test_shell_layout_uses_a_normalized_screen_identity() -> None:
    """La asignación de barra/dock no depende de comparar nombres sin normalizar."""
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "function normalizeScreenName(value)" in contents
    assert "function sameScreenName(left, right)" in contents
    assert "function screenKey(screen)" in contents
    assert "function sameScreen(left, right)" in contents
    assert "root.sameScreenName(list[i].name, root.primaryName)" in contents
    assert "root.sameScreen(screen, primary)" in contents
    assert "screensFor(root.dockOnPrimary, root.dockOnSecondary)" in contents
    assert "screenKey(left) === root.screenKey(right)" in contents


def test_shell_assigns_each_bar_and_dock_to_its_own_screen() -> None:
    """Barra y dock reciben modelData y lo usan como pantalla de su PanelWindow."""
    bar = BAR.read_text(encoding="utf-8")
    dock = DOCK.read_text(encoding="utf-8")
    shell = SHELL.read_text(encoding="utf-8")

    assert "required property var modelData" in bar
    assert "screen: modelData" in bar
    assert "required property var modelData" in dock
    bar_block = shell[shell.index("delegate: Bar {") :][:900]
    dock_block = shell[shell.index("delegate: Dock {") :][:700]
    assert "model: Quickshell.screens" in shell
    assert "shown: ShellLayout.barShownFor(modelData)" in bar_block
    assert "model: ShellLayout.dockScreens" in shell
    assert "screen: modelData" in dock_block
    assert "windows: activeWindowService.windows" in bar_block
    assert "windows: activeWindowService.windows" in dock_block


def test_bar_and_dock_pass_the_screen_name_and_scale_to_smart_hide() -> None:
    """La proximidad usa la salida de su pantalla y la escala real de la shell."""
    for path in (BAR, DOCK):
        contents = path.read_text(encoding="utf-8")
        start = contents.index("readonly property var proximityMetrics:")
        end = contents.index("readonly property bool windowNear:", start)
        block = contents[start:end]
        assert "screenName:" in block
        assert ".screen.name" in block
        assert "screenWidth:" in block
        assert "screenHeight:" in block
        assert "shellScale: ShellLayout.shellScale" in block
