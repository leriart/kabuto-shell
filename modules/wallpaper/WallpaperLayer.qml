import Quickshell
import Quickshell.Wayland
import QtMultimedia
import QtQuick
import "../../theme"
import "../music"
import "WallpaperLogic.js" as WallpaperLogic

/*
  Capa del fondo propio de Kabuto Shell.

  Es una PanelWindow de layer-shell: en Plasma va en WlrLayer.Bottom y en el
  resto de sesiones en WlrLayer.Background, siempre por encima del wallpaper
  del compositor y por debajo de DesktopVisualizer (Bottom), ventanas, barra
  y dock. No recibe clics ni foco (mask 0×0) y respeta la zona exclusiva con
  exclusiveZone: -2 para no recortarse con barra/dock en ningún factor de
  escala.

  Es el único motor animado y de transiciones en todas las sesiones, también
  en KDE Plasma: renderiza imágenes fijas, GIF y vídeo con dos capas,
  transición solapada de Ax-Less y margen para no enseñar nunca un fondo negro
  entre cambios. En Plasma KWin mapea WlrLayer.Bottom a BelowLayer, por encima
  del escritorio de Plasma (BackgroundLayer -> DesktopLayer), y la superficie
  es transparente sólo para dejar ver la imagen fija de respaldo del plugin org.kabuto.shell.wallpaper
  mientras carga o si esta capa se oculta. El plugin nunca es transparente,
  no decodifica medios y queda debajo como respaldo estático. En niri pinta
  color de tema debajo.

  Renderiza imágenes fijas (Image), GIF animados (AnimatedImage) y vídeo con
  MediaPlayer + VideoOutput de QtMultimedia (sin salida de audio, como el
  resto de fondos de escritorio), con dos capas alternas A/B y fuente propia.
  Los vídeos y GIF se reproducen normalmente desde la copia H.264 ligera que
  prepara el backend (WallpaperSettings.playbackSource), no desde el original
  4K a 60 fps; AnimatedImage sólo se usa si la optimización está apagada o
  falla.
  Todas las pantallas activas animan por defecto (salvo la pausa opcional
  cuando una ventana a pantalla completa cubre esa salida); no se congela
  ninguna pantalla secundaria. La capa inactiva carga el fondo nuevo oculta
  mientras la actual sigue a opacidad 1; cuando la entrante avisa de contenido
  listo se espera un asentamiento de 120 ms (con temporizador de seguridad de
  3000 ms para formatos que nunca avisan) y comienza la transición solapada:
  la capa nueva se coloca encima y entra con OutQuart y zoom 0.97→1.0 OutBack
  mientras la vieja sale debajo con su animación de salida según el spec
  (fundido, zoom 1→1.04 o deslizamiento 0→-0.04), sin dejar nunca las dos
  capas vacías. Al terminar se vacía la capa saliente para soltar su
  decodificador. La primera carga es directa.

  Transiciones: "fade" (fundido Ax-Less con zoom 0.97→1), "zoom" (la nueva
  entra y la vieja hace zoom 1→1.04) y "slide" (la nueva entra desde la
  derecha y la vieja se desplaza 0→-0.04), siempre solapadas. Si el fondo
  cambia durante una carga o transición se encola el último destino y se
  reinicia con seguridad, sin dejar nunca las dos capas vacías.

  Vídeo compartido entre pantallas (Kani): cuando el runtime anuncia
  `video-frame-relay`, esta capa registra sus slots de vídeo en el hub único
  de shell.qml (WallpaperSharedVideo: un decodificador por slot y URL para
  todas las pantallas) y pinta los fotogramas reenviados por VideoFrameRelay
  hacia sus VideoOutput locales (WallpaperSharedRelay, cargado por Loader
  sólo con la capacidad). La pausa por pantalla completa congela su relay sin
  pausar el decodificador compartido mientras otra pantalla siga
  reproduciendo. Sin la capacidad (Quickshell C++) o sin hub, cada capa sigue
  con su propio MediaPlayer local, exactamente como antes.

  Fondo por pantalla: `requestedSource` se resuelve con el nombre de esta
  pantalla (WallpaperSettings.sourceFor(screenName)): su fondo propio si lo
  tiene en perScreen, o el global (playbackSource) en caso contrario.
  Cambiar el fondo de una sola pantalla sólo transiciona esa WallpaperLayer;
  la otra conserva su fuente efectiva (`wallpaperShown`/`playbackSource`
  globales siguen existiendo para compatibilidad del backend de copia
  ligera y del fondo "todas las pantallas").
*/
PanelWindow {
    id: root

    required property var modelData
    // Hub del vídeo compartido (shell.qml, una sola instancia): null en
    // Quickshell C++ o si la capacidad `video-frame-relay` no existe.
    property var sharedVideo: null
    // Pausa la reproducción (vídeo, GIF, Ken Burns) sin ocultar la imagen
    // fija ni destruir la superficie: shell.qml la activa cuando una ventana
    // a pantalla completa cubre este monitor y WallpaperSettings.pauseFullscreen.
    property bool playbackPaused: false
    // Visualizador de audio de fondo: se pinta como hijo de esta misma
    // ventana, por encima de la imagen/vídeo y debajo de ventanas y overlays.
    // Antes era otra PanelWindow en WlrLayer.Bottom y KWin la apilaba bajo
    // esta capa opaca, así que nunca se veía.
    property bool visualizerEnabled: false
    property bool visualizerPaused: false
    property string visualizerStyle: "bars"
    property var visualizerSettings: null

    // Ruta pedida ya normalizada para ESTA pantalla. Para vídeos y GIF con la
    // copia ligera activa, la fuente global (WallpaperSettings.playbackSource)
    // apunta al MP4 H.264 cacheado cuando ya está listo; mientras se prepara
    // o si falla usa el original para que el cambio sea inmediato y conserve
    // la transición. Si esta pantalla tiene fondo propio en perScreen, ése
    // manda (sin copia ligera por pantalla: el original se reproduce tal cual
    // hasta que el global lo sustituya si coincide).
    readonly property string requestedSource: {
        const value = WallpaperSettings.sourceFor(root.screenName);
        return value === undefined || value === null
            ? "" : String(value).trim();
    }
    // Nombre de salida de esta pantalla (eDP-1, DP-1...): clave del mapa
    // perScreen. Sin nombre no hay asignación y se usa la fuente global.
    readonly property string screenName: root.modelData
        && root.modelData.name ? String(root.modelData.name) : ""
    readonly property bool wallpaperShown: WallpaperSettings.enabled
        && root.requestedSource !== ""
        && !WallpaperSettings.externalWeActive
    readonly property bool visualizerShown: visualizerLoader.item !== null
        && visualizerLoader.item.shown
    visible: root.wallpaperShown || root.visualizerShown
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    // En Plasma deja ver la imagen fija de respaldo del plugin mientras
    // carga el motor QML; en niri usa el fondo del tema.
    color: WallpaperSettings.plasmaSession ? "transparent" : Theme.m3Background
    exclusiveZone: -2
    focusable: false
    // En KDE, WlrLayer.Background comparte pila con la ventana del
    // escritorio de Plasma y puede quedar tapada al recargar el wallpaper;
    // Bottom queda por encima del escritorio y por debajo de las ventanas.
    WlrLayershell.layer: WallpaperSettings.plasmaSession
        ? WlrLayer.Bottom : WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // KWin mapea namespaces desconocidos a WindowType::Normal y la superficie
    // puede colapsar en la esquina del Overview; "utility" es un scope
    // reconocido y excluido del WindowHeap (máscara 0), sin ser Notification
    // (KWin 6.7 lo deslizaría con slidingnotifications al mapear); se evita
    // "desktop" por KWin 525792. No cambia capa, anclas ni máscara.
    WlrLayershell.namespace: "utility"

    // Toda la superficie es transparente al puntero.
    mask: Region {
        x: 0
        y: 0
        width: 0
        height: 0
    }

    readonly property bool playbackEnabled: root.wallpaperShown
        && !root.playbackPaused
        && !GameMode.active

    // ── Vídeo compartido entre pantallas (Kani) ──────────────────────────
    // Sólo con la capacidad anunciada: un MediaPlayer por pantalla (hoy dos
    // fds al mismo .mp4) pasa a ser un decodificador por slot en el hub de
    // shell.qml y relays hacia estos VideoOutput locales. Sin capacidad o
    // sin hub, `sharedActive` es false y todo sigue en local. El Loader de
    // WallpaperSharedRelay.qml es el único sitio que toca VideoFrameRelay;
    // inactivo (Quickshell C++) no se parsea ese tipo.
    readonly property bool canShareVideo: Quickshell.hasVersion(
        0, 3, ["video-frame-relay"])
    readonly property bool sharedActive: root.canShareVideo
        && root.sharedVideo !== null
    readonly property string screenId: root.screenName !== ""
        ? root.screenName : "screen"
    // Época del host compartido a la que está suscrito este destino.
    property int sharedEpoch: -1
    // Revisiona registros/demanda para re-evaluar en diferido sin loops.
    property int sharedDemandRevision: 0

    function sharedSlotUrl(index) {
        const layer = index === 0 ? layerA : layerB;
        if (!root.mediaKind(layer.kind) || layer.source === "")
            return "";
        return layer.source;
    }

    function sharedSlotIsFront(index) {
        return index === root.front;
    }

    function sharedSlotDemand(index) {
        // Demanda de esta pantalla para el decodificador compartido: misma
        // decisión que shouldPlayVideo sin el filtro de relay local.
        return root.wallpaperShown
            && root.sharedSlotUrl(index) !== ""
            && root.layerPlaybackAllowed(index);
    }

    function sharedRelayFor(index) {
        const loader = index === 0 ? relayLoaderA : relayLoaderB;
        return loader.item || null;
    }

    function sharedRelayPaused(index) {
        // Congela sólo esta salida (pantalla completa o sin demanda local);
        // el hub decide si el decodificador compartido sigue o se pausa.
        return !root.sharedSlotDemand(index);
    }

    function syncSharedRegistration(index) {
        if (!root.sharedActive)
            return;
        const url = root.sharedSlotUrl(index);
        if (url === "")
            root.sharedVideo.unregisterSlot(root.screenId, index);
        else
            root.sharedVideo.registerSlot(
                root.screenId, index, url, root.sharedSlotIsFront(index));
    }

    function syncSharedSlots() {
        if (!root.sharedActive)
            return;
        root.sharedEpoch = root.sharedVideo.hostEpoch;
        root.syncSharedRegistration(0);
        root.syncSharedRegistration(1);
        root.syncShared();
    }

    function syncSharedDemand() {
        if (!root.sharedActive)
            return;
        root.sharedVideo.setDemand(root.screenId, 0, root.sharedSlotDemand(0));
        root.sharedVideo.setDemand(root.screenId, 1, root.sharedSlotDemand(1));
    }

    // Aplica sinks/pausa de los relays consumidores de esta pantalla.
    // Diferido: nunca en el turno que cambia fuentes (evita perder el
    // priming de un relay recién conectado).
    function syncShared() {
        if (!root.sharedActive)
            return;
        if (root.sharedEpoch !== root.sharedVideo.hostEpoch) {
            root.sharedEpoch = root.sharedVideo.hostEpoch;
            root.syncSharedRegistration(0);
            root.syncSharedRegistration(1);
        }
        const relayA = root.sharedRelayFor(0);
        if (relayA) {
            // Sink del decodificador de la URL de esta capa: con un vídeo
            // distinto por pantalla, cada relay se enlaza a SU reproductor.
            relayA.sourceSink = root.sharedVideo.sinkForSlotUrl
                ? root.sharedVideo.sinkForSlotUrl(0, root.sharedSlotUrl(0))
                : root.sharedVideo.sinkFor(0);
            relayA.targetSink = videoOutA.videoSink;
            relayA.paused = root.sharedRelayPaused(0);
        }
        const relayB = root.sharedRelayFor(1);
        if (relayB) {
            relayB.sourceSink = root.sharedVideo.sinkForSlotUrl
                ? root.sharedVideo.sinkForSlotUrl(1, root.sharedSlotUrl(1))
                : root.sharedVideo.sinkFor(1);
            relayB.targetSink = videoOutB.videoSink;
            relayB.paused = root.sharedRelayPaused(1);
        }
        root.syncSharedDemand();
    }

    function scheduleSharedSync() {
        Qt.callLater(root.syncShared);
    }

    function sharedPlayerFor(index) {
        if (!root.sharedActive)
            return null;
        // Reproductor de la URL de esta capa (no el efectivo del slot): con
        // dos vídeos distintos, el listo/fallo/posición es el de SU
        // decodificador. El atajo por slot queda sólo para el hub antiguo.
        const url = root.sharedSlotUrl(index);
        if (url !== "" && root.sharedVideo.playerForSlotUrl)
            return root.sharedVideo.playerForSlotUrl(index, url);
        return root.sharedVideo.playerFor(index);
    }

    function sharedPlayerFailed(index) {
        const player = root.sharedPlayerFor(index);
        if (!player)
            return false;
        return player.error !== MediaPlayer.NoError
            || player.mediaStatus === MediaPlayer.InvalidMedia;
    }

    function sharedPlayerReady(index) {
        const player = root.sharedPlayerFor(index);
        if (!player)
            return false;
        return player.hasVideo
            || player.playbackState === MediaPlayer.PlayingState;
    }

    function sharedPlayerPosition(index) {
        const player = root.sharedPlayerFor(index);
        if (!player)
            return 0;
        const position = Number(player.position);
        return isFinite(position) && position > 0
            ? Math.round(position) : 0;
    }

    // Mientras la capa entrante carga un medio animado, se congela la frontal
    // también animada en esa misma pantalla: nunca se decodifican dos
    // vídeos/GIF a la vez aquí. Las demás pantallas siguen animando igual.
    readonly property bool frontHeldForLoad: WallpaperLogic.shouldHoldFront(
        root.phase,
        root.frontLayer().kind,
        root.backLayer().kind)

    onFrontHeldForLoadChanged: root.updatePlayback()

    // La pausa por pantalla completa pausa/reanuda vídeo, GIF y Ken Burns sin
    // recargar el medio ni tocar el resto de monitores.
    onPlaybackPausedChanged: {
        root.updatePlayback();
        root.updateKenBurns();
    }

    // El Modo Gaming detiene lo mismo (vídeo, GIF y Ken Burns) sin recargar
    // el medio: al entrar/salir se reaplica la decisión de reproducción.
    onPlaybackEnabledChanged: {
        root.updatePlayback();
        root.updateKenBurns();
    }

    function mediaKind(kind) {
        return kind === "video";
    }

    // Encaje de imágenes/GIF (códigos Qt/Plasma 0..4) y vídeo (0..2; mosaico
    // y centrado caen a ajustar para no recortar el fotograma).
    function imageFillMode(value) {
        const mode = WallpaperLogic.fillModeValue(value);
        if (mode === 0)
            return Image.Stretch;
        if (mode === 1)
            return Image.PreserveAspectFit;
        if (mode === 3)
            return Image.Tile;
        if (mode === 4)
            return Image.Pad;
        return Image.PreserveAspectCrop;
    }

    function videoFillMode(value) {
        const mode = WallpaperLogic.fillModeValue(value);
        if (mode === 0)
            return VideoOutput.Stretch;
        if (mode === 2)
            return VideoOutput.PreserveAspectCrop;
        return VideoOutput.PreserveAspectFit;
    }

    // Decodifica las imágenes fijas al tamaño físico de la pantalla (+ margen
    // para Ken Burns) en vez de cargar un 4K/8K completo por cada monitor; en
    // mosaico/centrado se conserva el tamaño original para no alterar el
    // efecto. Evita cientos de MB con fondos grandes en varias pantallas.
    function imageDecodeAllowed() {
        const mode = WallpaperLogic.fillModeValue(WallpaperSettings.fillMode);
        return mode !== 3 && mode !== 4;
    }

    function imageDecodeWidth() {
        if (!root.imageDecodeAllowed())
            return 0;
        const scale = (typeof ShellLayout !== "undefined"
            && ShellLayout.shellScale > 0) ? ShellLayout.shellScale : 1;
        return Math.ceil(Math.max(1, root.width) * scale * 1.12);
    }

    function imageDecodeHeight() {
        if (!root.imageDecodeAllowed())
            return 0;
        const scale = (typeof ShellLayout !== "undefined"
            && ShellLayout.shellScale > 0) ? ShellLayout.shellScale : 1;
        return Math.ceil(Math.max(1, root.height) * scale * 1.12);
    }

    // "idle", "loading" (capa trasera cargando), "settling" (espera de
    // asentamiento) o "transitioning" (capa nueva entrando sobre la vieja).
    property string phase: "idle"
    property int front: 0
    property string shownSource: ""
    property string incomingSource: ""
    property string stagedSource: ""
    property string pendingTarget: ""
    property int swapToken: 0
    property int swapDuration: 700
    property int incomingScaleEasing: Easing.OutQuart
    // Índice de la capa vieja que se mantiene debajo hasta que la nueva
    // pinte de verdad (GIF grandes tardan más que el timeout de seguridad).
    property int cleanupIndex: -1
    // Posición (ms) que hereda la copia ligera al sustituir al mismo vídeo
    // original ya en reproducción; -1 = sin búsqueda pendiente.
    property int pendingSeekMs: -1

    function frontLayer() {
        return root.front === 0 ? layerA : layerB;
    }

    function backLayer() {
        return root.front === 0 ? layerB : layerA;
    }

    function resetLayer(layer, index) {
        // En modo compartido el decodificador vive en el hub: esta capa sólo
        // retira su registro/demanda; el último fotograma queda en el relay.
        if (root.sharedActive)
            root.sharedVideo.unregisterSlot(root.screenId, index);
        if (index === 0) {
            videoA.pause();
            videoA.stop();
        } else {
            videoB.pause();
            videoB.stop();
        }
        layer.source = "";
        layer.kind = "";
        layer.layerActive = false;
        layer.preloading = false;
        layer.ready = false;
        layer.failed = false;
        layer.kbActive = false;
        layer.kbPaused = false;
        layer.opacity = 0;
        layer.scale = 1;
        layer.slideOffset = 0;
        layer.z = 0;
    }

    function layerPlaybackAllowed(index) {
        const layer = index === 0 ? layerA : layerB;
        return WallpaperLogic.shouldPlayLayer({
            playbackEnabled: root.playbackEnabled,
            kind: layer.kind,
            source: layer.source,
            layerActive: layer.layerActive,
            preloading: layer.preloading,
            frontHeldForLoad: root.frontHeldForLoad,
            isFront: index === root.front
        });
    }

    // En modo compartido cada capa conserva su registro en el hub: url +
    // frontalidad, actualizados en cada cambio de estado de la capa.
    onFrontChanged: {
        root.syncSharedRegistration(0);
        root.syncSharedRegistration(1);
        root.scheduleSharedSync();
    }

    function layerShouldAnimate(index) {
        const layer = index === 0 ? layerA : layerB;
        return layer.kind === "animated" && root.layerPlaybackAllowed(index);
    }

    function shouldPlayVideo(index) {
        const layer = index === 0 ? layerA : layerB;
        return root.mediaKind(layer.kind) && root.layerPlaybackAllowed(index);
    }

    // No se llama play() hasta que el backend ha cargado el medio: pedir
    // reproducción antes de salir de NoMedia/Loading deja VideoOutput vacío o
    // invisible en algunas versiones de QtMultimedia.
    function videoCanPlay(player) {
        return player.source !== ""
            && player.error === MediaPlayer.NoError
            && player.mediaStatus !== MediaPlayer.NoMedia
            && player.mediaStatus !== MediaPlayer.LoadingMedia
            && player.mediaStatus !== MediaPlayer.InvalidMedia;
    }

    function frontVideoPlayer() {
        return root.front === 0 ? videoA : videoB;
    }

    // Si el fondo actual es el original y llega su copia ligera, se guarda la
    // posición del reproductor frontal para que el MP4 cacheado empiece en el
    // mismo punto y la transición no parezca un reinicio. En modo compartido
    // la posición la aporta el player del hub (la capa local no decodifica).
    function captureCacheSwapSeek(target) {
        if (root.frontLayer().kind !== "video")
            return -1;
        if (!WallpaperSettings.isSameWallpaperCacheSwap(root.shownSource, target))
            return -1;
        if (WallpaperLogic.kindFor(target) !== "video")
            return -1;
        const position = root.sharedActive
            ? root.sharedPlayerPosition(root.front)
            : Number(root.frontVideoPlayer() && root.frontVideoPlayer().position);
        return isFinite(position) && position > 0
            ? Math.round(position) : -1;
    }

    function applyPendingSeek(player, index) {
        if (root.pendingSeekMs < 0 || index !== 1 - root.front)
            return;
        if (!player || !player.seekable)
            return;
        const target = root.pendingSeekMs;
        root.pendingSeekMs = -1;
        const duration = Number(player.duration);
        const clamped = isFinite(duration) && duration > 0
            ? Math.min(target, Math.max(0, duration - 250)) : target;
        player.position = clamped;
    }

    function updatePlayback() {
        // Modo compartido: los players locales quedan detenidos; esta capa
        // sólo registra demanda por slot en el hub y congela su relay cuando
        // no demanda. El hub reproduce su decodificador sólo si alguna
        // pantalla demanda (pausa compartida sin demanda, ver hub).
        if (root.sharedActive) {
            if (videoA.playbackState === MediaPlayer.PlayingState)
                videoA.pause();
            if (videoB.playbackState === MediaPlayer.PlayingState)
                videoB.pause();
            root.syncSharedRegistration(0);
            root.syncSharedRegistration(1);
            root.syncSharedDemand();
            root.scheduleSharedSync();
            return;
        }
        if (root.shouldPlayVideo(0) && root.videoCanPlay(videoA)) {
            if (videoA.playbackState !== MediaPlayer.PlayingState)
                videoA.play();
        } else if (videoA.playbackState === MediaPlayer.PlayingState) {
            videoA.pause();
        }
        if (root.shouldPlayVideo(1) && root.videoCanPlay(videoB)) {
            if (videoB.playbackState !== MediaPlayer.PlayingState)
                videoB.play();
        } else if (videoB.playbackState === MediaPlayer.PlayingState) {
            videoB.pause();
        }
    }

    // Una capa de imagen sigue visible aunque su decodificador esté en pausa:
    // la saliente durante el cruce y la retenida hasta cleanupTimer mantienen
    // su Ken Burns (zoom/pan) hasta que se vacía en resetLayer.
    function layerKenBurnsVisible(index, layer) {
        if (layer.source === "" || layer.kind !== "image")
            return false;
        if (layer.layerActive)
            return true;
        if (root.phase === "transitioning" && index === root.front)
            return true;
        return root.cleanupIndex === index;
    }

    function updateKenBurns() {
        const enabled = WallpaperSettings.kenBurns;
        const paused = !root.playbackEnabled;
        layerA.kbActive = enabled
            && root.layerKenBurnsVisible(0, layerA);
        layerB.kbActive = enabled
            && root.layerKenBurnsVisible(1, layerB);
        // Pausar en pantalla completa congela el zoom/pan en su posición en
        // vez de detener la animación (que la reiniciaba a 1.02 al reanudar).
        // Solo se aplica si la animación corre: asignar paused con running=false
        // dispara "setPaused() cannot be used when animation isn't running".
        if (layerA.kbActive)
            layerA.kbPaused = paused;
        if (layerB.kbActive)
            layerB.kbPaused = paused;
    }

    function rendererReady(index) {
        if (index === 0) {
            if (layerA.kind === "image")
                return imageA.status === Image.Ready;
            if (layerA.kind === "animated")
                return animatedA.status === AnimatedImage.Ready;
            if (root.mediaKind(layerA.kind)) {
                if (root.sharedActive) {
                    const sa = root.sharedPlayerFor(0);
                    const ra = root.sharedRelayFor(0);
                    return (sa && (sa.hasVideo || sa.playbackState === MediaPlayer.PlayingState))
                        || (ra && ra.ready);
                }
                return videoA.hasVideo
                    || videoA.playbackState === MediaPlayer.PlayingState;
            }
            return false;
        }
        if (layerB.kind === "image")
            return imageB.status === Image.Ready;
        if (layerB.kind === "animated")
            return animatedB.status === AnimatedImage.Ready;
        if (root.mediaKind(layerB.kind)) {
            if (root.sharedActive) {
                const sb = root.sharedPlayerFor(1);
                const rb = root.sharedRelayFor(1);
                return (sb && (sb.hasVideo || sb.playbackState === MediaPlayer.PlayingState))
                    || (rb && rb.ready);
            }
            return videoB.hasVideo
                || videoB.playbackState === MediaPlayer.PlayingState;
        }
        return false;
    }

    function rendererFailed(index) {
        if (index === 0) {
            if (layerA.kind === "image")
                return imageA.status === Image.Error;
            if (layerA.kind === "animated")
                return animatedA.status === AnimatedImage.Error;
            if (root.mediaKind(layerA.kind)) {
                if (root.sharedActive) {
                    const sa = root.sharedPlayerFor(0);
                    return !!sa && (sa.error !== MediaPlayer.NoError
                        || sa.mediaStatus === MediaPlayer.InvalidMedia);
                }
                return videoA.error !== MediaPlayer.NoError
                    || videoA.mediaStatus === MediaPlayer.InvalidMedia;
            }
            return false;
        }
        if (layerB.kind === "image")
            return imageB.status === Image.Error;
        if (layerB.kind === "animated")
            return animatedB.status === AnimatedImage.Error;
        if (root.mediaKind(layerB.kind)) {
            if (root.sharedActive) {
                const sb = root.sharedPlayerFor(1);
                return !!sb && (sb.error !== MediaPlayer.NoError
                    || sb.mediaStatus === MediaPlayer.InvalidMedia);
            }
            return videoB.error !== MediaPlayer.NoError
                || videoB.mediaStatus === MediaPlayer.InvalidMedia;
        }
        return false;
    }

    function checkLayerReady(index) {
        const layer = index === 0 ? layerA : layerB;
        if (layer.source === "")
            return;
        // En modo compartido el primer fotograma llega por el relay: las
        // señales del hub/relay vuelven a llamar a esta función, que sigue
        // el mismo flujo (idle -> layer.ready, loading -> layerReady).
        // Primera carga directa (sin transición).
        if (root.phase === "idle" && index === root.front
                && layer.source === root.shownSource) {
            if (root.rendererReady(index)) {
                if (!layer.ready)
                    layer.ready = true;
            } else if (root.rendererFailed(index) && !layer.failed) {
                layer.failed = true;
                layer.ready = true;
            }
            return;
        }
        if (root.phase !== "loading" || index !== 1 - root.front)
            return;
        if (layer.source !== root.stagedSource)
            return;
        if (root.rendererReady(index))
            root.layerReady(index);
        else if (root.rendererFailed(index))
            root.layerFailed(index);
    }

    function layerReady(index) {
        if (index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.source === "" || layer.source !== root.stagedSource)
            return;
        if (root.phase !== "loading" && root.phase !== "settling")
            return;
        if (layer.ready)
            return;
        layer.ready = true;
        safetyTimer.stop();
        root.phase = "settling";
        settleTimer.restart();
    }

    function layerFailed(index) {
        if (root.phase !== "loading" || index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.source === "" || layer.source !== root.stagedSource)
            return;
        layer.failed = true;
        // Un archivo corrupto no bloquea la capa: se ve el color de fondo del
        // tema y el usuario puede elegir otro fondo sin reiniciar la shell.
        root.layerReady(index);
    }

    function loadInitial(target) {
        safetyTimer.stop();
        settleTimer.stop();
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
        root.cleanupIndex = -1;
        root.pendingSeekMs = -1;
        root.pendingTarget = "";
        root.incomingSource = "";
        root.stagedSource = "";
        root.front = 0;
        root.resetLayer(layerA, 0);
        root.resetLayer(layerB, 1);
        layerA.kind = WallpaperLogic.kindFor(target);
        layerA.layerActive = true;
        layerA.preloading = false;
        layerA.ready = false;
        layerA.failed = false;
        layerA.opacity = 1;
        layerA.scale = 1;
        layerA.slideOffset = 0;
        layerA.z = 0;
        layerB.z = 0;
        layerA.source = target;
        root.shownSource = target;
        root.phase = "idle";
        root.updatePlayback();
        root.updateKenBurns();
    }

    function startLoading(target) {
        root.restoreHeldLayer();
        const backIndex = 1 - root.front;
        const layer = backIndex === 0 ? layerA : layerB;
        const currentFront = backIndex === 0 ? layerB : layerA;
        safetyTimer.stop();
        settleTimer.stop();
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
        const token = root.swapToken;
        root.cleanupIndex = -1;
        root.pendingSeekMs = root.captureCacheSwapSeek(target);
        root.resetLayer(layer, backIndex);
        currentFront.layerActive = true;
        currentFront.preloading = false;
        currentFront.opacity = 1;
        currentFront.scale = 1;
        currentFront.slideOffset = 0;
        currentFront.z = 0;
        layer.kind = WallpaperLogic.kindFor(target);
        layer.ready = false;
        layer.failed = false;
        layer.layerActive = false;
        layer.preloading = true;
        layer.z = 1;
        const spec = WallpaperLogic.transitionSpec(
            WallpaperSettings.transition, 0.97, 1.0);
        layer.opacity = spec.incoming.opacityFrom;
        layer.scale = spec.incoming.scaleFrom;
        layer.slideOffset = spec.incoming.offsetFrom;
        root.stagedSource = target;
        root.incomingSource = target;
        root.pendingTarget = "";
        root.phase = "loading";
        layer.source = target;
        root.updatePlayback();
        root.updateKenBurns();
        safetyTimer.restart();
        Qt.callLater(function() {
            if (root.swapToken === token)
                root.checkLayerReady(backIndex);
        });
    }

    function cancelLoading() {
        safetyTimer.stop();
        settleTimer.stop();
        root.pendingSeekMs = -1;
        const backIndex = 1 - root.front;
        const layer = backIndex === 0 ? layerA : layerB;
        root.cleanupIndex = -1;
        root.resetLayer(layer, backIndex);
        root.phase = "idle";
        root.stagedSource = "";
        root.incomingSource = "";
        root.pendingTarget = "";
        root.updatePlayback();
        root.updateKenBurns();
    }

    function onSafetyTimeout(token) {
        if (token !== root.swapToken || root.phase !== "loading")
            return;
        const index = 1 - root.front;
        const layer = index === 0 ? layerA : layerB;
        if (layer.source === "" || layer.source !== root.stagedSource)
            return;
        if (root.rendererReady(index)) {
            root.layerReady(index);
            return;
        }
        if (root.rendererFailed(index)) {
            root.layerFailed(index);
            return;
        }
        // Sin fotograma todavía (GIF/vídeo 4K grande): no se enseña una capa
        // vacía ni negra; se rearma la espera con la frontal aún visible.
        safetyTimer.restart();
    }

    function beginTransition() {
        if (root.phase !== "settling" && root.phase !== "loading")
            return;
        const oldIndex = root.front;
        const newIndex = 1 - oldIndex;
        const oldLayer = oldIndex === 0 ? layerA : layerB;
        const newLayer = newIndex === 0 ? layerA : layerB;
        // No se anima una capa sin contenido: se vuelve a esperar con la
        // frontal intacta en lugar de enseñar un fotograma vacío/negro.
        if (!root.rendererReady(newIndex) && !root.rendererFailed(newIndex)
                && !newLayer.failed) {
            settleTimer.stop();
            safetyTimer.stop();
            root.phase = "loading";
            safetyTimer.restart();
            return;
        }
        settleTimer.stop();
        safetyTimer.stop();
        swapWatchdog.stop();
        root.swapToken++;
        root.phase = "transitioning";
        // La vieja se congela (sin decodificar dos vídeos/GIF a la vez) pero
        // sigue visible debajo con su animación de salida hasta vaciarla.
        oldLayer.layerActive = false;
        oldLayer.preloading = false;
        newLayer.layerActive = true;
        newLayer.preloading = false;

        // La capa nueva entra encima y la vieja sale por debajo según el spec
        // (zoom 1→1.04, deslizamiento 0→-0.04 o fundido de opacidad).
        oldLayer.z = 0;
        newLayer.z = 1;
        const spec = WallpaperLogic.transitionSpec(
            WallpaperSettings.transition, 0.97, 1.0);
        root.swapDuration = WallpaperLogic.transitionPhaseDuration(
            WallpaperSettings.transitionMs, 700);
        oldLayer.opacity = spec.outgoing.opacityFrom;
        oldLayer.scale = spec.outgoing.scaleFrom;
        oldLayer.slideOffset = spec.outgoing.offsetFrom;
        newLayer.opacity = spec.incoming.opacityFrom;
        newLayer.scale = spec.incoming.scaleFrom;
        newLayer.slideOffset = spec.incoming.offsetFrom;

        animOldOpacity.target = oldLayer;
        animOldOpacity.from = spec.outgoing.opacityFrom;
        animOldOpacity.to = spec.outgoing.opacityTo;
        animOldScale.target = oldLayer;
        animOldScale.from = spec.outgoing.scaleFrom;
        animOldScale.to = spec.outgoing.scaleTo;
        animOldOffset.target = oldLayer;
        animOldOffset.from = spec.outgoing.offsetFrom;
        animOldOffset.to = spec.outgoing.offsetTo;

        animNewOpacity.target = newLayer;
        animNewOpacity.from = spec.incoming.opacityFrom;
        animNewOpacity.to = spec.incoming.opacityTo;
        animNewScale.target = newLayer;
        animNewScale.from = spec.incoming.scaleFrom;
        animNewScale.to = spec.incoming.scaleTo;
        animNewOffset.target = newLayer;
        animNewOffset.from = spec.incoming.offsetFrom;
        animNewOffset.to = spec.incoming.offsetTo;
        root.incomingScaleEasing = spec.curves.incoming.scale === "OutBack"
            ? Easing.OutBack : Easing.OutQuart;

        root.updatePlayback();
        root.updateKenBurns();
        swapWatchdog.interval = root.swapDuration + 800;
        swapWatchdog.restart();
        swapAnimation.restart();
    }

    function finishTransition() {
        if (root.phase !== "transitioning")
            return;
        safetyTimer.stop();
        settleTimer.stop();
        root.pendingSeekMs = -1;
        swapWatchdog.stop();
        const oldIndex = root.front;
        const newIndex = 1 - oldIndex;
        const oldLayer = oldIndex === 0 ? layerA : layerB;
        const newLayer = newIndex === 0 ? layerA : layerB;
        const shown = newLayer.source;
        const ready = root.rendererReady(newIndex)
            || root.rendererFailed(newIndex) || newLayer.failed;
        if (ready) {
            newLayer.opacity = 1;
            newLayer.scale = 1;
            newLayer.slideOffset = 0;
            newLayer.layerActive = true;
            newLayer.preloading = false;
            newLayer.ready = true;
            root.cleanupIndex = -1;
            // Vaciar la saliente detiene su vídeo/GIF y libera el decodificador.
            root.resetLayer(oldLayer, oldIndex);
            newLayer.z = 0;
        } else {
            // Aún sin fotograma: la entrante queda oculta y la vieja sigue
            // visible (congelada, sin doble decodificación) hasta que
            // cleanupTimer libere la salida cuando la nueva pinte.
            newLayer.opacity = 0;
            newLayer.scale = 1;
            newLayer.slideOffset = 0;
            newLayer.layerActive = true;
            newLayer.preloading = false;
            newLayer.ready = false;
            oldLayer.layerActive = false;
            oldLayer.preloading = false;
            oldLayer.opacity = 1;
            oldLayer.scale = 1;
            oldLayer.slideOffset = 0;
            oldLayer.z = 0;
            newLayer.z = 1;
            root.cleanupIndex = oldIndex;
        }
        root.front = newIndex;
        root.shownSource = shown;
        root.incomingSource = "";
        root.stagedSource = "";
        root.phase = "idle";
        root.updatePlayback();
        root.updateKenBurns();
        root.pendingTarget = "";
        if (root.wallpaperShown
                && root.requestedSource !== root.shownSource)
            root.syncTarget();
    }

    // Si había una saliente retenida debajo de una entrante aún oculta, se
    // devuelve a frontal antes de empezar otra carga para no quedar en negro.
    function restoreHeldLayer() {
        if (root.cleanupIndex < 0)
            return;
        const heldIndex = root.cleanupIndex;
        const heldLayer = heldIndex === 0 ? layerA : layerB;
        const hiddenIndex = 1 - heldIndex;
        const hiddenLayer = hiddenIndex === 0 ? layerA : layerB;
        root.cleanupIndex = -1;
        if (heldLayer.source === "")
            return;
        root.resetLayer(hiddenLayer, hiddenIndex);
        heldLayer.layerActive = true;
        heldLayer.preloading = false;
        heldLayer.opacity = 1;
        heldLayer.scale = 1;
        heldLayer.slideOffset = 0;
        heldLayer.z = 0;
        root.front = heldIndex;
        root.shownSource = heldLayer.source;
        root.pendingTarget = "";
        // La capa recuperada vuelve a ser la frontal activa: reanudar su
        // vídeo/Ken Burns sin esperar a otro cambio de configuración.
        root.updatePlayback();
        root.updateKenBurns();
    }

    function syncTarget() {
        const target = root.wallpaperShown
            ? root.requestedSource : "";
        if (target === "") {
            root.abortAll();
            return;
        }
        if (root.cleanupIndex >= 0) {
            if (root.phase === "idle" && target === root.shownSource)
                return;
            if (root.phase === "idle")
                root.restoreHeldLayer();
        }
        if (root.phase === "transitioning") {
            root.pendingTarget = target === root.incomingSource ? "" : target;
            return;
        }
        if (root.phase === "loading" || root.phase === "settling") {
            if (target === root.stagedSource) {
                root.pendingTarget = "";
                return;
            }
            if (target === root.shownSource) {
                root.cancelLoading();
                return;
            }
            root.startLoading(target);
            return;
        }
        if (root.shownSource === "") {
            root.loadInitial(target);
            return;
        }
        if (target === root.shownSource) {
            root.pendingTarget = "";
            return;
        }
        root.startLoading(target);
    }

    function abortAll() {
        safetyTimer.stop();
        settleTimer.stop();
        root.phase = "idle";
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
        root.cleanupIndex = -1;
        root.pendingSeekMs = -1;
        root.pendingTarget = "";
        root.incomingSource = "";
        root.stagedSource = "";
        root.shownSource = "";
        root.front = 0;
        root.resetLayer(layerA, 0);
        root.resetLayer(layerB, 1);
        root.updatePlayback();
        root.updateKenBurns();
    }

    onVisibleChanged: {
        if (root.visible) {
            root.syncTarget();
            root.updatePlayback();
            root.updateKenBurns();
        } else {
            // Al ocultarse (cambio de pantalla/escritorio o remapeo de la
            // superficie) no se destruye el fondo: sólo se pausa para volver
            // sin parpadeo ni recarga cuando la capa vuelve a ser visible.
            root.updatePlayback();
            root.updateKenBurns();
        }
    }

    onWallpaperShownChanged: {
        if (root.wallpaperShown) {
            root.syncTarget();
            root.updatePlayback();
            root.updateKenBurns();
        } else {
            // La ventana puede seguir mapeada sólo por el visualizador: el
            // fondo externo o apagado no debe quedar tapado por capas viejas.
            root.abortAll();
        }
    }

    Component.onCompleted: {
        root.syncTarget();
        root.updatePlayback();
        root.updateKenBurns();
    }

    // Suscripción a los sinks del hub y a sus señales de estado: el primer
    // fotograma y los errores del decodificador compartido llegan aquí (el
    // player local está detenido y no puede avisar de nada).
    Connections {
        target: root.sharedActive ? root.sharedVideo : null
        function onHostChanged() {
            root.sharedEpoch = root.sharedVideo.hostEpoch;
            root.syncSharedRegistration(0);
            root.syncSharedRegistration(1);
            root.scheduleSharedSync();
        }
        function onDemandChanged() {
            root.scheduleSharedSync();
        }
        function onSlotsChanged() {
            // Nace/muere un reproductor (slot,url): re-enlazar los relays al
            // sink de SU url y re-evaluar listo/fallo de ambas capas.
            root.checkLayerReady(0);
            root.checkLayerReady(1);
            root.scheduleSharedSync();
        }
        function onSourceAChanged() {
            root.checkLayerReady(0);
            root.scheduleSharedSync();
        }
        function onSourceBChanged() {
            root.checkLayerReady(1);
            root.scheduleSharedSync();
        }
    }

    Connections {
        target: WallpaperSettings
        function onEnabledChanged() {
            if (!WallpaperSettings.enabled)
                root.abortAll();
            else
                root.syncTarget();
        }
        function onCurrentChanged() {
            root.syncTarget();
        }
        function onPlaybackSourceChanged() {
            // El original se muestra al instante y, si la copia ligera ya
            // estaba cacheada, en cuanto llega se cambia con la transición
            // normal (o se sustituye la carga en curso sin dejar hueco).
            root.syncTarget();
        }
        function onPerScreenChanged() {
            // Sólo la pantalla afectada transiciona: requestedSource lee la
            // asignación de ESTA pantalla (o vuelve a la global al borrarla)
            // y el syncTarget compara con shownSource, así que si su fuente
            // efectiva no cambió (otra pantalla), no parpadea.
            root.syncTarget();
            root.updatePlayback();
            root.updateKenBurns();
        }
        function onKenBurnsChanged() {
            root.updateKenBurns();
        }
    }

    // ── Capa A ──────────────────────────────────────────────────────────
    Item {
        id: layerA

        anchors.fill: parent
        visible: root.wallpaperShown
        clip: true
        opacity: 0
        scale: 1
        property string source: ""
        property string kind: ""
        property bool layerActive: false
        property bool preloading: false
        property bool ready: false
        property bool failed: false
        property bool kbActive: false
        property bool kbPaused: false
        property real slideOffset: 0
        transform: Translate {
            x: layerA.slideOffset * layerA.width
        }

        Item {
            id: contentA

            anchors.fill: parent
            scale: 1
            transformOrigin: Item.Center
            transform: Translate {
                id: kbTranslateA
                x: 0
                y: 0
            }

            Image {
                id: imageA

                anchors.fill: parent
                visible: layerA.kind === "image"
                source: layerA.kind === "image"
                    ? WallpaperLogic.fileUrl(layerA.source) : ""
                sourceSize.width: root.imageDecodeWidth()
                sourceSize.height: root.imageDecodeHeight()
                fillMode: root.imageFillMode(WallpaperSettings.fillMode)
                asynchronous: true
                // Recortar/ajustar ya decodifica al tamaño físico (+12 %
                // Ken Burns) y no necesita otra cadena de reducción. Mosaico
                // y centrado conservan el original: ahí sí hace falta mipmap
                // para filtrar la miniaturización sin perder calidad.
                mipmap: !root.imageDecodeAllowed()
                cache: false
                smooth: true
                onStatusChanged: {
                    if (layerA.kind !== "image")
                        return;
                    if (status === Image.Ready || status === Image.Error)
                        root.checkLayerReady(0);
                }
            }

            AnimatedImage {
                id: animatedA

                anchors.fill: parent
                visible: layerA.kind === "animated"
                source: layerA.kind === "animated"
                    ? WallpaperLogic.fileUrl(layerA.source) : ""
                fillMode: root.imageFillMode(WallpaperSettings.fillMode)
                asynchronous: true
                cache: false
                smooth: true
                playing: root.layerShouldAnimate(0)
                onStatusChanged: {
                    if (layerA.kind !== "animated")
                        return;
                    if (status === AnimatedImage.Ready
                            || status === AnimatedImage.Error)
                        root.checkLayerReady(0);
                }
            }

            VideoOutput {
                id: videoOutA

                anchors.fill: parent
                visible: root.mediaKind(layerA.kind)
                    && (root.sharedActive
                        ? !root.sharedPlayerFailed(0)
                        : (videoA.error === MediaPlayer.NoError
                           && videoA.mediaStatus !== MediaPlayer.InvalidMedia
                           && videoA.mediaStatus > MediaPlayer.NoMedia))
                fillMode: root.videoFillMode(WallpaperSettings.fillMode)
            }

            MediaPlayer {
                id: videoA

                // En modo compartido este player local no decodifica: el hub
                // es el único decodificador y el relay entrega los frames a
                // videoOutA. Sin fuente local no hay segundo fd al vídeo.
                source: root.sharedActive || !root.mediaKind(layerA.kind)
                    ? "" : WallpaperLogic.fileUrl(layerA.source)
                videoOutput: videoOutA
                audioOutput: null
                autoPlay: false
                loops: MediaPlayer.Infinite
                onSourceChanged: root.updatePlayback()
                onSeekableChanged: root.applyPendingSeek(videoA, 0)
                onMediaStatusChanged: {
                    if (!root.mediaKind(layerA.kind)
                            || layerA.source === "")
                        return;
                    if (mediaStatus === MediaPlayer.InvalidMedia) {
                        if (layerA.source === root.stagedSource) {
                            root.layerFailed(0);
                        } else if (layerA.source === root.shownSource) {
                            layerA.failed = true;
                            layerA.ready = true;
                            root.updatePlayback();
                        }
                        return;
                    }
                    if (mediaStatus === MediaPlayer.LoadedMedia
                            || mediaStatus === MediaPlayer.BufferedMedia
                            || mediaStatus === MediaPlayer.BufferingMedia)
                        root.applyPendingSeek(videoA, 0);
                    root.updatePlayback();
                    if (mediaStatus === MediaPlayer.LoadedMedia
                            || mediaStatus === MediaPlayer.BufferedMedia
                            || mediaStatus === MediaPlayer.BufferingMedia)
                        root.checkLayerReady(0);
                }
                onPlaybackStateChanged: {
                    if (!root.mediaKind(layerA.kind))
                        return;
                    if (playbackState === MediaPlayer.PlayingState) {
                        root.updatePlayback();
                        if (layerA.source !== "")
                            root.checkLayerReady(0);
                    } else if (hasVideo && playbackState === MediaPlayer.StoppedState) {
                        // Si el backend se quedó en Stopped tras cargar, se
                        // reintenta reproducir en el siguiente turno.
                        Qt.callLater(root.updatePlayback);
                    }
                }
                onHasVideoChanged: {
                    if (!hasVideo)
                        return;
                    root.applyPendingSeek(videoA, 0);
                    root.updatePlayback();
                    if (root.mediaKind(layerA.kind)
                            && layerA.source !== "")
                        root.checkLayerReady(0);
                }
                onErrorOccurred: function(error, errorString) {
                    if (error === MediaPlayer.NoError
                            || !root.mediaKind(layerA.kind)
                            || layerA.source === "")
                        return;
                    console.warn("wallpaper: error de medio:",
                        String(errorString || ""));
                    if (layerA.source === root.stagedSource) {
                        root.layerFailed(0);
                    } else if (layerA.source === root.shownSource) {
                        layerA.failed = true;
                        layerA.ready = true;
                        root.updatePlayback();
                    }
                }
            }
        }

        // Ken Burns sólo para imágenes fijas, sobre el contenido interno:
        // no toca la opacidad, escala ni desplazamiento de la capa.
        ParallelAnimation {
            id: kenBurnsA

            running: layerA.kbActive
            paused: layerA.kbPaused
            onStopped: {
                contentA.scale = 1;
                kbTranslateA.x = 0;
                kbTranslateA.y = 0;
            }

            SequentialAnimation {
                loops: Animation.Infinite
                NumberAnimation {
                    target: contentA
                    property: "scale"
                    from: 1.02
                    to: 1.08
                    duration: 16000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: contentA
                    property: "scale"
                    from: 1.08
                    to: 1.02
                    duration: 16000
                    easing.type: Easing.InOutSine
                }
            }
            SequentialAnimation {
                loops: Animation.Infinite
                NumberAnimation {
                    target: kbTranslateA
                    property: "x"
                    from: -root.width * 0.006
                    to: root.width * 0.006
                    duration: 13000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: kbTranslateA
                    property: "x"
                    from: root.width * 0.006
                    to: -root.width * 0.006
                    duration: 13000
                    easing.type: Easing.InOutSine
                }
            }
            SequentialAnimation {
                loops: Animation.Infinite
                NumberAnimation {
                    target: kbTranslateA
                    property: "y"
                    from: -root.height * 0.004
                    to: root.height * 0.004
                    duration: 18000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: kbTranslateA
                    property: "y"
                    from: root.height * 0.004
                    to: -root.height * 0.004
                    duration: 18000
                    easing.type: Easing.InOutSine
                }
            }
        }
    }

    // ── Capa B ──────────────────────────────────────────────────────────
    Item {
        id: layerB

        anchors.fill: parent
        visible: root.wallpaperShown
        clip: true
        opacity: 0
        scale: 1
        property string source: ""
        property string kind: ""
        property bool layerActive: false
        property bool preloading: false
        property bool ready: false
        property bool failed: false
        property bool kbActive: false
        property bool kbPaused: false
        property real slideOffset: 0
        transform: Translate {
            x: layerB.slideOffset * layerB.width
        }

        Item {
            id: contentB

            anchors.fill: parent
            scale: 1
            transformOrigin: Item.Center
            transform: Translate {
                id: kbTranslateB
                x: 0
                y: 0
            }

            Image {
                id: imageB

                anchors.fill: parent
                visible: layerB.kind === "image"
                source: layerB.kind === "image"
                    ? WallpaperLogic.fileUrl(layerB.source) : ""
                sourceSize.width: root.imageDecodeWidth()
                sourceSize.height: root.imageDecodeHeight()
                fillMode: root.imageFillMode(WallpaperSettings.fillMode)
                asynchronous: true
                // Sólo mosaico/centrado reducen el original (ver capa A).
                mipmap: !root.imageDecodeAllowed()
                cache: false
                smooth: true
                onStatusChanged: {
                    if (layerB.kind !== "image")
                        return;
                    if (status === Image.Ready || status === Image.Error)
                        root.checkLayerReady(1);
                }
            }

            AnimatedImage {
                id: animatedB

                anchors.fill: parent
                visible: layerB.kind === "animated"
                source: layerB.kind === "animated"
                    ? WallpaperLogic.fileUrl(layerB.source) : ""
                fillMode: root.imageFillMode(WallpaperSettings.fillMode)
                asynchronous: true
                cache: false
                smooth: true
                playing: root.layerShouldAnimate(1)
                onStatusChanged: {
                    if (layerB.kind !== "animated")
                        return;
                    if (status === AnimatedImage.Ready
                            || status === AnimatedImage.Error)
                        root.checkLayerReady(1);
                }
            }

            VideoOutput {
                id: videoOutB

                anchors.fill: parent
                visible: root.mediaKind(layerB.kind)
                    && (root.sharedActive
                        ? !root.sharedPlayerFailed(1)
                        : (videoB.error === MediaPlayer.NoError
                           && videoB.mediaStatus !== MediaPlayer.InvalidMedia
                           && videoB.mediaStatus > MediaPlayer.NoMedia))
                fillMode: root.videoFillMode(WallpaperSettings.fillMode)
            }

            MediaPlayer {
                id: videoB

                // En modo compartido este player local no decodifica (ver A).
                source: root.sharedActive || !root.mediaKind(layerB.kind)
                    ? "" : WallpaperLogic.fileUrl(layerB.source)
                videoOutput: videoOutB
                audioOutput: null
                autoPlay: false
                loops: MediaPlayer.Infinite
                onSourceChanged: root.updatePlayback()
                onSeekableChanged: root.applyPendingSeek(videoB, 1)
                onMediaStatusChanged: {
                    if (!root.mediaKind(layerB.kind)
                            || layerB.source === "")
                        return;
                    if (mediaStatus === MediaPlayer.InvalidMedia) {
                        if (layerB.source === root.stagedSource) {
                            root.layerFailed(1);
                        } else if (layerB.source === root.shownSource) {
                            layerB.failed = true;
                            layerB.ready = true;
                            root.updatePlayback();
                        }
                        return;
                    }
                    if (mediaStatus === MediaPlayer.LoadedMedia
                            || mediaStatus === MediaPlayer.BufferedMedia
                            || mediaStatus === MediaPlayer.BufferingMedia)
                        root.applyPendingSeek(videoB, 1);
                    root.updatePlayback();
                    if (mediaStatus === MediaPlayer.LoadedMedia
                            || mediaStatus === MediaPlayer.BufferedMedia
                            || mediaStatus === MediaPlayer.BufferingMedia)
                        root.checkLayerReady(1);
                }
                onPlaybackStateChanged: {
                    if (!root.mediaKind(layerB.kind))
                        return;
                    if (playbackState === MediaPlayer.PlayingState) {
                        root.updatePlayback();
                        if (layerB.source !== "")
                            root.checkLayerReady(1);
                    } else if (hasVideo && playbackState === MediaPlayer.StoppedState) {
                        // Si el backend se quedó en Stopped tras cargar, se
                        // reintenta reproducir en el siguiente turno.
                        Qt.callLater(root.updatePlayback);
                    }
                }
                onHasVideoChanged: {
                    if (!hasVideo)
                        return;
                    root.applyPendingSeek(videoB, 1);
                    root.updatePlayback();
                    if (root.mediaKind(layerB.kind)
                            && layerB.source !== "")
                        root.checkLayerReady(1);
                }
                onErrorOccurred: function(error, errorString) {
                    if (error === MediaPlayer.NoError
                            || !root.mediaKind(layerB.kind)
                            || layerB.source === "")
                        return;
                    console.warn("wallpaper: error de medio:",
                        String(errorString || ""));
                    if (layerB.source === root.stagedSource) {
                        root.layerFailed(1);
                    } else if (layerB.source === root.shownSource) {
                        layerB.failed = true;
                        layerB.ready = true;
                        root.updatePlayback();
                    }
                }
            }
        }

        ParallelAnimation {
            id: kenBurnsB

            running: layerB.kbActive
            paused: layerB.kbPaused
            onStopped: {
                contentB.scale = 1;
                kbTranslateB.x = 0;
                kbTranslateB.y = 0;
            }

            SequentialAnimation {
                loops: Animation.Infinite
                NumberAnimation {
                    target: contentB
                    property: "scale"
                    from: 1.02
                    to: 1.08
                    duration: 16000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: contentB
                    property: "scale"
                    from: 1.08
                    to: 1.02
                    duration: 16000
                    easing.type: Easing.InOutSine
                }
            }
            SequentialAnimation {
                loops: Animation.Infinite
                NumberAnimation {
                    target: kbTranslateB
                    property: "x"
                    from: -root.width * 0.006
                    to: root.width * 0.006
                    duration: 13000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: kbTranslateB
                    property: "x"
                    from: root.width * 0.006
                    to: -root.width * 0.006
                    duration: 13000
                    easing.type: Easing.InOutSine
                }
            }
            SequentialAnimation {
                loops: Animation.Infinite
                NumberAnimation {
                    target: kbTranslateB
                    property: "y"
                    from: -root.height * 0.004
                    to: root.height * 0.004
                    duration: 18000
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    target: kbTranslateB
                    property: "y"
                    from: root.height * 0.004
                    to: -root.height * 0.004
                    duration: 18000
                    easing.type: Easing.InOutSine
                }
            }
        }
    }

    // ── Transición solapada tipo Ax-Less: la nueva entra sobre la vieja ──
    ParallelAnimation {
        id: swapAnimation

        onFinished: root.finishTransition()

        // Salida de la capa vieja: zoom/deslizamiento/fundido solapados con
        // la entrada de la nueva, sin pausar su Ken Burns visible.
        NumberAnimation {
            id: animOldOpacity
            property: "opacity"
            duration: root.swapDuration
            easing.type: Easing.OutQuart
        }
        NumberAnimation {
            id: animOldScale
            property: "scale"
            duration: root.swapDuration
            easing.type: Easing.OutQuart
        }
        NumberAnimation {
            id: animOldOffset
            property: "slideOffset"
            duration: root.swapDuration
            easing.type: Easing.OutQuart
        }

        NumberAnimation {
            id: animNewOpacity
            property: "opacity"
            duration: root.swapDuration
            easing.type: Easing.OutQuart
        }
        NumberAnimation {
            id: animNewScale
            property: "scale"
            duration: root.swapDuration
            easing.type: root.incomingScaleEasing
        }
        NumberAnimation {
            id: animNewOffset
            property: "slideOffset"
            duration: root.swapDuration
            easing.type: Easing.OutQuart
        }
    }

    Timer {
        id: cleanupTimer

        interval: 150
        repeat: true
        running: root.cleanupIndex >= 0
        onTriggered: {
            if (root.cleanupIndex < 0)
                return;
            const newIndex = root.front;
            const newLayer = newIndex === 0 ? layerA : layerB;
            if (!root.rendererReady(newIndex)
                    && !root.rendererFailed(newIndex)
                    && !newLayer.failed)
                return;
            const oldIndex = root.cleanupIndex;
            const oldLayer = oldIndex === 0 ? layerA : layerB;
            root.cleanupIndex = -1;
            // La entrante se revela sólo cuando ya pintó de verdad.
            newLayer.opacity = 1;
            newLayer.scale = 1;
            newLayer.slideOffset = 0;
            newLayer.layerActive = true;
            newLayer.preloading = false;
            newLayer.ready = true;
            newLayer.z = 0;
            root.resetLayer(oldLayer, oldIndex);
            root.updatePlayback();
            root.updateKenBurns();
        }
    }

    Timer {
        id: safetyTimer
        interval: 3000
        repeat: false
        onTriggered: root.onSafetyTimeout(root.swapToken)
    }

    Timer {
        id: settleTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (root.phase === "settling")
                root.beginTransition();
        }
    }

    Timer {
        id: swapWatchdog
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.phase === "transitioning")
                root.finishTransition();
        }
    }

    // ── Relays del vídeo compartido (sólo Kani) ─────────────────────────
    // Un relay por destino (slot A/B de esta pantalla): source = sink del
    // hub, sink = VideoOutput local. Cargados sólo con la capacidad; en
    // Quickshell C++ estos Loaders quedan inactivos y nunca parsean el tipo.
    Loader {
        id: relayLoaderA
        active: root.sharedActive
        source: "WallpaperSharedRelay.qml"
        onLoaded: {
            if (item)
                root.scheduleSharedSync();
        }
    }

    Loader {
        id: relayLoaderB
        active: root.sharedActive
        source: "WallpaperSharedRelay.qml"
        onLoaded: {
            if (item)
                root.scheduleSharedSync();
        }
    }

    Connections {
        target: root.sharedRelayFor(0) ? root.sharedRelayFor(0).relayRef : null
        function onFrameForwarded() {
            root.checkLayerReady(0);
            root.scheduleSharedSync();
        }
        function onReadyChanged() {
            root.checkLayerReady(0);
        }
    }

    Connections {
        target: root.sharedRelayFor(1) ? root.sharedRelayFor(1).relayRef : null
        function onFrameForwarded() {
            root.checkLayerReady(1);
            root.scheduleSharedSync();
        }
        function onReadyChanged() {
            root.checkLayerReady(1);
        }
    }

    // ── Visualizador de audio ────────────────────────────────────────────
    // Mismo ventana y misma capa que el fondo, dibujado encima (z: 10 dentro
    // de DesktopVisualizer). Sólo se instancia mientras el usuario lo tiene
    // activado; su ventana (esta) se mantiene mapeada si el fondo también
    // está visible o si el visualizador tiene audio que pintar.
    Loader {
        id: visualizerLoader

        anchors.fill: parent
        z: 10
        active: root.visualizerEnabled
        sourceComponent: Component {
            DesktopVisualizer {
                enabled: root.visualizerEnabled
                paused: root.visualizerPaused
                visualizerStyle: root.visualizerStyle
                settings: root.visualizerSettings
                screen: root.modelData
            }
        }
    }
}
