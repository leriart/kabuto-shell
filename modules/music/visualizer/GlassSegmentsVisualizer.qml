import QtQuick
import "../../../theme"

/*
  Segmentos Cristal en GPU, adaptado de GlassSegmentsVisualizer.qml de
  Caparazón Shell (GPL-3.0, ver FORK.md/CONTRIBUTING.md): ecualizador troceado en
  bloques de vidrio con picos y espejo opcionales. Los niveles suavizados
  llegan de VisualizerMotion; aquí sólo se mantiene el peak hold.
*/
Item {
    id: root

    property bool active: false
    property bool playing: false
    property var levels: []
    property real thickness: 0.70
    property real rounding: 1.0
    property int columns: 64
    property int rows: 8
    property bool peaks: false
    property bool mirror: false

    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color surfaceColor: Theme.m3SurfaceContainer

    readonly property int columnCount: Math.max(8,
        Math.min(128, Math.round(root.columns)))
    readonly property int rowCount: Math.max(4,
        Math.min(12, Math.round(root.rows)))

    property var peakLevels: []

    function clamp01(v) {
        return Math.max(0, Math.min(1, v || 0));
    }

    onPeaksChanged: root.peakLevels = []
    onActiveChanged: {
        if (!root.active)
            root.peakLevels = [];
    }
    onColumnCountChanged: root.peakLevels = []

    // Sin Timer propio: VisualizerMotion emite `ticked(dt)` con el reloj
    // compartido y aquí sólo se integra el peak hold.
    function step(dt) {
        if (!root.peaks || !root.active || !root.visible)
            return;
        root.tickPeaks(dt);
    }

    function tickPeaks(dt) {
        const delta = isFinite(dt)
            ? Math.max(0.001, Math.min(0.1, Number(dt))) : 0.033;
        const columns = root.columnCount;
        const lv = root.levels || [];
        const peaks = root.peakLevels.length === columns
            ? root.peakLevels.slice()
            : new Array(columns).fill(0);
        for (let i = 0; i < columns; ++i) {
            const level = i < lv.length ? root.clamp01(lv[i]) : 0;
            peaks[i] = Math.max(level, peaks[i] - delta * 0.42);
        }
        root.peakLevels = peaks;
    }

    readonly property var texLevels: {
        const packed = new Array(128);
        const lv = root.levels || [];
        for (let i = 0; i < 128; ++i)
            packed[i] = i < lv.length ? root.clamp01(lv[i]) : 0;
        return packed;
    }
    readonly property var texPeaks: {
        const packed = new Array(128);
        const pk = root.peakLevels;
        for (let i = 0; i < 128; ++i)
            packed[i] = i < pk.length ? root.clamp01(pk[i]) : 0;
        return packed;
    }

    LevelsTexture {
        id: dataTexture
        active: root.active && root.visible
        levels: root.texLevels
        peaks: root.texPeaks
        rows: root.peaks ? 2 : 1
    }

    ShaderEffect {
        anchors.fill: parent

        property var uData: dataTexture.texture
        property int uColumns: root.columnCount
        property real uThickness: root.thickness
        property real uRounding: root.rounding
        property real uW: Math.max(1, width)
        property real uH: Math.max(1, height)
        property int uRows: root.rowCount
        property int uPeaks: root.peaks ? 1 : 0
        property int uMirror: root.mirror ? 1 : 0
        property color uPrimary: root.primaryColor
        property color uSecondary: root.secondaryColor
        property color uTertiary: root.tertiaryColor
        property color uSurface: root.surfaceColor

        vertexShader: "glasssegments.vert.qsb"
        fragmentShader: "glasssegments.frag.qsb"
    }
}
