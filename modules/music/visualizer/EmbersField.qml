import QtQuick
import "../../../theme"

/*
  Brasas — partículas cálidas que ascienden desde el borde inferior de la caja.

  Adaptado al motor de Kabuto a partir de EmbersVisualizer.qml de Caparazón
  Shell (GPL-3.0, mismo linaje que Kabuto; ver CONTRIBUTING.md). Recibe los niveles
  ya suavizados de VisualizerMotion y los colores de VisualizerView; no
  consulta el sampler ni tiene colores fijos.

  La densidad y la velocidad crecen con la energía del espectro: en silencio
  casi no nacen brasas y en los picos salen disparadas. Cada brasa oscila
  lateralmente, parpadea y se apaga antes de salir por arriba; máximo 90.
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

    property var embers: []
    property real energy: 0
    property real spawnAcc: 0
    property real lastTick: 0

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

    function step() {
        const now = Date.now() / 1000;
        const dt = root.lastTick > 0
            ? Math.min(0.1, Math.max(0.008, now - root.lastTick))
            : 0.033;
        root.lastTick = now;

        const lv = root.levels || [];
        let sum = 0;
        for (let i = 0; i < lv.length; ++i)
            sum += root.levelAt(lv, i);
        const mean = lv.length > 0 ? sum / lv.length : 0;
        const target = Math.min(1, Math.pow(mean * 2.1, 1.15));
        root.energy += (target - root.energy)
            * (target > root.energy ? 0.35 : 0.07);

        const e = root.energy;
        const w = Math.max(1, root.width);
        const h = Math.max(1, root.height);

        const baseRate = root.playing ? 7 : 1.5;
        root.spawnAcc += dt * (baseRate + 60 * Math.pow(e, 1.25));
        const embers = root.embers.slice();
        while (root.spawnAcc >= 1 && embers.length < 90) {
            root.spawnAcc -= 1;
            embers.push({
                x: Math.random() * w,
                y: h + 4 + Math.random() * 10,
                vy: -(26 + Math.random() * 40 + 68 * e),
                vx: (Math.random() - 0.5) * 16,
                size: 1.0 + Math.pow(Math.random(), 1.6) * 3.2,
                tint: Math.random(),
                seed: Math.random() * 1000,
                age: 0,
                maxAge: 2.4 + Math.random() * 2.6
            });
        }
        if (root.spawnAcc > 4)
            root.spawnAcc = 4;

        const next = [];
        for (let i = 0; i < embers.length; ++i) {
            const p = embers[i];
            p.age += dt;
            p.vy *= 1 - 0.1 * dt;
            p.x += (p.vx + Math.sin(p.age * 2.3 + p.seed) * 10) * dt;
            p.y += p.vy * dt;
            if (p.y > -12 && p.age < p.maxAge)
                next.push(p);
        }
        root.embers = next;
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

            const embers = root.embers;
            if (embers.length === 0)
                return;

            for (let i = 0; i < embers.length; ++i) {
                const p = embers[i];
                const fadeIn = Math.min(1, p.age / 0.22);
                const fadeOut = Math.min(1, (p.maxAge - p.age) / 0.9);
                const flicker = 0.72 + 0.28 * Math.sin(p.age * 13 + p.seed * 7);
                const a = Math.max(0, Math.min(1, fadeIn * fadeOut)) * flicker;
                if (a <= 0.02)
                    continue;

                const body = root.mix(root.primaryColor, root.tertiaryColor,
                    p.tint);
                const core = root.mix(body, root.highlightColor,
                    0.45 + 0.4 * (1 - p.tint));

                ctx.beginPath();
                ctx.fillStyle = canvas.rgba(body, 0.16 * a);
                ctx.arc(p.x, p.y, p.size * 3.4, 0, Math.PI * 2);
                ctx.fill();

                ctx.beginPath();
                ctx.fillStyle = canvas.rgba(body, 0.85 * a);
                ctx.arc(p.x, p.y, p.size, 0, Math.PI * 2);
                ctx.fill();

                ctx.beginPath();
                ctx.fillStyle = canvas.rgba(core, 0.9 * a);
                ctx.arc(p.x, p.y, p.size * 0.5, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }
}
