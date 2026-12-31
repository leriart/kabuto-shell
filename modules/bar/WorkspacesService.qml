import Quickshell
import Quickshell.Io
import QtQuick

// Servicio global de escritorios: una sola instancia para todas las barras.
// Habla con kabuto-wm (kwin o niri); la ocupación y el estado vienen en
// el mismo JSON.
//
// Vía caliente única: el proceso `watch-workspaces`. Emite el estado inicial
// al arrancar y una línea por cambio; en KDE lee el caché del puente KWin
// sin forkear busctl y sólo rescata con busctl si el puente no avanza.
// El fetch de un tiro (`workspaces`) corre una sola vez al inicio y, si el
// watcher muere, como rescate periódico. El FileView del caché local es
// sólo fallback: entra cuando el watcher aún no entregó estado o está
// caído; mientras el watcher entrega, el caché no despierta procesos.
Item {
    id: root
    visible: false

    property var queriedDesks: []
    property string queriedCurrentId: ""
    property var queriedOccupied: []
    property var queriedOccupiedPerOutput: ({})
    property var queriedPerOutput: ({})
    property var queriedPerOutputDesktops: ({})
    property string queriedFocusedScreen: ""
    // El CLI respondió: su estado es la verdad. El caché local (que escribe
    // el daemon de KDE) sólo entra cuando el CLI falla; si no, una sesión de
    // niri pintaría los escritorios que KDE dejó hace días ahí.
    property bool queryOk: false
    // El watcher ya entregó al menos una línea: desde ahí manda él y el
    // caché deja de disparar fetches (sigue visible sólo si el watcher cae
    // o aún no entregó nada).
    property bool watcherDelivered: false
    property bool watcherHot: false

    // El watcher es un proceso largo: si muere se relanza con backoff suave.
    property int watcherRetryDelay: 1000
    property real watcherStartedAt: 0
    // Marca de la última línea del watcher (diagnóstico/tests).
    property real watcherDeliveredAt: 0

    readonly property var desks: queriedDesks.length > 0
        ? queriedDesks
        : (root.queryOk ? [] : stateAdapter.desktops)
    readonly property string currentId: queriedCurrentId.length > 0
        ? queriedCurrentId
        : (root.queryOk ? "" : stateAdapter.current)

    readonly property bool occupancyKnown:
        queriedOccupied.length > 0 || (stateFile.loaded && !root.queryOk)

    // Fallback frío: el caché del puente sólo se lee mientras el watcher
    // no ha entregado estado o está caído. Con el watcher entregando, el
    // push ya trae perOutput/focusedScreen frescos del mismo caché.
    readonly property bool watcherAlive: watcher.running && root.watcherDelivered

    FileView {
        id: stateFile
        path: {
            const cache = Quickshell.env("XDG_CACHE_HOME");
            const base = (cache && cache.length > 0)
                ? cache : Quickshell.env("HOME") + "/.cache";
            return base + "/kabuto/desktops.json";
        }
        watchChanges: !root.watcherAlive
        printErrors: false
        onFileChanged: {
            reload();
            // Sólo como fallback: si el watcher ya entregó y sigue vivo,
            // su próxima línea trae el mismo estado sin forkear el CLI.
            if (root.cacheShouldRefresh(watcher.running, root.watcherDelivered))
                cacheRefresh.restart();
        }

        JsonAdapter {
            id: stateAdapter
            property var occupied: []
            property var occupiedPerOutput: ({})
            property var perOutput: ({})
            property var perOutputDesktops: ({})
            property string focusedScreen: ""
            property var desktops: []
            property string current: ""
        }
    }

    function normalizeScreenName(value) {
        if (value === undefined || value === null)
            return "";
        return String(value).trim().toLowerCase();
    }

    function occupiedLookup(map, screenName) {
        if (!map || typeof map !== "object")
            return undefined;
        if (Object.prototype.hasOwnProperty.call(map, screenName)
                && map[screenName] !== undefined)
            return map[screenName];
        const wanted = root.normalizeScreenName(screenName);
        if (wanted.length === 0)
            return undefined;
        const keys = Object.keys(map);
        for (let i = 0; i < keys.length; ++i) {
            if (root.normalizeScreenName(keys[i]) === wanted)
                return map[keys[i]];
        }
        return undefined;
    }

    function occupiedIds(screenName) {
        const name = String(screenName || "").trim();
        const perOutput = queriedOccupiedPerOutput;
        const hasPerOutput = perOutput && typeof perOutput === "object"
            && Object.keys(perOutput).length > 0;
        // Con un mapa por salida y una pantalla concreta, la ausencia de esa
        // clave significa "sin ventanas en esta pantalla", nunca "enseña la
        // ocupación global de cualquier monitor".
        if (name.length > 0 && hasPerOutput) {
            const found = root.occupiedLookup(perOutput, name);
            return Array.isArray(found) ? found : [];
        }
        if (queriedOccupied.length > 0)
            return queriedOccupied;
        if (root.queryOk)
            return [];
        const cachedPerOutput = stateAdapter.occupiedPerOutput;
        const hasCachedPerOutput = cachedPerOutput
            && typeof cachedPerOutput === "object"
            && Object.keys(cachedPerOutput).length > 0;
        if (name.length > 0 && hasCachedPerOutput) {
            const found = root.occupiedLookup(cachedPerOutput, name);
            return Array.isArray(found) ? found : [];
        }
        return stateAdapter.occupied;
    }

    function desksForScreen(screenName) {
        const queried = queriedPerOutputDesktops;
        const found = screenName
            ? root.occupiedLookup(queried, screenName) : undefined;
        if (screenName && Array.isArray(found) && found.length > 0)
            return found;
        if (root.queryOk)
            return root.desks;
        const cached = stateAdapter.perOutputDesktops;
        const cachedFound = screenName
            ? root.occupiedLookup(cached, screenName) : undefined;
        if (screenName && Array.isArray(cachedFound)
                && cachedFound.length > 0)
            return cachedFound;
        return root.desks;
    }

    function screenCurrentId(screenName) {
        // En la pantalla activa (o si el puente todavía no ha publicado
        // focusedScreen) manda el `current` recién leído de KWin: así el
        // resaltado cambia al instante sin esperar a que el caché del puente
        // actualice perOutput. Las demás pantallas usan su mapa perOutput.
        const focused = queriedFocusedScreen
            || (root.queryOk ? "" : stateAdapter.focusedScreen);
        const sameFocused = focused === screenName
            || root.normalizeScreenName(focused)
                === root.normalizeScreenName(screenName);
        if (root.currentId.length > 0
                && (!screenName || focused === "" || sameFocused))
            return root.currentId;
        const map = queriedPerOutput && Object.keys(queriedPerOutput).length > 0
            ? queriedPerOutput
            : (root.queryOk ? ({}) : stateAdapter.perOutput);
        if (screenName && map) {
            const value = root.occupiedLookup(map, screenName);
            if (typeof value === "string" && value.length > 0)
                return value;
        }
        return root.currentId;
    }

    // Resalta el escritorio destino en cuanto se pide el cambio. El estado
    // real de KWin llega después por el watcher y corrige si falló.
    function noteOptimisticTarget(screenName, targetIndex) {
        const list = root.desksForScreen(screenName);
        const wanted = Number(targetIndex) || 0;
        let chosen = null;
        for (let i = 0; i < list.length; ++i) {
            const desk = list[i];
            if (!desk)
                continue;
            if ((Number(desk.pos) || 0) + 1 === wanted || i + 1 === wanted) {
                chosen = desk;
                break;
            }
        }
        if (!chosen || !chosen.id)
            return "";
        const focused = root.queriedFocusedScreen
            || (root.queryOk ? "" : stateAdapter.focusedScreen);
        const onFocusedScreen = !screenName || focused === ""
            || focused === screenName
            || root.normalizeScreenName(focused)
                === root.normalizeScreenName(screenName);
        if (onFocusedScreen)
            root.queriedCurrentId = String(chosen.id);
        if (screenName) {
            const next = {};
            const source = root.queriedPerOutput
                && typeof root.queriedPerOutput === "object"
                ? root.queriedPerOutput : {};
            const keys = Object.keys(source);
            for (let i = 0; i < keys.length; ++i)
                next[keys[i]] = source[keys[i]];
            next[screenName] = String(chosen.id);
            root.queriedPerOutput = next;
        }
        return String(chosen.id);
    }

    function workspaceCommand(screenName, targetIndex) {
        const command = [
            "kabuto-wm", "workspace-switch",
            String(targetIndex)
        ];
        if (screenName && String(screenName).length > 0)
            command.push(String(screenName));
        return command;
    }

    function screenFocused(screenName) {
        const focused = queriedFocusedScreen
            || (root.queryOk ? "" : stateAdapter.focusedScreen);
        return focused === ""
            || screenName === ""
            || focused === screenName
            || root.normalizeScreenName(focused)
                === root.normalizeScreenName(screenName);
    }

    function refresh() {
        if (!fetch.running)
            fetch.running = true;
    }

    // Punto de decisión puro de la vía caliente (testeable con node):
    // el caché despierta el CLI sólo si el watcher no entregó o está caído.
    function cacheShouldRefresh(watcherRunning, watcherDelivered) {
        return !(watcherRunning && watcherDelivered);
    }

    // Cambia de escritorio con un gesto táctil horizontal o vertical.
    function stepWorkspace(screenName, step) {
        const list = root.desksForScreen(screenName);
        if (!list || list.length < 2)
            return false;
        const currentId = root.screenCurrentId(screenName);
        let index = -1;
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (item && item.id === currentId) {
                index = i;
                break;
            }
        }
        if (index < 0)
            index = 0;
        const count = list.length;
        let next = (index + (Number(step) || 0)) % count;
        if (next < 0)
            next += count;
        const desk = list[next];
        if (!desk)
            return false;
        const target = (Number(desk.pos) || 0) + 1;
        const wanted = target > 0 ? target : next + 1;
        root.noteOptimisticTarget(screenName, wanted);
        Quickshell.execDetached(root.workspaceCommand(screenName, wanted));
        return true;
    }

    // Los watchers repiten el mismo estado en cada evento. Asignar arrays u
    // objetos nuevos con el mismo contenido dispara los bindings y Repeaters
    // del pager aunque nada cambió (mismo criterio que ActiveWindowService).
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
        root.queryOk = true;
        root.watcherDelivered = true;
        if (typeof doc.watcherHot === "boolean")
            root.watcherHot = doc.watcherHot;
        if (Array.isArray(doc.desktops)
                && !root.sameValue(root.queriedDesks, doc.desktops))
            root.queriedDesks = doc.desktops;
        if (typeof doc.current === "string"
                && doc.current !== root.queriedCurrentId)
            root.queriedCurrentId = doc.current;
        if (Array.isArray(doc.occupied)
                && !root.sameValue(root.queriedOccupied, doc.occupied))
            root.queriedOccupied = doc.occupied;
        if (doc.perOutput && typeof doc.perOutput === "object"
                && !root.sameValue(root.queriedPerOutput, doc.perOutput))
            root.queriedPerOutput = doc.perOutput;
        if (doc.perOutputDesktops && typeof doc.perOutputDesktops === "object"
                && !root.sameValue(root.queriedPerOutputDesktops, doc.perOutputDesktops))
            root.queriedPerOutputDesktops = doc.perOutputDesktops;
        if (doc.occupiedPerOutput && typeof doc.occupiedPerOutput === "object"
                && !root.sameValue(root.queriedOccupiedPerOutput, doc.occupiedPerOutput))
            root.queriedOccupiedPerOutput = doc.occupiedPerOutput;
        if (typeof doc.focusedScreen === "string"
                && doc.focusedScreen !== root.queriedFocusedScreen)
            root.queriedFocusedScreen = doc.focusedScreen;
    }

    // Fetch de un tiro: única fuente antes de la primera línea del watcher
    // y rescate periódico si el watcher está caído. Nunca es la vía caliente
    // cuando el watcher entrega (su `watcherDelivered` no se marca aquí).
    Process {
        id: fetch
        command: ["kabuto-wm", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const doc = JSON.parse(text);
                    const wasDelivered = root.watcherDelivered;
                    root.applyState(doc);
                    if (!wasDelivered)
                        root.watcherDelivered = false;
                } catch (e) {
                    console.log("kabuto: fallo al parsear escritorios:", e);
                }
            }
        }
    }

    Timer {
        id: cacheRefresh
        interval: 120
        repeat: false
        onTriggered: root.refresh()
    }

    // Rescate frío si el watcher lleva caído un rato: un fetch cada 5 s
    // mantiene el pager vivo sin competir con la vía caliente.
    Timer {
        id: watcherRescue
        interval: 5000
        repeat: true
        running: !root.watcherAlive
        onTriggered: root.refresh()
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
        command: ["kabuto-wm", "watch-workspaces"]
        stdout: SplitParser {
            onRead: function(line) {
                if (!line || line.length === 0)
                    return;
                try {
                    root.applyState(JSON.parse(line));
                    root.watcherDeliveredAt = Date.now();
                } catch (e) { }
            }
        }
        onRunningChanged: {
            if (running) {
                root.watcherStartedAt = Date.now();
                // Cada arranque fresco debe reentregar estado inicial: si
                // el watcher muere antes de su primera línea, el caché
                // vuelve a ser fallback hasta que entregue de nuevo.
                root.watcherDelivered = false;
            }
        }
        onExited: {
            if (root.watcherDelivered)
                root.watcherDelivered = false;
            // Sin arranque (binario ausente) startedAt vale 0: vida 0, no
            // enorme, para que el backoff crezca en vez de repetir cada 1 s.
            const startedAt = root.watcherStartedAt;
            const lived = startedAt > 0 ? Date.now() - startedAt : 0;
            watcherRestart.interval = lived > 30000 ? 1000 : root.watcherRetryDelay;
            root.watcherRetryDelay = lived > 30000
                ? 2000
                : Math.min(root.watcherRetryDelay * 2, 30000);
            root.watcherStartedAt = 0;
            watcherRestart.restart();
        }
    }

    Component.onCompleted: {
        console.log("WorkspacesService init");
        // Un único fetch inicial: el watcher emitirá su estado al instante
        // y desde ahí es la vía caliente; este fetch sólo cubre el hueco
        // hasta su primera línea y si el watcher nunca arranca.
        refresh();
    }
}
