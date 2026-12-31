"""Modo touch/handheld: estado, KWin, notch y contratos QML."""

from __future__ import annotations

import json
import os
import re
import shutil
import stat
import subprocess
from pathlib import Path

import pytest

from tests.support.backend import backend_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
HANDHELD_JS = (
    REPOSITORY_ROOT
    / "integration"
    / "kwin"
    / "kabutohandheld"
    / "contents"
    / "code"
    / "main.js"
)
METADATA = (
    REPOSITORY_ROOT
    / "integration"
    / "kwin"
    / "kabutohandheld"
    / "metadata.json"
)
WINDOW_CONTROL_JS = REPOSITORY_ROOT / "modules" / "bar" / "KWinActiveWindowAction.js"
BRIDGE = (
    REPOSITORY_ROOT
    / "integration"
    / "kwin"
    / "kabutodesktops"
    / "contents"
    / "code"
    / "main.js"
)
HANDHELD_QML = REPOSITORY_ROOT / "theme" / "HandheldMode.qml"
QMLLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
NOTCH = REPOSITORY_ROOT / "modules" / "touch" / "WindowNotch.qml"
SWITCHER = REPOSITORY_ROOT / "modules" / "touch" / "WindowSwitcher.qml"
FOCUS_JS = REPOSITORY_ROOT / "modules" / "bar" / "KWinFocusWindowAction.js"
BAR_QML = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
RAIL_BUTTON = REPOSITORY_ROOT / "modules" / "appmenu" / "RailButton.qml"
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "ActiveWindowService.qml"
CLI_SRC = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm"
INSTALLER = REPOSITORY_ROOT / "install.sh"
CLI_UNINSTALL = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto" / "system.go"
LINE_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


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


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _write_exec(path: Path, body: str) -> None:
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


# ── Lógica KWin del mosaico y del modo touch ────────────────────────────────


def run_handheld_script(touch: bool, tiling: bool) -> dict:
    node = _node()
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");
function signal() {{
    const slots = [];
    return {{ connect: (fn) => slots.push(fn), emit: (...args) => slots.forEach((fn) => fn(...args)) }};
}}
function makeWindow(id) {{
    const w = {{
        internalId: id, windowId: 0, pid: 1234, deleted: false, normalWindow: true,
        skipTaskbar: false, dock: false, desktopWindow: false,
        transient: false, modal: false, fullScreen: false, minimized: false,
        maximizeMode: 0,
        output: {{ name: "eDP-1", geometry: {{ x: 0, y: 0, width: 1600, height: 900 }} }},
        desktops: [{{ id: "d1" }}], onAllDesktops: false,
        frameGeometry: {{ x: 0, y: 0, width: 800, height: 600 }},
        noBorder: false,
        closed: signal(), minimizedChanged: signal(), fullScreenChanged: signal(),
        maximizedChanged: signal(), desktopsChanged: signal(), outputChanged: signal(),
        setMaximize: function(v, h) {{ this.maximizeMode = (v && h) ? 3 : 0; }},
        closeWindow: function() {{ this.closedFlag = true; }}
    }};
    return w;
}}
const one = makeWindow("w1");
const two = makeWindow("w2");
// Ventana interna de KWin (QToolTip de los botones de decoración / QMenu):
// se presenta como Normal, pero no tiene proceso cliente (pid -1).
const tooltip = makeWindow("tooltip");
tooltip.pid = -1;
tooltip.wantsInput = false;
tooltip.frameGeometry = {{ x: 100, y: 100, width: 240, height: 36 }};
const windows = [one, two, tooltip];
const workspace = {{
    currentDesktop: {{ id: "d1" }},
    currentDesktopForScreen: () => ({{ id: "d1" }}),
    clientArea: () => ({{ x: 0, y: 0, width: 1600, height: 900 }}),
    windowList: () => windows,
    windowAdded: signal(), windowRemoved: signal(), windowActivated: signal(),
    activeWindowChanged: signal(), currentDesktopChanged: signal(),
    desktopsChanged: signal(), activeOutputChanged: signal(),
    activeWindow: one
}};
const template = fs.readFileSync({json.dumps(str(HANDHELD_JS))}, "utf8")
    .replaceAll("__TOUCH_MODE__", {json.dumps("true" if touch else "false")})
    .replaceAll("__TILING_ENABLED__", {json.dumps("true" if tiling else "false")});
const context = {{
    workspace,
    KWin: {{ MaximizeArea: 2 }},
    console: {{ info: () => {{}} }},
    QTimer: undefined
}};
try {{
    vm.runInNewContext(template, context);
}} catch (error) {{
    if (String(error).indexOf("QTimer") === -1)
        throw error;
    context.QTimer = undefined;
}}
const snapshot = () => windows.map((w) => ({{ id: w.internalId, noBorder: w.noBorder, geom: {{ ...w.frameGeometry }} }}));
const initial = snapshot();
const third = makeWindow("w3");
windows.push(third);
workspace.windowAdded.emit(third);
const afterAdd = snapshot();
// Quitar la segunda: la tercera debe ocupar su hueco.
windows.splice(1, 1);
workspace.windowRemoved.emit(two);
const afterRemove = snapshot();
// Minimizar la primera: la tercera ocupa todo el área.
one.minimized = true;
one.minimizedChanged.emit();
const afterMinimize = snapshot();
process.stdout.write(JSON.stringify({{ initial, afterAdd, afterRemove, afterMinimize }}));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_metadata_is_a_kwin_script_package() -> None:
    payload = json.loads(contents(METADATA))
    assert payload["KPackageStructure"] == "KWin/Script"
    assert payload["X-Plasma-API"] == "javascript"
    assert payload["X-Plasma-MainScript"] == "code/main.js"
    assert payload["KPlugin"]["License"] == "GPL-3.0"


