pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

/*
  Modo touch / handheld de Kabuto Shell.

  Estado persistente en ~/.config/kabuto/handheld.json, gestionado por el
  backend Go (`kabuto-wm handheld`). La UI optimista llama a
  `kabuto-wm handheld --set ...` para guardar y recargar el script KWin
  «kabuto-handheld», que quita las barras de título en modo touch y aplica el
  mosaico automático dwindle (estilo Hyprland) cuando `tiling` está activo.

  Propiedades reactivas:
  - enabled: interfaz touch/handheld (notch lateral, menús más grandes).
  - side: "left" o "right", borde donde vive el notch de la ventana activa.
  - tiling: mosaico automático; activado por defecto.

  Las escrituras se serializan en una cola: mientras una llama al backend
  está en vuelo, los cambios siguientes se acumulan y se envía una sola
  escritura con el estado más reciente. El estado optimista de la UI nunca se
  revierte si el backend falla; se conserva el error y se reintenta con
  acotación. Si lo guardado ya coincide con lo pedido, no se lanza otra
  escritura redundante.
*/
Item {
    id: root
    visible: false

    property bool enabled: false
    property string side: "right"
    property bool tiling: true
    property bool loaded: false
    property bool writing: false
    property bool writeQueued: false
    property string lastError: ""

    // Clave del último estado confirmado por el backend y del que está en
    // vuelo. Sirven para evitar escrituras redundantes y saber si queda algo
    // pendiente de aplicar.
    property string savedKey: ""
    property string inflightKey: ""
    property string attemptError: ""
    property string loadError: ""
    property int retryAttempts: 0

    readonly property bool notchLeft: root.side === "left"
    readonly property bool notchRight: !root.notchLeft
    // Tamaños de referencia del notch con la barra (40) y el dock (52) por
    // defecto. WindowNotch los recalcula con notchMetrics() usando las
    // métricas reales de Theme y la escala elegida para el dock.
    readonly property int notchWidth: 52
    readonly property int notchButtonSize: 42
    // Escala del dock leída de dock.json (80–120 %); el notch la acompaña
    // para que ambos controles tengan el mismo peso visual.
    property real dockScale: 1.0
    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string sideLabel: root.notchLeft ? "Izquierda" : "Derecha"
    readonly property bool pending: root.loaded
        && root.savedKey !== root.currentKey()

    function normalizeDockScale(value) {
        const scale = Number(value);
        return isFinite(scale) && scale >= 0.75 && scale <= 1.25 ? scale : 1.0;
    }

    // Métricas derivadas de la barra, el dock y su escala:
    // - el grosor del notch coincide con el mayor de barra/dock (escala
    //   incluida), como una pieza más del shell;
    // - el botón táctil ocupa el grosor menos el aire lateral, sin bajar de
    //   36 px de objetivo táctil;
    // - el icono, el hueco y el asa se escalan con ese grosor.
    function notchMetrics(barHeight, dockHeight, dockScale) {
        const barNumber = Number(barHeight);
        const dockNumber = Number(dockHeight);
        const bar = isFinite(barNumber) && barNumber > 0 ? barNumber : 40;
        const dock = isFinite(dockNumber) && dockNumber > 0 ? dockNumber : 52;
        const scale = normalizeDockScale(dockScale);
        const thickness = Math.max(44, Math.min(64,
            Math.round(Math.max(bar, dock) * scale)));
        const sidePadding = Math.max(4, Math.round(thickness * 0.10));
        const button = Math.max(36, thickness - 2 * sidePadding);
        const width = thickness;
        const gap = Math.max(5, Math.min(8, Math.round(button * 0.14)));
        const iconSize = Math.max(16, Math.min(24, Math.round(button * 0.46)));
        const hotEdge = Math.max(16, Math.min(24, Math.round(thickness * 0.32)));
        const handleLength = Math.max(48, Math.min(72, Math.round(thickness * 1.25)));
        return {
            buttonSize: button,
            width: width,
            gap: gap,
            iconSize: iconSize,
            hotEdge: hotEdge,
            handleLength: handleLength
        };
    }

    function normalizeSide(value) {
        const text = String(value === undefined || value === null
            ? "" : value).trim().toLowerCase();
        return text === "left" ? "left" : "right";
    }

    function boolValue(value, fallback) {
        if (value === true || value === 1
                || String(value).trim().toLowerCase() === "true")
            return true;
        if (value === false || value === 0
                || String(value).trim().toLowerCase() === "false")
            return false;
        return fallback;
    }

    function stateKey(enabled, side, tiling) {
        return (enabled ? "1" : "0") + "|" + normalizeSide(side) + "|"
            + (tiling ? "1" : "0");
    }

    function parsePayload(text) {
        let data = {};
        const raw = String(text || "").trim();
        if (raw.length > 0) {
            try {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object"
                        && !Array.isArray(parsed))
                    data = parsed;
            } catch (error) {
                data = {};
            }
        }
        let rawSide = data.side;
        if (rawSide === undefined || rawSide === null
                || String(rawSide).trim() === "")
            rawSide = data.notchSide;
        return {
            enabled: boolValue(data.enabled, false),
            side: normalizeSide(rawSide),
            tiling: boolValue(data.tiling, true)
        };
    }

    function applyPayload(text) {
        const state = parsePayload(text);
        root.enabled = state.enabled;
        root.side = state.side;
        root.tiling = state.tiling;
        root.savedKey = root.stateKey(state.enabled, state.side, state.tiling);
        if (!root.loaded) {
            root.loaded = true;
            applyTimer.restart();
        }
    }

    function currentKey() {
        return root.stateKey(root.enabled, root.side, root.tiling);
    }

    function nudgeRetry() {
        if (root.loaded && root.pending && root.lastError.length > 0)
            root.queueApply();
        return false;
    }

    function setEnabled(value) {
        const next = value === true;
        if (root.enabled === next)
            return root.nudgeRetry();
        root.enabled = next;
        root.queueApply();
        return true;
    }

    function toggleEnabled() {
        return root.setEnabled(!root.enabled);
    }

    function setSide(value) {
        const next = root.normalizeSide(value);
        if (root.side === next)
            return root.nudgeRetry();
        root.side = next;
        root.queueApply();
        return true;
    }

    function setTiling(value) {
        const next = value === true;
        if (root.tiling === next)
            return root.nudgeRetry();
        root.tiling = next;
        root.queueApply();
        return true;
    }

    function toggleTiling() {
        return root.setTiling(!root.tiling);
    }

    function queueApply() {
        if (!root.loaded)
            return;
        retryTimer.stop();
        root.retryAttempts = 0;
        root.writeQueued = true;
        root.lastError = "";
        root.flushWrite();
    }

    function flushWrite() {
        if (!root.loaded || root.writing || !root.writeQueued)
            return;
        root.writeQueued = false;
        const key = root.currentKey();
        if (key === root.savedKey)
            return;
        if (writer.running) {
            root.writeQueued = true;
            return;
        }
        root.writing = true;
        root.inflightKey = key;
        root.attemptError = "";
        writer.command = [
            "kabuto-wm", "handheld", "--set",
            "enabled=" + (root.enabled ? "true" : "false"),
            "side=" + root.side,
            "tiling=" + (root.tiling ? "true" : "false")
        ];
        writer.running = true;
    }

    Process {
        id: loader
        running: true
        command: ["kabuto-wm", "handheld"]
        stdout: StdioCollector {
            onStreamFinished: root.applyPayload(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0) {
                    root.loadError = message;
                    if (!root.loaded)
                        root.lastError = message;
                }
            }
        }
        onExited: (exitCode) => {
            if (root.loaded)
                return;
            if (root.loadError.length > 0)
                root.lastError = root.loadError;
            else if (exitCode !== 0)
                root.lastError = "No se pudo leer la configuración handheld";
            root.applyPayload("");
        }
    }

    Process {
        id: writer
        stdout: StdioCollector {
            onStreamFinished: {}
        }
        stderr: StdioCollector {
            onStreamFinished: {
                root.attemptError = String(text || "").trim();
            }
        }
        onExited: (exitCode) => {
            root.writing = false;
            const message = root.attemptError;
            if (exitCode === 0) {
                root.savedKey = root.inflightKey;
                root.retryAttempts = 0;
                root.lastError = message.length > 0 ? message : "";
            } else {
                root.lastError = message.length > 0
                    ? message : "No se pudo aplicar el modo handheld";
            }
            if (root.writeQueued) {
                root.flushWrite();
                return;
            }
            if (exitCode !== 0 && root.pending
                    && root.retryAttempts < 2) {
                root.retryAttempts += 1;
                retryTimer.restart();
            }
        }
    }

    Timer {
        id: retryTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (!root.loaded || root.writing || root.writeQueued)
                return;
            if (!root.pending)
                return;
            root.writeQueued = true;
            root.flushWrite();
        }
    }

    Timer {
        id: applyTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (!applier.running)
                applier.running = true;
        }
    }

    Process {
        id: applier
        command: ["kabuto-wm", "handheld", "--apply"]
    }

    // dock.json cambia desde Barra y dock (escala 80–120 %); se relee en
    // caliente para que el notch ajuste su tamaño al instante.
    FileView {
        id: dockPrefs
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.configDir + "/dock.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.dockScale = root.normalizeDockScale(
                dockAdapter.dockScale);
        }

        JsonAdapter {
            id: dockAdapter
            property real dockScale: 1.0
        }
    }
}
