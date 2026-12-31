import QtQuick
import "../theme"
import "../theme/StyleProfiles.js" as StyleProfiles
import "../modules/icons"

/*
  Campo de color reutilizable del editor de temas y rices.

  Muestra una muestra del color, una entrada de texto para el valor y un botón
  para restablecerlo. Acepta hex de 3, 4, 6 u 8 cifras (con o sin almohadilla)
  y, cuando allowRole está activo, también nombres de rol de StyleProfiles
  (por ejemplo surface o primary), útiles en las recetas de superficie.

  El color escrito es un dato del usuario: la muestra lo pinta sólo si es
  válido y, si no, cae al valor de respaldo o a un token del tema. La interfaz
  no lleva colores fijos ni controles de Qt.
*/
Item {
    id: root

    property string label: ""
    property string value: ""
    property string fallback: ""
    property bool compact: false
    // Acepta también un nombre de rol puro además de un hex.
    property bool allowRole: false
    // 0 usa el ancho automático según compact/touch.
    property real labelWidth: 0

    signal edited(string hex)
    signal resetRequested()

    readonly property bool touchUi: HandheldMode.enabled
    readonly property real resolvedLabelWidth: root.labelWidth > 0
        ? root.labelWidth
        : (root.compact
            ? (root.touchUi ? 112 : 92)
            : (root.touchUi ? 132 : 108))

    implicitHeight: root.compact
        ? (root.touchUi ? 40 : 28)
        : (root.touchUi ? 46 : 32)
    height: root.implicitHeight
    implicitWidth: 220

    function normalizeHex(text) {
        if (text === undefined || text === null)
            return "";
        let raw = String(text).trim();
        if (raw.length === 0)
            return "";
        if (raw.charAt(0) !== "#")
            raw = "#" + raw;
        const body = raw.slice(1);
        if (!/^([0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(body))
            return "";
        let hex = body.toLowerCase();
        if (hex.length === 3) {
            hex = hex.charAt(0) + hex.charAt(0)
                + hex.charAt(1) + hex.charAt(1)
                + hex.charAt(2) + hex.charAt(2);
        } else if (hex.length === 4) {
            hex = hex.charAt(0) + hex.charAt(0)
                + hex.charAt(1) + hex.charAt(1)
                + hex.charAt(2) + hex.charAt(2)
                + hex.charAt(3) + hex.charAt(3);
        }
        return "#" + hex;
    }

    function isRoleToken(text) {
        const token = String(text || "").trim();
        if (!/^[A-Za-z][A-Za-z0-9_]*$/.test(token))
            return false;
        if (typeof StyleProfiles.isColorRole === "function")
            return StyleProfiles.isColorRole(token, ThemeStyle.profile);
        return true;
    }

    function isValid(text) {
        if (root.normalizeHex(text) !== "")
            return true;
        return root.allowRole && root.isRoleToken(text);
    }

    function resolvedColor(text) {
        const token = String(text || "").trim();
        if (token.length === 0)
            return "";
        const hex = root.normalizeHex(token);
        if (hex !== "")
            return hex;
        if (!root.allowRole || !root.isRoleToken(token))
            return "";
        return StyleProfiles.resolveColor(
            token, Theme.m3Colors, ThemeStyle.profile);
    }

    // Convierte un hex CSS (RRGGBBAA) al formato de color de QML (AARRGGBB).
    function qtColor(text) {
        const hex = root.normalizeHex(text);
        if (hex === "")
            return "";
        if (hex.length === 9)
            return "#" + hex.slice(7, 9) + hex.slice(1, 7);
        return hex;
    }

    readonly property bool validValue: root.isValid(root.value)
    readonly property color swatchColor: {
        const current = root.resolvedColor(root.value);
        if (current !== "") {
            const qt = root.qtColor(current);
            if (qt !== "")
                return qt;
        }
        const spare = root.resolvedColor(root.fallback);
        if (spare !== "") {
            const qtSpare = root.qtColor(spare);
            if (qtSpare !== "")
                return qtSpare;
        }
        return Theme.m3OutlineVariant;
    }
    readonly property color swatchEdge: Theme.m3OutlineVariant

    // Último valor volcado en el campo: si el usuario no ha cambiado el texto
    // (input.text sigue siendo este), un valor externo nuevo se refleja aunque
    // el campo conserve el foco; si está editando, no se pisa lo escrito.
    property string syncedText: ""

    function syncText(force) {
        if (!input)
            return;
        const editing = input.activeFocus && input.text !== root.syncedText;
        if (force === true || !editing) {
            input.text = root.value;
            root.syncedText = root.value;
        }
    }

    function commitText() {
        if (!input)
            return;
        const raw = String(input.text || "").trim();
        let next = root.normalizeHex(raw);
        if (next === "" && root.allowRole && root.isRoleToken(raw))
            next = raw;
        if (next === "") {
            input.text = root.value;
            root.syncedText = root.value;
            return;
        }
        if (next !== root.value)
            root.edited(next);
        input.text = next;
        root.syncedText = next;
    }

    onValueChanged: root.syncText()
    Component.onCompleted: root.syncText(true)

    Text {
        id: labelText

        visible: root.label !== ""
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
        }
        width: visible ? root.resolvedLabelWidth : 0
        text: root.label
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: root.compact
            ? (root.touchUi ? 12 : 10)
            : (root.touchUi ? 13 : 11)
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    StyledSurface {
        id: fieldSurface

        anchors {
            left: labelText.right
            right: resetButton.left
            leftMargin: root.label !== "" ? 6 : 0
            rightMargin: 5
            verticalCenter: parent.verticalCenter
        }
        height: root.compact
            ? (root.touchUi ? 36 : 24)
            : (root.touchUi ? 40 : 26)
        radius: root.compact ? 8 : 9
        variant: "internalbg"
        showBorder: true
        borderWidth: 1
        borderColor: input.activeFocus
            ? Theme.m3Primary : Theme.m3OutlineVariant

        Rectangle {
            id: swatch

            anchors {
                left: parent.left
                leftMargin: root.compact ? 4 : 6
                verticalCenter: parent.verticalCenter
            }
            width: root.compact
                ? (root.touchUi ? 18 : 14)
                : (root.touchUi ? 22 : 17)
            height: width
            radius: root.compact ? 4 : 5
            color: root.swatchColor
            border.width: 1
            border.color: root.swatchEdge
        }

        Text {
            anchors {
                left: swatch.right
                right: parent.right
                leftMargin: 5
                rightMargin: 5
                verticalCenter: parent.verticalCenter
            }
            visible: input.text.length === 0 && !input.activeFocus
            text: "RRGGBB"
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: root.compact
                ? (root.touchUi ? 12 : 10)
                : (root.touchUi ? 13 : 11)
            elide: Text.ElideRight
        }

        TextInput {
            id: input

            anchors {
                left: swatch.right
                right: parent.right
                leftMargin: 5
                rightMargin: 5
                verticalCenter: parent.verticalCenter
            }
            color: Theme.text
            selectionColor: Theme.m3Primary
            selectedTextColor: Theme.surfaceItemColor("primary")
            font.family: Theme.fontMono
            font.pixelSize: root.compact
                ? (root.touchUi ? 12 : 10)
                : (root.touchUi ? 13 : 11)
            selectByMouse: true
            activeFocusOnPress: true
            inputMethodHints: Qt.ImhNoPredictiveText
            clip: true
            onEditingFinished: root.commitText()
            onActiveFocusChanged: {
                if (activeFocus) {
                    VirtualKeyboard.fieldFocused(input);
                } else {
                    VirtualKeyboard.fieldBlurred(input);
                    root.commitText();
                }
            }
        }
    }

    StyledSurface {
        id: resetButton

        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        width: root.compact
            ? (root.touchUi ? 34 : 24)
            : (root.touchUi ? 38 : 26)
        height: width
        radius: root.compact ? 7 : 8
        variant: resetHover.hovered ? "focus" : "chip"
        showBorder: false

        LineIcon {
            anchors.centerIn: parent
            name: "refresh"
            size: root.compact
                ? (root.touchUi ? 15 : 12)
                : (root.touchUi ? 17 : 14)
            color: Theme.iconTintMuted
        }

        HoverHandler {
            id: resetHover

            enabled: !HandheldMode.enabled
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                // El MouseArea no roba el foco al TextInput: hay que soltarlo
                // antes de restablecer para que el texto viejo no vuelva al
                // perder el foco después.
                input.focus = false;
                root.resetRequested();
                root.syncText(true);
            }
        }
    }
}
