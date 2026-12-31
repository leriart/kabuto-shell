import QtQuick
import "../../theme"
import "../../components"

/*
  Deslizador de ajustes: etiqueta, valor actual y pista arrastrable.

  Mientras se arrastra sólo avisa con `moved` para que la vista previa siga
  el dedo/ratón; al soltar emite `committed` una sola vez, que es cuando el
  panel llama al CLI. Sin controles de Qt: la pista y el asa son rectángulos.
  En compacto todo cabe en una sola línea horizontal: etiqueta a la izquierda,
  pista en medio y valor a la derecha, sobre el fondo de la tarjeta (sin cajas
  negras).
*/
Item {
    id: root

    property string label: ""
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string suffix: " px"
    property bool available: true
    // Variante de una línea para tarjetas con poco alto.
    property bool compact: false

    property bool dragging: false
    property real dragValue: 0
    property real pressValue: 0

    readonly property bool touchUi: HandheldMode.enabled
    readonly property real shownValue: root.dragging ? root.dragValue : root.value
    readonly property real ratio: root.to > root.from
        ? Math.max(0, Math.min(1, (root.shownValue - root.from) / (root.to - root.from)))
        : 0
    property real labelWidth: root.compact
        ? (root.touchUi ? 72 : 60)
        : (root.touchUi ? 90 : 72)
    // Si la tarjeta fija un labelWidth para el modo normal, en touch se
    // ensancha lo justo para que la etiqueta no se recorte.
    readonly property real effectiveLabelWidth: root.touchUi
        ? Math.max(root.labelWidth, root.compact ? 96 : 110)
        : root.labelWidth

    signal moved(real value)
    signal committed(real value)
    // Emitido al cancelar un arrastre: equivale al último valor confirmado
    // (el que había antes de pulsar) para que el panel restaure su borrador.
    signal canceled(real value)

    implicitHeight: root.compact
        ? (root.touchUi ? 36 : 23)
        : (root.touchUi ? 46 : 34)
    height: implicitHeight
    opacity: root.available ? 1 : 0.55
    activeFocusOnTab: root.available

    Accessible.role: Accessible.Slider
    Accessible.name: root.label
    Accessible.description: Math.round(root.shownValue) + root.suffix
    Accessible.focusable: true
    Accessible.onIncreaseAction: root.keyboardStep(1)
    Accessible.onDecreaseAction: root.keyboardStep(-1)

    function snap(value) {
        const clamped = Math.max(root.from, Math.min(root.to, value));
        if (root.step <= 0)
            return clamped;
        const snapped = root.from
            + Math.round((clamped - root.from) / root.step) * root.step;
        return Math.max(root.from, Math.min(root.to, snapped));
    }

    // `localX` llega en coordenadas de la pista (el MouseArea vive dentro
    // de ella; los márgenes exteriores no alteran el valor).
    function valueAt(localX) {
        const usable = track.width;
        if (usable <= 0)
            return root.from;
        const ratio = Math.max(0, Math.min(1, localX / usable));
        return root.snap(root.from + ratio * (root.to - root.from));
    }

    function emitValue(next) {
        if (!root.available || next === root.shownValue)
            return;
        root.moved(next);
        root.committed(next);
    }

    function keyboardStep(delta) {
        if (!root.available)
            return;
        const unit = root.step > 0
            ? root.step : Math.max(1, (root.to - root.from) / 20);
        root.emitValue(root.snap(root.shownValue + delta * unit));
    }

    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
            root.keyboardStep(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
            root.keyboardStep(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.emitValue(root.snap(root.from));
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.emitValue(root.snap(root.to));
            event.accepted = true;
        }
    }

    // La fila no compacta conserva la superficie interior; la compacta va
    // directamente sobre la tarjeta, como los deslizadores de la referencia.
    StyledSurface {
        visible: !root.compact
        anchors.fill: parent
        radius: 10
        variant: "internalbg"
        showBorder: false
    }

    Text {
        id: labelText

        anchors {
            left: parent.left
            leftMargin: root.compact ? 0 : 10
            verticalCenter: parent.verticalCenter
        }
        width: root.effectiveLabelWidth
        text: root.label
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: root.compact
            ? (root.touchUi ? 12 : 11)
            : (root.touchUi ? 13 : 12)
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    Text {
        id: valueText

        anchors {
            right: parent.right
            rightMargin: root.compact ? 0 : 10
            verticalCenter: parent.verticalCenter
        }
        text: Math.round(root.shownValue) + root.suffix
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: root.touchUi ? 12 : 11
        font.weight: Font.DemiBold
    }

    Rectangle {
        id: track

        anchors {
            left: labelText.right
            right: valueText.left
            leftMargin: root.compact ? 8 : 8
            rightMargin: root.compact ? 8 : 8
            verticalCenter: parent.verticalCenter
        }
        height: root.compact
            ? (root.touchUi ? 6 : 4)
            : (root.touchUi ? 10 : 6)
        radius: height / 2
        color: Theme.m3OutlineVariant

        // Pista activa y asa en el tono de énfasis del tema, también en
        // compacto; sin borde neutro.
        StyledSurface {
            width: Math.max(0, Math.min(parent.width, root.ratio * parent.width))
            height: parent.height
            radius: parent.radius
            variant: "primary"
            showBorder: false
        }

        StyledSurface {
            width: root.touchUi ? (root.compact ? 16 : 22) : (root.compact ? 12 : 14)
            height: width
            radius: width / 2
            y: (parent.height - height) / 2
            x: Math.max(0, Math.min(parent.width - width,
                root.ratio * parent.width - width / 2))
            variant: "primary"
            showBorder: false
        }

        // El arrastre sólo nace sobre la pista (con todo el alto de la fila
        // como zona de impacto táctil): pulsar la etiqueta o el valor no
        // salta al mínimo/máximo ni roba el scroll del panel.
        MouseArea {
            x: 0
            y: -(root.height - track.height) / 2
            width: parent.width
            height: root.height
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            onPressed: function(mouse) {
                root.forceActiveFocus();
                root.pressValue = root.value;
                root.dragging = true;
                root.dragValue = root.valueAt(mouse.x);
                root.moved(root.dragValue);
            }

            onPositionChanged: function(mouse) {
                if (!root.dragging)
                    return;
                root.dragValue = root.valueAt(mouse.x);
                root.moved(root.dragValue);
            }

            onReleased: {
                if (!root.dragging)
                    return;
                const finalValue = root.dragValue;
                root.dragging = false;
                if (finalValue !== root.pressValue)
                    root.committed(finalValue);
            }

            onCanceled: {
                if (!root.dragging)
                    return;
                root.dragging = false;
                root.canceled(root.pressValue);
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.compact ? 8 : 10
        color: "transparent"
        border.width: 1
        border.color: Theme.m3Primary
        visible: root.activeFocus
        z: 20
    }
}
