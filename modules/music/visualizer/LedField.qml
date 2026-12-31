import QtQuick
import "../../../theme"
import "lib/spectrum.js" as SpectrumMath

/*
  LED — ecualizador de segmentos retro, como un Hi-Fi de los ochenta.

  Adaptado al motor de Kabuto a partir de LedVisualizer.qml de Caparazón Shell
  (GPL-3.0, mismo linaje que Kabuto; ver CONTRIBUTING.md). Recibe los niveles ya
  suavizados de VisualizerMotion y los colores de VisualizerView; no consulta
  el sampler ni tiene colores fijos.

  Columnas de ocho segmentos que se encienden de abajo arriba según el nivel
  de cada banda; el color sube de primario a terciario y un segmento de pico
  (peak hold) decae despacio. Los segmentos apagados no se pintan.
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

    property var peaks: []
    property var smoothLevels: []
    property real lastTick: 0

    onLevelsChanged: if (root.active && root.visible) root.step()
    onActiveChanged: if (root.active && root.visible) canvas.requestPaint()
    onPlayingChanged: if (root.active && root.visible) canvas.requestPaint()
    onVisibleChanged: if (root.visible && root.active) canvas.requestPaint()
    onWidthChanged: {
        root.peaks = [];
        root.smoothLevels = [];
    }

    function mix(a, b, t) {
        const k = Math.max(0, Math.min(1, Number(t) || 0));
        return {
            r: a.r + (b.r - a.r) * k,
            g: a.g + (b.g - a.g) * k,
            b: a.b + (b.b - a.b) * k
        };
    }

    function clamp01(v) {
        const n = Number(v);
        return isFinite(n) ? Math.max(0, Math.min(1, n)) : 0;
    }

    function columnCount() {
        const w = Math.max(1, root.width);
        return Math.max(24, Math.min(56, Math.round(w / 14)));
    }

    function step() {
        const now = Date.now() / 1000;
        const dt = root.lastTick > 0
            ? Math.min(0.1, Math.max(0.008, now - root.lastTick))
            : 0.033;
        root.lastTick = now;

        const columns = root.columnCount();
        const levels = SpectrumMath.resample(root.levels || [], columns);
        const peaks = root.peaks.length === columns
            ? root.peaks.slice()
            : new Array(columns).fill(0);
        const smooth = root.smoothLevels.length === columns
            ? root.smoothLevels.slice()
            : new Array(columns).fill(0);
        const attack = Math.min(1, 1 - Math.exp(-dt * 26));
        for (let i = 0; i < columns; ++i) {
            const level = root.clamp01(levels[i]);
            smooth[i] += (level - smooth[i]) * attack;
            peaks[i] = Math.max(smooth[i], peaks[i] - dt * 0.42);
        }
        root.peaks = peaks;
        root.smoothLevels = smooth;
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

            const columns = root.columnCount();
            const rows = 8;
            const levels = root.smoothLevels.length === columns
                ? root.smoothLevels
                : SpectrumMath.resample(root.levels || [], columns);
            const peaks = root.peaks.length === columns
                ? root.peaks
                : new Array(columns).fill(0);

            const usableH = h * 0.92;
            const segH = usableH / rows;
            const gap = Math.max(2, segH * 0.24);
            const colW = w / columns;
            const segW = Math.max(3, colW * 0.72);
            const xPad = (colW - segW) / 2;

            for (let i = 0; i < columns; ++i) {
                const level = root.clamp01(levels[i]);
                const lit = level * rows;
                const x = i * colW + xPad;

                for (let s = 0; s < rows; ++s) {
                    const y = h - (s + 1) * segH + gap / 2;
                    const segHReal = segH - gap;
                    const on = lit - s;
                    const color = root.mix(root.primaryColor,
                        root.tertiaryColor, s / (rows - 1));

                    if (on >= 1) {
                        ctx.fillStyle = canvas.rgba(color, 1);
                        ctx.fillRect(x, y, segW, segHReal);
                    } else if (on > 0.25) {
                        ctx.fillStyle = canvas.rgba(color, 0.3 + 0.7 * on);
                        ctx.fillRect(x, y, segW, segHReal);
                    }
                }

                const peakRow = Math.floor(
                    root.clamp01(peaks[i]) * rows - 0.001);
                if (peaks[i] > 0.06 && peakRow >= 0 && peakRow < rows) {
                    const py = h - (peakRow + 1) * segH + gap / 2;
                    ctx.fillStyle = canvas.rgba(root.mix(
                        root.tertiaryColor, root.highlightColor, 0.45), 0.95);
                    ctx.fillRect(x, py, segW, Math.max(1.5, segH * 0.18));
                }
            }
        }
    }
}
