import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Botón de la barra lateral del menú: sólo icono, como el resto del shell.
Item {
    id: root

    property string icon: "application-x-executable"
    // Respaldo de tema si el icono lineal no está en el manifiesto.
    property string fallbackIcon: ""
    property bool selected: false
    // false = se muestra el icono con sus colores originales (logo de la distro)
    property bool tint: true
    // Si no está vacío, pinta un glifo de texto en vez del icono (kanji 兜).
    property string glyph: ""
    // El puntero está encima; el menú de aplicaciones lo usa para enseñar la
    // categoría sin esperar al clic.
    readonly property bool hovered: hover.hovered

    signal activated()

    // Como en el Kabuto original el icono no cambia de tinta por estar
    // seleccionado: la píldora de acento marca la selección y el hover manda
    // en la tinta del glifo.
    readonly property color iconColor:
        hover.hovered ? Theme.iconTintHover : Theme.iconTintMuted

    // En el modo touch/handheld los botones del raíl crecen a 48 px para que
    // se pulsen con el pulgar sin apuntar; los iconos conservan su tamaño.
    implicitWidth: HandheldMode.enabled ? 48 : 36
    implicitHeight: HandheldMode.enabled ? 48 : 32

    // La selección y el hover se pintan con las superficies de control del
    // perfil en dos capas (la selección usa variant "primary", antes
    // color: Theme.m3Primary); lo que se anima es la opacidad para no
    // interpolar colores hacia transparente.
    StyledSurface {
        anchors.fill: parent
        variant: "primary"
        radius: 11
        showBorder: false
        opacity: root.selected ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
        }
    }

    StyledSurface {
        anchors.fill: parent
        variant: "focus"
        radius: 11
        showBorder: false
        opacity: !root.selected && hover.hovered ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    Item {
        id: iconSlot
        anchors.centerIn: parent
        visible: root.glyph === ""
        width: 18
        height: 18

        LineIcon {
            id: lineIcon
            anchors.centerIn: parent
            name: root.icon
            size: 18
            color: root.iconColor
        }

        IconImage {
            anchors.centerIn: parent
            visible: !lineIcon.available
            implicitSize: 18
            source: IconResolver.source(
                root.fallbackIcon !== "" ? root.fallbackIcon : root.icon,
                "application-x-executable")
            layer.enabled: root.tint
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.iconColor
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.glyph !== ""
        text: root.glyph
        color: root.iconColor
        font.family: Theme.fontJP
        font.pixelSize: 17
        font.weight: Font.DemiBold
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
}
