import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Botón en píldora del panel de detalle del menú de apps. La acción principal
// va en el acento; las secundarias descansan sobre el chip de la tarjeta.
Item {
    id: root

    property string label: ""
    property string icon: ""
    property bool primary: false

    signal activated()

    // Tinta resuelta por el perfil para las superficies de acento (sustituye
    // al token fijo Theme.m3OnPrimary: cada perfil decide su contraste).
    readonly property color primaryInk: Theme.surfaceItemColor("primary")
    readonly property bool touchUi: HandheldMode.enabled

    implicitWidth: contentRow.implicitWidth + (root.touchUi ? 34 : 28)
    implicitHeight: root.touchUi ? 44 : 34
    opacity: root.enabled ? 1 : 0.45
    activeFocusOnTab: root.enabled
    Accessible.role: Accessible.Button
    Accessible.name: root.label

    Keys.onReturnPressed: if (root.enabled) root.activated()
    Keys.onSpacePressed: if (root.enabled) root.activated()

    StyledSurface {
        anchors.fill: parent
        variant: root.primary ? "primary" : "chip"
        radius: height / 2
        showBorder: false
    }

    StyledSurface {
        anchors.fill: parent
        variant: "focus"
        radius: height / 2
        showBorder: false
        opacity: !root.primary && root.enabled && hover.hovered ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
        }
    }

    // El botón principal también responde al hover con la superficie
    // primaryFocus del perfil.
    StyledSurface {
        anchors.fill: parent
        variant: "primaryFocus"
        radius: height / 2
        showBorder: false
        opacity: root.primary && root.enabled && hover.hovered ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
        }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 6

        Item {
            id: iconSlot
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: root.touchUi ? 18 : 15
            height: width

            LineIcon {
                id: lineIcon
                anchors.centerIn: parent
                name: root.icon
                size: root.touchUi ? 18 : 15
                color: root.primary
                    ? root.primaryInk
                    : Theme.iconTintMuted
            }

            IconImage {
                anchors.centerIn: parent
                visible: !lineIcon.available
                implicitSize: root.touchUi ? 18 : 15
                source: lineIcon.available ? ""
                    : IconResolver.source(root.icon, "application-x-executable")
                layer.enabled: !lineIcon.available
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: root.primary
                        ? root.primaryInk
                        : Theme.iconTintMuted
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.primary ? root.primaryInk : Theme.text
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 13 : 12
            font.weight: Font.DemiBold
            // En un Flow (panel de detalle estrecho) la píldora puede quedar
            // más estrecha que su etiqueta: se trunca en vez de desbordar.
            width: Math.max(0, root.width
                - (root.touchUi ? 34 : 28)
                - (root.icon !== "" ? (root.touchUi ? 24 : 21) : 0))
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    // Anillo de foco de teclado.
    Rectangle {
        anchors.fill: parent
        z: 5
        radius: height / 2
        color: "transparent"
        visible: root.activeFocus
        border.width: root.activeFocus ? 1 : 0
        border.color: Theme.m3Primary
    }

    HoverHandler {
        id: hover
        enabled: (root.enabled) && !HandheldMode.enabled
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
