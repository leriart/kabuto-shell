import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../../theme/TouchGestures.js" as TouchGestures

/*
  Notch lateral del modo touch/handheld.

  Sustituye a los botones de la barra de título de KDE (que el script KWin
  kabuto-handheld oculta con noBorder) por una columna de botones táctiles
  pegada al borde izquierdo o derecho del monitor:
  - un botón para abrir la vista general de KDE (escritorios y programas,
    como Super+Tab);
  - minimizar, maximizar/restaurar, fijar en todos los escritorios y cerrar
    la ventana activa.

  Se comporta como un panel lateral de móvil: en reposo sólo asoma un asa
  fina en el borde sobre la pantalla donde hay ventana activa; deslizando
  hacia dentro (o tocando el asa) se despliega, y se recoge deslizando hacia
  el borde, con su botón dedicado de ocultar o al cabo de unos segundos sin
  uso. La
  superficie ocupa sólo la pantalla de la ventana activa: nunca aparece en
  monitores vacíos ni cuando hay un menú abierto. Como overlay queda por
  encima también de las ventanas a pantalla completa.

  Es una superficie overlay por pantalla con namespace «utility», sin foco ni
  teclado; la máscara cubre el asa cuando está recogido y sólo el notch cuando
  está desplegado. El aspecto (labio, contenida, píldora, pestaña o isla) se
  elige en Apariencia → Forma y el tamaño sigue a Theme.barHeight,
  Theme.dockHeight y la escala del dock.
*/
PanelWindow {
    id: root

    required property var modelData
    property string side: "right"
    property bool hasWindow: false
    // Nombre de salida de la ventana activa (kabuto-wm windows). Si está
    // vacío se resuelve con la lista de ventanas como respaldo.
    property string activeOutput: ""
    property var windows: []
    property bool maximized: false
    property bool fullScreen: false
    // La ventana activa está fijada en todos los escritorios virtuales.
    property bool pinned: false
    property bool suppressed: false
    // Panel desplegado. En reposo el notch queda recogido en el asa.
    property bool revealed: false
    // Se incrementa al mapear/desplegar para repintar las superficies del
    // perfil aunque el estilo haya cambiado con el notch oculto (menús).
    property int surfaceRevision: 0

    signal overviewRequested()
    signal controlRequested(string action)

    // Nombre normalizado (trim + minúsculas) como el resto de la shell.
    readonly property string screenName:
        root.screen ? ShellLayout.normalizeScreenName(root.screen.name || "") : ""
    // Sólo la pantalla donde vive la ventana activa (y visible) muestra el
    // notch; en monitores vacíos o con el escritorio enfocado no aparece.
    readonly property bool onActiveScreen: {
        if (!root.hasWindow)
            return false;
        const screens = ShellLayout.screens || [];
        const singleScreen = screens.length <= 1;
        const output = normalizeOutput(root.activeOutput);
        if (output.length > 0 && root.screenName.length > 0)
            return output === root.screenName;
        // Salida activa conocida pero pantalla sin nombre: sólo con una única
        // pantalla se puede resolver sin adivinar.
        if (output.length > 0 && singleScreen)
            return true;

        const list = root.windows || [];
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!row || row.active !== true)
                continue;
            if (rowMatchesScreen(row, root.screenName, root.screen, screens))
                return true;
        }
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!row || row.visible === false || row.minimized === true)
                continue;
            if (rowMatchesScreen(row, root.screenName, root.screen, screens))
                return true;
        }
        // Respaldo para puentes antiguos sin output: si la lista está vacía
        // se conserva el aviso global sólo con una pantalla, nunca en todas.
        return list.length === 0 && singleScreen;
    }
    function normalizeOutput(value) {
        return ShellLayout.normalizeScreenName(value);
    }

    // ¿La geometría local de la ventana encaja en esta pantalla? Con varias
    // pantallas sólo se acepta si encaja exactamente en una (nunca en todas).
    function geometryFits(row, screen) {
        if (!row || !screen)
            return false;
        const width = Number(row.width) || 0;
        const height = Number(row.height) || 0;
        const screenWidth = Number(screen.width) || 0;
        const screenHeight = Number(screen.height) || 0;
        if (width <= 0 || height <= 0
                || screenWidth <= 0 || screenHeight <= 0)
            return false;
        const x = Number(row.x) || 0;
        const y = Number(row.y) || 0;
        return x >= 0 && y >= 0
            && x + width <= screenWidth + 1
            && y + height <= screenHeight + 1;
    }

    function rowGeometryMatches(row, screen, screens) {
        if (!geometryFits(row, screen))
            return false;
        const list = screens && typeof screens.length === "number"
            ? screens : [];
        if (list.length <= 1)
            return true;
        let matches = 0;
        for (let i = 0; i < list.length; ++i) {
            if (geometryFits(row, list[i]))
                matches++;
        }
        return matches === 1;
    }

    function rowMatchesScreen(row, screenName, screen, screens) {
        if (!row)
            return false;
        const target = normalizeOutput(screenName);
        const rowOutput = normalizeOutput(row.output);
        if (rowOutput.length > 0)
            return target.length > 0 && rowOutput === target;
        const list = screens && typeof screens.length === "number"
            ? screens : [];
        if (list.length <= 1)
            return true;
        return rowGeometryMatches(row, screen, list);
    }

    readonly property bool rightSide: root.side !== "left"
    readonly property int innerMargin: Math.max(8,
        Math.round(Theme.barHeight * 0.2))
    // Aire para que la sombra del perfil no se recorte en el lado interior.
    readonly property int shadowRoom: Theme.shadowPad
    // Tamaño derivado de la barra, el dock y la escala del dock.
    readonly property var metrics: HandheldMode.notchMetrics(
        Theme.barHeight, Theme.dockHeight, HandheldMode.dockScale)
    readonly property int buttonSize: root.metrics.buttonSize
    readonly property int notchWidth: root.metrics.width
    readonly property int iconSize: root.metrics.iconSize
    readonly property int gap: root.metrics.gap
    // El asa táctil del notch iguala al menos la franja de barra/dock
    // (Theme.touchHotEdge = 32) para que el gesto no falle a 18-31 px.
    readonly property int hotEdge: Math.max(root.metrics.hotEdge,
        Theme.touchHotEdge)
    readonly property int handleLength: root.metrics.handleLength
    readonly property int handleThickness: Math.max(4,
        Math.round(Theme.barHeight * 0.14))
    readonly property int handleHitHeight: Math.max(root.handleLength + 32, 104)
    // Forma elegida en Apariencia → Forma (del estilo = forma de la barra).
    readonly property string notchShape: Theme.notchShape
    // Separación del filo para las formas flotantes; el labio y la pestaña
    // nacen directamente del borde (lift 0). La isla se separa más que la
    // píldora y la contenida.
    readonly property int lift: {
        if (root.notchShape === "island")
            return Math.max(12, Math.min(16,
                (Number(Theme.dockStyle.margin) || 4) + 8));
        if (root.notchShape === "pill")
            return Math.max(4, Math.min(8,
                Number(Theme.dockStyle.margin) || 4) + 2);
        if (root.notchShape === "contained")
            return Math.max(4, Math.min(10,
                Number(Theme.dockStyle.margin) || 4));
        return 0;
    }
    readonly property int surfaceRadius: {
        if (Theme.roundness === 0 || Theme.cutCorners)
            return 0;
        if (root.notchShape === "pill")
            return Math.round(root.notchWidth / 2);
        if (root.notchShape === "island")
            return Math.min(Math.round(root.notchWidth / 2),
                Theme.radiusLarge + 4);
        if (root.notchShape === "lip")
            return Theme.radius;
        if (root.notchShape === "tab")
            return Theme.radius;
        return Theme.radiusLarge;
    }
    // Cuña cóncava del labio (mismo cálculo que StyledSurface.lipPath):
    // el aire vertical evita que el borde recorte los botones extremos.
    readonly property int lipInset: Math.min(Math.floor(root.notchWidth / 2),
        root.surfaceRadius + 2)
    readonly property bool active: HandheldMode.enabled && HandheldMode.loaded
    // En pantalla completa el notch no se mapea: sin asa ni botones sobre el
    // juego/vídeo. Al salir de fullscreen vuelve a aparecer en reposo.
    readonly property bool available: root.active && root.onActiveScreen
        && !root.suppressed && !root.fullScreen
    readonly property bool shown: root.available && root.revealed
    // Aire vertical: la píldora, la isla y el labio necesitan que sus curvas
    // no recorten los botones de los extremos; el resto usa 8 px.
    readonly property int verticalPadding: {
        if (root.notchShape === "pill")
            return Math.max(16, Math.ceil(root.notchWidth * 0.30));
        if (root.notchShape === "island")
            return Math.max(18, Math.ceil(root.notchWidth * 0.38));
        if (root.notchShape === "lip" && !Theme.cutCorners)
            return root.lipInset + 6;
        return Theme.cutCorners ? Math.max(8, Theme.chamfer) : 8;
    }
    readonly property int contentHeight:
        notchColumn.implicitHeight + root.verticalPadding * 2
    readonly property int windowWidth:
        root.notchWidth + root.lift + root.innerMargin + root.shadowRoom
    readonly property int surfaceX: root.rightSide
        ? root.windowWidth - root.lift - root.notchWidth
        : root.lift

    function reveal() {
        if (!root.available || root.revealed)
            return;
        root.revealed = true;
        autoHide.restart();
    }

    function hide() {
        if (!root.revealed)
            return;
        root.revealed = false;
        autoHide.stop();
    }

    function noteInteraction() {
        if (root.revealed && !notchHover.hovered)
            autoHide.restart();
    }

    onAvailableChanged: {
        if (root.available) {
            root.surfaceRevision++;
        } else {
            root.revealed = false;
            autoHide.stop();
        }
    }
    onRevealedChanged: {
        if (root.revealed) {
            root.surfaceRevision++;
            autoHide.restart();
        } else {
            autoHide.stop();
        }
    }
    onSideChanged: {
        if (root.revealed)
            root.hide();
    }

    // Sólo la pantalla con ventana activa mapea la superficie: el asa y el
    // notch nunca interceptan clics en monitores sin ventana.
    visible: root.available
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: !root.rightSide
        right: root.rightSide
    }
    implicitWidth: root.windowWidth
    implicitHeight: root.screen ? root.screen.height : 1080
    // Ignora la zona exclusiva de barra/dock y conserva el signo con
    // QT_SCALE_FACTOR, como el resto de overlays.
    exclusiveZone: -2
    focusable: false
    // Overlay para quedar por encima de las ventanas a pantalla completa
    // (KWin las sube a ActiveLayer); la máscara Region deja interactiva sólo
    // el asa o el notch y no bloquea el resto de la pantalla.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Scope reconocido por KWin: fuera del WindowHeap y sin deslizamiento.
    WlrLayershell.namespace: "utility"
    mask: Region { item: hitArea }

    HoverHandler {
        enabled: !HandheldMode.enabled
        id: notchHover
        onHoveredChanged: {
            if (hovered) {
                autoHide.stop();
            } else if (root.revealed) {
                autoHide.restart();
            }
        }
    }

    // Tras unos segundos sin usarlo se recoge solo, como un panel lateral de
    // móvil; el hover o una pulsación en curso lo mantienen abierto.
    Timer {
        id: autoHide
        interval: Theme.touchRevealHold
        repeat: false
        onTriggered: {
            if (root.revealed && !notchHover.hovered
                    && !bodyDrag.pressed && !handleMouse.pressed)
                root.hide();
        }
    }

    component NotchButton: Item {
        id: button

        property string icon: ""
        property string label: ""
        property bool danger: false
        property bool toggled: false
        property bool available: true

        readonly property bool pressed: buttonMouse.pressed && button.available

        signal activated()

        width: root.buttonSize
        height: root.buttonSize
        opacity: button.available ? 1 : 0.35
        scale: button.pressed ? 0.94 : 1
        Accessible.role: Accessible.Button
        Accessible.name: button.label

        Behavior on scale {
            NumberAnimation {
                duration: Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        // Fondo base y capa de hover/pulsado en dos superficies opacas:
        // nunca se interpola un color hacia "transparent". El estado fijado
        // se pinta con una tercera capa primary propia del perfil.
        StyledSurface {
            anchors.fill: parent
            radius: width / 2
            variant: "chip"
            showBorder: false
            repaintToken: root.surfaceRevision
        }

        StyledSurface {
            anchors.fill: parent
            radius: width / 2
            variant: "primary"
            showBorder: false
            opacity: button.toggled ? 1 : 0
            repaintToken: root.surfaceRevision

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
            }
        }

        StyledSurface {
            anchors.fill: parent
            radius: width / 2
            variant: "focus"
            showBorder: false
            opacity: buttonHover.hovered || button.pressed ? 1 : 0
            repaintToken: root.surfaceRevision

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
            }
        }

        LineIcon {
            anchors.centerIn: parent
            name: button.icon
            size: root.iconSize
            color: button.danger
                ? Theme.m3Error
                : button.toggled
                    ? (buttonHover.hovered || button.pressed
                        ? Theme.surfaceItemColor("focus")
                        : Theme.surfaceItemColor("primary"))
                    : (buttonHover.hovered || button.pressed
                        ? Theme.iconTintHover : Theme.iconTint)
        }

        HoverHandler {
            id: buttonHover
            enabled: (button.available) && !HandheldMode.enabled
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            enabled: button.available
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: button.activated()
        }
    }

    // Única región interactiva de la máscara: el asa cuando está recogido y
    // la superficie del notch (con puente al filo si flota) cuando se abre.
    // Como en la barra y el dock, el MouseArea de revelación es hijo directo
    // del hitArea de la máscara (anchors.fill: parent), sin capas Item
    // intermedias: así el runtime entrega el gesto al área del asa tal
    // cual entrega el del filo a la barra y al dock.
    Item {
        id: hitArea
        readonly property bool open: root.shown

        x: !hitArea.open
            ? (root.rightSide ? root.windowWidth - root.hotEdge : 0)
            : (root.rightSide ? root.surfaceX : 0)
        y: hitArea.open
            ? Math.round((root.implicitHeight - root.contentHeight) / 2)
            : Math.round((root.implicitHeight - root.handleHitHeight) / 2)
        width: hitArea.open ? (root.notchWidth + root.lift) : root.hotEdge
        height: hitArea.open ? root.contentHeight : root.handleHitHeight

        // Tocar el asa despliega; deslizar hacia dentro desde el borde lo
        // despliega como en un móvil. Siempre despliega: el asa sólo existe
        // recogido y reveal() es idempotente, así la doble entrega ratón +
        // TouchScreen del mismo dedo no se cancela.
        MouseArea {
            id: handleMouse
            property real pressX: 0
            property real pressY: 0
            property real pressTime: 0
            property bool gestureHandled: false
            anchors.fill: parent
            // Sin un MouseArea hermano fuera de la máscara (la barra y el
            // dock mantuvieron siempre el MouseArea de la máscara como vía
            // principal): el gesto corto es un toque que despliega; el
            // deslizamiento también.
            enabled: !hitArea.open
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor

            onPressed: function(mouse) {
                handleMouse.pressX = mouse.x;
                handleMouse.pressY = mouse.y;
                handleMouse.pressTime = Date.now();
                handleMouse.gestureHandled = false;
                autoHide.stop();
            }
            onPositionChanged: function(mouse) {
                if (!handleMouse.pressed || handleMouse.gestureHandled
                        || !root.available || root.revealed)
                    return;
                const dx = mouse.x - handleMouse.pressX;
                const inward = root.rightSide ? -dx : dx;
                if (inward >= 14) {
                    handleMouse.gestureHandled = true;
                    root.reveal();
                }
            }
            onReleased: function(mouse) {
                if (!root.available)
                    return;
                if (handleMouse.gestureHandled) {
                    handleMouse.gestureHandled = false;
                    root.noteInteraction();
                    return;
                }
                const dx = mouse.x - handleMouse.pressX;
                const dy = mouse.y - handleMouse.pressY;
                const dir = TouchGestures.direction(handleMouse.pressX,
                    handleMouse.pressY, mouse.x, mouse.y,
                    Theme.touchSwipeThreshold);
                if (dir === (root.rightSide ? "left" : "right")) {
                    root.reveal();
                    return;
                }
                if (Math.abs(dx) < 12 && Math.abs(dy) < 12)
                    root.reveal();
            }
            onCanceled: handleMouse.gestureHandled = false
        }

        // El dedo real llega como TouchScreen; según la superficie, Qt
        // puede no sintetizar un evento de ratón utilizable para el
        // MouseArea de arriba. Este handler pasivo (no roba el clic)
        // replica el gesto con la posición del punto: tocar o deslizar
        // hacia dentro despliega. Siempre despliega (el asa sólo existe
        // recogido): reveal() es idempotente, así la doble entrega
        // ratón+TouchScreen no se cancela. La posición de soltura se
        // recuerda en onPointChanged: al desactivarse el handler, point
        // ya puede venir sin posición válida.
        PointHandler {
            id: handlePoint
            acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Pen
            property real tPressX: 0
            property real tPressY: 0
            property real tLastX: 0
            property real tLastY: 0
            property bool tHandled: false
            onActiveChanged: {
                if (active) {
                    tPressX = point.position.x;
                    tPressY = point.position.y;
                    tLastX = point.position.x;
                    tLastY = point.position.y;
                    tHandled = false;
                    autoHide.stop();
                } else {
                    // Soltura: gesto corto = toque (despliega siempre).
                    if (root.available && !tHandled) {
                        const dx = tLastX - tPressX;
                        const dy = tLastY - tPressY;
                        if (Math.abs(dx) < 12 && Math.abs(dy) < 12)
                            root.reveal();
                    }
                    if (root.revealed)
                        root.noteInteraction();
                }
            }
            onPointChanged: {
                if (!active)
                    return;
                tLastX = point.position.x;
                tLastY = point.position.y;
                if (tHandled || !root.available || root.revealed)
                    return;
                const dx = point.position.x - tPressX;
                const inward = root.rightSide ? -dx : dx;
                if (inward >= 14) {
                    tHandled = true;
                    root.reveal();
                }
            }
        }
    }

    // Asa visible en el borde: indica dónde deslizar sin ocupar espacio útil.
    Item {
        id: edgeHandle

        visible: root.available && !root.shown
        x: root.rightSide ? root.windowWidth - width : 0
        y: Math.round((root.implicitHeight - height) / 2)
        width: root.handleThickness
        height: root.handleLength

        StyledSurface {
            anchors.fill: parent
            variant: "dock"
            backgroundOpacity: Theme.shellOpacity
            radius: width / 2
            showBorder: false
            repaintToken: root.surfaceRevision
        }

        Rectangle {
            anchors.centerIn: parent
            width: 2
            height: Math.max(16, Math.round(root.handleLength * 0.34))
            radius: 1
            color: Theme.m3Primary
        }
    }

    Item {
        id: notchBody

        x: root.surfaceX
        y: Math.round((root.implicitHeight - height) / 2)
        width: root.notchWidth
        height: root.contentHeight
        opacity: root.shown ? 1 : 0
        visible: root.available && (root.shown || opacity > 0)

        Behavior on opacity {
            NumberAnimation {
                duration: root.shown ? Theme.dur : Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        // Mismo camino que la barra y el dock: superficie visible con la
        // sombra en su propia capa, sin depender de un item oculto como
        // fuente de MultiEffect.
        StyledSurface {
            id: notchSurface
            anchors.fill: parent
            variant: "dock"
            backgroundOpacity: Theme.shellOpacity
            radius: root.surfaceRadius
            showBorder: true
            // El labio del notch dibuja su silueta cóncava real en el borde
            // elegido, igual que la barra y el dock clásicos; el aire
            // vertical calculado con lipInset mantiene los botones dentro.
            // La pestaña pega su lado exterior al filo con flushSide y deja
            // las esquinas interiores redondeadas por radius.
            lip: root.notchShape === "lip"
            lipSide: root.side
            flushSide: root.notchShape === "tab" ? root.side : ""
            repaintToken: root.surfaceRevision
            // Sin FBO con el cuerpo recogido (asa sola): la sombra en capa
            // sólo vive desplegado o durante su fundido de salida, como en
            // la barra y el dock (renderActive).
            layer.enabled: root.shown || opacity > 0
            layer.effect: MultiEffect {
                blurMax: 32
                shadowEnabled: Theme.shadowOpacity > 0
                shadowColor: Theme.shadowColor
                shadowOpacity: Theme.shadowOpacity
                shadowBlur: Theme.shadowBlur
                shadowHorizontalOffset: root.rightSide
                    ? -Theme.shadowOffsetY : Theme.shadowOffsetY
                shadowVerticalOffset: Theme.shadowOffsetX
            }
        }

        // Se tragan los clics en el relleno y se recoge deslizando hacia el
        // filo. Los botones tienen su propio MouseArea encima.
        MouseArea {
            id: bodyDrag
            property real pressX: 0
            property real pressY: 0
            property bool swiped: false
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

            onPressed: function(mouse) {
                bodyDrag.pressX = mouse.x;
                bodyDrag.pressY = mouse.y;
                bodyDrag.swiped = false;
                autoHide.stop();
            }
            onPositionChanged: function(mouse) {
                if (!bodyDrag.pressed || bodyDrag.swiped)
                    return;
                const dx = mouse.x - bodyDrag.pressX;
                const outward = root.rightSide ? dx : -dx;
                if (outward >= 24) {
                    bodyDrag.swiped = true;
                    root.hide();
                }
            }
            onReleased: {
                if (bodyDrag.swiped) {
                    bodyDrag.swiped = false;
                    return;
                }
                root.noteInteraction();
            }
            onCanceled: bodyDrag.swiped = false
            onClicked: {}
        }

        Column {
            id: notchColumn

            anchors.centerIn: parent
            spacing: root.gap

            // Botón dedicado para recoger el panel (la flecha apunta al
            // borde donde vive el notch).
            NotchButton {
                icon: root.rightSide ? "chevron-right" : "chevron-left"
                label: "Ocultar controles"
                onActivated: {
                    root.noteInteraction();
                    root.hide();
                }
            }

            // Acceso a la vista general de KDE: escritorios y programas,
            // lo mismo que el atajo global Super+Tab.
            NotchButton {
                icon: "grid"
                label: "Vista general"
                onActivated: {
                    root.noteInteraction();
                    root.hide();
                    root.overviewRequested();
                }
            }

            Item {
                width: root.buttonSize
                height: 1

                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(24, Math.round(root.buttonSize * 0.54))
                    height: 1
                    radius: 1
                    color: Theme.hairline
                }
            }

            NotchButton {
                icon: "minimize"
                label: "Minimizar"
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("minimize");
                }
            }

            NotchButton {
                icon: root.maximized ? "restore" : "maximize"
                label: root.maximized ? "Restaurar" : "Maximizar"
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("maximize");
                }
            }

            // Fijar o liberar la ventana en todos los escritorios virtuales.
            NotchButton {
                icon: "pin"
                label: root.pinned
                    ? "Quitar de todos los escritorios"
                    : "Fijar en todos los escritorios"
                toggled: root.pinned
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("pin");
                }
            }

            NotchButton {
                icon: "close"
                label: "Cerrar"
                danger: true
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("close");
                }
            }
        }
    }
}
