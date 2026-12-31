import QtQuick
import "../theme"

// Chip con hover animado. No consume clics (HoverHandler, no MouseArea),
// así el widget que lo use pone su propio MouseArea encima.
Rectangle {
    id: chip

    // Los chips que ya pintan su propio fondo (círculo de la barra, cápsula
    // de la bandeja, VolumeChip) apagan esta capa para no duplicar el hover.
    property bool hoverBackground: true

    implicitWidth: 28
    implicitHeight: 26
    radius: 9
    // El fondo base queda transparente; el hover vive en una capa hija que
    // anima sólo su opacidad (interpolar un color hacia "transparent" pasa
    // por tonos negros a mitad de fundido).
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        radius: chip.radius
        color: Theme.chipHover
        opacity: chip.hoverBackground && hover.hovered ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
        }
    }

    HoverHandler {
        enabled: !HandheldMode.enabled
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
}
