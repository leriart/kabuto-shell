import Quickshell
import Quickshell.Io
import QtQuick

// Actividades de KDE a través de `kabuto-wm activities`. Sólo consulta bajo
// demanda (el panel llama `refresh()` al activarse o abrir el menú) y pasa
// las acciones por un único proceso con cola para que no se solapen; al
// terminar la última acción se refresca el estado real.
Item {
    id: root

    property bool available: false
    property string current: ""
    property string currentName: ""
    property var activities: []
    property bool loaded: false
    property bool querying: false
    property bool actionRunning: false

    // System Settings sólo se ofrece si `systemsettings` existe en el PATH.
    property bool settingsAvailable: false

    property bool settingsChecked: false
    property bool pendingRefresh: false
    property var actionQueue: []
    property string actionError: ""
    property string workerKind: ""

    signal actionFailed(string message)

    readonly property bool hasMultiple: root.activities.length > 1

    function clearStatus() {
        root.available = false;
        root.current = "";
        root.currentName = "";
        root.activities = [];
    }

    function sanitizeStatus(payload) {
        const result = {
            available: false,
            current: "",
            currentName: "",
            activities: []
        };
        if (!payload || typeof payload !== "object" || Array.isArray(payload))
            return result;

        result.available = payload.available === true;
        const rawActivities = Array.isArray(payload.activities)
            ? payload.activities : [];
        const seen = ({});
        for (let i = 0; i < rawActivities.length; ++i) {
            const entry = rawActivities[i];
            if (!entry || typeof entry !== "object")
                continue;
            const id = typeof entry.id === "string" ? entry.id.trim() : "";
            if (id.length === 0 || seen[id])
                continue;
            seen[id] = true;
            const name = typeof entry.name === "string"
                ? entry.name.trim() : "";
            result.activities.push({ id: id, name: name });
        }

        result.current = typeof payload.current === "string"
            ? payload.current.trim() : "";
        result.currentName = typeof payload.currentName === "string"
            ? payload.currentName.trim() : "";
        if (result.currentName.length === 0 && result.current.length > 0) {
            for (let j = 0; j < result.activities.length; ++j) {
                if (result.activities[j].id === result.current) {
                    result.currentName = result.activities[j].name;
                    break;
                }
            }
        }
        return result;
    }

    function parseStatus(raw) {
        const text = String(raw || "").trim();
        if (text.length === 0)
            return root.sanitizeStatus(null);
        try {
            return root.sanitizeStatus(JSON.parse(text));
        } catch (error) {
            // Respuesta incompleta o corrupta: estado vacío, sin romper la UI.
            return root.sanitizeStatus(null);
        }
    }

    function applyStatus(raw) {
        const status = root.parseStatus(raw);
        root.available = status.available;
        root.current = status.current;
        root.currentName = status.currentName;
        root.activities = status.activities;
        root.loaded = true;
    }

    function startStatus() {
        root.workerKind = "status";
        root.querying = true;
        worker.command = ["kabuto-wm", "activities", "status"];
        worker.running = true;
    }

    function startAction(command) {
        root.actionRunning = true;
        root.querying = false;
        root.workerKind = "action";
        root.actionError = "";
        worker.command = command;
        worker.running = true;
    }

    function queueAction(command) {
        if (!root.available || !Array.isArray(command) || command.length === 0)
            return;
        if (root.actionRunning || (worker.running && root.workerKind === "action")) {
            const queue = root.actionQueue.slice();
            queue.push(command);
            root.actionQueue = queue;
            return;
        }
        if (worker.running && root.workerKind === "status") {
            const queue = root.actionQueue.slice();
            queue.push(command);
            root.actionQueue = queue;
            return;
        }
        root.startAction(command);
    }

    function refresh() {
        root.checkSettingsTool();
        if (root.actionRunning || root.actionQueue.length > 0)
            return;
        if (worker.running) {
            if (root.workerKind === "status")
                root.pendingRefresh = true;
            return;
        }
        root.pendingRefresh = false;
        root.startStatus();
    }

    function next() {
        root.queueAction(["kabuto-wm", "activities", "next"]);
    }

    function prev() {
        root.queueAction(["kabuto-wm", "activities", "prev"]);
    }

    function setActivity(id) {
        const value = String(id || "").trim();
        // Mismo patrón seguro que valida el backend antes de ejecutar la acción.
        if (!/^[A-Za-z0-9][A-Za-z0-9-]{0,127}$/.test(value))
            return;
        root.queueAction(["kabuto-wm", "activities", "set", value]);
    }

    function checkSettingsTool() {
        if (root.settingsChecked || settingsProbe.running)
            return;
        root.settingsChecked = true;
        settingsProbe.running = true;
    }

    function openSettings() {
        if (!root.settingsAvailable)
            return false;
        // Fuera del cgroup del servicio: reiniciar la shell no debe cerrar
        // los Ajustes del Sistema recién abiertos.
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "--collect",
            "systemsettings", "kcm_activities"]);
        return true;
    }

    Process {
        id: worker
        command: []

        stdout: StdioCollector {
            id: workerOutput

            onStreamFinished: {
                if (root.workerKind === "status")
                    root.applyStatus(workerOutput.text);
            }
        }

        stderr: StdioCollector {
            id: workerError

            onStreamFinished: {
                const message = String(workerError.text || "").trim();
                if (message.length > 0)
                    root.actionError = message;
            }
        }

        onExited: (exitCode) => {
            const kind = root.workerKind;
            root.workerKind = "";
            if (kind === "status") {
                root.querying = false;
                if (root.actionQueue.length > 0) {
                    const nextCommand = root.actionQueue[0];
                    root.actionQueue = root.actionQueue.slice(1);
                    root.startAction(nextCommand);
                    return;
                }
                if (root.pendingRefresh) {
                    root.pendingRefresh = false;
                    Qt.callLater(root.refresh);
                }
                return;
            }
            if (kind !== "action")
                return;
            root.actionRunning = false;
            if (exitCode !== 0) {
                const message = root.actionError.length > 0
                    ? root.actionError : "No se pudo cambiar de actividad";
                root.actionFailed(message);
            }
            if (root.actionQueue.length > 0 && root.available) {
                const nextCommand = root.actionQueue[0];
                root.actionQueue = root.actionQueue.slice(1);
                root.startAction(nextCommand);
                return;
            }
            root.actionQueue = [];
            root.pendingRefresh = false;
            root.startStatus();
        }
    }

    Process {
        id: settingsProbe
        command: ["which", "systemsettings"]

        stdout: StdioCollector {
            onStreamFinished: {
                root.settingsAvailable = String(text || "").trim().length > 0;
            }
        }

        onExited: (exitCode) => {
            if (exitCode !== 0)
                root.settingsAvailable = false;
        }
    }
}
