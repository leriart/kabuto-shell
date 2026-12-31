import QtQuick
import "../theme"

// Máscara Tinta Acuarela para StyledSurface (ver StyledComicMask.qml).
Canvas {
    id: maskCanvas

    property Item host: null

    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.effect: AcuarelaSurface {
        uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)
        uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)
        fill: maskCanvas.host ? maskCanvas.host.shaderWashFill : Theme.surface
        outline: maskCanvas.host ? maskCanvas.host.shaderWashOutline : 0
        wash: maskCanvas.host ? maskCanvas.host.shaderWashAmount : 0
        grain: maskCanvas.host ? maskCanvas.host.shaderWashGrain : 0
        tint: maskCanvas.host ? maskCanvas.host.shaderWashTint : 0
        surfaceColor: maskCanvas.host
            ? maskCanvas.host.shaderSurfaceColor : Theme.surface
        primaryColor: maskCanvas.host
            ? maskCanvas.host.shaderPrimaryColor : Theme.m3Primary
        tertiaryColor: maskCanvas.host
            ? maskCanvas.host.shaderTertiaryColor : Theme.m3Tertiary
    }
    onPaint: if (maskCanvas.host)
        maskCanvas.host.paintShaderMask(maskCanvas)
}