def test_touch_mode_hides_and_restores_window_decorations() -> None:
    touch_on = run_handheld_script(touch=True, tiling=False)
    initial_on = {row["id"]: row for row in touch_on["initial"]}
    assert initial_on["w1"]["noBorder"] is True
    assert initial_on["w2"]["noBorder"] is True
    assert initial_on["tooltip"]["noBorder"] is False
    after_on = {row["id"]: row for row in touch_on["afterAdd"]}
    assert after_on["w3"]["noBorder"] is True
    assert after_on["tooltip"]["noBorder"] is False

    touch_off = run_handheld_script(touch=False, tiling=False)
    initial_off = {row["id"]: row for row in touch_off["initial"]}
    assert initial_off["w1"]["noBorder"] is False
    assert initial_off["w2"]["noBorder"] is False
    after_off = {row["id"]: row for row in touch_off["afterAdd"]}
    assert after_off["w3"]["noBorder"] is False
    assert after_off["tooltip"]["noBorder"] is False


def test_tiling_excludes_kwin_internal_tooltips_and_menus() -> None:
    payload = run_handheld_script(touch=False, tiling=True)
    expected = {"x": 100, "y": 100, "width": 240, "height": 36}
    for snapshot in ("initial", "afterAdd", "afterRemove", "afterMinimize"):
        rows = {row["id"]: row for row in payload[snapshot]}
        assert rows["tooltip"]["geom"] == expected, snapshot
        assert rows["tooltip"]["noBorder"] is False, snapshot
    # El mosaico sigue repartiendo sólo las ventanas normales.
    initial = {row["id"]: row for row in payload["initial"]}
    assert initial["w1"]["geom"] == {"x": 8, "y": 8, "width": 788, "height": 884}
    assert initial["w2"]["geom"] == {"x": 804, "y": 8, "width": 788, "height": 884}


def test_tiling_dwindle_places_new_windows_and_reflows_on_close() -> None:
    payload = run_handheld_script(touch=False, tiling=True)
    initial = {row["id"]: row["geom"] for row in payload["initial"]}
    # 1600×900 con hueco de 8: 1584×884. Dos ventanas se reparten en
    # horizontal porque el área es más ancha que alta.
    assert initial["w1"] == {"x": 8, "y": 8, "width": 788, "height": 884}
    assert initial["w2"] == {"x": 804, "y": 8, "width": 788, "height": 884}

    # La tercera divide la segunda por su lado más largo (ahora alto).
    added = {row["id"]: row["geom"] for row in payload["afterAdd"]}
    assert added["w1"] == initial["w1"]
    assert added["w2"]["x"] == 804
    assert added["w3"]["x"] == 804
    assert added["w2"]["width"] == 788 and added["w3"]["width"] == 788
    assert added["w2"]["height"] == 438
    assert added["w3"]["height"] == 438
    assert added["w2"]["y"] == 8
    assert added["w3"]["y"] == 454

    # Al cerrar la segunda, la primera y la tercera vuelven a repartirse.
    removed = {row["id"]: row["geom"] for row in payload["afterRemove"]}
    assert removed["w1"] == {"x": 8, "y": 8, "width": 788, "height": 884}
    assert removed["w3"] == {"x": 804, "y": 8, "width": 788, "height": 884}

    # Minimizar la primera deja toda la superficie para la tercera.
    minimized = {row["id"]: row["geom"] for row in payload["afterMinimize"]}
    assert minimized["w3"] == {"x": 8, "y": 8, "width": 1584, "height": 884}


def run_window_control(action: str, on_all_desktops: bool = False) -> dict:
    node = _node()
    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");
const logs = [];
const win = {{
    deleted: false, minimized: false, maximizeMode: 0, closedFlag: false,
    onAllDesktops: {json.dumps(on_all_desktops)},
    setMaximize: function(v, h) {{ this.maximizeMode = (v && h) ? 3 : 0; }},
    closeWindow: function() {{ this.closedFlag = true; }}
}};
const workspace = {{ activeWindow: win }};
const code = fs.readFileSync({json.dumps(str(WINDOW_CONTROL_JS))}, "utf8")
    .replaceAll("__ACTION__", {json.dumps(action)});
