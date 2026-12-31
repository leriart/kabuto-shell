import QtQuick
import "../theme"

/*
  Superficie Cauce de luz (original de Kabuto Shell, GPL-3.0) para barra,
  dock, menú, submenú y tarjetas. Se usa como `layer.effect` de la
  silueta: arquitectura líquida de canales diagonales a 135° con muros
  luminosos, haces de luz por canal, cáustica sutil sobre cristal oscuro
  y borde primario con glow interior y tinta. Estático, sin animación;
  solo tokens del tema.
*/
ShaderEffect {
    id: root

    // Textura de la silueta; Qt la conecta al layer que usa este efecto.
    property var source

    property color fill: Theme.surface
    property color ink: Theme.m3OnSurface
    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary
    property color shadeColor: Qt.darker(root.fill, 1.75)
    property color lightColor: Qt.lighter(root.fill, 1.45)
    property real outline: 2.2
    property real channels: 0.8
    property real flow: 0.8
    property real tint: 0.3

    property real uW: Math.max(1, width)
    property real uH: Math.max(1, height)
    property color uFill: root.fill
    property color uShade: root.shadeColor
    property color uLight: root.lightColor
    property color uInk: root.ink
    property color uPrimary: root.primaryColor
    property color uSecondary: root.secondaryColor
    property color uTertiary: root.tertiaryColor
    property real uOutline: root.outline
    property real uChannels: root.channels
    property real uFlow: root.flow
    property real uTint: root.tint

    vertexShader: Qt.resolvedUrl("cauce.vert.qsb")
    fragmentShader: Qt.resolvedUrl("cauce.frag.qsb")
}
