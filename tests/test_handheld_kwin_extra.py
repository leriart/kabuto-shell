"""Pruebas extra de los scripts KWin del modo handheld (API KWin 6.7 simulada)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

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
WINDOW_CONTROL_JS = REPOSITORY_ROOT / "modules" / "bar" / "KWinActiveWindowAction.js"


HARNESS = r"""
const fs = require("node:fs");
const vm = require("node:vm");
const HANDHELD_PATH = __HANDHELD_PATH__;
const WINDOW_CONTROL_PATH = __WINDOW_CONTROL_PATH__;

function out(value) {
    process.stdout.write(JSON.stringify(value));
}

function signal() {
    const slots = [];
    return {
        connect(fn) { slots.push(fn); return true; },
        emit(...args) {
            for (const fn of slots.slice()) fn(...args);
        },
        count() { return slots.length; }
    };
}

function cloneRect(rect) {
    if (!rect) return null;
    return { x: rect.x, y: rect.y, width: rect.width, height: rect.height };
}

function makeWindow(id, opts) {
    const o = opts || {};
    const win = {
        internalId: id, windowId: 0, deleted: false, normalWindow: true,
        skipTaskbar: false, dock: false, desktopWindow: false,
        dialog: false, utility: false, splash: false, tooltip: false,
        transient: false, modal: false, transientFor: null,
        fullScreen: false, minimized: false, hidden: false,
        maximizeMode: 0, maximized: false,
        output: o.output || {
            name: "eDP-1",
            geometry: { x: 0, y: 0, width: 1600, height: 900 }
        },
        desktops: o.desktops || [{ id: "d1" }],
        onAllDesktops: o.onAllDesktops === true,
        frameGeometry: Object.assign(
            { x: 0, y: 0, width: 800, height: 600 }, o.geometry || {}
        ),
        noBorder: o.noBorder === true,
        closed: signal(), minimizedChanged: signal(), fullScreenChanged: signal(),
        maximizedChanged: signal(), desktopsChanged: signal(),
        desktopChanged: signal(), outputChanged: signal(),
        skipTaskbarChanged: signal(), hiddenChanged: signal(),
        transientChanged: signal(), modalChanged: signal(),
        closedFlag: false, maximizeCalls: [], closeCalls: 0,
        setMaximize: function(v, h) {
            this.maximizeCalls.push([v, h]);
            this.maximizeMode = (v && h) ? 3 : (v ? 1 : (h ? 2 : 0));
        },
        closeWindow: function() {
            this.closedFlag = true;
            this.closeCalls += 1;
        }
    };
    if (o.fields) Object.assign(win, o.fields);
    return win;
}

function makeWorkspace(windows, opts) {
    const o = opts || {};
    const ws = {
        currentDesktop: o.currentDesktop || { id: "d1" },
        desktops: o.desktops || [{ id: "d1" }],
        windowList: () => windows,
        stackingOrder: windows,
        clientArea: o.clientArea || ((option, win) => {
            if (win && win.output && win.output.geometry)
                return win.output.geometry;
            return { x: 0, y: 0, width: 1600, height: 900 };
        }),
        currentDesktopForScreen: o.currentDesktopForScreen
            || (() => ws.currentDesktop),
        activeWindow: windows.length ? windows[0] : null,
        windowAdded: signal(), windowRemoved: signal(), windowActivated: signal(),
        currentDesktopChanged: signal(), desktopsChanged: signal(),
        screensChanged: signal(), screenOrderChanged: signal(),
        virtualScreenGeometryChanged: signal()
    };
    if (o.fields) Object.assign(ws, o.fields);
    if (o.omit) {
        for (const key of o.omit) delete ws[key];
    }
    return ws;
}

function loadHandheld(touch, tiling, context) {
    const template = fs.readFileSync(HANDHELD_PATH, "utf8")
        .replaceAll("__TOUCH_MODE__", touch ? "true" : "false")
        .replaceAll("__TILING_ENABLED__", tiling ? "true" : "false");
    const ctx = Object.assign({
        workspace: null,
        KWin: { MaximizeArea: 2 },
        console: { info() {}, warn() {}, error() {} },
        QTimer: undefined
    }, context || {});
    vm.runInNewContext(template, ctx);
    return ctx;
}

function geoms(windows) {
    const result = {};
    for (const win of windows)
        result[win.internalId] = cloneRect(win.frameGeometry);
    return result;
}

function makeReentrantWindow(id, opts) {
    const win = makeWindow(id, opts);
    let geom = cloneRect(win.frameGeometry);
    let assignments = 0;
    Object.defineProperty(win, "frameGeometry", {
        configurable: true,
        get() { return cloneRect(geom); },
        set(value) {
            assignments += 1;
            win._assignments = assignments;
            geom = cloneRect(value);
            win.outputChanged.emit();
        }
    });
    win._assignments = 0;
    win._geom = () => cloneRect(geom);
    return win;
}

function makeFakeTimerClass() {
    class FakeQTimer {
        constructor() {
            FakeQTimer.instances.push(this);
            this.interval = 0;
            this.singleShot = false;
            this.started = 0;
            this.stopped = 0;
            this.active = false;
            this._callback = null;
            this.timeout = {
                connect: (fn) => { this._callback = fn; return true; }
            };
        }
        start() { this.started += 1; this.active = true; }
        stop() { this.stopped += 1; this.active = false; }
        fire() {
            this.active = false;
            if (this._callback) this._callback();
        }
    }
    FakeQTimer.instances = [];
    return FakeQTimer;
}
"""


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def run_node(body: str) -> dict:
    node = _node()
    prelude = HARNESS.replace(
        "__HANDHELD_PATH__", json.dumps(str(HANDHELD_JS))
    ).replace(
        "__WINDOW_CONTROL_PATH__", json.dumps(str(WINDOW_CONTROL_JS))
    )
    result = subprocess.run(
        [node, "-e", prelude + "\n" + body],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def run_window_control_extra(action: str, setup_js: str) -> dict:
    body = f"""
const logs = [];
const target = (() => {{
{setup_js}
}})();
const code = fs.readFileSync(WINDOW_CONTROL_PATH, "utf8")
    .replaceAll("__ACTION__", {json.dumps(action)});
const ctx = target.context || {{
    workspace: {{ activeWindow: target.win || null }},
    console: {{ info: (line) => logs.push(String(line)) }}
}};
if (!ctx.console)
    ctx.console = {{ info: (line) => logs.push(String(line)) }};
