"""El puente de KWin avisa cuando una ventana cambia de escritorio.

En Plasma 6 la señal de la ventana es `desktopsChanged`; las antiguas
`desktopChanged` y `onAllDesktopsChanged` ya no existen.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

MAIN_JS = (
    Path(__file__).resolve().parents[1]
    / "integration/kwin/kabutodesktops/contents/code/main.js"
)

HARNESS = """
const fs = require("node:fs");
const vm = require("node:vm");
const timers = [];
class FakeTimer {
    constructor() {
        this.interval = 0; this.singleShot = true; this._cb = null; this._on = false; timers.push(this);
        this.timeout = { connect: (cb) => { this._cb = cb; } };
    }
    start() { this._on = true; }
    stop() { this._on = false; }
    tick() { if (this._on && this._cb) this._cb(); }
}
function tickAll() { for (const t of timers.slice()) t.tick(); }
const signal = () => {
    const slots = [];
    return { connect: (f) => slots.push(f), emit: (...args) => slots.forEach((f) => f(...args)) };
};
const [one, two] = [{ id: "uno", name: "1" }, { id: "dos", name: "2" }];
const moved = { desktopsChanged: signal(), desktops: [one], caption: "fondo" };
let calls = 0;
const context = {
    workspace: {
        stackingOrder: [moved],
        desktops: [one, two],
        currentDesktop: one,
        activeWindow: null,
    },
    callDBus: () => { calls += 1; },
    print: () => {},
    QTimer: FakeTimer,
};
vm.runInNewContext(fs.readFileSync(process.argv[1], "utf8"), context);
const before = calls;
moved.desktops = [two];
moved.desktopsChanged.emit();
// El cambio entra por el temporizador trailing de 70 ms: sin tick no
// hay push todavía, y con tick llega exactamente uno.
const afterEmit = calls;
tickAll();
console.log(JSON.stringify({ before, after: calls, afterEmit }));
"""


def test_moving_a_background_window_publishes_the_new_state() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", HARNESS, str(MAIN_JS)],
        capture_output=True,
        text=True,
        check=True,
    )
    counts = json.loads(result.stdout)

    assert counts["afterEmit"] == counts["before"]
    assert counts["after"] > counts["before"]


def test_shell_focus_falls_back_to_the_last_normal_window() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", SHELL_FOCUS_HARNESS, str(MAIN_JS)],
        capture_output=True,
        text=True,
        check=True,
    )
    payload = json.loads(result.stdout)

    first = payload["shellFocus"]
    assert first["active"]["class"] == "app-uno.desktop"
    assert first["active"]["caption"] == "Uno"
    active_rows = [row for row in first["windows"] if row["active"]]
    assert [row["uuid"] for row in active_rows] == ["w1"]

    second = payload["shellFocusAfterTwo"]
    assert second["active"]["class"] == "app-dos.desktop"
    active_rows = [row for row in second["windows"] if row["active"]]
    assert [row["uuid"] for row in active_rows] == ["two"]
    assert payload["sawTooltip"] is False


def test_virtual_keyboard_is_raised_above_shell_overlays() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", INPUT_METHOD_STACK_HARNESS, str(MAIN_JS)],
        capture_output=True,
        text=True,
        check=True,
    )
    payload = json.loads(result.stdout)

    assert payload["hiddenRaised"] == []
    assert payload["shownRaised"] == ["port"]
    assert payload["afterLateMenu"] == ["port", "port"]
    assert payload["topId"] == "port"
    script = MAIN_JS.read_text(encoding="utf-8")
    assert "function raiseInputMethodWindows()" in script
    assert "win.inputMethod === true" in script
    assert 'workspace.raiseWindow(inputs[j])' in script
    assert 'onConnect(workspace, "stackingOrderChanged", raiseInputMethodWindows)' in script


INPUT_METHOD_STACK_HARNESS = """
const fs = require("node:fs");
const vm = require("node:vm");
class FakeTimer {
    constructor() {
        this.interval = 0; this.singleShot = true; this._cb = null; this._on = false;
        this.timeout = { connect: (cb) => { this._cb = cb; } };
    }
    start() { this._on = true; }
    stop() { this._on = false; }
}
const signal = () => {
    const slots = [];
    return {
        connect: (f) => slots.push(f),
        emit: (...args) => slots.forEach((f) => f(...args)),
    };
};
const desktop = { id: "uno", name: "1" };
const output = { name: "eDP-1", geometry: { x: 0, y: 0, width: 1920, height: 1080 } };
function makeWindow(id, cls, extra) {
    return Object.assign({
        internalId: id, deleted: false, normalWindow: true, skipTaskbar: false,
        desktopWindow: false, dock: false, desktopFileName: cls,
        resourceClass: cls, resourceName: cls, caption: id,
        frameGeometry: { x: 0, y: 0, width: 960, height: 1080 },
        output, desktops: [desktop], onAllDesktops: false, active: false,
        hidden: false, inputMethod: false,
        desktopsChanged: signal(), desktopChanged: signal(),
        skipTaskbarChanged: signal(), outputChanged: signal(),
        onAllDesktopsChanged: signal(), captionChanged: signal(),
        frameGeometryChanged: signal(), geometryChanged: signal(),
        moveResizedChanged: signal(), minimizedChanged: signal(),
        maximizedChanged: signal(), fullScreenChanged: signal(),
        activeChanged: signal(), hiddenChanged: signal(), windowShown: signal(),
    }, extra || {});
}
const app = makeWindow("app", "app.desktop");
const keyboard = makeWindow("port", "plasma-keyboard", {
    normalWindow: false, inputMethod: true, hidden: true,
});
const menu = makeWindow("menu", "quickshell", {
    normalWindow: false,
});
const raised = [];
const workspace = {
    stackingOrder: [app, keyboard, menu],
    desktops: [desktop],
    screens: [output],
    currentDesktop: desktop,
    currentDesktopForScreen: () => desktop,
    activeWindow: menu,
    raiseWindow: (win) => {
        raised.push(win.internalId);
        const index = workspace.stackingOrder.indexOf(win);
        if (index >= 0)
            workspace.stackingOrder.splice(index, 1);
        workspace.stackingOrder.push(win);
    },
    clientAdded: signal(), windowAdded: signal(), clientRemoved: signal(),
    windowRemoved: signal(), currentDesktopChanged: signal(),
    desktopsChanged: signal(), windowActivated: signal(),
    clientActivated: signal(), activeWindowChanged: signal(),
    activeOutputChanged: signal(), stackingOrderChanged: signal(),
};
const context = {
    workspace,
    callDBus: () => {},
    print: () => {},
    QTimer: FakeTimer,
};
vm.runInNewContext(fs.readFileSync(process.argv[1], "utf8"), context);
// Oculto: no debe elevarse.
const hiddenRaised = raised.slice();
keyboard.hidden = false;
keyboard.hiddenChanged.emit();
const shownRaised = raised.slice();
// Si un menú se añade después del teclado, se vuelve a elevar el teclado.
const lateMenu = makeWindow("menu2", "quickshell", { normalWindow: false });
workspace.stackingOrder.push(lateMenu);
workspace.windowAdded.emit(lateMenu);
const afterLateMenu = raised.slice();
const topId = workspace.stackingOrder[workspace.stackingOrder.length - 1].internalId;
console.log(JSON.stringify({ hiddenRaised, shownRaised, afterLateMenu, topId }));
"""


PINNED_WINDOW_HARNESS = """
const fs = require("node:fs");
const vm = require("node:vm");
const timers = [];
class FakeTimer {
    constructor() {
        this.interval = 0; this.singleShot = true; this._cb = null; this._on = false; timers.push(this);
        this.timeout = { connect: (cb) => { this._cb = cb; } };
    }
    start() { this._on = true; }
    stop() { this._on = false; }
    tick() { if (this._on && this._cb) this._cb(); }
}
function tickAll() { for (const t of timers.slice()) t.tick(); }
const signal = () => {
    const slots = [];
    return {
        connect: (f) => slots.push(f),
        emit: (...args) => slots.forEach((f) => f(...args)),
    };
};
const desktop = { id: "uno", name: "1" };
const output = { name: "eDP-1", geometry: { x: 0, y: 0, width: 1920, height: 1080 } };
function makeWindow(id, pinned) {
    return {
        internalId: id, deleted: false, normalWindow: true, skipTaskbar: false,
        desktopWindow: false, dock: false, desktopFileName: id + ".desktop",
        resourceClass: id, resourceName: id, caption: id, pid: 1234,
        frameGeometry: { x: 0, y: 0, width: 800, height: 600 },
        output, desktops: pinned ? [] : [desktop], onAllDesktops: pinned,
        active: false,
        desktopsChanged: signal(), desktopChanged: signal(),
        skipTaskbarChanged: signal(), outputChanged: signal(),
        onAllDesktopsChanged: signal(), captionChanged: signal(),
        frameGeometryChanged: signal(), geometryChanged: signal(),
        moveResizedChanged: signal(), minimizedChanged: signal(),
        maximizedChanged: signal(), fullScreenChanged: signal(),
        activeChanged: signal(), hiddenChanged: signal(), windowShown: signal(),
    };
}
const pinned = makeWindow("pinned", true);
const normal = makeWindow("normal", false);
const pushes = [];
const workspace = {
    stackingOrder: [pinned, normal], desktops: [desktop], screens: [output],
    currentDesktop: desktop, currentDesktopForScreen: () => desktop,
    activeWindow: pinned,
    clientAdded: signal(), windowAdded: signal(), clientRemoved: signal(),
    windowRemoved: signal(), currentDesktopChanged: signal(),
    desktopsChanged: signal(), windowActivated: signal(),
    clientActivated: signal(), activeWindowChanged: signal(),
    activeOutputChanged: signal(), stackingOrderChanged: signal(),
};
const context = {
    workspace,
    callDBus: (...args) => pushes.push(JSON.parse(args[args.length - 1])),
    print: () => {},
    QTimer: FakeTimer,
};
vm.runInNewContext(fs.readFileSync(process.argv[1], "utf8"), context);
const rows = pushes[pushes.length - 1].windows || [];
const byId = {};
for (const row of rows)
    byId[row.appId] = row;
