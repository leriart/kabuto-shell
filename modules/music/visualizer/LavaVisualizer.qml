import QtQuick
import "../../../theme"

/*
  Lava / Metaballs en GPU, adaptada de LavaVisualizer.qml de Caparazón Shell
  (GPL-3.0, ver FORK.md/CONTRIBUTING.md): burbujas de lava que hierven con los
  graves. La CPU integra fase y envolventes sobre los niveles de
  VisualizerMotion; el shader suma seis campos metaball por píxel.
*/
Item {
    id: root

    property bool active: false
    property bool playing: false
    property var levels: []
    property real lavaScale: 1.0
    property real speed: 1.0

    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color surfaceColor: Theme.m3SurfaceContainer

    property real energy: 0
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
        let sum = 0;
        let bassSum = 0;
        let bassN = 0;
        let trebleSum = 0;
        let trebleN = 0;
        const bassEnd = Math.max(1, Math.floor(n * 0.22));
        const trebleStart = Math.max(bassEnd, Math.floor(n * 0.62));
        for (let i = 0; i < n; ++i) {
            const v = Number(lv[i]) || 0;
            sum += v;
            if (i < bassEnd) {
                bassSum += v;
                bassN += 1;
            }
            if (i >= trebleStart) {
                trebleSum += v;
                trebleN += 1;
            }
        }
        const mean = n > 0 ? sum / n : 0;
        const energyT = Math.min(1, Math.pow(mean * 3.2, 0.9));
        const bassT = bassN > 0 ? Math.min(1, (bassSum / bassN) * 3.4) : 0;
        const trebleT = trebleN > 0
            ? Math.min(1, (trebleSum / trebleN) * 4.0) : 0;

        const energyMix = energyT > root.energy
            ? 1 - Math.pow(1 - 0.26, scale)
            : 1 - Math.pow(1 - 0.06, scale);
        const bassMix = bassT > root.bass
            ? 1 - Math.pow(1 - 0.34, scale)
            : 1 - Math.pow(1 - 0.06, scale);
        const trebleMix = trebleT > root.treble
            ? 1 - Math.pow(1 - 0.30, scale)
            : 1 - Math.pow(1 - 0.05, scale);
        root.energy += (energyT - root.energy) * energyMix;
        root.bass += (bassT - root.bass) * bassMix;
        root.treble += (trebleT - root.treble) * trebleMix;
        root.phase += delta * Math.max(0.1, root.speed)
            * (0.45 + 0.85 * root.bass);
    }

    ShaderEffect {
        anchors.fill: parent

        property real uW: Math.max(1, width)
        property real uH: Math.max(1, height)
        property real uPhase: root.phase
        property real uEnergy: root.energy
        property real uBass: root.bass
        property real uTreble: root.treble
        property real uScale: root.lavaScale
        property color uPrimary: root.primaryColor
        property color uTertiary: root.tertiaryColor
        property color uSecondary: root.secondaryColor

        vertexShader: "lava.vert.qsb"
        fragmentShader: "lava.frag.qsb"
    }
}
