import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../icons/LineIcons.js" as LineIcons

// Icono dentro de un anillo de progreso o de un círculo de fondo.
//
// El anillo no adquiere demanda por sí solo: el refcount vive en la barra,
// el panel Sistema y el héroe de Configs rápidas cuando están activos.
Item {
    id: root

    property real value: 0
    property string label: ""
    property string iconName: ""
    property string iconSource: ""
    property color progressColor: Theme.m3Primary
    property bool showRing: true
    property bool filledBackground: false
    property color backgroundColor: "transparent"
    property bool wheelEnabled: false
    property bool tipVisible: false
    // Mantiene montado el BarPopup mientras se desvanece al cerrar.
    property bool tipClosing: false
    // Barra abajo: el globo abre hacia arriba, con la cola hacia abajo.
    property bool tipAbove: false
    // Barra vertical: el globo sale hacia el interior de la pantalla a la
    // altura del anillo (derecha si la barra está a la izquierda y viceversa).
    property bool vertical: false
    property bool barAtLeft: false
    property var barScreen: null

    // Unidad del globo de ayuda: los medidores de uso van en %, la
    // temperatura en grados.
    property string unit: "%"
    // Texto personalizado para el globo (p. ej. tasas de red o discos).
    property string customTipText: ""

    signal wheelUp()
    signal wheelDown()

    readonly property string tipText: root.customTipText !== ""
        ? root.customTipText
        : (root.label !== ""
            ? root.label + " " + Math.round(root.value) + root.unit
            : "")

    readonly property string resolvedIconSource: root.iconSource !== ""
        ? root.iconSource
        : (root.iconName !== ""
            ? IconResolver.source(root.iconName, "application-x-executable")
            : "")
    // Icono lineal propio cuando existe (CPU, RAM, GPU, Swap, Red, Temp,
    // Discos): mismo LineIcon blanco/tintado que el resto de botones de la
    // barra, en vez de un icono temático gris que MultiEffect no aclaraba.
    readonly property string lineIconName: LineIcons.lineName(root.iconName)
    readonly property bool lineAvailable: root.lineIconName.length > 0

    implicitWidth: 28
    implicitHeight: 28

    // Fondo del botón del medidor: usa la superficie del perfil activo para
    // que los anillos de recursos sigan el estilo seleccionado, igual que el
    // resto de controles circulares de la barra. Si el llamador pide un
    // relleno propio (filledBackground/backgroundColor) se respeta.
    StyledSurface {
        anchors.centerIn: parent
        width: root.width - 2
        height: root.height - 2
        visible: root.showRing || root.filledBackground
        variant: root.filledBackground ? "primary" : "chip"
        radius: width / 2
        showBorder: false
        color: root.filledBackground ? root.backgroundColor : "transparent"
    }

    Shape {
        anchors.fill: parent
        visible: root.showRing
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 2
            strokeColor: Theme.hairline
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.width / 2 - 2
                radiusY: root.height / 2 - 2
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeWidth: 2
            strokeColor: root.progressColor
            fillColor: "transparent"
            capStyle: root.value > 0 ? ShapePath.RoundCap : ShapePath.FlatCap

            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.width / 2 - 2
                radiusY: root.height / 2 - 2
                startAngle: -90
                sweepAngle: 360 * Math.max(0, Math.min(1, root.value / 100))
            }
        }
    }

    // Icono lineal propio: mismos trazos y tinta que el resto de botones de
    // la barra, visible desde el primer fotograma.
    LineIcon {
        anchors.centerIn: parent
        visible: root.lineAvailable
        name: root.lineIconName
        size: 15
        color: Theme.iconTint
    }

    // Respaldo temático si algún día falta el SVG lineal.
    IconImage {
        anchors.centerIn: parent
        visible: !root.lineAvailable
        implicitSize: 14
        source: root.resolvedIconSource
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: Theme.iconTint
        }
    }

    Timer {
        id: tipDelay
        interval: 350
        repeat: false
        onTriggered: root.tipVisible = true
    }

    Timer {
        id: tipCloseTimer
        interval: Theme.dur + 20
        onTriggered: root.tipClosing = false
    }

    onTipVisibleChanged: {
        if (root.tipVisible) {
            tipCloseTimer.stop();
            root.tipClosing = false;
        } else if (root.tipText !== "") {
            root.tipClosing = true;
            tipCloseTimer.restart();
        } else {
            tipCloseTimer.stop();
            root.tipClosing = false;
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: !HandheldMode.enabled
        cursorShape: Qt.PointingHandCursor
        onEntered: tipDelay.restart()
        onExited: {
            tipDelay.stop();
            root.tipVisible = false;
        }
        onWheel: function(wheel) {
            if (!root.wheelEnabled)
                return;
            if (wheel.angleDelta.y > 0)
                root.wheelUp();
            else if (wheel.angleDelta.y < 0)
                root.wheelDown();
        }
    }

    // El globo puede llevar varias líneas (p. ej. un disco por línea). Se mide
    // con el mismo Text que lo dibuja para contar lineHeight y saltos de línea;
    // TextMetrics no aplica el lineHeight 1.25 y dejaba el globo corto.
    Text {
        id: tooltipIntrinsic
        visible: false
        text: root.tipText
        font.family: Theme.fontUI
        font.pixelSize: 13
        font.weight: Font.Medium
        lineHeight: 1.25
        wrapMode: Text.NoWrap
        textFormat: Text.PlainText
    }

    // BarPopup deja 12 px a cada lado de la pantalla: el globo no debe salirse
    // ni siquiera con etiquetas de disco largas. Si no cabe, se parte en líneas.
    readonly property real tooltipMaxWidth: {
        const screenWidth = root.barScreen && root.barScreen.width > 0
            ? Number(root.barScreen.width) : 1280;
        return Math.max(96, Math.min(548, screenWidth - 24));
    }
    readonly property int tooltipContentWidth: Math.max(48, Math.min(
        Math.ceil(tooltipIntrinsic.implicitWidth),
        root.tooltipMaxWidth - 28))
    readonly property bool tooltipWraps:
        Math.ceil(tooltipIntrinsic.implicitWidth) > root.tooltipContentWidth

    Text {
        id: tooltipMeasure
        visible: false
        width: root.tooltipContentWidth
        text: root.tipText
        font.family: Theme.fontUI
        font.pixelSize: 13
        font.weight: Font.Medium
        lineHeight: 1.25
        wrapMode: root.tooltipWraps
            ? Text.WrapAtWordBoundaryOrAnywhere : Text.NoWrap
        textFormat: Text.PlainText
    }

    readonly property int tooltipWidth: Math.max(96,
        root.tooltipContentWidth + 28)
    readonly property int tooltipHeight: Math.max(36,
        Math.ceil(tooltipMeasure.implicitHeight) + 18)

    // El globo sólo se monta mientras está visible o se despide: tener la
    // ventana PanelWindow creada desde el arranque por cada anillo costaba
    // una superficie oculta permanente.
    Loader {
        active: (root.tipVisible || root.tipClosing) && root.tipText !== ""
        sourceComponent: BarPopup {
            opened: root.tipVisible
            anchorItem: root
            barScreen: root.barScreen
            menusAbove: root.tipAbove
            vertical: root.vertical
            barAtLeft: root.barAtLeft
            cardWidth: root.tooltipWidth
            cardHeight: root.tooltipHeight

            contentComponent: Component {
                Item {
                    id: body
                    anchors.fill: parent

                    // Sombra hacia dentro de la pantalla en ambos bordes.
                    MultiEffect {
                        source: bubble
                        anchors.fill: bubble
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

                    // Globo de texto: burbuja simple sin cola, centrada sobre
                    // el anillo. Se adapta igual a la barra arriba o abajo.
                    Rectangle {
                        id: bubble
                        anchors.fill: parent
                        radius: 16
                        color: Theme.surface
                    }

                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        width: root.tooltipContentWidth
                        text: root.tipText
                        color: Theme.m3OnSurface
                        font.family: Theme.fontUI
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        horizontalAlignment: root.tipText.indexOf("\n") >= 0
                            || root.tooltipWraps
                            ? Text.AlignLeft : Text.AlignHCenter
                        lineHeight: 1.25
                        wrapMode: root.tooltipWraps
                            ? Text.WrapAtWordBoundaryOrAnywhere : Text.NoWrap
                        elide: Text.ElideNone
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
