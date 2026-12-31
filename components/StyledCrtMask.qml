import QtQuick
import "../theme"

// Máscara Terminal CRT para StyledSurface (ver StyledComicMask.qml).
Canvas {
    id: maskCanvas

    property Item host: null

    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.effect: CrtSurface {
        uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)
        uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)
        fill: maskCanvas.host ? maskCanvas.host.shaderCrtFill : Theme.surface
        outline: maskCanvas.host ? maskCanvas.host.shaderCrtOutline : 0
        scan: maskCanvas.host ? maskCanvas.host.shaderCrtScan : 0
        grille: maskCanvas.host ? maskCanvas.host.shaderCrtGrille : 0
        glow: maskCanvas.host ? maskCanvas.host.shaderCrtGlow : 0
        tint: maskCanvas.host ? maskCanvas.host.shaderCrtTint : 0
        primaryColor: maskCanvas.host
            ? maskCanvas.host.shaderPrimaryColor : Theme.m3Primary
        tertiaryColor: maskCanvas.host
            ? maskCanvas.host.shaderTertiaryColor : Theme.m3Tertiary
    }
    onPaint: if (maskCanvas.host)
        maskCanvas.host.paintShaderMask(maskCanvas)
}
