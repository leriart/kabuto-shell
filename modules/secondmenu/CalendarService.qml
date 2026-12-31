import Quickshell
import Quickshell.Io
import QtQuick

// Eventos de los calendarios iCal vinculados. kabuto-gcal descarga, cachea y
// publica un JSON normalizado; aquí sólo se habla con él.
Item {
    id: root

    property var calendars: []
    property var byDay: ({})
    property var errors: []
    property bool ready: false
    property bool loading: false
    property bool linked: false
    property bool stale: false
    property bool pendingRefresh: false
    property string rangeFrom: ""
    property string rangeTo: ""
    // El panel puede diferir la primera consulta hasta después del primer
    // fotograma; por defecto el servicio sigue disponible al instante.
    property bool active: true

    function refresh() {
        if (root.rangeFrom.length === 0 || root.rangeTo.length === 0)
            return;
        if (proc.running) {
            root.pendingRefresh = true;
            return;
        }
        root.loading = true;
        proc.running = true;
    }

    function setRange(from, to) {
        if (from === root.rangeFrom && to === root.rangeTo)
            return;
        root.rangeFrom = from;
        root.rangeTo = to;
        root.refresh();
    }

    function eventsForDay(key) {
        return root.byDay && root.byDay[key] ? root.byDay[key] : [];
    }

    function calendarIds() {
        const ids = [];
        for (let i = 0; i < root.calendars.length; ++i) {
            const item = root.calendars[i];
            if (item.enabled)
                ids.push(item.id);
        }
        return ids;
    }

    Process {
        id: proc
        command: [
            "kabuto-gcal", "events",
            "--from", root.rangeFrom,
            "--to", root.rangeTo
        ]

        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                const raw = String(text || "").trim();
                if (!raw) {
                    root.ready = false;
                    root.errors = [{ id: "", name: "",
                        message: "No se pudo leer la respuesta de kabuto-gcal" }];
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    root.calendars = data && data.calendars ? data.calendars : [];
                    root.byDay = data && data.by_day ? data.by_day : ({});
                    root.stale = !!(data && data.stale);
                    root.errors = data && data.errors ? data.errors : [];
                    if (data && data.error)
                        root.errors = [{ id: "", name: "", message: data.error }];
                    // `linked` significa que hay calendarios configurados,
                    // aunque todos estén desactivados en un momento dado.
                    root.linked = (root.calendars || []).length > 0;
                    root.ready = true;
                } catch (error) {
                    root.ready = false;
                    root.errors = [{ id: "", name: "",
                        message: "Respuesta inválida de kabuto-gcal" }];
                }
            }
        }

        onExited: function(exitCode) {
            root.loading = false;
            if (exitCode !== 0 && root.errors.length === 0) {
                root.ready = false;
                root.errors = [{ id: "", name: "",
                    message: "kabuto-gcal terminó con error (" + exitCode + ")" }];
            }
            if (root.pendingRefresh) {
                root.pendingRefresh = false;
                Qt.callLater(root.refresh);
            }
        }
    }

    Timer {
        interval: 900000
        running: root.active
        repeat: true
        onTriggered: root.refresh()
    }
}