const captured = [];
ctx.__pushLog = (line) => captured.push(String(line));
if (ctx.console && typeof ctx.console.info === "function") {{
    const original = ctx.console.info;
    ctx.console.info = (line) => {{ captured.push(String(line)); original(line); }};
}}
let error = null;
try {{
    vm.runInNewContext(code, ctx);
}} catch (caught) {{
    error = String(caught && caught.stack || caught);
}}
out({{ error, logs: captured, win: target.win || null, extra: target.extra || null }});
"""
    payload = run_node(body)
    payload["logs"] = payload["logs"] or []
    return payload


def test_placeholders_and_syntax_are_preserved() -> None:
    main_source = HANDHELD_JS.read_text(encoding="utf-8")
    control_source = WINDOW_CONTROL_JS.read_text(encoding="utf-8")
    assert "var TOUCH_MODE = __TOUCH_MODE__;" in main_source
    assert "var TILING_ENABLED = __TILING_ENABLED__;" in main_source
    assert 'var action = "__ACTION__";' in control_source

    node = _node()
    for path in (HANDHELD_JS, WINDOW_CONTROL_JS):
        result = subprocess.run(
            [node, "--check", str(path)],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        assert result.returncode == 0, result.stderr


def test_touch_mode_only_touches_normal_windows_and_restores() -> None:
    payload = run_node(r"""
const normal1 = makeWindow("n1");
const normal2 = makeWindow("n2");
const dock = makeWindow("dock", { fields: { dock: true } });
const desktop = makeWindow("desk", { fields: { desktopWindow: true }, noBorder: true });
const skip = makeWindow("skip", { fields: { skipTaskbar: true } });
const deleted = makeWindow("gone", { fields: { deleted: true } });
const dialog = makeWindow("dialog", { fields: { normalWindow: false, dialog: true } });
const windows = [normal1, normal2, dock, desktop, skip, deleted, dialog];
const workspace = makeWorkspace(windows);
const ctxOn = loadHandheld(true, false, { workspace });

const addedNormal = makeWindow("n3");
const addedDock = makeWindow("dock2", { fields: { dock: true } });
windows.push(addedNormal, addedDock);
workspace.windowAdded.emit(addedNormal);
workspace.windowAdded.emit(addedDock);
const onState = {
    normal1: normal1.noBorder, normal2: normal2.noBorder,
    dock: dock.noBorder, desktop: desktop.noBorder,
    skip: skip.noBorder, deleted: deleted.noBorder,
    dialog: dialog.noBorder, addedNormal: addedNormal.noBorder,
    addedDock: addedDock.noBorder
};

const workspaceOff = makeWorkspace(windows);
const ctxOff = loadHandheld(false, false, { workspace: workspaceOff });
const addedOnOff = makeWindow("n4");
windows.push(addedOnOff);
workspaceOff.windowAdded.emit(addedOnOff);
const offState = {
    normal1: normal1.noBorder, normal2: normal2.noBorder,
    addedNormal: addedNormal.noBorder, addedOnOff: addedOnOff.noBorder,
    dock: dock.noBorder, desktop: desktop.noBorder,
    skip: skip.noBorder, deleted: deleted.noBorder,
    dialog: dialog.noBorder, addedDock: addedDock.noBorder
};
out({ onState, offState, watched: Object.keys(ctxOff.watched) });
""")
    assert payload["onState"] == {
        "normal1": True, "normal2": True, "addedNormal": True,
        "dock": False, "desktop": True, "skip": False,
        "deleted": False, "dialog": False, "addedDock": False,
    }
    assert payload["offState"] == {
        "normal1": False, "normal2": False, "addedNormal": False,
        "addedOnOff": False, "dock": False, "desktop": True,
        "skip": False, "deleted": False, "dialog": False,
        "addedDock": False,
    }
    assert "n4" in payload["watched"]
    assert "dock2" in payload["watched"]


def test_dwindle_four_windows_horizontal_and_portrait_orientation() -> None:
    payload = run_node(r"""
const windows = [];
const workspace = makeWorkspace(windows, {
    clientArea: () => ({ x: 0, y: 0, width: 1600, height: 900 })
});
const w1 = makeWindow("w1", { geometry: { x: 11, y: 12, width: 100, height: 100 } });
windows.push(w1);
const ctx = loadHandheld(false, true, { workspace });
const one = geoms(windows);

const w2 = makeWindow("w2", { geometry: { x: 21, y: 22, width: 100, height: 100 } });
windows.push(w2);
workspace.windowAdded.emit(w2);
const two = geoms(windows);

const w3 = makeWindow("w3", { geometry: { x: 31, y: 32, width: 100, height: 100 } });
windows.push(w3);
workspace.windowAdded.emit(w3);
const three = geoms(windows);

const w4 = makeWindow("w4", { geometry: { x: 41, y: 42, width: 100, height: 100 } });
windows.push(w4);
workspace.windowAdded.emit(w4);
const four = geoms(windows);

const portraitWindows = [];
const portraitWs = makeWorkspace(portraitWindows, {
    clientArea: () => ({ x: 0, y: 0, width: 800, height: 1200 })
});
const p1 = makeWindow("p1", { geometry: { x: 0, y: 0, width: 100, height: 100 } });
portraitWindows.push(p1);
const portraitCtx = loadHandheld(false, true, { workspace: portraitWs });
const portraitOne = geoms(portraitWindows);
const p2 = makeWindow("p2", { geometry: { x: 3, y: 4, width: 100, height: 100 } });
portraitWindows.push(p2);
portraitWs.windowAdded.emit(p2);
const portraitTwo = geoms(portraitWindows);
const p3 = makeWindow("p3", { geometry: { x: 5, y: 6, width: 100, height: 100 } });
portraitWindows.push(p3);
portraitWs.windowAdded.emit(p3);
const portraitThree = geoms(portraitWindows);
out({ one, two, three, four, portraitOne, portraitTwo, portraitThree });
""")
    tile = {"x": 8, "y": 8, "width": 1584, "height": 884}
    assert payload["one"]["w1"] == tile
    assert payload["two"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 884},
    }
    assert payload["three"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 438},
        "w3": {"x": 804, "y": 454, "width": 788, "height": 438},
    }
    assert payload["four"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 438},
        "w3": {"x": 804, "y": 454, "width": 390, "height": 438},
        "w4": {"x": 1202, "y": 454, "width": 390, "height": 438},
    }
    assert payload["portraitOne"]["p1"] == {
        "x": 8, "y": 8, "width": 784, "height": 1184
    }
    assert payload["portraitTwo"] == {
        "p1": {"x": 8, "y": 8, "width": 784, "height": 588},
        "p2": {"x": 8, "y": 604, "width": 784, "height": 588},
    }
    assert payload["portraitThree"] == {
        "p1": {"x": 8, "y": 8, "width": 784, "height": 588},
        "p2": {"x": 8, "y": 604, "width": 388, "height": 588},
        "p3": {"x": 404, "y": 604, "width": 388, "height": 588},
    }


def test_reflow_on_close_minimize_fullscreen_and_restore() -> None:
    payload = run_node(r"""
