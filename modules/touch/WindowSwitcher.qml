import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

/*
  Selector de ventanas/programas abiertos del modo touch/handheld.

  Se abre desde el botón «ventanas» del notch lateral y lista las ventanas
  normales visibles del escritorio actual con su icono, título y estado.
  Pulsar una fila la enfoca (restaurándola si estaba minimizada) mediante
  kabuto-wm window-focus; pulsar fuera, Esc o el botón de cerrar lo cierra.

  Es una superficie overlay modal con namespace «utility», como el resto de
  menús de la shell: fuera del WindowHeap de Overview y sin animación de
  deslizamiento del compositor.
*/
PanelWindow {
    id: root

    required property var menuState
    required property var menuScreen
    property var windows: []

    readonly property bool opened: menuState ? menuState.opened : false
    property bool armed: false
    readonly property bool active: armed && opened
        && menuState.activeScreen === root.menuScreen
    property bool closing: false
    // Fila seleccionada por teclado (arranca en la primera, que es la activa
    // porque windowList la ordena primero).
    property int selectedIndex: 0

    readonly property int animClose: 170
    readonly property int cardRadius: Theme.roundness === 0
        ? 0 : Theme.roundness + 8
    readonly property int rowHeight: HandheldMode.enabled ? 64 : 54
    readonly property int rowGap: 6
    readonly property int headerHeight: 44
    readonly property int cardWidth: Math.min(
        root.menuScreen ? root.menuScreen.width - 24 : 560,
        HandheldMode.enabled ? 700 : 520)
    readonly property real maxBodyHeight: Math.max(120, Math.min(
        HandheldMode.enabled ? 420 : 360,
        (root.menuScreen ? root.menuScreen.height : 1080) - 220))
    readonly property var windowList: {
        const source = root.windows || [];
        const rows = [];
        for (let i = 0; i < source.length; ++i) {
            const row = source[i];
            if (!row || row.visible === false)
                continue;
            if (row.hidden === true && row.minimized !== true)
                continue;
            rows.push(row);
        }
        // La ventana activa primero; el resto conserva el orden de KWin.
        rows.sort(function(left, right) {
            return (right && right.active === true ? 1 : 0)
                - (left && left.active === true ? 1 : 0);
        });
        return rows;
    }
    readonly property int listHeight: Math.max(1, root.windowList.length)
        * root.rowHeight
        + Math.max(0, root.windowList.length - 1) * root.rowGap
    readonly property int bodyHeight: root.windowList.length === 0
        ? 96 : Math.min(root.maxBodyHeight, root.listHeight)
    readonly property int cardHeight:
        28 + root.headerHeight + 10 + root.bodyHeight

    function close() {
        if (root.menuState)
            root.menuState.close();
    }

    function normalizeSelection() {
        const count = root.windowList.length;
        if (count <= 0) {
            root.selectedIndex = -1;
            return;
        }
        if (root.selectedIndex < 0 || root.selectedIndex >= count)
            root.selectedIndex = 0;
    }

    function ensureSelectedVisible() {
        if (root.selectedIndex < 0
                || root.selectedIndex >= root.windowList.length)
            return;
        windowsView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
    }

    function moveSelection(delta) {
        const count = root.windowList.length;
        if (count <= 0) {
            root.selectedIndex = -1;
            return;
        }
        let current = root.selectedIndex;
        if (current < 0 || current >= count)
            current = 0;
        else
            current = (current + delta + count) % count;
        root.selectedIndex = current;
        root.ensureSelectedVisible();
    }

    function activateSelected() {
        const row = root.windowList[root.selectedIndex];
        if (row)
            root.activate(row);
    }

    function windowIcon(row) {
        const appId = row && row.appId ? String(row.appId) : "";
        if (appId.length === 0)
            return IconResolver.source("application-x-executable",
                "application-x-executable");
        const found = IconResolver.appIcon(appId);
        if (found && found.length > 0)
            return found;
        return IconResolver.source(appId, "application-x-executable");
    }

    function windowName(row) {
        if (!row)
            return "";
        const title = String(row.title || "").trim();
        if (title.length > 0)
            return title;
        let app = String(row.appId || "Aplicación");
        app = app.replace(/\.desktop$/i, "").split(".").pop();
        app = app.replace(/[-_]+/g, " ").trim();
        return app.length > 0
            ? app.charAt(0).toUpperCase() + app.slice(1) : "Aplicación";
    }

    function windowSubtitle(row) {
        if (!row)
            return "";
        const parts = [];
        if (row.active === true)
            parts.push("Ventana activa");
        if (row.minimized === true)
            parts.push("Minimizada");
        if (row.output)
            parts.push(String(row.output));
        if (parts.length === 0)
            parts.push(String(row.appId || "Aplicación"));
        return parts.join(" · ");
    }

    function activate(row) {
        if (!row)
            return;
        const id = String(row.uuid || "");
        if (id.length > 0) {
            if (focusProc.running)
                focusProc.running = false;
            focusProc.command = ["kabuto-wm", "window-focus", id];
            focusProc.running = true;
        }
        root.close();
    }

    visible: (root.opened || root.closing
        || (root.menuState && root.menuState.closing))
        && root.menuState
        && root.menuState.activeScreen === root.menuScreen
    anchors { top: true; left: true; right: true; bottom: true }
    exclusiveZone: -2
    aboveWindows: true
    focusable: root.active
    color: "transparent"
    // Top: sólo barra/dock/notch y el teclado quedan reservados a Overlay.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: root.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    WlrLayershell.namespace: "utility"

    onWindowListChanged: {
        root.normalizeSelection();
        root.ensureSelectedVisible();
    }

    onActiveChanged: {
        if (!root.active)
            return;
        root.normalizeSelection();
        Qt.callLater(function() {
            if (!root.active)
                return;
            root.ensureSelectedVisible();
            card.forceActiveFocus();
        });
    }

    onOpenedChanged: {
        if (root.opened) {
            root.closing = false;
            closeTimer.stop();
            root.selectedIndex = 0;
        } else {
            root.closing = true;
            closeTimer.restart();
        }
    }

    Component.onCompleted: {
        Qt.callLater(function() {
            root.armed = true;
        });
        if (root.opened) {
            root.closing = false;
        } else if (root.menuState && root.menuState.closing) {
            // El Loader puede montar el selector cuando el estado global ya
            // está cerrando: se retiene el fundido y se completa el cierre para
            // que el menú no quede atascado con la ventana montada.
            root.closing = true;
            closeTimer.restart();
        }
    }

    Timer {
        id: closeTimer
        interval: root.animClose + 20
        onTriggered: {
            root.closing = false;
            if (root.menuState
                    && typeof root.menuState.finishClose === "function")
                root.menuState.finishClose();
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.active
        onActivated: root.close()
    }

    // Un clic fuera de la tarjeta cierra el selector.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: root.close()
    }

    FocusScope {
        id: card

        anchors.centerIn: parent
        width: root.cardWidth
        height: root.cardHeight
        opacity: root.active ? 1 : 0
        focus: root.active
        activeFocusOnTab: root.active

        Keys.onUpPressed: function(event) {
            if (!root.active)
                return;
            root.moveSelection(-1);
            event.accepted = true;
        }
        Keys.onDownPressed: function(event) {
            if (!root.active)
                return;
            root.moveSelection(1);
            event.accepted = true;
        }
        Keys.onLeftPressed: function(event) {
            if (!root.active)
                return;
            root.moveSelection(-1);
            event.accepted = true;
        }
        Keys.onRightPressed: function(event) {
            if (!root.active)
                return;
            root.moveSelection(1);
            event.accepted = true;
        }
        Keys.onTabPressed: function(event) {
            if (!root.active)
                return;
            root.moveSelection((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
        }
        Keys.onBacktabPressed: function(event) {
            if (!root.active)
                return;
            root.moveSelection(-1);
            event.accepted = true;
        }
        Keys.onReturnPressed: function(event) {
            if (!root.active)
                return;
            if (!event.isAutoRepeat)
                root.activateSelected();
            event.accepted = true;
        }
        Keys.onEnterPressed: function(event) {
            if (!root.active)
                return;
            if (!event.isAutoRepeat)
                root.activateSelected();
            event.accepted = true;
        }
        Keys.onSpacePressed: function(event) {
            if (!root.active)
                return;
            if (!event.isAutoRepeat)
                root.activateSelected();
            event.accepted = true;
        }
        Keys.onEscapePressed: function(event) {
            if (!root.active)
                return;
            root.close();
            event.accepted = true;
        }

        Behavior on opacity {
            NumberAnimation {
                duration: root.active ? 200 : root.animClose
                easing.type: Easing.OutQuart
            }
        }

        StyledSurface {
            id: cardSurface
            anchors.fill: parent
            variant: "popup"
            radius: root.cardRadius
            layer.enabled: true
            layer.effect: MultiEffect {
                id: cardFx
                blurMax: 16
                shadowEnabled: true
                shadowColor: Theme.shadowColor
                shadowOpacity: 0.38
                shadowBlur: 0.5
                shadowScale: 0.97
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 16
            }
        }

        // Evita que un clic en el fondo de la tarjeta cierre el selector.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: {}
        }

        Item {
            id: header

            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 14
                leftMargin: 16
                rightMargin: 14
            }
            height: root.headerHeight

            Column {
                anchors {
                    left: parent.left
                    right: closeButton.left
                    rightMargin: 10
                    verticalCenter: parent.verticalCenter
                }
                spacing: 1

                Text {
                    width: parent.width
                    text: "Ventanas abiertas"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: root.windowList.length === 0
                        ? "No hay ventanas abiertas"
                        : (root.windowList.length + " ventana"
                            + (root.windowList.length === 1 ? "" : "s")
                            + " en este escritorio")
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
            }

            Item {
                id: closeButton

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40
                scale: closeMouse.pressed ? 0.94 : 1
                Accessible.role: Accessible.Button
                Accessible.name: "Cerrar selector de ventanas"

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.durFast
                        easing.type: Easing.OutQuart
                    }
                }

                StyledSurface {
                    anchors.centerIn: parent
                    width: 34
                    height: 34
                    radius: width / 2
                    variant: closeHover.hovered || closeMouse.pressed
                        ? "focus" : "chip"
                    showBorder: false
                }

                LineIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 18
                    color: Theme.iconTintMuted
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: closeHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.close()
                }
            }
        }

        ListView {
            id: windowsView

            anchors {
                top: header.bottom
                topMargin: 10
                left: parent.left
                leftMargin: 14
                right: parent.right
                rightMargin: 14
            }
            height: root.bodyHeight
            visible: root.windowList.length > 0
            clip: true
            spacing: root.rowGap
            model: root.windowList
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            delegate: Item {
                id: windowRow

                required property var modelData
                required property int index
                readonly property bool isActive:
                    windowRow.modelData && windowRow.modelData.active === true
                readonly property bool selected:
                    windowRow.index === root.selectedIndex
                Accessible.role: Accessible.Button
                Accessible.name: root.windowName(windowRow.modelData)
                Accessible.description: root.windowSubtitle(windowRow.modelData)

                width: windowsView.width
                height: root.rowHeight
                // Feedback táctil de pulsación (el hover no existe en touch):
                // la fila se comprime ligeramente y las inactivas muestran el
                // relleno de foco mientras el dedo está apoyado.
                scale: rowMouse.pressed ? 0.98 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.durFast
                        easing.type: Easing.OutQuart
                    }
                }

                StyledSurface {
                    anchors.fill: parent
                    radius: 14
                    variant: windowRow.isActive ? "primary" : "chip"
                    showBorder: false
                }

                StyledSurface {
                    anchors.fill: parent
                    radius: 14
                    variant: "focus"
                    showBorder: false
                    opacity: !windowRow.isActive
                        && (windowRow.selected || rowHover.hovered
                            || rowMouse.pressed) ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durFast
                            easing.type: Easing.OutQuart
                        }
                    }
                }

                Row {
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                    }
                    spacing: 10

                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 34

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: HandheldMode.enabled ? 27 : 24
                            source: root.windowIcon(windowRow.modelData)
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 34 - 10 - 52 - 10
                        spacing: 2

                        Text {
                            width: parent.width
                            text: root.windowName(windowRow.modelData)
                            color: windowRow.isActive
                                ? Theme.surfaceItemColor("primary")
                                : (windowRow.selected
                                    ? Theme.surfaceItemColor("focus")
                                    : Theme.text)
                            font.family: Theme.fontUI
                            font.pixelSize: HandheldMode.enabled ? 14 : 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: root.windowSubtitle(windowRow.modelData)
                            color: windowRow.isActive
                                ? Theme.surfaceItemColor("primary")
                                : Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 42
                        height: 22
                        visible: windowRow.isActive

                        StyledSurface {
                            anchors.fill: parent
                            radius: 11
                            variant: "focus"
                            showBorder: false
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Activa"
                            // La píldora es superficie focus sobre la fila
                            // primary: la tinta sale de la propia superficie
                            // focus, no del onPrimary de la fila.
                            color: Theme.surfaceItemColor("focus")
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: rowHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activate(windowRow.modelData)
                }
            }
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 18
            spacing: 8
            visible: root.windowList.length === 0

            LineIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "window"
                size: 24
                color: Theme.iconTintMuted
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Abre una aplicación para verla aquí"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }
    }

    Process {
        id: focusProc
        command: ["kabuto-wm", "window-focus", ""]
    }
}
