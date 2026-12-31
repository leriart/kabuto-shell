import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../icons"
import "../icons/BarIcons.js" as BarIcons
import "../../components"
import "../../theme"

// Chip de audio reutilizable para altavoz y micrófono.
// Escritorio: clic = mute, rueda = volumen. En modo touch, tocar o mantener
// pulsado abre un desplegable con deslizador, botones −/+ y mute/activar.
// El medidor rodea el icono sin moverlo.
HoverChip {
    id: root

    property var audioNode: null
    property bool microphone: false
    // Orientación de la barra para anclar el desplegable en su monitor.
    property bool vertical: false
    property bool tipAbove: false
    property bool barAtLeft: false
    property var barScreen: null
    // Desplegable táctil de volumen/micrófono.
    property bool popupOpen: false
    property bool popupClosing: false
    // Barra dueña: al destruirse el módulo (cambio de orientación/forma o
    // recarga del Loader) se libera su popup local aunque siguiera abierto.
    property var localPopupHost: null

    // Pulsación larga en escritorio: abre Configs rápidas para mover el
    // volumen con el deslizador, ya que sin rueda no hay otro camino.
    signal settingsRequested()

    property real level: audioNode && audioNode.audio ? audioNode.audio.volume : 0
    property bool muted: audioNode && audioNode.audio ? audioNode.audio.muted : false

    readonly property bool touchUi: HandheldMode.enabled
    readonly property real maximumVolume: root.microphone ? 1.0 : 1.5
    readonly property real popupRatio: root.maximumVolume > 0
        ? Math.max(0, Math.min(1, root.level / root.maximumVolume))
        : 0
    readonly property string volumeTitle: root.microphone ? "Micrófono" : "Volumen"
    readonly property string muteActionLabel: root.muted
        ? (root.microphone ? "Activar micrófono" : "Activar volumen")
        : (root.microphone ? "Desactivar micrófono" : "Silenciar")

    function setVolume(value) {
        if (!root.audioNode || !root.audioNode.audio)
            return;
        const numeric = Number(value);
        if (!isFinite(numeric))
            return;
        root.audioNode.audio.volume = Math.max(0,
            Math.min(root.maximumVolume, numeric));
    }

    function adjustVolume(delta) {
        root.setVolume(root.level + delta);
    }

    function toggleMuted() {
        if (!root.audioNode || !root.audioNode.audio)
            return;
        root.audioNode.audio.muted = !root.audioNode.audio.muted;
    }

    function openVolumePopup() {
        root.popupClosing = false;
        popupCloseTimer.stop();
        root.popupOpen = true;
    }

    function closeVolumePopup() {
        if (!root.popupOpen && !root.popupClosing)
            return;
        root.popupOpen = false;
        root.popupClosing = true;
        popupCloseTimer.restart();
    }

    function toggleVolumePopup() {
        if (root.popupOpen)
            root.closeVolumePopup();
        else
            root.openVolumePopup();
    }

    onVisibleChanged: {
        if (!root.visible) {
            popupCloseTimer.stop();
            root.popupOpen = false;
            root.popupClosing = false;
        }
    }

    Component.onDestruction: {
        if (!root.popupOpen || !root.localPopupHost)
            return;
        if (root.microphone)
            root.localPopupHost.noteLocalPopup("mic", false);
        else
            root.localPopupHost.noteLocalPopup("volume", false);
    }

    Connections {
        target: HandheldMode
        function onEnabledChanged() {
            if (!HandheldMode.enabled)
                root.closeVolumePopup();
        }
    }

    Timer {
        id: popupCloseTimer
        interval: Theme.dur + 20
        onTriggered: root.popupClosing = false
    }

    readonly property bool overdriven: !root.muted && root.level > 1.0001
    readonly property real meterValue: root.muted
        ? 0
        : Math.max(0, Math.min(1, root.level))
    // La segunda vuelta cubre el rango 100–150 %.
    readonly property real overdriveValue: root.overdriven
        ? Math.max(0, Math.min(1, (root.level - 1) / 0.5))
        : 0
    // Derivado del acento del tema activo: no es un color fijo y reacciona
    // al cambiar de paleta o perfil.
    readonly property color overdriveColor: Qt.darker(Theme.m3Primary, 1.6)

    // El icono lineal es el preferido; la cadena de tema de BarIcons.js queda
    // como respaldo. Los umbrales viven en BarIcons.js.
    readonly property string lineIconName: BarIcons.volumeLineName(
        root.muted, root.level, root.microphone)
    readonly property string iconSource: IconResolver.firstOf(
        BarIcons.volumeNames(root.muted, root.level, root.microphone))

    // El chip conserva su tamaño (28×26) para no desplazar nada, pero el
    // fondo es un círculo real de 26×26 centrado (igual que el resto de
    // indicadores), no un rectángulo redondeado de 28×26 que dejaba asomar
    // los lados.
    color: "transparent"
    hoverBackground: false

    PwObjectTracker {
        objects: root.audioNode ? [root.audioNode] : []
    }

    StyledSurface {
        anchors.centerIn: parent
        width: 26
        height: 26
        variant: input.containsMouse ? "focus" : "chip"
        radius: width / 2
        showBorder: false
    }

    Item {
        anchors.centerIn: parent
        width: 26
        height: 26

        Shape {
            anchors.fill: parent
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: 2
                strokeColor: Theme.hairline
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 13
                    centerY: 13
                    radiusX: 12
                    radiusY: 12
                    startAngle: -90
                    sweepAngle: 360
                }
            }

            ShapePath {
                strokeWidth: 2
                strokeColor: Theme.m3Primary
                fillColor: "transparent"
                capStyle: root.meterValue > 0
                    ? ShapePath.RoundCap
                    : ShapePath.FlatCap

                PathAngleArc {
                    centerX: 13
                    centerY: 13
                    radiusX: 12
                    radiusY: 12
                    startAngle: -90
                    sweepAngle: 360 * root.meterValue
                }
            }

            // Segunda vuelta, más oscura, para el exceso sobre 100 %.
            ShapePath {
                strokeWidth: 2
                strokeColor: root.overdriveColor
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 13
                    centerY: 13
                    radiusX: 12
                    radiusY: 12
                    startAngle: -90
                    sweepAngle: 360 * root.overdriveValue
                }
            }
        }
    }

    LineIcon {
        id: lineIcon
        anchors.centerIn: parent
        name: root.lineIconName
        size: 15
        color: root.muted ? Theme.iconTintMuted : Theme.iconTint
    }

    // Respaldo temático si algún día falta el SVG lineal.
    IconImage {
        anchors.centerIn: parent
        implicitSize: 15
        source: root.iconSource
        visible: !lineIcon.available
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.muted ? Theme.iconTintMuted : Theme.iconTint
        }
    }

    MouseArea {
        id: input
        anchors.fill: parent
        hoverEnabled: !HandheldMode.enabled
        cursorShape: Qt.PointingHandCursor
        property bool longPressHandled: false

        onPressed: input.longPressHandled = false

        onPressAndHold: {
            input.longPressHandled = true;
            if (HandheldMode.enabled)
                root.openVolumePopup();
            else
                root.settingsRequested();
        }

        onClicked: {
            if (input.longPressHandled) {
                input.longPressHandled = false;
                return;
            }
            if (HandheldMode.enabled) {
                root.toggleVolumePopup();
                return;
            }
            root.toggleMuted();
        }

        onWheel: function (wheel) {
            if (!root.audioNode || !root.audioNode.audio)
                return;
            // La rueda horizontal/giro lateral (angleDelta.y === 0) no
            // debe bajar el volumen.
            if (wheel.angleDelta.y === 0)
                return;
            const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
            root.setVolume(root.level + step);
            wheel.accepted = true;
        }
    }

    IconTooltip {
        targetItem: root
        text: (root.microphone ? "Micrófono: " : "Volumen: ")
            + (root.muted ? "silencio" : Math.round(root.level * 100) + " %")
        hovered: input.containsMouse && !root.popupOpen
        placement: ShellLayout.effectiveBarPosition
    }

    // Desplegable táctil de volumen/micrófono: deslizador, −/+ y mute.
    Loader {
        id: volumePopupLoader

        active: root.popupOpen || root.popupClosing
        sourceComponent: BarPopup {
            id: volumePopup

            opened: root.popupOpen
            anchorItem: root
            barScreen: root.barScreen
            menusAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            modal: true
            cardWidth: 286
            cardHeight: 172
            onDismissed: root.closeVolumePopup()

            contentComponent: Component {
                Item {
                    id: popupBody

                    anchors.fill: parent

                    StyledSurface {
                        id: popupBubble

                        anchors.fill: parent
                        variant: "popup"
                        radius: Theme.radius + 4
                        showBorder: true
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            id: popupFx
                            blurMax: 24
                            shadowEnabled: true
                            shadowColor: Theme.shadowColor
                            shadowOpacity: 0.20
                            shadowBlur: 0.32
                            shadowHorizontalOffset: root.vertical
                                ? (root.barAtLeft ? 3 : -3)
                                : 0
                            shadowVerticalOffset: root.vertical
                                ? 0 : (root.tipAbove ? -3 : 3)
                        }
                    }

                    Column {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        Item {
                            width: parent.width
                            height: 24

                            LineIcon {
                                id: popupIcon

                                anchors {
                                    left: parent.left
                                    verticalCenter: parent.verticalCenter
                                }
                                name: root.lineIconName
                                size: 18
                                color: root.muted
                                    ? Theme.iconTintMuted : Theme.iconTint
                            }

                            Text {
                                anchors {
                                    left: popupIcon.right
                                    leftMargin: 8
                                    right: volumeValue.left
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                text: root.volumeTitle
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                id: volumeValue

                                anchors {
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                }
                                text: root.muted
                                    ? "Silencio"
                                    : Math.round(root.level * 100) + " %"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                            }
                        }

                        Item {
                            width: parent.width
                            height: 48

                            StyledSurface {
                                id: lowerVolumeButton

                                width: 48
                                height: 48
                                radius: 14
                                variant: lowerHover.hovered ? "focus" : "chip"
                                showBorder: false

                                LineIcon {
                                    anchors.centerIn: parent
                                    name: "minus"
                                    size: 22
                                    color: Theme.iconTint
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: lowerHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.adjustVolume(-0.05)
                                }
                            }

                            Item {
                                id: sliderArea

                                x: 56
                                width: Math.max(0, parent.width - 112)
                                height: 48

                                Rectangle {
                                    id: volumeTrack

                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 10
                                    radius: height / 2
                                    color: Theme.hairline

                                    Rectangle {
                                        width: Math.max(0, Math.min(parent.width,
                                            root.popupRatio * parent.width))
                                        height: parent.height
                                        radius: parent.radius
                                        color: Theme.m3Primary
                                    }

                                    Rectangle {
                                        width: 24
                                        height: 24
                                        radius: width / 2
                                        color: Theme.m3Primary
                                        border.width: 2
                                        border.color: Theme.surface
                                        x: Math.max(0, Math.min(
                                            parent.width - width,
                                            root.popupRatio * parent.width - width / 2))
                                        y: (parent.height - height) / 2
                                    }
                                }

                                MouseArea {
                                    id: sliderInput

                                    anchors.fill: parent
                                    preventStealing: true
                                    cursorShape: Qt.PointingHandCursor

                                    function valueAt(x) {
                                        const usable = volumeTrack.width;
                                        if (usable <= 0)
                                            return 0;
                                        const local = volumeTrack.mapFromItem(
                                            sliderArea, x, 0).x;
                                        const ratio = Math.max(0,
                                            Math.min(1, local / usable));
                                        return ratio * root.maximumVolume;
                                    }

                                    onPressed: function(mouse) {
                                        root.setVolume(sliderInput.valueAt(mouse.x));
                                    }
                                    onPositionChanged: function(mouse) {
                                        if (sliderInput.pressed)
                                            root.setVolume(sliderInput.valueAt(mouse.x));
                                    }
                                }
                            }

                            StyledSurface {
                                id: upperVolumeButton

                                x: parent.width - width
                                width: 48
                                height: 48
                                radius: 14
                                variant: upperHover.hovered ? "focus" : "chip"
                                showBorder: false

                                LineIcon {
                                    anchors.centerIn: parent
                                    name: "plus"
                                    size: 22
                                    color: Theme.iconTint
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: upperHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.adjustVolume(0.05)
                                }
                            }
                        }

                        StyledSurface {
                            id: muteButton

                            width: parent.width
                            height: 46
                            radius: 14
                            variant: root.muted
                                ? "primary"
                                : (muteHover.hovered ? "focus" : "chip")
                            showBorder: false

                            Row {
                                anchors.centerIn: parent
                                spacing: 8

                                LineIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: root.lineIconName
                                    size: 18
                                    color: root.muted
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.iconTint
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.muteActionLabel
                                    color: root.muted
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: muteHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleMuted()
                            }
                        }
                    }
                }
            }
        }
    }
}
