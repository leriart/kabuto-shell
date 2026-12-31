import QtQuick
import QtQuick.Effects
import "../../components"
import "../../theme"

// Botón de aplicaciones de la barra. Quickshell 0.3 no expone atajos
// globales, así que el menú se abre desde aquí.
Item {
    id: root

    // En la barra vertical el resto de botones lleva un círculo de fondo
    // permanente; el lanzador lleva el kanji limpio.
    signal activated()
    // Clic derecho: abre el launcher directamente en la galería de fondos.
    signal wallpaperRequested()

    implicitWidth: 28
    implicitHeight: 26

    Rectangle {
        anchors.centerIn: parent
        width: 26
        height: 26
        radius: width / 2
        // Sólo al pasar el puntero: el kanji va sin fondo en ambas barras.
        // Control diminuto con contrato exacto de token en los tests de
        // barra; se queda con Theme.chipHover en vez de un Canvas por botón.
        // El fondo base es transparente y el hover vive en una capa hija que
        // anima su opacidad: interpolar color hacia "transparent" pasa por
        // tonos negros a mitad de fundido.
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.chipHover
            opacity: hover.hovered ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
            }
        }
    }

    HoverHandler {
        enabled: !HandheldMode.enabled
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    // Kanji 兜 (kabuto) en el color de enfasis. El logo de la distro sólo
    // aparece si el tema de iconos lo trae, así que el botón acababa con un
    // icono genérico que no destacaba en la barra.
    Text {
        anchors.centerIn: parent
        text: "兜"
        color: Theme.m3Primary
        font.family: Theme.fontJP
        font.pixelSize: 17
        font.weight: Font.DemiBold
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        property bool longPressHandled: false

        onPressed: longPressHandled = false
        onPressAndHold: {
            if (!HandheldMode.enabled)
                return;
            longPressHandled = true;
            root.wallpaperRequested();
        }
        onClicked: function(mouse) {
            if (longPressHandled) {
                longPressHandled = false;
                return;
            }
            if (mouse.button === Qt.RightButton)
                root.wallpaperRequested();
            else
                root.activated();
        }
    }

    IconTooltip {
        targetItem: root
        text: "Aplicaciones"
        hovered: hover.hovered
        placement: ShellLayout.effectiveBarPosition
    }
}
