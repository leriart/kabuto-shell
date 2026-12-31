import QtQuick
import "../theme"

// Máscara Pixel 8 Bits para StyledSurface (ver StyledComicMask.qml).
Canvas {
    id: maskCanvas

    property Item host: null

    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.effect: PixelSurface {
        uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)
        uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)
        fill: maskCanvas.host ? maskCanvas.host.shaderPixelFill : Theme.surface
        outline: maskCanvas.host ? maskCanvas.host.shaderPixelOutline : 0
        pixelSize: maskCanvas.host ? maskCanvas.host.shaderPixelSize : 0
        dither: maskCanvas.host ? maskCanvas.host.shaderPixelDither : 0
        tint: maskCanvas.host ? maskCanvas.host.shaderPixelTint : 0
        surfaceColor: maskCanvas.host
            ? maskCanvas.host.shaderSurfaceColor : Theme.surface
        primaryColor: maskCanvas.host
            ? maskCanvas.host.shaderPrimaryColor : Theme.m3Primary
    }
    onPaint: if (maskCanvas.host)
        maskCanvas.host.paintShaderMask(maskCanvas)
}
