import Quickshell
import Quickshell.Io
import QtQuick
import "../../theme"
import "../../components"
import "../icons"

// Diálogo para vincular, renombrar, recolorear y quitar calendarios de Google.
// Vive dentro de la categoría Calendario (no es una ventana aparte) y habla con
// kabuto-gcal, que es el único dueño de la URL secreta.
Item {
    id: root

    readonly property bool touchUi: HandheldMode.enabled

    property var calendars: []
    property bool opened: false
    property string statusText: ""
    property bool statusError: false
    property bool busy: false

    signal closed()
    signal changed()

    // Paleta de identidad de Google: son datos de color de calendario que
    // viajan a kabuto-gcal (no chrome de la shell); el resto del diálogo usa
    // los tokens de Theme.
    readonly property var palette: [
        "#4285F4", "#EA4335", "#FBBC05", "#34A853",
        "#A142F4", "#24C1E0", "#FF6D01", "#E91E63"
    ]

    property string pendingColor: root.palette[0]
    property string pendingId: ""
    property string pendingMessage: ""
    property string pendingAction: "save"

    readonly property string activeColor: root.colorOfPending()

    function colorOfPending() {
        for (let i = 0; i < root.calendars.length; i++) {
            if (root.calendars[i].id === root.pendingId)
                return String(root.calendars[i].color);
        }
        return root.pendingColor;
    }

    function close() {
        VirtualKeyboard.hide();
        root.opened = false;
        root.statusText = "";
        root.statusError = false;
        root.pendingId = "";
        root.pendingColor = root.palette[0];
        if (urlField)
            urlField.text = "";
        if (nameField)
            nameField.text = "";
        root.closed();
    }

    Component.onDestruction: {
        VirtualKeyboard.fieldBlurred(null);
        if (root.opened)
            root.closed();
    }

    function runScript(args, message, action) {
        if (root.busy || runner.running)
            return;
        root.busy = true;
        root.statusText = "";
        root.statusError = false;
        root.pendingMessage = message;
        root.pendingAction = action ? String(action) : "save";
        runner.command = ["kabuto-gcal"].concat(args);
        runner.running = true;
    }

    function saveNew() {
        if (urlField.text.length === 0) {
            root.statusError = true;
            root.statusText = "Pega la dirección iCal de tu calendario";
            return;
        }
        const args = ["set-url", urlField.text];
        if (nameField.text.length > 0)
            args.push("--name", nameField.text);
        args.push("--color", root.pendingColor);
        root.runScript(args, "Calendario vinculado", "save");
    }

    function toggleEnabled(calendar) {
        root.runScript(
            ["set-enabled", calendar.id, calendar.enabled ? "false" : "true"],
            calendar.enabled ? "Calendario desactivado" : "Calendario activado",
            "toggle"
        );
    }

    function removeCalendar(calendar) {
        root.runScript(["remove", calendar.id], "Calendario quitado", "remove");
    }

    function pickColor(color) {
        if (root.busy || runner.running)
            return;
        root.pendingColor = color;
        if (root.pendingId.length > 0) {
            const id = root.pendingId;
            root.pendingId = "";
            root.runScript(["set-color", id, color], "Color actualizado", "color");
        }
    }

    Rectangle {
        anchors.fill: parent
        // Velo del modal: el color de sombra del perfil activo con la misma
        // opacidad que el scrim anterior, sin negro fijo.
        color: Qt.alpha(Theme.shadowColor, 0.66)
        opacity: root.opened ? 1 : 0
        visible: root.opened || opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        MouseArea {
            anchors.fill: parent
            onPressed: VirtualKeyboard.hide()
            onClicked: root.close()
        }
    }

    StyledSurface {
        id: card
        anchors.centerIn: parent
        width: root.touchUi ? Math.min(Screen.width - 24, 520) : 380
        height: root.touchUi
            ? Math.min(Screen.height - 48,
                Math.max(360, contentColumn.implicitHeight + 32))
            : Math.min(520, Math.max(320, contentColumn.implicitHeight + 32))
        radius: 24
        variant: "popup"
        showBorder: true
        borderWidth: 1
        borderColor: Theme.m3Outline
        opacity: root.opened ? 1 : 0
        visible: root.opened || opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        // Absorbe los clics dentro de la tarjeta: sin esto caen al overlay y la
        // cierran al pulsar cualquier espacio vacío.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: VirtualKeyboard.hide()
        }

        Column {
            id: contentColumn
            anchors.fill: parent
            anchors.margins: 16
            spacing: root.touchUi ? 12 : 10

            Item {
                id: header
                width: parent.width
                height: root.touchUi ? 44 : 20

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Vincular calendarios"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 15 : 13
                    font.weight: Font.DemiBold
                }

                StyledSurface {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.touchUi ? 44 : 20
                    height: root.touchUi ? 44 : 20
                    radius: width / 2
                    variant: closeHover.hovered ? "focus" : "chip"
                    showBorder: false

                    LineIcon {
                        anchors.centerIn: parent
                        name: "close"
                        size: root.touchUi ? 20 : 16
                        color: closeHover.hovered
                            ? Theme.iconTintHover : Theme.iconTintMuted
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: closeHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Cerrar"
                        description: "Cerrar el diálogo de calendarios"
                        focusRadius: parent.radius
                        onClicked: root.close()
                    }
                }
            }

            ListView {
                id: calendarList
                width: parent.width
                height: Math.min(contentHeight, root.touchUi ? 144 : 130)
                clip: true
                model: root.calendars
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: calendarRow
                    required property var modelData
                    property bool confirmRemove: false

                    width: calendarList.width
                    height: root.touchUi ? 48 : 26

                    Timer {
                        interval: 3000
                        running: calendarRow.confirmRemove
                        repeat: false
                        onTriggered: calendarRow.confirmRemove = false
                    }

                    Item {
                        id: swatch
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.touchUi ? 36 : 12
                        height: width

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.touchUi ? 16 : 12
                            height: width
                            radius: width / 2
                            color: modelData.color
                            border.width: root.pendingId === modelData.id ? 2 : 0
                            border.color: Theme.text
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            cursorShape: Qt.PointingHandCursor
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: "Color de " + modelData.name
                            description: "Elegir este calendario para cambiar su color"
                            enabled: !root.busy
                            checkable: true
                            checked: root.pendingId === modelData.id
                            focusRadius: width / 2
                            onClicked: root.pendingId = modelData.id
                        }
                    }

                    TextInput {
                        id: nameInput
                        anchors.left: swatch.right
                        anchors.leftMargin: root.touchUi ? 10 : 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.touchUi
                            ? Math.max(100, parent.width * 0.34) : 130
                        height: root.touchUi ? 40 : implicitHeight
                        clip: true
                        text: modelData.name
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 13 : 10
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        activeFocusOnPress: true
                        enabled: !root.busy
                        inputMethodHints: Qt.ImhNoPredictiveText
                        onActiveFocusChanged: {
                            if (activeFocus)
                                VirtualKeyboard.fieldFocused(nameInput);
                            else
                                VirtualKeyboard.fieldBlurred(nameInput);
                        }
                        onEditingFinished: {
                            if (text !== modelData.name)
                                root.runScript(
                                    ["set-name", modelData.id, text],
                                    "Nombre actualizado", "name");
                        }
                    }

                    Text {
                        anchors.left: nameInput.right
                        anchors.right: enabledButton.left
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.ical_tail
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 11 : 10
                        elide: Text.ElideRight
                    }

                    Item {
                        id: enabledButton
                        anchors.right: removeButton.left
                        anchors.rightMargin: root.touchUi ? 4 : 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: enabledLabel.implicitWidth
                            + (root.touchUi ? 20 : 0)
                        height: root.touchUi ? 40 : 16

                        Text {
                            id: enabledLabel
                            anchors.centerIn: parent
                            text: modelData.enabled ? "activo" : "inactivo"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 11 : 10
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: (modelData.enabled ? "Desactivar " : "Activar ")
                                + modelData.name
                            description: modelData.enabled
                                ? "El calendario está activo"
                                : "El calendario está inactivo"
                            enabled: !root.busy
                            checkable: true
                            checked: modelData.enabled
                            focusRadius: 8
                            onClicked: root.toggleEnabled(modelData)
                        }
                    }

                    Item {
                        id: removeButton
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: removeLabel.implicitWidth
                            + (root.touchUi ? 24 : 0)
                        height: root.touchUi ? 40 : 16

                        Text {
                            id: removeLabel
                            anchors.centerIn: parent
                            text: calendarRow.confirmRemove ? "¿Quitar?" : "Quitar"
                            color: calendarRow.confirmRemove
                                ? Theme.m3Error : Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchUi ? 12 : 10
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: calendarRow.confirmRemove
                                ? "Confirmar quitar " + modelData.name
                                : "Quitar " + modelData.name
                            description: "Elimina el calendario vinculado"
                            enabled: !root.busy
                            focusRadius: 8
                            onClicked: {
                                if (calendarRow.confirmRemove) {
                                    calendarRow.confirmRemove = false;
                                    root.removeCalendar(modelData);
                                } else {
                                    calendarRow.confirmRemove = true;
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.hairline
            }

            Text {
                text: "Nuevo calendario"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 11 : 10
                font.weight: Font.DemiBold
            }

            Item {
                width: parent.width
                height: root.touchUi ? 44 : 16

                StyledSurface {
                    visible: root.touchUi
                    anchors.fill: parent
                    radius: 12
                    variant: "chip"
                    showBorder: false
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: root.touchUi ? 12 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    visible: nameField.text.length === 0
                    text: "Nombre (opcional)"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 10
                }

                TextInput {
                    id: nameField
                    anchors.fill: parent
                    anchors.leftMargin: root.touchUi ? 12 : 0
                    anchors.rightMargin: root.touchUi ? 12 : 0
                    clip: true
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 10
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    activeFocusOnPress: true
                    enabled: !root.busy
                    inputMethodHints: Qt.ImhNoPredictiveText
                    onActiveFocusChanged: {
                        if (activeFocus)
                            VirtualKeyboard.fieldFocused(nameField);
                        else
                            VirtualKeyboard.fieldBlurred(nameField);
                    }
                }
            }

            Item {
                width: parent.width
                height: root.touchUi ? 44 : 16

                StyledSurface {
                    visible: root.touchUi
                    anchors.fill: parent
                    radius: 12
                    variant: "chip"
                    showBorder: false
                }

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: root.touchUi ? 12 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    visible: urlField.text.length === 0
                    text: "Dirección iCal"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 10
                }

                TextInput {
                    id: urlField
                    anchors.fill: parent
                    anchors.leftMargin: root.touchUi ? 12 : 0
                    anchors.rightMargin: root.touchUi ? 12 : 0
                    clip: true
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 13 : 10
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    activeFocusOnPress: true
                    enabled: !root.busy
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhUrlCharactersOnly
                    onActiveFocusChanged: {
                        if (activeFocus)
                            VirtualKeyboard.fieldFocused(urlField);
                        else
                            VirtualKeyboard.fieldBlurred(urlField);
                    }
                }
            }

            Row {
                spacing: 8

                StyledSurface {
                    radius: root.touchUi ? 12 : 8
                    variant: pasteHover.hovered ? "focus" : "chip"
                    showBorder: false
                    width: pasteLabel.implicitWidth
                        + (root.touchUi ? 28 : 16)
                    height: root.touchUi ? 44 : 26

                    Text {
                        id: pasteLabel
                        anchors.centerIn: parent
                        text: "Pegar"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 12 : 10
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: pasteHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Pegar"
                        description: "Pega la dirección iCal desde el portapapeles"
                        enabled: !root.busy
                        focusRadius: parent.radius
                        onClicked: paste.running = true
                    }
                }

                StyledSurface {
                    radius: root.touchUi ? 12 : 8
                    variant: saveHover.hovered ? "primaryFocus" : "primary"
                    showBorder: false
                    width: saveLabel.implicitWidth
                        + (root.touchUi ? 28 : 18)
                    height: root.touchUi ? 44 : 26

                    Text {
                        id: saveLabel
                        anchors.centerIn: parent
                        text: "Guardar"
                        color: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 12 : 10
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: saveHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Guardar"
                        description: "Vincula el calendario nuevo con la dirección iCal"
                        enabled: !root.busy
                        focusRadius: parent.radius
                        onClicked: root.saveNew()
                    }
                }

                StyledSurface {
                    radius: root.touchUi ? 12 : 8
                    variant: settingsHover.hovered ? "focus" : "chip"
                    showBorder: false
                    width: settingsLabel.implicitWidth
                        + (root.touchUi ? 28 : 16)
                    height: root.touchUi ? 44 : 26

                    Text {
                        id: settingsLabel
                        anchors.centerIn: parent
                        text: "Abrir ajustes de Google"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi ? 12 : 10
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: settingsHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    ActionButton {
                        anchors.fill: parent
                        label: "Abrir ajustes de Google"
                        description: "Abre la configuración de Google Calendar en el navegador"
                        enabled: !root.busy
                        focusRadius: parent.radius
                        onClicked: openSettings.running = true
                    }
                }
            }

            Row {
                spacing: root.touchUi ? 4 : 6

                Text {
                    text: root.pendingId.length > 0 ? "Color del calendario" : "Color"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchUi ? 11 : 9
                }

                Repeater {
                    model: root.palette

                    delegate: Item {
                        id: paletteSwatch
                        required property var modelData
                        required property int index
                        readonly property bool selected: root.activeColor === String(modelData)
                        width: root.touchUi ? 36 : 18
                        height: width

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.touchUi ? 18 : 12
                            height: width
                            radius: width / 2
                            color: paletteSwatch.modelData
                        }

                        Rectangle {
                            anchors.centerIn: parent
                            width: root.touchUi ? 32 : 18
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: paletteSwatch.selected ? 2 : 1
                            border.color: paletteSwatch.selected
                                ? Theme.text
                                : (swatchHover.hovered ? Theme.textDim : "transparent")
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: swatchHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        ActionButton {
                            anchors.fill: parent
                            label: "Color de calendario "
                                + (paletteSwatch.index + 1)
                            description: "Elegir este color de la paleta"
                            enabled: !root.busy
                            checkable: true
                            checked: paletteSwatch.selected
                            focusRadius: width / 2
                            onClicked: root.pickColor(paletteSwatch.modelData)
                        }
                    }
                }
            }

            Text {
                width: parent.width
                text: root.busy ? "Guardando…" : root.statusText
                color: root.statusError ? Theme.m3Error : Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchUi ? 12 : 10
                wrapMode: Text.WordWrap
            }
        }
    }

    Process {
        id: paste
        command: ["wl-paste", "--no-newline"]

        stdout: StdioCollector {
            onStreamFinished: {
                const pasted = String(text || "").trim();
                // Un portapapeles vacío o un fallo de wl-paste no debe
                // borrar la dirección que el usuario ya había escrito.
                if (pasted.length === 0)
                    return;
                urlField.text = pasted;
                // Deja a la vista el final de la URL, que es lo que identifica
                // el calendario al revisarla.
                urlField.cursorPosition = urlField.text.length;
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.close()
    }

    Process {
        id: openSettings
        command: ["xdg-open", "https://calendar.google.com/calendar/settings"]
    }

    Process {
        id: runner

        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false;
                const raw = String(text || "").trim();
                if (!raw) {
                    root.statusError = true;
                    root.statusText = "No se pudo leer la respuesta del script";
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    if (data && data.ok) {
                        root.statusError = false;
                        root.statusText = root.pendingMessage;
                        if (root.pendingAction === "save") {
                            urlField.text = "";
                            nameField.text = "";
                            root.pendingColor = root.palette[0];
                        }
                        root.pendingAction = "";
                        root.changed();
                    } else {
                        root.statusError = true;
                        root.statusText = data && data.error
                            ? data.error
                            : "No se pudo completar la operación";
                    }
                } catch (error) {
                    root.statusError = true;
                    root.statusText = "No se pudo leer la respuesta del script";
                }
            }
        }

        // Si el proceso muere sin stdout (binario ausente o error de arranque)
        // evita que el diálogo se quede en «Guardando…» para siempre.
        onExited: function(exitCode) {
            if (!root.busy)
                return;
            root.busy = false;
            if (exitCode !== 0) {
                root.statusError = true;
                if (root.statusText.length === 0)
                    root.statusText = "No se pudo completar la operación";
            }
        }
    }
}
