import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"
import "../bar/BarConfig.js" as BarConfig

// Lista de módulos de un carril de la barra, con botones táctiles para
// reordenar (si el carril lo permite) y ocultar/mostrar. La usa el panel
// «Barra y dock»; toda la lógica de estado vive en BarConfig.js y BarLayout.
ColumnLayout {
    id: root

    property string lane: ""
    property string title: ""
    property var moduleIds: []
    property bool reorderable: false
    property bool hiddenLane: false

    signal moveRequested(string id, int delta)
    signal hideRequested(string id)
    signal showRequested(string id)

    readonly property bool touchUi: HandheldMode.enabled
    Layout.fillWidth: true
    spacing: root.touchUi ? 6 : 4

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            text: root.title
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 11
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            text: String(root.moduleIds ? root.moduleIds.length : 0)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
        }
    }

    Repeater {
        model: root.moduleIds || []

        delegate: StyledSurface {
            id: row

            required property string modelData
            required property int index

            readonly property bool canMoveUp:
                root.reorderable && row.index > 0
            readonly property bool canMoveDown:
                root.reorderable
                && row.index < (root.moduleIds.length - 1)

            readonly property bool touchUi: HandheldMode.enabled
            Layout.fillWidth: true
            implicitHeight: root.touchUi ? 52 : 38
            radius: 12
            variant: "internalbg"
            showBorder: false

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.touchUi ? 12 : 10
                anchors.rightMargin: root.touchUi ? 6 : 5
                spacing: root.touchUi ? 6 : 4

                Text {
                    Layout.fillWidth: true
                    text: BarConfig.moduleLabel(row.modelData)
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                // Subir / bajar dentro del carril.
                StyledSurface {
                    visible: root.reorderable
                    Layout.preferredWidth: root.touchUi ? 44 : 32
                    Layout.preferredHeight: root.touchUi ? 42 : 30
                    radius: root.touchUi ? 12 : 9
                    variant: upHover.hovered && row.canMoveUp
                        ? "primary" : "chip"
                    showBorder: false
                    opacity: row.canMoveUp ? 1 : 0.35

                    LineIcon {
                        anchors.centerIn: parent
                        name: "chevron-up"
                        size: root.touchUi ? 22 : 15
                        color: upHover.hovered && row.canMoveUp
                            ? Theme.surfaceItemColor("primary")
                            : Theme.iconTint
                    }

                    HoverHandler {
                        id: upHover
                        enabled: (row.canMoveUp) && !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: row.canMoveUp
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.moveRequested(row.modelData, -1)
                    }
                }

                StyledSurface {
                    visible: root.reorderable
                    Layout.preferredWidth: root.touchUi ? 44 : 32
                    Layout.preferredHeight: root.touchUi ? 42 : 30
                    radius: root.touchUi ? 12 : 9
                    variant: downHover.hovered && row.canMoveDown
                        ? "primary" : "chip"
                    showBorder: false
                    opacity: row.canMoveDown ? 1 : 0.35

                    LineIcon {
                        anchors.centerIn: parent
                        name: "chevron-down"
                        size: root.touchUi ? 22 : 15
                        color: downHover.hovered && row.canMoveDown
                            ? Theme.surfaceItemColor("primary")
                            : Theme.iconTint
                    }

                    HoverHandler {
                        id: downHover
                        enabled: (row.canMoveDown) && !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: row.canMoveDown
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.moveRequested(row.modelData, 1)
                    }
                }

                // Ocultar o volver a mostrar el módulo.
                StyledSurface {
                    Layout.preferredWidth: root.touchUi
                        ? (root.hiddenLane ? 88 : 78)
                        : (root.hiddenLane ? 66 : 58)
                    Layout.preferredHeight: root.touchUi ? 42 : 30
                    radius: root.touchUi ? 12 : 9
                    variant: actionHover.hovered
                        ? (root.hiddenLane ? "primary" : "focus")
                        : "chip"
                    showBorder: false

                    Text {
                        anchors.centerIn: parent
                        text: root.hiddenLane ? "Mostrar" : "Ocultar"
                        color: actionHover.hovered && root.hiddenLane
                            ? Theme.surfaceItemColor("primary")
                            : (root.hiddenLane ? Theme.text : Theme.m3Error)
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: actionHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.hiddenLane)
                                root.showRequested(row.modelData);
                            else
                                root.hideRequested(row.modelData);
                        }
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: !root.moduleIds || root.moduleIds.length === 0
        text: root.hiddenLane ? "No hay módulos ocultos." : "No hay módulos en este carril."
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: 10
        wrapMode: Text.WordWrap
    }
}
