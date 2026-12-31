import QtQuick
import "../../theme"
import "../../components"

/*
  Fila con etiqueta, nota e interruptor para las tarjetas de ajustes.

  Sustituye a ToggleRow en tarjetas que ya traen su propio fondo: la fila
  usa la superficie interior del perfil y deja sitio a una muestra de color
  opcional junto al interruptor.
*/
StyledSurface {
    id: root

    property string label: ""
    property string note: ""
    property bool value: false
    property bool available: true
    // Si no está vacío, pinta una muestra de color a la izquierda del asa.
    property string swatch: ""
    // Versión compacta para tarjetas que comparten poco alto.
    property bool compact: false
    readonly property bool touchUi: HandheldMode.enabled

    signal toggled()

    // Alto mínimo de siempre (modo normal 46/58, compacto 24/30/36/40); si
    // la nota crece al envolver, la fila crece con el contenido.
    readonly property int minimumHeight: root.compact
        ? (root.note.length > 0
            ? (root.touchUi ? 40 : 30)
            : (root.touchUi ? 36 : 24))
        : (root.touchUi ? 58 : 46)
    implicitHeight: Math.max(root.minimumHeight,
        textColumn.implicitHeight + (root.compact
            ? (root.touchUi ? 10 : 6)
            : (root.touchUi ? 18 : 14)))
    height: implicitHeight
    radius: root.compact
        ? (root.touchUi ? 10 : 8)
        : (root.touchUi ? 14 : 11)
    variant: "internalbg"
    showBorder: false
    opacity: root.available ? 1 : 0.55
    activeFocusOnTab: root.available

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.description: root.note
    Accessible.checkable: true
    Accessible.checked: root.value
    Accessible.focusable: true
    Accessible.onToggleAction: root.toggled()
    Accessible.onPressAction: root.toggled()

    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat)
                root.toggled();
            event.accepted = true;
        }
    }

    Column {
        id: textColumn
        anchors {
            left: parent.left
            right: swatchBox.visible ? swatchBox.left : track.left
            verticalCenter: parent.verticalCenter
            leftMargin: root.compact
                ? (root.touchUi ? 11 : 8)
                : (root.touchUi ? 14 : 12)
            rightMargin: root.compact
                ? (root.touchUi ? 7 : 5)
                : (root.touchUi ? 10 : 8)
        }
        spacing: root.compact ? 0 : 1

        Text {
            width: parent.width
            text: root.label
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: root.compact
                ? (root.touchUi ? 12 : 11)
                : (root.touchUi ? 14 : 13)
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: root.note !== ""
            text: root.note
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 11 : 10
            wrapMode: Text.WordWrap
        }
    }

    Rectangle {
        id: swatchBox

        visible: root.swatch.length > 0
        anchors {
            right: track.left
            rightMargin: root.compact
                ? (root.touchUi ? 9 : 7)
                : (root.touchUi ? 11 : 9)
            verticalCenter: parent.verticalCenter
        }
        width: visible
            ? (root.compact
                ? (root.touchUi ? 21 : 18)
                : (root.touchUi ? 28 : 24))
            : 0
        height: root.compact
            ? (root.touchUi ? 21 : 18)
            : (root.touchUi ? 28 : 24)
        radius: root.compact
            ? (root.touchUi ? 6 : 5)
            : (root.touchUi ? 8 : 7)
        color: root.swatch.length > 0 ? root.swatch : "transparent"
    }

    StyledSurface {
        id: track

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
            rightMargin: root.compact
                ? (root.touchUi ? 9 : 7)
                : (root.touchUi ? 13 : 11)
        }
        width: root.compact
            ? (root.touchUi ? 40 : 34)
            : (root.touchUi ? 46 : 38)
        height: root.compact
            ? (root.touchUi ? 24 : 20)
            : (root.touchUi ? 28 : 22)
        radius: height / 2
        variant: root.value ? "primary" : "chip"
        showBorder: false

        Rectangle {
            width: root.touchUi ? 18 : 14
            height: width
            radius: width / 2
            y: (parent.height - height) / 2
            x: root.value
                ? parent.width - width - (root.compact
                    ? (root.touchUi ? 4 : 3)
                    : (root.touchUi ? 5 : 4))
                : (root.compact
                    ? (root.touchUi ? 4 : 3)
                    : (root.touchUi ? 5 : 4))
            color: root.value
                ? Theme.surfaceItemColor("primary")
                : Theme.textDim

            Behavior on x {
                NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.available
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.forceActiveFocus();
            root.toggled();
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.m3Primary
        visible: root.activeFocus
        z: 20
    }
}