// Al desfijar, el siguiente push (trailing de 70 ms) debe reflejarlo.
pinned.onAllDesktops = false;
pinned.desktops = [desktop];
pinned.desktopsChanged.emit();
tickAll();
const after = pushes[pushes.length - 1].windows || [];
const afterPinned = after.find((row) => row.appId === "pinned.desktop");
console.log(JSON.stringify({ rows, afterPinned }));
"""


def test_bridge_publishes_on_all_desktops_state_and_changes() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", PINNED_WINDOW_HARNESS, str(MAIN_JS)],
        capture_output=True,
        text=True,
        check=True,
    )
    payload = json.loads(result.stdout)
    rows = {row["appId"]: row for row in payload["rows"]}
    assert rows["pinned.desktop"]["onAllDesktops"] is True
    assert rows["pinned.desktop"]["visible"] is True
    assert rows["normal.desktop"]["onAllDesktops"] is False
    assert payload["afterPinned"]["onAllDesktops"] is False


SHELL_FOCUS_HARNESS = """
const fs = require("node:fs");
const vm = require("node:vm");
const timers = [];
class FakeTimer {
    constructor() {
        this.interval = 0; this.singleShot = true; this._cb = null; this._on = false; timers.push(this);
        this.timeout = { connect: (cb) => { this._cb = cb; } };
    }
    start() { this._on = true; }
    stop() { this._on = false; }
    tick() { if (this._on && this._cb) this._cb(); }
}
function tickAll() { for (const t of timers.slice()) t.tick(); }
const signal = () => {
    const slots = [];
    return {
        connect: (f) => slots.push(f),
        emit: (...args) => slots.forEach((f) => f(...args)),
    };
};
const desktop = { id: "uno", name: "1" };
const output = { name: "eDP-1", geometry: { x: 0, y: 0, width: 1920, height: 1080 } };
function makeWindow(id, cls, caption) {
    return {
        internalId: id, deleted: false, normalWindow: true, skipTaskbar: false,
        desktopWindow: false, dock: false, desktopFileName: cls, pid: 1234,
        resourceClass: cls, resourceName: cls, caption,
        frameGeometry: { x: 0, y: 0, width: 960, height: 1080 },
        output, desktops: [desktop], onAllDesktops: false, active: false,
        desktopsChanged: signal(), desktopChanged: signal(),
        skipTaskbarChanged: signal(), outputChanged: signal(),
        onAllDesktopsChanged: signal(), captionChanged: signal(),
        frameGeometryChanged: signal(), geometryChanged: signal(),
        moveResizedChanged: signal(), minimizedChanged: signal(),
        maximizedChanged: signal(), fullScreenChanged: signal(),
        activeChanged: signal(),
    };
}
const one = makeWindow("w1", "app-uno.desktop", "Uno");
const two = makeWindow("two", "app-dos.desktop", "Dos");
const shell = {
    internalId: "shell", deleted: false, normalWindow: false,
    desktopFileName: "quickshell", resourceClass: "quickshell",
    resourceName: "Quickshell", caption: "", frameGeometry: { x: 0, y: 0, width: 1, height: 1 },
    output, desktops: [desktop], onAllDesktops: false,
};
// QToolTip/QMenu interno de KWin: Normal con pid -1; no debe publicarse.
const tooltip = makeWindow("tooltip", "kwin-internal.desktop", "En todos los escritorios");
tooltip.pid = -1;
tooltip.wantsInput = false;
const pushes = [];
const workspace = {
    stackingOrder: [one, two, tooltip],
    desktops: [desktop],
    screens: [output],
    currentDesktop: desktop,
    currentDesktopForScreen: () => desktop,
    activeWindow: one,
    clientAdded: signal(), windowAdded: signal(), clientRemoved: signal(),
    windowRemoved: signal(), currentDesktopChanged: signal(),
    desktopsChanged: signal(), windowActivated: signal(),
    clientActivated: signal(), activeWindowChanged: signal(),
    activeOutputChanged: signal(),
};
const context = {
    workspace,
    callDBus: (...args) => pushes.push(JSON.parse(args[args.length - 1])),
    print: () => {},
    QTimer: FakeTimer,
};
vm.runInNewContext(fs.readFileSync(process.argv[1], "utf8"), context);
workspace.activeWindow = shell;
workspace.activeWindowChanged.emit();
tickAll();
const shellFocus = pushes[pushes.length - 1];
workspace.activeWindow = two;
workspace.activeWindowChanged.emit();
tickAll();
workspace.activeWindow = shell;
workspace.activeWindowChanged.emit();
tickAll();
const shellFocusAfterTwo = pushes[pushes.length - 1];
const sawTooltip = pushes.some((push) => (push.windows || []).some(
    (row) => row.uuid === "tooltip"));
console.log(JSON.stringify({ shellFocus, shellFocusAfterTwo, sawTooltip }));
"""
