"""Regresiones de rendimiento de barra y dock.

Evitan trabajo innecesario en reposo, oculto o en cada cambio de ventana:
asignaciones redundantes del watcher, reconstrucción de carriles/repeaters,
medición de notificaciones sin aviso, procesos de FileView/Process ocultos,
texturas ShaderEffectSource vivas por icono, animaciones/timers de música y
delegados con el dock auto-oculto.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR_DIR = REPOSITORY_ROOT / "modules" / "bar"
DOCK_DIR = REPOSITORY_ROOT / "modules" / "dock"


def bar(name: str) -> str:
    return (BAR_DIR / name).read_text(encoding="utf-8")


def dock(name: str) -> str:
    return (DOCK_DIR / name).read_text(encoding="utf-8")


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
        if char in ('"', "'"):
            in_string = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def test_active_window_service_skips_redundant_array_assignments() -> None:
    source = bar("ActiveWindowService.qml")
    assert "function sameValue(a, b)" in source
    assert "!root.sameValue(root.windowAppIds, doc.appIds)" in source
    assert "!root.sameValue(root.windows, nextWindows)" in source

    functions = "\n".join(
        _extract_function(source, name) for name in ("sameValue", "applyState")
    )
    script = f"""
const vm = require("node:vm");
const functions = {json.dumps(functions)};
const state = {{ appId: "", title: "", windowAppIds: [], windows: [] }};
const sets = {{ appId: 0, title: 0, windowAppIds: 0, windows: 0 }};
const root = {{}};
for (const key of Object.keys(state)) {{
    Object.defineProperty(root, key, {{
        get() {{ return state[key]; }},
        set(value) {{
            sets[key] += 1;
            state[key] = value;
        }},
    }});
}}
vm.runInNewContext(
    functions + "; root.sameValue = sameValue; root.applyState = applyState;",
    {{ root }});
const windows = [{{
    appId: "kitty", title: "Term", x: 0, y: 0, width: 800, height: 600,
    output: "DP-2", minimized: false, visible: true, active: true,
}}];
root.applyState({{ appId: "kitty", title: "Term", appIds: ["kitty"], windows }});
const first = Object.assign({{}}, sets);
// Mismo contenido con arrays nuevos: no debe notificar a barra/dock.
root.applyState({{ appId: "kitty", title: "Term", appIds: ["kitty"], windows }});
const repeated = Object.assign({{}}, sets);
// Cambia la ventana activa: sólo windows debe reasignarse.
const activeChanged = JSON.parse(JSON.stringify(windows));
activeChanged[0].active = false;
root.applyState({{ appId: "firefox", title: "Web", appIds: ["kitty"], windows: activeChanged }});
const changed = Object.assign({{}}, sets);
process.stdout.write(JSON.stringify({{ first, repeated, changed }}));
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
    assert payload["first"] == {"appId": 1, "title": 1, "windowAppIds": 1, "windows": 1}
    assert payload["repeated"] == payload["first"]
    assert payload["changed"] == {
        "appId": 2, "title": 2, "windowAppIds": 1, "windows": 2,
    }


def test_bar_lane_and_placement_avoid_rework_on_window_changes() -> None:
    source = bar("Bar.qml")
    lane = source[
        source.index("function moduleAllowedInLane"):
        source.index("function laneModel")
    ]
    assert "bar.activeWindowAppId" not in lane
    assert "return !bar.tightHorizontal;" in lane

    placement = source[
        source.index("function moduleLayoutChanged()"):
        source.index("function slotRect")
    ]
    assert "if (!notificationChip.active || placementPending)" in placement
    assert "if (notificationChip.active)" in placement
    assert "onActiveChanged: if (active)" in source
    assert "horizontalBar.moduleLayoutChanged()" in source

    assert "readonly property bool windowNear: bar.pinnedHere ? false" in source
    assert (
        "BarSmartHide.anyWindowNear(bar.proximityMetrics, bar.windows, "
        "Theme.smartHideMargin)"
    ) in source


def test_vertical_weather_is_lazy_and_clock_missing_state_is_silent() -> None:
    source = bar("Bar.qml")
    vertical = source[
        source.index("id: verticalCenter"):
        source.index("id: verticalStatusIcons")
    ]
    assert "id: weatherVLoader" in vertical
    assert 'active: BarLayout.isVisible("weather")' in vertical
    assert "WeatherChip {" in vertical

    clock = bar("Clock.qml")
    assert "onLoadFailed: root.applyRecordPayload({ recording: false })" in clock
    assert "onLoadFailed: root.refreshRecordStatus()" not in clock


def test_hidden_tray_does_not_load_or_instantiate_items() -> None:
    source = bar("Tray.qml")
    assert "model: root.shown ? SystemTray.items : []" in source
    assert "Component.onCompleted: if (root.shown) data()" in source
    assert "onFileChanged: if (root.shown) reload()" in source
    assert "id: ensureFile\n        running: root.shown" in source


