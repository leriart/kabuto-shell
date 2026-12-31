import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"

/*
  Tarjeta base del rediseño de Configs.

  La cabecera conserva la propuesta (badge, título y resumen) y el contenido
  se inyecta en una ColumnLayout para que cada tarjeta pueda usar anchors y
  propiedades Layout sin inventar un contenedor distinto en cada bloque.
*/

Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconKind: ""
    // Si no está vacío, pinta un glifo de texto en el badge en lugar del
    // icono vectorial (mismo patrón que RailButton: kanji 兜).
    property string glyph: ""
    property var headerAction: null
    // Ancho de la zona de acción; las tarjetas con selector compacto la
    // estrechan para que el título no pierda sitio.
    property int headerActionWidth: 200
    // Aire vertical entre controles; las tarjetas 2×2 lo estrechan.
    property int contentSpacing: 8

    default property alias content: contentLayout.data

    // La tarjeta puede dejar que el contenido decida su alto: así los
    // desplegables y la retroalimentación no recortan el bloque.
    readonly property bool touchUi: HandheldMode.enabled
    implicitHeight: 14 + header.height + 8
        + contentLayout.implicitHeight + 14
        + (root.touchUi ? 4 : 0)

    // El fondo lo pinta la superficie "card" del perfil activo: sólido,
    // degradado o halftone, con su borde y opacidad. El contenido queda
    // encima sin atenuarse.
    StyledSurface {
        id: background
        anchors.fill: parent
        variant: "card"
        radius: Theme.radiusCard
    }

    Item {
        id: header

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: root.touchUi ? 18 : 16
            rightMargin: root.touchUi ? 18 : 16
            topMargin: 14
        }
        height: headerAction
            ? (root.touchUi ? 54 : 44)
            : (root.touchUi ? 46 : 40)

        StyledSurface {
            id: badge

            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            width: root.touchUi ? 40 : 34
            height: width
            radius: root.touchUi ? 13 : 11
            variant: "primary"
            showBorder: false

            ConfigIcon {
                anchors.centerIn: parent
                visible: root.glyph === ""
                width: root.touchUi ? 21 : 18
                height: width
                kind: root.iconKind
                color: Theme.surfaceItemColor("primary")
            }

            Text {
                anchors.centerIn: parent
                visible: root.glyph !== ""
                text: root.glyph
                color: Theme.surfaceItemColor("primary")
                font.family: Theme.fontJP
                font.pixelSize: root.touchUi ? 20 : 17
                font.weight: Font.DemiBold
            }
        }

        // El título llega hasta la zona de acción: con ancla derecha el ancho
        // queda definido y el texto elidido se muestra en vez de colapsar.
        Column {
            anchors {
                left: badge.right
                right: actionSlot.left
                rightMargin: 10
                verticalCenter: parent.verticalCenter
                leftMargin: 10
            }
            spacing: 1

            Text {
                width: parent.width
                text: root.title
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 15 : 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: root.subtitle !== ""
                text: root.subtitle
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 12 : 11
                elide: Text.ElideRight
            }
        }

        // Acción opcional alineada con el encabezado (selector segmentado,
        // botón, etc.). Se sitúa a la derecha del título y el subtítulo.
        Item {
            id: actionSlot

            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
                rightMargin: 4
            }
            width: headerAction ? root.headerActionWidth : 0
            height: headerAction
                ? (root.touchUi ? 54 : 44)
                : 0
            visible: headerAction !== null

            Loader {
                sourceComponent: headerAction
                anchors.fill: parent
            }
        }
    }

    ColumnLayout {
        id: contentLayout

        anchors {
            left: parent.left
            right: parent.right
            top: header.bottom
            bottom: parent.bottom
            leftMargin: root.touchUi ? 18 : 16
            rightMargin: root.touchUi ? 18 : 16
            topMargin: root.touchUi ? 10 : 8
            bottomMargin: root.touchUi ? 16 : 14
        }
        spacing: root.contentSpacing
    }
}
