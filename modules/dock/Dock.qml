import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../../theme"
import "../../components"
import "../icons"
import "DockEntries.js" as DockEntries
import "DockSmartHide.js" as DockSmartHide
import "DockFit.js" as DockFit

PanelWindow {
    id: dock

    required property var modelData
    property string activeAppId: ""
    property var windowAppIds: []
    // Ventanas normales con su geometría (las publica ActiveWindowService).
    property var windows: []
    property var trayMenuState: null
    property var secondMenuState: null

    // Script que resuelve el .desktop y lo lanza. Vive en el módulo de la
    // segunda barra, pero sirve a todos: el dock lo usa para abrir las apps
    // ancladas que no traen comando resuelto.
    // Qt.resolvedUrl devuelve una URL (file:///...), y execDetached necesita
    // una ruta real: con la URL el proceso no arranca y el fallo es silencioso.
    readonly property string openAppScript: decodeURIComponent(
        String(Qt.resolvedUrl("../secondmenu/openapp.sh")).replace(/^file:\/\//, ""))

    // Abre el menú secundario directamente en la categoría Música (o lo
    // cierra si ya estaba abierto en esa misma categoría).
    function openMusicMenu() {
        dock.noteTouchActivity();
        if (!dock.secondMenuState)
            return;
        if (dock.secondMenuState.opened
                && dock.secondMenuState.category === "musica") {
            dock.secondMenuState.close();
            return;
        }
        dock.secondMenuState.open(dock.screen, "musica");
    }

    // Arranque de fábrica. El estado real vive en ~/.config/caparazon/dock.json
    // y esta lista sólo se usa cuando ese archivo todavía no existe.
    readonly property var defaultPinnedApps: [
        {
            key: "zen",
            name: "Zen Browser",
            entryId: "app.zen_browser.zen.desktop",
            icon: "app.zen_browser.zen",
            matches: ["app.zen_browser.zen", "zen"],
            command: ["flatpak", "run", "app.zen_browser.zen"],
            newCommand: ["flatpak", "run", "app.zen_browser.zen", "--blank-window"],
            pinned: true
        },
        {
            key: "steam",
            name: "Steam",
            entryId: "steam.desktop",
            icon: "steam",
            matches: ["steam"],
            command: ["steam"],
            newCommand: ["steam"],
            pinned: true
        },
        {
            key: "gaming-mode",
            name: "Modo Gaming",
            entryId: "steamos-gaming-mode.desktop",
            icon: "gaming-return",
            matches: ["steamos-gaming-mode", "gaming-mode", "gaming-return"],
            command: ["steamosctl", "switch-to-game-mode"],
            newCommand: ["steamosctl", "switch-to-game-mode"],
            pinned: true
        },
        {
            key: "dolphin",
            name: "Dolphin",
            entryId: "org.kde.dolphin.desktop",
            icon: "org.kde.dolphin",
            matches: ["org.kde.dolphin", "dolphin"],
            command: ["dolphin"],
            newCommand: ["dolphin"],
            pinned: true
        },
        {
            key: "limusic",
            name: "limusic",
            entryId: "limusic.desktop",
            icon: "limusic-app",
            matches: ["limusic", "limusic-app"],
            command: ["limusic-app"],
            newCommand: ["limusic-app"],
            pinned: true
        },
        {
            key: "waydroid",
            name: "Waydroid",
            entryId: "Waydroid.desktop",
            icon: "waydroid",
            matches: ["waydroid"],
            command: ["waydroid", "first-launch"],
            newCommand: ["waydroid", "first-launch"],
            pinned: true
        }
    ]

    readonly property string configHome: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.config";
    }
    readonly property string pinsPath: configHome + "/caparazon/dock.json"

    FileView {
        id: pinsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: dock.pinsPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: pinsAdapter
            property var pinned: dock.defaultPinnedApps
            property bool dockPinned: false
            property real dockScale: 1.0
            // Preferencia del recolor de iconos; true si falta la clave.
            property bool dockRecolor: true
            property real dockRecolorStrength: 1.0
        }
    }

    // Cuando Quickshell termina de escanear los .desktop (o se instala uno
    // nuevo mientras la shell está activa), las búsquedas en caché pueden
    // haberse quedado vacías: se borran para que se resuelvan de nuevo.
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            dock.appEntryCache = {};
        }
    }

    readonly property var pinnedApps: pinsAdapter.pinned || []
    property var appEntryCache: ({})

    // Apps con ventanas abiertas que no están ancladas. Se agrupan por
    // appId para que varias ventanas de la misma app ocupen un solo icono.
    readonly property var runningApps: {
        const ids = dock.windowAppIds || [];
        const seen = ({});
        const result = [];

        for (let i = 0; i < ids.length; ++i) {
            const raw = String(ids[i] || "");
            const id = normalizeId(raw);
            if (!id || seen[id])
                continue;

            let isPinned = false;
            for (let j = 0; j < dock.pinnedApps.length; ++j) {
                if (matchesApp(dock.pinnedApps[j], raw)) {
                    isPinned = true;
                    break;
                }
            }
            if (isPinned)
                continue;

            const entry = desktopEntryForAppId(raw);
            seen[id] = true;
            result.push({
                key: "running:" + id,
                name: entry && entry.name ? entry.name : displayName(raw),
                entryId: entry ? entry.id + ".desktop" : id + ".desktop",
                icon: entry && entry.icon ? entry.icon : raw,
                iconCandidates: DockEntries.iconCandidates(entry, raw),
                focusId: id,
                matches: [raw],
                command: [],
                newCommand: [],
                pinned: false
            });
        }

        return result;
    }

    readonly property var dockApps: dock.pinnedApps.concat(dock.runningApps)

    Process {
        id: windowActionProcess
        running: false
        property string target: ""
        property string active: ""

        // caparazon-wm decide kwin (script KWinWindowAction) o niri (focus-window).
        command: [
            "caparazon-wm", "window-action",
            windowActionProcess.active,
            windowActionProcess.target
        ]
    }

    // Largo del contenido por su eje: la fila de siempre o la columna nueva.
    readonly property int contentLength: dock.vertical
        ? dockColumn.implicitHeight
        : dockRow.implicitWidth

    // Escala elegida en Barra y dock (compacto/normal/grande) y ajuste
    // automático para que el contenido nunca se salga del monitor.
    readonly property real userScale: DockFit.normalizeScale(pinsAdapter.dockScale)
    readonly property real availableLength: DockFit.availableLength(
        dock.screen ? dock.screen.width : 1920,
        dock.screen ? dock.screen.height : 1080,
        dock.vertical, Theme.shadowPad)
    readonly property real visualScale: DockFit.visualScale(
        dock.contentLength, dock.availableLength, dock.userScale)

    // En columna, el contenido sin los botones desplegados: el cristal se
    // calcula con esto para que su borde superior no se mueva al desplegar (si
    // se moviera, el puntero perdería la carátula y el despliegue parpadearía).
    readonly property int restContent: dock.vertical
        ? dockColumn.implicitHeight - musicTile.height + musicTile.cardHeight
        : 0
    readonly property int collapsedLength: Math.max(308,
        Math.round(dock.restContent * dock.visualScale) + 2 * Theme.padH + 16)

    readonly property int targetWidth: Math.min(
        Math.round(dock.availableLength),
        Math.max(
            dock.vertical
                ? dock.collapsedLength + Math.round(
                    (dock.contentLength - dock.restContent) * dock.visualScale)
                : 308,
            Math.round(dock.contentLength * dock.visualScale)
                + 2 * Theme.padH + 16))
    property int dockWidth: 308

    // Al cambiar el contenido, el dock se pasa un poco del ancho objetivo
    // y vuelve a su tamaño final con un rebote corto.
    property bool widthReady: false

    SequentialAnimation {
        id: widthBounce

        NumberAnimation {
            id: widthBounceOut
            target: dock
            property: "dockWidth"
            duration: 130
            easing.type: Easing.OutCubic
        }

        NumberAnimation {
            id: widthBounceBack
            target: dock
            property: "dockWidth"
            duration: 190
            easing.type: Easing.OutCubic
        }
    }

    onTargetWidthChanged: {
        if (!widthReady) {
            dockWidth = targetWidth;
            return;
        }
        if (dock.deployAnimating) {
            // El contenido ya viene animado: seguirlo tal cual.
            widthBounce.stop();
            dockWidth = targetWidth;
            return;
        }
        animateDockWidth(targetWidth);
    }
    readonly property int bottomGap: 0

    // Borde al que se pega el dock: "bottom" (por defecto), "top", "left"
    // o "right". Con los laterales el dock pasa a columna vertical y tanto el
    // escondite como el borde caliente, la sombra y la forma giran 90°.
    property string position: "bottom"
    readonly property bool atTop: dock.position === "top"
    readonly property bool atBottom: dock.position === "bottom"
    readonly property bool atLeft: dock.position === "left"
    readonly property bool atRight: dock.position === "right"
    readonly property bool vertical: dock.atLeft || dock.atRight

    // ── Apariencia del perfil visual ─────────────────────────────────────
    // El cristal clásico (Shape) se conserva para el dock "default" con
    // superficie sólida (kabuto, ambxst-default, caelestiax...). Los docks
    // flotantes/integrados y las superficies con degradado o halftone usan
    // StyledSurface, que comparte la sombra del MultiEffect.
    readonly property var dockSurfaceStyle: Theme.surfaces && Theme.surfaces.dock
        ? Theme.surfaces.dock : null
    readonly property string dockSurfaceKind: dock.dockSurfaceStyle
        && dock.dockSurfaceStyle.kind
        ? String(dock.dockSurfaceStyle.kind) : "solid"
    readonly property bool classicDock:
        Theme.dockVariant === "default" && dock.dockSurfaceKind === "solid"
    readonly property bool floatingDock: Theme.dockVariant === "floating"
    // El dock flotante se separa del borde como una cápsula y se desliza más
    // lejos al ocultarse; el integrado queda pegado al filo, como una franja.
    readonly property int floatingLift: dock.floatingDock
        ? Math.max(6, Math.min(10, Number(Theme.dockStyle.margin) + 2))
        : 0
    // Margen interior sólo en flotante; los iconos y la tarjeta de música
    // conservan su geometría dentro de contentClip.
    readonly property int dockSurfaceInset: dock.floatingDock
        ? Math.max(6, Math.min(10, Number(Theme.dockStyle.margin) + 2))
        : 0
    readonly property int dockSurfaceInsetY: dock.floatingDock ? 2 : 0
    readonly property int dockSurfaceRadius: {
        if (Theme.roundness === 0)
            return 0;
        if (dock.floatingDock)
            return Math.min(Theme.dockHeight / 2, Theme.radius + 4);
        return Theme.radius;
    }
    readonly property color dockBaseColor: {
        const surface = dock.dockSurfaceStyle;
        const stops = surface && surface.stops ? surface.stops : null;
        if (stops && stops.length > 0 && stops[0].color)
            return stops[0].color;
        return Theme.surface;
    }

    // El puntero está sobre el dock o sobre su franja sensible.
    property bool pointerOnDock: false
    // Expuesto como propiedad para las MouseArea de la raíz y de hitArea.
    property var touchHide: touchHideTimer

    readonly property bool dockPinned: pinsAdapter.dockPinned === true
    readonly property bool recolorEnabled: pinsAdapter.dockRecolor !== false
    readonly property real recolorStrength: {
        const value = Number(pinsAdapter.dockRecolorStrength);
        return isFinite(value) ? Math.max(0.2, Math.min(1.0, value)) : 1.0;
    }

    // Con un menú abierto el dock no se esconde, aunque el ratón salga de él.
    readonly property bool menuOpen: appMenu.opened || dock.trayMenuState > 0 || secondMenuState.opened

    // En columna la tarjeta del reproductor se estira al pasar el puntero y
    // vuelve a su sitio al salir: el despliegue va dentro del cristal, así que
    // no hay hueco que cruzar ni hace falta temporizador de gracia.
    readonly property bool musicExpanded: dock.vertical && musicTile.hovering

    // Mientras se despliega el largo del cristal sigue al contenido sin rebote:
    // el rebote se reiniciaría en cada fotograma y se vería tembloroso.
    property bool deployAnimating: false

    onMusicExpandedChanged: {
        dock.deployAnimating = true;
        deploySettle.restart();
    }

    Timer {
        id: deploySettle
        interval: 420
        onTriggered: dock.deployAnimating = false
    }

    // Al cerrar el menú el ratón ya no está sobre el dock: sin esta pauta
    // quedaba revelado para siempre, así que se rearranca la gracia.
    onMenuOpenChanged: {
        if (dock.menuOpen) {
            touchHide.stop();
            return;
        }
        if (!dockHover.hovered && dock.pointerOnDock)
            touchHide.restart();
        if (!menuOpen && !pointerOnDock)
            hideGrace.restart();
    }

    readonly property string pointerSmartState:
        DockSmartHide.stateFor(dock.dockPinned, dock.pointerOnDock)
    readonly property var proximityMetrics: ({
        position: dock.position,
        screenName: dock.screen ? dock.screen.name : "",
        screenWidth: dock.screen ? dock.screen.width : 0,
        screenHeight: dock.screen ? dock.screen.height : 0,
        dockLength: dock.dockWidth,
        dockThickness: Theme.dockHeight,
        shadowPad: Theme.shadowPad
    })
    readonly property bool windowNear:
        DockSmartHide.anyWindowNear(dock.proximityMetrics, dock.windows, Theme.smartHideMargin)
            || (dock.windows.length === 0 && dock.windowAppIds.length > 0)
    readonly property string smartState:
        DockSmartHide.smartStateFor(dock.dockPinned, dock.pointerOnDock, dock.windowNear)

    // Medidas que usa la librería de estados.
    readonly property var metrics: ({
        surfaceWidth: dock.width,
        surfaceHeight: dock.height,
        // Largo a lo largo del borde y grosor hacia dentro: la librería ya
        // razona en estos términos para los cuatro bordes.
        dockLength: dock.dockWidth,
        dockThickness: Theme.dockHeight,
        shadowPad: Theme.shadowPad,
        hotEdge: Theme.dockHotEdge,
        bottomGap: dock.bottomGap,
        position: dock.position
    })

    // Horizontal: la ventana cruza toda la pantalla y sólo ocupa el grosor.
    // Vertical: al revés, ocupa el grosor de ancho y cruza toda la altura.
    anchors {
        top: dock.atTop || dock.vertical
        bottom: dock.atBottom || dock.vertical
        left: dock.atLeft || !dock.vertical
        right: dock.atRight || !dock.vertical
    }

    margins {
        top: dock.atTop ? dock.bottomGap : 0
        bottom: dock.atBottom ? dock.bottomGap : 0
        left: dock.atLeft ? dock.bottomGap : 0
        right: dock.atRight ? dock.bottomGap : 0
    }

    implicitWidth: Theme.dockHeight + Theme.shadowPad
    implicitHeight: Theme.dockHeight + Theme.shadowPad
    // Igual que la barra: espera a display.json para no reservar una franja
    // con el estado por defecto si el dock guardado está oculto/anclado.
    visible: ShellLayout.loaded
    exclusiveZone: DockSmartHide.exclusiveZone(dock.dockPinned, dock.metrics)
    color: "transparent"

    mask: Region { item: hitArea }


    Item {
        id: hitArea
        readonly property var rect: DockSmartHide.maskRect(dock.smartState, dock.metrics)
        x: rect.x
        y: rect.y
        width: rect.width
        height: rect.height

        // Toque en el filo o en el fondo del dock: lo revela y lo mantiene
        // unos segundos para poder pulsar sus iconos en táctil, donde no
        // existe hover de ratón.
        MouseArea {
            id: revealArea
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onPressed: {
                dock.touchHide.stop();
                dock.pointerOnDock = true;
            }
            onReleased: {
                if (!dock.menuOpen && !dockHover.hovered)
                    dock.touchHide.restart();
            }
            onCanceled: {
                if (!dock.menuOpen && !dockHover.hovered)
                    dock.touchHide.restart();
            }
            onClicked: {}
        }
    }

    // El ratón al borde inferior devuelve el dock y, mientras esté encima,
    // lo mantiene revelado. El handler vive en la raíz de la ventana y no
    // dentro de hitArea porque es pasivo: los MouseArea de los iconos de
    // apps y de los botones multimedia se quedan con el hover, y un handler
    // hermano de hitArea dejaría de verlo y escondería el dock en pleno uso.
    HoverHandler {
        id: dockHover
        onHoveredChanged: {
            if (hovered) {
                touchHide.stop();
                hideGrace.stop();
                dock.pointerOnDock = true;
            } else {
                if (!dock.menuOpen) {
                    hideGrace.restart();
                }
            }
        }
    }

    // Margen antes de volver a apartar el dock: si el ratón va hacia la
    // barra, no debe esconderse por el camino.
    Timer {
        id: hideGrace
        interval: Theme.dockHideGrace
        onTriggered: if (!dock.menuOpen) dock.pointerOnDock = false
    }

    // Tras un toque, el dock sigue disponible para pulsar sus apps y se
    // retira cuando pasa el tiempo (salvo hover o menú abierto).
    Timer {
        id: touchHideTimer
        interval: Theme.touchRevealHold
        onTriggered: {
            if (!dock.menuOpen && !dockHover.hovered)
                dock.pointerOnDock = false;
        }
    }

    function noteTouchActivity() {
        if (dock.menuOpen || dockHover.hovered)
            return;
        dock.touchHide.stop();
        dock.touchHide.restart();
    }

    DockMenu {
        id: appMenu
        menuState: dock.trayMenuState
        // La burbuja se abre hacia dentro de la pantalla desde el borde
        // donde esté el dock.
        placement: dock.position

        onPinRequested: dock.pinApp(appMenu.app)
        onUnpinRequested: dock.unpinApp(appMenu.app)
        onNewWindowRequested: dock.launch(appMenu.app, true)
    }

    property real reveal: 0
    // Modo Marea: el repliegue durante el cambio de borde reutiliza la
    // animación de entrada del dock. El ancho no se toca: lo deriva siempre
    // el propio dock de su contenido (targetWidth).
    Connections {
        target: ShellLayout

        function onMareaSwitchingChanged() {
            dock.reveal = ShellLayout.mareaSwitching ? 0 : 1;
        }
    }

    Component.onCompleted: {
        widthReady = true;
        dockWidth = targetWidth;
        reveal = 1;
    }

    Behavior on reveal {
        NumberAnimation {
            duration: ShellLayout.mareaSwitching ? Theme.dur : 460
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: frame
        readonly property int thickness: Theme.dockHeight + Theme.shadowPad
        readonly property int hideOffset:
            DockSmartHide.dockOffset(dock.smartState, dock.metrics)
                + (dock.smartState === "hidden" ? dock.floatingLift : 0)

        // Horizontal: centrado a lo ancho y pegado al filo superior o inferior.
        // Vertical: centrado a lo alto y el grosor crece desde el filo lateral.
        x: dock.vertical
            ? (dock.atLeft
                ? dock.floatingLift - hideOffset
                : parent.width - width + hideOffset - dock.floatingLift)
            : Math.round((parent.width - width) / 2)
        // En columna el alto crece con el despliegue: el borde superior se
        // ancla al largo plegado para que la carátula no se mueva.
        y: dock.vertical
            ? Math.round((parent.height
                - (dock.collapsedLength + 2 * Theme.shadowPad)) / 2)
            : (dock.atTop
                ? dock.floatingLift - hideOffset
                : parent.height - height + hideOffset - dock.floatingLift)
        width: dock.vertical
            ? dock.reveal * thickness
            : dock.dockWidth + 2 * Theme.shadowPad
        height: dock.vertical
            ? dock.dockWidth + 2 * Theme.shadowPad
            : dock.reveal * thickness
        clip: true
        opacity: dock.smartState === "hidden" ? 0 : (0.25 + 0.75 * dock.reveal)

        Behavior on x {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutCubic }
        }

        Behavior on y {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutCubic }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutCubic }
        }

        MultiEffect {
            id: elevation
            source: dock.classicDock ? glass : dockSurface
            x: dock.classicDock ? glass.x : dockSurface.x
            y: dock.classicDock ? glass.y : dockSurface.y
            width: dock.classicDock ? glass.width : dockSurface.width
            height: dock.classicDock ? glass.height : dockSurface.height

            blurMax: 32
            // Los perfiles sin sombra (Frutiger Aqua) la apagan.
            shadowEnabled: Theme.shadowOpacity > 0
            shadowColor: Theme.shadowColor
            shadowOpacity: Theme.shadowOpacity
            shadowBlur: Theme.shadowBlur
            // La sombra cae siempre hacia dentro: hacia arriba con el dock
            // abajo, hacia abajo arriba y hacia dentro en los laterales.
            shadowHorizontalOffset: dock.atLeft
                ? Theme.shadowOffsetY
                : (dock.atRight ? -Theme.shadowOffsetY : 0)
            shadowVerticalOffset: dock.atTop
                ? Theme.shadowOffsetY
                : (dock.atBottom ? -Theme.shadowOffsetY : 0)
        }

        Shape {
            id: glass
            // El cristal clásico queda para los perfiles de dock "default"
            // con superficie sólida; el resto usa StyledSurface.
            visible: dock.classicDock
            // El cristal ocupa el mismo rectángulo que el contenido; el
            // trazado se lleva al borde elegido mapeando sus puntos.
            x: contentClip.x
            y: contentClip.y
            width: contentClip.width
            height: contentClip.height
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                id: glassPath
                readonly property int rt: Theme.radius
                readonly property int rb: Theme.radiusTop
                // Largo y grosor en el espacio del trazado (filo abajo).
                readonly property real len: dock.vertical ? glass.height : glass.width
                readonly property real thick: dock.vertical ? glass.width : glass.height

                // El trazado se dibuja siempre con el filo abajo y el labio
                // cóncavo. Llevarlo al borde pedido es mapear cada punto:
                // arriba es un espejo (invierte los arcos), a los lados un
                // giro de 90° que conserva su sentido de recorrido.
                function px(x, y) {
                    if (dock.atLeft)
                        return glassPath.thick - y;
                    if (dock.atRight)
                        return y;
                    return x;
                }
                function py(x, y) {
                    if (dock.atLeft)
                        return x;
                    if (dock.atRight)
                        return glassPath.len - x;
                    if (dock.atTop)
                        return glassPath.thick - y;
                    return y;
                }
                function inverse(value) {
                    if (!dock.atTop)
                        return value;
                    return value === PathArc.Clockwise
                        ? PathArc.Counterclockwise : PathArc.Clockwise;
                }

                strokeWidth: 0
                strokeColor: "transparent"
                // Superficie del perfil (color base de la parada sólida);
                // en kabuto coincide con Theme.surface.
                fillColor: dock.dockBaseColor

                // Borde del filo intacto: el cuerpo se abre hacia el borde.
                // Solo los dos arcos del filo curvan hacia adentro.
                startX: glassPath.px(0, glassPath.thick)
                startY: glassPath.py(0, glassPath.thick)

                PathLine {
                    x: glassPath.px(glassPath.len, glassPath.thick)
                    y: glassPath.py(glassPath.len, glassPath.thick)
                }

                PathArc {
                    x: glassPath.px(glassPath.len - glassPath.rb, glassPath.thick - glassPath.rb)
                    y: glassPath.py(glassPath.len - glassPath.rb, glassPath.thick - glassPath.rb)
                    radiusX: glassPath.rb
                    radiusY: glassPath.rb
                    direction: glassPath.inverse(PathArc.Clockwise)
                    useLargeArc: false
                }

                PathLine {
                    x: glassPath.px(glassPath.len - glassPath.rb, glassPath.rt)
                    y: glassPath.py(glassPath.len - glassPath.rb, glassPath.rt)
                }

                PathArc {
                    x: glassPath.px(glassPath.len - glassPath.rb - glassPath.rt, 0)
                    y: glassPath.py(glassPath.len - glassPath.rb - glassPath.rt, 0)
                    radiusX: glassPath.rt
                    radiusY: glassPath.rt
                    direction: glassPath.inverse(PathArc.Counterclockwise)
                    useLargeArc: false
                }

                PathLine {
                    x: glassPath.px(glassPath.rb + glassPath.rt, 0)
                    y: glassPath.py(glassPath.rb + glassPath.rt, 0)
                }

                PathArc {
                    x: glassPath.px(glassPath.rb, glassPath.rt)
                    y: glassPath.py(glassPath.rb, glassPath.rt)
                    radiusX: glassPath.rt
                    radiusY: glassPath.rt
                    direction: glassPath.inverse(PathArc.Counterclockwise)
                    useLargeArc: false
                }

                PathLine {
                    x: glassPath.px(glassPath.rb, glassPath.thick - glassPath.rb)
                    y: glassPath.py(glassPath.rb, glassPath.thick - glassPath.rb)
                }

                PathArc {
                    x: glassPath.px(0, glassPath.thick)
                    y: glassPath.py(0, glassPath.thick)
                    radiusX: glassPath.rb
                    radiusY: glassPath.rb
                    direction: glassPath.inverse(PathArc.Clockwise)
                    useLargeArc: false
                }
            }
        }

        // Fondo temático para docks flotantes/integrados o con textura
        // (degradado/halftone). Lo dibuja el MultiEffect como fuente; su
        // geometría es la del cristal con el margen interior del flotante.
        StyledSurface {
            id: dockSurface
            visible: false
            variant: "dock"
            radius: dock.dockSurfaceRadius
            showBorder: true
            x: glass.x + dock.dockSurfaceInset
            y: glass.y + dock.dockSurfaceInsetY
            width: Math.max(0, glass.width - 2 * dock.dockSurfaceInset)
            height: Math.max(0, glass.height - 2 * dock.dockSurfaceInsetY)
        }

        Item {
            id: contentClip
            // El cuerpo se pega al filo; el recorte del revelado entra desde
            // el lado de dentro.
            x: dock.vertical ? (dock.atLeft ? 0 : parent.width - width) : 0
            y: dock.vertical ? 0 : (dock.atTop ? 0 : parent.height - height)
            width: dock.vertical ? Theme.dockHeight : parent.width
            height: dock.vertical ? parent.height : Theme.dockHeight
            clip: true

            Row {
                id: dockRow
                visible: !dock.vertical
                scale: dock.visualScale
                transformOrigin: Item.Center
                anchors.verticalCenter: parent.verticalCenter
                // Centrada en el cristal: el recorte mide dockWidth + el aire
                // de la sombra, y centrar sobre dockWidth dejaba el margen
                // izquierdo pegado y el derecho enorme.
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                // Qt 6 quitó la propiedad `alignment` de las filas: los hijos
                // se quedan arriba, pegados al borde del cristal. La fila ya
                // no los mueve en vertical, así que se centran aquí.
                MusicWidget {
                    id: musicWidget
                    orientationActive: !dock.vertical
                    y: Math.round((dockRow.height - height) / 2)
                    onActivated: dock.openMusicMenu()
                }

                Repeater {
                    id: dockRowRepeater
                    model: dock.dockApps

                    delegate: DockApp {
                        y: Math.round((dockRow.height - height) / 2)
                        app: modelData
                        instanceCount: dock.countFor(modelData)
                        focused: dock.isFocused(modelData)
                        placement: dock.position
                        recolorEnabled: dock.recolorEnabled
                        recolorStrength: dock.recolorStrength
                        onActivated: function(newInstance) {
                            appMenu.close();
                            dock.launch(modelData, newInstance);
                        }
                        onMenuRequested: function(anchor) {
                            dock.openAppMenu(modelData, anchor);
                        }
                        onDragFinished: function(sceneX, sceneY, canceled) {
                            dock.finishAppDrag(modelData, sceneX, sceneY,
                                canceled);
                        }
                    }
                }
            }

            Column {
                id: dockColumn
                visible: dock.vertical
                scale: dock.visualScale
                transformOrigin: Item.Center
                anchors.horizontalCenter: parent.horizontalCenter
                // Centrada en el cristal con el largo plegado (y su aire de
                // sombra): al desplegar, la carátula se queda donde está y la
                // tarjeta sólo crece hacia abajo.
                y: dock.vertical
                    ? Math.round((dock.collapsedLength + 2 * Theme.shadowPad
                        - dock.restContent) / 2)
                    : 0
                spacing: 6

                // En columna no cabe el reproductor entero: sólo la carátula,
                // que se estira con los controles al pasar el puntero.
                MusicWidget {
                    id: musicTile
                    compact: true
                    expanded: dock.musicExpanded
                    orientationActive: dock.vertical
                    x: Math.round((dockColumn.width - width) / 2)
                    onActivated: dock.openMusicMenu()
                }

                Repeater {
                    id: dockColumnRepeater
                    model: dock.dockApps

                    delegate: DockApp {
                        x: Math.round((dockColumn.width - width) / 2)
                        app: modelData
                        instanceCount: dock.countFor(modelData)
                        focused: dock.isFocused(modelData)
                        placement: dock.position
                        recolorEnabled: dock.recolorEnabled
                        recolorStrength: dock.recolorStrength
                        onActivated: function(newInstance) {
                            appMenu.close();
                            dock.launch(modelData, newInstance);
                        }
                        onMenuRequested: function(anchor) {
                            dock.openAppMenu(modelData, anchor);
                        }
                        onDragFinished: function(sceneX, sceneY, canceled) {
                            dock.finishAppDrag(modelData, sceneX, sceneY,
                                canceled);
                        }
                    }
                }
            }
        }
    }

    function animateDockWidth(next) {
        const current = dock.dockWidth;
        widthBounce.stop();
        if (next === current)
            return;
        const grow = next > current;
        const distance = Math.abs(next - current);
        const overshoot = Math.min(16, Math.max(5, Math.round(distance * 0.30)));

        if (grow) {
            widthBounceOut.from = current;
            widthBounceOut.to = next + overshoot;
            widthBounceOut.duration = 130;
            widthBounceBack.from = next + overshoot;
            widthBounceBack.to = next;
            widthBounceBack.duration = 190;
        } else {
            widthBounceOut.from = current;
            widthBounceOut.to = next;
            widthBounceOut.duration = 180;
            widthBounceBack.from = next;
            widthBounceBack.to = next;
            widthBounceBack.duration = 1;
        }

        widthBounce.restart();
    }

    function normalizeId(id) {
        return String(id || "").toLowerCase().replace(/\.desktop$/, "");
    }

    function entryMatchesAppId(entry, id) {
        return DockEntries.matchesAppId(entry, id);
    }

    // El appId de una ventana no siempre coincide con el id del .desktop ni
    // con el nombre del icono. Se busca por id, por heurística y finalmente
    // por StartupWMClass/nombre antes de caer al icono genérico.
    function desktopEntryForAppId(value) {
        const raw = String(value || "");
        if (!raw)
            return null;

        const id = normalizeId(raw);
        if (dock.appEntryCache[id] !== undefined)
            return dock.appEntryCache[id];

        const candidates = [raw, id];
        for (let i = 0; i < candidates.length; ++i) {
            const entry = DesktopEntries.byId(candidates[i]);
            if (entry) {
                dock.appEntryCache[id] = entry;
                return entry;
            }
        }

        const guessed = DesktopEntries.heuristicLookup(raw)
            || DesktopEntries.heuristicLookup(id)
            || DesktopEntries.heuristicLookup(displayName(raw));
        if (guessed) {
            dock.appEntryCache[id] = guessed;
            return guessed;
        }

        const entries = DesktopEntries.applications
            ? DesktopEntries.applications.values
            : [];
        for (let i = 0; i < entries.length; ++i) {
            const entry = entries[i];
            if (entry && DockEntries.matchesAppId(entry, raw)) {
                if (entries.length > 0)
                    dock.appEntryCache[id] = entry;
                return entry;
            }
        }

        if (entries.length > 0)
            dock.appEntryCache[id] = null;
        return null;
    }

    function matchesApp(app, appId) {
        const key = normalizeId(appId);
        if (!key)
            return false;

        const candidates = app.matches || [app.entryId];
        for (let i = 0; i < candidates.length; ++i) {
            if (key === normalizeId(candidates[i]))
                return true;
        }
        return false;
    }

    function appId(app) {
        if (!app)
            return "";
        if (app.focusId)
            return normalizeId(app.focusId);
        if (app.matches && app.matches.length > 0)
            return normalizeId(app.matches[0]);
        return normalizeId(app.entryId || app.key);
    }

    function isPinned(app) {
        const id = appId(app);
        if (!id)
            return false;
        for (let i = 0; i < dock.pinnedApps.length; ++i) {
            if (matchesApp(dock.pinnedApps[i], id))
                return true;
        }
        return false;
    }

    function desktopEntry(app) {
        if (!app)
            return null;
        const value = app.focusId
            || (app.matches && app.matches[0])
            || app.entryId
            || app.key;
        return desktopEntryForAppId(value)
            || DesktopEntries.heuristicLookup(app.name);
    }

    function cleanCommand(command) {
        const result = [];
        for (let i = 0; i < (command || []).length; ++i) {
            const arg = String(command[i]);
            if (arg.indexOf("@@") !== 0)
                result.push(arg);
        }
        return result;
    }

    function matchesFor(app, id) {
        const result = [];
        const candidates = [id, app.focusId, app.entryId]
            .concat(app.matches || []);
        for (let i = 0; i < candidates.length; ++i) {
            const candidate = normalizeId(candidates[i]);
            if (candidate && result.indexOf(candidate) === -1)
                result.push(candidate);
        }
        return result;
    }

    function savePinned(list) {
        pinsAdapter.pinned = list;
        pinsFile.writeAdapter();
    }

    // Reordena las apps ancladas al soltar una app arrastrada. Se usa la
    // posición del puntero frente al centro de cada icono para decidir el
    // índice de inserción, igual en fila horizontal que en columna.
    function finishAppDrag(app, sceneX, sceneY, canceled) {
        if (canceled || !app)
            return;
        let sourceIndex = dock.pinnedApps.indexOf(app);
        if (sourceIndex < 0) {
            const id = dock.appId(app);
            for (let i = 0; i < dock.pinnedApps.length; ++i) {
                if (matchesApp(dock.pinnedApps[i], id)) {
                    sourceIndex = i;
                    break;
                }
            }
        }
        if (sourceIndex < 0)
            return;
        const list = dock.pinnedApps.slice();
        const dragged = list.splice(sourceIndex, 1)[0];
        const repeater = dock.vertical
            ? dockColumnRepeater : dockRowRepeater;
        const container = dock.vertical ? dockColumn : dockRow;
        const point = container.mapFromItem(null, sceneX, sceneY);
        const pointer = dock.vertical ? point.y : point.x;
        let target = 0;
        for (let i = 0; i < dock.pinnedApps.length; ++i) {
            if (i === sourceIndex || !repeater)
                continue;
            const item = repeater.itemAt(i);
            if (!item)
                continue;
            const center = dock.vertical
                ? item.y + item.height / 2
                : item.x + item.width / 2;
            if (pointer > center)
                target++;
        }
        target = Math.max(0, Math.min(list.length, target));
        if (target === sourceIndex)
            return;
        list.splice(target, 0, dragged);
        dock.savePinned(list);
    }

    function pinApp(app) {
        if (!app || isPinned(app))
            return;

        const entry = desktopEntry(app);
        const id = entry ? entry.id : appId(app);
        const command = entry && entry.command && entry.command.length > 0
            ? cleanCommand(entry.command)
            : (app.command || []);
        const newCommand = app.newCommand && app.newCommand.length > 0
            ? app.newCommand
            : command;

        const pinnedApp = {
            key: "pinned:" + id,
            name: entry && entry.name ? entry.name : app.name,
            entryId: entry ? entry.id + ".desktop" : (app.entryId || id + ".desktop"),
            icon: entry && entry.icon ? entry.icon : app.icon,
            matches: matchesFor(app, id),
            command: command,
            newCommand: newCommand,
            pinned: true
        };

        savePinned(dock.pinnedApps.concat([pinnedApp]));
    }

    function unpinApp(app) {
        const id = appId(app);
        if (!id)
            return;
        const next = [];
        for (let i = 0; i < dock.pinnedApps.length; ++i) {
            if (!matchesApp(dock.pinnedApps[i], id))
                next.push(dock.pinnedApps[i]);
        }
        if (next.length !== dock.pinnedApps.length)
            savePinned(next);
    }

    function openAppMenu(app, anchorItem) {
        if (!app || !anchorItem)
            return;
        dock.noteTouchActivity();

        // Segundo clic derecho sobre el mismo icono = cerrar. Si el menú
        // estaba abierto en otra app, se cierra y se abre en la nueva.
        const id = appId(app);
        const openId = appMenu.app ? appId(appMenu.app) : "";
        if (appMenu.opened && id && id === openId) {
            appMenu.close();
            return;
        }

        if (appMenu.opened)
            appMenu.close();
        appMenu.app = app;
        appMenu.entry = desktopEntry(app);
        appMenu.pinned = isPinned(app);
        appMenu.anchorItem = anchorItem;
        Qt.callLater(function() { appMenu.open(); });
    }

    function countFor(app) {
        let count = 0;
        const ids = dock.windowAppIds || [];
        for (let i = 0; i < ids.length; ++i) {
            if (matchesApp(app, ids[i]))
                ++count;
        }
        return count;
    }

    function isFocused(app) {
        return matchesApp(app, dock.activeAppId);
    }

    function displayName(appId) {
        let name = normalizeId(appId);
        if (name.indexOf("org.kde.") === 0)
            name = name.substring(8);
        name = name.replace(/[._-]+/g, " ").trim();
        return name ? name.charAt(0).toUpperCase() + name.slice(1) : appId;
    }

    // Los nombres con los que se puede llamar a una app: id del .desktop,
    // appId de la ventana y clase de arranque. Se pasan todos porque el
    // nombre de la ventana no siempre coincide con el del icono.
    function targetIdsFor(app) {
        const ids = [];
        const candidates = [app.focusId, app.entryId].concat(app.matches || []);
        for (let i = 0; i < candidates.length; ++i) {
            const id = normalizeId(candidates[i]);
            if (id && ids.indexOf(id) === -1)
                ids.push(id);
        }
        return ids;
    }

    // KWin decide qué hacer con la ventana: si está minimizada la restaura, si
    // la app está enfocada la minimiza y si no la enfoca.
    function activateApp(app) {
        const ids = targetIdsFor(app);
        if (ids.length === 0)
            return;

        windowActionProcess.target = ids.join("|");
        windowActionProcess.active = dock.activeAppId;

        // Una acción en curso no se puede cambiar: se cancela y se lanza la
        // nueva, que si no se perdería el clic.
        if (windowActionProcess.running) {
            windowActionProcess.running = false;
            Qt.callLater(function() {
                windowActionProcess.running = true;
            });
            return;
        }

        windowActionProcess.running = true;
    }

    function launch(app, newInstance) {
        dock.noteTouchActivity();
        // Las apps que ya tienen ventanas se enfocan en vez de duplicarse.
        if (app.pinned === false || (!newInstance && countFor(app) > 0)) {
            activateApp(app);
            return;
        }

        const command = newInstance ? app.newCommand : app.command;
        if (command && command.length > 0) {
            // Fuera del cgroup del servicio: si no, systemd mata la app al
            // reiniciar la shell (KillMode=control-group por defecto).
            Quickshell.execDetached(
                ["systemd-run", "--user", "--scope", "--collect"]
                    .concat(command));
            return;
        }

        // Respaldo para apps ancladas sin comando resuelto por DesktopEntries.
        // "gio launch" trata su argumento como una RUTA, no como un id de
        // .desktop, así que con el id pelado busca ./app.desktop en el
        // directorio actual y falla. openapp.sh resuelve el archivo en las
        // rutas de aplicaciones y le pasa la ruta completa.
        if (app.entryId)
            Quickshell.execDetached([dock.openAppScript, app.entryId]);
    }

    // Capa modal a pantalla completa para cerrar el menú al pulsar fuera.
    // El hueco del dock deja pasar los clics a los iconos, igual que la
    // barrera que usa el menú de la bandeja.
    PanelWindow {
        id: menuClickCatcher
        screen: dock.screen
        visible: appMenu.opened
        anchors {
            top: true
            left: true
            right: true
            bottom: true
        }
        exclusiveZone: 0
        focusable: false
        color: "transparent"

        mask: Region {
            x: 0
            y: 0
            width: dock.screen ? dock.screen.width : dock.width
            height: dock.screen ? dock.screen.height : dock.height

            Region {
                x: dock.x + hitArea.x
                y: dock.y + hitArea.y
                width: hitArea.width
                height: hitArea.height
                intersection: Intersection.Subtract
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: appMenu.close()
        }
    }
}