vm.runInNewContext(code, {{
    workspace,
    console: {{ info: (line) => logs.push(line) }}
}});
process.stdout.write(JSON.stringify({{ win, logs }}));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_window_control_minimizes_maximizes_and_closes_active_window() -> None:
    minimized = run_window_control("minimize")
    assert minimized["win"]["minimized"] is True
    assert "minimize" in minimized["logs"][-1]

    maximized = run_window_control("maximize")
    assert maximized["win"]["maximizeMode"] == 3
    assert "maximize" in maximized["logs"][-1]

    closed = run_window_control("close")
    assert closed["win"]["closedFlag"] is True
    assert "close" in closed["logs"][-1]

    pinned = run_window_control("pin")
    assert pinned["win"]["onAllDesktops"] is True
    assert '"result":"pin"' in pinned["logs"][-1]

    unpinned = run_window_control("pin", on_all_desktops=True)
    assert unpinned["win"]["onAllDesktops"] is False
    assert '"result":"unpin"' in unpinned["logs"][-1]


# ── Backend kabuto-wm handheld / window-control ─────────────────────────────

FAKE_GDBUS = """#!/bin/sh
printf '%s\\n' "$*" >> "$FAKE_GDBUS_LOG"
for arg in "$@"; do
    case "$arg" in
        *.js) cp "$arg" "$FAKE_SCRIPT_OUT" 2>/dev/null || true ;;
    esac
done
exit 0
"""


