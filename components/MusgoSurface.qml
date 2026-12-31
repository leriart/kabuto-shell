import QtQuick
import "../theme"

/*
  Superficie Musgo Umbrío para barra, dock, menú, submenú y tarjetas,
  usada como `layer.effect` de la silueta: musgo húmedo orgánico con
  esporas en dos escalas, gotas de rocío y borde suave. Estático.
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
    property real outline: 2.5
    property real spores: 0.65
    property real dew: 0.65
    property real tint: 0.55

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
    property real uSpores: root.spores
    property real uDew: root.dew
    property real uTint: root.tint

    vertexShader: Qt.resolvedUrl("musgo.vert.qsb")
    fragmentShader: Qt.resolvedUrl("musgo.frag.qsb")
}
