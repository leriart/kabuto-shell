import QtQuick
import "../theme"

/*
  Superficie HUD Orbital para barra, dock, menú, submenú y tarjetas,
  usada como `layer.effect` de la silueta: interfaz sci-fi de pilotaje
  oscura con gradiente de cristal, scanlines horizontales finas, rejilla
  técnica con cruces, brackets en L, ticks de telemetría junto a los
  bordes y filo luminoso primario/cian con halo. Estática, sin animación.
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
    property real outline: 2.0
    property real scan: 0.65
    property real grid: 0.5
    property real tint: 0.25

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
    property real uScan: root.scan
    property real uGrid: root.grid
    property real uTint: root.tint

    vertexShader: Qt.resolvedUrl("orbital.vert.qsb")
    fragmentShader: Qt.resolvedUrl("orbital.frag.qsb")
}