const w1 = makeWindow("w1");
const w2 = makeWindow("w2");
const w3 = makeWindow("w3");
const windows = [w1, w2, w3];
const workspace = makeWorkspace(windows);
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);

w2.minimized = true;
w2.minimizedChanged.emit();
const minimized = geoms(windows);

w2.minimized = false;
w2.minimizedChanged.emit();
const unminimized = geoms(windows);

w1.frameGeometry = { x: 0, y: 0, width: 1600, height: 900 };
w1.fullScreen = true;
w1.fullScreenChanged.emit();
const fullscreen = geoms(windows);
const w1FullscreenGeom = cloneRect(w1.frameGeometry);

w1.fullScreen = false;
w1.frameGeometry = { x: 8, y: 8, width: 788, height: 884 };
w1.fullScreenChanged.emit();
const unfullscreen = geoms(windows);

windows.splice(windows.indexOf(w3), 1);
w3.closed.emit();
workspace.windowRemoved.emit(w3);
const closed = geoms(windows);
const watchedAfterClose = Object.keys(ctx.watched);
out({
    initial, minimized, unminimized, fullscreen, w1FullscreenGeom,
    unfullscreen, closed, watchedAfterClose
});
""")
    assert payload["initial"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 438},
        "w3": {"x": 804, "y": 454, "width": 788, "height": 438},
    }
    assert payload["minimized"]["w1"] == {
        "x": 8, "y": 8, "width": 788, "height": 884
    }
    assert payload["minimized"]["w3"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["minimized"]["w2"] == payload["initial"]["w2"]
    unmin = payload["unminimized"]
    assert unmin["w1"] == payload["initial"]["w1"]
    assert {unmin["w2"]["x"], unmin["w3"]["x"]} == {804}
    assert sorted([unmin["w2"]["y"], unmin["w3"]["y"]]) == [8, 454]
    assert unmin["w2"]["width"] == unmin["w3"]["width"] == 788
    assert unmin["w2"]["height"] == unmin["w3"]["height"] == 438

    assert payload["w1FullscreenGeom"] == {
        "x": 0, "y": 0, "width": 1600, "height": 900
    }
    assert payload["fullscreen"]["w1"] == payload["w1FullscreenGeom"]
    assert payload["fullscreen"]["w2"]["width"] == 1584
    assert payload["fullscreen"]["w3"]["width"] == 1584
    assert payload["fullscreen"]["w2"]["height"] == 438
    assert payload["fullscreen"]["w3"]["height"] == 438
    assert sorted([
        payload["fullscreen"]["w2"]["y"],
        payload["fullscreen"]["w3"]["y"],
    ]) == [8, 454]

    unfull = payload["unfullscreen"]
    assert set(unfull) == {"w1", "w2", "w3"}
    for key, rect in unfull.items():
        assert rect["width"] >= 1 and rect["height"] >= 1, key
        assert rect["x"] >= 8 and rect["y"] >= 8, key
        assert rect["x"] + rect["width"] <= 1592, key
        assert rect["y"] + rect["height"] <= 892, key

    assert payload["closed"]["w1"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["closed"]["w2"] == {
        "x": 8, "y": 8, "width": 788, "height": 884
    }
    assert "w3" not in payload["watchedAfterClose"]


def test_maximize_leaves_tree_and_restore_reinserts_without_fighting_kwin() -> None:
    payload = run_node(r"""
const w1 = makeWindow("w1");
const w2 = makeWindow("w2");
const windows = [w1, w2];
const workspace = makeWorkspace(windows);
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);

w1.maximizeMode = 3;
w1.frameGeometry = { x: 0, y: 0, width: 1600, height: 900 };
w1.maximizedChanged.emit();
const max3 = geoms(windows);

w1.maximizeMode = 0;
w1.frameGeometry = { x: 8, y: 8, width: 788, height: 884 };
w1.maximizedChanged.emit();
const restored = geoms(windows);

w1.maximizeMode = 1;
w1.frameGeometry = { x: 0, y: 8, width: 1600, height: 442 };
w1.maximizedChanged.emit();
const max1 = geoms(windows);

w1.maximizeMode = 2;
w1.frameGeometry = { x: 8, y: 0, width: 792, height: 900 };
w1.maximizedChanged.emit();
const max2 = geoms(windows);

w1.maximizeMode = 0;
w1.frameGeometry = { x: 8, y: 8, width: 788, height: 884 };
w1.maximizedChanged.emit();
const restoredAgain = geoms(windows);

const w3 = makeWindow("w3", {
    fields: { maximizeMode: 3 },
    geometry: { x: 0, y: 0, width: 1600, height: 900 }
});
windows.push(w3);
workspace.windowAdded.emit(w3);
const withMaximizedAdded = geoms(windows);

w3.maximizeMode = 0;
w3.frameGeometry = { x: 8, y: 8, width: 500, height: 500 };
w3.maximizedChanged.emit();
const afterRestoreAdded = geoms(windows);

out({
    initial, max3, restored, max1, max2, restoredAgain,
    withMaximizedAdded, afterRestoreAdded,
    maximizeCalls: [w1.maximizeCalls, w2.maximizeCalls, w3.maximizeCalls]
});
""")
    assert payload["initial"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 884},
    }
    assert payload["max3"]["w1"] == {
        "x": 0, "y": 0, "width": 1600, "height": 900
    }
    assert payload["max3"]["w2"] == {
        "x": 8, "y": 8, "width": 1584, "height": 884
    }
    for phase in ("restored", "restoredAgain"):
        assert set(payload[phase]) == {"w1", "w2"}
        rects = list(payload[phase].values())
        assert rects[0] != rects[1]
        for rect in rects:
            assert rect["width"] >= 1 and rect["height"] >= 1
            assert rect["x"] >= 8 and rect["y"] >= 8
            assert rect["x"] + rect["width"] <= 1592
            assert rect["y"] + rect["height"] <= 892
    assert payload["max1"]["w1"] == {
        "x": 0, "y": 8, "width": 1600, "height": 442
    }
    assert payload["max1"]["w2"] == {
        "x": 8, "y": 8, "width": 1584, "height": 884
    }
    assert payload["max2"]["w1"] == {
        "x": 8, "y": 0, "width": 792, "height": 900
    }
    assert payload["max2"]["w2"] == {
        "x": 8, "y": 8, "width": 1584, "height": 884
    }
    assert payload["withMaximizedAdded"]["w3"] == {
        "x": 0, "y": 0, "width": 1600, "height": 900
    }
    assert payload["afterRestoreAdded"]["w3"]["width"] >= 1
    assert payload["afterRestoreAdded"]["w3"]["height"] >= 1
    assert payload["maximizeCalls"] == [[], [], []]


def test_transient_modal_and_special_windows_do_not_enter_layout() -> None:
    payload = run_node(r"""
