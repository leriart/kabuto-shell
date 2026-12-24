import QtQuick
import org.kde.plasma.plasmoid
import "WallpaperCore.js" as Core

/*
  Fondo de Kabuto Shell para KDE Plasma 6.

  Renderiza la ruta configurada en Path como imagen fija, GIF o vídeo
  silenciado en bucle con dos capas alternas, cada una con su propia fuente y
  decodificador. Al cambiar el fondo, la capa nueva carga oculta mientras la
  actual sigue a opacidad 1; cuando la entrante avisa de contenido listo (o
  vence el timeout de seguridad de 3 s) se espera un asentamiento de 120 ms y
  se ejecuta la transición de Ax-Less sin hueco: la capa nueva se coloca
  encima y entra con opacidad OutCubic y zoom 0.97→1.0 OutBack mientras la
  vieja sigue opaca debajo (nunca se ve el fondo negro entre fondos). Al
  terminar se vacía la saliente para liberar su decodificador. La primera carga
  es directa.

  Si un archivo falla, la capa lo trata como lista con el fondo liso del tema
  para no bloquear la sesión, y el usuario puede elegir otro fondo. Los
  cambios rápidos encolan el último destino y nunca dejan ambas capas vacías.
*/
WallpaperItem {
    id: root

    readonly property string targetPath: {
        const value = root.configuration.Path;
        return value === undefined || value === null
            ? "" : String(value).trim();
    }
    readonly property string transitionMode:
        Core.normalizeTransition(root.configuration.Transition)
    readonly property int transitionDuration:
        Core.clampDuration(root.configuration.DurationMs, Core.DEFAULT_DURATION)
    readonly property bool kenBurnsEnabled:
        root.configuration.KenBurns === true
    readonly property int fillMode: {
        const value = Number(root.configuration.FillMode);
        return isFinite(value) ? value : 2;
    }
    // Con el motor QML de Kabuto montado (WallpaperLayer), el plugin sólo
    // ocupa el fondo de Plasma sin pintar nada para no duplicar el render.
    readonly property bool transparentMode:
        root.configuration.Transparent === true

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
    property int incomingScaleEasing: Easing.OutCubic

    function frontLayer() {
        return root.front === 0 ? layerA : layerB;
    }

    function backLayer() {
        return root.front === 0 ? layerB : layerA;
    }

    function resetLayer(layer) {
        layer.reset();
    }

    function updateKenBurns() {
        layerA.kbActive = root.kenBurnsEnabled && layerA.active
            && layerA.sourcePath !== "";
        layerB.kbActive = root.kenBurnsEnabled && layerB.active
            && layerB.sourcePath !== "";
    }

    function rendererReady(layer) {
        return layer.ready;
    }

    function checkLayerReady(index) {
        if (root.phase !== "loading" || index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.sourcePath === "" || layer.sourcePath !== root.stagedSource)
            return;
        if (layer.ready)
            return;
        root.layerReady(index);
    }

    function layerReady(index) {
        if (index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.sourcePath === "" || layer.sourcePath !== root.stagedSource)
            return;
        if (root.phase !== "loading" && root.phase !== "settling")
            return;
        if (layer.ready)
            return;
        layer.ready = true;
        safetyTimer.stop();
        root.loading = false;
        root.phase = "settling";
        settleTimer.restart();
    }

    function layerFailed(index) {
        if (root.phase !== "loading" || index !== 1 - root.front)
            return;
        const layer = index === 0 ? layerA : layerB;
        if (layer.sourcePath === "" || layer.sourcePath !== root.stagedSource)
            return;
        if (layer.failed)
            return;
        layer.failed = true;
        // Un archivo corrupto no bloquea la capa: se muestra el fondo liso y
        // se completa la transición para que el usuario pueda elegir otro.
        root.layerReady(index);
    }

    function loadInitial(target) {
        safetyTimer.stop();
        settleTimer.stop();
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
        root.pendingTarget = "";
        root.incomingSource = "";
        root.stagedSource = "";
        root.front = 0;
        root.resetLayer(layerA);
        root.resetLayer(layerB);
        layerA.kind = Core.kindFor(target);
        layerA.active = true;
        layerA.preloading = false;
        layerA.ready = false;
        layerA.failed = false;
        layerA.opacity = 1;
        layerA.scale = 1;
        layerA.slideOffset = 0;
        layerA.z = 0;
        layerB.z = 0;
        layerA.sourcePath = target;
        root.shownSource = target;
        root.phase = "idle";
        root.loading = false;
        root.updateKenBurns();
    }

    function startLoading(target) {
        const backIndex = 1 - root.front;
        const layer = backIndex === 0 ? layerA : layerB;
        const currentFront = backIndex === 0 ? layerB : layerA;
        safetyTimer.stop();
        settleTimer.stop();
        swapAnimation.stop();
        swapWatchdog.stop();
        root.swapToken++;
        const token = root.swapToken;
        root.resetLayer(layer);
        currentFront.active = true;
        currentFront.preloading = false;
        currentFront.opacity = 1;
        currentFront.scale = 1;
        currentFront.slideOffset = 0;
        layer.kind = Core.kindFor(target);
        layer.ready = false;
        layer.failed = false;
        layer.active = false;
        layer.preloading = true;
        layer.z = 1;
        currentFront.z = 0;
        const spec = Core.transitionSpec(root.transitionMode, 0.97, 1.0);
        layer.opacity = spec.incoming.opacityFrom;
        layer.scale = spec.incoming.scaleFrom;
        layer.slideOffset = spec.incoming.offsetFrom;
        root.stagedSource = target;
        root.incomingSource = target;
        root.pendingTarget = "";
        root.phase = "loading";
        layer.sourcePath = target;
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
        const backIndex = 1 - root.front;
        const layer = backIndex === 0 ? layerA : layerB;
        root.resetLayer(layer);
        root.phase = "idle";
        root.stagedSource = "";
        root.incomingSource = "";
        root.pendingTarget = "";
        root.updateKenBurns();
    }

    function onSafetyTimeout(token) {
        if (token !== root.swapToken || root.phase !== "loading")
            return;
        const layer = root.backLayer();
        if (layer.sourcePath === "" || layer.sourcePath !== root.stagedSource)
            return;
        layer.ready = true;
        safetyTimer.stop();
        root.loading = false;
        root.phase = "settling";
        settleTimer.restart();
    }

    function beginTransition() {
        if (root.phase !== "settling" && root.phase !== "loading")
            return;
        settleTimer.stop();
        safetyTimer.stop();
        swapWatchdog.stop();
        const oldIndex = root.front;
        const newIndex = 1 - oldIndex;
        const oldLayer = oldIndex === 0 ? layerA : layerB;
        const newLayer = newIndex === 0 ? layerA : layerB;
        root.swapToken++;
        root.phase = "transitioning";
        oldLayer.active = true;
        oldLayer.preloading = false;
        newLayer.active = true;
        newLayer.preloading = false;
        // La nueva va encima y la vieja permanece opaca debajo: así el
        // crossfade nunca deja ver el fondo oscuro del plugin.
        oldLayer.z = 0;
        newLayer.z = 1;
        oldLayer.opacity = 1;
        oldLayer.scale = 1;
        oldLayer.slideOffset = 0;

        const spec = Core.transitionSpec(root.transitionMode, 0.97, 1.0);
        root.swapDuration = Core.transitionPhaseDuration(
            root.transitionDuration, Core.DEFAULT_DURATION);
        newLayer.opacity = spec.incoming.opacityFrom;
        newLayer.scale = spec.incoming.scaleFrom;
        newLayer.slideOffset = spec.incoming.offsetFrom;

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
            ? Easing.OutBack : Easing.OutCubic;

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
        swapWatchdog.stop();
        const oldIndex = root.front;
        const newIndex = 1 - oldIndex;
        const oldLayer = oldIndex === 0 ? layerA : layerB;
        const newLayer = newIndex === 0 ? layerA : layerB;
        const shown = newLayer.sourcePath;
        // Vaciar la capa saliente libera su decodificador y su fuente.
        root.resetLayer(oldLayer);
        newLayer.opacity = 1;
        newLayer.scale = 1;
        newLayer.slideOffset = 0;
        newLayer.active = true;
        newLayer.preloading = false;
        newLayer.ready = true;
        newLayer.z = 0;
        root.front = newIndex;
        root.shownSource = shown;
        root.incomingSource = "";
        root.stagedSource = "";
        root.phase = "idle";
        root.updateKenBurns();
        root.pendingTarget = "";
        root.syncTarget();
    }

    function syncTarget() {
        if (root.transparentMode) {
            root.abortAll();
            return;
        }
        // Se lee la configuración en el momento (no una propiedad en caché)
        // para que evaluateScript/reloadConfig aplique siempre el último Path.
        const raw = root.configuration.Path;
        const target = raw === undefined || raw === null
            ? "" : String(raw).trim();
        if (target === "") {
            root.abortAll();
            return;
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
        root.pendingTarget = "";
        root.incomingSource = "";
        root.stagedSource = "";
        root.shownSource = "";
        root.front = 0;
        root.resetLayer(layerA);
        root.resetLayer(layerB);
        root.updateKenBurns();
    }

    onTargetPathChanged: root.syncTarget()
    onKenBurnsEnabledChanged: root.updateKenBurns()
    onTransparentModeChanged: root.syncTarget()
    onConfigurationChanged: Qt.callLater(root.syncTarget)

    Component.onCompleted: {
        root.loading = true;
        root.syncTarget();
        root.updateKenBurns();
    }

    // Fondo liso de Kabuto (surface) mientras carga o si un archivo falla.
    Rectangle {
        anchors.fill: parent
        visible: !root.transparentMode
        color: "transparent"
    }

    // ── Capa A ──────────────────────────────────────────────────────────
    MediaLayer {
        id: layerA

        anchors.fill: parent
        visible: !root.transparentMode
        playbackEnabled: root.visible && !root.transparentMode
        fillMode: root.fillMode
        onContentReady: root.checkLayerReady(0)
        onContentFailed: root.layerFailed(0)
    }

    // ── Capa B ──────────────────────────────────────────────────────────
    MediaLayer {
        id: layerB

        anchors.fill: parent
        visible: !root.transparentMode
        playbackEnabled: root.visible && !root.transparentMode
        fillMode: root.fillMode
        onContentReady: root.checkLayerReady(1)
        onContentFailed: root.layerFailed(1)
    }

    // ── Transición solapada tipo Ax-Less: la nueva entra sobre la vieja ──
    ParallelAnimation {
        id: swapAnimation

        onFinished: root.finishTransition()

        NumberAnimation {
            id: animNewOpacity
            property: "opacity"
            duration: root.swapDuration
            easing.type: Easing.OutCubic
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
            easing.type: Easing.OutCubic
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
}
