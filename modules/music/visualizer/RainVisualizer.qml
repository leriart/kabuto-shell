import QtQuick
import "../../../theme"

/*
  Lluvia digital en GPU, adaptada de RainVisualizer.qml de Caparazón Shell
  (GPL-3.0, ver FORK.md/CONTRIBUTING.md): columnas de glifos al ritmo de la música.
  La CPU integra fase y energía sobre los niveles de VisualizerMotion; el
  shader dibuja columnas, estelas y brillo por banda.
*/
Item {
    id: root

    property bool active: false
    property bool playing: false
    property var levels: []
    property real density: 0.6
    property real speed: 1.0

    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color surfaceColor: Theme.m3SurfaceContainer

    property real energy: 0
    property real phase: 0

    readonly property var texLevels: {
        const packed = new Array(128).fill(0);
        const lv = root.levels || [];
        const n = Math.min(128, lv.length);
        for (let i = 0; i < n; ++i)
            packed[i] = Math.max(0, Math.min(1, Number(lv[i]) || 0));
        return packed;
    }

    // Sin Timer propio: VisualizerMotion emite `ticked(dt)` con el reloj
    // compartido que ya respeta cfg.fps y el governor adaptativo.
    function step(dt) {
        const delta = isFinite(dt)
            ? Math.max(0.001, Math.min(0.1, Number(dt))) : 0.033;
        const scale = delta * 60;
        const lv = root.levels || [];
        let sum = 0;
        for (let i = 0; i < lv.length; ++i)
            sum += Number(lv[i]) || 0;
        const mean = lv.length > 0 ? sum / lv.length : 0;
        const target = Math.min(1, Math.pow(mean * 3.2, 0.9));
        const mix = target > root.energy
            ? 1 - Math.pow(1 - 0.28, scale)
            : 1 - Math.pow(1 - 0.06, scale);
        root.energy += (target - root.energy) * mix;
        root.phase += delta * Math.max(0.1, root.speed)
            * (0.55 + 0.95 * root.energy);
    }

    LevelsTexture {
        id: dataTexture
        active: root.active && root.visible
        levels: root.texLevels
        rows: 1
    }

    ShaderEffect {
        anchors.fill: parent

        property var uData: dataTexture.texture
        property real uW: Math.max(1, width)
        property real uH: Math.max(1, height)
        property real uPhase: root.phase
        property real uEnergy: root.energy
        property real uDensity: root.density
        property color uPrimary: root.primaryColor
        property color uTertiary: root.tertiaryColor
        property color uSecondary: root.secondaryColor

        vertexShader: "rain.vert.qsb"
        fragmentShader: "rain.frag.qsb"
    }
}
