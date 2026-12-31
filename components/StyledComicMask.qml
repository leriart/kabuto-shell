import QtQuick
import "../theme"

// Máscara de shader cargada por StyledSurface sólo cuando el perfil la pide.
// Mantener las máscaras fuera de StyledSurface evita crear 13 Component por
// cada superficie instanciada; `host` es la StyledSurface dueña.
Canvas {
    id: maskCanvas

    property Item host: null

    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.effect: ComicSurface {
        uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)
        uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)
        fill: maskCanvas.host ? maskCanvas.host.shaderComicFill : Theme.surface
        outline: maskCanvas.host ? maskCanvas.host.shaderComicOutline : 0
        dotAmount: maskCanvas.host ? maskCanvas.host.shaderComicDots : 0
        shine: maskCanvas.host ? maskCanvas.host.shaderComicShine : 0
        tint: maskCanvas.host ? maskCanvas.host.shaderComicTint : 0
        surfaceColor: maskCanvas.host
            ? maskCanvas.host.shaderSurfaceColor : Theme.surface
        primaryColor: maskCanvas.host
            ? maskCanvas.host.shaderPrimaryColor : Theme.m3Primary
    }
    onPaint: if (maskCanvas.host)
        maskCanvas.host.paintShaderMask(maskCanvas)
}
