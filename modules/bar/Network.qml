import Quickshell
import Quickshell.Networking
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../icons"

// Indicador de red (NetworkManager vía Quickshell.Networking).
Item {
    id: root

    // Abre Configs rápidas (donde están el interruptor y las redes WiFi).
    signal activated()

    implicitWidth: 28
    implicitHeight: 26

    // Networking.devices es un ObjectModel; hay que usar .values.
    readonly property var devs: Networking.devices ? Networking.devices.values : []

    readonly property bool hasWired: {
        for (const dev of root.devs) {
            if (dev.connected && dev.type === DeviceType.Wired)
                return true;
        }
        return false;
    }

    readonly property bool hasWifi: {
        for (const dev of root.devs) {
            if (dev.connected && dev.type === DeviceType.Wifi)
                return true;
        }
        return false;
    }

    // Si ambas están conectadas, Ethernet tiene prioridad.
    readonly property string kind: root.hasWired ? "wired"
        : root.hasWifi ? "wifi"
        : "off"

    readonly property string lineIconName: root.kind === "wired"
        ? "wired"
        : root.kind === "wifi" ? "wifi" : "wifi-off"

    readonly property string iconSource: root.kind === "wired"
        ? IconResolver.firstOf([
            "network-wired-symbolic", "network-wired",
            "network-wired-activated", "network-workgroup"])
        : root.kind === "wifi"
        ? IconResolver.firstOf([
            Qt.resolvedUrl("../../assets/icons/bar/network-wifi.svg"),
            "network-wireless-symbolic", "network-wireless-signal-excellent-symbolic",
            "network-wireless-connected-symbolic", "network-wireless-connected",
            "network-wireless"])
        : IconResolver.firstOf([
            "network-wireless-offline-symbolic", "network-wireless-disabled-symbolic",
            "network-wireless-disconnected-symbolic", "network-wireless-disconnected",
            "network-wireless-offline", "network-wireless"])

    // Mismo círculo de fondo que el selector de perfil de energía.
    Rectangle {
        anchors.centerIn: parent
        width: 26
        height: 26
        radius: width / 2
        color: root.kind === "off"
            ? (hover.hovered
                ? Qt.lighter(Theme.chipHover, 1.45)
                : Qt.lighter(Theme.chipHover, 1.3))
            : (hover.hovered
                ? Qt.lighter(Theme.m3Primary, 1.08)
                : Theme.m3Primary)

        Behavior on color {
            ColorAnimation { duration: Theme.durFast; easing.type: Easing.OutCubic }
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    LineIcon {
        id: lineIcon
        anchors.centerIn: parent
        name: root.lineIconName
        size: 16
        color: root.kind === "off" ? Theme.iconTintMuted : Theme.m3OnPrimary
    }

    // Respaldo temático si algún día falta el SVG lineal.
    IconImage {
        anchors.centerIn: parent
        implicitSize: 16
        source: root.iconSource
        visible: !lineIcon.available
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.kind === "off" ? Theme.iconTintMuted : Theme.m3OnPrimary
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