def test_dock_palette_and_delegates_pause_work_when_hidden() -> None:
    tint = dock("DockTint.qml")
    assert "live: false" in tint
    assert "live: true" not in tint
    assert "function onPaletteChanged()" in tint
    assert "paletteTextureSource.scheduleUpdate();" in tint

    app = dock("DockApp.qml")
    assert "property bool dockActive: true" in app
    # La capa tintada (FBO + MultiEffect + DockTint) sólo existe tras el
    # Loader cuando tintActive: recolor encendido, dock activo y delegado
    # visible con tamaño/fuente. Apagado u oculto se destruye entera.
    assert "readonly property bool tintActive: root.recolorEnabled && root.dockActive" in app
    assert "&& root.visible && root.opacity > 0" in app
    assert "&& root.width > 0 && root.height > 0 && root.iconSource !== \"\"" in app
    assert app.count("active: root.tintActive") == 2
    assert "id: tintedIconLoader" in app
    assert "sourceComponent: tintedIconComponent" in app
    assert "enabled: !HandheldMode.enabled && root.dockActive" in app
    assert "onDockActiveChanged:" in app

    qml = dock("Dock.qml")
    assert "property bool settledHidden: false" in qml
    assert "readonly property bool renderActive:" in qml
    assert "&& !dock.integratedIntoBar && !dock.settledHidden" in qml
    assert "id: hiddenSettle" in qml
    assert "interval: Theme.dur + 40" in qml
    assert "settledHidden = dock.smartState === \"hidden\";" in qml
    assert "if (!widthReady || !dock.renderActive)" in qml
    assert qml.count("dockActive: dock.renderActive") == 4
    assert "readonly property bool windowNear: dock.pinnedHere ? false" in qml
    assert (
        "DockSmartHide.anyWindowNear(dock.proximityMetrics, dock.windows, "
        "Theme.smartHideMargin)"
    ) in qml


def test_music_widget_pauses_when_dock_hidden_and_profile_is_lazy() -> None:
    widget = dock("MusicWidget.qml")
    assert "property bool dockActive: true" in widget
    timer = widget[widget.index("interval: 250"):widget.index("Connections {")]
    assert "&& root.dockActive" in timer
    assert "enabled: root.dockActive && root.visible && root.orientationActive" in widget
    rotation = widget[widget.index("RotationAnimation on rotation"):]
    rotation = rotation[: rotation.index("\n                    }")]
    assert "coverImage.visible && root.player && root.dockActive" in rotation
    assert "id: profileLoader" in widget
    assert 'active: root.hasPlayer && root.artUrl === ""' in widget
    assert "ProfileService { id: profileService }" in widget
    assert "root.profile ? root.profile.avatarSource" in widget

    dock_qml = dock("Dock.qml")
    assert dock_qml.count("dockActive: dock.renderActive") == 4
    integrated = dock("IntegratedDock.qml")
    assert "property bool hostActive: true" in integrated
    assert "readonly property bool renderActive: root.visible && root.hostActive" in integrated
    assert integrated.count("dockActive: root.renderActive") == 4
    assert bar("Bar.qml").count("hostActive: bar.shown") == 2


def test_dock_and_integrated_dock_memoize_app_models() -> None:
    for name in ("Dock.qml", "IntegratedDock.qml"):
        source = dock(name)
        assert "property var runningAppsMemo:" in source
        assert "property var dockAppsMemo:" in source
        assert "if (memo.key === key && memo.pinned === pinned)" in source
        assert "if (memo.pinned === pinned && memo.running === running)" in source

def test_bar_and_dock_pause_surfaces_and_effects_when_settled_hidden() -> None:
    bar_source = bar("Bar.qml")
    assert "property bool settledHidden: false" in bar_source
    assert "readonly property bool renderActive: bar.wantsReveal && !bar.settledHidden" in bar_source
    assert "updatesEnabled: bar.visible && !bar.settledHidden" in bar_source
    assert "interval: Theme.dur + 40" in bar_source
    assert "visible: bar.classicBar && bar.renderActive" in bar_source
    assert "visible: !bar.classicBar && bar.renderActive" in bar_source
    assert "layer.enabled: !bar.classicBar && bar.renderActive" in bar_source

    dock_source = dock("Dock.qml")
    # La ventana oculta/asentada no debe pedir frames: KWin no presenta la
    # superficie fuera de pantalla y la swapchain Vulkan acabaría bloqueando
    # en vkAcquireNextImageKHR.
    assert "updatesEnabled: dock.renderActive" in dock_source
    assert "visible: dock.classicDock && dock.renderActive" in dock_source
    assert "visible: !dock.classicDock && dock.renderActive" in dock_source
    assert "layer.enabled: !dock.classicDock && dock.renderActive" in dock_source
    proximity = dock_source[
        dock_source.index("readonly property var proximityMetrics:"):
        dock_source.index("readonly property bool windowNear:")
    ]
    assert "dockLength: dock.targetWidth" in proximity