const w1 = makeWindow("w1");
const transient = makeWindow("t1", {
    fields: { transient: true },
    geometry: { x: 30, y: 40, width: 300, height: 200 }
});
const modal = makeWindow("m1", {
    fields: { modal: true },
    geometry: { x: 50, y: 60, width: 320, height: 220 }
});
const dialog = makeWindow("d1", {
    fields: { dialog: true },
    geometry: { x: 70, y: 80, width: 340, height: 240 }
});
const dock = makeWindow("dock", {
    fields: { dock: true },
    geometry: { x: 90, y: 100, width: 360, height: 260 }
});
const deleted = makeWindow("gone", {
    fields: { deleted: true },
    geometry: { x: 110, y: 120, width: 380, height: 280 }
});
const windows = [w1, transient, modal, dialog, dock, deleted];
const workspace = makeWorkspace(windows);
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);
const layoutKeys = Object.keys(ctx.layouts);

transient.transient = false;
transient.transientChanged.emit();
const afterTransient = geoms(windows);

modal.modal = false;
modal.modalChanged.emit();
const afterModal = geoms(windows);

out({ initial, layoutKeys, afterTransient, afterModal });
""")
    assert payload["initial"]["w1"] == {
        "x": 8, "y": 8, "width": 1584, "height": 884
    }
    assert payload["initial"]["t1"] == {
        "x": 30, "y": 40, "width": 300, "height": 200
    }
    assert payload["initial"]["m1"] == {
        "x": 50, "y": 60, "width": 320, "height": 220
    }
    assert payload["initial"]["d1"] == {
        "x": 70, "y": 80, "width": 340, "height": 240
    }
    assert payload["initial"]["dock"] == {
        "x": 90, "y": 100, "width": 360, "height": 260
    }
    assert payload["initial"]["gone"] == {
        "x": 110, "y": 120, "width": 380, "height": 280
    }
    assert payload["layoutKeys"] == ["eDP-1|d1"]
    # Al dejar de ser transient/modal vuelven al mosaico sin tocar los demás.
    assert payload["afterTransient"]["w1"]["width"] == 788
    assert payload["afterTransient"]["t1"]["width"] == 788
    assert payload["afterModal"]["w1"]["width"] == 788
    assert payload["afterModal"]["t1"]["width"] == 788
    assert payload["afterModal"]["m1"]["width"] == 788
    for key in ("d1", "dock", "gone"):
        assert payload["afterModal"][key] == payload["initial"][key]


def test_multiple_desktops_tile_active_only_and_preserve_trees() -> None:
    payload = run_node(r"""
const d1 = { id: "d1" };
const d2 = { id: "d2" };
const d3 = { id: "d3" };
const w1 = makeWindow("w1", { desktops: [d1] });
const w2 = makeWindow("w2", { desktops: [d1] });
const w3 = makeWindow("w3", { desktops: [d2] });
const w4 = makeWindow("w4", { desktops: [d2] });
const windows = [w1, w2, w3, w4];
const current = { id: "d2" };
const workspace = makeWorkspace(windows, {
    currentDesktop: d1,
    desktops: [d1, d2, d3],
    currentDesktopForScreen: () => current
});
// Empezamos en d1 (el closure devuelve el objeto actual).
current.id = "d1";
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);
const keysInitial = Object.keys(ctx.layouts).sort();

current.id = "d2";
workspace.currentDesktopChanged.emit(d1, d2, null);
const onD2 = geoms(windows);
const keysOnD2 = Object.keys(ctx.layouts).sort();

current.id = "d3";
workspace.currentDesktopChanged.emit(d2, d3, null);
const onEmptyD3 = geoms(windows);
const keysOnEmptyD3 = Object.keys(ctx.layouts).sort();

current.id = "d1";
workspace.currentDesktopChanged.emit(d3, d1, null);

// Activamos w1 en d1 y añadimos w5: debe dividir w1, no la última hoja.
workspace.windowActivated.emit(w1);
const w5 = makeWindow("w5", { desktops: [d1] });
windows.push(w5);
workspace.windowAdded.emit(w5);
const splitActive = { w1: cloneRect(w1.frameGeometry), w5: cloneRect(w5.frameGeometry) };

// Cerrar las ventanas de d2 mientras d1 está activo poda ese árbol huérfano.
windows.splice(windows.indexOf(w3), 1);
windows.splice(windows.indexOf(w4), 1);
workspace.windowRemoved.emit(w3);
workspace.windowRemoved.emit(w4);
const keysAfterPrune = Object.keys(ctx.layouts).sort();

// Escritorio sin ventanas no rompe al cambiar.
current.id = "d3";
workspace.currentDesktopChanged.emit(d1, d3, null);
const keysAfterEmpty = Object.keys(ctx.layouts).sort();

out({
    initial, keysInitial, onD2, keysOnD2, onEmptyD3, keysOnEmptyD3,
    splitActive, keysAfterPrune, keysAfterEmpty
});
""")
    assert payload["initial"]["w1"] == {
        "x": 8, "y": 8, "width": 788, "height": 884
    }
    assert payload["initial"]["w2"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["initial"]["w3"] == {
        "x": 0, "y": 0, "width": 800, "height": 600
    }
    assert payload["initial"]["w4"] == {
        "x": 0, "y": 0, "width": 800, "height": 600
    }
    assert payload["keysInitial"] == ["eDP-1|d1"]

    on_d2 = payload["onD2"]
    assert on_d2["w1"] == payload["initial"]["w1"]
    assert on_d2["w2"] == payload["initial"]["w2"]
    assert on_d2["w3"] == {
        "x": 8, "y": 8, "width": 788, "height": 884
    }
    assert on_d2["w4"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["keysOnD2"] == ["eDP-1|d1", "eDP-1|d2"]
    assert payload["onEmptyD3"] == on_d2
    assert payload["keysOnEmptyD3"] == ["eDP-1|d1", "eDP-1|d2"]

    # w1 está a la izquierda (788x884): el split debe ser vertical.
    assert payload["splitActive"]["w5"]["x"] == 8
    assert payload["splitActive"]["w5"]["width"] == 788
    assert payload["splitActive"]["w5"]["height"] == 438
    assert payload["splitActive"]["w1"]["height"] == 438
    assert payload["keysAfterPrune"] == ["eDP-1|d1"]
    assert payload["keysAfterEmpty"] == ["eDP-1|d1"]


def test_multiple_outputs_negative_coordinates_and_all_desktops() -> None:
    payload = run_node(r"""
