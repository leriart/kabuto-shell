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
    property real watcherStartedAt: 0
    property bool watcherRetryPending: false

    onEnabledChanged: {
        if (root.enabled) {
            root.watcherRetryDelay = 1200;
            root.watcherRetryPending = false;
            root.watcherStartedAt = 0;
        } else {
            restartTimer.stop();
            root.watcherRetryPending = false;
        }
    }

    // Crea el archivo vacío antes de que FileView intente leerlo.
    Process {
        id: ensureFile
        running: true
        command: [
            "bash", "-c",
            "mkdir -p \"$1\"; [ -f \"$2\" ] || printf '%s\\n' '{\"items\":[]}' > \"$2\"",
            "bash",
            root.historyDir,
            root.historyPath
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
            "bash", "-c",
            "mkdir -p \"$1\"; [ -f \"$2\" ] || printf '%s\\n' '{\"enabled\":true}' > \"$2\"",
            "bash",
            ThemeStyle.configDir,
            root.settingsPath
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
            restartTimer.interval = lived > 30000 ? 1200 : root.watcherRetryDelay;
            root.watcherRetryDelay = lived > 30000
                ? 2400
                : Math.min(root.watcherRetryDelay * 2, 30000);
            root.watcherRetryPending = true;
            restartTimer.restart();
        }
    }

    Timer {
        id: restartTimer
        interval: root.watcherRetryDelay
        repeat: false
        onTriggered: {
            root.watcherRetryPending = false;
        }
    }

    // Las mutaciones del historial pasan por el binario Go, que usa el mismo
    // flock y escritura atómica que el watcher; después se relee el FileView.
    Process {
        id: clearProcess
        command: ["kabuto-clipboard", "clear"]
        onExited: file.reload()
    }

    Process {
        id: removeProcess
        command: ["kabuto-clipboard", "remove", "--index", "0"]
        onExited: file.reload()
    }

    function clear() {
        if (clearProcess.running)
            return;
        clearProcess.command = ["kabuto-clipboard", "clear"];
        clearProcess.running = true;
    }

    function removeAt(index) {
        const value = Number(index);
        if (!isFinite(value) || Math.floor(value) !== value || value < 0)
            return;
        if (removeProcess.running)
            return;
        removeProcess.command = [
            "kabuto-clipboard", "remove", "--index", String(value)
        ];
        removeProcess.running = true;
    }
}
