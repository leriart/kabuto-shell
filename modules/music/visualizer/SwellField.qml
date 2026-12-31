import QtQuick
import "../../../theme"

/*
  Oleaje — una ola opaca con degradado que ocupa la caja de colocación.

  Adaptado al motor de Kabuto a partir de SwellVisualizer.qml de Caparazón
  Shell (GPL-3.0, mismo linaje que Kabuto; ver CONTRIBUTING.md). Recibe los niveles
  ya suavizados de VisualizerMotion y los colores de VisualizerView (rampa o
  paleta del tema/fondo); no consulta el sampler ni tiene colores fijos.

  La cresta es una curva suave (senos desfasados con tanh y suavizado
  binomial) cuya amplitud sigue a los graves y cuya velocidad a los agudos. El
  punto más bajo toca el borde inferior de la caja; el degradado horizontal va
  de primario a terciario y el halo usa dos trazos sin shadowBlur.
*/
Item {
    id: root

    property var levels: []
    property bool active: true
    property bool playing: true
    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color highlightColor: Theme.m3OnSurface

    property real phase: 0
    property real bass: 0
    property real treble: 0
    property real lastTick: 0

    // Sin visibilidad no se integra ni se repinta: al volver, el siguiente
    // frame de Motion (o el cambio de `visible`) repinta con niveles frescos.
    onLevelsChanged: if (root.active && root.visible) root.step()
    onActiveChanged: if (root.active && root.visible) canvas.requestPaint()
    onPlayingChanged: if (root.active && root.visible) canvas.requestPaint()
    onVisibleChanged: if (root.visible && root.active) canvas.requestPaint()
    onPrimaryColorChanged: canvas.invalidateGradients()
    onSecondaryColorChanged: canvas.invalidateGradients()
    onTertiaryColorChanged: canvas.invalidateGradients()
    onHighlightColorChanged: canvas.invalidateGradients()

    function mix(a, b, t) {
        const k = Math.max(0, Math.min(1, Number(t) || 0));
        return {
            r: a.r + (b.r - a.r) * k,
            g: a.g + (b.g - a.g) * k,
            b: a.b + (b.b - a.b) * k
        };
    }

    function levelAt(lv, i) {
        const v = Number(lv[i]);
        return isFinite(v) ? Math.max(0, Math.min(1, v)) : 0;
    }

    function step() {
        const now = Date.now() / 1000;
        const dt = root.lastTick > 0
            ? Math.min(0.1, Math.max(0.008, now - root.lastTick))
            : 0.033;
        root.lastTick = now;

        const lv = root.levels || [];
        const n = lv.length;
        if (n === 0) {
            canvas.requestPaint();
            return;
        }

        let bassSum = 0;
        const bassN = Math.max(1, Math.floor(n * 0.22));
        for (let i = 0; i < Math.min(bassN, n); ++i)
            bassSum += root.levelAt(lv, i);
        const bassTarget = Math.min(1, (bassSum / bassN) * 3.2)
            * (root.playing ? 1 : 0.55);

        let trebleSum = 0;
        const trebleStart = Math.max(bassN, Math.floor(n * 0.62));
        for (let i = trebleStart; i < n; ++i)
            trebleSum += root.levelAt(lv, i);
        const trebleTarget = n - trebleStart > 0
            ? Math.min(1, (trebleSum / (n - trebleStart)) * 4.0)
            : 0;

        root.bass += (bassTarget - root.bass)
            * (bassTarget > root.bass ? 0.34 : 0.06);
        root.treble += (trebleTarget - root.treble)
            * (trebleTarget > root.treble ? 0.32 : 0.05);
        root.phase += dt * (1.0 + root.treble * 2.4);
        canvas.requestPaint();
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        visible: root.active
        renderStrategy: Canvas.Threaded
        renderTarget: Canvas.FramebufferObject

        property var fillGradient: null
        property var edgeGradient: null
        property real gradientWidth: -1
        property real gradientHeight: -1

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        function invalidateGradients() {
            canvas.fillGradient = null;
            canvas.edgeGradient = null;
            canvas.requestPaint();
        }

        function rgba(color, alpha) {
            const c = color || Theme.m3Primary;
            const a = Math.max(0, Math.min(1, Number(alpha) || 0));
            const r = Math.round(Math.max(0, Math.min(1, c.r)) * 255);
            const g = Math.round(Math.max(0, Math.min(1, c.g)) * 255);
            const b = Math.round(Math.max(0, Math.min(1, c.b)) * 255);
            const prefix = "rgb" + "a(";
            return prefix + r + "," + g + "," + b + "," + a.toFixed(3) + ")";
        }

        function crestY(t, span, h) {
            const p = root.phase;
            const wave =
                0.36 * Math.sin(2 * Math.PI * 3 * t + p)
                + 0.26 * Math.sin(2 * Math.PI * 5 * t - p * 1.31 + 0.9)
                + 0.14 * Math.sin(2 * Math.PI * 8 * t + p * 0.73 + 1.7)
                + 0.07 * Math.sin(2 * Math.PI * 13 * t - p * 1.9 + 3.4);
            const norm = Math.tanh(wave * 1.15);
            return h + 1 - span * (0.5 + 0.5 * norm);
        }

        function gradientFor(ctx, w, h) {
            if (canvas.fillGradient && canvas.gradientWidth === w
                    && canvas.gradientHeight === h)
                return canvas.fillGradient;

            const mid = root.mix(root.primaryColor, root.tertiaryColor, 0.5);
            const fill = ctx.createLinearGradient(0, 0, w, 0);
            fill.addColorStop(0, canvas.rgba(root.primaryColor, 1));
            fill.addColorStop(0.55, canvas.rgba(mid, 1));
            fill.addColorStop(1, canvas.rgba(root.tertiaryColor, 1));

            const edge = ctx.createLinearGradient(0, 0, w, 0);
            edge.addColorStop(0, canvas.rgba(root.mix(
                root.primaryColor, root.highlightColor, 0.45), 1));
            edge.addColorStop(0.55, canvas.rgba(root.mix(
                mid, root.highlightColor, 0.35), 1));
            edge.addColorStop(1, canvas.rgba(root.mix(
                root.tertiaryColor, root.highlightColor, 0.45), 1));

            canvas.fillGradient = fill;
            canvas.edgeGradient = edge;
            canvas.gradientWidth = w;
            canvas.gradientHeight = h;
            return fill;
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, Math.max(0, w), Math.max(0, h));
            if (w <= 0 || h <= 0)
                return;

            const e = Math.max(0, Math.min(1, root.bass));
            const span = h * (0.10 + 0.62 * Math.pow(e, 0.85));

            const step = Math.max(6, Math.floor(w / 160));
            const pts = [];
            for (let x = -step; x <= w + step; x += step)
                pts.push({ x: x, y: canvas.crestY(x / w, span, h) });
            for (let pass = 0; pass < 2; ++pass) {
                const src = pts.map(p => p.y);
                for (let i = 1; i < pts.length - 1; ++i)
                    pts[i].y = src[i - 1] * 0.25
                        + src[i] * 0.5
                        + src[i + 1] * 0.25;
            }

            canvas.gradientFor(ctx, w, h);

            ctx.beginPath();
            ctx.moveTo(-step, h + 2);
            ctx.lineTo(pts[0].x, pts[0].y);
            for (let i = 1; i < pts.length; ++i)
                ctx.lineTo(pts[i].x, pts[i].y);
            ctx.lineTo(w + step, h + 2);
            ctx.closePath();
            ctx.fillStyle = canvas.fillGradient;
            ctx.fill();

            ctx.beginPath();
            ctx.moveTo(pts[0].x, pts[0].y);
            for (let i = 1; i < pts.length; ++i)
                ctx.lineTo(pts[i].x, pts[i].y);
            ctx.strokeStyle = canvas.rgba(root.primaryColor, 0.28);
            ctx.lineWidth = 7;
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            ctx.stroke();

            ctx.beginPath();
            ctx.moveTo(pts[0].x, pts[0].y);
            for (let i = 1; i < pts.length; ++i)
                ctx.lineTo(pts[i].x, pts[i].y);
            ctx.strokeStyle = canvas.edgeGradient;
            ctx.lineWidth = 2.2;
            ctx.stroke();
        }
    }
}
