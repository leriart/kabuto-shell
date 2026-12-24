import Quickshell
import Quickshell.Wayland
import QtMultimedia
import QtQuick
import "../../theme"
import "WallpaperLogic.js" as WallpaperLogic

/*
  Capa del fondo propio de Kabuto Shell.

  Es una PanelWindow de layer-shell en WlrLayer.Background: queda por encima
  del wallpaper del compositor y por debajo de DesktopVisualizer (Bottom),
  ventanas, barra y dock. No recibe clics ni foco (mask 0×0) y respeta la
  zona exclusiva con exclusiveZone: -2 para no recortarse con barra/dock en
  ningún factor de escala.

  Renderiza imágenes fijas, GIF animados y vídeos con dos capas alternas A/B:
  la inactiva carga el fondo nuevo a opacidad 0, espera a que esté listo
  (con temporizador de seguridad de 3000 ms) y luego la transición anima a la
  vez opacidad, escala y desplazamiento. Al terminar se vacía la capa vieja
  para soltar su decodificador. La primera carga es directa, sin transición.

  Transiciones: "fade" (fundido), "zoom" (escala nueva 0.97→1 y leve zoom en
  la vieja) y "slide" (desplazamiento horizontal suave). Si el fondo cambia
  durante una carga o transición se encola el último destino y se reinicia con
  seguridad, sin dejar nunca las dos capas vacías.
*/
PanelWindow {
    id: root

    required property var modelData

    visible: WallpaperSettings.enabled && WallpaperSettings.current !== ""
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    color: Theme.m3Background
    exclusiveZone: -2
    focusable: false
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Toda la superficie es transparente al puntero.
    mask: Region {
        x: 0
        y: 0
        width: 0
        height: 0
    }

    readonly property bool playbackEnabled: root.visible
        && WallpaperSettings.enabled
        && WallpaperSettings.current !== ""

    // "idle", "loading" (capa trasera cargando) o "transitioning".
    property string state: "idle"
    property int front: 0
    property string shownSource: ""
    property string incomingSource: ""
    property string stagedSource: ""
    property string pendingTarget: ""
    property int swapToken: 0
    property int swapDuration: 700

    function frontLayer() {
        return root.front === 0 ? layerA : layerB;
    }

    function backLayer() {
        return root.front === 0 ? layerB : layerA;
    }

    function resetLayer(layer, index) {
        if (index === 0)
            videoPlayerA.pause();
        else
            videoPlayerB.pause();
        layer.source = "";
        layer.kind = "";
        layer.layerActive = false;
        layer.preloading = false;
        layer.ready = false;
        layer.failed = false;
        layer.kbActive = false;
        layer.opacity = 0;
        layer.scale = 1;
        layer.slideOffset = 0;
    }

    function updatePlayback() {
        const active = root.playbackEnabled;
        const aPlaying = active && layerA.source !== ""
            && (layerA.layerActive || layerA.preloading);
        const bPlaying = active && layerB.source !== ""
            && (layerB.layerActive || layerB.preloading);
        if (layerA.kind === "video" && aPlaying)
            videoPlayerA.play();
        else
            videoPlayerA.pause();
        if (layerB.kind === "video" && bPlaying)
            videoPlayerB.play();
        else
            videoPlayerB.pause();
    }

    function updateKenBurns() {
        const enabled = WallpaperSettings.kenBurns && root.playbackEnabled;
        layerA.kbActive = enabled && layerA.kind === "image"
            && layerA.layerActive && layerA.source !== "";
        layerB.kbActive = enabled && layerB.kind === "image"
            && layerB.layerActive && layerB.source !== "";
    }

    function rendererReady(index) {
        if (index === 0) {
            if (layerA.kind === "image")
                return imageA.status === Image.Ready;
            if (layerA.kind === "animated")
                return animatedA.status === AnimatedImage.Ready;
            if (layerA.kind === "video")
                return videoPlayerA.mediaStatus === MediaPlayer.LoadedMedia
                    || videoPlayerA.mediaStatus === MediaPlayer.BufferedMedia;
            return false;
        }
        if (layerB.kind === "image")
            return imageB.status === Image.Ready;
        if (layerB.kind === "animated")
            return animatedB.status === AnimatedImage.Ready;
        if (layerB.kind === "video")
            return videoPlayerB.mediaStatus === MediaPlayer.LoadedMedia
                || videoPlayerB.mediaStatus === MediaPlayer.BufferedMedia;
        return false;
    }

    function rendererFailed(index) {
        if (index === 0) {
            if (layerA.kind === "image")
                return imageA.status === Image.Error;
            if (layerA.kind === "animated")
                return animatedA.status === AnimatedImage.Error;
            if (layerA.kind === "video")
                return videoPlayerA.mediaStatus === MediaPlayer.InvalidMedia;
            return false;
        }
        if (layerB.kind === "image")
            return imageB.status === Image.Error;
        if (layerB.kind === "animated")
            return animatedB.status === AnimatedImage.Error;
        if (layerB.kind === "video")
            return videoPlayerB.mediaStatus === MediaPlayer.InvalidMedia;
        return false;
    }

    function checkLayerReady(index) {
        if (root.state !== "loading" || index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.source === "" || layer.source !== root.stagedSource)
            return;
        if (root.rendererReady(index))
            root.layerReady(index);
        else if (root.rendererFailed(index))
            root.layerFailed(index);
    }

    function layerReady(index) {
        if (root.state !== "loading")
            return;
        if (index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.source === "" || layer.source !== root.stagedSource)
            return;
        if (layer.ready)
            return;
        layer.ready = true;
        safetyTimer.stop();
        root.beginTransition();
    }

    function layerFailed(index) {
        if (root.state !== "loading" || index !== 1 - root.front)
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
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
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
        layerA.source = target;
        root.shownSource = target;
        root.state = "idle";
        root.updatePlayback();
        root.updateKenBurns();
    }

    function startLoading(target) {
        const backIndex = 1 - root.front;
        const layer = backIndex === 0 ? layerA : layerB;
        const currentFront = backIndex === 0 ? layerB : layerA;
        safetyTimer.stop();
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
        const token = root.swapToken;
        root.resetLayer(layer, backIndex);
        currentFront.layerActive = true;
        currentFront.preloading = false;
        layer.kind = WallpaperLogic.kindFor(target);
        layer.ready = false;
        layer.failed = false;
        layer.layerActive = false;
        layer.preloading = true;
        const spec = WallpaperLogic.transitionSpec(
            WallpaperSettings.transition, 0.97, 1.0);
        layer.opacity = spec.incoming.opacityFrom;
        layer.scale = spec.incoming.scaleFrom;
        layer.slideOffset = spec.incoming.offsetFrom;
        root.stagedSource = target;
        root.incomingSource = target;
        root.pendingTarget = "";
        root.state = "loading";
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
        const backIndex = 1 - root.front;
        const layer = backIndex === 0 ? layerA : layerB;
        root.resetLayer(layer, backIndex);
        root.state = "idle";
        root.stagedSource = "";
        root.incomingSource = "";
        root.pendingTarget = "";
        root.updatePlayback();
        root.updateKenBurns();
    }

    function onSafetyTimeout(token) {
        if (token !== root.swapToken || root.state !== "loading")
            return;
        const layer = root.backLayer();
        if (layer.source === "" || layer.source !== root.stagedSource)
            return;
        layer.ready = true;
        root.beginTransition();
    }

    function beginTransition() {
        if (root.state !== "loading")
            return;
        safetyTimer.stop();
        const oldIndex = root.front;
        const newIndex = 1 - oldIndex;
        const oldLayer = oldIndex === 0 ? layerA : layerB;
        const newLayer = newIndex === 0 ? layerA : layerB;
        root.swapToken++;
        root.state = "transitioning";
        oldLayer.layerActive = true;
        oldLayer.preloading = false;
        newLayer.layerActive = true;
        newLayer.preloading = false;

        const spec = WallpaperLogic.transitionSpec(
            WallpaperSettings.transition, 0.97, 1.0);
        root.swapDuration = WallpaperLogic.clampDuration(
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
        animNewOpacity.target = newLayer;
        animNewOpacity.from = spec.incoming.opacityFrom;
        animNewOpacity.to = spec.incoming.opacityTo;
        animOldScale.target = oldLayer;
        animOldScale.from = spec.outgoing.scaleFrom;
        animOldScale.to = spec.outgoing.scaleTo;
        animNewScale.target = newLayer;
        animNewScale.from = spec.incoming.scaleFrom;
        animNewScale.to = spec.incoming.scaleTo;
        animOldOffset.target = oldLayer;
        animOldOffset.from = spec.outgoing.offsetFrom;
        animOldOffset.to = spec.outgoing.offsetTo;
        animNewOffset.target = newLayer;
        animNewOffset.from = spec.incoming.offsetFrom;
        animNewOffset.to = spec.incoming.offsetTo;

        root.updatePlayback();
        root.updateKenBurns();
        swapWatchdog.interval = root.swapDuration + 800;
        swapWatchdog.restart();
        swapAnimation.restart();
    }

    function finishTransition() {
        if (root.state !== "transitioning")
            return;
        safetyTimer.stop();
        swapWatchdog.stop();
        const oldIndex = root.front;
        const newIndex = 1 - oldIndex;
        const oldLayer = oldIndex === 0 ? layerA : layerB;
        const newLayer = newIndex === 0 ? layerA : layerB;
        const shown = newLayer.source;
        // Vaciar la capa saliente detiene su vídeo/GIF y libera el decodificador.
        root.resetLayer(oldLayer, oldIndex);
        newLayer.opacity = 1;
        newLayer.scale = 1;
        newLayer.slideOffset = 0;
        newLayer.layerActive = true;
        newLayer.preloading = false;
        newLayer.ready = true;
        root.front = newIndex;
        root.shownSource = shown;
        root.incomingSource = "";
        root.stagedSource = "";
        root.state = "idle";
        root.updatePlayback();
        root.updateKenBurns();
        const pending = root.pendingTarget;
        root.pendingTarget = "";
        if (pending.length > 0 && pending !== root.shownSource) {
            root.syncTarget();
        } else if (WallpaperSettings.enabled
                && WallpaperSettings.current !== root.shownSource) {
            root.syncTarget();
        }
    }

    function syncTarget() {
        const target = WallpaperSettings.enabled
            ? String(WallpaperSettings.current || "").trim() : "";
        if (target === "" || !root.visible) {
            root.abortAll();
            return;
        }
        if (root.state === "transitioning") {
            root.pendingTarget = target === root.incomingSource ? "" : target;
            return;
        }
        if (root.state === "loading") {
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
        root.state = "idle";
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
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
        } else {
            root.abortAll();
        }
    }

    Component.onCompleted: {
        root.syncTarget();
        root.updatePlayback();
        root.updateKenBurns();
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
        function onKenBurnsChanged() {
            root.updateKenBurns();
        }
    }

    // ── Capa A ──────────────────────────────────────────────────────────
    Item {
        id: layerA

        anchors.fill: parent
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
                source: layerA.kind === "image" ? WallpaperLogic.fileUrl(layerA.source) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                mipmap: true
                cache: false
                smooth: true
                onStatusChanged: {
                    if (status === Image.Ready)
                        root.layerReady(0);
                    else if (status === Image.Error)
                        root.layerFailed(0);
                }
            }

            AnimatedImage {
                id: animatedA

                anchors.fill: parent
                visible: layerA.kind === "animated"
                source: layerA.kind === "animated" ? WallpaperLogic.fileUrl(layerA.source) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                playing: root.playbackEnabled
                    && (layerA.layerActive || layerA.preloading)
                onStatusChanged: {
                    if (status === AnimatedImage.Ready)
                        root.layerReady(0);
                    else if (status === AnimatedImage.Error)
                        root.layerFailed(0);
                }
            }

            MediaPlayer {
                id: videoPlayerA

                source: layerA.kind === "video" ? WallpaperLogic.fileUrl(layerA.source) : ""
                loops: MediaPlayer.Infinite
                audioOutput: AudioOutput {
                    muted: true
                    volume: 0
                }
                videoOutput: VideoOutput {
                    id: videoOutputA

                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: layerA.kind === "video"
                }
                onMediaStatusChanged: {
                    if (mediaStatus === MediaPlayer.LoadedMedia
                            || mediaStatus === MediaPlayer.BufferedMedia)
                        root.layerReady(0);
                    else if (mediaStatus === MediaPlayer.InvalidMedia)
                        root.layerFailed(0);
                }
                onErrorOccurred: function(error, errorString) {
                    if (error !== MediaPlayer.NoError) {
                        console.warn("wallpaper: error de vídeo:",
                            String(errorString || ""));
                        root.layerFailed(0);
                    }
                }
            }
        }

        // Ken Burns sólo para imágenes fijas, sobre el contenido interno:
        // no toca la opacidad, escala ni desplazamiento de la capa.
        ParallelAnimation {
            id: kenBurnsA

            running: layerA.kbActive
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
                source: layerB.kind === "image" ? WallpaperLogic.fileUrl(layerB.source) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                mipmap: true
                cache: false
                smooth: true
                onStatusChanged: {
                    if (status === Image.Ready)
                        root.layerReady(1);
                    else if (status === Image.Error)
                        root.layerFailed(1);
                }
            }

            AnimatedImage {
                id: animatedB

                anchors.fill: parent
                visible: layerB.kind === "animated"
                source: layerB.kind === "animated" ? WallpaperLogic.fileUrl(layerB.source) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                playing: root.playbackEnabled
                    && (layerB.layerActive || layerB.preloading)
                onStatusChanged: {
                    if (status === AnimatedImage.Ready)
                        root.layerReady(1);
                    else if (status === AnimatedImage.Error)
                        root.layerFailed(1);
                }
            }

            MediaPlayer {
                id: videoPlayerB

                source: layerB.kind === "video" ? WallpaperLogic.fileUrl(layerB.source) : ""
                loops: MediaPlayer.Infinite
                audioOutput: AudioOutput {
                    muted: true
                    volume: 0
                }
                videoOutput: VideoOutput {
                    id: videoOutputB

                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: layerB.kind === "video"
                }
                onMediaStatusChanged: {
                    if (mediaStatus === MediaPlayer.LoadedMedia
                            || mediaStatus === MediaPlayer.BufferedMedia)
                        root.layerReady(1);
                    else if (mediaStatus === MediaPlayer.InvalidMedia)
                        root.layerFailed(1);
                }
                onErrorOccurred: function(error, errorString) {
                    if (error !== MediaPlayer.NoError) {
                        console.warn("wallpaper: error de vídeo:",
                            String(errorString || ""));
                        root.layerFailed(1);
                    }
                }
            }
        }

        ParallelAnimation {
            id: kenBurnsB

            running: layerB.kbActive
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

    // ── Transición simultánea de las dos capas ──────────────────────────
    ParallelAnimation {
        id: swapAnimation

        onFinished: root.finishTransition()

        NumberAnimation {
            id: animOldOpacity
            property: "opacity"
            duration: root.swapDuration
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            id: animNewOpacity
            property: "opacity"
            duration: root.swapDuration
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            id: animOldScale
            property: "scale"
            duration: root.swapDuration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            id: animNewScale
            property: "scale"
            duration: root.swapDuration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            id: animOldOffset
            property: "slideOffset"
            duration: root.swapDuration
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            id: animNewOffset
            property: "slideOffset"
            duration: root.swapDuration
            easing.type: Easing.InOutCubic
        }
    }

    Timer {
        id: safetyTimer
        interval: 3000
        repeat: false
        onTriggered: root.onSafetyTimeout(root.swapToken)
    }

    Timer {
        id: swapWatchdog
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.state === "transitioning")
                root.finishTransition();
        }
    }
}
