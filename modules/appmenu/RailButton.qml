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
    // Nombre accesible/globo de ayuda de la categoría.
    property string label: ""
    property bool selected: false
    // false = se muestra el icono con sus colores originales (logo de la distro)
    property bool tint: true
    // Si no está vacío, pinta un glifo de texto en vez del icono (kanji 兜).
    property string glyph: ""
    // El puntero está encima; el menú de aplicaciones lo usa para enseñar la
    // categoría sin esperar al clic.
    readonly property bool hovered: hover.hovered

    signal activated()

    // Sobre la píldora de acento el icono usa la tinta que resuelve el perfil
    // para superficies primary (no la tinta apagada de reposo); en reposo y
    // hover fuera de la selección manda iconTintMuted/iconTintHover.
    readonly property color iconColor: root.selected
        ? Theme.surfaceItemColor("primary")
        : (hover.hovered ? Theme.iconTintHover : Theme.iconTintMuted)

    // En el modo touch/handheld los botones del raíl crecen a 48 px y el
    // icono acompaña al área táctil para pulsarse con el pulgar sin apuntar.
    readonly property bool touchUi: HandheldMode.enabled
    implicitWidth: HandheldMode.enabled ? 48 : 36
    implicitHeight: HandheldMode.enabled ? 48 : 32
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.label

    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()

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
        enabled: !HandheldMode.enabled
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    Item {
        id: iconSlot
        anchors.centerIn: parent
        visible: root.glyph === ""
        width: 18 + (root.touchUi ? 6 : 0)
        height: 18 + (root.touchUi ? 6 : 0)

        LineIcon {
            id: lineIcon
            anchors.centerIn: parent
            name: root.icon
            size: 18 + (root.touchUi ? 6 : 0)
            color: root.iconColor
            // tint: false conserva el icono original del tema (logos de
            // distro): el SVG lineal blanco no debe taparlo.
            visible: root.tint && lineIcon.available
        }

        IconImage {
            anchors.centerIn: parent
            visible: !lineIcon.available || !root.tint
            implicitSize: 18 + (root.touchUi ? 6 : 0)
            source: lineIcon.available && root.tint ? ""
                : IconResolver.source(
                    root.fallbackIcon !== "" ? root.fallbackIcon : root.icon,
                    "application-x-executable")
            layer.enabled: root.tint && !lineIcon.available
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
        font.pixelSize: root.touchUi ? 22 : 17
        font.weight: Font.DemiBold
    }

    // Anillo de foco de teclado.
    Rectangle {
        anchors.fill: parent
        z: 5
        radius: 11
        color: "transparent"
        visible: root.activeFocus
        border.width: root.activeFocus ? 1 : 0
        border.color: Theme.m3Primary
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    IconTooltip {
        targetItem: root
        text: root.label
        hovered: hover.hovered
        placement: "left"
        edgeOffset: 6
        delay: 600
    }
}
