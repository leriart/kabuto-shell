import Quickshell
import Quickshell.Io
import Quickshell.Wayland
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
import "../../theme/BarDockFusion.js" as BarDockFusion
import "../../theme/TouchGestures.js" as TouchGestures

PanelWindow {
    id: dock

    required property var modelData
    property string activeAppId: ""
    property var windowAppIds: []
    // Ventanas normales con su geometría (las publica ActiveWindowService).
    property var windows: []
    // Ventana a pantalla completa visible en este monitor (la publica
    // ActiveWindowService vía FullscreenPause). En fullscreen ni el dock
    // anclado se queda fijo: se oculta en reposo y se revela al tocar el
    // filo, como el dinámico, y no reserva su franja.
    required property bool fullscreenHere: false
    property var appMenuState: null
    property var secondMenuState: null
    property var trayMenuState: null
    property var workspacesService: null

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

    function openAppsMenu() {
        if (!dock.appMenuState)
            return;
        if (dock.appMenuState.opened) {
            dock.appMenuState.close();
            return;
        }
        if (dock.secondMenuState && dock.secondMenuState.opened)
            dock.secondMenuState.close();
        dock.appMenuState.open(dock.screen, "apps");
    }

    function openQuickMenu() {
        if (!dock.secondMenuState)
            return;
        if (dock.secondMenuState.opened) {
            dock.secondMenuState.close();
            return;
        }
        dock.secondMenuState.open(dock.screen, "rapidas");
    }

    function performSwipe(direction) {
        // Los gestos de deslizamiento son táctiles: un arrastre de ratón no
        // debe abrir menús ni cambiar de escritorio.
        if (!HandheldMode.enabled)
            return false;
        const action = TouchGestures.actionForSwipe(direction);
        if (action === "apps") {
            dock.openAppsMenu();
        } else if (action === "quick") {
            dock.openQuickMenu();
        } else if (action === "workspace-next" || action === "workspace-prev") {
            if (dock.workspacesService
                    && typeof dock.workspacesService.stepWorkspace === "function") {
                dock.workspacesService.stepWorkspace(
                    dock.screen ? dock.screen.name : "",
                    action === "workspace-next" ? 1 : -1);
            }
        }
        return action !== "";
    }

    // Arranque de fábrica. El estado real vive en ~/.config/kabuto/dock.json
    // y esta lista sólo se usa cuando ese archivo todavía no existe.
    readonly property var defaultPinnedApps: DockEntries.defaultPinnedApps()

    readonly property string configHome: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.config";
    }
    readonly property string pinsPath: configHome + "/kabuto/dock.json"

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
            // Preferencias del recolor de iconos; defaults si faltan claves.
            property bool dockRecolor: true
            property real dockRecolorStrength: 1.0
            property string dockIconStyle: "auto"
        }
    }

    // Cuando Quickshell termina de escanear los .desktop (o se instala uno
    // nuevo mientras la shell está activa), las búsquedas en caché pueden
    // haberse quedado vacías: se borran para que se resuelvan de nuevo.
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            dock.appEntryCache = {};
            dock.runningAppsMemo = ({ key: "", pinned: null, value: [] });
        }
    }

    readonly property var pinnedApps: pinsAdapter.pinned || []
    property var appEntryCache: ({})

    // Apps con ventanas abiertas que no están ancladas. Se agrupan por
    // appId para que varias ventanas de la misma app ocupen un solo icono.
    // La clave+referencia evita devolver un array nuevo (y reconstruir los
    // Repeaters) cuando el servicio repite el mismo estado.
    property var runningAppsMemo: ({ key: "", pinned: null, value: [] })
    readonly property var runningApps: {
        const ids = dock.windowAppIds || [];
        const pinned = dock.pinnedApps || [];
        const rows = dock.windows || [];
        const memo = dock.runningAppsMemo;
        const key = JSON.stringify(ids) + "|" + windowsSignature(rows);
        if (memo.key === key && memo.pinned === pinned)
            return memo.value;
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
            if (!hasUsableWindowRow(raw, entry, rows))
                continue;
            const entryId = entry
                ? normalizeId(entry.id) : "";
            if (entryId && seen["entry:" + entryId])
                continue;
            const commands = entryCommands(entry);
            seen[id] = true;
            if (entryId)
                seen["entry:" + entryId] = true;
            result.push({
                key: "running:" + (entryId || id),
                name: entry && entry.name ? entry.name : displayName(raw),
                entryId: entry
                    ? entry.id + ".desktop"
                    : (raw.endsWith(".desktop") ? raw : raw + ".desktop"),
                icon: entry && entry.icon ? entry.icon : raw,
                iconCandidates: DockEntries.iconCandidates(entry, raw),
                focusId: id,
                matches: [raw],
                command: commands.command,
                newCommand: commands.newCommand,
                pinned: false
            });
        }

        memo.key = key;
        memo.pinned = pinned;
        memo.value = result;
        return result;
    }

    property var dockAppsMemo: ({ pinned: null, running: null, value: [] })
    readonly property var dockApps: {
        const pinned = dock.pinnedApps;
        const running = dock.runningApps;
        const memo = dock.dockAppsMemo;
        if (memo.pinned === pinned && memo.running === running)
            return memo.value;
        const value = pinned.concat(running);
        memo.pinned = pinned;
        memo.running = running;
        memo.value = value;
        return value;
    }

    Process {
        id: windowActionProcess
        running: false
        property string target: ""
        property string active: ""

        command: [
            "kabuto-wm", "window-action",
            windowActionProcess.active,
            windowActionProcess.target
        ]
    }

    Process {
        id: closeAppProcess
        running: false
        property string target: ""

        command: ["kabuto-wm", "close-app", closeAppProcess.target]
    }

    // Cada orientación vive en su propio Loader con su Repeater y su
    // MusicWidget: sólo se instancia la activa (y ninguna cuando el dock está
    // integrado en la barra, que dibuja su propio IntegratedDock).
    readonly property var dockRowItem: dockRowLoader.item
    readonly property var dockColumnItem: dockColumnLoader.item
    readonly property var rowRepeater: dockRowLoader.item
        ? dockRowLoader.item.repeater : null
    readonly property var columnRepeater: dockColumnLoader.item
        ? dockColumnLoader.item.repeater : null
    readonly property var noMusicTile: ({
        hovering: false,
        height: 0,
        cardHeight: 42
    })
    readonly property var musicTile: dockColumnLoader.item
        ? dockColumnLoader.item.music : noMusicTile

    // Largo del contenido por su eje: la fila de siempre o la columna nueva.
    readonly property int contentLength: dock.vertical
        ? (dockColumnItem ? dockColumnItem.implicitHeight : 0)
        : (dockRowItem ? dockRowItem.implicitWidth : 0)
    // Aire compacto entre el contenido y el borde visible del dock: mismo
    // criterio que las formas Contenida/Píldora de la barra (8 px). El ancho
    // visible es siempre contenido escalado + 2 rellenos; ni el aire de la
    // sombra ni la forma elegida cambian el tamaño del plástico.
    readonly property int dockPad: 8
    // El labio clásico del dock (default sin corte) recorta los laterales
    // del cuerpo con `Theme.radiusTop`; sólo ese modo necesita el margen
    // extra para que el contenido no se asome. Flotante e integrado usan el
    // relleno compacto de 8 px sin espacios sobrantes.
    readonly property bool dockHasLip:
        Theme.dockVariant === "default" && !Theme.cutCorners
    readonly property int dockLipClearance:
        dock.dockHasLip ? Theme.radiusTop : 0
    readonly property int dockEdgePad: dock.dockPad + dock.dockLipClearance
    readonly property int maxFloatingLift: 10

    // Escala elegida en Barra y dock (compacto/normal/grande) y ajuste
    // automático para que el contenido nunca se salga del monitor.
    readonly property real userScale: DockFit.normalizeScale(pinsAdapter.dockScale)
    readonly property real availableLength: DockFit.availableLength(
        dock.screen ? dock.screen.width : 1920,
        dock.screen ? dock.screen.height : 1080,
        dock.vertical, Theme.shadowPad)
    readonly property real contentRoom: Math.max(1,
        dock.availableLength - 2 * dock.dockEdgePad)
    readonly property real visualScale: DockFit.visualScale(
        dock.contentLength, dock.contentRoom, dock.userScale)

    // En columna, el contenido sin los botones desplegados: el cristal se
    // calcula con esto para que su borde superior no se mueva al desplegar (si
    // se moviera, el puntero perdería la carátula y el despliegue parpadearía).
    readonly property int restContent: dock.vertical
        ? (dockColumnItem ? dockColumnItem.implicitHeight : 0)
            - musicTile.height + musicTile.cardHeight
        : 0
    readonly property int collapsedLength: Math.max(
        2 * dock.dockEdgePad,
        Math.round(dock.restContent * dock.visualScale) + 2 * dock.dockEdgePad)

    readonly property int targetWidth: Math.min(
        Math.round(dock.availableLength),
        Math.max(
            2 * dock.dockEdgePad,
            Math.round(dock.contentLength * dock.visualScale)
                + 2 * dock.dockEdgePad))
    property int dockWidth: 2 * dockEdgePad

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

    // Visible y renderizable: tras terminar la animación de repliegue, el
    // dock auto-oculto o integrado no mantiene animaciones, shaders de tinte
    // ni refrescos de música.
    property bool settledHidden: false
    readonly property bool renderActive: dock.visible
        && !dock.integratedIntoBar && !dock.settledHidden

    onTargetWidthChanged: {
        if (!widthReady || !dock.renderActive) {
            widthBounce.stop();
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

    // Lienzo de la ventana: siempre el mismo grosor para todas las formas.
    // Incluye el aire de la sombra y el hueco máximo del dock flotante, de
    // modo que cambiar de forma en caliente no redimensiona la superficie.
    readonly property int monitorWidth: dock.screen ? dock.screen.width : 1920
    readonly property int monitorHeight: dock.screen ? dock.screen.height : 1080
    readonly property int dockWindowThickness:
        Theme.dockHeight + Theme.shadowPad + dock.maxFloatingLift
    readonly property int dockWindowWidth:
        dock.vertical ? dock.dockWindowThickness : dock.monitorWidth
    readonly property int dockWindowHeight:
        dock.vertical ? dock.monitorHeight : dock.dockWindowThickness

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
    readonly property real dockSurfaceOpacity: dock.dockSurfaceStyle
        && dock.dockSurfaceStyle.opacity !== undefined
        ? Number(dock.dockSurfaceStyle.opacity) : 1
    readonly property bool classicDock:
        Theme.dockVariant === "default" && dock.dockSurfaceKind === "solid"
        && dock.dockSurfaceOpacity >= 0.999 && !Theme.cutCorners
    readonly property bool floatingDock: Theme.dockVariant === "floating"
    // Píldora: dock flotante con radio de cápsula (altura/2) y mayor lift.
    readonly property bool pillDock: Theme.dockVariant === "pill"
    // Integrado: pegado al filo, sin labio, con su propia banda (borde y
    // esquinas del lado de pantalla rectas). Es distinto del default con
    // labio tanto en perfiles sólidos como con degradado/halftone.
    readonly property bool integratedDock: Theme.dockVariant === "integrated"
    // Banda/Bisel: pegado al filo a ancho completo, con el lado de pantalla
    // recto y esquinas interiores con radio/chaflán propio; distinto del
    // integrado, que abraza el contenido.
    readonly property bool bezelDock: Theme.dockVariant === "bezel"
    readonly property bool edgeFlushDock: dock.integratedDock || dock.bezelDock
    // Labio para default con superficies no clásicas (degradado/halftone o
    // corte): StyledSurface redibuja la silueta cóncava; con cutCorners el
    // chaflán manda sobre el labio.
    readonly property bool dockLipSurface:
        Theme.dockVariant === "default" && !dock.classicDock
    // El dock flotante se separa del filo lo que pide el perfil, sin encoger
    // la superficie ni cambiar su largo total: el tamaño lo pone el contenido.
    // La píldora usa el hueco máximo para distinguirse como isla flotante.
    readonly property int floatingLift: dock.bezelDock ? 0
        : (dock.pillDock ? dock.maxFloatingLift
            : (dock.floatingDock
                ? Math.max(4, Math.min(dock.maxFloatingLift,
                    Number(Theme.dockStyle.margin) || 4))
                : 0))
    // El cuerpo visible ya ocupa todo el largo y grosor calculados; el aire
    // de la sombra queda fuera. Se conservan estas propiedades con 0 para no
    // recortar la superficie ni descentrar el contenido (contrato de formas).
    readonly property int dockSurfaceInset: 0
    readonly property int dockSurfaceInsetY: 0
    readonly property int dockSurfaceRadius: {
        if (Theme.roundness === 0)
            return 0;
        if (dock.pillDock)
            return Math.round(Theme.dockHeight / 2);
        if (dock.floatingDock)
            return Math.min(Theme.dockHeight / 2, Theme.radius + 4);
        if (dock.bezelDock)
            return Math.min(Math.round(Theme.dockHeight / 2), Theme.radiusLarge);
        if (dock.integratedDock)
            return Math.min(Theme.radius, 12);
        return Theme.radius;
    }
    // Integrado y banda se pegan al filo: su superficie se alarga justo la
    // esquina que queda fuera de la ventana/monitor para que las esquinas del
    // lado de la pantalla queden rectas y las interiores conserven
    // radio/chaflán.
    readonly property int dockEdgeOverhang: dock.integratedDock || dock.bezelDock
        ? (Theme.cutCorners ? Theme.chamfer : dock.dockSurfaceRadius)
        : 0
    readonly property int dockSurfaceOverhangLeft:
        dock.edgeFlushDock && dock.atLeft ? dock.dockEdgeOverhang : 0
    readonly property int dockSurfaceOverhangRight:
        dock.edgeFlushDock && dock.atRight ? dock.dockEdgeOverhang : 0
    readonly property int dockSurfaceOverhangTop:
        dock.edgeFlushDock && dock.atTop ? dock.dockEdgeOverhang : 0
    readonly property int dockSurfaceOverhangBottom:
        dock.edgeFlushDock && dock.atBottom ? dock.dockEdgeOverhang : 0
    // La banda ocupa todo el eje largo del monitor; el frame conserva el
    // tamaño del contenido para centrarlo y la superficie lo desborda.
    readonly property int bezelSurfaceX: dock.bezelDock && !dock.vertical
        ? -Math.round((dock.dockWindowWidth - dock.dockWidth) / 2) : 0
    readonly property int bezelSurfaceY: dock.bezelDock && dock.vertical
        ? -Math.round((dock.dockWindowHeight - dock.collapsedLength) / 2) : 0
    // Integrado y banda llevan siempre al menos el borde fino del perfil; así
    // se distinguen también cuando el chaflán global iguala siluetas
    // redondeadas.
    readonly property int dockSurfaceBorderWidth: {
        if (!dock.integratedDock && !dock.bezelDock)
            return -1;
        const border = dock.dockSurfaceStyle && dock.dockSurfaceStyle.border
            ? dock.dockSurfaceStyle.border : null;
        const width = border ? Number(border.width) : 0;
        return Math.max(1, isFinite(width) ? Math.round(width) : 0);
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
    // La revelación actual vino de un toque/deslizamiento en el filo: el
    // hover sintético del dedo no debe acortar touchRevealHold.
    property bool touchRevealActive: false
    // Hay un dedo/lápiz pulsado dentro del dock; el capturador exterior
    // espera a que se levante para no cortar el gesto en curso.
    property bool touchDown: false
    // Hay una app del dock arrastrándose: el recorte del cristal se abre
    // para que el icono que sigue al puntero no quede cortado.
    property bool draggingApp: false
    // Franja del notch que el capturador de toque exterior no debe tapar.
    readonly property int notchOverlayWidth:
        HandheldMode.enabled && HandheldMode.loaded
            ? HandheldMode.notchMetrics(Theme.barHeight, Theme.dockHeight,
                HandheldMode.dockScale).width + Math.max(8,
                Math.round(Theme.barHeight * 0.2)) + Theme.shadowPad + 10
            : 0
    // Expuesto como propiedad para las MouseArea de la raíz y de hitArea.
    property var touchHide: touchHideTimer

    readonly property bool dockPinned: pinsAdapter.dockPinned === true
    readonly property bool recolorEnabled: pinsAdapter.dockRecolor !== false
    readonly property real recolorStrength: {
        const value = Number(pinsAdapter.dockRecolorStrength);
        return isFinite(value) ? Math.max(0.2, Math.min(1.0, value)) : 1.0;
    }
    readonly property string recolorStyle:
        normalizeRecolorStyle(pinsAdapter.dockIconStyle)

    // Con un menú abierto el dock no se esconde, aunque el ratón salga de él
    // o el dedo deje de tocarlo. `secondMenuState` puede ser null (dock sin
    // menú secundario cableado).
    readonly property bool menuOpen: appMenu.opened || appMenu.closing
        || (dock.appMenuState !== null
            && (dock.appMenuState.opened || dock.appMenuState.closing))
        || (dock.secondMenuState !== null
            && (dock.secondMenuState.opened
                || dock.secondMenuState.closing))

    // En columna la tarjeta del reproductor se estira al pasar el puntero y
    // en táctil queda desplegada para poder pulsar sus controles sin hover.
    readonly property bool musicExpanded: dock.vertical
        && (musicTile.hovering || HandheldMode.enabled)

    // Origen de la ventana dentro de su monitor (en Wayland layer-shell
    // Window.x/y no refleja la posición real en pantalla).
    readonly property int monitorWidthValue:
        dock.screen ? dock.screen.width : 0
    readonly property int monitorHeightValue:
        dock.screen ? dock.screen.height : 0
    readonly property int windowOriginX: dock.vertical
        ? (dock.atLeft ? 0
            : Math.max(0, dock.monitorWidthValue - dock.width)) : 0
    readonly property int windowOriginY: dock.vertical
        ? 0
        : (dock.atTop ? 0
            : Math.max(0, dock.monitorHeightValue - dock.height))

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

    // Al cerrar el menú con el puntero aún encima, el ratón vuelve a regirse
    // por la gracia corta; sólo una revelación táctil real usa la espera
    // larga de touchHide. Si el menú se abrió con ratón, hideGrace recoge el
    // dock al salir del área.
    onMenuOpenChanged: {
        if (dock.menuOpen) {
            touchHide.stop();
            hideGrace.stop();
            return;
        }
        if (dock.touchRevealActive) {
            if (!dockHover.hovered)
                touchHide.restart();
            return;
        }
        if (!dockHover.hovered && dock.pointerOnDock)
            hideGrace.restart();
    }

    // En fullscreen el dock anclado pierde su fijo (ver smartState): la
    // reserva, la proximidad y el revelado táctil se evalúan como dinámico.
    readonly property bool pinnedHere: dock.dockPinned && !dock.fullscreenHere
    readonly property string pointerSmartState:
        DockSmartHide.stateFor(dock.pinnedHere, dock.pointerOnDock)
    readonly property var proximityMetrics: ({
        position: dock.position,
        screenName: dock.screen ? dock.screen.name : "",
        screenWidth: dock.monitorWidth,
        screenHeight: dock.monitorHeight,
        // Usar el largo estable: el ancho animado del rebote no debe
        // recalcular anyWindowNear en cada fotograma.
        dockLength: dock.targetWidth,
        // El flotante vive separado del filo: cubrir grosor + hueco ajusta la
        // zona de proximidad a su cuerpo real.
        dockThickness: Theme.dockHeight + dock.floatingLift,
        shadowPad: Theme.shadowPad,
        shellScale: ShellLayout.shellScale
    })
    // Sólo cuenta la geometría real publicada: windowAppIds también incluye
    // apps minimizadas o sin geometría y no debe ocultar el dock por sí solo.
    readonly property bool windowNear: dock.pinnedHere ? false
        : DockSmartHide.anyWindowNear(dock.proximityMetrics, dock.windows, Theme.smartHideMargin)
    // En modo dinámico sin ventana cercana el dock se queda visible también
    // después de un toque; sólo se aparta si una ventana invade su zona o el
    // puntero lo está usando. Así coincide con el modo dodge-windows.
    // En fullscreen manda la regla de smartStateFor: sin puntero ni toque
    // encima queda oculto aunque esté anclado (no se ve en reposo sobre el
    // juego y ocupa su Loaders sin pintar).
    readonly property string smartState:
        DockSmartHide.smartStateFor(dock.pinnedHere, dock.pointerOnDock,
            dock.windowNear, dock.fullscreenHere)

    // Al entrar en fullscreen el dock anclado deja de estar fijo: se
    // repliega como el dinámico (con su animación y su asentamiento) y
    // deja de pedir frames al dejar el puntero; sin este impulso
    // smartState no caería hasta el siguiente cambio de puntero.
    onFullscreenHereChanged: {
        if (dock.fullscreenHere) {
            if (!dock.menuOpen && !dockHover.hovered && !dock.touchRevealActive)
                dock.pointerOnDock = false;
        } else if (dock.pointerOnDock && !dockHover.hovered) {
            dock.noteTouchActivity();
        }
    }

    onSmartStateChanged: {
        if (dock.smartState !== "hidden") {
            dock.settledHidden = false;
            hiddenSettle.stop();
        } else {
            hiddenSettle.restart();
        }
    }

    Timer {
        id: hiddenSettle
        interval: Theme.dur + 40
        onTriggered: dock.settledHidden = dock.smartState === "hidden"
    }

    // Cuando barra y dock comparten borde, el dock se dibuja dentro de la
    // barra (misma línea) y esta ventana independiente no se mapea.
    readonly property bool integratedIntoBar:
        BarDockFusion.sameEdge(ShellLayout.effectiveBarPosition, dock.position,
            Theme.dockVariant, ShellLayout.mareaActive)
        && ShellLayout.barAndDockFused(dock.screen)
    onIntegratedIntoBarChanged: {
        if (dock.integratedIntoBar && appMenu.opened)
            appMenu.close();
    }

    // Medidas que usa la librería de estados: la ventana completa (grosor fijo
    // con sombra y hueco) y la superficie visible real (sin shadowPad).
    readonly property var metrics: ({
        surfaceWidth: dock.dockWindowWidth,
        surfaceHeight: dock.dockWindowHeight,
        // Largo a lo largo del borde y grosor hacia dentro: la librería ya
        // razona en estos términos para los cuatro bordes.
        dockLength: dock.dockWidth,
        dockThickness: Theme.dockHeight,
        shadowPad: Theme.shadowPad,
        hotEdge: HandheldMode.enabled
            ? Theme.touchHotEdge : Theme.dockHotEdge,
        // La reserva del anclado incluye el hueco del flotante.
        bottomGap: dock.floatingLift,
        // El compositor reserva en píxeles nativos (ver coordinateScale).
        shellScale: ShellLayout.shellScale,
        position: dock.position
    })
    // Posición vertical de la superficie en columna, centrada con el alto
    // plegado y acotada para que la tarjeta desplegada no se recorte.
    readonly property int verticalSurfaceY: dock.vertical
        ? DockFit.verticalPosition(dock.dockWindowHeight,
            dock.collapsedLength, dock.dockWidth)
        : 0
    // Rectángulo de la superficie visible en coordenadas de la ventana.
    readonly property var bodyWindowRect: ({
        x: dock.vertical
            ? (dock.atLeft
                ? dock.floatingLift
                : dock.dockWindowWidth - Theme.dockHeight - dock.floatingLift)
            : Math.round((dock.dockWindowWidth - dock.dockWidth) / 2),
        y: dock.vertical
            ? dock.verticalSurfaceY
            : (dock.atTop
                ? dock.floatingLift
                : dock.dockWindowHeight - Theme.dockHeight - dock.floatingLift),
        width: dock.vertical ? Theme.dockHeight : dock.dockWidth,
        height: dock.vertical ? dock.dockWidth : Theme.dockHeight
    })
    readonly property var smartMaskRect:
        DockSmartHide.maskRect(dock.smartState, dock.metrics)
    // La librería centra el cuerpo pegado al filo y no conoce ni el hueco del
    // flotante ni el ancla superior de la columna expandida. Se parte de
    // maskRect y se traslada sólo lo justo para cubrir la superficie real;
    // oculta, la franja caliente se queda siempre en el filo de la pantalla.
    readonly property var maskRect: {
        const base = dock.smartMaskRect;
        if (dock.smartState === "hidden") {
            // La banda oculta deja su franja sensible a lo largo de todo el
            // filo, igual que la superficie completa que ocupa al revelarse.
            if (dock.bezelDock) {
                if (dock.vertical) {
                    return {
                        x: base.x,
                        y: 0,
                        width: base.width,
                        height: dock.dockWindowHeight
                    };
                }
                return {
                    x: 0,
                    y: base.y,
                    width: dock.dockWindowWidth,
                    height: base.height
                };
            }
            const shiftY = dock.vertical
                ? dock.bodyWindowRect.y
                    - Math.round((dock.dockWindowHeight - dock.dockWidth) / 2)
                : 0;
            return {
                x: base.x,
                y: base.y + shiftY,
                width: base.width,
                height: base.height
            };
        }
        const body = dock.bodyWindowRect;
        // La banda visible cubre todo el ancho/alto del monitor en su franja
        // pegada al filo; el contenido sigue centrado en el cuerpo.
        if (dock.bezelDock) {
            if (dock.vertical) {
                return {
                    x: dock.atLeft ? 0 : body.x,
                    y: 0,
                    width: dock.atLeft
                        ? body.x + body.width
                        : dock.dockWindowWidth - body.x,
                    height: dock.dockWindowHeight
                };
            }
            return {
                x: 0,
                y: dock.atTop ? 0 : body.y,
                width: dock.dockWindowWidth,
                height: dock.atTop
                    ? body.y + body.height
                    : dock.dockWindowHeight - body.y
            };
        }
        // Incluye el puente hasta el filo para que el puntero/gesto no salga
        // de la máscara al cruzar el hueco de un dock flotante.
        if (dock.vertical) {
            return {
                x: dock.atLeft ? 0 : body.x,
                y: body.y,
                width: dock.atLeft
                    ? body.x + body.width
                    : dock.dockWindowWidth - body.x,
                height: base.height
            };
        }
        return {
            x: body.x,
            y: dock.atTop ? 0 : body.y,
            width: base.width,
            height: dock.atTop
                ? body.y + body.height
                : dock.dockWindowHeight - body.y
        };
    }

    // Horizontal: la ventana cruza toda la pantalla y sólo ocupa el grosor.
    // Vertical: al revés, ocupa el grosor de ancho y cruza toda la altura.
    anchors {
        top: dock.atTop || dock.vertical
        bottom: dock.atBottom || dock.vertical
        left: dock.atLeft || !dock.vertical
        right: dock.atRight || !dock.vertical
    }

    // La ventana llega al filo real de la pantalla: el hueco de la isla
    // flotante lo aplica el frame por dentro (floatingLift). Así la franja
    // sensible del dock oculto queda en el borde de la pantalla y la máscara
    // no se desplaza ni tapa la ventana contigua.
    implicitWidth: dock.dockWindowWidth
    implicitHeight: dock.dockWindowHeight
    // Igual que la barra: espera a display.json para no reservar una franja
    // con el estado por defecto si el dock guardado está oculto/anclado.
    visible: ShellLayout.loaded && !dock.integratedIntoBar
    // Recogido el dock queda fuera de pantalla y con opacidad 0, pero la
    // superficie sigue mapeada para el canto caliente. Sin este gate, una
    // actualización de fondo (foco de ventana activa, etc.) pide un frame que
    // KWin ya no presenta: la swapchain Vulkan agota sus imágenes y
    // vkAcquireNextImageKHR bloquea el hilo GUI para siempre.
    updatesEnabled: dock.renderActive
    exclusiveZone: dock.integratedIntoBar ? 0
        : DockSmartHide.exclusiveZone(dock.pinnedHere, dock.metrics)
    color: "transparent"
    // Scope reconocido por KWin (scopeToType): como panel Dock evita que
    // Overview lo trate como ventana Normal y arrastre su miniatura a la
    // esquina superior izquierda; se oculta a la par que la barra. En niri
    // es sólo un identificador de capa. Overlay: queda por encima de las
    // ventanas activas a pantalla completa (ActiveLayer en KWin); el scope
    // "dock" conserva el tipo Dock, la zona exclusiva y la exclusión de Overview.
    WlrLayershell.namespace: "dock"
    WlrLayershell.layer: WlrLayer.Overlay
    // El dock es cromo de la shell: no debe convertirse en ventana activa.
    focusable: false

    mask: Region { item: hitArea }


    Item {
        id: hitArea
        readonly property var rect: dock.maskRect
        x: rect.x
        y: rect.y
        width: rect.width
        height: rect.height

        // Toque en el filo o en el fondo del dock: lo revela y lo mantiene
        // unos segundos para poder pulsar sus iconos en táctil, donde no
        // existe hover de ratón.
        MouseArea {
            id: revealArea
            property real pressX: 0
            property real pressY: 0
            property bool wasRevealed: false
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onPressed: function(mouse) {
                revealArea.pressX = mouse.x;
                revealArea.pressY = mouse.y;
                revealArea.wasRevealed = dock.pinnedHere
                    || dock.smartState !== "hidden";
                dock.touchHide.stop();
                hideGrace.stop();
                // Sólo un toque/deslizamiento táctil entra en espera táctil;
                // el clic del ratón lo gobierna el hover de `dockHover`. Un
                // dock anclado no necesita revelación táctil ni capturador
                // (en fullscreen, pinnedHere es false y sí la necesita).
                if (!dock.pinnedHere && !dockHover.hovered)
                    dock.touchRevealActive = true;
                dock.pointerOnDock = true;
            }
            onReleased: function(mouse) {
                if (HandheldMode.enabled) {
                    const dir = TouchGestures.direction(revealArea.pressX,
                        revealArea.pressY, mouse.x, mouse.y,
                        Theme.touchSwipeThreshold);
                    if (dir && revealArea.wasRevealed)
                        dock.performSwipe(dir);
                }
                dock.noteTouchActivity();
            }
            onCanceled: dock.noteTouchActivity()
            onClicked: {}
        }
    }

    // Cualquier toque dentro del dock (también sobre iconos o el reproductor)
    // renueva la espera táctil. Es pasivo para no robar el clic a los hijos.
    PointHandler {
        acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Pen
        onActiveChanged: {
            dock.touchDown = active;
            if (active)
                dock.noteTouchInteraction();
        }
    }

    // El ratón al borde inferior devuelve el dock y, mientras esté encima,
    // lo mantiene revelado. El handler vive en la raíz de la ventana y no
    // dentro de hitArea porque es pasivo: los MouseArea de los iconos de
    // apps y de los botones multimedia se quedan con el hover, y un handler
    // hermano de hitArea dejaría de verlo y escondería el dock en pleno uso.
    HoverHandler {
        id: dockHover
        // En modo touch no debe quedar hover pegado del dedo, pero un ratón
        // o trackpad conectado sí revela y mantiene el dock como en escritorio.
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onHoveredChanged: {
            if (hovered) {
                hideGrace.stop();
                // Si la revelación vino del filo táctil, manda su espera; el
                // ratón no la pisa al entrar.
                if (!dock.touchRevealActive) {
                    touchHide.stop();
                    dock.pointerOnDock = true;
                }
            } else if (dock.touchRevealActive) {
                dock.noteTouchActivity();
            } else if (!dock.menuOpen) {
                hideGrace.restart();
            }
        }
    }

    // Margen antes de volver a apartar el dock: si el ratón va hacia la
    // barra, no debe esconderse por el camino.
    Timer {
        id: hideGrace
        interval: Theme.dockHideGrace
        onTriggered: if (!dock.menuOpen && !dockHover.hovered
                && !dock.touchRevealActive && !dock.touchDown
                && !revealArea.pressed)
            dock.pointerOnDock = false
    }

    // Tras un toque, el dock sigue disponible para pulsar sus apps y se
    // retira cuando pasa el tiempo (salvo hover o menú abierto).
    Timer {
        id: touchHideTimer
        interval: Theme.touchRevealHold
        onTriggered: {
            // Una revelación táctil suelta el puntero al agotar la espera;
            // el estado inteligente decide después si sigue visible (sin
            // ventana cerca) o se aparta (con una ventana en su zona). Si el
            // ratón sigue encima, manda el hover y no se recoge.
            if (!dock.menuOpen && !dockHover.hovered) {
                dock.pointerOnDock = false;
                dock.touchRevealActive = false;
            }
        }
    }

    function dismissTouchReveal() {
        if (dock.pinnedHere)
            return;
        dock.touchHide.stop();
        hideGrace.stop();
        dock.pointerOnDock = false;
        dock.touchRevealActive = false;
    }

    function noteTouchActivity() {
        if (dock.menuOpen)
            return;
        dock.touchHide.stop();
        dock.touchHide.restart();
    }

    // Cualquier toque en el dock (aunque sea sobre un icono o el reproductor)
    // marca la revelación como táctil para que el capturador exterior y la
    // espera puedan recogerlo después.
    function noteTouchInteraction() {
        hideGrace.stop();
        if (!dock.pinnedHere) {
            dock.touchRevealActive = true;
            dock.pointerOnDock = true;
        }
        dock.noteTouchActivity();
    }

    DockMenu {
        id: appMenu
        menuState: dock.trayMenuState
        // La burbuja se abre hacia dentro de la pantalla desde el borde
        // donde esté el dock.
        placement: dock.position

        onPinRequested: dock.pinApp(appMenu.app)
        onUnpinRequested: dock.unpinApp(appMenu.app)
        onMovePrevRequested: dock.movePinnedBy(appMenu.app, -1)
        onMoveNextRequested: dock.movePinnedBy(appMenu.app, 1)
        onNewWindowRequested: dock.launch(appMenu.app, true)
        onCloseRequested: dock.closeApp(appMenu.app)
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
        settledHidden = dock.smartState === "hidden";
    }

    Behavior on reveal {
        NumberAnimation {
            duration: ShellLayout.mareaSwitching ? Theme.dur : 460
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: frame
        readonly property int hideOffset:
            DockSmartHide.dockOffset(dock.smartState, dock.metrics)
                + Math.round((1 - dock.reveal) * dock.dockWindowThickness)
        // En columna el dock se centra con el alto plegado; al desplegar la
        // tarjeta de música crece hacia abajo y, si no cabe, se sube lo justo
        // para no quedar recortado por el borde inferior de la pantalla.
        readonly property int verticalCenteredY: dock.vertical
            ? Math.round((parent.height - dock.collapsedLength) / 2)
            : 0
        readonly property int verticalSurfaceY: dock.vertical
            ? DockFit.clampVertical(verticalCenteredY, parent.height,
                dock.dockWidth)
            : 0

        // La superficie visible mide siempre el contenido escalado más el
        // relleno compacto, igual para las tres formas. El flotante sólo se
        // separa del filo (floatingLift) y el ocultado la desliza fuera de
        // pantalla. En columna el alto crece con el despliegue: el borde
        // superior se ancla al largo plegado para que la carátula no se mueva.
        x: dock.vertical
            ? (dock.atLeft
                ? dock.floatingLift - hideOffset
                : parent.width - width + hideOffset - dock.floatingLift)
            : Math.round((parent.width - width) / 2)
        y: dock.vertical
            ? verticalSurfaceY
            : (dock.atTop
                ? dock.floatingLift - hideOffset
                : parent.height - height + hideOffset - dock.floatingLift)
        width: dock.vertical ? Theme.dockHeight : dock.dockWidth
        height: dock.vertical ? dock.dockWidth : Theme.dockHeight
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

        // Sombra solo para la silueta clásica (glass, visible). Las demás
        // formas viven en StyledSurface con su propia capa de sombra.
        MultiEffect {
            id: elevation
            source: glass
            visible: dock.classicDock && dock.renderActive
            x: glass.x
            y: glass.y
            width: glass.width
            height: glass.height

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
                : (dock.atRight ? -Theme.shadowOffsetY : Theme.shadowOffsetX)
            shadowVerticalOffset: dock.atTop
                ? Theme.shadowOffsetY
                : (dock.atBottom ? -Theme.shadowOffsetY : Theme.shadowOffsetX)
        }

        Shape {
            id: glass
            // El cristal clásico queda para los perfiles de dock "default"
            // con superficie sólida; el resto usa StyledSurface.
            visible: dock.classicDock && dock.renderActive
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
                fillColor: Qt.alpha(dock.dockBaseColor, Theme.shellOpacity)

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
        // (degradado/halftone). Visible con la sombra en su propia capa: no
        // depende de rasterizar un item oculto (Canvas incluido) como fuente
        // de un MultiEffect externo. Su geometría es la del cuerpo visible.
        StyledSurface {
            id: dockSurface
            visible: !dock.classicDock && dock.renderActive
            variant: "dock"
            backgroundOpacity: Theme.shellOpacity
            radius: dock.dockSurfaceRadius
            showBorder: true
            borderWidth: dock.dockSurfaceBorderWidth
            lip: dock.dockLipSurface
            lipSide: dock.position
            x: (dock.bezelDock && !dock.vertical ? dock.bezelSurfaceX : glass.x)
                + dock.dockSurfaceInset - dock.dockSurfaceOverhangLeft
            y: (dock.bezelDock && dock.vertical ? dock.bezelSurfaceY : glass.y)
                + dock.dockSurfaceInsetY - dock.dockSurfaceOverhangTop
            width: Math.max(0, (dock.bezelDock && !dock.vertical
                    ? dock.monitorWidth : glass.width)
                - 2 * dock.dockSurfaceInset
                + dock.dockSurfaceOverhangLeft + dock.dockSurfaceOverhangRight)
            height: Math.max(0, (dock.bezelDock && dock.vertical
                    ? dock.monitorHeight : glass.height)
                - 2 * dock.dockSurfaceInsetY
                + dock.dockSurfaceOverhangTop + dock.dockSurfaceOverhangBottom)
            layer.enabled: !dock.classicDock && dock.renderActive
            layer.effect: MultiEffect {
                blurMax: 32
                shadowEnabled: Theme.shadowOpacity > 0
                shadowColor: Theme.shadowColor
                shadowOpacity: Theme.shadowOpacity
                shadowBlur: Theme.shadowBlur
                shadowHorizontalOffset: dock.atLeft
                    ? Theme.shadowOffsetY
                    : (dock.atRight ? -Theme.shadowOffsetY : Theme.shadowOffsetX)
                shadowVerticalOffset: dock.atTop
                    ? Theme.shadowOffsetY
                    : (dock.atBottom ? -Theme.shadowOffsetY : Theme.shadowOffsetX)
            }
        }

        Item {
            id: contentClip
            // El contenido se centra en la superficie visible (no en el aire
            // de la sombra): los iconos finales quedan a dockPad del borde y no
            // se recortan con las esquinas.
            x: 0
            y: 0
            width: dock.vertical ? Theme.dockHeight : parent.width
            height: dock.vertical ? parent.height : Theme.dockHeight
            clip: !dock.draggingApp

            Loader {
                id: dockRowLoader
                active: !dock.vertical && !dock.integratedIntoBar
                visible: !dock.vertical
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: parent.horizontalCenter
                width: item ? item.implicitWidth : 0
                height: item ? item.implicitHeight : 0
                sourceComponent: Component {
                    Row {
                        id: dockRow
                        readonly property var repeater: dockRowRepeater
                        scale: dock.visualScale
                        transformOrigin: Item.Center
                        // Centrada en la superficie visible: el dock mide el
                        // contenido escalado más el relleno compacto por ambos lados.
                        spacing: 6

                        // Qt 6 quitó la propiedad `alignment` de las filas: los hijos
                        // se quedan arriba, pegados al borde del cristal. La fila ya
                        // no los mueve en vertical, así que se centran aquí.
                        MusicWidget {
                            id: musicWidget
                            orientationActive: !dock.vertical
                            dockActive: dock.renderActive
                            swipeEnabled: true
                            y: Math.round((dockRow.height - height) / 2)
                            onActivated: dock.openMusicMenu()
                            onSwipeRequested: function(direction) {
                                dock.performSwipe(direction);
                            }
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
                                dockActive: dock.renderActive
                                recolorEnabled: dock.recolorEnabled
                                recolorStrength: dock.recolorStrength
                                recolorStyle: dock.recolorStyle
                                swipeEnabled: true
                                suppressTooltip: appMenu.opened
                                onSwipeRequested: function(direction) {
                                    dock.performSwipe(direction);
                                }
                                onActivated: function(newInstance) {
                                    appMenu.close();
                                    dock.launch(modelData, newInstance);
                                }
                                onMenuRequested: function(anchor) {
                                    dock.openAppMenu(modelData, anchor);
                                }
                                onDragStarted: dock.draggingApp = true
                                onDragFinished: function(sceneX, sceneY, canceled) {
                                    dock.draggingApp = false;
                                    dock.finishAppDrag(modelData, sceneX, sceneY,
                                        canceled);
                                }
                            }
                        }
                    }
                }
            }

            Loader {
                id: dockColumnLoader
                active: dock.vertical && !dock.integratedIntoBar
                visible: dock.vertical
                anchors.horizontalCenter: parent.horizontalCenter
                // El borde superior se ancla al hueco visible del dock (no al
                // centro de la columna natural): al desplegar los controles la
                // carátula se queda quieta también con la escala del dock.
                y: dock.vertical ? dock.dockEdgePad : 0
                width: item ? item.implicitWidth : 0
                height: item ? item.implicitHeight : 0
                sourceComponent: Component {
                    Column {
                        id: dockColumn
                        readonly property var repeater: dockColumnRepeater
                        readonly property var music: columnMusicTile
                        scale: dock.visualScale
                        transformOrigin: Item.Top
                        spacing: 6

                        // En columna no cabe el reproductor entero: sólo la carátula,
                        // que se estira con los controles al pasar el puntero.
                        MusicWidget {
                            id: columnMusicTile
                            compact: true
                            expanded: dock.musicExpanded
                            orientationActive: dock.vertical
                            dockActive: dock.renderActive
                            swipeEnabled: true
                            x: Math.round((dockColumn.width - width) / 2)
                            onActivated: dock.openMusicMenu()
                            onSwipeRequested: function(direction) {
                                dock.performSwipe(direction);
                            }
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
                                dockActive: dock.renderActive
                                recolorEnabled: dock.recolorEnabled
                                recolorStrength: dock.recolorStrength
                                recolorStyle: dock.recolorStyle
                                swipeEnabled: true
                                suppressTooltip: appMenu.opened
                                onSwipeRequested: function(direction) {
                                    dock.performSwipe(direction);
                                }
                                onActivated: function(newInstance) {
                                    appMenu.close();
                                    dock.launch(modelData, newInstance);
                                }
                                onMenuRequested: function(anchor) {
                                    dock.openAppMenu(modelData, anchor);
                                }
                                onDragStarted: dock.draggingApp = true
                                onDragFinished: function(sceneX, sceneY, canceled) {
                                    dock.draggingApp = false;
                                    dock.finishAppDrag(modelData, sceneX, sceneY,
                                        canceled);
                                }
                            }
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

    function normalizeRecolorStyle(value) {
        const key = String(value || "").trim().toLowerCase();
        if (key === "tint" || key === "duotone" || key === "mono"
                || key === "glow" || key === "original")
            return key;
        return "auto";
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
        // Mismo emparejamiento rico que usa la resolución de iconos: dominios,
        // separadores y StartupWMClass (p. ej. org.prismlauncher.PrismLauncher
        // contra prism_launcher.desktop).
        const entry = desktopEntry(app);
        return !!(entry && DockEntries.matchesAppId(entry, key));
    }

    // Fila de ventana que representa una app abierta de verdad. Una ventana
    // oculta en el escritorio actual y no minimizada (fantasma de bandeja)
    // no debe mantener el punto encendido ni bloquear el lanzamiento.
    function windowRowUsable(row) {
        if (!row || typeof row !== "object")
            return false;
        if (row.deleted === true)
            return false;
        if (row.hidden === true && row.minimized !== true
                && row.visible !== false && row.onCurrentDesktop !== false)
            return false;
        return true;
    }

    function windowsSignature(rows) {
        const list = rows || [];
        const parts = [];
        for (let i = 0; i < list.length; ++i) {
            const row = list[i] || {};
            parts.push(String(row.appId || "") + ":"
                + (row.minimized === true ? "m" : "")
                + (row.hidden === true ? "h" : "")
                + (row.visible === false ? "v" : "")
                + (row.onCurrentDesktop === false ? "d" : ""));
        }
        return parts.join(";");
    }

    function entryCommands(entry) {
        const command = entry && entry.command
            ? cleanCommand(entry.command) : [];
        let newCommand = [];
        const actions = entry && entry.actions ? entry.actions : [];
        for (let i = 0; i < actions.length; ++i) {
            const action = actions[i];
            if (action && action.id === "new-window" && action.command
                    && action.command.length > 0) {
                newCommand = cleanCommand(action.command);
                break;
            }
        }
        if (newCommand.length === 0)
            newCommand = command;
        return { command: command, newCommand: newCommand };
    }

    function hasUsableWindowRow(raw, entry, rows) {
        const list = rows || dock.windows || [];
        const probe = {
            focusId: normalizeId(raw),
            entryId: entry ? entry.id + ".desktop" : raw,
            matches: [raw]
        };
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!windowRowUsable(row))
                continue;
            if (matchesApp(probe, row.appId)
                    || (entry && DockEntries.matchesAppId(entry, row.appId)))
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
            ? dock.columnRepeater : dock.rowRepeater;
        const container = dock.vertical ? dock.dockColumnItem : dock.dockRowItem;
        if (!container)
            return;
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
        const idx = pinnedIndexOf(app);
        appMenu.app = app;
        appMenu.entry = desktopEntry(app);
        appMenu.pinned = idx >= 0;
        appMenu.running = dock.countFor(app) > 0;
        appMenu.canMovePrev = idx > 0;
        appMenu.canMoveNext = idx >= 0 && idx < dock.pinnedApps.length - 1;
        appMenu.anchorItem = anchorItem;
        Qt.callLater(function() { appMenu.open(); });
    }

    function pinnedIndexOf(app) {
        const id = appId(app);
        if (!id)
            return -1;
        for (let i = 0; i < dock.pinnedApps.length; ++i) {
            if (matchesApp(dock.pinnedApps[i], id))
                return i;
        }
        return -1;
    }

    function movePinnedApp(fromIndex, toIndex) {
        const total = dock.pinnedApps.length;
        if (fromIndex < 0 || fromIndex >= total)
            return;
        const clamped = Math.max(0, Math.min(total - 1, toIndex));
        if (fromIndex === clamped)
            return;
        const next = dock.pinnedApps.slice();
        const moved = next.splice(fromIndex, 1)[0];
        next.splice(clamped, 0, moved);
        savePinned(next);
    }

    function movePinnedBy(app, delta) {
        const idx = pinnedIndexOf(app);
        if (idx < 0)
            return;
        movePinnedApp(idx, idx + delta);
    }

    function countFor(app) {
        let count = 0;
        const rows = dock.windows || [];
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i];
            if (windowRowUsable(row) && matchesApp(app, row.appId))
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
        const entry = desktopEntry(app);
        const candidates = [app.focusId, app.entryId]
            .concat(app.matches || []);
        if (entry) {
            candidates.push(entry.id);
            candidates.push(entry.id + ".desktop");
            if (entry.startupClass)
                candidates.push(entry.startupClass);
        }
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

    // Cierra todas las ventanas normales de la app (acción «Cerrar app»).
    function closeApp(app) {
        const ids = targetIdsFor(app);
        if (ids.length === 0)
            return;
        closeAppProcess.target = ids.join("|");
        if (closeAppProcess.running) {
            closeAppProcess.running = false;
            Qt.callLater(function() {
                closeAppProcess.running = true;
            });
            return;
        }
        closeAppProcess.running = true;
    }

    function launch(app, newInstance) {
        dock.noteTouchActivity();
        // Las apps que ya tienen ventanas se enfocan en vez de duplicarse.
        // Si el estado quedó rancio (sin ninguna ventana real en dock.windows)
        // o se pide otra ventana, se lanza la app en vez de llamar a KWin
        // para que no haga nada.
        if (!newInstance && countFor(app) > 0) {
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
        // directorio actual y falla. kabuto-wm open-app resuelve el archivo
        // en las rutas de aplicaciones y le pasa la ruta completa.
        if (app.entryId)
            Quickshell.execDetached(["kabuto-wm", "open-app", app.entryId]);
    }

    // Capa modal a pantalla completa para cerrar el menú al pulsar fuera.
    // El hueco del dock deja pasar los clics a los iconos, igual que la
    // barrera que usa el menú de la bandeja.
    PanelWindow {
        id: menuClickCatcher
        screen: dock.screen
        // Sólo para recoger la revelación táctil al tocar fuera. Con el menú
        // abierto NO se mapea: el PopupWindow es un xdg_popup hijo del dock y
        // esta capa Overlay quedaría por encima, comiéndose sus clics (las
        // opciones del menú no responderían). El popup se cierra solo al
        // pulsar fuera mediante su grab de foco y onClosed.
        visible: dock.visible && !dock.pinnedHere && dock.touchRevealActive
            && dock.pointerOnDock && !dock.menuOpen
            && !dock.touchDown && !revealArea.pressed
        anchors {
            top: true
            left: true
            right: true
            bottom: true
        }
        exclusiveZone: 0
        focusable: false
        color: "transparent"
        // Superficie modal de la shell, no un panel: KWin la excluye del
        // WindowHeap de Overview con el scope "utility" y no la hace pasar
        // por ventana Normal ni por Notification (slidingnotifications).
        // Overlay para recibir también el toque sobre ventanas a pantalla
        // completa; deja fuera el dock y la franja del notch.
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "utility"

        mask: Region {
            x: 0
            y: 0
            width: dock.screen ? dock.screen.width : dock.width
            height: dock.screen ? dock.screen.height : dock.height

            Region {
                x: dock.windowOriginX + hitArea.x
                y: dock.windowOriginY + hitArea.y
                width: hitArea.width
                height: hitArea.height
                intersection: Intersection.Subtract
            }

            Region {
                x: HandheldMode.side === "left"
                    ? 0
                    : (dock.screen ? dock.screen.width : dock.width)
                        - dock.notchOverlayWidth
                y: 0
                width: dock.notchOverlayWidth
                height: dock.notchOverlayWidth > 0
                    ? (dock.screen ? dock.screen.height : dock.height) : 0
                intersection: Intersection.Subtract
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: {
                VirtualKeyboard.hide();
                dock.dismissTouchReveal();
            }
        }

        // El dedo real puede no sintetizarse a ratón en esta superficie;
        // sin esto, tocar fuera no recoge el dock. Pasivo: no roba el
        // clic a la ventana bajo el capturador (el MouseArea manda).
        PointHandler {
            acceptedDevices: PointerDevice.TouchScreen | PointerDevice.Pen
            onActiveChanged: {
                if (active) {
                    VirtualKeyboard.hide();
                    dock.dismissTouchReveal();
                }
            }
        }
    }
}
