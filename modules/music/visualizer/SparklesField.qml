import QtQuick
import "../../../theme"

/*
  Destellos — un campo de estrellas que titila dentro de la caja de colocación.

  Adaptado al motor de Kabuto a partir de SparklesVisualizer.qml de Caparazón
  Shell (GPL-3.0, mismo linaje que Kabuto; ver CONTRIBUTING.md). Recibe los niveles
  ya suavizados de VisualizerMotion y los colores de VisualizerView; no
  consulta el sampler ni tiene colores fijos.

  Un número fijo de puntos con fase propia; su brillo sube y baja en picos
  agudos (cruz de cuatro puntas) y el volumen decide cuánto se notan. Derivan
  lentamente hacia arriba y reaparecen por abajo.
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

    property var stars: []
    property real energy: 0
    property real lastTick: 0
    property real time: 0

    onLevelsChanged: if (root.active && root.visible) root.step()
    onActiveChanged: if (root.active && root.visible) canvas.requestPaint()
    onPlayingChanged: if (root.active && root.visible) canvas.requestPaint()
    onVisibleChanged: if (root.visible && root.active) canvas.requestPaint()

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

    function seedStars() {
        const stars = [];
        for (let i = 0; i < 84; ++i) {
            stars.push({
                x: Math.random(),
                y: Math.random(),
                size: 0.8 + Math.pow(Math.random(), 1.7) * 2.5,
                phase: Math.random() * Math.PI * 2,
                speed: 0.5 + Math.random() * 1.5,
                tint: Math.random(),
                drift: Math.random() * Math.PI * 2
            });
        }
        root.stars = stars;
    }

    function step() {
        const now = Date.now() / 1000;
        const dt = root.lastTick > 0
            ? Math.min(0.1, Math.max(0.008, now - root.lastTick))
            : 0.033;
        root.lastTick = now;
        root.time += dt;

        if (root.stars.length === 0)
            root.seedStars();

        const lv = root.levels || [];
        let sum = 0;
        for (let i = 0; i < lv.length; ++i)
            sum += root.levelAt(lv, i);
        const mean = lv.length > 0 ? sum / lv.length : 0;
        const target = Math.min(1, Math.pow(mean * 2.6, 1.15))
            * (root.playing ? 1 : 0.6);
        root.energy += (target - root.energy)
            * (target > root.energy ? 0.35 : 0.07);

        const rise = (0.010 + 0.030 * root.energy) * dt;
        const stars = root.stars;
        for (let i = 0; i < stars.length; ++i) {
            stars[i].y -= rise;
            if (stars[i].y < -0.03) {
                stars[i].y = 1.03;
                stars[i].x = Math.random();
            }
        }
        root.stars = stars;
        canvas.requestPaint();
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        visible: root.active
        renderStrategy: Canvas.Threaded
        renderTarget: Canvas.FramebufferObject

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        function rgba(color, alpha) {
            const c = color || Theme.m3Primary;
            const a = Math.max(0, Math.min(1, Number(alpha) || 0));
            const r = Math.round(Math.max(0, Math.min(1, c.r)) * 255);
            const g = Math.round(Math.max(0, Math.min(1, c.g)) * 255);
            const b = Math.round(Math.max(0, Math.min(1, c.b)) * 255);
            const prefix = "rgb" + "a(";
            return prefix + r + "," + g + "," + b + "," + a.toFixed(3) + ")";
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, Math.max(0, w), Math.max(0, h));
            if (w <= 0 || h <= 0)
                return;

            if (root.stars.length === 0)
                root.seedStars();
            if (root.stars.length === 0)
                return;

            const master = 0.3 + 0.7 * Math.max(0, Math.min(1, root.energy));
            const t = root.time;
            const stars = root.stars;
            for (let i = 0; i < stars.length; ++i) {
                const s = stars[i];
                const tw = Math.pow(
                    0.5 + 0.5 * Math.sin(t * s.speed * 2 + s.phase), 5);
                const a = tw * master;
                if (a <= 0.03)
                    continue;

                const x = (s.x + Math.sin(t * 0.6 + s.drift) * 0.012) * w;
                const y = s.y * h;
                const r = s.size * (0.7 + 0.6 * tw);
                const tintColor = s.tint < 0.5
                    ? root.primaryColor : root.tertiaryColor;
                const color = root.mix(root.highlightColor, tintColor,
                    0.25 + 0.35 * s.tint);

                ctx.beginPath();
                ctx.fillStyle = canvas.rgba(color, a * 0.32);
                ctx.arc(x, y, r * 3.1, 0, Math.PI * 2);
                ctx.fill();

                ctx.strokeStyle = canvas.rgba(color, a * 0.85);
                ctx.lineWidth = Math.max(0.7, r * 0.4);
                const len = r * (2.2 + 3.2 * tw);
                ctx.beginPath();
                ctx.moveTo(x - len, y);
                ctx.lineTo(x + len, y);
                ctx.moveTo(x, y - len);
                ctx.lineTo(x, y + len);
                ctx.stroke();

                ctx.beginPath();
                ctx.fillStyle = canvas.rgba(root.highlightColor, a);
                ctx.arc(x, y, r * 0.75, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }
}
