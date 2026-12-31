import QtQuick
import "../../../theme"

/*
  Núcleo Cristal en GPU, adaptado de GlassSolidVisualizer.qml de Caparazón
  Shell (GPL-3.0, ver FORK.md/CONTRIBUTING.md): barras sólidas talladas en vidrio.
  Los niveles ya suavizados llegan de VisualizerMotion; la CPU sólo los pasa
  a una textura 128×1 y el shader dibuja el bisel, filo, cáustica y grano.
*/
Item {
    id: root

    property bool active: false
    property bool playing: false
    property var levels: []
    property real thickness: 0.70
    property real rounding: 1.0
    property int columns: 128

    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color surfaceColor: Theme.m3SurfaceContainer

    readonly property int columnCount: Math.max(8,
        Math.min(128, Math.round(root.columns)))

    function clamp01(v) {
        return Math.max(0, Math.min(1, v || 0));
    }

    readonly property var texLevels: {
        const packed = new Array(128);
        const lv = root.levels || [];
        for (let i = 0; i < 128; ++i)
            packed[i] = i < lv.length ? root.clamp01(lv[i]) : 0;
        return packed;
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
        property int uColumns: root.columnCount
        property real uThickness: root.thickness
        property real uRounding: root.rounding
        property real uW: Math.max(1, width)
        property real uH: Math.max(1, height)
        property color uPrimary: root.primaryColor
        property color uSecondary: root.secondaryColor
        property color uTertiary: root.tertiaryColor
        property color uSurface: root.surfaceColor

        vertexShader: "glasssolid.vert.qsb"
        fragmentShader: "glasssolid.frag.qsb"
    }
}
