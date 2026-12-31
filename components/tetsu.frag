#version 440
// Tetsu-Oni: acero cepillado y tinta shōnen con brillo metálico, sombreado
// celular y rayado diagonal; shader original sobre la silueta.
layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uW;
    float uH;
    vec4 uFill;
    vec4 uShade;
    vec4 uLight;
    vec4 uInk;
    vec4 uPrimary;
    vec4 uSecondary;
    vec4 uTertiary;
    float uOutline;
    float uHatch;
    float uSheen;
    float uTint;
};

layout(binding = 1) uniform sampler2D source;

float maskAt(vec2 uv) {
    vec2 P = uv * vec2(uW, uH);
    if (P.x < -0.5 || P.x > uW + 0.5 || P.y < -0.5 || P.y > uH + 0.5)
        return 0.0;
    float a = texture(source, clamp(uv, vec2(0.0), vec2(1.0))).a;
    vec2 pad = clamp(0.5 + min(P, vec2(uW, uH) - P), vec2(0.0), vec2(1.0));
    return a * min(pad.x, pad.y);
}

float edgeDistance(vec2 uv, float reach, vec2 px) {
    float dEdge = reach;
    const int NRAYS = 10;
    const int RSTEPS = 8;
    const float TAU = 6.28318530718;
    for (int k = 0; k < NRAYS; ++k) {
        float ang = (float(k) + 0.5) * (TAU / float(NRAYS));
        vec2 dir = vec2(cos(ang), sin(ang));
        float rPrev = 0.0;
        float aPrev = maskAt(uv);
        for (int st = 1; st <= RSTEPS; ++st) {
            float r = reach * float(st) / float(RSTEPS);
            float a = maskAt(uv + dir * r * px);
            if (a < 0.5 && aPrev >= 0.5) {
                float t = clamp((aPrev - 0.5) / (aPrev - a), 0.0, 1.0);
                dEdge = min(dEdge, rPrev + t * (r - rPrev));
                break;
            }
            rPrev = r;
            aPrev = a;
        }
    }
    return dEdge;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
    float mask = maskAt(v_uv);
    if (mask < 0.004) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 px = vec2(1.0 / max(1.0, uW), 1.0 / max(1.0, uH));
    vec2 frag = v_uv * vec2(uW, uH);
    float detail = smoothstep(10.0, 52.0, min(uW, uH));
    float dEdge = edgeDistance(v_uv, uOutline + 8.0, px);

    float tint = clamp(uTint, 0.0, 1.0);
    // Acero: bandas de luz diagonales y cepillado fino en 135°.
    float brush = vnoise(vec2((frag.x - frag.y) * 0.055,
        (frag.x + frag.y) * 0.72));
    float sheen = exp(-pow(((v_uv.x * 0.34 + v_uv.y) - 0.34) / 0.20, 2.0));
    vec3 steel = mix(uShade.rgb, uFill.rgb,
        clamp(0.42 + 0.32 * brush, 0.0, 1.0));
    steel = mix(steel, uSecondary.rgb, 0.12 + 0.10 * tint);
    steel = mix(steel, mix(uLight.rgb, uPrimary.rgb, 0.18),
        sheen * clamp(uSheen, 0.0, 1.0) * 0.52);
    steel *= 0.94 + 0.10 * brush;

    // Sombreado celular duro en una cuña inferior.
    float cel = smoothstep(0.54, 0.56, v_uv.y + 0.28 * v_uv.x);
    steel = mix(steel, uShade.rgb, cel * 0.26);

    // Slash de luz afilado, como un reflejo de hoja.
    float slash = 1.0 - smoothstep(0.0, 0.055,
        abs((v_uv.y + v_uv.x * 0.34) - 0.58));
    steel = mix(steel, uLight.rgb, slash * 0.20 * detail);

    // Rayado diagonal de tinta en la esquina inferior derecha.
    vec2 hatchCoord = vec2(frag.x + frag.y, frag.x - frag.y) * 0.70710678;
    float stripe = step(0.5, fract(hatchCoord.x / 9.0));
    float hatchRegion = smoothstep(0.62, 0.98, v_uv.x + v_uv.y);
    float hatchAmt = clamp(uHatch, 0.0, 1.0) * detail * hatchRegion;
    vec3 col = mix(steel, uInk.rgb, stripe * hatchAmt * 0.26);

    // Trama de semitono 135° muy fina en el extremo opuesto.
    vec2 dg = vec2(frag.x - frag.y, frag.x + frag.y) * 0.70710678 / 8.0;
    float dots = 1.0 - smoothstep(0.20, 0.28, length(fract(dg) - 0.5));
    float dotRegion = smoothstep(0.10, 0.32, 1.0 - v_uv.x - v_uv.y);
    col = mix(col, uPrimary.rgb, dots * dotRegion * 0.12 * detail);

    // Contorno de tinta grueso y filo interior de acento.
    float ink = 1.0 - smoothstep(uOutline - 0.5, uOutline + 0.4, dEdge);
    float inner = 1.0 - smoothstep(0.7, 1.7, abs(dEdge - (uOutline + 1.8)));
    col = mix(col, uLight.rgb, inner * 0.45);
    col = mix(col, mix(uInk.rgb, uPrimary.rgb, 0.22), ink * 0.92);

    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
