import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"

/*
  Forma del shell: barra, dock y esquinas se eligen por separado del estilo
  visual y de la paleta de colores. "Del estilo" (auto) respeta la forma que
  trae el perfil activo; cualquier otra opción la sobrescribe y se guarda en
  style.json (shapeBar, shapeDock, shapeCorners) sin tocar el perfil ni la
  paleta.
*/
ColumnLayout {
    id: shapePanel

    spacing: 10

    readonly property var barOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta la forma de barra del perfil visual." },
        { key: "lip", label: "Labio", note: "Barra clásica nacida del borde con labio cóncavo." },
        { key: "contained", label: "Contenida", note: "Barra compacta separada del borde, con marco opcional." },
        { key: "pill", label: "Píldora", note: "Barra flotante con extremos totalmente redondeados." }
    ]

    readonly property var dockOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta la forma de dock del perfil visual." },
        { key: "default", label: "Clásico", note: "Dock unido al borde de la pantalla." },
        { key: "floating", label: "Flotante", note: "Dock separado del borde, estilo cápsula." },
        { key: "integrated", label: "Integrado", note: "Dock pegado al borde, sin labio ni margen flotante." }
    ]

    readonly property var cornerOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta las esquinas del perfil visual." },
        { key: "round", label: "Redondeadas", note: "Esquinas redondeadas con el radio del perfil." },
        { key: "square", label: "Rectas", note: "Esquinas a 90° sin redondeo." },
        { key: "cut", label: "Chaflán 45°", note: "Corte recto a 45° en las esquinas." }
    ]

    readonly property bool hasOverride:
        ThemeStyle.shapeBar !== "auto"
            || ThemeStyle.shapeDock !== "auto"
            || ThemeStyle.shapeCorners !== "auto"

    function labelFor(rows, key) {
        for (let i = 0; i < rows.length; ++i) {
            if (rows[i].key === key)
                return rows[i].label;
        }
        return "";
    }

    function noteFor(rows, key) {
        for (let i = 0; i < rows.length; ++i) {
            if (rows[i].key === key)
                return rows[i].note;
        }
        return "";
    }

    readonly property string currentCornersLabel: Theme.cutCorners
        ? "Chaflán 45°"
        : (Theme.roundness === 0 ? "Rectas" : "Redondeadas")

    Text {
        Layout.fillWidth: true
        text: "Ahora: barra " + shapePanel.labelFor(shapePanel.barOptions, ThemeStyle.shapeBar).toLowerCase()
            + " · dock " + shapePanel.labelFor(shapePanel.dockOptions, ThemeStyle.shapeDock).toLowerCase()
            + " · esquinas " + shapePanel.currentCornersLabel.toLowerCase()
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: 10
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            text: "Barra"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        SegmentedChoice {
            Layout.fillWidth: true
            options: shapePanel.barOptions
            value: ThemeStyle.shapeBar
            onPicked: (key) => ThemeStyle.setShapeBar(key)
        }

        Text {
            Layout.fillWidth: true
            text: shapePanel.noteFor(shapePanel.barOptions, ThemeStyle.shapeBar)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            text: "Dock"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        SegmentedChoice {
            Layout.fillWidth: true
            options: shapePanel.dockOptions
            value: ThemeStyle.shapeDock
            onPicked: (key) => ThemeStyle.setShapeDock(key)
        }

        Text {
            Layout.fillWidth: true
            text: shapePanel.noteFor(shapePanel.dockOptions, ThemeStyle.shapeDock)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            text: "Esquinas"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }

        SegmentedChoice {
            Layout.fillWidth: true
            options: shapePanel.cornerOptions
            value: ThemeStyle.shapeCorners
            onPicked: (key) => ThemeStyle.setShapeCorners(key)
        }

        Text {
            Layout.fillWidth: true
            text: shapePanel.noteFor(shapePanel.cornerOptions, ThemeStyle.shapeCorners)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    StyledSurface {
        Layout.fillWidth: true
        Layout.preferredHeight: 36
        visible: shapePanel.hasOverride
        radius: 12
        showBorder: false
        variant: resetHover.hovered ? "focus" : "chip"

        Text {
            anchors.centerIn: parent
            text: "Restablecer forma del estilo"
            color: Theme.surfaceItemColor("chip")
            font.family: Theme.fontUI
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }

        HoverHandler {
            id: resetHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: ThemeStyle.setShape("auto", "auto", "auto")
        }
    }
}
