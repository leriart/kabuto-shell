import Quickshell
import Quickshell.Io
import QtQuick

// Tiempo de sesión activa. session.sh devuelve "<kind> <epoch>": se usa el
// último ActiveEnterTimestamp de loginctl y, si no hay, el arranque del equipo.
// El epoch se lee una sola vez (primera activación o refresh explícito) y la
// etiqueta se recalcula en local en cada tick, sin relanzar el script cada
// minuto.
Item {
    id: root

    property string label: ""
    property bool systemWide: false
    // Los paneles que difieren la carga ponen active en false al crearse.
    property bool active: true
    // Epoch en segundos de la primera lectura válida; null hasta leerla.
    property var startEpoch: null

    readonly property string scriptPath: String(Qt.resolvedUrl("session.sh"))
        .replace(/^file:\/\//, "")

    // Relanza el script sólo en la primera activación o en un refresh
    // explícito de quien consume el servicio.
    function refresh() {
        proc.running = true;
    }

    // Recalcula la etiqueta desde el epoch cacheado, sin tocar el disco.
    function relabel() {
        if (root.startEpoch === null || root.startEpoch === undefined)
            return;
        root.label = root.formatDuration(Date.now() - root.startEpoch * 1000);
    }

    function formatDuration(ms) {
        const mins = Math.max(0, Math.floor(ms / 60000));
        const days = Math.floor(mins / 1440);
        const hours = Math.floor((mins % 1440) / 60);
        const minutes = mins % 60;
        if (days > 0)
            return days + " d " + hours + " h";
        if (hours > 0)
            return hours + " h " + minutes + " min";
        return minutes + " min";
    }

    Process {
        id: proc
        command: ["bash", root.scriptPath]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = String(text || "").trim().split(/\s+/);
                const epoch = Number(parts[1]);
                if (!parts[0] || isNaN(epoch)) {
                    root.startEpoch = null;
                    root.label = "";
                    return;
                }
                root.systemWide = parts[0] === "system";
                root.startEpoch = epoch;
                root.relabel();
            }
        }
    }

    onActiveChanged: if (root.active) root.refresh()

    Timer {
        interval: 60000
        running: root.active
        repeat: true
        onTriggered: root.relabel()
    }

    Component.onCompleted: if (root.active) root.refresh()
}
