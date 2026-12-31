import Quickshell
import QtQuick
import "../../theme"
import "../icons"

// Lista de eventos del día seleccionado: punto del color del calendario, hora
// a la izquierda, nombre del calendario a la derecha y título debajo.
Item {
    id: root

    property var events: []
    // Dentro de otra tarjeta (la vista de Eventos del calendario) se oculta
    // el fondo propio para no duplicar el marco.
    property bool showCard: true
    readonly property bool touchUi: HandheldMode.enabled

    property string emptyLabel: "Sin eventos este día"
    readonly property int count: root.events ? root.events.length : 0

    signal deleteRequested(string id)

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Theme.chip
        visible: root.showCard
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: root.showCard ? 12 : 0
        anchors.rightMargin: root.showCard ? 12 : 0
        anchors.topMargin: root.showCard ? 12 : 0
        anchors.bottomMargin: root.showCard ? 12 : 0
        model: root.events
        clip: true
        spacing: 10
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: entry
            required property var model

            readonly property bool allDay: entry.model.all_day === true
            readonly property string timeLabel: entry.allDay
                ? "Todo el día"
                : String(entry.model.start).substr(11, 5)

            readonly property int baseHeight: root.touchUi ? 52 : 40
            width: list.width
            // El título puede envolver en varias líneas: la fila crece para
            // mostrar el evento completo sin taparlo.
            height: Math.max(entry.baseHeight,
                titleText.y + titleText.implicitHeight
                    + (root.touchUi ? 12 : 8))

            Rectangle {
                id: dot
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.topMargin: 4
                width: 8
                height: 8
                radius: 4
                color: entry.model.color || Theme.textDim
            }

            Text {
                id: timeText
                anchors.left: dot.right
                anchors.leftMargin: 8
                anchors.top: parent.top
                // Ancho suficiente para «Todo el día» sin recortarlo.
                width: root.touchUi ? 84 : 64
                text: entry.timeLabel
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 12 : 10
                elide: Text.ElideRight
            }

            Text {
                anchors.left: timeText.right
                anchors.leftMargin: 8
                anchors.right: entry.model.local_id
                    ? deleteButton.left : parent.right
                anchors.rightMargin: entry.model.local_id ? 6 : 0
                anchors.top: parent.top
                horizontalAlignment: Text.AlignRight
                text: entry.model.calendar_name
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 11 : 10
                elide: Text.ElideRight
            }

            Text {
                id: titleText
                anchors.left: dot.right
                anchors.leftMargin: 8
                anchors.right: entry.model.local_id
                    ? deleteButton.left : parent.right
                anchors.rightMargin: entry.model.local_id ? 6 : 0
                anchors.top: parent.top
                anchors.topMargin: root.touchUi ? 18 : 16
                text: entry.model.name
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 13 : 11
                wrapMode: Text.WordWrap
            }

            // Borrar un evento local (los de calendarios enlazados no se
            // tocan desde aquí).
            Item {
                id: deleteButton
                visible: !!entry.model.local_id
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: root.touchUi ? 32 : 24
                height: width

                LineIcon {
                    anchors.centerIn: parent
                    name: "trash"
                    size: root.touchUi ? 16 : 14
                    color: deleteHover.hovered
                        ? Theme.iconTintHover : Theme.iconTintMuted
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: deleteHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.deleteRequested(entry.model.local_id)
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.count === 0
        text: root.emptyLabel
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: 11
    }
}
