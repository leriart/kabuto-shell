import QtQuick
import Quickshell
import Quickshell.Wayland
import "../theme"

/*
  Capa CRT opcional de Kabuto Shell, configurable por perfil/rice.

  Antes era exclusiva de ReCore/ReCore Paper y estaba siempre activa; ahora
  está desactivada por defecto en TODOS los perfiles (`Theme.crtEnabled`) y
  todos sus parámetros salen de los tokens crt* de Theme que ThemeStyle guarda
  por perfil/rice. Una instancia por monitor en WlrLayer.Top con scope
  "utility" y máscara 0: no recibe foco ni clics, no reserva zona exclusiva y
  queda fuera de Overview y de las animaciones de KWin.

  El Canvas estático dibuja scanlines (paso Theme.crtScanlineStep), grano
  determinista por hash de coordenadas, viñeta, marco de esquinas y brillo.
  El haz/barrido y el parpadeo son opcionales y sus animaciones sólo corren
  si Theme.crtBeam / Theme.crtFlicker están activos y la capa es visible; con
  ambos apagados no hay timers ni animaciones en marcha. Usa Theme.lightSurface
  para adaptar las tintas a superficies claras (papel) sin colores fijos.
*/
PanelWindow {
    id: root

    required property var modelData

    visible: Theme.crtEnabled && ThemeStyle.loaded
    // En Modo Gaming (fullscreen o manual) no se pide frame: la capa queda
    // mapeada pero sin pintar, como el resto de efectos que GameMode apaga.
    updatesEnabled: visible && !GameMode.active
    color: "transparent"
    exclusiveZone: -2
    focusable: false
    // Top: sólo barra/dock/notch y el teclado quedan reservados a Overlay.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Scope reconocido por KWin: excluido del WindowHeap y sin deslizamiento.
    WlrLayershell.namespace: "utility"

    mask: Region {
        x: 0
        y: 0
        width: 0
        height: 0
    }

    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }

    // ── Tokens de la capa (todos salen de los tokens crt* de Theme) ──────
    readonly property real scanlines: Theme.crtScanlines
    readonly property real grain: Theme.crtGrain
    readonly property real vignette: Theme.crtVignette
    readonly property real frame: Theme.crtFrame
    readonly property real glow: Theme.crtGlow
    readonly property bool beam: Theme.crtBeam
    readonly property real beamOpacity: Theme.crtBeamOpacity
    readonly property int beamDuration: Math.max(3,
        Math.round(Number(Theme.crtBeamDuration) || 8))
    readonly property bool flicker: Theme.crtFlicker
    readonly property int scanlineStep: Math.max(2,
        Math.round(Number(Theme.crtScanlineStep) || 3))
    readonly property int cornerArm: Math.max(1,
        Math.round(Number(Theme.crtCornerArm) || 12))

    readonly property bool lightSurface: Theme.lightSurface
    // En papel/superficie clara se rebajan las capas oscuras para no ensuciar.
    readonly property real surfaceDamp: root.lightSurface ? 0.55 : 1.0

    readonly property color signalColor: Theme.m3Primary
    readonly property color beamColor: Theme.m3Primary
    // Scanlines y grano oscuros sobre el terminal (también en papel, con su
    // tinta), nunca un velo claro sobre fondo oscuro.
    readonly property color scanlineColor: root.lightSurface
        ? Theme.m3OnSurfaceVariant : Theme.m3SurfaceContainerLowest
    // Segunda pasada clara: sobre fondos negros (OLED) las líneas oscuras
    // son invisibles; una línea tenue de tinta clara mantiene el CRT visible
    // sin ensuciar contenido claro, donde sigue mandando la línea oscura.
    readonly property color scanlineHighlightColor: root.lightSurface
        ? Theme.m3SurfaceContainerLowest : Theme.m3OnSurface
    readonly property color grainColor: Theme.m3OnSurfaceVariant
    readonly property color vignetteColor: root.lightSurface
        ? Theme.m3OnSurfaceVariant : Theme.m3SurfaceContainerLowest
    // Lavado cálido de señal (sin teal inventado): ReCord tiñe la esquina
    // superior derecha con su color de acento.
    readonly property color glowColor: Theme.m3Primary

    readonly property real scanlineAlpha: root.scanlines
    readonly property real scanlineHighlightAlpha: root.lightSurface
        ? 0 : root.scanlineAlpha * 0.35
    readonly property real grainAlpha: root.grain * root.surfaceDamp
    readonly property real vignetteAlpha: root.vignette * root.surfaceDamp
    readonly property real frameAlpha: root.frame
    readonly property real glowAlpha: root.glow * root.surfaceDamp
    readonly property real beamAlpha: Math.max(0, Math.min(1, root.beamOpacity))

    readonly property int cornerInset: 1
    readonly property int cornerStroke: 2

    // Los handlers de propiedades pueden dispararse durante la construcción
    // antes de que existan los hijos con id; hasta Component.onCompleted no
    // se toca canvas/flickerLayer/beamBand.
    property bool ready: false

    // El Canvas no sigue bindings por sí solo: se pide repintado cuando
    // cambian los tokens, la visibilidad o el tamaño.
    onScanlinesChanged: if (root.ready) canvas.requestPaint()
    onGrainChanged: if (root.ready) canvas.requestPaint()
    onVignetteChanged: if (root.ready) canvas.requestPaint()
    onFrameChanged: if (root.ready) canvas.requestPaint()
    onGlowChanged: if (root.ready) canvas.requestPaint()
    onScanlineStepChanged: if (root.ready) canvas.requestPaint()
    onCornerArmChanged: if (root.ready) canvas.requestPaint()
    onSignalColorChanged: if (root.ready) canvas.requestPaint()
    onScanlineColorChanged: if (root.ready) canvas.requestPaint()
    onScanlineHighlightColorChanged: if (root.ready) canvas.requestPaint()
    onGrainColorChanged: if (root.ready) canvas.requestPaint()
    onVignetteColorChanged: if (root.ready) canvas.requestPaint()
    onGlowColorChanged: if (root.ready) canvas.requestPaint()
    onLightSurfaceChanged: if (root.ready) canvas.requestPaint()
    onWidthChanged: if (root.ready && root.visible) canvas.requestPaint()
    onHeightChanged: if (root.ready && root.visible) canvas.requestPaint()
    onVisibleChanged: {
        if (!root.ready)
            return;
        if (root.visible) {
            canvas.requestPaint();
            // Al mapear la superficie puede llegar la geometría real un
            // turno después; se repinta también en el siguiente ciclo.
            Qt.callLater(function() {
                if (root.visible)
                    canvas.requestPaint();
            });
        } else {
            flickerLayer.opacity = 1.0;
            beamBand.y = -beamBand.height;
        }
    }
    onFlickerChanged: {
        if (root.ready && !root.flicker)
            flickerLayer.opacity = 1.0;
    }
    Component.onCompleted: {
        root.ready = true;
        if (root.visible)
            canvas.requestPaint();
    }

    // Hash determinista por coordenada (sin aleatoriedad en cada pintado).
    function grainHash(x, y) {
        let h = (x * 374761393 + y * 668265263) | 0;
        h = Math.imul(h ^ (h >>> 13), 1274126177);
        h = (h ^ (h >>> 16)) >>> 0;
        return h / 4294967295;
    }

    function paintCrt(ctx, w, h) {
        ctx.clearRect(0, 0, w, h);
        if (w <= 0 || h <= 0)
            return;
        if (root.glowAlpha > 0)
            root.drawGlow(ctx, w, h);
        if (root.vignetteAlpha > 0)
            root.drawVignette(ctx, w, h);
        if (root.grainAlpha > 0)
            root.drawGrain(ctx, w, h);
        if (root.scanlineAlpha > 0)
            root.drawScanlines(ctx, w, h);
        if (root.frameAlpha > 0)
            root.drawCornerFrame(ctx, w, h);
    }

    function drawScanlines(ctx, w, h) {
        ctx.save();
        const step = root.scanlineStep;
        ctx.fillStyle = root.scanlineColor;
        ctx.globalAlpha = root.scanlineAlpha;
        for (let y = 0; y < h; y += step)
            ctx.fillRect(0, y, w, 1);
        if (root.scanlineHighlightAlpha > 0) {
            ctx.fillStyle = root.scanlineHighlightColor;
            ctx.globalAlpha = root.scanlineHighlightAlpha;
            for (let y = 0; y < h; y += step)
                ctx.fillRect(0, y, w, 1);
        }
        ctx.restore();
    }

    function drawGrain(ctx, w, h) {
        const step = 3;
        const mote = 2;
        ctx.save();
        ctx.fillStyle = root.grainColor;
        for (let y = 0; y < h; y += step) {
            for (let x = 0; x < w; x += step) {
                const value = root.grainHash(x, y);
                if (value < 0.45)
                    continue;
                ctx.globalAlpha = root.grainAlpha * (0.35 + 0.65 * value);
                ctx.fillRect(x, y, mote, mote);
            }
        }
        ctx.restore();
    }

    function drawCornerFrame(ctx, w, h) {
        const inset = root.cornerInset;
        const arm = Math.min(root.cornerArm,
            Math.floor(Math.min(w, h) / 2));
        if (arm <= 0)
            return;
        ctx.save();
        ctx.strokeStyle = root.signalColor;
        ctx.globalAlpha = root.frameAlpha;
        ctx.lineWidth = root.cornerStroke;
        ctx.lineCap = "square";
        ctx.lineJoin = "miter";
        ctx.beginPath();
        // superior izquierda
        ctx.moveTo(inset, inset + arm);
        ctx.lineTo(inset, inset);
        ctx.lineTo(inset + arm, inset);
        // superior derecha
        ctx.moveTo(w - inset - arm, inset);
        ctx.lineTo(w - inset, inset);
        ctx.lineTo(w - inset, inset + arm);
        // inferior derecha
        ctx.moveTo(w - inset, h - inset - arm);
        ctx.lineTo(w - inset, h - inset);
        ctx.lineTo(w - inset - arm, h - inset);
        // inferior izquierda
        ctx.moveTo(inset + arm, h - inset);
        ctx.lineTo(inset, h - inset);
        ctx.lineTo(inset, h - inset - arm);
        ctx.stroke();
        ctx.restore();
    }

    function drawVignette(ctx, w, h) {
        const cx = w * 0.5;
        const cy = h * 0.5;
        const inner = Math.min(w, h) * 0.42;
        // Radio hasta la esquina real: así el alfa configurado (0..1) se
        // alcanza en las esquinas y no se queda a un tercio en 16:9.
        const outer = Math.hypot(w * 0.5, h * 0.5);
        const gradient = ctx.createRadialGradient(cx, cy, inner, cx, cy, outer);
        gradient.addColorStop(0, Qt.alpha(root.vignetteColor, 0));
        gradient.addColorStop(0.65,
            Qt.alpha(root.vignetteColor, root.vignetteAlpha * 0.35));
        gradient.addColorStop(1,
            Qt.alpha(root.vignetteColor, root.vignetteAlpha));
        ctx.save();
        ctx.fillStyle = gradient;
        ctx.fillRect(0, 0, w, h);
        ctx.restore();
    }

    function drawGlow(ctx, w, h) {
        // Lavado cálido arriba a la derecha, como el radial de señal de
        // ReCord; no un resplandor central que verdearía las superficies.
        const cx = w * 0.74;
        const cy = -h * 0.18;
        const radius = Math.max(w, h) * 0.62;
        const gradient = ctx.createRadialGradient(cx, cy, 0, cx, cy, radius);
        gradient.addColorStop(0, Qt.alpha(root.glowColor, root.glowAlpha));
        gradient.addColorStop(1, Qt.alpha(root.glowColor, 0));
        ctx.save();
        ctx.fillStyle = gradient;
        ctx.fillRect(0, 0, w, h);
        ctx.restore();
    }

    Item {
        id: flickerLayer

        anchors.fill: parent
        opacity: 1.0

        Canvas {
            id: canvas

            anchors.fill: parent
            antialiasing: true

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onVisibleChanged: if (visible) requestPaint()
            Component.onCompleted: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                root.paintCrt(ctx, canvas.width, canvas.height);
            }
        }

        // Haz/barrido opcional: una banda horizontal suave que baja despacio.
        Rectangle {
            id: beamBand

            visible: root.visible && root.beam && root.beamAlpha > 0
            width: root.width
            height: Math.max(80, Math.round(root.height * 0.12))
            y: -height
            color: "transparent"
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop {
                    position: 0.0
                    color: Qt.alpha(root.beamColor, 0)
                }
                GradientStop {
                    position: 0.5
                    color: Qt.alpha(root.beamColor, root.beamAlpha)
                }
                GradientStop {
                    position: 1.0
                    color: Qt.alpha(root.beamColor, 0)
                }
            }

            NumberAnimation {
                id: beamAnim
                target: beamBand
                property: "y"
                from: -beamBand.height
                to: Math.max(1, root.height)
                duration: root.beamDuration * 1000
                loops: Animation.Infinite
                easing.type: Easing.Linear
                running: root.visible && root.beam && root.beamAlpha > 0 && !GameMode.active
                onRunningChanged: {
                    if (!running)
                        beamBand.y = -beamBand.height;
                }
            }
        }
    }

    // Parpadeo opcional muy sutil: no corre si Theme.crtFlicker está apagado.
    SequentialAnimation {
        id: flickerAnim

        running: root.visible && root.flicker && !GameMode.active
        loops: Animation.Infinite
        onRunningChanged: {
            if (!running)
                flickerLayer.opacity = 1.0;
        }
        onStopped: flickerLayer.opacity = 1.0

        NumberAnimation {
            target: flickerLayer
            property: "opacity"
            from: 1.0
            to: 0.93
            duration: Theme.durFast
            easing.type: Easing.OutQuart
        }

        NumberAnimation {
            target: flickerLayer
            property: "opacity"
            from: 0.93
            to: 1.0
            duration: Theme.durFast
            easing.type: Easing.OutQuart
        }
    }
}
