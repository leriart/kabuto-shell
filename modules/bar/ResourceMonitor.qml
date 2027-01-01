import Quickshell
import Quickshell.Widgets
import QtQuick
import "../../theme"
import "../icons"

// CPU, RAM, GPU, swap/zram y red.
// Los valores llegan del ResourceMonitorService global y cada anillo se
// puede apagar desde el panel "Monitor del sistema" del submenú.
Item {
    id: root

    property int cpu: 0
    property int ram: 0
    property int gpu: 0
    property int swap: 0
    property int network: 0
    property int temperature: 0

    // Servicio global: guarda qué medidores están apagados para que el
    // estado sea el mismo en todas las barras.
    property var resources: null

    // Barra abajo: los globos de ayuda de los anillos abren hacia arriba.
    property bool tipAbove: false

    // Barra vertical: los anillos se apilan en columna.
    property bool vertical: false

    // Barra pegada al borde izquierdo: los globos salen hacia la derecha.
    property bool barAtLeft: false
    // Pantalla de la barra para posicionar los globos en su monitor.
    property var barScreen: null

    // Al pulsar cualquier anillo se abre la categoría del monitor del
    // sistema en el menú secundario.
    signal activated()

    readonly property string networkSource: IconResolver.firstOf([
        "network-transmit-receive", "network-wired", "network-wireless"])

    function isHidden(key) {
        return resources ? resources.isHidden(key) : false;
    }

    readonly property bool anyRingVisible: !isHidden("cpu")
        || !isHidden("ram") || !isHidden("gpu") || !isHidden("swap")
        || !isHidden("network") || !isHidden("temp") || !isHidden("disks")
    property bool wantsVisible: root.anyRingVisible

    implicitWidth: grid.implicitWidth
    implicitHeight: root.vertical ? grid.implicitHeight : Theme.barHeight

    Grid {
        id: grid
        // Una fila con los anillos activos; uno por fila en vertical.
        columns: root.vertical ? 1 : 7
        flow: Grid.LeftToRight
        anchors.verticalCenter: root.vertical ? undefined : parent.verticalCenter
        anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
        columnSpacing: 4
        rowSpacing: 4

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "CPU"
            value: root.cpu
            visible: !root.isHidden("cpu")
            iconName: "cpu"
            iconSource: IconResolver.firstOf([
                "cpu", "indicator-sensors-cpu", "utilities-system-monitor", "computer"])
        }

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "RAM"
            value: root.ram
            visible: !root.isHidden("ram")
            iconName: "ram"
            iconSource: IconResolver.firstOf([
                "memory", "indicator-sensors-memory", "media-flash", "media-floppy"])
        }

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "GPU"
            value: root.gpu
            visible: !root.isHidden("gpu")
            iconName: "gpu"
            iconSource: IconResolver.firstOf([
                "video-card", "indicator-sensors-gpu", "video-display", "computer"])
        }

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "Swap"
            value: root.swap
            visible: !root.isHidden("swap")
            iconName: "swap"
            iconSource: IconResolver.firstOf([
                "drive-harddisk", "drive-harddisk-solidstate", "media-floppy"])
        }

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "Red"
            value: root.network
            customTipText: root.resources
                ? ("Red · ↓ " + root.resources.formatRate(root.resources.networkRxBytes)
                    + "  ↑ " + root.resources.formatRate(root.resources.networkTxBytes))
                : ""
            visible: !root.isHidden("network")
            iconName: "network"
            iconSource: root.networkSource
        }

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "Temp"
            value: root.temperature
            unit: "°C"
            visible: !root.isHidden("temp")
            iconName: "temp"
            iconSource: IconResolver.firstOf([
                "temperature", "thermometer", "indicator-sensors-temperature", "weather-clear"])
        }

        ResourceRing {
            tipAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            barScreen: root.barScreen
            label: "Discos"
            value: root.resources ? root.resources.diskUsage : 0
            customTipText: root.resources ? root.resources.disksSummaryTip() : ""
            visible: !root.isHidden("disks")
            iconName: "disks"
            iconSource: IconResolver.firstOf([
                "drive-harddisk-root", "drive-multidisk",
                "drive-harddisk-solidstate", "drive-harddisk"])
        }
    }

    // Capa de clic por encima de los anillos: los anillos sólo muestran el
    // globo de ayuda, así que aquí llega el clic que abre el monitor.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
