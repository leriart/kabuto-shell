import Quickshell
import Quickshell.Io
import QtQuick

// Servicio global de escritorios: una sola instancia para todas las barras.
// Habla con kabuto-wm (kwin o niri); la ocupación y el estado vienen en
// el mismo JSON. El caché local sigue de respaldo si el CLI falla.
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

    // El watcher es un proceso largo: si muere se relanza con backoff suave.
    property int watcherRetryDelay: 1000
    property real watcherStartedAt: 0

    readonly property var desks: queriedDesks.length > 0
        ? queriedDesks
        : (root.queryOk ? [] : stateAdapter.desktops)
    readonly property string currentId: queriedCurrentId.length > 0
        ? queriedCurrentId
        : (root.queryOk ? "" : stateAdapter.current)

    readonly property bool occupancyKnown:
        queriedOccupied.length > 0 || (stateFile.loaded && !root.queryOk)

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.cache/ezku-desktops.json"
        watchChanges: true
        printErrors: false
        onFileChanged: {
            reload();
            // El puente KWin actualiza perOutput/focusedScreen en este caché
            // unos ms después de cambiar de escritorio. Sin releer el CLI,
            // el pager se quedaba con el perOutput anterior (p. ej. pulsar 1
            // seguía iluminando el 4). Se agrupa el aviso para no lanzar un
            // proceso por cada cambio de geometría de ventana.
            if (root.queryOk)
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

    function occupiedIds(screenName) {
        if (queriedOccupiedPerOutput && screenName
                && queriedOccupiedPerOutput[screenName] !== undefined)
            return queriedOccupiedPerOutput[screenName];
        if (queriedOccupied.length > 0)
            return queriedOccupied;
        if (root.queryOk)
            return [];
        const perScreen = stateAdapter.occupiedPerOutput;
        if (screenName && perScreen && perScreen[screenName] !== undefined)
            return perScreen[screenName];
        return stateAdapter.occupied;
    }

    function desksForScreen(screenName) {
        const queried = queriedPerOutputDesktops;
        if (screenName && queried && Array.isArray(queried[screenName])
                && queried[screenName].length > 0)
            return queried[screenName];
        if (root.queryOk)
            return root.desks;
        const cached = stateAdapter.perOutputDesktops;
        if (screenName && cached && Array.isArray(cached[screenName])
                && cached[screenName].length > 0)
            return cached[screenName];
        return root.desks;
    }

    function screenCurrentId(screenName) {
        // En la pantalla activa (o si el puente todavía no ha publicado
        // focusedScreen) manda el `current` recién leído de KWin: así el
        // resaltado cambia al instante sin esperar a que el caché del puente
        // actualice perOutput. Las demás pantallas usan su mapa perOutput.
        const focused = queriedFocusedScreen
            || (root.queryOk ? "" : stateAdapter.focusedScreen);
        if (root.currentId.length > 0
                && (!screenName || focused === "" || focused === screenName))
            return root.currentId;
        const map = queriedPerOutput && Object.keys(queriedPerOutput).length > 0
            ? queriedPerOutput
            : (root.queryOk ? ({}) : stateAdapter.perOutput);
        if (screenName && map && typeof map[screenName] === "string"
                && map[screenName].length > 0)
            return map[screenName];
        return root.currentId;
    }

    // Resalta el escritorio destino en cuanto se pide el cambio. El estado
    // real de KWin llega después por watch-workspaces y corrige si falló.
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
            || focused === screenName;
    }

    function refresh() {
        if (!fetch.running)
            fetch.running = true;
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
            if (item && (item.id === currentId || item.active === true)) {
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

    function applyState(doc) {
        if (!doc || typeof doc !== "object")
            return;
        root.queryOk = true;
        if (Array.isArray(doc.desktops))
            root.queriedDesks = doc.desktops;
        if (typeof doc.current === "string")
            root.queriedCurrentId = doc.current;
        if (Array.isArray(doc.occupied))
            root.queriedOccupied = doc.occupied;
        if (doc.perOutput && typeof doc.perOutput === "object")
            root.queriedPerOutput = doc.perOutput;
        if (doc.perOutputDesktops && typeof doc.perOutputDesktops === "object")
            root.queriedPerOutputDesktops = doc.perOutputDesktops;
        if (doc.occupiedPerOutput && typeof doc.occupiedPerOutput === "object")
            root.queriedOccupiedPerOutput = doc.occupiedPerOutput;
        if (typeof doc.focusedScreen === "string")
            root.queriedFocusedScreen = doc.focusedScreen;
    }

    Process {
        id: fetch
        command: ["kabuto-wm", "workspaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.applyState(JSON.parse(text));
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
                } catch (e) { }
            }
        }
        onRunningChanged: {
            if (running)
                root.watcherStartedAt = Date.now();
        }
        onExited: {
            const lived = Date.now() - root.watcherStartedAt;
            watcherRestart.interval = lived > 30000 ? 1000 : root.watcherRetryDelay;
            root.watcherRetryDelay = lived > 30000
                ? 2000
                : Math.min(root.watcherRetryDelay * 2, 30000);
            watcherRestart.restart();
        }
    }

    Component.onCompleted: {
        console.log("WorkspacesService init");
        refresh();
    }
}
