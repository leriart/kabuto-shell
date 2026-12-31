import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../theme"
import "../../components"
import "../icons"

/*
  Superficie del OSD de acciones propias. Se monta por Loader sólo en la
  pantalla destino y mientras OsdState está activo o cerrando; no roba foco
  ni entrada (máscara vacía) y va en capa Top para verse sobre las ventanas
  normales sin tapar barra/dock/notch.
*/
PanelWindow {
    id: root

    required property var osdScreen

    screen: root.osdScreen
    visible: true
    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight
    anchors {
        bottom: true
        left: true
    }
    margins {
        left: Math.max(0, Math.round(
            (root.osdScreen ? root.osdScreen.width : 0) / 2
            - root.implicitWidth / 2))
        bottom: HandheldMode.enabled ? 92 : 64
    }
    exclusiveZone: -2
    focusable: false
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "utility"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        x: 0
        y: 0
        width: 0
        height: 0
    }

    StyledSurface {
        id: card

        readonly property int maxWidth: Math.max(180, Math.min(360,
            (root.osdScreen ? root.osdScreen.width : 380) - 32))
        // 28 px de márgenes laterales + icono 22 px + separación 11 px.
        readonly property real maxTextWidth: Math.max(0, card.maxWidth - 61)
        readonly property real labelWidth: Math.min(labelMetrics.width,
            card.maxTextWidth)

        TextMetrics {
            id: labelMetrics
            font.family: Theme.fontUI
            font.pixelSize: 12
            font.weight: Font.DemiBold
            text: OsdState.label
        }

        // El ancho sale de las métricas del texto, no del Row: el Row se ancla
        // a left/right y leer su implicitWidth aquí creaba un bucle de binding
        // con la anchura de la tarjeta (el OSD quedaba con ancho inestable).
        implicitWidth: Math.min(card.maxWidth,
            Math.max(168, Math.ceil(card.labelWidth) + 61))
        // Sin barra: 11 + fila 22 + 11 = 44 px. Con barra: 11 + 22 + 10 + 4 + 11.
        implicitHeight: OsdState.hasValue ? 58 : 44
        width: implicitWidth
        height: implicitHeight
        radius: Theme.radius + 4
        variant: "popup"
        showBorder: true
        borderWidth: 1
        borderColor: Theme.m3Outline

        opacity: OsdState.active ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: OsdState.active ? Theme.dur : Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        Row {
            id: contentRow

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: 14
                rightMargin: 14
                topMargin: 11
            }
            spacing: 11

            LineIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: OsdState.icon
                size: 22
                color: Theme.m3Primary
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: card.labelWidth
                text: OsdState.label
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: 12
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Rectangle {
            visible: OsdState.hasValue
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                leftMargin: 14
                rightMargin: 14
                bottomMargin: 11
            }
            height: 4
            radius: 2
            color: Theme.m3OutlineVariant

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, OsdState.value))
                height: parent.height
                radius: parent.radius
                color: Theme.m3Primary
            }
        }
    }
}
