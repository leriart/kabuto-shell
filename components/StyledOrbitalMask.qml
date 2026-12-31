import QtQuick
import "../theme"

// Máscara HUD Orbital para StyledSurface (ver StyledComicMask.qml).
Canvas {
    id: maskCanvas

    property Item host: null

    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.effect: OrbitalSurface {
        uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)
        uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)
        fill: maskCanvas.host ? maskCanvas.host.surfaceFill : Theme.surface
        ink: maskCanvas.host ? maskCanvas.host.itemColor : Theme.text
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
