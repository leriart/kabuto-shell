import QtQuick
import "../../theme"
import "../../components"
import "../icons"

/*
  Entrada numérica compacta con flechas arriba/abajo.

  Se usa para la posición x/y de los monitores. El texto se confirma al
  perder el foco o pulsar Intro; las flechas avanzan de uno en uno y avisan
  con `valueEdited` sin escribir nada por su cuenta.
*/
StyledSurface {
    id: root

    property string label: ""
    property int value: 0
    property int minimum: -10000
    property int maximum: 10000
    property bool available: true
    property bool compact: false
    // En compacto la etiqueta se oculta salvo que el panel la necesite para
    // distinguir campos (p. ej. X/Y de la posición del monitor).
    property bool showCompactLabel: false

    readonly property bool touchUi: HandheldMode.enabled

    signal valueEdited(int value)

    implicitHeight: root.compact
        ? (root.touchUi ? 36 : 24)
        : (root.touchUi ? 44 : 30)
    implicitWidth: root.compact
        ? (root.touchUi ? 56 : 48)
        : (root.touchUi ? 116 : 108)
    radius: root.compact
        ? (root.touchUi ? 10 : 8)
        : (root.touchUi ? 12 : 10)
    variant: "internalbg"
    showBorder: root.activeFocus || field.activeFocus
    borderWidth: 1
    borderColor: Theme.m3Primary
    opacity: root.available ? 1 : 0.55
    activeFocusOnTab: root.available

    Accessible.role: Accessible.SpinBox
    Accessible.name: root.label
    Accessible.description: String(root.value)
    Accessible.focusable: true
    Accessible.onIncreaseAction: root.stepBy(1)
    Accessible.onDecreaseAction: root.stepBy(-1)

    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        if (event.key === Qt.Key_Up) {
            root.stepBy(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            root.stepBy(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
            field.forceActiveFocus();
            event.accepted = true;
        }
    }

    function updateText() {
        if (field)
            field.text = String(root.value);
    }

    function commitText() {
        if (!field)
            return;
        const parsed = parseInt(String(field.text).trim(), 10);
        if (isNaN(parsed) || parsed < root.minimum || parsed > root.maximum) {
            field.text = String(root.value);
            return;
        }
        field.text = String(parsed);
        if (parsed !== root.value)
            root.valueEdited(parsed);
    }

    function stepBy(delta) {
        const next = Math.max(root.minimum, Math.min(root.maximum, root.value + delta));
        if (next === root.value)
            return;
        // El valor lo actualiza quien escucha (el borrador del panel): no
        // se asigna aquí para no romper el binding de la propiedad.
        field.text = String(next);
        root.valueEdited(next);
    }

    onValueChanged: root.updateText()
    Component.onCompleted: root.updateText()

    Text {
        id: labelText

        // En compacto sólo se muestra si el panel lo pide (X/Y de Monitores).
        visible: !root.compact || root.showCompactLabel
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
            leftMargin: root.compact ? 5 : 9
        }
        text: root.compact ? root.label.toUpperCase() : root.label
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: root.compact ? 10 : (root.touchUi ? 12 : 11)
        font.weight: root.compact ? Font.DemiBold : Font.Normal
    }

    TextInput {
        id: field

        anchors {
            left: labelText.visible && root.compact ? labelText.right : parent.left
            right: steppers.left
            verticalCenter: parent.verticalCenter
            leftMargin: root.compact
                ? (labelText.visible ? 3 : 4)
                : 22
            rightMargin: root.compact ? 1 : 2
        }
        horizontalAlignment: root.compact
            ? TextInput.AlignHCenter
            : TextInput.AlignLeft
        text: String(root.value)
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: root.compact
            ? (root.touchUi ? 12 : 10)
            : (root.touchUi ? 13 : 11)
        selectByMouse: true
        activeFocusOnPress: true
        inputMethodHints: Qt.ImhFormattedNumbersOnly
        enabled: root.available
        validator: IntValidator { bottom: root.minimum; top: root.maximum }
        onActiveFocusChanged: {
            if (activeFocus)
                VirtualKeyboard.fieldFocused(field);
            else
                VirtualKeyboard.fieldBlurred(field);
        }
        onEditingFinished: root.commitText()
        Keys.onUpPressed: root.stepBy(1)
        Keys.onDownPressed: root.stepBy(-1)
    }

    Item {
        id: steppers

        anchors {
            right: parent.right
            top: parent.top
            bottom: parent.bottom
            rightMargin: root.compact ? 2 : 3
        }
        width: root.compact
            ? (root.touchUi ? 22 : 16)
            : (root.touchUi ? 24 : 18)

        StyledSurface {
            visible: root.compact
            anchors.fill: parent
            anchors.topMargin: 3
            anchors.bottomMargin: 3
            radius: 4
            variant: "chip"
            showBorder: false
        }

        LineIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.compact ? 2 : 3
            name: "chevron-up"
            size: root.touchUi
                ? (root.compact ? 14 : 16)
                : (root.compact ? 12 : 14)
            color: Theme.iconTintMuted
        }

        LineIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.compact ? 2 : 3
            name: "chevron-down"
            size: root.touchUi
                ? (root.compact ? 14 : 16)
                : (root.compact ? 12 : 14)
            color: Theme.iconTintMuted
        }

        MouseArea {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: parent.height / 2
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onClicked: root.stepBy(1)
        }

        MouseArea {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: parent.height / 2
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onClicked: root.stepBy(-1)
        }
    }
}
