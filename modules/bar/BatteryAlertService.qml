import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick

// Avisos de batería baja inspirados en Ambxst: una sola instancia en toda la
// shell (no uno por pantalla). Avisa al cruzar el 20 % y el 10 % sin cargador
// y se rearma al enchufar el cargador.
Item {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool available: root.device !== null
        && root.device !== undefined
        && root.device.type === UPowerDeviceType.Battery
    readonly property int percentage: root.available
        ? Math.max(0, Math.min(100, Math.round(root.device.percentage * 100)))
        : 0
    readonly property bool pluggedIn: root.available
        && (root.device.state === UPowerDeviceState.Charging
            || root.device.state === UPowerDeviceState.FullyCharged)

    property int lastAlertThreshold: 0

    function evaluate() {
        if (!root.available || root.pluggedIn) {
            root.lastAlertThreshold = 0;
            return;
        }
        const pct = root.percentage;
        const threshold = pct <= 10 ? 10 : (pct <= 20 ? 20 : 0);
        if (threshold === 0) {
            root.lastAlertThreshold = 0;
            return;
        }
        if (threshold === root.lastAlertThreshold)
            return;
        root.lastAlertThreshold = threshold;
        root.sendAlert(threshold, pct);
    }

    function sendAlert(threshold, pct) {
        const critical = threshold <= 10;
        const title = critical ? "Batería crítica" : "Batería baja";
        const body = critical
            ? "Queda " + pct + " % de batería. Conecta el cargador o activa Ahorro."
            : "Queda " + pct + " % de batería. Activa Ahorro para estirar la carga.";
        const icon = "battery-caution";
        const timeout = "10000";
        // notify-send habla con nuestro propio NotificationServer, así el
        // aviso sale como chip, suena y queda en el historial. Si no está
        // instalado o falla, se llama a la misma API por gdbus (D-Bus).
        const script = [
            "if command -v notify-send >/dev/null 2>&1; then",
            "  notify-send -a \"$1\" -u \"$2\" -i \"$3\" -t \"$4\" \"$5\" \"$6\" && exit 0",
            "fi",
            "if command -v gdbus >/dev/null 2>&1; then",
            "  if [ \"$2\" = critical ]; then",
            "    hints=\"{'urgency': <byte 2>}\"",
            "  else",
            "    hints=\"{'urgency': <byte 1>}\"",
            "  fi",
            "  exec gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications --method org.freedesktop.Notifications.Notify \"$1\" 0 \"$3\" \"$5\" \"$6\" \"@as []\" \"$hints\" \"$4\"",
            "fi",
            "exit 1"
        ].join("\n");
        Quickshell.execDetached([
            "sh", "-c", script, "caparazon-battery-alert",
            "Caparazón",
            critical ? "critical" : "normal",
            icon,
            timeout,
            title,
            body
        ]);
    }

    onPercentageChanged: root.evaluate()
    onPluggedInChanged: root.evaluate()
    onAvailableChanged: root.evaluate()
    Component.onCompleted: Qt.callLater(root.evaluate)
}
