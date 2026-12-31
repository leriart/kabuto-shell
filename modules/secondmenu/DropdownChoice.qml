import QtQuick
import "../../theme"
import "../../components"
import "../icons"

/*
  Desplegable compacto sin controles de Qt; lista flotante estilo FloatingMenu.

  En modo táctil las filas crecen a 44 px, la lista se arrastra verticalmente
  (con inercia simple) y las flechas de página son objetivos de 40 px con
  fondo propio. Al abrirse se activa una capa modal transparente que consume
  el toque fuera del desplegable para cerrarlo; las opciones y la cabecera
  quedan por encima en z y nunca se bloquean. La capa sólo existe con
  open=true, así que cerrada no roba clics al resto del panel.
*/
Item {
    id: root

    property var options: []
    property string value: ""
    property string placeholder: "Sin opciones"
    property bool open: false
    property bool available: true
    property bool compact: false
    // Dirección resuelta por updateAvailableSpace(): true si la lista se
    // abre hacia arriba (fila inferior del tablero o poco hueco abajo).
    property bool opensUpward: false
    property int visibleRows: 6
    property int startIndex: 0
    property var scrollHost: null
    property bool hostFound: false

    readonly property bool touchUi: HandheldMode.enabled
    readonly property int rowHeight: root.touchUi
        ? 44
        : (root.compact ? 24 : 28)
    readonly property int optionCount: root.options ? root.options.length : 0
    // Espacio libre (px) hacia el lado de apertura dentro del contenedor con
    // scroll; 0 significa sin tope conocido.
    property real availableSpace: 0
    property rect catcherRect: Qt.rect(-4000, -4000, 8000, 8000)
    // Filas que caben de verdad en el hueco disponible; 0 = no cabe ni una
    // fila completa (mejor no abrir que mostrar una lista recortada).
    readonly property int fitRows: root.hostFound
        ? Math.max(0, Math.floor((root.availableSpace - 16) / root.rowHeight))
        : root.visibleRows
    readonly property bool fitAvailable: !root.hostFound
        || root.fitRows >= 1
    readonly property int visibleCapacity: Math.max(
        1, Math.min(root.visibleRows, Math.max(1, root.fitRows))
    )
    // Fila resaltada por teclado mientras la lista está abierta (distinta del
    // valor actual hasta que se confirma con Intro/Espacio).
    property int highlightedIndex: -1
    // El anillo de foco sólo se muestra al navegar con teclado; el clic o el
    // toque no dejan el desplegable marcado tras elegir una opción.
    property bool keyboardFocus: false
    readonly property int maxStart: Math.max(
        0, root.optionCount - root.visibleCapacity
    )
    readonly property int shownRows: Math.min(
        root.optionCount, root.visibleCapacity
    )
    readonly property real listHeight: root.hostFound
        ? Math.min(root.shownRows * root.rowHeight + 16, root.availableSpace)
        : root.shownRows * root.rowHeight + 16
    readonly property string currentSwatch: root.swatchFor(root.value)

    // Arrastre vertical de la lista (ratón y táctil).
    property bool dragging: false
    property bool dragMoved: false
    property real dragStartY: 0
    property real dragStartIndex: 0
    property real dragOffset: 0
    property real dragLastY: 0
    property real dragLastTime: 0
    property real dragVelocity: 0
    property real inertiaVelocity: 0

    signal picked(string key)

    implicitHeight: root.compact
        ? (root.touchUi ? 36 : 26)
        : (root.touchUi ? 44 : 30)
    height: implicitHeight
    opacity: root.available ? 1 : 0.55
    z: root.open ? 50 : 0
    activeFocusOnTab: root.available
    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        root.keyboardFocus = true;
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            if (!root.open) {
                root.forceActiveFocus();
                root.open = true;
            } else {
                root.moveHighlight(event.key === Qt.Key_Down ? 1 : -1);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Space
                || event.key === Qt.Key_Return
                || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat) {
                if (!root.open) {
                    root.forceActiveFocus();
                    root.open = true;
                } else if (root.highlightedIndex >= 0) {
                    root.pickIndex(root.highlightedIndex);
                }
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape && root.open) {
            root.open = false;
            event.accepted = true;
        }
    }

    onActiveFocusChanged: {
        if (!root.activeFocus) {
            root.open = false;
            root.keyboardFocus = false;
        }
    }

    Component.onCompleted: {
        if (root.open) {
            root.updateAvailableSpace();
            root.centerOnCurrent();
        }
        optionsColumn.forceLayout();
    }

    Component.onDestruction: {
        root.open = false;
        root.restoreAncestors();
    }

    onOpenChanged: {
        if (root.open) {
            root.updateAvailableSpace();
            if (!root.fitAvailable) {
                root.open = false;
                return;
            }
            root.elevateAncestors();
            root.centerOnCurrent();
            root.highlightedIndex = root.indexOfValue() >= 0
                ? root.indexOfValue() : 0;
            optionsColumn.forceLayout();
        } else {
            root.restoreAncestors();
            root.stopDrag();
            root.highlightedIndex = -1;
        }
    }

    onVisibleChanged: {
        if (!root.visible)
            root.open = false;
    }

    onAvailableChanged: {
        if (!root.available)
            root.open = false;
    }

    onHeightChanged: {
        if (root.open)
            root.updateAvailableSpace();
    }

    Connections {
        target: root.scrollHost
        ignoreUnknownSignals: true
        function onContentYChanged() { if (root.open) root.updateAvailableSpace(); }
        function onHeightChanged() { if (root.open) root.updateAvailableSpace(); }
        function onContentHeightChanged() { if (root.open) root.updateAvailableSpace(); }
    }

    Connections {
        target: root.parent
        ignoreUnknownSignals: true
        function onHeightChanged() { if (root.open) root.updateAvailableSpace(); }
        function onYChanged() { if (root.open) root.updateAvailableSpace(); }
    }

    onOptionsChanged: {
        root.updateAvailableSpace();
        root.startIndex = Math.max(0, Math.min(root.maxStart, root.startIndex));
        if (root.open)
            root.centerOnCurrent();
        optionsColumn.forceLayout();
    }

    function labelFor(key) {
        const options = root.options || [];
        for (let i = 0; i < options.length; i++) {
            if (options[i] && String(options[i].key) === String(key))
                return String(options[i].label || "");
        }
        return root.placeholder;
    }

    function swatchFor(key) {
        const options = root.options || [];
        for (let i = 0; i < options.length; i++) {
            if (options[i] && String(options[i].key) === String(key))
                return String(options[i].swatch || "");
        }
        return "";
    }

    function indexOfValue() {
        const options = root.options || [];
        for (let i = 0; i < options.length; i++) {
            if (options[i] && String(options[i].key) === String(root.value))
                return i;
        }
        return -1;
    }

    function centerOnCurrent() {
        inertiaTimer.stop();
        root.dragOffset = 0;
        root.inertiaVelocity = 0;
        const current = root.indexOfValue();
        if (current < 0) {
            root.startIndex = Math.max(0, Math.min(root.maxStart, root.startIndex));
            return;
        }
        root.startIndex = Math.max(
            0, Math.min(root.maxStart,
                current - Math.floor(root.visibleCapacity / 2))
        );
    }

    function pickIndex(index) {
        const options = root.options || [];
        if (index < 0 || index >= options.length || !options[index])
            return;
        const key = String(options[index].key);
        root.open = false;
        root.picked(key);
    }

    // Eleva los ancestros y anula su clip mientras está abierto para que la
    // lista y el velo reciban el clic por encima de filas hermanas.
    property var elevatedAncestors: []
    function elevateAncestors() {
        if (root.elevatedAncestors.length > 0)
            return;
        const saved = [];
        let node = root.parent;
        let depth = 0;
        while (node && node !== root.scrollHost && depth < 32) {
            const parent = node.parent;
            if (parent) {
                let maxZ = -Infinity;
                const siblings = parent.children || [];
                for (let i = 0; i < siblings.length; ++i) {
                    const s = siblings[i];
                    if (s && s !== node)
                        maxZ = Math.max(maxZ, s.z || 0);
                }
                const raise = (node.z || 0) <= maxZ;
                if (raise || node.clip) {
                    saved.push({ item: node, z: node.z, clip: node.clip, raise: raise });
                    if (raise)
                        node.z = 100000 + depth;
                    if (node.clip)
                        node.clip = false;
                }
            }
            node = parent;
            depth++;
        }
        root.elevatedAncestors = saved;
    }
    function restoreAncestors() {
        const saved = root.elevatedAncestors || [];
        for (let i = saved.length - 1; i >= 0; --i) {
            const e = saved[i];
            if (!e || !e.item)
                continue;
            if (e.raise)
                e.item.z = e.z;
            e.item.clip = e.clip;
        }
        root.elevatedAncestors = [];
    }

    function ensureHighlightVisible() {
        if (root.highlightedIndex < 0)
            return;
        inertiaTimer.stop();
        root.dragOffset = 0;
        let start = root.startIndex;
        if (root.highlightedIndex < start)
            start = root.highlightedIndex;
        else if (root.highlightedIndex >= start + root.visibleCapacity)
            start = root.highlightedIndex - root.visibleCapacity + 1;
        root.startIndex = Math.max(0, Math.min(root.maxStart, start));
    }

    function moveHighlight(delta) {
        if (root.optionCount <= 0)
            return;
        const base = root.highlightedIndex >= 0
            ? root.highlightedIndex : root.indexOfValue();
        const next = Math.max(0, Math.min(root.optionCount - 1,
            base + delta));
        root.highlightedIndex = next;
        root.ensureHighlightVisible();
    }

    function scrollRows(delta) {
        inertiaTimer.stop();
        root.inertiaVelocity = 0;
        root.dragOffset = 0;
        const next = Math.max(0, Math.min(root.maxStart, root.startIndex + delta));
        root.startIndex = next;
    }

    function scrollPage(direction) {
        const step = root.touchUi ? Math.max(1, root.shownRows - 1) : 1;
        root.scrollRows(direction * step);
    }

    function toggleOpen() {
        if (!root.available)
            return;
        if (!root.open) {
            root.updateAvailableSpace();
            if (!root.fitAvailable)
                return;
        }
        root.open = !root.open;
    }

    function scrollByWheel(angleDeltaY) {
        if (angleDeltaY === 0)
            return;
        root.scrollRows(angleDeltaY < 0 ? 1 : -1);
    }

    // Busca el contenedor con scroll que recorta la vista para limitar la
    // altura de la lista y cubrir exactamente su área visible.
    function findScrollHost() {
        let node = root.parent;
        for (let depth = 0; node && depth < 32; ++depth) {
            if (typeof node.contentY === "number"
                    && typeof node.contentHeight === "number"
                    && typeof node.height === "number")
                return node;
            node = node.parent;
        }
        return null;
    }

    // Elige el lado con sitio real: abajo si cabe la lista completa; si no,
    // el lado que quepa o que tenga más hueco. Cerca del borde inferior del
    // contenedor con scroll se abre hacia arriba en vez de cerrarse.
    function chooseUpward(above, below, ideal) {
        if (below >= ideal)
            return false;
        if (above >= ideal)
            return true;
        const minimum = root.rowHeight + 16;
        const belowFits = below >= minimum;
        const aboveFits = above >= minimum;
        if (belowFits !== aboveFits)
            return aboveFits;
        return above > below;
    }

    function updateAvailableSpace() {
        const host = root.findScrollHost();
        root.scrollHost = host;
        if (!host) {
            root.hostFound = false;
            root.availableSpace = 0;
            return;
        }
        root.hostFound = true;
        const origin = host.mapToItem(root, 0, 0);
        root.catcherRect = Qt.rect(origin.x, origin.y,
            host.width, host.height);
        const gap = 6;
        const below = Math.max(0,
            origin.y + host.height - root.height - gap);
        const above = Math.max(0, -origin.y - gap);
        const ideal = Math.min(root.optionCount, root.visibleRows)
            * root.rowHeight + 16;
        root.opensUpward = root.chooseUpward(above, below, ideal);
        root.availableSpace = root.opensUpward ? above : below;
        if (root.open && !root.fitAvailable) {
            root.open = false;
            return;
        }
        root.startIndex = Math.max(0, Math.min(root.maxStart, root.startIndex));
    }

    function beginDrag(sceneY) {
        inertiaTimer.stop();
        root.inertiaVelocity = 0;
        root.dragging = true;
        root.dragMoved = false;
        root.dragStartY = sceneY;
        root.dragLastY = sceneY;
        root.dragLastTime = Date.now();
        root.dragStartIndex = root.startIndex;
        root.dragOffset = 0;
        root.dragVelocity = 0;
    }

    function dragTo(sceneY) {
        if (!root.dragging)
            return;
        const delta = sceneY - root.dragStartY;
        if (!root.dragMoved && Math.abs(delta) > 8)
            root.dragMoved = true;
        if (!root.dragMoved)
            return;
        const now = Date.now();
        const dt = Math.max(1, now - root.dragLastTime);
        root.dragVelocity = (sceneY - root.dragLastY) / dt;
        root.dragLastY = sceneY;
        root.dragLastTime = now;
        const maxScroll = root.maxStart * root.rowHeight;
        const raw = root.dragStartIndex * root.rowHeight - delta;
        const clamped = Math.max(0, Math.min(maxScroll, raw));
        root.startIndex = Math.max(0, Math.min(root.maxStart,
            Math.floor(clamped / root.rowHeight)));
        root.dragOffset = clamped - root.startIndex * root.rowHeight;
    }

    function snapScroll() {
        const maxScroll = root.maxStart * root.rowHeight;
        const current = root.startIndex * root.rowHeight + root.dragOffset;
        const snapped = Math.max(0, Math.min(maxScroll,
            Math.round(current / root.rowHeight) * root.rowHeight));
        root.startIndex = Math.round(snapped / root.rowHeight);
        root.dragOffset = 0;
    }

    function endDrag() {
        if (!root.dragging)
            return;
        root.dragging = false;
        if (!root.dragMoved) {
            root.dragOffset = 0;
            return;
        }
        const scrollVelocity = -root.dragVelocity;
        if (root.maxStart > 0 && Math.abs(scrollVelocity) > 0.12) {
            root.inertiaVelocity = Math.max(-6, Math.min(6,
                scrollVelocity * 16));
            inertiaTimer.restart();
        } else {
            root.snapScroll();
        }
    }

    function cancelDrag() {
        inertiaTimer.stop();
        root.dragging = false;
        root.dragMoved = false;
        root.dragOffset = 0;
        root.inertiaVelocity = 0;
    }

    function stopDrag() {
        inertiaTimer.stop();
        root.dragging = false;
        root.dragMoved = false;
        root.dragOffset = 0;
        root.dragVelocity = 0;
        root.inertiaVelocity = 0;
    }

    function stepInertia() {
        if (Math.abs(root.inertiaVelocity) < 0.2) {
            inertiaTimer.stop();
            root.inertiaVelocity = 0;
            root.snapScroll();
            return;
        }
        const maxScroll = root.maxStart * root.rowHeight;
        const raw = root.startIndex * root.rowHeight + root.dragOffset
            + root.inertiaVelocity;
        const clamped = Math.max(0, Math.min(maxScroll, raw));
        root.startIndex = Math.max(0, Math.min(root.maxStart,
            Math.floor(clamped / root.rowHeight)));
        root.dragOffset = clamped - root.startIndex * root.rowHeight;
        if (clamped === 0 || clamped === maxScroll) {
            root.inertiaVelocity = 0;
            root.snapScroll();
            inertiaTimer.stop();
        } else {
            root.inertiaVelocity *= 0.9;
        }
    }

    Timer {
        id: inertiaTimer
        interval: 16
        repeat: true
        onTriggered: root.stepInertia()
    }

    // Velo modal transparente: sólo activo mientras open=true. Cubre el área
    // visible del panel que contiene el desplegable y consume el toque para
    // cerrar; opciones y cabecera van por encima en z.
    MouseArea {
        id: outsideCatcher

        visible: root.open
        enabled: root.open
        x: root.catcherRect.x
        y: root.catcherRect.y
        width: root.catcherRect.width
        height: root.catcherRect.height
        z: 0
        acceptedButtons: Qt.AllButtons
        preventStealing: true
        onClicked: (mouse) => {
            mouse.accepted = true;
            root.open = false;
        }
    }

    StyledSurface {
        id: button

        anchors.fill: parent
        z: 1
        radius: root.compact ? 8 : 10
        // La guía fija la cabecera sobre internalbg; el estado abierto se
        // marca con el borde m3Primary (no cambiando de superficie en los
        // perfiles con textura propia).
        variant: "internalbg"
        showBorder: true
        borderWidth: 1
        borderColor: root.open ? Theme.m3Primary : Theme.m3OutlineVariant

        Rectangle {
            id: currentSwatch

            visible: root.currentSwatch.length > 0
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
                leftMargin: root.compact ? 8 : 10
            }
            width: root.touchUi ? 18 : 14
            height: width
            radius: root.touchUi ? 5 : 4
            color: root.currentSwatch.length > 0
                ? root.currentSwatch
                : "transparent"
        }

        Text {
            anchors {
                left: currentSwatch.visible ? currentSwatch.right : parent.left
                right: arrow.left
                verticalCenter: parent.verticalCenter
                leftMargin: currentSwatch.visible
                    ? 6
                    : (root.compact ? 8 : 10)
                rightMargin: 6
            }
            text: root.labelFor(root.value)
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 13 : 11
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        LineIcon {
            id: arrow

            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
                rightMargin: root.compact ? 8 : 10
            }
            name: root.open ? "chevron-up" : "chevron-down"
            size: root.compact
                ? (root.touchUi ? 16 : 14)
                : (root.touchUi ? 18 : 15)
            color: root.open ? Theme.m3Primary : Theme.iconTintMuted
        }

        // Anillo de foco de teclado cuando está cerrado (abierto ya usa el
        // borde m3Primary).
        Rectangle {
            anchors.fill: parent
            z: 2
            radius: button.radius
            color: "transparent"
            border.width: root.activeFocus && root.keyboardFocus
                && !root.open ? 1 : 0
            border.color: Theme.m3Primary
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onPressed: root.keyboardFocus = false
            onClicked: {
                root.keyboardFocus = false;
                root.forceActiveFocus();
                root.toggleOpen();
            }
        }
    }

    StyledSurface {
        id: list

        visible: opacity > 0
        enabled: root.open
        opacity: root.open ? 1 : 0
        // Fundido puro, sin escala ni deslizamiento desde el botón.
        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        anchors {
            top: root.opensUpward ? undefined : button.bottom
            bottom: root.opensUpward ? button.top : undefined
            left: parent.left
            right: parent.right
            topMargin: root.opensUpward ? 0 : 6
            bottomMargin: root.opensUpward ? 6 : 0
        }
        height: root.listHeight
        radius: Theme.radius + 4
        variant: "popup"
        showBorder: true
        borderWidth: 1
        borderColor: Theme.m3Outline
        clip: true
        z: 80
        // Sin Accessible.role: este build no expone el enum (antes Accessible.Menu -> warning).
        Accessible.name: root.labelFor(root.value)

        MouseArea {
            id: listSurface

            anchors.fill: parent
            preventStealing: true
            onPressed: (mouse) => root.beginDrag(
                listSurface.mapToItem(root, mouse.x, mouse.y).y)
            onPositionChanged: (mouse) => {
                if (root.dragging)
                    root.dragTo(
                        listSurface.mapToItem(root, mouse.x, mouse.y).y);
            }
            onReleased: root.endDrag()
            onCanceled: root.cancelDrag()
            onWheel: (wheel) => root.scrollByWheel(wheel.angleDelta.y)
        }

        Column {
            id: optionsColumn

            anchors {
                left: parent.left
                right: parent.right
                leftMargin: 8
                rightMargin: 8
            }
            y: 8 - root.startIndex * root.rowHeight - root.dragOffset
            spacing: 0

            Repeater {
                model: root.options

                delegate: Item {
                    id: optionRow

                    required property var modelData
                    required property int index

                    readonly property bool current:
                        String(modelData.key) === String(root.value)
                    readonly property bool highlighted:
                        (root && root.highlightedIndex === optionRow.index) || false
                    readonly property string swatchColor:
                        String(modelData.swatch || "")

                    width: parent.width
                    height: root.rowHeight

                    StyledSurface {
                        anchors.fill: parent
                        radius: root.compact ? 7 : 9
                        variant: optionRow.current ? "primary" : "focus"
                        showBorder: false
                        visible: optionRow.current || optionRow.highlighted
                            || optionMouse.containsMouse
                    }

                    Rectangle {
                        id: optionSwatch

                        visible: optionRow.swatchColor.length > 0
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                            leftMargin: 8
                        }
                        width: root.touchUi ? 16 : 12
                        height: width
                        radius: root.touchUi ? 4 : 3
                        color: optionRow.swatchColor.length > 0
                            ? optionRow.swatchColor
                            : "transparent"
                    }

                    Text {
                        anchors {
                            left: optionSwatch.visible
                                ? optionSwatch.right
                                : parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: optionSwatch.visible ? 6 : 8
                            rightMargin: root.maxStart > 0
                                ? (root.touchUi ? 48 : 22)
                                : 8
                        }
                        text: optionRow.modelData.label
                        color: optionRow.current
                            ? Theme.surfaceItemColor("primary")
                            : Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchUi
                            ? 13
                            : (root.compact ? 10 : 11)
                        font.weight: optionRow.current ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: optionMouse

                        anchors.fill: parent
                        hoverEnabled: !HandheldMode.enabled
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (mouse) => root.beginDrag(
                            optionMouse.mapToItem(root, mouse.x, mouse.y).y)
                        onPositionChanged: (mouse) => {
                            if (root.dragging)
                                root.dragTo(optionMouse.mapToItem(
                                    root, mouse.x, mouse.y).y);
                        }
                        onReleased: root.endDrag()
                        onCanceled: root.cancelDrag()
                        onClicked: {
                            if (root.dragMoved)
                                return;
                            root.keyboardFocus = false;
                            root.focus = false;
                            root.open = false;
                            root.picked(String(optionRow.modelData.key));
                        }
                        onWheel: (wheel) => root.scrollByWheel(wheel.angleDelta.y)
                    }
                }
            }
        }

        StyledSurface {
            id: topHint

            visible: root.startIndex > 0
            anchors {
                right: parent.right
                top: parent.top
                rightMargin: root.touchUi ? 4 : 6
                topMargin: 4
            }
            width: root.touchUi ? 40 : 22
            height: root.touchUi ? 40 : 18
            radius: root.touchUi ? 12 : 6
            variant: "chip"
            showBorder: false
            z: 2

            LineIcon {
                anchors.centerIn: parent
                name: "chevron-up"
                size: root.touchUi ? 18 : 15
                color: Theme.m3Primary
            }

            MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.scrollPage(-1)
                onWheel: (wheel) => root.scrollByWheel(wheel.angleDelta.y)
            }
        }

        StyledSurface {
            id: bottomHint

            visible: root.startIndex < root.maxStart
            anchors {
                right: parent.right
                bottom: parent.bottom
                rightMargin: root.touchUi ? 4 : 6
                bottomMargin: 4
            }
            width: root.touchUi ? 40 : 22
            height: root.touchUi ? 40 : 18
            radius: root.touchUi ? 12 : 6
            variant: "chip"
            showBorder: false
            z: 2

            LineIcon {
                anchors.centerIn: parent
                name: "chevron-down"
                size: root.touchUi ? 18 : 15
                color: Theme.m3Primary
            }

            MouseArea {
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.scrollPage(1)
                onWheel: (wheel) => root.scrollByWheel(wheel.angleDelta.y)
            }
        }
    }
}
