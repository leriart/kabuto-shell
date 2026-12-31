import QtQuick
import "../theme"

// Máscara de cristal de neón/anime para StyledSurface (ver StyledComicMask.qml).
Canvas {
    id: maskCanvas

    property Item host: null

    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.effect: NeonGlass {
        uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)
        uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)
        glassAlpha: maskCanvas.host ? maskCanvas.host.shaderGlassAlpha : 0
        veil: maskCanvas.host ? maskCanvas.host.shaderGlassVeil : 0
        tint: maskCanvas.host ? maskCanvas.host.shaderGlassTint : 0
        rim: maskCanvas.host ? maskCanvas.host.shaderGlassRim : 0
        gloss: maskCanvas.host ? maskCanvas.host.shaderGlassGloss : 0
        corner: maskCanvas.host ? maskCanvas.host.shaderGlassCorner : 0
        grain: maskCanvas.host ? maskCanvas.host.shaderGlassGrain : 0
        accentFill: maskCanvas.host
            ? maskCanvas.host.shaderGlassAccentFill : 0
        borderStrength: 0.0
        neonAmount: maskCanvas.host && maskCanvas.host.shaderAnimeGlass
            ? 0.0 : 1.0
        animeAmount: maskCanvas.host && maskCanvas.host.shaderAnimeGlass
            ? 1.0 : 0.0
        surfaceColor: maskCanvas.host
            ? maskCanvas.host.shaderGlassSurfaceColor : Theme.surface
        primaryColor: maskCanvas.host
            ? maskCanvas.host.shaderPrimaryColor : Theme.m3Primary
        secondaryColor: maskCanvas.host
            ? maskCanvas.host.shaderSecondaryColor : Theme.m3Secondary
        tertiaryColor: maskCanvas.host
            ? maskCanvas.host.shaderTertiaryColor : Theme.m3Tertiary
    }
    onPaint: if (maskCanvas.host)
        maskCanvas.host.paintShaderMask(maskCanvas)
}
