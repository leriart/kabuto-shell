import QtQuick
import "../../theme"
import "../../components"

// Fila con interruptor para opciones de sí/no del panel de configuración.
Item {
    id: root

    property string label: ""
    property string note: ""
    property bool value: false
    // Un interruptor no disponible se ve atenuado y no responde.
    property bool available: true

    readonly property bool touchUi: HandheldMode.enabled

    signal toggled()

    readonly property int minimumHeight: root.touchUi ? 64 : 54
    implicitHeight: Math.max(root.minimumHeight,
        textColumn.implicitHeight + (root.touchUi ? 18 : 14))
    height: implicitHeight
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

    StyledSurface {
        anchors.fill: parent
        radius: root.touchUi ? 16 : 14
        variant: "internalbg"
        showBorder: false

        Column {
            id: textColumn
            anchors {
                left: parent.left
                leftMargin: root.touchUi ? 16 : 14
                right: track.left
                rightMargin: root.touchUi ? 14 : 12
                verticalCenter: parent.verticalCenter
            }
            spacing: 2

            Text {
                width: parent.width
                text: root.label
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 15 : 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: root.note !== ""
                text: root.note
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 12 : 11
                wrapMode: Text.WordWrap
            }
        }

        StyledSurface {
            id: track

            anchors {
                right: parent.right
                rightMargin: root.touchUi ? 16 : 14
                verticalCenter: parent.verticalCenter
            }
            width: root.touchUi ? 48 : 40
            height: root.touchUi ? 28 : 22
            radius: height / 2
            variant: root.value ? "primary" : "chip"
            showBorder: false

            Rectangle {
                width: root.touchUi ? 22 : 16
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
            onPressed: root.forceActiveFocus()
            onClicked: root.toggled()
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.touchUi ? 16 : 14
        color: "transparent"
        border.width: 1
        border.color: Theme.m3Primary
        visible: root.activeFocus
        z: 20
    }
}