const leftOutput = { name: "HDMI-A-1", geometry: { x: -1280, y: 0, width: 1280, height: 720 } };
const mainOutput = { name: "eDP-1", geometry: { x: 0, y: 0, width: 1600, height: 900 } };
const w1 = makeWindow("w1", { output: mainOutput });
const w2 = makeWindow("w2", { output: mainOutput });
const w3 = makeWindow("w3", { output: leftOutput });
const w4 = makeWindow("w4", { output: leftOutput });
const windows = [w1, w2, w3];
const calls = [];
const workspace = makeWorkspace(windows, {
    clientArea: (option, win) => {
        calls.push({ option, id: win && win.internalId });
        if (option === 2 && win && win.output)
            return win.output.geometry;
        return { x: 0, y: 0, width: 0, height: 0 };
    }
});
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);
windows.push(w4);
workspace.windowAdded.emit(w4);
const withSecondLeft = geoms(windows);
workspace.screensChanged.emit();
workspace.screenOrderChanged.emit();
const afterScreensSignal = geoms(windows);
out({ initial, withSecondLeft, afterScreensSignal, calls });
""")
    assert payload["initial"]["w1"] == {
        "x": 8, "y": 8, "width": 788, "height": 884
    }
    assert payload["initial"]["w2"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["initial"]["w3"] == {
        "x": -1272, "y": 8, "width": 1264, "height": 704
    }
    assert payload["withSecondLeft"]["w3"] == {
        "x": -1272, "y": 8, "width": 628, "height": 704
    }
    assert payload["withSecondLeft"]["w4"] == {
        "x": -636, "y": 8, "width": 628, "height": 704
    }
    assert payload["afterScreensSignal"] == payload["withSecondLeft"]
    assert payload["calls"]
    assert all(call["option"] == 2 for call in payload["calls"])


def test_client_area_fallbacks_and_missing_enum() -> None:
    payload = run_node(r"""
function scenario(outputGeometry, clientAreaImpl, extraContext, workspaceFields) {
    const output = { name: "eDP-1", geometry: outputGeometry };
    const win = makeWindow("w", { output });
    const windows = [win];
    const calls = [];
    const workspace = makeWorkspace(windows, {
        clientArea: (option, target) => {
            calls.push({ option, id: target && target.internalId });
            return clientAreaImpl(option, target);
        },
        fields: workspaceFields || {}
    });
    const ctx = Object.assign({ workspace }, extraContext || {});
    loadHandheld(false, true, ctx);
    return { geom: cloneRect(win.frameGeometry), calls };
}

const throwing = scenario(
    { x: -1600, y: 0, width: 1280, height: 720 },
    () => { throw new Error("clientArea boom"); }
);
const invalid = scenario(
    { x: -1600, y: 0, width: 1280, height: 720 },
    () => ({ x: NaN, y: 0, width: 0, height: -10 })
);
const nullish = scenario(
    { x: 10, y: 20, width: 1000, height: 800 },
    () => null
);
const virtual = scenario(
    null,
    () => null,
    { KWin: undefined },
    {
        virtualScreenGeometry: { x: 0, y: 0, width: 1280, height: 720 },
        screens: []
    }
);
const hardFallback = scenario(
    { x: 0, y: 0, width: 0, height: 0 },
    () => null,
    { KWin: undefined },
    {
        virtualScreenGeometry: null,
        screens: []
    }
);
out({ throwing, invalid, nullish, virtual, hardFallback });
""")
    assert payload["throwing"]["geom"] == {
        "x": -1592, "y": 8, "width": 1264, "height": 704
    }
    assert payload["invalid"]["geom"] == {
        "x": -1592, "y": 8, "width": 1264, "height": 704
    }
    assert payload["nullish"]["geom"] == {
        "x": 18, "y": 28, "width": 984, "height": 784
    }
    assert payload["virtual"]["geom"] == {
        "x": 8, "y": 8, "width": 1264, "height": 704
    }
    assert payload["hardFallback"]["geom"] == {
        "x": 8, "y": 8, "width": 1904, "height": 1064
    }
    for name in ("throwing", "invalid", "nullish", "virtual", "hardFallback"):
        assert payload[name]["calls"][0] == {"option": 2, "id": "w"}


def test_tiny_geometries_stay_positive_and_inside_area() -> None:
    payload = run_node(r"""
const windows = [];
const workspace = makeWorkspace(windows, {
    clientArea: () => ({ x: -5, y: -7, width: 10, height: 10 })
});
const w1 = makeWindow("w1", { geometry: { x: 500, y: 500, width: 100, height: 100 } });
windows.push(w1);
loadHandheld(false, true, { workspace });
for (const id of ["w2", "w3"]) {
    const win = makeWindow(id, { geometry: { x: 500, y: 500, width: 100, height: 100 } });
    windows.push(win);
    workspace.windowAdded.emit(win);
}
const tiny = {
    w1: cloneRect(w1.frameGeometry),
    w2: cloneRect(windows[1].frameGeometry),
    w3: cloneRect(windows[2].frameGeometry)
};

const pairWindows = [];
const pairWs = makeWorkspace(pairWindows, {
    clientArea: () => ({ x: -5, y: -7, width: 1, height: 1 })
});
const p1 = makeWindow("p1", { geometry: { x: 9, y: 9, width: 50, height: 50 } });
const p2 = makeWindow("p2", { geometry: { x: 9, y: 9, width: 50, height: 50 } });
pairWindows.push(p1, p2);
loadHandheld(false, true, { workspace: pairWs });
const onePixel = {
    p1: cloneRect(p1.frameGeometry),
    p2: cloneRect(p2.frameGeometry)
};

const fracWindows = [];
const fracWs = makeWorkspace(fracWindows, {
    clientArea: () => ({ x: -10.4, y: -20.6, width: 100.8, height: 50.2 })
});
const f1 = makeWindow("f1", { geometry: { x: 0, y: 0, width: 5, height: 5 } });
fracWindows.push(f1);
loadHandheld(false, true, { workspace: fracWs });
out({ tiny, onePixel, fractional: cloneRect(f1.frameGeometry) });
""")
    for key, rect in payload["tiny"].items():
        assert rect["width"] >= 1 and rect["height"] >= 1, key
        for value in rect.values():
            assert isinstance(value, int), key
        assert -5 <= rect["x"] and rect["x"] + rect["width"] <= 5, key
        assert -7 <= rect["y"] and rect["y"] + rect["height"] <= 3, key
    for key, rect in payload["onePixel"].items():
        assert rect == {"x": -5, "y": -7, "width": 1, "height": 1}, key
    frac = payload["fractional"]
    assert frac["width"] >= 1 and frac["height"] >= 1
    assert isinstance(frac["x"], int) and isinstance(frac["y"], int)


def test_qtimer_debounce_reuse_and_missing_fallback() -> None:
    payload = run_node(r"""
