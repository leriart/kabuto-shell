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
    required property var screen
    property var windows: []

    readonly property bool opened: menuState ? menuState.opened : false
    property bool armed: false
    readonly property bool active: armed && opened
        && menuState.activeScreen === screen
    property bool closing: false

    readonly property int animClose: 170
    readonly property int cardRadius: Theme.roundness === 0
        ? 0 : Theme.roundness + 8
    readonly property int rowHeight: HandheldMode.enabled ? 64 : 54
    readonly property int rowGap: 6
    readonly property int headerHeight: 44
    readonly property int cardWidth: Math.min(
        screen ? screen.width - 24 : 560,
        HandheldMode.enabled ? 700 : 520)
    readonly property real maxBodyHeight: Math.max(120, Math.min(
        HandheldMode.enabled ? 420 : 360,
        (screen ? screen.height : 1080) - 220))
    readonly property var windowList: {
        const source = root.windows || [];
        const rows = [];
        for (let i = 0; i < source.length; ++i) {
            const row = source[i];
            if (!row || row.visible === false)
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
    exclusionMode: ExclusionMode.Ignore
    aboveWindows: true
    focusable: root.active
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    WlrLayershell.namespace: "utility"

    onOpenedChanged: {
        if (root.opened) {
            root.closing = false;
            closeTimer.stop();
        } else {
            root.closing = true;
            closeTimer.restart();
        }
    }

    Component.onCompleted: {
        Qt.callLater(function() {
            root.armed = true;
        });
        if (root.opened)
            root.closing = false;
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

    Item {
        id: card

        anchors.centerIn: parent
        width: root.cardWidth
        height: root.cardHeight
        opacity: root.active ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.active ? 200 : root.animClose
                easing.type: Easing.OutQuart
            }
        }

        MultiEffect {
            source: cardSurface
            anchors.fill: cardSurface
            blurMax: 16
            shadowEnabled: true
            shadowColor: Theme.shadowColor
            shadowOpacity: 0.38
            shadowBlur: 0.5
            shadowScale: 0.97
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 16
        }

        StyledSurface {
            id: cardSurface
            anchors.fill: parent
            variant: "popup"
            radius: root.cardRadius
            visible: false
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

                StyledSurface {
                    anchors.centerIn: parent
                    width: 34
                    height: 34
                    radius: width / 2
                    variant: closeHover.hovered ? "focus" : "chip"
                    showBorder: false
                }

                LineIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 17
                    color: Theme.iconTintMuted
                }

                HoverHandler {
                    id: closeHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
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
                readonly property bool isActive:
                    windowRow.modelData && windowRow.modelData.active === true

                width: windowsView.width
                height: root.rowHeight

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
                    opacity: !windowRow.isActive && rowHover.hovered ? 1 : 0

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
                                : Theme.text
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
                            opacity: windowRow.isActive ? 0.82 : 1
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
                            color: Theme.surfaceItemColor("primary")
                            font.family: Theme.fontUI
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }
                    }
                }

                HoverHandler {
                    id: rowHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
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
                size: 30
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
