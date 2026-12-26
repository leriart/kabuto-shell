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
  - un botón para ver las ventanas/programas abiertos;
  - minimizar, maximizar/restaurar y cerrar la ventana activa.

  Se comporta como un panel lateral de móvil: en reposo sólo asoma un asa
  fina en el borde sobre la pantalla donde hay ventana activa; deslizando
  hacia dentro (o tocando el asa) se despliega, y se recoge deslizando hacia
  el borde, con su botón dedicado de ocultar o al cabo de unos segundos sin
  uso. La
  superficie ocupa sólo la pantalla de la ventana activa: nunca aparece en
  monitores vacíos ni cuando la ventana está a pantalla completa o hay un
  menú abierto.

  Es una superficie overlay por pantalla con namespace «utility», sin foco ni
  teclado; la máscara cubre el asa cuando está recogido y sólo el notch cuando
  está desplegado. El aspecto (labio, contenida o píldora) se elige en Apariencia
  → Forma y el tamaño sigue a Theme.barHeight, Theme.dockHeight y la escala
  del dock.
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
    property bool suppressed: false
    // Panel desplegado. En reposo el notch queda recogido en el asa.
    property bool revealed: false
    // Se incrementa al mapear/desplegar para repintar las superficies del
    // perfil aunque el estilo haya cambiado con el notch oculto (menús).
    property int surfaceRevision: 0

    signal windowsRequested()
    signal controlRequested(string action)

    readonly property string screenName:
        root.screen ? String(root.screen.name || "") : ""
    // Sólo la pantalla donde vive la ventana activa (y visible) muestra el
    // notch; en monitores vacíos o con el escritorio enfocado no aparece.
    readonly property bool onActiveScreen: {
        if (!root.hasWindow)
            return false;
        const output = String(root.activeOutput || "");
        if (output.length > 0)
            return output === root.screenName;

        const list = root.windows || [];
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!row || row.active !== true)
                continue;
            const rowOutput = String(row.output || "");
            if (rowOutput.length === 0 || rowOutput === root.screenName)
                return true;
        }
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!row || row.visible === false || row.minimized === true)
                continue;
            if (String(row.output || "") === root.screenName)
                return true;
        }
        // Respaldo para puentes antiguos sin output: si la lista está vacía
        // se conserva el aviso global (una sola pantalla).
        return list.length === 0;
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
    readonly property int hotEdge: root.metrics.hotEdge
    readonly property int handleLength: root.metrics.handleLength
    readonly property int handleThickness: Math.max(4,
        Math.round(Theme.barHeight * 0.14))
    readonly property int handleHitHeight: Math.max(root.handleLength + 32, 104)
    // Forma elegida en Apariencia → Forma (del estilo = forma de la barra).
    readonly property string notchShape: Theme.notchShape
    // Separación del filo para las formas flotante/contenida; el labio nace
    // directamente del borde.
    readonly property int lift: {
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
        return Theme.radiusLarge;
    }
    readonly property bool active: HandheldMode.enabled && HandheldMode.loaded
    readonly property bool available: root.active && root.onActiveScreen
        && !root.fullScreen && !root.suppressed
    readonly property bool shown: root.available && root.revealed
    // Aire vertical: la píldora necesita que las esquinas redondeadas no
    // recorten los botones de los extremos; el resto usa 8 px.
    readonly property int verticalPadding: root.notchShape === "pill"
        ? Math.max(16, Math.ceil(root.notchWidth * 0.30))
        : (Theme.cutCorners ? Math.max(8, Theme.chamfer) : 8)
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

    function toggle() {
        if (root.revealed)
            root.hide();
        else
            root.reveal();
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
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Scope reconocido por KWin: fuera del WindowHeap y sin deslizamiento.
    WlrLayershell.namespace: "utility"
    mask: Region { item: hitArea }

    HoverHandler {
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
        property bool danger: false
        property bool available: true

        readonly property bool pressed: buttonMouse.pressed && button.available

        signal activated()

        width: root.buttonSize
        height: root.buttonSize
        opacity: button.available ? 1 : 0.35
        scale: button.pressed ? 0.94 : 1

        Behavior on scale {
            NumberAnimation {
                duration: Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        // Fondo base y capa de hover/pulsado en dos superficies opacas:
        // nunca se interpola un color hacia "transparent".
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
                : (buttonHover.hovered || button.pressed
                    ? Theme.iconTintHover : Theme.iconTint)
        }

        HoverHandler {
            id: buttonHover
            enabled: button.available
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

    // Zona táctil del asa: tocar despliega/recoge; deslizar hacia dentro
    // desde el borde lo despliega como en un móvil.
    Item {
        id: handleHit

        visible: root.available && !root.shown
        x: root.rightSide ? root.windowWidth - root.hotEdge : 0
        y: Math.round((root.implicitHeight - root.handleHitHeight) / 2)
        width: root.hotEdge
        height: root.handleHitHeight

        MouseArea {
            id: handleMouse
            property real pressX: 0
            property real pressY: 0
            property real pressTime: 0
            property bool gestureHandled: false
            anchors.fill: parent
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
                    root.toggle();
            }
            onCanceled: handleMouse.gestureHandled = false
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

        // Mismo camino que la barra y el dock: la superficie del perfil se
        // pinta a través de MultiEffect para aplicar textura, borde, sombra
        // y color de la paleta activa igual que el resto del shell.
        StyledSurface {
            id: notchSurface
            anchors.fill: parent
            visible: false
            variant: "dock"
            radius: root.surfaceRadius
            showBorder: true
            // El labio del notch va pegado al filo con las esquinas
            // interiores redondeadas; no usa el labio cóncavo de la barra
            // porque en una columna estrecha recortaría los botones.
            flushSide: root.notchShape === "lip" ? root.side : ""
            repaintToken: root.surfaceRevision
        }

        MultiEffect {
            anchors.fill: notchSurface
            source: notchSurface
            blurMax: 32
            shadowEnabled: Theme.shadowOpacity > 0
            shadowColor: Theme.shadowColor
            shadowOpacity: Theme.shadowOpacity
            shadowBlur: Theme.shadowBlur
            shadowHorizontalOffset: root.rightSide
                ? -Theme.shadowOffsetY : Theme.shadowOffsetY
            shadowVerticalOffset: 0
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
                onActivated: {
                    root.noteInteraction();
                    root.hide();
                }
            }

            NotchButton {
                icon: "window"
                onActivated: {
                    root.noteInteraction();
                    root.hide();
                    root.windowsRequested();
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
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("minimize");
                }
            }

            NotchButton {
                icon: root.maximized ? "restore" : "maximize"
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("maximize");
                }
            }

            NotchButton {
                icon: "close"
                danger: true
                onActivated: {
                    root.noteInteraction();
                    root.controlRequested("close");
                }
            }
        }
    }
}
