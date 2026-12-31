import QtQuick
import "../../../theme"

/*
  Aurora — cintas de luz que ondean dentro de la caja de colocación.

  Adaptado al motor de Kabuto a partir de AuroraVisualizer.qml de Caparazón
  Shell (GPL-3.0, mismo linaje que Kabuto; ver CONTRIBUTING.md). Recibe los niveles
  ya suavizados de VisualizerMotion y los colores de VisualizerView; no
  consulta el sampler ni tiene colores fijos.

  Tres cortinas de color (primario, secundario y terciario) cuya amplitud y
  velocidad siguen la energía de los graves y los agudos. Cada cinta es un
  polígono suave relleno con un degradado vertical que se apaga en los bordes
  y se compone con `lighter` para que el solape brille.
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
    property real energy: 0
    property real lastTick: 0

    readonly property var ribbons: [
        { base: 0.30, amp: 1.00, thick: 0.30, offset: 0.0, color: "primary" },
        { base: 0.55, amp: 0.78, thick: 0.24, offset: 2.1, color: "tertiary" },
        { base: 0.76, amp: 1.18, thick: 0.36, offset: 4.2, color: "secondary" }
    ]

    onLevelsChanged: if (root.active && root.visible) root.step()
    onActiveChanged: if (root.active && root.visible) canvas.requestPaint()
    onPlayingChanged: if (root.active && root.visible) canvas.requestPaint()
    onVisibleChanged: if (root.visible && root.active) canvas.requestPaint()

    function levelAt(lv, i) {
        const v = Number(lv[i]);
        return isFinite(v) ? Math.max(0, Math.min(1, v)) : 0;
    }

    function ribbonColor(name) {
        if (name === "tertiary")
            return root.tertiaryColor;
        if (name === "secondary")
            return root.secondaryColor;
        return root.primaryColor;
    }

    function smooth(current, target, k) {
        const t = Math.max(0, Math.min(1, Number(k) || 0));
        return current + (target - current) * t;
    }

    function step() {
        const now = Date.now() / 1000;
        const dt = root.lastTick > 0
            ? Math.min(0.1, Math.max(0.008, now - root.lastTick))
            : 0.033;
        root.lastTick = now;

        const lv = root.levels || [];
        const n = lv.length;
        let bass = 0;
        const bassN = Math.min(10, n);
        for (let i = 0; i < bassN; ++i)
            bass += root.levelAt(lv, i);
        bass = bassN > 0 ? bass / bassN : 0;

        let treble = 0;
        let trebleN = 0;
        const from = Math.floor(n * 0.6);
        for (let i = from; i < n; ++i) {
            treble += root.levelAt(lv, i);
            trebleN += 1;
        }
        treble = trebleN > 0 ? treble / trebleN : 0;

        const target = Math.min(1, Math.pow(bass * 1.6, 0.9))
            * (root.playing ? 1 : 0.5);
        root.energy = root.smooth(root.energy, target,
            target > root.energy
                ? 1 - Math.exp(-dt * 5)
                : 1 - Math.exp(-dt * 1.5));
        root.phase += dt * (0.45 + treble * 1.7);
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

        function ribbonY(t, ribbon, ampPx, h) {
            const p = root.phase + ribbon.offset;
            const wave = Math.sin(t * Math.PI * 2.6 + p) * 0.62
                + Math.sin(t * Math.PI * 5.4 - p * 0.72 + 1.3) * 0.27
                + Math.sin(t * Math.PI * 9.1 + p * 1.4 + 2.1) * 0.11;
            return ribbon.base * h + wave * ampPx;
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, Math.max(0, w), Math.max(0, h));
            if (w <= 0 || h <= 0)
                return;

            const e = Math.max(0, Math.min(1, root.energy));
            const glow = 0.22 + 0.78 * Math.min(1, e * 1.5);

            ctx.globalCompositeOperation = "lighter";

            for (let r = 0; r < root.ribbons.length; ++r) {
                const ribbon = root.ribbons[r];
                const color = root.ribbonColor(ribbon.color);
                const amp = h * (0.22 + 0.44 * e) * ribbon.amp;
                const half = h * ribbon.thick * (0.45 + 0.75 * e);
                const centerY = ribbon.base * h;
                const top = Math.max(0, centerY - amp - half);
                const bottom = Math.min(h, centerY + amp + half);

                const step = Math.max(4, Math.floor(w / 140));
                ctx.beginPath();
                for (let x = -step; x <= w + step; x += step) {
                    const y = canvas.ribbonY(x / w, ribbon, amp, h) - half;
                    if (x === -step)
                        ctx.moveTo(x, y);
                    else
                        ctx.lineTo(x, y);
                }
                for (let x = w + step; x >= -step; x -= step)
                    ctx.lineTo(x, canvas.ribbonY(x / w, ribbon, amp, h) + half);
                ctx.closePath();

                const grad = ctx.createLinearGradient(0, top, 0, bottom);
                const mid = Math.max(0.28, Math.min(0.78, 0.42 + 0.34 * e));
                grad.addColorStop(0, canvas.rgba(color, 0));
                grad.addColorStop(0.32, canvas.rgba(color, mid * 0.55 * glow));
                grad.addColorStop(0.5, canvas.rgba(color, mid * glow));
                grad.addColorStop(0.68, canvas.rgba(color, mid * 0.55 * glow));
                grad.addColorStop(1, canvas.rgba(color, 0));
                ctx.fillStyle = grad;
                ctx.fill();
            }

            ctx.globalCompositeOperation = "source-over";
        }
    }
}
