import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../appmenu"
import "../secondmenu"
import "../music"
import "BarSmartHide.js" as BarSmartHide

// Caparazón — barra superior.
// Panel layer-shell anclado arriba, forma "nacida del borde" y acabado
// SÓLIDO tipo Material (sin blur).
PanelWindow {
    id: bar

    required property var modelData
    screen: modelData
    property var powerMenuState: null
    property var appMenuState: null
    property var secondMenuState: null
    property var clipboardHistory: null
    property var notificationHistory: null
    property var trayMenuState: null
    property var notificationServer: null
    property var workspacesService: null
    property var musicSettings: null
    property string activeWindowAppId: ""
    // Ventanas normales con su geometría (las publica ActiveWindowService).
    property var windows: []
    property var windowAppIds: []
    // Apagada desde el panel: se oculta, no se destruye (sus menús siguen
    // disponibles desde el dock y los atajos).
    property bool shown: true
    property int cpuUsage: 0
    property int ramUsage: 0
    property int gpuUsage: 0
    property int swapUsage: 0
    property int networkUsage: 0
    property var resources: null
    // Estado global de la shell (no molestar, mantener despierto).
    property var quickState: null
    // Expuesto como propiedad para que las barreras de la barra puedan
    // parar/reiniciar el temporizador de revelado táctil.
    property var touchHide: touchHideTimer

    readonly property var activeTrayMenu: trayMenuState ? trayMenuState.active : null

    // En pantallas angostas (por ejemplo el monitor vertical de 1080 px) los
    // seis anillos no caben entre el reloj y la bandeja sin tapar el reloj.
    // Se ocultan ahí; la bandeja conserva su sitio y el resto sigue igual.
    readonly property bool compactBar: bar.screen ? bar.screen.width < 1400 : false
    // Aún más estrecha (p. ej. 1280 lógicos): la ventana activa queda sólo con icono.
    readonly property bool narrowBar: bar.screen ? bar.screen.width < 1100 : false
    // En pantallas de poca altura la barra vertical no puede apilar anillos,
    // bandeja e iconos sin chocar con el reloj: los anillos se apartan.
    readonly property bool shortVertical: bar.screen ? bar.screen.height < 1200 : false

    function closeTrayMenu() {
        if (!activeTrayMenu)
            return;
        const top = typeof activeTrayMenu.topMenu === "function"
            ? activeTrayMenu.topMenu()
            : activeTrayMenu;
        top.close();
    }

    function openAppMenu() {
        closeTrayMenu();
        if (!appMenuState)
            return;
        if (secondMenuState && secondMenuState.opened)
            secondMenuState.close();
        if (appMenuState.opened) {
            appMenuState.close();
            return;
        }
        appMenuState.open(bar.screen);
    }

    // La categoría es opcional: el reloj pide "calendario" y los anillos del
    // monitor "sistema".
    function openSecondMenu(category) {
        closeTrayMenu();
        if (!secondMenuState)
            return;
        if (secondMenuState.opened) {
            secondMenuState.close();
            return;
        }
        secondMenuState.open(bar.screen, category || "calendario");
    }

    function openPowerMenu() {
        closeTrayMenu();
        if (appMenuState && appMenuState.opened)
            appMenuState.close();
        if (powerMenuState)
            powerMenuState.open(bar.screen);
    }

    function leftComponent(id) {
        if (id === "launcher")
            return launcherComponent;
        if (id === "workspaces")
            return workspacesComponent;
        if (id === "activeWindow")
            return activeWindowComponent;
        return null;
    }

    function statusComponent(id) {
        switch (String(id || "")) {
        case "network":
            return statusNetworkComponent;
        case "battery":
            return statusBatteryComponent;
        case "powerProfile":
            return statusPowerProfileComponent;
        case "bluetooth":
            return statusBluetoothComponent;
        case "mic":
            return statusMicComponent;
        case "volume":
            return statusVolumeComponent;
        case "quickSettings":
            return statusQuickSettingsComponent;
        case "power":
            return statusPowerComponent;
        }
        return null;
    }

    // Barra FLOTANTE: no abarca todo el ancho. Márgenes laterales simétricos
    // => queda centrada y pegada al borde elegido (de ahí "nace"). El ancho
    // lo da ShellLayout.effectiveBarWidth (0.88 normal; 1.0 en Modo Marea).
    readonly property int sideMargin: Math.round(((screen ? screen.width : 1920) * (1 - ShellLayout.effectiveBarWidth)) / 2)
    // Modo Marea: barra a todo el ancho y fondo transparente para que se vea
    // el visualizador que va detrás.
    readonly property bool marea: ShellLayout.mareaActive

    // Aire de los extremos en la barra horizontal: el labio del trazo deja
    // la pared visible radiusTop px dentro del frame y el aire de la sombra
    // suma shadowPad; sin descontarlos el lanzador y el botón de apagado
    // quedaban a 2 px del filo.
    readonly property int edgeMargin: Theme.shadowPad + Theme.radiusTop + Theme.padH

    // Borde al que se pega: "top" (por defecto), "bottom", "left" o "right".
    // Todo lo que mira al borde (forma, sombra, entrada) se espeja. En los
    // laterales la barra es vertical: mismo grosor y todo el alto.
    property string position: "top"
    // Anclada: siempre visible y reservando su franja (comportamiento de
    // siempre). Dinámica: oculta hasta que el ratón toca el filo del borde
    // y se aparta al dejarla, igual que el dock. Se elige en Configs.
    property bool anchored: true
    property bool pointerOnBar: false
    // Con el puntero fuera no se retira de golpe: se marca y la gracia decide.
    property bool pointerLeft: false
    // Con un menú abierto la barra no se aparta aunque el ratón salga.
    readonly property bool menuOpen: (secondMenuState && secondMenuState.opened)
        || (powerMenuState && powerMenuState.opened)
        || (appMenuState && appMenuState.opened)
        || bar.activeTrayMenu !== null
    readonly property string pointerSmartState:
        BarSmartHide.stateFor(bar.anchored, bar.pointerOnBar)
    readonly property var proximityMetrics: ({
        position: bar.position,
        screenName: bar.screen ? bar.screen.name : "",
        screenWidth: bar.screen ? bar.screen.width : 0,
        screenHeight: bar.screen ? bar.screen.height : 0,
        barThickness: Theme.barHeight,
        barWidthFrac: ShellLayout.effectiveBarWidth
    })
    readonly property bool windowNear:
        BarSmartHide.anyWindowNear(bar.proximityMetrics, bar.windows, Theme.smartHideMargin)
            || (bar.windows.length === 0 && bar.windowAppIds.length > 0)
    // Con una notificación activa la barra se muestra aunque el auto-ocultado
    // la hubiera retirado: el chip de aviso vive en ella y así se ve al
    // instante (y se puede tocar para descartarlo). No molestar la respeta.
    readonly property bool notificationVisible:
        bar.notificationServer !== null
        && bar.notificationServer.trackedNotifications !== null
        && bar.notificationServer.trackedNotifications.values.length > 0
        && !(bar.quickState && bar.quickState.doNotDisturb)
    readonly property string smartState: bar.notificationVisible
        ? "revealed"
        : BarSmartHide.smartStateFor(bar.anchored, bar.pointerOnBar, bar.windowNear)
    readonly property bool wantsReveal:
        bar.shown && (bar.anchored || bar.smartState === "revealed")
            && !ShellLayout.mareaSwitching

    readonly property bool atBottom: bar.position === "bottom"
    readonly property bool atLeft: bar.position === "left"
    readonly property bool atRight: bar.position === "right"
    readonly property bool vertical: bar.atLeft || bar.atRight
    // Cada orientación vive en su propio Loader: solo se instancia el grupo
    // que se ve. La bandeja activa se expone a través del item cargado.
    readonly property var activeTray: bar.vertical
        ? (verticalContent.item ? verticalContent.item.trayV : trayFallback)
        : (horizontalContent.item ? horizontalContent.item.tray : trayFallback)

    anchors {
        top: bar.vertical ? true : !bar.atBottom
        bottom: bar.vertical ? true : bar.atBottom
        left: bar.vertical ? bar.atLeft : true
        right: bar.vertical ? bar.atRight : true
    }
    // La ventana es más ancha que la barra por shadowPad: ese aire alberga
    // la sombra. Los márgenes laterales se descuentan para que la barra
    // visible siga midiendo exactamente barWidthFrac del monitor.
    margins {
        top: 0
        bottom: 0
        left: bar.vertical
            ? (bar.atLeft ? 0 : bar.sideMargin - Theme.shadowPad)
            : (bar.marea ? 0 : bar.sideMargin - Theme.shadowPad)
        right: bar.vertical
            ? (bar.atRight ? 0 : bar.sideMargin - Theme.shadowPad)
            : (bar.marea ? 0 : bar.sideMargin - Theme.shadowPad)
    }

    // Acabado SÓLIDO tipo Material 3 (sin blur ni borde): superficie opaca.
    // El alto incluye el aire inferior de la sombra; exclusiveZone reserva
    // sólo la franja de la barra para el resto de ventanas.
    // No se mapea hasta que display.json está cargado: si naciera con el
    // valor por defecto (anclada) reservaría su franja en KWin y al pasar a
    // dinámica las ventanas se quedarían con un hueco arriba.
    visible: bar.shown && ShellLayout.loaded
    // Horizontal: 40 px de alto más el aire de la sombra. Vertical: 40 px de
    // ancho (mismo grosor) y todo el alto del monitor.
    implicitWidth: bar.vertical
        ? Theme.barHeight + Theme.shadowPad
        : (screen ? screen.width : 0)
    // En Modo Marea la ventana crece hasta el alto máximo del visualizador
    // (1.5 veces la barra) para que la onda quepa; la franja reservada a las
    // ventanas sigue siendo sólo la barra (exclusiveZone).
    implicitHeight: bar.vertical
        ? (screen ? screen.height : 0)
        : (bar.marea ? Math.round(Theme.barHeight * 1.5)
            : Theme.barHeight + Theme.shadowPad)
    // Dinámica y oculta no reserva franja: las ventanas llegan al borde.
    exclusiveZone: bar.shown
        ? BarSmartHide.exclusiveZone(bar.anchored, Theme.barHeight)
        : 0
    color: "transparent"

    // La zona de sombra no debe tragarse clics: sólo la barra es clicable.
    // Oculta, la ventana sólo acepta el puntero en una franja del filo: así
    // se puede volver a llamar sin que la barra tape nada.
    mask: Region { item: hitArea }
    Item {
        id: hitArea
        // La ventana mide el largo del borde y, en el eje corto, el grosor
        // de la barra más el aire de la sombra.
        readonly property var rect: BarSmartHide.maskRect(bar.smartState, {
            position: bar.position,
            surfaceWidth: bar.vertical
                ? Theme.barHeight + Theme.shadowPad
                : (bar.screen ? bar.screen.width : bar.width),
            surfaceHeight: bar.vertical
                ? (bar.screen ? bar.screen.height : bar.height)
                : Theme.barHeight + Theme.shadowPad,
            barThickness: Theme.barHeight,
            shadowPad: Theme.shadowPad,
            hotEdge: Theme.barHotEdge
        })
        x: rect.x
        y: rect.y
        width: rect.width
        height: rect.height

        // Toque en el filo (o en el fondo de la barra): la revela y la
        // mantiene unos segundos aunque el dedo no genere hover. En tactil
        // no hay cursor que acerque al borde, así que sin esto la barra
        // dinámica era imposible de abrir.
        MouseArea {
            id: revealArea
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onPressed: {
                bar.touchHide.stop();
                bar.pointerLeft = false;
                bar.pointerOnBar = true;
            }
            onReleased: {
                if (!bar.menuOpen && !barHover.hovered)
                    bar.touchHide.restart();
            }
            onCanceled: {
                if (!bar.menuOpen && !barHover.hovered)
                    bar.touchHide.restart();
            }
            onClicked: {}
        }
    }

    // El puntero al filo devuelve la barra y la mantiene mientras esté
    // encima o haya un menú abierto, como el dock.
    HoverHandler {
        id: barHover
        onHoveredChanged: {
            if (hovered) {
                touchHide.stop();
                hideGrace.stop();
                bar.pointerLeft = false;
                bar.pointerOnBar = true;
            } else {
                bar.pointerLeft = true;
                if (!bar.menuOpen)
                    hideGrace.restart();
            }
        }
    }

    // Margen antes de volver a apartarla: si el ratón va hacia ella, no
    // debe esconderse por el camino.
    Timer {
        id: hideGrace
        interval: Theme.barHideGrace
        onTriggered: if (!bar.menuOpen && bar.pointerLeft)
            bar.pointerOnBar = false
    }

    // Tras un toque, la barra sigue disponible para pulsar sus botones y se
    // retira cuando pasa el tiempo (salvo que haya hover o un menú abierto).
    Timer {
        id: touchHideTimer
        interval: Theme.touchRevealHold
        onTriggered: {
            if (!bar.menuOpen && !barHover.hovered)
                bar.pointerOnBar = false;
        }
    }

    Connections {
        target: bar
        function onMenuOpenChanged() {
            if (bar.menuOpen) {
                touchHide.stop();
            } else if (bar.pointerOnBar && !barHover.hovered) {
                touchHide.restart();
            }
        }
    }

    onMenuOpenChanged: if (!menuOpen && pointerLeft)
        hideGrace.restart()

    // Efecto de entrada: "nace del borde". La barra se destapa desde el filo
    // de la pantalla hacia dentro (crece desde el borde) con un leve fundido.
    // En modo dinámico `reveal` vuelve a 0 cuando el puntero no está
    // encima: la barra se retira hacia el filo (el frame encoge y recorta).
    property real reveal: 0
    Component.onCompleted: reveal = bar.wantsReveal ? 1 : 0
    onWantsRevealChanged: reveal = bar.wantsReveal ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: bar.wantsReveal ? 460 : 220
            easing.type: Easing.OutCubic
        }
    }

    // Modo Marea: visualizador de onda rellena como fondo de la barra. El
    // Loader sólo existe mientras el modo está activo; al salir se desvanece
    // durante el repliegue de la barra antes de destruirse.
    Loader {
        id: mareaVisualizer
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: Math.round(Theme.barHeight * 1.5)
        active: bar.marea && bar.shown
        opacity: (bar.marea
            && !(ShellLayout.mareaSwitching && !ShellLayout.pendingMareaActive))
            ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.dur
                easing.type: Easing.OutCubic
            }
        }

        sourceComponent: Component {
            MareaVisualizer {
                anchors.fill: parent
            }
        }
    }

    Item {
        id: frame
        // Horizontal: ocupa el ancho y crece en alto desde el filo. Vertical:
        // ocupa todo el alto y crece en ancho desde el filo lateral.
        x: bar.vertical ? (bar.atLeft ? 0 : parent.width - width) : 0
        y: bar.vertical ? 0 : (bar.atBottom ? parent.height - height : 0)
        width: bar.vertical
            ? bar.reveal * (Theme.barHeight + Theme.shadowPad)
            : parent.width
        height: bar.vertical
            ? parent.height
            : bar.reveal * (Theme.barHeight + Theme.shadowPad)
        clip: true
        opacity: 0.25 + 0.75 * bar.reveal
        // Centro de la barra visible. El frame incluye el aire de la sombra,
        // así que centrar los módulos en él los deja pegados al borde
        // interior en vez de en el centro de la barra.
        readonly property real barCenterX: bar.vertical
            ? (bar.atLeft
                ? Theme.barHeight / 2
                : parent.width - Theme.barHeight / 2)
            : parent.width / 2
        // Ancla en el centro de la barra: los anchors necesitan una línea de
        // anclaje, no un número.
        Item {
            id: barCenter
            x: frame.barCenterX
            width: 0
            height: 0
        }

        // Mismo problema en el eje vertical de la barra horizontal: el frame
        // mide barHeight + shadowPad, así que su centro queda 6 px del lado
        // interior. El centro real es el de la franja visible.
        readonly property real barCenterY: bar.vertical
            ? parent.height / 2
            : (bar.atBottom
                ? Theme.shadowPad + Theme.barHeight / 2
                : Theme.barHeight / 2)
        Item {
            id: barCenterV
            y: frame.barCenterY
            width: 0
            height: 0
        }

        // Silueta de la barra: se declara una vez y la usan la sombra y la
        // superficie, así que las dos dibujan exactamente la misma forma.
        component GlassPath: ShapePath {
            readonly property int rt: Theme.radiusTop
            readonly property int rb: Theme.radius
            // Largo a lo largo del filo y grosor hacia dentro. Los da la
            // instancia: dentro del componente `parent` no resuelve al Shape.
            required property real len
            required property real thick

            // El trazado se dibuja siempre con el filo arriba (y = 0) y
            // el labio cóncavo. Llevarlo a cada borde es mapear los
            // puntos: abajo e izquierda son espejos (invierten el sentido
            // de los arcos); derecha es un giro que lo conserva.
            function px(x, y) {
                if (bar.atLeft)
                    return y;
                if (bar.atRight)
                    return thick - y;
                return x;
            }
            function py(x, y) {
                if (bar.atLeft || bar.atRight)
                    return x;
                if (bar.atBottom)
                    return thick - y;
                return y;
            }
            function inverse(value) {
                if (!bar.atLeft && !bar.atBottom)
                    return value;
                return value === PathArc.Clockwise
                    ? PathArc.Counterclockwise : PathArc.Clockwise;
            }

            startX: px(0, 0)
            startY: py(0, 0)

            // borde pegado al filo de la pantalla
            PathLine {
                x: px(len, 0)
                y: py(len, 0)
            }

            // primera esquina del filo: se vacía hacia dentro
            PathArc {
                x: px(len - rt, rt)
                y: py(len - rt, rt)
                radiusX: rt
                radiusY: rt
                direction: inverse(PathArc.Counterclockwise)
                useLargeArc: false
            }

            // lado opuesto al filo (derecho)
            PathLine {
                x: px(len - rt, thick - rb)
                y: py(len - rt, thick - rb)
            }

            // esquina opuesta al filo: convexa
            PathArc {
                x: px(len - rt - rb, thick)
                y: py(len - rt - rb, thick)
                radiusX: rb
                radiusY: rb
                direction: inverse(PathArc.Clockwise)
                useLargeArc: false
            }

            // borde opuesto a la pantalla
            PathLine {
                x: px(rt + rb, thick)
                y: py(rt + rb, thick)
            }

            // segunda esquina convexa
            PathArc {
                x: px(rt, thick - rb)
                y: py(rt, thick - rb)
                radiusX: rb
                radiusY: rb
                direction: inverse(PathArc.Clockwise)
                useLargeArc: false
            }

            // lado opuesto al filo (izquierdo)
            PathLine {
                x: px(rt, rt)
                y: py(rt, rt)
            }

            // segunda esquina del filo: se vacía hacia dentro
            PathArc {
                x: px(0, 0)
                y: py(0, 0)
                radiusX: rt
                radiusY: rt
                direction: inverse(PathArc.Counterclockwise)
                useLargeArc: false
            }
        }

        // Sombra de elevación: la misma configuración que usa el dock
        // (blurMax 32 y el desenfoque activo). Con el desenfoque apagado el
        // efecto dejaba su búfer de textura sin inicializar y al
        // reposicionar la barra aparecían bandas de color al final.
        MultiEffect {
            id: elevation
            source: glass
            x: glass.x
            y: glass.y
            width: glass.width
            height: glass.height
            // En Modo Marea no hay superficie ni sombra: el fondo se funde.
            opacity: bar.marea ? 0 : 1

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.dur
                    easing.type: Easing.OutCubic
                }
            }

            blurMax: 32
            shadowEnabled: true
            shadowColor: Theme.shadowColor
            shadowOpacity: Theme.shadowOpacity
            shadowBlur: Theme.shadowBlur
            // La sombra cae hacia dentro de la pantalla: hacia abajo cuando
            // la barra está arriba, hacia arriba cuando está abajo y hacia el
            // interior cuando está en un lateral.
            shadowHorizontalOffset: bar.atLeft
                ? Theme.shadowOffsetY
                : (bar.atRight ? -Theme.shadowOffsetY : 0)
            shadowVerticalOffset: bar.vertical
                ? 0
                : (bar.atBottom ? -Theme.shadowOffsetY : Theme.shadowOffsetY)
        }

        Shape {
            id: glass
            // Geometría del trazado: largo a lo largo del filo y grosor
            // hacia dentro.
            readonly property real pathLen: bar.vertical ? height : width
            readonly property real pathThick: bar.vertical ? width : height
            antialiasing: true   // suaviza el contorno de las curvas y el borde
            preferredRendererType: Shape.CurveRenderer   // curvas con AA de alta calidad
            // Horizontal: ocupa el ancho y deja el aire de la sombra a los
            // lados. Vertical: ocupa el alto completo y deja ese aire hacia
            // dentro de la pantalla.
            x: bar.vertical
                ? (bar.atLeft ? 0 : parent.width - width)
                : (bar.marea ? 0 : Theme.shadowPad)
            y: bar.vertical ? 0 : (bar.atBottom ? parent.height - height : 0)
            width: bar.vertical
                ? Theme.barHeight
                : (bar.marea ? parent.width : parent.width - 2 * Theme.shadowPad)
            height: bar.vertical ? parent.height : Theme.barHeight
            // El fondo de la barra desaparece en Modo Marea con fundido.
            opacity: bar.marea ? 0 : 1

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.dur
                    easing.type: Easing.OutCubic
                }
            }

            // Sin borde: la silueta la define el contraste de la
            // superficie contra el fondo (estilo Material 3).
            GlassPath {
                len: glass.pathLen
                thick: glass.pathThick
                strokeWidth: 0
                strokeColor: "transparent"
                // Superficie Material 3 sólida (token surfaceContainer).
                fillColor: Theme.surface
            }
        }

        Loader {
            id: horizontalContent
            anchors.fill: parent
            active: !bar.vertical
            sourceComponent: Component {
                Item {
                    id: horizontalBar
                    anchors.fill: parent
                    property alias tray: tray
                    // Franja útil entre el grupo izquierdo y el derecho: el
                    // centro se mide contra ella para que nada se solape.
                    readonly property real rightLimit: (resourceMonitor.opacity > 0.01
                        ? resourceMonitor.x : rightCluster.x) - 12
                    readonly property real centerRoom: {
                        if (rightCluster.width <= 0)
                            return 240;
                        const leftHalf = width / 2
                            - (leftCluster.x + leftCluster.width) - 12;
                        const rightHalf = rightLimit - width / 2;
                        return Math.max(0, 2 * Math.min(leftHalf, rightHalf));
                    }
                    readonly property bool notificationActive:
                        notificationChip ? notificationChip.active : false
                    readonly property real updateWidth:
                        updateChip && updateChip.visible ? updateChip.width : 0
                    readonly property real clockWidth:
                        clockChip && clockChip.visible ? clockChip.width : 0
                    readonly property real centerBaseWidth:
                        updateWidth + clockWidth + 16
                    readonly property real freeCenterWidth:
                        Math.max(0, centerRoom - centerBaseWidth)
                    // Reparte el hueco del centro: primero entra el aviso
                    // activo (con mínimo legible), luego la música, y el
                    // chip de notificación se limita al resto.
                    readonly property int mediaChipMaxWidth: {
                        if (!mediaChip || !mediaChip.active)
                            return 320;
                        if (notificationActive && freeCenterWidth < 260)
                            return 0;
                        const notif = notificationActive
                            ? Math.min(260, Math.max(96, freeCenterWidth * 0.55)) + 8 : 0;
                        const available = freeCenterWidth - notif;
                        if (available < 96)
                            return 0;
                        return Math.round(Math.max(96, Math.min(320, available)));
                    }
                    // Hueco disponible para el chip de notificación entre el
                    // centro y los anillos/bandeja: nunca debe taparlos.
                    readonly property int notificationChipMaxWidth: {
                        if (rightCluster.width <= 0)
                            return 180;
                        const others = updateWidth + clockWidth
                            + (mediaChip && mediaChip.active && mediaChip.width > 1
                                ? mediaChip.width + 8 : 0) + 16;
                        const available = Math.max(0, centerRoom - others);
                        return Math.max(72, Math.min(260, Math.round(available)));
                    }
                    // Centro visible de la franja: los grupos se anclan a un
                    // hermano dentro de este componente (los anchors no
                    // cruzan a los hermanos del Loader).
                    Item {
                        id: barCenterV
                        y: bar.atBottom
                            ? Theme.shadowPad + Theme.barHeight / 2
                            : Theme.barHeight / 2
                        width: 0
                        height: 0
                    }

                        // ── Izquierda: módulos configurables ─────────────────
                        // Row en lugar de anclas fijas: ocultar o reordenar un
                        // módulo desde Barra y dock recoloca al resto sin huecos.
                        Row {
                            id: leftCluster
                            visible: !bar.vertical
                            spacing: 14
                            anchors {
                                left: parent.left; leftMargin: bar.edgeMargin
                                verticalCenter: barCenterV.verticalCenter
                            }

                            Repeater {
                                model: BarLayout.leftModules
                                delegate: Item {
                                    id: leftSlot
                                    required property string modelData
                                    readonly property var loaded: leftLoader.item
                                    width: loaded ? loaded.implicitWidth : 0
                                    height: Theme.barHeight

                                    Loader {
                                        id: leftLoader
                                        y: Math.round((leftSlot.height - height) / 2)
                                        sourceComponent: bar.leftComponent(leftSlot.modelData)
                                    }
                                }
                            }
                        }

                        // ── Centro: actualización + reloj + notificación activa ──
                        // El grupo completo se centra. Al entrar una actualización o
                        // una notificación, el reloj corre y el chip aparece a su lado.
                        Row {
                            id: centerCluster
                            visible: !bar.vertical
                            anchors {
                                horizontalCenter: parent.horizontalCenter
                                verticalCenter: barCenterV.verticalCenter
                            }
                            spacing: 8

                            UpdateChip {
                                id: updateChip
                                allowed: BarLayout.isVisible("updates")
                                roomAvailable: horizontalBar.centerRoom >= 230
                                onActivated: bar.openSecondMenu("configs")
                            }
                            Clock {
                                id: clockChip
                                visible: BarLayout.isVisible("clock")
                                compact: bar.compactBar
                                tipAbove: bar.atBottom
                                barAtLeft: bar.atLeft
                                onActivated: bar.openSecondMenu()
                            }
                            NotificationChip {
                                id: notificationChip
                                maxWidth: horizontalBar.notificationChipMaxWidth
                                server: bar.notificationServer
                                suppressed: bar.quickState
                                    ? bar.quickState.doNotDisturb : false
                            }
                            MediaChip {
                                id: mediaChip
                                allowed: BarLayout.isVisible("media")
                                maxWidth: horizontalBar.mediaChipMaxWidth
                            }
                        }

                        // ── Derecha: recursos + bandeja + red + volumen ───────────
                        // El monitor se ancla por separado para que al cambiar su
                        // contenido no mueva la bandeja.
                        // En pantallas angostas (barra compacta) los anillos no caben
                        // junto al reloj, así que aparecen sólo cuando la bandeja está
                        // plegada: ocupan el hueco que ésta deja libre. Se ven los que
                        // estén activos en el panel del monitor del sistema.
                        ResourceMonitor {
                            id: resourceMonitor

                            readonly property bool ringsShown:
                                (!bar.compactBar || tray.collapsed)
                                && BarLayout.isVisible("resources")

                            visible: !bar.vertical && opacity > 0
                            opacity: ringsShown ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.durFast + 60
                                    easing.type: Easing.OutCubic
                                }
                            }

                            transform: Translate {
                                x: resourceMonitor.ringsShown ? 0 : 10

                                Behavior on x {
                                    NumberAnimation {
                                        duration: Theme.durFast + 60
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }

                            anchors {
                                right: rightCluster.left; rightMargin: 16
                                verticalCenter: barCenterV.verticalCenter
                            }
                            cpu: bar.cpuUsage
                            ram: bar.ramUsage
                            gpu: bar.gpuUsage
                            swap: bar.swapUsage
                            network: bar.networkUsage
                            temperature: bar.resources ? bar.resources.temperature : 0
                            resources: bar.resources
                            tipAbove: bar.atBottom
                            onActivated: bar.openSecondMenu("sistema")
                        }

                        Row {
                            id: rightCluster
                            visible: !bar.vertical
                            anchors {
                                right: parent.right; rightMargin: bar.edgeMargin
                                verticalCenter: barCenterV.verticalCenter
                            }
                            // Misma separación monitor ↔ bandeja ↔ grupo de red.
                            spacing: 16

                            Tray {
                                id: tray
                                shown: BarLayout.isVisible("tray")
                                maxWidth: bar.compactBar ? 140 : 220
                                trayMenuState: bar.trayMenuState
                                menusAbove: bar.atBottom
                            }

                            // Iconos de estado reordenables desde Barra y dock.
                            Row {
                                spacing: 4

                                Repeater {
                                    model: BarLayout.statusModules
                                    delegate: Loader {
                                        required property string modelData
                                        sourceComponent: bar.statusComponent(modelData)
                                    }
                                }
                            }
                        }
                }
            }
        }

        Loader {
            id: verticalContent
            anchors.fill: parent
            active: bar.vertical
            sourceComponent: Component {
                Item {
                    anchors.fill: parent
                    property alias trayV: trayV
                    Item {
                        id: barCenter
                        x: frame.barCenterX
                        width: 0
                        height: 0
                    }

                        // ── Barra vertical: tres grupos apilados ──────────────────
                        // Arriba selector + escritorios + ventana activa; al centro
                        // actualización + reloj + aviso + medio; al pie recursos,
                        // bandeja e iconos de estado. Sólo existe en los laterales.
                        // Los tres grupos usan ColumnLayout y no Column: con una
                        // Column, el ancho del grupo lo definía el hijo más ancho, así
                        // que al desplegarse la bandeja el grupo se re-anchuraba y sus
                        // hijos, alineados al borde izquierdo, se iban de lado. Aquí el
                        // ancho es fijo y cada hijo se centra en la barra.
                        ColumnLayout {
                            id: verticalTop
                            visible: bar.vertical
                            width: Theme.barHeight
                            anchors {
                                top: parent.top; topMargin: Theme.padH + Theme.radiusTop
                                horizontalCenter: barCenter.horizontalCenter
                            }
                            spacing: 14

                            LauncherButton {
                                id: launcherV
                                visible: BarLayout.isVisible("launcher")
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                onActivated: bar.openAppMenu()
                            }

                            Workspaces {
                                id: workspacesV
                                visible: BarLayout.isVisible("workspaces")
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                vertical: true
                                screenName: bar.screen ? bar.screen.name : ""
                                service: bar.workspacesService
                            }

                            ActiveWindow {
                                id: activeWindowV
                                visible: BarLayout.isVisible("activeWindow")
                                    && activeWindowV.appId !== ""
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                vertical: true
                                appId: bar.activeWindowAppId
                                compact: bar.compactBar
                                tight: bar.narrowBar
                            }
                        }

                        ColumnLayout {
                            id: verticalCenter
                            visible: bar.vertical
                            width: Theme.barHeight
                            anchors {
                                horizontalCenter: barCenter.horizontalCenter
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: 8

                            UpdateChip {
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                vertical: true
                                allowed: BarLayout.isVisible("updates")
                                onActivated: bar.openSecondMenu("configs")
                            }
                            Clock {
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                visible: BarLayout.isVisible("clock")
                                vertical: true
                                tipAbove: false
                                barAtLeft: bar.atLeft
                                compact: bar.compactBar
                                onActivated: bar.openSecondMenu()
                            }
                            NotificationChip {
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                server: bar.notificationServer
                                suppressed: bar.quickState
                                    ? bar.quickState.doNotDisturb : false
                                vertical: true
                            }
                            MediaChip {
                                Layout.fillWidth: false
                                Layout.alignment: Qt.AlignHCenter
                                vertical: true
                                allowed: BarLayout.isVisible("media")
                            }
                        }

                        // El pie de la barra vertical se ancla por dentro en vez de
                        // fluir en una columna: los iconos de sistema quedan pegados al
                        // borde inferior, la bandeja crece hacia arriba desde encima de
                        // ellos y los anillos se apoyan sobre la bandeja. Así, al
                        // plegar, el borde inferior de la bandeja no se mueve y el
                        // grupo no se recompone: nada se va de lado.
                        ColumnLayout {
                            id: verticalStatusIcons
                            visible: bar.vertical
                            width: Theme.barHeight
                            anchors {
                                bottom: parent.bottom; bottomMargin: Theme.padH + Theme.radiusTop
                                horizontalCenter: barCenter.horizontalCenter
                            }
                            spacing: 4

                            Repeater {
                                model: BarLayout.statusModules
                                delegate: Loader {
                                    required property string modelData
                                    Layout.fillWidth: false
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 26
                                    sourceComponent: bar.statusComponent(modelData)
                                }
                            }
                        }

                        Tray {
                            id: trayV
                            shown: bar.vertical && BarLayout.isVisible("tray")
                            maxWidth: 220
                            vertical: true
                            barAtLeft: bar.atLeft
                            trayMenuState: bar.trayMenuState
                            menusAbove: true
                            anchors {
                                bottom: verticalStatusIcons.top; bottomMargin: 16
                                horizontalCenter: barCenter.horizontalCenter
                            }
                        }

                        ResourceMonitor {
                            id: resourceMonitorV
                            visible: bar.vertical && opacity > 0
                            vertical: true
                            barAtLeft: bar.atLeft
                            cpu: bar.cpuUsage
                            ram: bar.ramUsage
                            gpu: bar.gpuUsage
                            swap: bar.swapUsage
                            network: bar.networkUsage
                            temperature: bar.resources ? bar.resources.temperature : 0
                            resources: bar.resources
                            tipAbove: false
                            // En vertical la bandeja desplegada crece bajo los anillos y
                            // los empujaría fuera de la barra: se apartan mientras esté
                            // abierta.
                            readonly property bool ringsShown: trayV.collapsed && BarLayout.isVisible("resources") && !bar.shortVertical
                            opacity: ringsShown ? 1 : 0
                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.durFast + 60
                                    easing.type: Easing.OutCubic
                                }
                            }
                            onActivated: bar.openSecondMenu("sistema")
                            anchors {
                                bottom: trayV.top; bottomMargin: 16
                                horizontalCenter: barCenter.horizontalCenter
                            }
                        }
                }
            }
        }
        }


    // Barreras modales a los lados de la bandeja: mientras hay un menú
    // abierto, un clic en el resto de la barra lo cierra. La fila de la
    // bandeja queda libre para que un clic en otro icono cierre el menú
    // actual y abra el nuevo en el mismo clic.
    MouseArea {
        x: hitArea.x
        y: hitArea.y
        width: bar.vertical
            ? hitArea.width
            : Math.max(0, bar.activeTray.mapToItem(hitArea, 0, 0).x)
        height: bar.vertical
            ? Math.max(0, bar.activeTray.mapToItem(hitArea, 0, 0).y)
            : hitArea.height
        z: 100
        enabled: bar.trayMenuState !== null && bar.trayMenuState.active !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: bar.closeTrayMenu()
    }

    MouseArea {
        x: bar.vertical
            ? hitArea.x
            : hitArea.x + bar.activeTray.mapToItem(hitArea, 0, 0).x
                + bar.activeTray.width
        y: bar.vertical
            ? hitArea.y + bar.activeTray.mapToItem(hitArea, 0, 0).y
                + bar.activeTray.height
            : hitArea.y
        width: bar.vertical
            ? hitArea.width
            : Math.max(0, hitArea.width
                - bar.activeTray.mapToItem(hitArea, 0, 0).x
                - bar.activeTray.width)
        height: bar.vertical
            ? Math.max(0, hitArea.height
                - bar.activeTray.mapToItem(hitArea, 0, 0).y
                - bar.activeTray.height)
            : hitArea.height
        z: 100
        enabled: bar.trayMenuState !== null && bar.trayMenuState.active !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: bar.closeTrayMenu()
    }

    // El menú de bandeja es un xdg_popup hijo de esta barra: KWin ya lo
    // descarta al pulsar fuera y sus entradas reciben hover/clic. La antigua
    // capa modal a pantalla completa se mapeaba POR ENCIMA del popup y se
    // comía su hover y sus clics: los menús de Steam/Vesktop aparecían y
    // desaparecían sin poder pulsar nada. Las dos barreras de la propia barra
    // (arriba) siguen cerrando el menú al pulsar otro icono de la barra.

    Loader {
        // El menu se monta al abrir y se destruye al cerrar: mantener las
        // tres ventanas vivas en cada barra costaba decenas de MB. PowerMenu
        // usa `armed` para conservar la animacion de entrada aunque el
        // componente nazca ya abierto.
        active: bar.powerMenuState !== null
            && (bar.powerMenuState.opened || bar.powerMenuState.closing)
            && bar.powerMenuState.activeScreen === bar.modelData
        sourceComponent: PowerMenu {
            screen: bar.screen
            menuScreen: bar.modelData
            menuState: bar.powerMenuState
        }
    }

    Loader {
        active: bar.appMenuState !== null
            && (bar.appMenuState.opened || bar.appMenuState.closing)
            && bar.appMenuState.activeScreen === bar.modelData
        sourceComponent: AppMenu {
            screen: bar.screen
            menuScreen: bar.modelData
            menuState: bar.appMenuState
            clipboardHistory: bar.clipboardHistory
        }
    }

    Loader {
        active: bar.secondMenuState !== null
            && (bar.secondMenuState.opened || bar.secondMenuState.closing)
            && bar.secondMenuState.activeScreen === bar.modelData
        sourceComponent: SecondMenu {
            screen: bar.screen
            menuScreen: bar.modelData
            menuState: bar.secondMenuState
            notificationHistory: bar.notificationHistory
            quickState: bar.quickState
            musicSettings: bar.musicSettings
            cpuUsage: bar.cpuUsage
            ramUsage: bar.ramUsage
            gpuUsage: bar.gpuUsage
            swapUsage: bar.swapUsage
            networkUsage: bar.networkUsage
            temperature: bar.resources ? bar.resources.temperature : 0
            cpuModel: bar.resources ? bar.resources.cpuModel : ""
            metricSamples: bar.resources ? bar.resources.samples : []
            resources: bar.resources
            onPowerRequested: bar.openPowerMenu()
        }
    }
    // Componentes reutilizables para los carriles configurables de la barra
    // horizontal: el Repeater de cada carril elige uno por id de módulo.
    Component {
        id: launcherComponent
        LauncherButton {
            onActivated: bar.openAppMenu()
        }
    }

    Component {
        id: workspacesComponent
        Workspaces {
            vertical: false
            screenName: bar.screen ? bar.screen.name : ""
            service: bar.workspacesService
        }
    }

    Component {
        id: activeWindowComponent
        ActiveWindow {
            appId: bar.activeWindowAppId
            compact: bar.compactBar
            tight: bar.narrowBar
        }
    }

    Component {
        id: statusNetworkComponent
        Network {
            onActivated: bar.openSecondMenu("rapidas")
        }
    }

    Component {
        id: statusBatteryComponent
        BatteryIndicator {
            vertical: bar.vertical
            tipAbove: bar.vertical ? false : bar.atBottom
            barAtLeft: bar.atLeft
            onActivated: bar.openSecondMenu("rapidas")
        }
    }

    Component {
        id: statusPowerProfileComponent
        PowerProfile {}
    }

    Component {
        id: statusBluetoothComponent
        BluetoothIndicator {}
    }

    Component {
        id: statusMicComponent
        MicVolume {
            onSettingsRequested: bar.openSecondMenu("rapidas")
        }
    }

    Component {
        id: statusVolumeComponent
        Volume {
            onSettingsRequested: bar.openSecondMenu("rapidas")
        }
    }

    Component {
        id: statusQuickSettingsComponent
        QuickSettingsButton {
            onActivated: bar.openSecondMenu("rapidas")
        }
    }

    Component {
        id: statusPowerComponent
        PowerButton {
            onActivated: bar.openPowerMenu()
        }
    }

    Item { id: trayFallback; visible: false; width: 0; height: 0 }
}
