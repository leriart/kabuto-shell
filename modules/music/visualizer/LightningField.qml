import QtQuick
import "../../../theme"

/*
  Rayos — visualizador de audio con rayos temblorosos, halo y partículas.

  Adaptado al motor de Kabuto a partir de LightningSpectrum.qml de Caparazón
  Shell (GPL-3.0, mismo linaje que Kabuto; ver CONTRIBUTING.md). Los colores llegan
  de la rampa del tema (o de los colores propios del visualizador) y aquí no
  hay ningún color fijo ni dependencia de Ryoku/Ambxst.

  Recibe `levels` ya suavizados (0..1, una entrada por barra) de
  VisualizerMotion; mantiene picos, anillos y partículas con su propio estado
  para que el repintado del Canvas se detenga al quedarse en silencio.
*/
Item {
    id: root

    property var levels: []
    property bool active: true
    // Si es false, las barras caen a cero y el Canvas deja de repintarse.
    property bool playing: true
    property int barCount: 48
    // Ritmo máximo del Canvas (el governor adaptativo puede bajarlo).
    property int fps: 30
    // Intensidad del temblor y las ramificaciones (0..1).
    property real intensity: 0.7
    property color colorLow: Theme.m3Primary
    property color colorMid: Theme.m3Primary
    property color colorHigh: Theme.m3Tertiary

    property real maxHeightRatio: 0.78
    readonly property real maxBarHeight: Math.max(12, height * maxHeightRatio)
    readonly property real baseY: Math.max(
        16, height - Math.min(22, Math.max(8, height * 0.07)))
    readonly property real sidePad: Math.min(26, Math.max(8, width * 0.025))

    // Estado por barra: altura suavizada, pico que cae y partículas.
    property var barStates: []
    property real bass: 0
    property real lastTick: 0
    property bool needsRepaint: false

    Timer {
        id: updateTimer
        running: root.active && root.visible && (root.playing || root.needsRepaint)
        interval: Math.max(16, Math.round(1000 / Math.max(1, root.fps)))
        repeat: true
        onTriggered: root.update()
    }

    onBarCountChanged: {
        root.barStates = [];
        root.needsRepaint = false;
    }

    function update() {
        const now = Date.now() / 1000;
        const dt = root.lastTick > 0
            ? Math.min(0.1, Math.max(0.008, now - root.lastTick))
            : 0.033;
        root.lastTick = now;

        const bars = Math.max(1, root.barCount);
        if (root.barStates.length !== bars) {
            const fresh = [];
            for (let i = 0; i < bars; ++i)
                fresh.push({ h: 0, pk: 0, hold: 0, last: -9, particles: [] });
            root.barStates = fresh;
        }

        const src = root.levels || [];
        let bassSum = 0;
        let anyActivity = false;
        let liveParticles = 0;

        for (let i = 0; i < bars; ++i) {
            const state = root.barStates[i];
            const raw = Number(src[i]);
            const target = root.playing
                ? Math.max(0, Math.min(1, isFinite(raw) ? raw : 0))
                : 0;
            if (i < 8)
                bassSum += target;

            const h = state.h;
            if (target > h)
                state.h += (target - h) * Math.min(1, dt * 16);
            else
                state.h = Math.max(target, h - dt * 1.4);

            if (state.h > 0.02)
                anyActivity = true;

            // Picos y partículas que se desprenden al picar.
            if (state.h > state.pk + 0.012 && state.h > 0.15) {
                state.pk = state.h;
                state.hold = 0.42;
                if (now - state.last > 0.35 && liveParticles < 140) {
                    const x = root.sidePad
                        + (i + 0.5) * Math.max(1, width - 2 * root.sidePad) / bars;
                    const y = root.baseY - state.h * root.maxBarHeight;
                    state.particles.push({
                        x: x, y: y, age: 0,
                        life: 1.1 + Math.random() * 0.7,
                        dx: (Math.random() - 0.5) * 12
                    });
                    state.last = now;
                }
            } else if (state.hold > 0) {
                state.hold -= dt;
            } else {
                state.pk = Math.max(0, state.pk - dt * 0.28);
            }

            liveParticles += state.particles.length;
            for (let j = state.particles.length - 1; j >= 0; --j) {
                const p = state.particles[j];
                p.age += dt;
                p.y -= 26 * dt;
                p.x += p.dx * dt;
                if (p.age > p.life)
                    state.particles.splice(j, 1);
            }
        }

        const bassAvg = bars > 0
            ? bassSum / Math.min(8, bars) : 0;
        root.bass += (bassAvg - root.bass) * Math.min(1, dt * 8);
        root.needsRepaint = root.active
            && (root.playing || anyActivity || liveParticles > 0);
        if (root.active)
            lightningCanvas.requestPaint();
    }

    function hashNoise(n) {
        const s = Math.sin(n * 127.1) * 43758.5453;
        return s - Math.floor(s);
    }

    // Convierte un color QML en una cadena CSS con canales r,g,b y alfa,
    // sin valores hex fijos en el código.
    function css(color, alpha) {
        const c = color || Theme.m3Primary;
        const a = Math.max(0, Math.min(1, Number(alpha) || 0));
        const r = Math.round(Math.max(0, Math.min(1, c.r)) * 255);
        const g = Math.round(Math.max(0, Math.min(1, c.g)) * 255);
        const b = Math.round(Math.max(0, Math.min(1, c.b)) * 255);
        const prefix = "rgb" + "a(";
        return prefix + r + "," + g + "," + b + "," + a.toFixed(3) + ")";
    }

    Canvas {
        id: lightningCanvas
        anchors.fill: parent
        visible: root.active
        renderStrategy: Canvas.Threaded
        renderTarget: Canvas.FramebufferObject

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0) {
                ctx.clearRect(0, 0, Math.max(0, w), Math.max(0, h));
                return;
            }
            ctx.clearRect(0, 0, w, h);

            const baseY = root.baseY;
            const maxH = root.maxBarHeight;
            const pad = root.sidePad;
            const bars = Math.max(1, root.barCount);
            const inten = Math.max(0, Math.min(1, root.intensity));
            const now = Date.now() / 1000;
            const slice = Math.floor(now * 16);
            const cLow = root.colorLow;
            const cMid = root.colorMid;
            const cHigh = root.colorHigh;

            // Resplandor inferior que respira con los graves.
            const glowH = Math.min(h, 150);
            const grad = ctx.createLinearGradient(0, h - glowH, 0, h);
            grad.addColorStop(0, root.css(cLow, 0));
            grad.addColorStop(1, root.css(cMid, 0.28 + root.bass * 0.5));
            ctx.fillStyle = grad;
            ctx.fillRect(0, h - glowH, w, glowH);

            const radialR = Math.max(1, w * 0.55);
            const radialH = Math.min(200, h);
            const radial = ctx.createRadialGradient(
                w / 2, h + 10, 10, w / 2, h + 10, radialR);
            radial.addColorStop(0, root.css(cMid, 0.35 + root.bass * 0.45));
            radial.addColorStop(1, root.css(cLow, 0));
            ctx.fillStyle = radial;
            ctx.fillRect(0, Math.max(0, h - 200), w, radialH);

            // Línea base: halo ancho translúcido y núcleo con degradado
            // (doble trazo, sin sombra difusa del Canvas).
            const lineY = Math.min(h - 2, baseY + 5);
            const lineGrad = ctx.createLinearGradient(0, 0, w, 0);
            lineGrad.addColorStop(0, root.css(cMid, 0));
            lineGrad.addColorStop(0.2, root.css(cMid, 0.9));
            lineGrad.addColorStop(0.5, root.css(cHigh, 1));
            lineGrad.addColorStop(0.8, root.css(cMid, 0.9));
            lineGrad.addColorStop(1, root.css(cMid, 0));
            ctx.strokeStyle = root.css(cMid, 0.32);
            ctx.lineWidth = 6;
            ctx.beginPath();
            ctx.moveTo(10, lineY);
            ctx.lineTo(w - 10, lineY);
            ctx.stroke();
            ctx.strokeStyle = lineGrad;
            ctx.lineWidth = 2;
            ctx.beginPath();
            ctx.moveTo(10, lineY);
            ctx.lineTo(w - 10, lineY);
            ctx.stroke();

            // Rayos.
            ctx.save();
            ctx.globalCompositeOperation = "lighter";
            ctx.lineJoin = "round";
            ctx.lineCap = "round";

            const rayGrad = ctx.createLinearGradient(0, baseY, 0, baseY - maxH);
            rayGrad.addColorStop(0, root.css(cLow, 1));
            rayGrad.addColorStop(0.55, root.css(cMid, 1));
            rayGrad.addColorStop(1, root.css(cHigh, 1));

            function drawPath(pts) {
                ctx.beginPath();
                ctx.moveTo(pts[0][0], pts[0][1]);
                for (let q = 1; q < pts.length; ++q)
                    ctx.lineTo(pts[q][0], pts[q][1]);
            }

            const ampBase = bars > 60 ? 3.5 : 5.5;
            for (let i = 0; i < root.barStates.length; ++i) {
                const state = root.barStates[i];
                if (state.h < 0.02)
                    continue;

                const x = pad + (i + 0.5) * Math.max(1, w - 2 * pad) / bars;
                const tgHeight = state.h;
                const pkHeight = state.pk;
                const top = baseY - tgHeight * maxH;
                const segs = Math.max(2, Math.round((baseY - top) / 10));

                const pts = [];
                for (let k = 0; k <= segs; ++k) {
                    const f = k / segs;
                    const amp = ampBase * inten * Math.sin(Math.PI * f)
                        * (0.4 + 0.6 * tgHeight);
                    const dx = (root.hashNoise(i * 31 + k * 7 + slice * 13) - 0.5)
                        * 2 * amp;
                    pts.push([x + dx, baseY - (baseY - top) * f]);
                }

                const s = pkHeight > 0.05
                    ? Math.max(0, Math.min(1,
                        (tgHeight / (pkHeight + 0.001) - 0.9) / 0.1))
                    : 0;

                // Halo: trazo ancho translúcido bajo el núcleo, sin sombra
                // difusa del Canvas (patrón de SwellField).
                ctx.strokeStyle = rayGrad;
                ctx.globalAlpha = 0.4;
                ctx.lineWidth = bars > 60 ? 5 : 6.5;
                drawPath(pts);
                ctx.stroke();

                // Núcleo.
                ctx.globalAlpha = 0.95;
                ctx.strokeStyle = root.css(cHigh, 1);
                ctx.lineWidth = 1;
                drawPath(pts);
                ctx.stroke();
                ctx.globalAlpha = 1;

                // Ramificaciones (núcleo fino, ya sin halo: el trazo conserva
                // el gradiente del rayo).
                ctx.strokeStyle = rayGrad;
                ctx.globalAlpha = 0.85;
                if (inten > 0.15) {
                    for (let k = 2; k < segs - 1; ++k) {
                        if (root.hashNoise(i * 13 + k * 5 + slice * 3)
                                > 0.94 - 0.07 * inten) {
                            const side = root.hashNoise(i + k + slice) > 0.5
                                ? 1 : -1;
                            const bx = pts[k][0];
                            const by = pts[k][1];
                            ctx.beginPath();
                            ctx.moveTo(bx, by);
                            ctx.lineTo(bx + side * 8, by - 4);
                            ctx.lineTo(bx + side * 14, by - 11);
                            ctx.strokeStyle = root.css(cMid, 0.7);
                            ctx.lineWidth = 0.9;
                            ctx.stroke();
                        }
                    }
                }

                ctx.globalAlpha = 1;

                // Anillo en la punta.
                if (s > 0) {
                    const ringX = pts[segs][0];
                    const ringY = top;
                    const ringR = 2 + 3.2 * s;
                    ctx.beginPath();
                    ctx.arc(ringX, ringY, ringR, 0, 2 * Math.PI);
                    ctx.fillStyle = root.css(cMid, 0.35 * s);
                    ctx.fill();
                    ctx.strokeStyle = root.css(cHigh, 0.35 + 0.65 * s);
                    ctx.lineWidth = 1.4;
                    ctx.stroke();
                }

                // Marca del pico que cae.
                if (pkHeight > tgHeight + 0.04) {
                    const px = pad + (i + 0.5)
                        * Math.max(1, w - 2 * pad) / bars;
                    const py = baseY - pkHeight * maxH;
                    ctx.beginPath();
                    ctx.arc(px, py, 1.8, 0, 2 * Math.PI);
                    ctx.fillStyle = root.css(cHigh, 0.85);
                    ctx.fill();
                }
            }

            // Partículas.
            for (let i = 0; i < root.barStates.length; ++i) {
                const particles = root.barStates[i].particles;
                for (let j = 0; j < particles.length; ++j) {
                    const p = particles[j];
                    const a = Math.max(0, 1 - p.age / p.life);
                    const ringR = 1.2 + 3 * a;
                    ctx.beginPath();
                    ctx.arc(p.x, p.y, ringR, 0, 2 * Math.PI);
                    ctx.fillStyle = root.css(cMid, 0.35 * a);
                    ctx.fill();
                    ctx.strokeStyle = root.css(cHigh, a);
                    ctx.lineWidth = 1.4;
                    ctx.stroke();
                }
            }
            ctx.restore();
        }
    }
}