const FakeQTimer = makeFakeTimerClass();
const windows = [];
const workspace = makeWorkspace(windows);
const w1 = makeWindow("w1", { geometry: { x: 3, y: 4, width: 50, height: 60 } });
const w2 = makeWindow("w2", { geometry: { x: 5, y: 6, width: 50, height: 60 } });
windows.push(w1, w2);
const ctx = loadHandheld(false, true, { workspace, QTimer: FakeQTimer });
const instancesAfterLoad = FakeQTimer.instances.length;

const w3 = makeWindow("w3", { geometry: { x: 11, y: 12, width: 123, height: 234 } });
windows.push(w3);
workspace.windowAdded.emit(w3);
const instancesAfterAdd = FakeQTimer.instances.length;
const beforeFire = cloneRect(w3.frameGeometry);
const timer = FakeQTimer.instances[0];
const startedAfterAdd = timer.started;
workspace.desktopsChanged.emit();
w1.outputChanged.emit();
const startedDebounced = timer.started;
const stoppedDebounced = timer.stopped;
timer.fire();
const afterFire = cloneRect(w3.frameGeometry);
const activeAfterFire = timer.active;

const w4 = makeWindow("w4", { geometry: { x: 21, y: 22, width: 123, height: 234 } });
windows.push(w4);
workspace.windowAdded.emit(w4);
const instancesAfterSecond = FakeQTimer.instances.length;
timer.fire();
const afterSecondFire = cloneRect(w4.frameGeometry);

class ThrowingTimer {
    constructor() {
        this.interval = 0;
        this.singleShot = false;
        this.timeout = { connect() { return true; } };
        this.started = 0;
    }
    start() { this.started += 1; throw new Error("start fallo"); }
    stop() {}
}
const throwWindows = [];
const throwWs = makeWorkspace(throwWindows);
const tw1 = makeWindow("tw1");
const tw2 = makeWindow("tw2");
throwWindows.push(tw1);
loadHandheld(false, true, { workspace: throwWs, QTimer: ThrowingTimer });
throwWindows.push(tw2);
throwWs.windowAdded.emit(tw2);
const throwingGeom = cloneRect(tw2.frameGeometry);

class NoTimeoutTimer {
    constructor() { this.interval = 0; this.singleShot = false; }
    start() {}
    stop() {}
}
const noTimeoutWindows = [];
const noTimeoutWs = makeWorkspace(noTimeoutWindows);
const nw1 = makeWindow("nw1");
const nw2 = makeWindow("nw2");
noTimeoutWindows.push(nw1);
loadHandheld(false, true, { workspace: noTimeoutWs, QTimer: NoTimeoutTimer });
noTimeoutWindows.push(nw2);
noTimeoutWs.windowAdded.emit(nw2);
const noTimeoutGeom = cloneRect(nw2.frameGeometry);

out({
    instancesAfterLoad, instancesAfterAdd, beforeFire, timerInterval: timer.interval,
    timerSingleShot: timer.singleShot, startedAfterAdd, startedDebounced,
    stoppedDebounced, afterFire, activeAfterFire, instancesAfterSecond,
    afterSecondFire, throwingGeom, noTimeoutGeom
});
""")
    assert payload["instancesAfterLoad"] == 0
    assert payload["instancesAfterAdd"] == 1
    assert payload["beforeFire"] == {
        "x": 11, "y": 12, "width": 123, "height": 234
    }
    assert payload["timerInterval"] == 40
    assert payload["timerSingleShot"] is True
    assert payload["startedAfterAdd"] == 1
    assert payload["startedDebounced"] == 3
    assert payload["stoppedDebounced"] >= 2
    assert payload["afterFire"]["x"] >= 8
    assert payload["afterFire"]["width"] >= 1
    assert payload["activeAfterFire"] is False
    assert payload["instancesAfterSecond"] == 1
    assert payload["afterSecondFire"]["width"] >= 1
    assert payload["throwingGeom"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["noTimeoutGeom"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }


def test_reentrant_geometry_signals_do_not_loop_and_sync_converges() -> None:
    payload = run_node(r"""
const windows = [];
const workspace = makeWorkspace(windows);
const w1 = makeReentrantWindow("w1");
const w2 = makeReentrantWindow("w2");
windows.push(w1, w2);
const ctx = loadHandheld(false, true, { workspace, QTimer: undefined });
out({
    keep: true,
    geoms: { w1: w1._geom(), w2: w2._geom() },
    assignments: { w1: w1._assignments, w2: w2._assignments }
});
""")
    assert payload["geoms"]["w1"] == {
        "x": 8, "y": 8, "width": 788, "height": 884
    }
    assert payload["geoms"]["w2"] == {
        "x": 804, "y": 8, "width": 788, "height": 884
    }
    assert payload["assignments"] == {"w1": 1, "w2": 1}

    payload_timer = run_node(r"""
const FakeQTimer = makeFakeTimerClass();
const windows = [];
const workspace = makeWorkspace(windows);
const w1 = makeReentrantWindow("w1");
const w2 = makeReentrantWindow("w2");
windows.push(w1, w2);
const ctx = loadHandheld(false, true, { workspace, QTimer: FakeQTimer });
const instances = FakeQTimer.instances.length;
const before = { w1: w1._assignments, w2: w2._assignments };
if (FakeQTimer.instances.length) FakeQTimer.instances[0].fire();
const after = { w1: w1._assignments, w2: w2._assignments };
const active = FakeQTimer.instances.length ? FakeQTimer.instances[0].active : false;
out({
    instances, before, after, active,
    geoms: { w1: w1._geom(), w2: w2._geom() }
});
""")
    assert payload_timer["instances"] == 1
    assert payload_timer["before"] == {"w1": 1, "w2": 1}
    assert payload_timer["after"] == {"w1": 1, "w2": 1}
    assert payload_timer["active"] is False
    assert payload_timer["geoms"]["w1"]["width"] == 788


def test_output_change_desktop_change_and_all_desktops_windows() -> None:
    payload = run_node(r"""
const mainOutput = { name: "eDP-1", geometry: { x: 0, y: 0, width: 1600, height: 900 } };
const leftOutput = { name: "HDMI-A-1", geometry: { x: -1280, y: 0, width: 1280, height: 720 } };
const d1 = { id: "d1" };
const d2 = { id: "d2" };
const current = { id: "d1" };
const w1 = makeWindow("w1", { output: mainOutput, desktops: [d1] });
const w2 = makeWindow("w2", { output: mainOutput, desktops: [d1] });
const windows = [w1, w2];
const workspace = makeWorkspace(windows, {
    currentDesktop: d1,
    desktops: [d1, d2],
    currentDesktopForScreen: () => current
});
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);

const w3 = makeWindow("w3", { output: leftOutput, desktops: [d1] });
windows.push(w3);
workspace.windowAdded.emit(w3);
const withLeft = geoms(windows);

