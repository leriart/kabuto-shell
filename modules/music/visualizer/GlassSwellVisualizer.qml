import QtQuick
import "../../../theme"

/*
  Oleaje Cristal en GPU, adaptado de GlassSwellVisualizer.qml de Caparazón
  Shell (GPL-3.0, ver FORK.md/CONTRIBUTING.md): la ola de Oleaje esculpida en
  vidrio translúcido con bisel iluminado, filo perla y cáustica interior.
  La CPU integra fase y envolventes sobre los niveles de VisualizerMotion.
*/
Item {
    id: root

    property bool active: false
    property bool playing: false
    property var levels: []
    property real thickness: 0.72

    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color surfaceColor: Theme.m3SurfaceContainer

    property real bass: 0
    property real treble: 0
    property real phase: 0

    // Sin Timer propio: VisualizerMotion emite `ticked(dt)` con el reloj
    // compartido que ya respeta cfg.fps y el governor adaptativo.
    function step(dt) {
        const delta = isFinite(dt)
            ? Math.max(0.001, Math.min(0.1, Number(dt))) : 0.033;
        const scale = delta * 60;
        const lv = root.levels || [];
        const n = lv.length;

        let bassSum = 0;
        const bassN = Math.max(1, Math.floor(n * 0.22));
        for (let i = 0; i < bassN; ++i)
            bassSum += Number(lv[i]) || 0;
        const bassTarget = Math.min(1, (bassSum / bassN) * 3.2);

        let trebleSum = 0;
        const trebleStart = Math.max(bassN, Math.floor(n * 0.62));
        for (let i = trebleStart; i < n; ++i)
            trebleSum += Number(lv[i]) || 0;
        const trebleTarget = n - trebleStart > 0
            ? Math.min(1, (trebleSum / (n - trebleStart)) * 4.0)
            : 0;

        const bassMix = bassTarget > root.bass
            ? 1 - Math.pow(1 - 0.34, scale)
            : 1 - Math.pow(1 - 0.06, scale);
        const trebleMix = trebleTarget > root.treble
            ? 1 - Math.pow(1 - 0.32, scale)
            : 1 - Math.pow(1 - 0.05, scale);
        root.bass += (bassTarget - root.bass) * bassMix;
        root.treble += (trebleTarget - root.treble) * trebleMix;
        root.phase += delta * (1.0 + root.treble * 2.4);
    }

    ShaderEffect {
        anchors.fill: parent
        property real uPhase: root.phase
        property real uSpan: 0.10
            + (Math.max(0.10, Math.min(0.90, root.thickness)) - 0.10)
            * Math.pow(root.bass, 0.85)
        property real uPixelH: Math.max(1, height)
        property real uW: Math.max(1, width)
        property real uH: Math.max(1, height)
        property color uPrimary: root.primaryColor
        property color uSecondary: root.secondaryColor
        property color uTertiary: root.tertiaryColor
        property color uSurface: root.surfaceColor

        vertexShader: "glassswell.vert.qsb"
        fragmentShader: "glassswell.frag.qsb"
    }
}
