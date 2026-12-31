import QtQuick
import "../../theme"
import "../../components"

/*
  Interruptor compacto para las acciones de Configs.

  ToggleRow sigue siendo el control de listas largas. Esta versión compacta
  reproduce las cápsulas de la propuesta para agrupar los ajustes de barra y
  dock sin llenar la tarjeta de texto auxiliar.
*/

StyledSurface {
    id: root

    property string label: ""
    property string description: ""
    property bool value: false
    property bool available: true

    readonly property bool touchUi: HandheldMode.enabled

    signal toggled()

    readonly property int baseHeight: 28 + (root.touchUi ? 10 : 0)
    // La descripción (si existe) ocupa una segunda línea y puede envolver:
    // el alto mínimo conserva el de siempre y crece con el contenido real.
    readonly property int minimumHeight:
        root.baseHeight + (root.description.length > 0 ? 14 : 0)
    implicitHeight: Math.max(root.minimumHeight,
        textColumn.implicitHeight + (root.touchUi ? 12 : 8))
    height: implicitHeight
    radius: 12 + (root.touchUi ? 2 : 0)
    variant: "chip"
    showBorder: false
    opacity: root.available ? 1 : 0.55
    activeFocusOnTab: root.available

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.label
    Accessible.description: root.description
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
            right: track.left
            verticalCenter: parent.verticalCenter
            leftMargin: root.touchUi ? 11 : 8
            rightMargin: root.touchUi ? 8 : 6
        }
        spacing: 1

        Text {
            width: parent.width
            text: root.label
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 12 : 10
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: root.description.length > 0
            text: root.description
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 11 : 10
            wrapMode: Text.WordWrap
        }
    }

    StyledSurface {
        id: track

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
            rightMargin: root.touchUi ? 9 : 6
        }
        width: root.touchUi ? 40 : 30
        height: root.touchUi ? 24 : 18
        radius: height / 2
        variant: root.value ? "primary" : "internalbg"
        showBorder: false

        Rectangle {
            width: root.touchUi ? 16 : 12
            height: width
            radius: width / 2
            y: (parent.height - height) / 2
            x: root.value
                ? parent.width - width - (root.touchUi ? 4 : 3)
                : (root.touchUi ? 4 : 3)
            color: root.value
                ? Theme.surfaceItemColor("primary")
                : Theme.textDim

            Behavior on x {
                NumberAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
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
