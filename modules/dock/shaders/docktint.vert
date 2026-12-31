#version 440

// Vértice del tinte y estilos de iconos del dock de Kabuto Shell (GPL-3.0).
// Implementación original de Kabuto Shell: transporta la coordenada de textura
// del icono al fragment shader que aplica el plan de recolor.
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float paletteSize;
    float intensity;
    float sharpness;
    float mode;
    float contrastFloor;
    float detail;
    vec4 tintColor;
    vec4 shadowColor;
    vec4 highlightColor;
    vec4 surfaceColor;
} ubuf;

void main() {
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = ubuf.qt_Matrix * qt_Vertex;
}
