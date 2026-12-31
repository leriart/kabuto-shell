import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../icons/BarIcons.js" as BarIcons
import "../secondmenu"

// Clima actual en la barra, compartiendo el servicio y la caché de 15 min
// del Calendario (Open-Meteo). Pulsar abre Calendario, donde está el
// pronóstico de la semana; el globo muestra condición y temperatura.
Item {
    id: root

    property bool vertical: false
    property bool allowed: true

    signal activated()

    // Clima compartido (singleton): no se lanza un weather.sh por monitor.
    readonly property var weather: WeatherService

    readonly property bool shown: root.allowed && weather.ready
        && !isNaN(weather.temperature)
    readonly property string temperatureText: root.shown
        ? Math.round(weather.temperature) + "°" : ""
    readonly property string tooltipText: root.shown
        ? "Clima: " + Math.round(weather.temperature) + " °C · "
            + weather.conditionLabel
        : ""

    implicitWidth: root.shown ? (root.vertical ? 26 : 58) : 0
    implicitHeight: root.shown ? 26 : 0
    width: implicitWidth
    height: implicitHeight
    property bool wantsVisible: root.shown
    visible: root.wantsVisible
    Accessible.role: Accessible.Button
    Accessible.name: root.tooltipText

    StyledSurface {
        anchors.centerIn: parent
        width: root.vertical ? 26 : root.width
        height: 26
        radius: root.vertical ? width / 2 : 9
        variant: hover.hovered ? "focus" : "chip"
        showBorder: false
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 4

        LineIcon {
            id: lineIcon
            anchors.verticalCenter: parent.verticalCenter
            name: BarIcons.weatherLineName(weather.code)
            size: 15
            color: Theme.iconTint
        }

        IconImage {
            anchors.verticalCenter: parent.verticalCenter
            visible: !lineIcon.available
            implicitSize: 15
            source: IconResolver.firstOf(BarIcons.weatherNames(weather.code))
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.iconTint
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.vertical
            text: root.temperatureText
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: 10
            font.weight: Font.DemiBold
        }
    }

    HoverHandler {
        enabled: !HandheldMode.enabled
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    IconTooltip {
        targetItem: root
        text: root.tooltipText
        hovered: hover.hovered
        placement: ShellLayout.effectiveBarPosition
    }
}
