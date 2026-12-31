import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Botón compacto para los controles del widget de música.
// No usa fondo permanente: solo ilumina el chip al pasar el cursor.
Item {
    id: root

    property string icon: ""
    property bool available: true

    readonly property bool touchUi: HandheldMode.enabled

    signal activated()

    implicitWidth: root.touchUi ? 36 : 22
    implicitHeight: root.touchUi ? 36 : 24

    StyledSurface {
        anchors.fill: parent
        variant: "focus"
        radius: root.touchUi ? 11 : 7
        showBorder: false
        // En táctil no hay hover: el chip queda visible para dar feedback
        // de pulsación (también al mantener pulsado).
        opacity: root.available
            && (hover.hovered || buttonMouse.pressed || root.touchUi) ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durFast
                easing.type: Easing.OutQuart
            }
        }
    }

    IconImage {
        anchors.centerIn: parent
        implicitSize: root.touchUi ? 18 : 14
        source: IconResolver.source(root.icon, "media-playback-start-symbolic")

        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.available
                ? (hover.hovered ? Theme.iconTintHover : Theme.iconTintMuted)
                : Theme.iconTintMuted
        }
    }

    scale: buttonMouse.pressed ? 0.92 : 1

    Behavior on scale {
        NumberAnimation {
            duration: Theme.durFast
            easing.type: Easing.OutQuart
        }
    }

    MouseArea {
        id: buttonMouse
        anchors.fill: parent
        enabled: root.available
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.activated()
    }

    HoverHandler {
        enabled: !HandheldMode.enabled
        id: hover
        cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    opacity: root.available ? 1.0 : 0.4
}
