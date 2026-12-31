pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Umbrales de aviso de batería configurables y compartidos por toda la shell.
//
// Se guardan en ~/.config/kabuto/battery.json (respetando XDG_CONFIG_HOME)
// con los valores por defecto warningThreshold=20, criticalThreshold=10 y
// enabled=true. La lectura tolera archivos ausentes, corruptos o con valores
// fuera de rango; la escritura es atómica (.tmp + rename) y conserva
// cualquier clave futura que ya tuviera el archivo.
QtObject {
    id: root

    readonly property int warningMin: 5
    readonly property int warningMax: 50
    readonly property int criticalMin: 1

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string configPath: root.configDir + "/battery.json"

    property int warningThreshold: 20
    property int criticalThreshold: 10
    property bool enabled: true
    property bool loaded: false
    property bool syncing: false
    property bool savePending: false

    function normalizeWarning(value) {
        if (typeof value !== "number" || !isFinite(value))
            return 20;
        const rounded = Math.round(value);
        if (rounded < root.warningMin || rounded > root.warningMax)
            return 20;
        return rounded;
    }

    function normalizeCritical(value, warning) {
        const fallback = Math.min(10, Math.max(root.criticalMin, warning - 1));
        if (typeof value !== "number" || !isFinite(value))
            return fallback;
        const rounded = Math.round(value);
        if (rounded < root.criticalMin || rounded >= warning)
            return fallback;
        return rounded;
    }

    function applyText(text) {
        let parsed = {};
        try {
            const value = JSON.parse(String(text));
            if (value !== null && typeof value === "object"
                    && !Array.isArray(value))
                parsed = value;
        } catch (error) {
            parsed = {};
        }
        const warning = root.normalizeWarning(parsed.warningThreshold);
        const critical = root.normalizeCritical(
            parsed.criticalThreshold, warning);
        const enabled = parsed.enabled !== false;
        // Si el usuario ya cambió algo antes de terminar la carga (o hay un
        // guardado en cola o en vuelo), su intención manda: no se pisa con el
        // archivo.
        const saveQueued = typeof saveTimer !== "undefined"
            && saveTimer.running === true;
        const saveInFlight = typeof writer !== "undefined"
            && writer.running === true;
        if (!root.savePending && !saveQueued && !saveInFlight) {
            root.syncing = true;
            root.warningThreshold = warning;
            root.criticalThreshold = critical;
            root.enabled = enabled;
            root.syncing = false;
        }
        root.loaded = true;
    }

    function setWarningThreshold(value) {
        if (typeof value !== "number" || !isFinite(value))
            return false;
        const next = Math.round(value);
        if (next < root.warningMin || next > root.warningMax)
            return false;
        let nextCritical = root.criticalThreshold;
        if (nextCritical >= next)
            nextCritical = Math.max(root.criticalMin, next - 1);
        if (next === root.warningThreshold
                && nextCritical === root.criticalThreshold)
            return false;
        root.warningThreshold = next;
        root.criticalThreshold = nextCritical;
        root.scheduleSave();
        return true;
    }

    function setCriticalThreshold(value) {
        if (typeof value !== "number" || !isFinite(value))
            return false;
        const next = Math.round(value);
        if (next < root.criticalMin || next >= root.warningThreshold)
            return false;
        if (next === root.criticalThreshold)
            return false;
        root.criticalThreshold = next;
        root.scheduleSave();
        return true;
    }

    function setEnabled(value) {
        const next = value === true;
        if (next === root.enabled)
            return false;
        root.enabled = next;
        root.scheduleSave();
        return true;
    }

    function toggleEnabled() {
        return root.setEnabled(!root.enabled);
    }

    // kabuto-state fusiona sólo las claves de batería con bloqueo y rename
    // atómico, conservando cualquier clave futura del archivo.
    function scheduleSave() {
        if (!root.loaded) {
            // Recordar el cambio ya mismo (aunque el temporizador no haya
            // vencido) para no perderlo cuando llegue la carga inicial.
            root.savePending = true;
            return;
        }
        saveTimer.restart();
    }

    function flushSave() {
        // No escribir los valores por defecto antes de terminar la carga
        // inicial: se perdería lo guardado en battery.json.
        if (!root.loaded) {
            root.savePending = true;
            return;
        }
        if (writer.running) {
            root.savePending = true;
            return;
        }
        root.savePending = false;
        writer.command = [
            "kabuto-state", "merge", root.configPath,
            JSON.stringify({
                "warningThreshold": root.warningThreshold,
                "criticalThreshold": root.criticalThreshold,
                "enabled": root.enabled
            })
        ];
        writer.running = true;
    }

    onLoadedChanged: {
        if (root.loaded && root.savePending)
            root.flushSave();
    }

    property Timer saveTimerObject: Timer {
        id: saveTimer
        interval: 80
        repeat: false
        onTriggered: root.flushSave()
    }

    property Process writerObject: Process {
        id: writer
        onExited: {
            if (root.savePending)
                root.flushSave();
        }
    }

    property FileView fileObject: FileView {
        id: file
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyText(file.text())
        onLoadFailed: root.loaded = true
    }
}
