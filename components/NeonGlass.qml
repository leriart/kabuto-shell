import QtQuick
import "../theme"

/*
  Cristal de Neón sobre cristal, adaptado de LiquidGlass.qml de
  Caparazon Shell (GPL-3.0): velo translúcido, bisel iluminado, luz
  cáustica y borde luminoso de neón con el acento de la paleta. Se usa
  como ShaderEffect de máscara: la silueta de StyledSurface aporta el
  alfa y el shader sustituye el relleno por el vidrio.
*/
ShaderEffect {
    id: root

    property var source

    property bool active: true
    property real speed: 1.0
    property real glassAlpha: 0.62
    property real bevel: 6
    property real rim: 0.34
    property real veil: 0.80
    property real gloss: 1.0
    property real shimmer: 0
    property real slope: 0.7
    property real ao: 0.55
    property real caustic: 0.4
    property real fill: 0.25
    property real thickness: 0.35
    property real corner: 0.6
    property real tint: 0.18
    property real grain: 0.028
    property real accentFill: 0.0
    property real borderStrength: 0.0
    // Variantes del cristal de Caparazon: Neón (borde luminoso) o Anime
    // (luces blancas puras y cel shading); comparten el mismo shader.
    property real neonAmount: 1.0
    property real animeAmount: 0.0
    // Colores opcionales para las vistas previas de otros perfiles; en
    // el perfil activo resuelven a los tokens M3 del tema.
    property color surfaceColor: Theme.m3Surface
    property color primaryColor: Theme.m3Primary
    property color secondaryColor: Theme.m3Secondary
    property color tertiaryColor: Theme.m3Tertiary

    property real uW: Math.max(1, width)
    property real uH: Math.max(1, height)
    property real uTime: 0
    property real uBorder: borderStrength
    property real uAlpha: glassAlpha
    property color uSurface: root.surfaceColor
    property color uPrimary: root.primaryColor
    property color uSecondary: root.secondaryColor
    property color uTertiary: root.tertiaryColor
    property real uBevel: bevel
    property real uRim: rim
    property real uGloss: gloss
    property real uShimmer: shimmer
    property real uVeil: veil
    property real uThickness: thickness
    property real uSlope: slope
    property real uAo: ao
    property real uCaustic: caustic
    property real uFill: fill
    property real uCorner: corner
    property real uTint: tint
    property real uGrain: grain
    property real uAccentFill: accentFill
    property real uAnime: root.animeAmount
    property real uNeon: root.neonAmount

    vertexShader: Qt.resolvedUrl("liquidglass.vert.qsb")
    fragmentShader: Qt.resolvedUrl("liquidglass.frag.qsb")
}
