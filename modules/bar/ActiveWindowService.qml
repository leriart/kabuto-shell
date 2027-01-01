import Quickshell
import Quickshell.Io
import QtQuick
import "../../theme"
import "FullscreenPause.js" as FullscreenPause

// Watcher único para toda la shell: kabuto-wm expone el estado de
// ventanas (KWin vía script/journal o niri vía IPC) con el mismo shape.
Item {
    id: root
    visible: false

    property string appId: ""
    property string title: ""
    property var windowAppIds: []
    // Geometría y estado de cada ventana normal (KWin): permite a la barra y
    // al dock apartarse de forma inteligente cuando una ventana se acerca.
    property var windows: []
    // Fila de la ventana activa con su estado (maximizada, pantalla completa)
    // para el notch del modo touch/handheld.
    readonly property var activeWindowInfo: {
        const list = root.windows || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].active === true)
                return list[i];
        }
        return null;
    }
    readonly property string activeWindowOutput:
        root.activeWindowInfo !== null
            ? String(root.activeWindowInfo.output || "") : ""
    readonly property string activeWindowId:
        root.activeWindowInfo !== null
            ? String(root.activeWindowInfo.uuid || "") : ""
    readonly property bool activeWindowMaximized:
        root.activeWindowInfo !== null
            && root.activeWindowInfo.maximized === true
    readonly property bool activeWindowFullScreen:
        root.activeWindowInfo !== null
            && root.activeWindowInfo.fullScreen === true
    readonly property bool activeWindowOnAllDesktops:
        root.activeWindowInfo !== null
            && root.activeWindowInfo.onAllDesktops === true
    // La fila activa trae appId aunque el puente antiguo no rellene
    // active.class; se usa como respaldo antes de recurrir al appId global.
    readonly property string activeRowAppId:
        root.activeWindowInfo !== null
            ? String(root.activeWindowInfo.appId
                || root.activeWindowInfo.class || "")
            : ""
    function isShellAppId(value) {
        const id = String(value || "").trim().toLowerCase()
            .replace(/\.desktop$/, "");
        if (!id)
            return false;
        if (id.indexOf("quickshell") !== -1)
            return true;
        return id === "qs" || id === "kani" || id === "qs-rs"
            || id === "qsrs" || id === "kani-shell"
            || id === "kabuto-shell";
    }
    readonly property bool hasWindow:
        (root.activeRowAppId.length > 0
            && root.activeRowAppId !== "plasmashell"
            && root.activeRowAppId !== "quickshell"
            && !root.isShellAppId(root.activeRowAppId))
        || (root.appId.length > 0 && root.appId !== "plasmashell"
            && root.appId !== "quickshell"
            && !root.isShellAppId(root.appId))

    // ¿Hay una ventana normal visible a pantalla completa? Alimenta el Modo
    // Gaming automático (juegos, vídeo o presentaciones a pantalla completa).
    readonly property bool fullscreenWindow: {
        const list = root.windows || [];
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!row || row.fullScreen !== true)
                continue;
            if (row.minimized === true || row.visible === false
                    || row.hidden === true || row.onCurrentDesktop === false)
                continue;
            if (String(row.appId || "").toLowerCase() === "plasmashell"
                    || root.isShellAppId(row.appId))
                continue;
            return true;
        }
        return false;
    }
    onFullscreenWindowChanged: GameMode.fullscreen = root.fullscreenWindow

    // El watcher es un proceso largo: si muere se relanza con backoff suave.
    property int watcherRetryDelay: 1000
    property real watcherStartedAt: 0
    // true en cuanto llega el primer estado válido del watcher/fetch: el
    // sondeo de respaldo deja de lanzar `kabuto-wm windows` cada 3 s aunque
    // el escritorio esté vacío (windowAppIds === []).
    property bool watcherReady: false
    // Última línea recibida del watcher: si el proceso sigue vivo pero deja
    // de entregar (daemon caído), el vigilante fuerza una consulta puntual.
    property real watcherLastLineAt: 0

    // ¿Hay una ventana a pantalla completa visible en esta salida? La pausa
    // de fondos/visualizador se apoya en esto; una ventana minimizada, oculta
    // o sin salida válida no cuenta.
    function isFullscreenOn(screenName) {
        return FullscreenPause.isFullscreenOn(root.windows, screenName);
    }

    // Los watchers repiten el mismo estado en cada evento (incluido el
    // cambio de ventana activa). Asignar arrays nuevos dispara todos los
    // bindings y Repeaters de barra/dock aunque el contenido no cambió.
    function sameValue(a, b) {
        if (a === b)
            return true;
        if (a === null || b === null || typeof a !== typeof b)
            return false;
        if (typeof a !== "object")
            return false;
        try {
            return JSON.stringify(a) === JSON.stringify(b);
        } catch (e) {
            return false;
        }
    }

    function applyState(doc) {
        if (!doc || typeof doc !== "object")
            return;
        if (typeof doc.appId === "string" && doc.appId !== root.appId)
            root.appId = doc.appId;
        if (typeof doc.title === "string" && doc.title !== root.title)
            root.title = doc.title;
        if (Array.isArray(doc.appIds)
                && !root.sameValue(root.windowAppIds, doc.appIds))
            root.windowAppIds = doc.appIds;
        const nextWindows = Array.isArray(doc.windows) ? doc.windows : [];
        if (!root.sameValue(root.windows, nextWindows))
            root.windows = Array.isArray(doc.windows) ? doc.windows : [];
    }

    Process {
        id: fetch
        command: ["kabuto-wm", "windows"]
        stdout: StdioCollector {
            onStreamFinished: {
                // El watcher pudo entregar un estado más reciente mientras
                // esta consulta estaba en vuelo: no pisar ese estado.
                if (root.watcherReady)
                    return;
                try {
                    root.applyState(JSON.parse(text));
                    root.watcherReady = true;
                } catch (e) {
                    console.log("kabuto: fallo al parsear ventanas:", e);
                }
            }
        }
    }

    Timer {
        id: watcherRestart
        interval: root.watcherRetryDelay
        repeat: false
        onTriggered: {
            if (!watcher.running)
                watcher.running = true;
        }
    }

    Process {
        id: watcher
        running: true
        command: ["kabuto-wm", "watch-windows"]
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.length === 0)
                    return;
                try {
                    root.applyState(JSON.parse(line));
                    root.watcherReady = true;
                    root.watcherLastLineAt = Date.now();
                } catch (e) { }
            }
        }
        onRunningChanged: {
            if (running) {
                root.watcherStartedAt = Date.now();
                root.watcherLastLineAt = Date.now();
            }
        }
        onExited: {
            // Si nunca llego a running (binario ausente), watcherStartedAt vale
            // 0 y lived seria enorme: se trata como vida 0 para que el backoff
            // crezca en vez de quedarse en 1 s para siempre.
            const startedAt = root.watcherStartedAt;
            const lived = startedAt > 0 ? Date.now() - startedAt : 0;
            watcherRestart.interval = lived > 30000 ? 1000 : root.watcherRetryDelay;
            root.watcherRetryDelay = lived > 30000
                ? 2000
                : Math.min(root.watcherRetryDelay * 2, 30000);
            root.watcherStartedAt = 0;
            // Sin watcher vivo el respaldo de 3 s vuelve a rescatar el estado.
            root.watcherReady = false;
            watcherRestart.restart();
        }
    }

    // Respaldo inicial: sólo mientras el watcher no haya entregado estado.
    Timer {
        interval: 3000
        repeat: true
        running: !root.watcherReady
        onTriggered: {
            if (!root.watcherReady && !fetch.running)
                fetch.running = true;
        }
    }

    // Vigilante del watcher mudo: si sigue vivo pero no entrega líneas (por
    // ejemplo, el daemon del puente murió), se fuerza una consulta puntual.
    Timer {
        interval: 20000
        repeat: true
        running: true
        onTriggered: {
            if (fetch.running || !watcher.running)
                return;
            const silentFor = Date.now() - root.watcherLastLineAt;
            if (root.watcherLastLineAt > 0 && silentFor > interval
                    && root.watcherReady) {
                root.watcherReady = false;
                fetch.running = true;
            }
        }
    }

    Component.onCompleted: {
        console.log("ActiveWindowService init");
        GameMode.fullscreen = root.fullscreenWindow;
        if (!fetch.running)
            fetch.running = true;
    }
}
