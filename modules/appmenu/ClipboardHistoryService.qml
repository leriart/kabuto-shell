import Quickshell
import Quickshell.Io
import QtQuick
import "../../theme"

// Historial de portapapeles de la shell. Quickshell sólo expone el contenido
// actual (Quickshell.clipboardText), así que un watcher de wl-paste guarda
// cada cambio en ~/.cache/kabuto/clipboard-history.json. El historial se
// puede desactivar desde Configs (clipboard.json); al desactivarlo se detiene
// el watcher y no se guardan copias nuevas.
Item {
    id: root

    visible: false

    readonly property string cacheHome: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.cache";
    }
    readonly property string historyDir: root.cacheHome + "/kabuto"
    readonly property string historyPath: root.historyDir + "/clipboard-history.json"
    readonly property string settingsPath: ThemeStyle.configDir + "/clipboard.json"
    readonly property var items: {
        const list = adapter.items;
        return list && typeof list.length === "number" ? list : [];
    }
    readonly property bool enabled: clipboardPrefs.enabled

    // El watcher es un proceso largo: si muere al instante se relanza con
    // backoff exponencial (1.2 s → 30 s). Si vivió más de 30 s se reinicia el
    // backoff, igual que en ResourceMonitorService.
    property int watcherRetryDelay: 1200
    // Marca de arranque real del watcher; se inicializa al crear el servicio
    // para que un fallo al lanzarlo no parezca un proceso de larga vida.
    property real watcherStartedAt: Date.now()
    property bool watcherRetryPending: false

    // Las mutaciones se ejecutan de una en una en un único Process. Las
    // entradas se resuelven contra la instantánea visible al pulsar; si el
    // watcher u otra copia añade una entrada mientras la cola trabaja, los
    // índices encolados pueden desplazarse. El backend no cambia, así que la
    // mitigación es serializar y releer tras cada comando.
    property var mutationQueue: []
    property var activeMutation: null

    onEnabledChanged: {
        if (root.enabled) {
            root.watcherRetryDelay = 1200;
            root.watcherRetryPending = false;
            root.watcherStartedAt = Date.now();
        } else {
            restartTimer.stop();
            root.watcherRetryPending = false;
            root.watcherStartedAt = 0;
        }
    }

    // Crea el archivo vacío antes de que FileView intente leerlo.
    Process {
        id: ensureFile
        running: true
        command: [
            "kabuto-state", "ensure", root.historyPath, '{"items":[]}'
        ]
        onExited: file.reload()
    }

    FileView {
        id: file
        path: root.historyPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property var items: []
        }
    }

    // Preferencia de privacidad: si falta el archivo, el historial queda
    // activado por defecto.
    FileView {
        id: clipboardPrefsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.settingsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: clipboardPrefs.enabled = true

        JsonAdapter {
            id: clipboardPrefs
            property bool enabled: true
        }
    }

    // Crea clipboard.json si falta para que FileView vigile los cambios
    // posteriores del interruptor de Configs.
    Process {
        id: ensurePrefsFile
        running: true
        command: [
            "kabuto-state", "ensure", root.settingsPath, '{"enabled":true}'
        ]
        onExited: clipboardPrefsFile.reload()
    }

    Process {
        id: watcher
        running: root.enabled && !root.watcherRetryPending
        command: [
            "wl-paste",
            "--watch",
            "kabuto-clipboard"
        ]
        onRunningChanged: {
            if (running)
                root.watcherStartedAt = Date.now();
        }
        onExited: {
            if (!root.enabled)
                return;
            const lived = Date.now() - root.watcherStartedAt;
            if (lived > 30000) {
                root.watcherRetryDelay = 1200;
                restartTimer.interval = root.watcherRetryDelay;
            } else {
                restartTimer.interval = root.watcherRetryDelay;
                root.watcherRetryDelay = Math.min(root.watcherRetryDelay * 2, 30000);
            }
            root.watcherRetryPending = true;
            restartTimer.restart();
        }
    }

    Timer {
        id: restartTimer
        interval: root.watcherRetryDelay
        repeat: false
        onTriggered: {
            // Se cuenta desde el intento de relanzar: si el proceso ni
            // siquiera llega a arrancar, el backoff sigue creciendo en vez
            // de reiniciarse a 1.2 s en bucle.
            root.watcherStartedAt = Date.now();
            root.watcherRetryPending = false;
        }
    }

    // Las mutaciones del historial pasan por el binario Go, que usa el mismo
    // flock y escritura atómica que el watcher; después se relee el FileView.
    // Un único Process ejecuta la cola en orden para que dos acciones
    // seguidas no se pisen ni muten el índice de la otra.
    Process {
        id: mutationProcess
        onExited: {
            root.activeMutation = null;
            file.reload();
            root.runNextMutation();
        }
    }

    function enqueueMutation(command) {
        const queue = root.mutationQueue.slice();
        queue.push(command);
        root.mutationQueue = queue;
        root.runNextMutation();
    }

    function runNextMutation() {
        if (mutationProcess.running || root.mutationQueue.length === 0)
            return;
        const next = root.mutationQueue[0];
        root.mutationQueue = root.mutationQueue.slice(1);
        root.activeMutation = next;
        mutationProcess.command = next;
        mutationProcess.running = true;
    }

    // keepPinned=true borra sólo las entradas no fijadas.
    function clear(keepPinned) {
        root.enqueueMutation(keepPinned === true
            ? ["kabuto-clipboard", "clear", "--keep-pinned"]
            : ["kabuto-clipboard", "clear"]);
    }

    function removeAt(index) {
        const value = Number(index);
        if (!isFinite(value) || Math.floor(value) !== value || value < 0)
            return;
        root.enqueueMutation([
            "kabuto-clipboard", "remove", "--index", String(value)
        ]);
    }

    function pinAt(index) {
        const value = Number(index);
        if (!isFinite(value) || Math.floor(value) !== value || value < 0)
            return;
        root.enqueueMutation([
            "kabuto-clipboard", "pin", "--index", String(value)
        ]);
    }

    function unpinAt(index) {
        const value = Number(index);
        if (!isFinite(value) || Math.floor(value) !== value || value < 0)
            return;
        root.enqueueMutation([
            "kabuto-clipboard", "unpin", "--index", String(value)
        ]);
    }
}