def _run_cli(
    args: list[str],
    tmp_path: Path,
    *,
    gdbus_ok: bool = True,
) -> tuple[subprocess.CompletedProcess[str], Path, Path]:
    fake_bin = tmp_path / "bin"
    fake_bin.mkdir(exist_ok=True)
    if gdbus_ok:
        _write_exec(fake_bin / "gdbus", FAKE_GDBUS)
    log = tmp_path / "gdbus.log"
    script_out = tmp_path / "loaded.js"
    env = os.environ.copy()
    env.update(
        {
            "HOME": str(tmp_path / "home"),
            "XDG_CONFIG_HOME": str(tmp_path / "config"),
            "XDG_RUNTIME_DIR": str(tmp_path / "runtime"),
            "KABUTO_REPO": str(REPOSITORY_ROOT),
            "FAKE_GDBUS_LOG": str(log),
            "FAKE_SCRIPT_OUT": str(script_out),
        }
    )
    (tmp_path / "runtime").mkdir(exist_ok=True)
    env["PATH"] = f"{fake_bin}:/usr/bin:/bin"
    result = subprocess.run(
        [str(backend_binary("kabuto-wm")), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    return result, log, script_out


def test_handheld_cli_defaults_persists_and_loads_kwin_script(tmp_path: Path) -> None:
    result, log, script_out = _run_cli(["handheld"], tmp_path)
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout) == {
        "enabled": False,
        "side": "right",
        "tiling": True,
    }

    result, log, script_out = _run_cli(
        ["handheld", "--set", "enabled=true", "side=left", "tiling=false"],
        tmp_path,
    )
    assert result.returncode == 0, result.stderr
    state_file = tmp_path / "config" / "kabuto" / "handheld.json"
    assert json.loads(state_file.read_text(encoding="utf-8")) == {
        "enabled": True,
        "side": "left",
        "tiling": False,
    }
    assert json.loads(result.stdout)["side"] == "left"
    calls = log.read_text(encoding="utf-8")
    assert "unloadScript" in calls
    assert "loadScript" in calls
    assert "kabuto-handheld" in calls
    loaded = script_out.read_text(encoding="utf-8")
    assert "var TOUCH_MODE = true;" in loaded
    assert "var TILING_ENABLED = false;" in loaded

    # --apply relee el estado guardado y vuelve a cargar el script.
    result, log, script_out = _run_cli(["handheld", "--apply"], tmp_path)
    assert result.returncode == 0, result.stderr
    assert "kabuto-handheld" in log.read_text(encoding="utf-8")


def test_handheld_cli_rejects_invalid_values_without_writing(tmp_path: Path) -> None:
    result, _, _ = _run_cli(["handheld", "--set", "side=arriba"], tmp_path)
    assert result.returncode == 2
    assert not (tmp_path / "config" / "kabuto" / "handheld.json").exists()

    result, _, _ = _run_cli(["handheld", "--set", "inventada=true"], tmp_path)
    assert result.returncode == 2


def test_window_control_cli_loads_the_template(tmp_path: Path) -> None:
    result, log, script_out = _run_cli(["window-control", "minimize"], tmp_path)
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "kabuto-window-control" in calls
    assert "unloadScript" in calls
    assert 'var action = "minimize";' in script_out.read_text(encoding="utf-8")

    result, log, script_out = _run_cli(["window-control", "pin"], tmp_path)
    assert result.returncode == 0, result.stderr
    assert "kabuto-window-control" in log.read_text(encoding="utf-8")
    assert 'var action = "pin";' in script_out.read_text(encoding="utf-8")

    result, log, script_out = _run_cli(["window-control", "desktop-pin"], tmp_path)
    assert result.returncode == 0, result.stderr
    assert 'var action = "pin";' in script_out.read_text(encoding="utf-8")

    result, _, _ = _run_cli(["window-control", "cerrar"], tmp_path)
    assert result.returncode == 2


def test_overview_cli_invokes_the_kwin_overview_shortcut(tmp_path: Path) -> None:
    result, log, _ = _run_cli(["overview"], tmp_path)
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "org.kde.kglobalaccel" in calls
    assert "/component/kwin" in calls
    assert "org.kde.kglobalaccel.Component.invokeShortcut" in calls
    assert "Overview" in calls

    result, _, _ = _run_cli(["overview", "extra"], tmp_path)
    assert result.returncode == 2


def test_window_focus_cli_loads_the_target_window(tmp_path: Path) -> None:
    result, log, script_out = _run_cli(["window-focus", "w1"], tmp_path)
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "kabuto-window-focus" in calls
    assert "unloadScript" in calls
    loaded = script_out.read_text(encoding="utf-8")
    assert 'var windowId = "w1";' in loaded
    assert "workspace.activeWindow = win" in loaded

    result, _, _ = _run_cli(["window-focus", "no valido"], tmp_path)
    assert result.returncode == 2
    result, _, _ = _run_cli(["window-focus"], tmp_path)
    assert result.returncode == 2


# ── Contratos QML y documentación ──────────────────────────────────────────


def test_handheld_mode_is_a_registered_singleton() -> None:
    qmldir = contents(QMLLDIR)
    mode = contents(HANDHELD_QML)

    assert "singleton HandheldMode 1.0 HandheldMode.qml" in qmldir
    assert "pragma Singleton" in mode
    assert "property bool enabled: false" in mode
    assert 'property string side: "right"' in mode
    assert "property bool tiling: true" in mode
    assert '["kabuto-wm", "handheld"]' in mode
    assert '"kabuto-wm", "handheld", "--set"' in mode
    assert '["kabuto-wm", "handheld", "--apply"]' in mode
    # handheld.json se vigila: la CLI (`kabuto handheld on/off`) o una
    # edición manual se reflejan en caliente sin reiniciar la shell. El
    # eco de una escritura propia en vuelo se ignora (manda el optimista).
    assert 'path: root.configDir + "/handheld.json"' in mode
    assert "watchChanges: true" in mode
    assert "function onExternalState()" in mode
    assert "root.writing || root.writeQueued" in mode
    assert "function setEnabled(value)" in mode
    assert "function setSide(value)" in mode
    assert "function setTiling(value)" in mode
    assert "QtQuick.Controls" not in mode


def test_handheld_dock_scale_range_matches_dock_panel() -> None:
    """El notch lee la misma escala 80–120 % que edita Barra y dock."""
    node = _node()
    mode = contents(HANDHELD_QML)
    functions = _extract_function(mode, "normalizeDockScale")
    script = f"""
{functions}
process.stdout.write(JSON.stringify({{
    min: normalizeDockScale(0.8),
    max: normalizeDockScale(1.2),
    low: normalizeDockScale(0.75),
    high: normalizeDockScale(1.25),
    valid: normalizeDockScale("0.9"),
    invalid: normalizeDockScale("x")
}}));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout) == {
        "min": 0.8, "max": 1.2, "low": 1.0, "high": 1.0,
        "valid": 0.9, "invalid": 1.0,
    }


def test_window_notch_is_a_side_overlay_with_large_buttons() -> None:
    notch = contents(NOTCH)

    assert "PanelWindow {" in notch
    assert "required property var modelData" in notch
    assert 'property string side: "right"' in notch
    assert "property bool hasWindow: false" in notch
    assert 'property string activeOutput: ""' in notch
    assert "property var windows: []" in notch
    assert "property bool maximized: false" in notch
    assert "property bool fullScreen: false" in notch
    assert "property bool pinned: false" in notch
    assert "property bool suppressed: false" in notch
    assert "property bool revealed: false" in notch
    assert "signal overviewRequested()" in notch
    assert "signal windowsRequested()" not in notch
    assert "signal appsRequested()" not in notch
    assert "signal quickSettingsRequested()" not in notch
    assert 'signal controlRequested(string action)' in notch
    assert "HandheldMode.enabled" in notch
    assert "HandheldMode.notchMetrics(" in notch
    assert "Theme.barHeight, Theme.dockHeight, HandheldMode.dockScale" in notch
    assert "readonly property string notchShape: Theme.notchShape" in notch
    assert "function reveal()" in notch
    assert "function hide()" in notch
    assert "function toggle()" not in notch
    assert "TouchGestures.direction(" in notch
    assert "id: autoHide" in notch
    assert "interval: Theme.touchRevealHold" in notch
    assert "readonly property bool onActiveScreen:" in notch
    assert "visible: root.available" in notch
    assert "WlrLayershell.layer: WlrLayer.Overlay" in notch
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in notch
    assert 'WlrLayershell.namespace: "utility"' in notch
    assert "exclusiveZone: -2" in notch
    assert "focusable: false" in notch
    assert "mask: Region { item: hitArea }" in notch
    assert "width: hitArea.open ? (root.notchWidth + root.lift) : root.hotEdge" in notch
    assert "visible: root.available && !root.shown" in notch
    assert 'variant: "dock"' in notch
    # El labio del notch usa la silueta cóncava real de StyledSurface.
    assert 'lip: root.notchShape === "lip"' in notch
    assert "lipSide: root.side" in notch
    assert "lipInset" in notch
    assert "verticalPadding" in notch
    assert 'icon: root.rightSide ? "chevron-right" : "chevron-left"' in notch
    assert "collapseGrip" not in notch
    # Botón de vista general (Super+Tab) en lugar de la lista de programas.
    assert 'icon: "grid"' in notch
    assert 'root.overviewRequested();' in notch
    assert 'icon: "window"' not in notch
    assert 'icon: "minimize"' in notch
    assert 'icon: root.maximized ? "restore" : "maximize"' in notch
    assert 'icon: "pin"' in notch
    assert "toggled: root.pinned" in notch
    assert 'root.controlRequested("pin");' in notch
    assert 'icon: "close"' in notch
    assert 'icon: "apps"' not in notch
    assert 'icon: "sliders"' not in notch
    assert "Theme.m3Error" in notch
    assert "Theme.m3Primary" in notch
    assert "QtQuick.Controls" not in notch
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", notch)


def test_window_switcher_lists_and_focuses_open_windows() -> None:
    switcher = contents(SWITCHER)
    focus = contents(FOCUS_JS)
    bar = contents(BAR_QML)
    windows_go = contents(CLI_SRC / "windows.go")
    handheld_go = contents(CLI_SRC / "handheld.go")

    assert "PanelWindow {" in switcher
    assert 'WlrLayershell.namespace: "utility"' in switcher
    assert "WlrLayershell.layer: WlrLayer.Top" in switcher
    assert "required property var menuState" in switcher
    assert "property var windows: []" in switcher
    assert "function activate(row)" in switcher
    assert '"kabuto-wm", "window-focus", id' in switcher
    assert "IconResolver.appIcon(" in switcher
    assert 'text: "Ventanas abiertas"' in switcher
    assert "model: root.windowList" in switcher
    assert "onClicked: root.activate(windowRow.modelData)" in switcher
    assert "onClicked: root.close()" in switcher
    assert 'sequence: "Escape"' in switcher
    # La píldora «Activa» sobre fila primary usa la tinta de la superficie
    # focus, no el onPrimary de la fila; sin opacidades inventadas.
    assert 'color: Theme.surfaceItemColor("focus")' in switcher
    assert "opacity: windowRow.isActive ? 0.82 : 1" not in switcher
    assert "font.pixelSize: 9" not in switcher
    assert "font.pixelSize: 10" in switcher
    # Feedback de pulsado en touch y tamaños lineales normalizados.
    assert "rowMouse.pressed" in switcher
    assert "scale: rowMouse.pressed ? 0.98 : 1" in switcher
    assert "size: 17" not in switcher
    assert "size: 30" not in switcher
    assert "size: 18" in switcher
    assert "size: 24" in switcher
    assert "QtQuick.Controls" not in switcher
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", switcher)

    assert "__WINDOW_ID__" in focus
    assert "win.minimized = false" in focus
    assert "workspace.activeWindow = win" in focus
    assert "KABUTO_WINDOW_FOCUS" in focus
    assert "sourceComponent: WindowSwitcher {" in bar
    assert "windows: bar.windows" in bar
    assert "windowSwitcherState: shellRoot.windowSwitcherState" in contents(SHELL)
    assert "window-focus" in handheld_go
    assert "windowFocus(" in handheld_go
    assert 'row["uuid"] = uuid' in windows_go


def test_window_switcher_has_keyboard_navigation_and_accessible_controls() -> None:
    switcher = contents(SWITCHER)

    assert "FocusScope {" in switcher
    assert "property int selectedIndex: 0" in switcher
    assert "function moveSelection(delta)" in switcher
    assert "function activateSelected()" in switcher
    assert "root.moveSelection(-1)" in switcher
    assert "root.moveSelection(1)" in switcher
    assert "Keys.onDownPressed" in switcher
    assert "Keys.onUpPressed" in switcher
    assert "Keys.onTabPressed" in switcher
    assert "(event.modifiers & Qt.ShiftModifier) ? -1 : 1" in switcher
    assert "Keys.onReturnPressed" in switcher
    assert "Keys.onEscapePressed" in switcher
    assert "root.close();" in switcher
    # Al abrirse/activarse el foco va a la tarjeta y la selección arranca en
    # la primera fila (la ventana activa queda ordenada primero).
    assert "card.forceActiveFocus();" in switcher
    assert "root.selectedIndex = 0;" in switcher
    assert "root.activate(row)" in switcher
    assert 'root.activate(windowRow.modelData)' in switcher
    # Flechas/Tab/Enter reutilizan la misma acción de clic y Escape cierra.
    assert "windowRow.selected" in switcher
    assert "Accessible.role: Accessible.Button" in switcher
    assert "Accessible.name: root.windowName(windowRow.modelData)" in switcher
    assert 'Accessible.name: "Cerrar selector de ventanas"' in switcher
    assert "WlrLayershell.layer: WlrLayer.Top" in switcher
    assert 'WlrLayershell.namespace: "utility"' in switcher


def test_notch_matches_normalized_outputs_and_never_shows_on_every_screen() -> None:
    notch = contents(NOTCH)
    assert 'ShellLayout.normalizeScreenName(root.screen.name || "")' in notch
    assert "function rowMatchesScreen(row, screenName, screen, screens)" in notch
    assert "rowMatchesScreen(row, root.screenName, root.screen, screens)" in notch
    assert "return list.length === 0 && singleScreen;" in notch
    assert "rowOutput.length === 0 || rowOutput === root.screenName" not in notch

    node = _node()
    functions = "\n".join(
        _extract_function(notch, name)
        for name in (
            "normalizeOutput",
            "geometryFits",
            "rowGeometryMatches",
            "rowMatchesScreen",
        )
    )
    script = f"""
const vm = require("node:vm");
const functions = {json.dumps(functions)};
const ShellLayout = {{
    normalizeScreenName: (value) => value === undefined || value === null
        ? "" : String(value).trim().toLowerCase()
}};
const main = {{ x: 0, y: 0, width: 1920, height: 1080 }};
const side = {{ x: 1920, y: 0, width: 1280, height: 720 }};
const small = {{ x: 0, y: 0, width: 1024, height: 600 }};
function check(row, screenName, screen, screens) {{
    const ctx = {{ ShellLayout, result: false }};
    const code = functions
        + "\\nresult = rowMatchesScreen("
        + "row, screenName, screen, screens);";
    vm.runInNewContext("const row = " + JSON.stringify(row)
        + "; const screenName = " + JSON.stringify(screenName)
        + "; const screen = " + JSON.stringify(screen)
        + "; const screens = " + JSON.stringify(screens) + ";\\n" + code, ctx);
    return ctx.result;
}}
const cases = {{
    singleEmpty: check(
        {{ output: "", x: 0, y: 0, width: 800, height: 600 }},
        "eDP-1", main, [main]
    ),
    multiEmptyAmbiguous: check(
        {{ output: "", x: 0, y: 0, width: 800, height: 600 }},
        "eDP-1", main, [main, side]
    ),
    multiEmptyUnique: check(
        {{ output: "", x: 0, y: 0, width: 1400, height: 800 }},
        "eDP-1", small, [small, {{ x: 0, y: 0, width: 1920, height: 1080 }}]
    ),
    multiEmptyNoGeometry: check(
        {{ output: "" }}, "eDP-1", main, [main, side]
    ),
    normalizedMatch: check(
        {{ output: " edp-1 " }}, "EDP-1", main, [main, side]
    ),
    mismatch: check(
        {{ output: "HDMI-A-1" }}, "eDP-1", main, [main, side]
    ),
    singleNormalizedMatch: check(
        {{ output: " edp-1 " }}, "EDP-1", main, [main]
    )
}};
process.stdout.write(JSON.stringify(cases));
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
    assert payload["singleEmpty"] is True
    # En varias pantallas, una fila sin output y con geometría compatible con
    # ambas nunca enciende el notch en todas.
    assert payload["multiEmptyAmbiguous"] is False
    assert payload["multiEmptyNoGeometry"] is False
    assert payload["normalizedMatch"] is True
    assert payload["mismatch"] is False


def test_shell_mounts_the_notch_and_controls_the_active_window() -> None:
    shell = contents(SHELL)
    service = contents(SERVICE)
    bar = contents(BAR_QML)

    assert 'import "modules/touch"' in shell
    assert "id: windowNotchLoader" in shell
    assert "active: HandheldMode.enabled && HandheldMode.loaded" in shell
    assert "delegate: WindowNotch {" in shell
    assert "side: HandheldMode.side" in shell
    assert "hasWindow: activeWindowService.hasWindow" in shell
    assert "activeOutput: activeWindowService.activeWindowOutput" in shell
    assert "windows: activeWindowService.windows" in shell
    assert "maximized: activeWindowService.activeWindowMaximized" in shell
    assert "fullScreen: activeWindowService.activeWindowFullScreen" in shell
    assert "pinned: activeWindowService.activeWindowOnAllDesktops" in shell
    assert "suppressed: shellRoot.appMenuState.opened" in shell
    assert "|| shellRoot.appMenuState.closing" in shell
    assert "|| shellRoot.secondMenuState.closing" in shell
    assert "|| shellRoot.windowSwitcherState.opened" in shell
    assert "|| shellRoot.windowSwitcherState.closing" in shell
    assert "|| shellRoot.powerMenuState.closing" in shell
    assert "|| shellRoot.trayMenuState.active !== null" in shell
    assert "onAppsRequested" not in shell
    assert "onQuickSettingsRequested" not in shell
    assert "onWindowsRequested" not in shell
    assert "onOverviewRequested: shellRoot.openOverview()" in shell
    assert "function openOverview()" in shell
    assert '"kabuto-wm", "overview"' in shell
    assert "property QtObject windowSwitcherState: QtObject {" in shell
    assert "windowSwitcherState: shellRoot.windowSwitcherState" in shell
    assert "activeScreen === bar.modelData" in bar
    assert "onControlRequested: (action) => shellRoot.windowControl(action)" in shell
    assert "function windowControl(action)" in shell
    assert 'const allowed = ["minimize", "maximize", "close", "pin"];' in shell
    assert '"kabuto-wm", "window-control", String(action)' in shell
    assert "activeWindowOnAllDesktops" in service

    assert "readonly property var activeWindowInfo:" in service
    assert "readonly property string activeWindowOutput:" in service
    assert "readonly property string activeWindowId:" in service
    assert "readonly property bool activeWindowMaximized:" in service
    assert "readonly property bool activeWindowFullScreen:" in service
    assert "readonly property bool hasWindow:" in service
    assert 'root.appId !== "plasmashell"' in service


def test_touch_mode_enlarges_menus_and_rail_buttons() -> None:
    app = contents(APP_MENU)
    second = contents(SECOND_MENU)
    rail = contents(RAIL_BUTTON)

    assert app.count("HandheldMode.enabled") >= 3
    assert "readonly property int railWidth: HandheldMode.enabled ? 84 : 60" in app
    assert "readonly property int topBarHeight: HandheldMode.enabled ? 56 : 46" in app
    assert "readonly property int topButtonSize: HandheldMode.enabled ? 44 : 38" in app
    assert "readonly property int modeTabHeight: HandheldMode.enabled ? 46 : 38" in app
    assert "readonly property int spotlightRowHeight: HandheldMode.enabled ? 58 : 48" in app
    assert "readonly property int appCellHeight: HandheldMode.enabled ? 124 : 108" in app
    assert second.count("HandheldMode.enabled") >= 3
    assert "readonly property int railWidth: HandheldMode.enabled ? 84 : 60" in second
    assert "implicitWidth: HandheldMode.enabled ? 48 : 36" in rail
    assert "implicitHeight: HandheldMode.enabled ? 48 : 32" in rail
    assert "size: 18 + (root.touchUi ? 6 : 0)" in rail


def test_touch_and_normal_layouts_adapt_launcher_and_configs() -> None:
    """Normal y touch reorganizan los mismos paneles, no sólo su tamaño."""
    app = contents(APP_MENU)
    second = contents(SECOND_MENU)
    shell_config = contents(PANEL)
    desktop_configs = contents(
        REPOSITORY_ROOT / "modules" / "secondmenu" / "DesktopConfigsPanel.qml"
    )

    # AppMenu: en touch búsqueda arriba a ancho completo y pestañas/acciones
    # en una segunda fila; en normal sigue compartiendo la primera fila.
    assert "readonly property bool touchLayout: HandheldMode.enabled" in app
    assert "width: root.touchLayout\n                    ? parent.width\n                    : Math.max(0, topControls.x - 12)" in app
    assert "y: root.touchLayout ? searchBox.height + 8 : 0" in app
    assert "layoutDirection: root.touchLayout" in app
    assert "readonly property int contentSideMargin: root.touchLayout ? 16 : 20" in app
    assert "cellHeight: root.emojiCellHeight" in app
    assert "root.touchLayout ? 13 : 11" in app  # filas y portapapeles
    assert "root.touchLayout ? 36 : 26" in app  # limpiar chip y botones

    # SecondMenu y Configs: márgenes táctiles, tablero de una columna y
    # tarjeta touch/handheld primero.
    assert "readonly property bool touchLayout: HandheldMode.enabled" in second
    assert "readonly property int contentSideMargin: root.touchLayout ? 14 : 20" in second
    assert "readonly property bool touchLayout: HandheldMode.enabled" in shell_config
    assert "readonly property real rightColumnWidth: root.touchLayout" in shell_config
    assert "? root.width" in shell_config
    assert "y: root.touchLayout" in shell_config
    assert shell_config.index("id: handheldCard") < shell_config.index("id: layoutCard")
    assert "readonly property bool touchLayout: HandheldMode.enabled" in desktop_configs
    assert "root.touchLayout ? root.width : root.keyboardWidth" in desktop_configs
    assert "root.touchLayout ? root.width : root.behaviorWidth" in desktop_configs

    # Los mismos controles compartidos tienen variante táctil sin cambiar
    # las proporciones del modo normal.
    for relative in (
        "modules/secondmenu/ConfigCard.qml",
        "modules/secondmenu/SettingSwitch.qml",
        "modules/secondmenu/SettingSlider.qml",
        "modules/secondmenu/SegmentedChoice.qml",
        "modules/secondmenu/DropdownChoice.qml",
        "modules/secondmenu/StepperInput.qml",
        "modules/secondmenu/ToggleRow.qml",
        "modules/secondmenu/CompactToggle.qml",
        "modules/secondmenu/QuickTile.qml",
        "modules/secondmenu/QuickMiniTile.qml",
        "modules/secondmenu/QuickSlider.qml",
        "modules/secondmenu/PositionPicker.qml",
        "modules/secondmenu/BarModuleList.qml",
        "modules/secondmenu/BarDockPanel.qml",
        "modules/secondmenu/AudioDeviceMenu.qml",
        "modules/secondmenu/BluetoothDeviceMenu.qml",
        "modules/secondmenu/WifiNetworkMenu.qml",
        "modules/secondmenu/ShortcutPanel.qml",
        "modules/appmenu/WallpaperGallery.qml",
    ):
        source = contents(REPOSITORY_ROOT / relative)
        assert "HandheldMode.enabled" in source, f"{relative}: falta variante touch"
        assert "import QtQuick.Controls" not in source, relative


def test_configs_expose_the_handheld_switches_and_notch_side() -> None:
    panel = contents(PANEL)

    assert 'title: "Modo touch / handheld"' in panel
    assert 'iconKind: "handheld"' in panel
    assert 'label: "Modo touch/handheld"' in panel
    assert "HandheldMode.setEnabled(!HandheldMode.enabled)" in panel
    assert 'text: "Lado del notch"' in panel
    assert 'label: "Izquierda"' in panel and 'label: "Derecha"' in panel
    assert "HandheldMode.setSide(key)" in panel
    assert 'label: "Mosaico automático"' in panel
    assert "HandheldMode.setTiling(!HandheldMode.tiling)" in panel
    assert "HandheldMode.lastError" in panel
    assert "Apariencia → Forma → Notch táctil" in panel
    assert "Desliza el asa" in panel


def test_bridge_and_windows_cli_publish_maximized_state() -> None:
    bridge = contents(BRIDGE)
    windows_go = contents(CLI_SRC / "windows.go")

    assert "maximized: maximized" in bridge
    assert "fullScreen: fullScreen" in bridge
    assert "onAllDesktops: onAllDesktops" in bridge
    assert "uuid: uuid" in bridge
    assert 'onConnect(c, "maximizedChanged", schedulePush)' in bridge
    assert 'onConnect(c, "fullScreenChanged", schedulePush)' in bridge
    assert 'row["maximized"] = maximized' in windows_go
    assert 'row["fullScreen"] = fullScreen' in windows_go
    assert 'row["onAllDesktops"] = onAllDesktops' in windows_go
    assert 'row["uuid"] = uuid' in windows_go

    # El puente rellena active.class con desktopFileName (Wayland), marca la
    # fila activa también por uuid aunque la identidad del wrapper cambie y
    # recupera la última app normal si la superficie activa es la shell.
    assert "win.desktopFileName || win.resourceClass" in bridge
    assert "var activeUuid" in bridge
    assert "uuid === activeUuid" in bridge
    assert "activeWindowForShell" in bridge
    assert "rememberActiveNormal" in bridge
    assert 'onConnect(c, "activeChanged", function ()' in bridge


def test_notch_uses_active_row_fallback_and_shell_chrome_cannot_steal_focus() -> None:
    service = contents(SERVICE)
    notch = contents(NOTCH)
    bar = contents(BAR_QML)
    dock = (REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml").read_text(
        encoding="utf-8"
    )
    bootstrap = (
        REPOSITORY_ROOT / "integration" / "bin" / "kabuto-desktops-bootstrap.sh"
    ).read_text(encoding="utf-8")

    # Si el puente antiguo deja active.class vacío, la fila activa de windows
    # sigue dando appId, pantalla y estado al notch.
    assert "readonly property string activeRowAppId:" in service
    assert "root.activeWindowInfo.appId" in service
    assert "root.activeRowAppId !== \"quickshell\"" in service
    assert 'root.appId !== "quickshell"' in service
    # El notch sólo compara la salida cuando ambos nombres son válidos.
    assert "if (output.length > 0 && root.screenName.length > 0)" in notch

    # Barra y dock son cromo: nunca se convierten en la ventana activa al
    # tocarlos o revelarse, que dejaría sin destino al notch.
    assert "focusable: false" in bar
    assert "focusable: false" in dock

    # El bootstrap recarga el script puente al iniciar sesión para no dejar
    # cargada una versión antigua tras actualizar.
    assert 'kwin_call unloadScript "" kabutodesktops' in bootstrap
    assert 'kwin_call loadScript "$SCRIPT" kabutodesktops' in bootstrap


def test_installer_ships_and_removes_the_handheld_kwin_package() -> None:
    installer = contents(INSTALLER)
    uninstaller = contents(CLI_UNINSTALL)
    icons = contents(LINE_ICONS)

    assert 'KWIN_HANDHELD_DIR="$DATA_HOME/kwin/scripts/kabutohandheld"' in installer
    assert "integration/kwin/kabutohandheld/metadata.json" in installer
    assert "integration/kwin/kabutohandheld/contents/code/main.js" in installer
    assert '"$DATA_HOME/kwin/scripts/kabutohandheld"' in installer
    assert '"kwin", "scripts", "kabutohandheld"' in uninstaller
    for icon in ("minimize", "maximize", "restore", "close", "handheld"):
        assert f'"{icon}": "{icon}.svg"' in icons
        assert (REPOSITORY_ROOT / "assets" / "icons" / "line" / f"{icon}.svg").is_file()