w2.output = leftOutput;
w2.outputChanged.emit(leftOutput);
const movedLeft = geoms(windows);

w2.output = mainOutput;
w2.outputChanged.emit(leftOutput);
const movedBack = geoms(windows);

const w4 = makeWindow("w4", {
    output: mainOutput, desktops: [], onAllDesktops: true
});
windows.push(w4);
workspace.windowAdded.emit(w4);
const withAllDesktops = geoms(windows);

current.id = "d2";
workspace.currentDesktopChanged.emit(d1, d2, null);
const onD2 = geoms(windows);

current.id = "d1";
workspace.currentDesktopChanged.emit(d2, d1, null);
const backD1 = geoms(windows);

// Mover una ventana a d2 por propiedad debe sacarla del mosaico activo.
w1.desktops = [d2];
w1.desktopsChanged.emit();
const movedDesktop = geoms(windows);
const keys = Object.keys(ctx.layouts).sort();
out({
    initial, withLeft, movedLeft, movedBack, withAllDesktops,
    onD2, backD1, movedDesktop, keys
});
""")
    assert payload["initial"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 884},
    }
    assert payload["withLeft"]["w3"] == {
        "x": -1272, "y": 8, "width": 1264, "height": 704
    }
    assert payload["withLeft"]["w1"] == payload["initial"]["w1"]
    assert payload["withLeft"]["w2"] == payload["initial"]["w2"]
    assert payload["movedLeft"]["w1"] == {
        "x": 8, "y": 8, "width": 1584, "height": 884
    }
    assert payload["movedLeft"]["w3"] == {
        "x": -1272, "y": 8, "width": 628, "height": 704
    }
    assert payload["movedLeft"]["w2"] == {
        "x": -636, "y": 8, "width": 628, "height": 704
    }
    assert payload["movedBack"]["w1"] == payload["initial"]["w1"]
    assert payload["movedBack"]["w2"] == payload["initial"]["w2"]
    assert payload["movedBack"]["w3"] == {
        "x": -1272, "y": 8, "width": 1264, "height": 704
    }
    assert payload["onD2"]["w4"] == {
        "x": 8, "y": 8, "width": 1584, "height": 884
    }
    assert payload["onD2"]["w1"] == payload["withAllDesktops"]["w1"]
    assert payload["onD2"]["w2"] == payload["withAllDesktops"]["w2"]
    assert payload["backD1"] == payload["withAllDesktops"]
    assert payload["movedDesktop"]["w1"] == payload["withAllDesktops"]["w1"]
    assert "eDP-1|d1" in payload["keys"]
    assert "eDP-1|d2" in payload["keys"]


def test_workspace_without_window_list_or_per_screen_desktop_falls_back() -> None:
    payload = run_node(r"""
const windows = [];
const workspace = makeWorkspace(windows, {
    omit: ["windowList", "currentDesktopForScreen", "auxiliary"]
});
delete workspace.windowList;
delete workspace.currentDesktopForScreen;
const w1 = makeWindow("w1");
const w2 = makeWindow("w2");
windows.push(w1, w2);
const ctx = loadHandheld(false, true, { workspace });
const initial = geoms(windows);

// Sin windowAdded/windowRemoved tampoco debe fallar el arranque.
const bareWindows = [makeWindow("b1")];
const bareWs = { currentDesktop: { id: "d1" }, windowList: () => bareWindows,
    clientArea: () => ({ x: 0, y: 0, width: 800, height: 600 }) };
loadHandheld(false, true, { workspace: bareWs });
out({ initial, bare: cloneRect(bareWindows[0].frameGeometry) });
""")
    assert payload["initial"] == {
        "w1": {"x": 8, "y": 8, "width": 788, "height": 884},
        "w2": {"x": 804, "y": 8, "width": 788, "height": 884},
    }
    assert payload["bare"] == {
        "x": 8, "y": 8, "width": 784, "height": 584
    }


def test_window_control_handles_maximize_modes_and_fallbacks() -> None:
    for mode, expected_result, expected_call in [
        (0, "maximize", [True, True]),
        (1, "restore", [False, False]),
        (2, "restore", [False, False]),
        (3, "restore", [False, False]),
    ]:
        payload = run_window_control_extra(
            "maximize",
            f"""
return {{
    win: {{
        deleted: false, maximizeMode: {mode}, maximizeCalls: [],
        setMaximize: function(v, h) {{ this.maximizeCalls.push([v, h]); }}
    }}
}};
""",
        )
        assert payload["error"] is None
        assert payload["win"]["maximizeCalls"] == [expected_call]
        assert json.loads(payload["logs"][-1].split(":", 1)[1])["result"] == expected_result

    payload = run_window_control_extra(
        "maximize",
        """
const calls = [];
const win = {
    deleted: false, maximizeMode: 3,
    setMaximize: function() { throw new Error("boom"); }
};
return {
    win,
    extra: { calls },
    context: {
        workspace: {
            activeWindow: win,
            setMaximize: function(w, v, h) { calls.push([w === win, v, h]); }
        },
        console: { info: (line) => logs.push(String(line)) }
    }
};
""",
    )
    assert payload["error"] is None
    assert payload["extra"] == {"calls": [[True, False, False]]}
    assert json.loads(payload["logs"][-1].split(":", 1)[1])["result"] == "restore"

    payload = run_window_control_extra(
        "maximize",
        """
const calls = [];
const win = { deleted: false, maximizeMode: 0 };
return {
    win,
    extra: { calls },
    context: {
        workspace: {
            activeWindow: win,
            setMaximize: function(w, v, h) { calls.push([w === win, v, h]); }
        },
        console: { info: (line) => logs.push(String(line)) }
    }
};
""",
    )
    assert payload["error"] is None
    assert payload["extra"] == {"calls": [[True, True, True]]}
    assert json.loads(payload["logs"][-1].split(":", 1)[1])["result"] == "maximize"


def test_window_control_pins_to_all_desktops_and_unpins() -> None:
    pinned = run_window_control_extra(
        "pin",
        """
const win = {
    deleted: false, onAllDesktops: false, desktops: [{ id: "d1" }]
};
return { win };
""",
    )
    assert pinned["error"] is None
    assert pinned["win"]["onAllDesktops"] is True
    assert json.loads(pinned["logs"][-1].split(":", 1)[1])["result"] == "pin"

    unpinned = run_window_control_extra(
        "pin",
        """
const win = {
    deleted: false, onAllDesktops: true, desktops: []
};
return { win };
""",
    )
    assert unpinned["error"] is None
    assert unpinned["win"]["onAllDesktops"] is False
    assert json.loads(unpinned["logs"][-1].split(":", 1)[1])["result"] == "unpin"

    fallback_desktops = run_window_control_extra(
        "pin",
        """
