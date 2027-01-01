import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Menú contextual de las apps del dock. Reutiliza el lenguaje visual del
// menú de bandeja: burbuja M3, sombra suave y filas de 40 px (48 en modo
// touch). Sin cola: la burbuja se abre hacia el lado interior del icono sea
// cual sea el borde donde viva el dock.
PopupWindow {
    id: root

    property Item anchorItem: null
    property var app: null
    // DesktopEntry resuelto por Dock.qml; de aquí salen las DesktopAction.
    property var entry: null
    property bool pinned: false
    property bool running: false
    property bool canMovePrev: false
    property bool canMoveNext: false
    property bool opened: false
    // Mantiene la ventana mapeada mientras la burbuja se desvanece al cerrar.
    property bool closing: false
    property var menuState: null
    // Borde de la pantalla donde está el dock: "bottom", "top", "left" o
    // "right". Decide hacia dónde crece la burbuja.
    property string placement: "bottom"

    // En pantallas muy estrechas la burbuja no debe pasar del ancho útil:
    // se acorta al hueco disponible y las etiquetas se truncan con elide.
    property int menuWidth: Math.max(180,
        Math.min(252, (screen ? screen.width : 1920) - 32))
    // Fila cómoda para el dedo en modo touch; densa en escritorio.
    readonly property int rowHeight: HandheldMode.enabled ? 48 : 40
    // Selección de teclado (flechas/Tab) y foco inicial de la lista.
    property int selectedIndex: 0
    property bool keyboardNavigation: false
    readonly property int entryCount: root.entries ? root.entries.length : 0

    // Aire transparente alrededor de la burbuja: la sombra del MultiEffect
    // necesita ese margen para no quedar recortada. Es simétrico, de modo
    // que la burbuja se ve a la misma distancia del cristal en los cuatro
    // bordes.
    readonly property int bleed: 14
    // Separación visible entre el cristal del dock y la burbuja.
    readonly property int gap: 6
    // Punto de anclaje: se mete dentro del icono lo que sobra después de
    // descontar `bleed`, y así la burbuja queda a `gap` del cristal en vez
    // de a `bleed + gap`.
    readonly property int anchorInset: Math.max(0, bleed - gap)

    readonly property bool atTop: placement === "top"
    readonly property bool atLeft: placement === "left"
    readonly property bool atRight: placement === "right"
    readonly property bool side: atLeft || atRight

    readonly property int maxMenuHeight: Math.min(360, (screen ? screen.height : 1080) - 160)

    readonly property var entries: {
        const items = [];
        if (!root.app)
            return items;

        items.push(root.pinned
            ? { key: "unpin", text: "Desanclar del dock", icon: "non-starred" }
            : { key: "pin", text: "Anclar al dock", icon: "starred" });

        if (root.pinned && root.canMovePrev) {
            items.push({
                key: "move-prev",
                text: root.side ? "Mover arriba" : "Mover a la izquierda",
                icon: root.side ? "go-up" : "go-previous"
            });
        }
        if (root.pinned && root.canMoveNext) {
            items.push({
                key: "move-next",
                text: root.side ? "Mover abajo" : "Mover a la derecha",
                icon: root.side ? "go-down" : "go-next"
            });
        }

        // Acciones estándar del .desktop: New Window, New Private Window,
        // Open Profile Manager, etc. Se muestran para cualquier app que las
        // declare; no hay casos hardcodeados por aplicación.
        const actions = root.entry && root.entry.actions
            ? root.entry.actions
            : [];
        let hasNewWindowAction = false;
        for (let i = 0; i < actions.length; ++i) {
            const action = actions[i];
            if (!action || !action.name
                    || !action.command || action.command.length === 0)
                continue;
            if (action.id === "new-window")
                hasNewWindowAction = true;
            items.push({
                key: "action:" + (action.id || i),
                text: action.name,
                icon: action.icon || "application-x-executable",
                action: action
            });
        }

        // Respaldo para apps sin acción "new-window" declarada.
        if (!hasNewWindowAction
                && root.app.newCommand && root.app.newCommand.length > 0)
            items.push({ key: "new", text: "Abrir nueva ventana", icon: "window-new" });

        if (root.running)
            items.push({ key: "close", text: "Cerrar app", icon: "window-close" });

        return items;
    }

    signal pinRequested()
    signal unpinRequested()
    signal movePrevRequested()
    signal moveNextRequested()
    signal newWindowRequested()
    signal closeRequested()

    function moveSelection(delta) {
        if (root.entryCount <= 0)
            return;
        const current = Math.max(0,
            Math.min(root.selectedIndex, root.entryCount - 1));
        root.selectedIndex = (current + delta + root.entryCount)
            % root.entryCount;
        root.keyboardNavigation = true;
        root.ensureSelectedVisible();
    }

    // Mantiene la fila seleccionada por teclado dentro del Flickable cuando
    // el menú tiene más acciones de las que caben en maxMenuHeight.
    function ensureSelectedVisible() {
        if (root.selectedIndex < 0 || root.selectedIndex >= root.entryCount
                || flick.height <= 0)
            return;
        const padding = 6;
        const top = padding + root.selectedIndex * root.rowHeight;
        const bottom = top + root.rowHeight;
        const viewTop = flick.contentY;
        const viewBottom = viewTop + flick.height;
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        if (top < viewTop + padding) {
            flick.contentY = Math.max(0, Math.min(maxY, top - padding));
        } else if (bottom > viewBottom - padding) {
            flick.contentY = Math.max(0, Math.min(maxY,
                bottom + padding - flick.height));
        }
    }

    function activateSelection() {
        const entry = root.entries[root.selectedIndex];
        if (entry)
            root.activate(entry);
    }

    function open() {
        if (opened || !anchorItem)
            return;
        if (menuState && typeof menuState.activate === "function")
            menuState.activate(root);
        closing = false;
        closeTimer.stop();
        selectedIndex = 0;
        keyboardNavigation = false;
        if (flick)
            flick.contentY = 0;
        opened = true;
        Qt.callLater(function() {
            if (root.opened)
                content.forceActiveFocus();
        });
    }

    function close() {
        if (!opened)
            return;
        // `closing` va antes: la ventana sigue mapeada durante el fundido.
        closing = true;
        opened = false;
        keyboardNavigation = false;
        if (menuState && typeof menuState.deactivate === "function")
            menuState.deactivate(root);
    }

    Component.onDestruction: {
        if (root.opened) {
            root.opened = false;
            if (root.menuState && typeof root.menuState.deactivate === "function")
                root.menuState.deactivate(root);
        }
    }

    // Lanza una acción del .desktop fuera del cgroup del servicio: si va
    // dentro, systemd la mata al reiniciar la shell. Se limpian los códigos
    // de campo que Quickshell marca con "@@" igual que en Dock.qml.
    function launchAction(action) {
        const result = [];
        const command = action && action.command ? action.command : [];
        for (let i = 0; i < command.length; ++i) {
            const arg = String(command[i]);
            if (arg.indexOf("@@") !== 0)
                result.push(arg);
        }
        if (result.length === 0)
            return;
        Quickshell.execDetached(
            ["systemd-run", "--user", "--scope", "--collect"].concat(result));
    }

    function activate(entry) {
        if (!entry)
            return;
        if (entry.key === "pin")
            root.pinRequested();
        else if (entry.key === "unpin")
            root.unpinRequested();
        else if (entry.key === "move-prev")
            root.movePrevRequested();
        else if (entry.key === "move-next")
            root.moveNextRequested();
        else if (entry.key === "new")
            root.newWindowRequested();
        else if (entry.key === "close")
            root.closeRequested();
        else if (entry.action)
            root.launchAction(entry.action);
        close();
    }

    visible: opened || closing
    color: "transparent"
    // Con el menú abierto el popup toma el foco de teclado (flechas, Tab,
    // Intro/Espacio y Escape) y el grab de xdg_popup cierra al pulsar fuera
    // (onClosed). No hay PanelWindow capturador encima que bloquee las filas.
    grabFocus: root.opened

    // La burbuja se pega al cristal por el lado interior del icono:
    //   bottom -> crece hacia arriba (ancla en el borde superior del icono)
    //   top    -> crece hacia abajo  (ancla en el borde inferior)
    //   left   -> crece hacia la derecha (ancla en el borde derecho)
    //   right  -> crece hacia la izquierda (ancla en el borde izquierdo)
    // En los laterales la primera fila queda alineada con la parte alta
    // del icono, como en un menú de contexto normal.
    anchor.item: root.anchorItem
    anchor.edges: root.atTop
        ? Edges.Top
        : root.side
            ? (root.atLeft ? (Edges.Left | Edges.Top) : (Edges.Right | Edges.Top))
            : Edges.Bottom
    anchor.gravity: root.atTop
        ? Edges.Bottom
        : root.side
            ? (root.atLeft ? (Edges.Right | Edges.Bottom) : (Edges.Left | Edges.Bottom))
            : Edges.Top
    anchor.adjustment: root.side
        ? PopupAdjustment.SlideY
        : PopupAdjustment.SlideX

    anchor.rect.x: ShellLayout.popupShiftX(root.anchorItem) + (!root.anchorItem
        ? 0
        : root.side
            ? (root.atLeft
                ? root.anchorItem.width - root.anchorInset
                : root.anchorInset)
            : root.anchorItem.width / 2)
    anchor.rect.y: ShellLayout.popupShiftY(root.anchorItem) + (!root.anchorItem
        ? 0
        : root.side
            ? -root.anchorInset
            : (root.atTop
                ? root.anchorItem.height - root.anchorInset
                : root.anchorInset))
    anchor.rect.width: 1
    anchor.rect.height: 1

    implicitWidth: menuWidth + bleed * 2
    implicitHeight: body.height + bleed * 2

    // Sólo la burbuja captura clics, no el margen transparente.
    mask: Region { item: body }

    onOpenedChanged: {
        if (root.opened) {
            root.closing = false;
            closeTimer.stop();
        } else {
            root.closing = true;
            closeTimer.restart();
        }
    }

    Timer {
        id: closeTimer
        interval: Theme.dur + 20
        onTriggered: root.closing = false
    }

    onClosed: {
        close();
        closeTimer.stop();
        root.closing = false;
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.close()
    }

    FocusScope {
        id: content
        anchors.fill: parent
        focus: true
        activeFocusOnTab: true

        opacity: root.opened ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        Keys.onUpPressed: function(event) {
            if (!root.opened)
                return;
            root.moveSelection(-1);
            event.accepted = true;
        }
        Keys.onDownPressed: function(event) {
            if (!root.opened)
                return;
            root.moveSelection(1);
            event.accepted = true;
        }
        Keys.onLeftPressed: function(event) {
            if (!root.opened)
                return;
            root.moveSelection(-1);
            event.accepted = true;
        }
        Keys.onRightPressed: function(event) {
            if (!root.opened)
                return;
            root.moveSelection(1);
            event.accepted = true;
        }
        Keys.onTabPressed: function(event) {
            if (!root.opened)
                return;
            root.moveSelection((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
        }
        Keys.onBacktabPressed: function(event) {
            if (!root.opened)
                return;
            root.moveSelection(-1);
            event.accepted = true;
        }
        Keys.onReturnPressed: {
            if (root.opened)
                root.activateSelection();
        }
        Keys.onEnterPressed: {
            if (root.opened)
                root.activateSelection();
        }
        Keys.onSpacePressed: {
            if (root.opened)
                root.activateSelection();
        }
        Keys.onEscapePressed: function(event) {
            if (!root.opened)
                return;
            root.close();
            event.accepted = true;
        }

        Item {
            id: body
            x: root.bleed
            y: root.bleed
            width: root.menuWidth
            height: Math.max(root.rowHeight,
                Math.min(menuColumn.implicitHeight + 12, root.maxMenuHeight))

            // La superficie se dibuja siempre visible y la sombra se aplica
            // como capa de la propia superficie: un MultiEffect alimentado por
            // un item oculto puede quedarse sin textura (Canvas no pintado) y
            // la tarjeta desaparecer.
            StyledSurface {
                id: bubble
                anchors.fill: parent
                variant: "popup"
                radius: Theme.radius
                showBorder: true
                layer.enabled: true
                layer.effect: MultiEffect {
                    id: cardFx
                    blurMax: 24
                    shadowEnabled: true
                    shadowColor: Theme.shadowColor
                    shadowOpacity: 0.20
                    shadowBlur: 0.32
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 3
                }
            }

            Flickable {
                id: flick
                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentHeight: menuColumn.implicitHeight + 12
                interactive: contentHeight > height

                Column {
                    id: menuColumn
                    x: 0
                    y: 6
                    width: flick.width

                    Repeater {
                        model: root.entries

                        delegate: Item {
                            id: entry
                            required property var modelData
                            required property int index
                            readonly property bool keyboardSelected:
                                root.keyboardNavigation
                                && root.selectedIndex === entry.index
                            width: menuColumn.width
                            height: root.rowHeight

                            StyledSurface {
                                id: hoverPill
                                anchors.fill: parent
                                anchors.margins: 4
                                variant: "focus"
                                radius: 8
                                showBorder: false
                                opacity: hover.hovered || entryMouse.pressed
                                    || entry.keyboardSelected ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors {
                                    leftMargin: 14
                                    rightMargin: 12
                                }
                                spacing: 10

                                IconImage {
                                    implicitSize: 16
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    source: IconResolver.source(entry.modelData.icon,
                                        "application-x-executable")
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: entry.modelData.text
                                    color: hover.hovered || entryMouse.pressed
                                        || entry.keyboardSelected
                                        ? hoverPill.itemColor
                                        : Theme.m3OnSurface
                                    font.family: Theme.fontUI
                                    font.pixelSize: Theme.fontPx
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }

                            // Indicador de foco de teclado sobre la fila actual.
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                z: 5
                                radius: 8
                                color: "transparent"
                                visible: entry.keyboardSelected
                                border.width: 1
                                border.color: Theme.m3Primary
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: hover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: {
                                    if (hovered && root.opened) {
                                        root.selectedIndex = entry.index;
                                        root.keyboardNavigation = false;
                                    }
                                }
                            }

                            MouseArea {
                                id: entryMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onPressed: {
                                    root.selectedIndex = entry.index;
                                    root.keyboardNavigation = false;
                                }
                                onClicked: root.activate(entry.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
