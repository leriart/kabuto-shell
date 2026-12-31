import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Tile compacto de Configs rápidas: un rectángulo pequeño con el icono, el
// nombre y el estado. Las que llevan desplegable o slider no caben así y
// siguen siendo rectangulares y anchas.
StyledSurface {
    id: root

    property string iconSource: ""
    // Si se indica, el icono lineal propio tiene prioridad con respaldo del tema.
    property string lineIconName: ""
    property string title: ""
    property string stateText: ""
    property bool active: false
    property bool available: true
    // Una cápsula apagada no se pinta de acento, aunque su estado sea activo.
    readonly property bool accented: root.active && root.available

    // Los colores siguen al fondo con animación: sin esto el icono saltaba
    // de golpe mientras el chip se fundía. No son de sólo lectura porque un
    // Behavior asigna el valor que anima.
    property color iconColor: root.accented
        ? Theme.surfaceItemColor("primary") : Theme.iconTint
    property color textColor: root.accented
        ? Theme.surfaceItemColor("primary") : Theme.text
    property color stateColor: root.accented
        ? Theme.surfaceItemColor("primary")
        : Theme.textDim

    Behavior on iconColor {
        ColorAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
    }

    Behavior on textColor {
        ColorAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
    }

    Behavior on stateColor {
        ColorAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
    }

    signal activated()

    // El ancho y el alto los fija la rejilla del panel: esta última estira
    // las tiles en vertical para llenar la categoría.
    readonly property bool touchUi: HandheldMode.enabled
    implicitWidth: 128
    implicitHeight: 56 + (root.touchUi ? 12 : 0)
    radius: Theme.radius
    variant: root.accented
        ? "primary"
        : (hover.hovered ? "focus" : "chip")
    showBorder: false
    enabled: root.available
    opacity: root.available ? 1 : 0.5
    activeFocusOnTab: root.available

    Accessible.role: Accessible.Button
    Accessible.name: root.title
    Accessible.description: root.stateText.length > 0
        ? root.stateText : root.title
    Accessible.checkable: true
    Accessible.checked: root.active
    Accessible.focusable: true
    Accessible.onPressAction: root.activated()

    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat)
                root.activated();
            event.accepted = true;
        }
    }

    HoverHandler {
        id: hover
        enabled: (root.enabled) && !HandheldMode.enabled
        cursorShape: Qt.PointingHandCursor
    }

    // El contenido va en un bloque centrado: la rejilla estira las tiles en
    // alto para llenar la categoría y el icono con sus textos no puede
    // quedar pegado al borde de arriba.
    Column {
        id: content
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        spacing: 2

        Item {
            width: parent.width
            height: root.touchUi ? 24 : 18

            LineIcon {
                id: lineIcon
                anchors.centerIn: parent
                visible: root.lineIconName.length > 0 && lineIcon.available
                name: root.lineIconName
                size: root.touchUi ? 22 : 18
                color: root.iconColor
            }

            IconImage {
                id: icon
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: root.touchUi ? 22 : 18
                source: root.iconSource
                visible: root.lineIconName.length === 0
                    || !lineIcon.available
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.iconColor
                }
            }
        }

        Text {
            id: titleText
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 8
            text: root.title
            color: root.textColor
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 13 : 12
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }

        Text {
            visible: root.stateText.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 6
            text: root.stateText
            color: root.stateColor
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 11 : 10
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus();
            root.activated();
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.m3Primary
        visible: root.activeFocus
        z: 20
    }
}
