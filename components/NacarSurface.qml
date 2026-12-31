import QtQuick
import "../theme"

/*
  Superficie Nácar lunar (original de Kabuto Shell, GPL-3.0) para barra,
  dock, menú, submenú y tarjetas. Se usa como `layer.effect` de la
  silueta: vidrio opalino y madreperla iridiscente con base perlada,
  bandas suaves rosa/aqua/lila, brillo especular diagonal, remolinos
  nacarados, motas tenues y borde liláceo con luz interior. Estático,
  sin animación; solo tokens del tema.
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
    property real outline: 1.5
    property real iridescence: 0.8
    property real shimmer: 0.6
    property real tint: 0.35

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
    property real uIridescence: root.iridescence
    property real uShimmer: root.shimmer
    property real uTint: root.tint

    vertexShader: Qt.resolvedUrl("nacar.vert.qsb")
    fragmentShader: Qt.resolvedUrl("nacar.frag.qsb")
}
