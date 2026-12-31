"""Contrato del flujo de eventos de escritorios: una sola vía caliente.

- QML: el watcher (`kabuto-wm watch-workspaces`) es la vía caliente.
  `applyState` marca `watcherDelivered`; el caché local (FileView) sólo
  despierta el CLI de un tiro cuando el watcher no entregó o está caído.
  La guarda `sameValue` se conserva byte a byte.
- Go: `watch-workspaces` emite el estado inicial al arrancar, espera a
  que el sello del caché del puente avance tras cada señal y sólo
  rescata con busctl cuando el puente no responde. Cuando el caché
  fresco trae desktops, `workspacesState()` no fork busctl.
- KWin: un único temporizador trailing de 70 ms coalesce todos los
  pushes posteriores al arranque (activar/cerrar/geometría/escritorio).
  El push inicial y el reintento de arranque siguen inmediatos.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "WorkspacesService.qml"
WORKSPACES_GO = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "workspaces.go"
KWIN_MAIN = (
    REPOSITORY_ROOT
    / "integration"
    / "kwin"
    / "kabutodesktops"
    / "contents"
    / "code"
    / "main.js"
)


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        import pytest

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


# ── QML: vía caliente única ────────────────────────────────────────────────


def test_qml_watcher_is_the_only_hot_path() -> None:
    service = _read(SERVICE)

    # El watcher entrega al arrancar y se marca delivered en applyState.
    assert "property bool watcherDelivered: false" in service
    assert "property bool watcherHot: false" in service
    assert "readonly property bool watcherAlive:" in service
    assert "watcher.running && root.watcherDelivered" in service

    apply_state = _extract_function(service, "applyState")
    assert "root.watcherDelivered = true" in apply_state
    assert "root.watcherHot = doc.watcherHot" in apply_state

    # La guarda sameValue recién añadida se conserva tal cual.
    assert "function sameValue(a, b)" in service
    assert "!root.sameValue(root.queriedDesks, doc.desktops)" in apply_state
    assert "!root.sameValue(root.queriedOccupied, doc.occupied)" in apply_state
    assert "!root.sameValue(root.queriedPerOutput, doc.perOutput)" in apply_state
    assert "doc.current !== root.queriedCurrentId" in apply_state
    assert "doc.focusedScreen !== root.queriedFocusedScreen" in apply_state

    # El caché sólo despierta el CLI como fallback frío.
    assert "function cacheShouldRefresh(watcherRunning, watcherDelivered)" in service
    assert "watchChanges: !root.watcherAlive" in service
    assert "if (root.cacheShouldRefresh(watcher.running, root.watcherDelivered))" in service
    assert "cacheRefresh.restart();" in service

    # Rescate periódico sólo mientras el watcher no entrega.
    assert "id: watcherRescue" in service
    assert "running: !root.watcherAlive" in service

    # El fetch de un tiro no marca delivered: no simula conexión caliente.
    fetch_block = service[service.index("id: fetch"):service.index("id: cacheRefresh")]
    assert "root.watcherDelivered = false" in fetch_block

    # Protocolo y acciones intactos.
    assert '"kabuto-wm", "workspaces"' in service
    assert '"kabuto-wm", "watch-workspaces"' in service
    assert '"kabuto-wm", "workspace-switch"' in service
    assert "function workspaceCommand(screenName, targetIndex)" in service
    assert "command.push(String(screenName));" in service


def test_qml_cache_fallback_decision_with_node() -> None:
    """cacheShouldRefresh: el caché despierta el CLI sólo sin watcher vivo."""
    service = _read(SERVICE)
    fn = _extract_function(service, "cacheShouldRefresh")
    script = f"""
const root = {{}};
{fn}
root.cacheShouldRefresh = cacheShouldRefresh;
const cases = [
    [true, true],
    [true, false],
    [false, true],
    [false, false],
];
process.stdout.write(JSON.stringify(cases.map(([r, d]) =>
    root.cacheShouldRefresh(r, d))));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    # Sólo (sin correr) o (sin entregar) despierta el fallback.
    assert json.loads(result.stdout) == [False, True, True, True]


def test_qml_watcher_rearms_fallback_on_exit_and_restart() -> None:
    service = _read(SERVICE)
    watcher = service[service.index("id: watcher\n"):]
    # Al salir y al rearrancar, delivered vuelve a false: el caché
    # recupera su papel de fallback hasta la próxima línea del watcher.
    assert "root.watcherDelivered = false" in watcher
    assert "onExited:" in watcher
    assert "watcherRestart.restart()" in watcher
    assert "Math.min(root.watcherRetryDelay * 2, 30000)" in watcher