const win = {
    deleted: false,
    get onAllDesktops() { return false; },
    set onAllDesktops(v) { throw new Error("solo lectura"); },
    desktops: [{ id: "d1" }]
};
return { win };
""",
    )
    assert fallback_desktops["error"] is None
    assert fallback_desktops["win"]["desktops"] == []
    assert json.loads(
        fallback_desktops["logs"][-1].split(":", 1)[1]
    )["result"] == "pin"

    fallback_slot = run_window_control_extra(
        "pin",
        """
const calls = [];
const win = {
    deleted: false,
    get onAllDesktops() { return false; },
    set onAllDesktops(v) { throw new Error("solo lectura"); },
    get desktops() { return [{ id: "d1" }]; },
    set desktops(v) { throw new Error("solo lectura"); }
};
return {
    win,
    extra: { calls },
    context: {
        workspace: {
            activeWindow: win,
            slotWindowOnAllDesktops() { calls.push(true); }
        },
        console: { info: (line) => logs.push(String(line)) }
    }
};
""",
    )
    assert fallback_slot["error"] is None
    assert fallback_slot["extra"] == {"calls": [True]}
    assert json.loads(
        fallback_slot["logs"][-1].split(":", 1)[1]
    )["result"] == "pin"


def test_window_control_secondary_fallbacks_and_no_exceptions() -> None:
    payload = run_node(r"""
function runControl(action, context, winForOutput) {
    const logs = [];
    const code = fs.readFileSync(WINDOW_CONTROL_PATH, "utf8")
        .replaceAll("__ACTION__", action);
    let error = null;
    try {
        vm.runInNewContext(code, context);
    } catch (caught) {
        error = String(caught && caught.stack || caught);
    }
    return { error, logs, win: winForOutput || null };
}

const outCases = {};

// Sin ventana activa / ventana eliminada / getters que lanzan.
for (const [name, ws] of Object.entries({
    none: { activeWindow: null },
    deletedThrows: { get activeWindow() { throw new Error("getter"); } },
    activeThrows: { get activeWindow() { return { get deleted() { throw new Error("deleted"); } }; } }
})) {
    const logs = [];
    outCases[name] = runControl("close", {
        workspace: ws,
        console: { info: (line) => logs.push(String(line)) }
    });
    outCases[name].logs = logs;
}

const deletedWin = {
    deleted: true, closedFlag: false,
    closeWindow() { this.closedFlag = true; }
};
outCases.deleted = runControl("close", {
    workspace: { activeWindow: deletedWin },
    console: { info: () => {} }
});
outCases.deleted.win = { closedFlag: deletedWin.closedFlag };

// closeWindow lanza -> usa close; sin closeWindow -> usa close; sin ninguno.
const closeThrows = {
    deleted: false, closedFlag: false, closeFlag: false,
    closeWindow() { throw new Error("close fallo"); },
    close() { this.closeFlag = true; }
};
outCases.closeThrows = runControl("close", {
    workspace: { activeWindow: closeThrows },
    console: { info: () => {} }
});
outCases.closeThrows.win = { closeFlag: closeThrows.closeFlag };

const closeFallback = {
    deleted: false, closeFlag: false,
    close() { this.closeFlag = true; }
};
outCases.closeFallback = runControl("close", {
    workspace: { activeWindow: closeFallback },
    console: { info: () => {} }
});
outCases.closeFallback.win = { closeFlag: closeFallback.closeFlag };

const closeMissing = { deleted: false };
const closeMissingLogs = [];
outCases.closeMissing = runControl("close", {
    workspace: { activeWindow: closeMissing },
    console: { info: (line) => closeMissingLogs.push(String(line)) }
});
outCases.closeMissing.logs = closeMissingLogs;

// minimize con setter que lanza -> setMinimized.
const minThrows = {
    deleted: false,
    set minimized(v) { throw new Error("min fallo"); },
    setMinimizedFlag: false,
    setMinimized(v) { this.setMinimizedFlag = v === true; }
};
outCases.minThrows = runControl("minimize", {
    workspace: { activeWindow: minThrows },
    console: { info: () => {} }
});
outCases.minThrows.win = { setMinimizedFlag: minThrows.setMinimizedFlag };

// maximize sin setMaximize en ventana -> workspace.setMaximize -> slotWindowMaximize.
const wsCalls = [];
const noWinMethod = { deleted: false, maximizeMode: 0 };
outCases.wsMaximize = runControl("maximize", {
    workspace: {
        activeWindow: noWinMethod,
        setMaximize(w, v, h) { wsCalls.push([w === noWinMethod, v, h]); }
    },
    console: { info: () => {} }
});
outCases.wsMaximize.calls = wsCalls;

let slotCalls = 0;
const onlySlot = { deleted: false, maximizeMode: 3 };
outCases.slotMaximize = runControl("maximize", {
    workspace: {
        activeWindow: onlySlot,
        slotWindowMaximize() { slotCalls += 1; }
    },
    console: { info: () => {} }
});
outCases.slotMaximize.slotCalls = slotCalls;

// Sin workspace, sin console y con console.info que lanza.
outCases.noWorkspace = runControl("minimize", {});
outCases.consoleThrows = runControl("minimize", {
    workspace: { activeWindow: { deleted: false, minimized: false } },
    console: { info() { throw new Error("log fallo"); } }
});
outCases.invalidAction = runControl("inventada", {
    workspace: { activeWindow: { deleted: false, minimized: false } },
    console: { info: () => {} }
});

out(outCases);
""")
    assert all(case["error"] is None for case in payload.values())
    assert payload["none"]["win"] is None
    assert payload["deleted"]["win"]["closedFlag"] is False
    assert payload["closeThrows"]["win"]["closeFlag"] is True
    assert payload["closeFallback"]["win"]["closeFlag"] is True
    assert payload["closeMissing"]["logs"][-1].endswith('"result":"none"}')
    assert payload["minThrows"]["win"]["setMinimizedFlag"] is True
    assert payload["wsMaximize"]["calls"] == [[True, True, True]]
    assert payload["slotMaximize"]["slotCalls"] == 1

    # Verifica el resultado registrado en los logs cuando existe consola.
    maximize_fallback = run_window_control_extra(
        "maximize",
        """
const win = { deleted: false, maximizeMode: 3 };
let workspaceCalled = false;
return {
    win,
    context: {
        workspace: {
            activeWindow: win,
            setMaximize(w, v, h) { workspaceCalled = (w === win && v === false && h === false); }
        },
        console: { info: (line) => logs.push(String(line)) }
    },
    workspaceCalled: () => workspaceCalled
};
""",
    )
    assert maximize_fallback["error"] is None
    assert json.loads(
        maximize_fallback["logs"][-1].split(":", 1)[1]
    )["result"] == "restore"
