import QtQuick
import "../theme"

/*
  Superficie Duelo Arcade para barra, dock, menú, submenú y tarjetas,
  usada como `layer.effect` de la silueta: bandas diagonales de color,
  semitono a 45° que crece hacia abajo a la derecha, brillo cálido de
  marquesina arriba, marco doble (tinta + oro/carmesí) y chevrones
  diagonales cerca del borde. Estática, sin animación.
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
    property real outline: 3.0
    property real halftone: 0.7
    property real flash: 0.35
    property real tint: 0.18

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
    property real uHalftone: root.halftone
    property real uFlash: root.flash
    property real uTint: root.tint

    vertexShader: Qt.resolvedUrl("duelo.vert.qsb")
    fragmentShader: Qt.resolvedUrl("duelo.frag.qsb")
}