# ── Go: watcher sin busctl por señal cuando el caché avanza ──────────────


def test_go_watcher_emits_initial_state_and_waits_for_cache() -> None:
    source = _read(WORKSPACES_GO)

    assert "func watchWorkspaces() int" in source
    # Estado inicial inmediato al arrancar (la QML ya no lee el caché).
    assert "kdeutil.PrintJSON(workspacesState())" in source
    # Espera al avance del sello del puente antes de emitir por señal.
    assert "func waitForCacheAdvance(" in source
    assert "watchCacheWait" in source
    assert "waitForCacheAdvance(path, last, watchCacheWait)" in source
    # Rescate con busctl sólo cuando el caché no avanza.
    assert "func queryLiveDesktopsIntoWorkspacesState()" in source
    assert "queryLiveDesktopsIntoWorkspacesState()" in source
    assert "watchRescueRetryEvery" in source
    # El filtro atrapa también PropertiesChanged, no sólo la interfaz VDM.
    assert "sender='org.kde.KWin'" in source
    assert "path='/VirtualDesktopManager'" in source
    assert "interface='org.kde.KWin.VirtualDesktopManager'" not in source
    # Tick que reemite cuando el puente escribe sin señal VDM.
    assert "func takeCacheAdvance(" in source
    assert "watchCacheTick" in source
    assert "takeCacheAdvance(path, &last)" in source
    # Protocolo: misma forma de salida, con marca watcherHot.
    assert '"watcherHot":        true' in source
    assert '"current":' in source
    assert '"desktops":' in source
    assert '"perOutputDesktops": map[string]any{}' in source


def test_go_workspaces_state_reads_desktops_from_fresh_cache() -> None:
    source = _read(WORKSPACES_GO)
    body = source[source.index("func workspacesState()"):]
    body = body[: body.index("\nfunc ")]
    # Con desktops frescos en el caché no se llama al rescate busctl.
    assert 'if list, ok := data["desktops"].([]any); ok && len(list) > 0' in body
    assert "applyCacheDesktops(state, data)" in body
    assert "queryLiveDesktops(state)" in body
    # Los dos Get de rescate siguen en queryLiveDesktops.
    rescue = source[source.index("func queryLiveDesktops("):]
    rescue = rescue[: rescue.index("\nfunc ")]
    assert rescue.count("kdeutil.Run(") == 2
    assert '"desktops"' in rescue and '"current"' in rescue


def test_go_derives_per_output_desktops_with_active() -> None:
    source = _read(WORKSPACES_GO)
    assert "func copyDesktopRows(" in source
    assert 'state["perOutputDesktops"] = byScreen' in source
    assert '"active": entry["id"] == currentID' in source
    # La lista global no lleva «active»; sólo las copias por salida.
    global_block = source[source.index("func copyDesktopRows("):source.index("// queryLiveDesktops")]
    assert '"active"' not in global_block.split("return list")[0]
    # El pager QML decide el activo con screenCurrentId, no con un flag
    # único global que pisaba el escritorio de cada pantalla.
    pager = _read(REPOSITORY_ROOT / "modules" / "bar" / "Workspaces.qml")
    assert "modelData.id === root.screenCurrentId" in pager
    assert "modelData.active" not in pager


def test_go_workspace_switch_action_is_preserved() -> None:
    main = _read(REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "main.go")
    assert "workspace-switch" in main
    assert "return workspaceSwitch(index, output)" in main


# ── KWin: un único temporizador trailing de 70 ms ─────────────────────────


def test_kwin_bridge_coalesces_all_pushes_in_one_trailing_timer() -> None:
    source = _read(KWIN_MAIN)

    # Un solo temporizador trailing de 70 ms; sin settleTimer ni timers
    # de geometría separados.
    assert source.count("new QTimer()") == 2  # pushTimer + bootPushTimer
    assert "var pushTimer = null;" in source
    assert "pushTimer.interval = 70;" in source
    assert "function schedulePush()" in source
    assert "function scheduleGeometryPush()" in source
    assert "settleTimer" not in source
    assert "geometryPushTimer" not in source
    assert "geometryPushRunning" not in source

    # Ninguna conexión llama a push() directamente: todo pasa por
    # schedulePush (incluidos activar/cerrar/geometría/escritorio).
    for pattern in (
        r"\.connect\(push\)",
        r'onConnect\(c, "[^"]+", push\)',
        r'onConnect\(workspace, "[^"]+", push\)',
    ):
        assert not re.search(pattern, source), pattern

    # Los únicos push() directos son el trailing del timer, los dos
    # rescates sin QTimer de schedulePush y el del arranque/reintento.
    direct = [line for line in source.splitlines() if re.search(r"(?<![\w.])push\(\);", line)]
    assert len(direct) == 5, direct

    # Al añadir ventana se coalesce también (sin push inmediato).
    assert "watchClient(c); schedulePush(); raiseInputMethodWindows();" in source


