pragma ComponentBehavior: Bound

import QtQuick
import "../../theme"
import "../../components"

/*
  Control segmentado: elige una opción entre dos o más en una sola fila.
  La usan el modo día/noche y el modo del dock.
*/
Row {
    id: control

    required property var options
    required property string value
    // Variante compacta para tarjetas densas; conserva la semántica.
    property bool compact: false

    readonly property bool touchUi: HandheldMode.enabled

    signal picked(string key)

    spacing: control.compact
        ? (control.touchUi ? 6 : 5)
        : (control.touchUi ? 6 : 4)
    height: control.compact
        ? (control.touchUi ? 36 : 24)
        : (control.touchUi ? 52 : 44)
    activeFocusOnTab: control.enabled

    readonly property string currentLabel: {
        const opts = control.options || [];
        for (let i = 0; i < opts.length; ++i) {
            if (String(opts[i].key) === String(control.value))
                return String(opts[i].label || opts[i].key);
        }
        return "";
    }

    // Accessible.role sin enum en este build (PageTabList no expuesto)
    Accessible.name: control.currentLabel.length > 0
        ? control.currentLabel : "Opciones"
    Accessible.description: "Selector de opciones"
    Accessible.focusable: true

    function stepOption(delta) {
        const options = control.options || [];
        if (options.length === 0)
            return;
        let index = 0;
        for (let i = 0; i < options.length; ++i) {
            if (String(options[i].key) === String(control.value)) {
                index = i;
                break;
            }
        }
        for (let tries = 0; tries < options.length; ++tries) {
            index = (index + delta + options.length) % options.length;
            if (options[index] && options[index].disabled !== true) {
                control.picked(String(options[index].key));
                return;
            }
        }
    }

    function pickCurrent() {
        const options = control.options || [];
        for (let i = 0; i < options.length; ++i) {
            if (String(options[i].key) === String(control.value)
                    && options[i].disabled !== true) {
                control.picked(String(options[i].key));
                return;
            }
        }
    }

    Keys.onLeftPressed: control.stepOption(-1)
    Keys.onRightPressed: control.stepOption(1)
    Keys.onUpPressed: control.stepOption(-1)
    Keys.onDownPressed: control.stepOption(1)
    Keys.onSpacePressed: control.pickCurrent()
    Keys.onReturnPressed: control.pickCurrent()
    Keys.onEnterPressed: control.pickCurrent()

    Repeater {
        model: control.options

        delegate: StyledSurface {
            id: segment

            required property var modelData

            // Una opción puede venir inhabilitada (disabled: true): se ve
            // apagada y no responde al clic. El índice del modelo respeta
            // aria-disabled como el resto de los controles.
            readonly property bool optionDisabled: segment.modelData.disabled === true
            readonly property bool current: modelData.key === control.value
            readonly property real slot:
                (control.width - (control.options.length - 1) * control.spacing)
                    / control.options.length

            width: slot
            height: control.height
            radius: control.compact ? 9 : 12
            variant: segment.current ? "primary" : "internalbg"
            showBorder: false
            opacity: segment.optionDisabled ? 0.35 : 1

            Accessible.role: Accessible.RadioButton
            Accessible.name: String(segment.modelData.label || "")
            Accessible.checked: segment.current

            Text {
                anchors.centerIn: parent
                width: parent.width - (control.compact ? 2 : 4)
                horizontalAlignment: Text.AlignHCenter
                text: segment.modelData.label
                color: segment.current
                    ? Theme.surfaceItemColor("primary")
                    : Theme.text
                font.family: Theme.fontUI
                font.pixelSize: control.compact
                    ? (control.touchUi ? 12 : 10)
                    : (control.touchUi ? 14 : 13)
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            MouseArea {
                anchors.fill: parent
                enabled: !segment.optionDisabled
                cursorShape: segment.optionDisabled
                    ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                    control.forceActiveFocus();
                    control.picked(segment.modelData.key);
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: control.compact ? 9 : 12
                color: "transparent"
                border.width: 1
                border.color: Theme.m3Primary
                visible: control.activeFocus
                z: 5
            }
        }
    }
}
