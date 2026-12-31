import QtQuick
import "../../theme"
import "../../components"

/*
  Deslizador de escala: admite un rango continuo (`from`/`to`/`step`) o una
  lista opcional de opciones `{ value, label }`. El valor se expresa en la
  unidad real del ajuste (0.5–2.0 para el tamaño global) y se pinta como
  porcentaje entero.

  Mientras se arrastra sólo emite `moved` para la vista previa; al soltar (o
  con teclado) emite `picked` y `committed` una sola vez, que es cuando el
  panel llama al CLI. Sin controles de Qt: la pista y el asa son superficies
  del tema.
*/
Item {
    id: root

    property string label: ""
    property real value: 1
    property real from: 0.5
    property real to: 2.0
    property real step: 0.05
    // Multiplicador para el texto mostrado (100 => porcentaje entero).
    property real valueScale: 100
    property string suffix: " %"
    property bool available: true
    // Opciones discretas opcionales: [{ value: 0.75, label: "75 %" }, ...].
    // Si está vacío manda el rango continuo from/to/step.
    property var options: []

    property bool dragging: false
    property real dragValue: 0
    property real pressValue: 0
    property real pendingValue: 0
    property bool hasPending: false

    readonly property bool touchUi: HandheldMode.enabled
    readonly property real shownValue: root.dragging
        ? root.dragValue
        : (root.hasPending ? root.pendingValue : root.value)
    readonly property real ratio: root.to > root.from
        ? Math.max(0, Math.min(1, (root.shownValue - root.from) / (root.to - root.from)))
        : 0
    readonly property string valueText: root.formatValue(root.shownValue)

    signal moved(real value)
    signal picked(real value)
    signal committed(real value)
    signal canceled(real value)

    implicitHeight: root.touchUi ? 88 : 68
    implicitWidth: 240
    height: implicitHeight
    opacity: root.available ? 1 : 0.55
    activeFocusOnTab: root.available

    Accessible.role: Accessible.Slider
    Accessible.name: root.label
    Accessible.description: root.valueText
    Accessible.focusable: true
    Accessible.onIncreaseAction: root.stepBy(1)
    Accessible.onDecreaseAction: root.stepBy(-1)

    onValueChanged: {
        if (!root.dragging)
            root.hasPending = false;
    }

    function optionValue(option) {
        if (option === null || option === undefined)
            return root.from;
        if (typeof option === "object") {
            if (option.value !== undefined)
                return Number(option.value);
            if (option.key !== undefined)
                return Number(option.key);
            return root.from;
        }
        return Number(option);
    }

    function optionLabel(option) {
        if (option && typeof option === "object" && option.label !== undefined)
            return String(option.label);
        const scaled = Math.round(root.optionValue(option) * root.valueScale);
        return String(scaled) + root.suffix;
    }

    function formatScaled(next) {
        const scaled = Math.round(next * root.valueScale);
        return String(scaled) + root.suffix;
    }

    function formatValue(next) {
        if (root.options && root.options.length > 0) {
            let best = -1;
            let bestDistance = Infinity;
            for (let i = 0; i < root.options.length; ++i) {
                const candidate = root.optionValue(root.options[i]);
                const distance = Math.abs(candidate - next);
                if (distance < bestDistance) {
                    best = i;
                    bestDistance = distance;
                }
            }
            if (best >= 0)
                return root.optionLabel(root.options[best]);
        }
        return root.formatScaled(next);
    }

    function snapNumber(next) {
        const bounded = Math.max(root.from, Math.min(root.to, Number(next)));
        if (!isFinite(bounded))
            return root.from;
        if (root.options && root.options.length > 0) {
            let best = root.optionValue(root.options[0]);
            let bestDistance = Math.abs(best - bounded);
            for (let i = 1; i < root.options.length; ++i) {
                const candidate = root.optionValue(root.options[i]);
                const distance = Math.abs(candidate - bounded);
                if (distance < bestDistance) {
                    best = candidate;
                    bestDistance = distance;
                }
            }
            return best;
        }
        if (root.step <= 0)
            return bounded;
        const snapped = root.from
            + Math.round((bounded - root.from) / root.step) * root.step;
        return Math.round(
            Math.max(root.from, Math.min(root.to, snapped)) * 1000000) / 1000000;
    }

    // `localX` llega en coordenadas de la pista.
    function valueAt(localX) {
        const usable = track.width;
        if (usable <= 0)
            return root.from;
        const ratio = Math.max(0, Math.min(1, localX / usable));
        return root.snapNumber(root.from + ratio * (root.to - root.from));
    }

    function stepBy(steps) {
        if (!root.available || steps === 0)
            return;
        const unit = root.step > 0
            ? root.step : Math.max(1, (root.to - root.from) / 20);
        const base = root.shownValue;
        const next = root.snapNumber(base + steps * unit);
        if (next === base)
            return;
        root.pendingValue = next;
        root.hasPending = true;
        root.moved(next);
        root.picked(next);
        root.committed(next);
    }

    function emitValue(next) {
        if (!root.available)
            return;
        const snapped = root.snapNumber(next);
        if (snapped === root.shownValue)
            return;
        root.pendingValue = snapped;
        root.hasPending = true;
        root.moved(snapped);
        root.picked(snapped);
        root.committed(snapped);
    }

    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
            root.stepBy(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
            root.stepBy(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.emitValue(root.from);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.emitValue(root.to);
            event.accepted = true;
        }
    }

    StyledSurface {
        anchors.fill: parent
        radius: Theme.radius
        variant: "internalbg"
        showBorder: false
    }

    Text {
        id: labelText

        anchors {
            left: parent.left
            leftMargin: 12
            right: valueText.left
            rightMargin: 8
            top: parent.top
            topMargin: root.touchUi ? 12 : 10
        }
        text: root.label
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: root.touchUi ? 13 : 12
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    Text {
        id: valueText

        anchors {
            right: parent.right
            rightMargin: 12
            top: parent.top
            topMargin: root.touchUi ? 12 : 10
        }
        text: root.valueText
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: root.touchUi ? 13 : 12
        font.weight: Font.DemiBold
    }

    Rectangle {
        id: track

        anchors {
            left: parent.left
            leftMargin: 12
            right: parent.right
            rightMargin: 12
            top: labelText.bottom
            topMargin: root.touchUi ? 16 : 12
        }
        height: root.touchUi ? 10 : 6
        radius: height / 2
        color: Theme.m3OutlineVariant

        StyledSurface {
            width: Math.max(0, Math.min(parent.width, root.ratio * parent.width))
            height: parent.height
            radius: parent.radius
            variant: "primary"
            showBorder: false
        }

        StyledSurface {
            width: root.touchUi ? 24 : 18
            height: width
            radius: width / 2
            y: (parent.height - height) / 2
            x: Math.max(0, Math.min(parent.width - width,
                root.ratio * parent.width - width / 2))
            variant: "primary"
            showBorder: false
        }

        // Zona de impacto: la pista manda, pero el área vertical cubre toda
        // la fila (44 px en táctil) sin robar el scroll al pulsar el texto.
        MouseArea {
            id: input

            x: 0
            y: -(height - track.height) / 2
            width: parent.width
            height: root.touchUi ? 44 : 30
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            preventStealing: root.dragging

            function updateFromMouse(mouseX) {
                const next = root.valueAt(mouseX);
                if (next === root.dragValue)
                    return;
                root.dragValue = next;
                root.moved(next);
            }

            onPressed: function(mouse) {
                root.forceActiveFocus();
                root.pressValue = root.shownValue;
                root.hasPending = false;
                root.dragging = true;
                root.dragValue = root.valueAt(mouse.x);
                root.moved(root.dragValue);
            }

            onPositionChanged: function(mouse) {
                if (!input.pressed || !root.dragging)
                    return;
                updateFromMouse(mouse.x);
            }

            onReleased: {
                if (!root.dragging)
                    return;
                const finalValue = root.dragValue;
                root.dragging = false;
                if (finalValue !== root.pressValue) {
                    root.pendingValue = finalValue;
                    root.hasPending = true;
                    root.picked(finalValue);
                    root.committed(finalValue);
                }
            }

            onCanceled: {
                if (!root.dragging)
                    return;
                root.dragging = false;
                root.hasPending = false;
                root.canceled(root.pressValue);
            }

            onWheel: function(wheel) {
                if (!root.available || wheel.angleDelta.y === 0)
                    return;
                root.stepBy(wheel.angleDelta.y > 0 ? 1 : -1);
                wheel.accepted = true;
            }
        }
    }

    Text {
        id: minText

        anchors {
            left: track.left
            top: track.bottom
            topMargin: 4
        }
        text: root.formatValue(root.from)
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: 10
    }

    Text {
        id: maxText

        anchors {
            right: track.right
            top: track.bottom
            topMargin: 4
        }
        text: root.formatValue(root.to)
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: 10
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.m3Primary
        visible: root.activeFocus
        z: 20
    }
}