def test_kwin_bridge_trailing_push_with_fake_timers() -> None:
    """Harness: ráfaga de señales → un push; timer parado en reposo."""
    harness = r"""
const fs = require("node:fs");
const vm = require("node:vm");

class FakeTimer {
    constructor() {
        this.interval = 0; this.singleShot = true; this._cb = null; this._on = false;
        this.timeout = { connect: (cb) => { this._cb = cb; } };
    }
    start() { this._on = true; }
    stop() { this._on = false; }
    tick() { if (this._on && this._cb) this._cb(); }
}
const timers = [];
global.QTimer = class extends FakeTimer { constructor() { super(); timers.push(this); } };

const signal = () => {
    const slots = [];
    return { connect: (f) => slots.push(f), emit: (...a) => slots.forEach((f) => f(...a)) };
};
const desktop1 = { id: "d1", name: "1" };
const desktop2 = { id: "d2", name: "2" };
const output = { name: "eDP-1", geometry: { x: 0, y: 0, width: 1920, height: 1080 } };
function makeWindow(id) {
    return {
        internalId: id, deleted: false, normalWindow: true, skipTaskbar: false,
        skipPager: false, desktopWindow: false, dock: false,
        desktopFileName: id + ".desktop", resourceClass: id + ".desktop",
        resourceName: id, caption: id, pid: 1234,
        frameGeometry: { x: 0, y: 0, width: 800, height: 600 },
        output, desktops: [desktop1], onAllDesktops: false, active: false,
        hidden: false, inputMethod: false,
        desktopsChanged: signal(), desktopChanged: signal(),
        skipTaskbarChanged: signal(), outputChanged: signal(),
        onAllDesktopsChanged: signal(), captionChanged: signal(),
        frameGeometryChanged: signal(), geometryChanged: signal(),
        moveResizedChanged: signal(), minimizedChanged: signal(),
        maximizedChanged: signal(), fullScreenChanged: signal(),
        activeChanged: signal(), hiddenChanged: signal(), windowShown: signal(),
    };
}
const win = makeWindow("w1");
const pushes = [];
const workspace = {
    stackingOrder: [win],
    desktops: [desktop1, desktop2],
    screens: [output],
    currentDesktop: desktop1,
    currentDesktopForScreen: () => desktop1,
    activeWindow: win,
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
    QTimer: global.QTimer,
};
vm.runInNewContext(fs.readFileSync(process.argv[1], "utf8"), context);
// El push inicial del arranque es inmediato (antes de cualquier tick).
const afterBoot = pushes.length;
// Ráfaga: activar + geometría + cambio de escritorio + cerrar otra.
win.active = true;
win.activeChanged.emit();
win.frameGeometryChanged.emit();
win.frameGeometryChanged.emit();
workspace.currentDesktop = desktop2;
workspace.currentDesktopForScreen = () => desktop2;
workspace.currentDesktopChanged.emit(desktop1, desktop2, output);
workspace.windowRemoved.emit(win);
const afterBurstNoTick = pushes.length;
// Un tick del temporizador trailing (70 ms) colapsa la ráfaga en un solo
// push. El de arranque (2000 ms) no se toca en este contrato.
for (const t of timers) { if (t.interval === 70) t.tick(); }
const afterTick = pushes.length;
const last = pushes[pushes.length - 1];
console.log(JSON.stringify({
    afterBoot,
    afterBurstNoTick,
    afterTick,
    current: last && last.current,
    timers70: timers.filter((t) => t.interval === 70).length,
}));
"""
    result = subprocess.run(
        [_node(), "-e", harness, str(KWIN_MAIN)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    assert payload["afterBoot"] == 1
    # Sin tick no hay push nuevo: nada de inmediato+trailing duplicado.
    assert payload["afterBurstNoTick"] == payload["afterBoot"]
    # Tras el tick, exactamente un push con el estado más reciente.
    assert payload["afterTick"] == payload["afterBoot"] + 1
    assert payload["current"] == "d2"
    # Un único temporizador de 70 ms (el otro, bootPushTimer, es de 2000).
    assert payload["timers70"] == 1
