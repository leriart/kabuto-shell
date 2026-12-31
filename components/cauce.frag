#version 440
// Superficie Cauce de luz (original de Kabuto Shell, GPL-3.0).
// Arquitectura líquida: canales diagonales a 135° con muros luminosos,
// haces de luz recorriendo cada canal (variación por índice de canal),
// cáustica sutil sobre cristal oscuro y borde primario con glow interior
// y tinta. Recibe la silueta como máscara alfa (solo importa .a del
// source) y es estático: no anima ni gasta GPU en reposo.
//
// Hornear con:  qsb --qt6 -o cauce.frag.qsb cauce.frag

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
    float uChannels;
    float uFlow;
    float uTint;
};

layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Máscara con relleno de cero fuera de la textura, igual que Comic/Pixel.
float maskAt(vec2 uv) {
    vec2 P = uv * vec2(uW, uH);
    if (P.x < -0.5 || P.x > uW + 0.5 || P.y < -0.5 || P.y > uH + 0.5)
        return 0.0;
    float a = texture(source, clamp(uv, vec2(0.0), vec2(1.0))).a;
    vec2 pad = clamp(0.5 + min(P, vec2(uW, uH) - P), vec2(0.0), vec2(1.0));
    return a * min(pad.x, pad.y);
}

void main() {
    float mask = maskAt(v_uv);
    if (mask < 0.004) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 size = vec2(max(1.0, uW), max(1.0, uH));
    vec2 px = 1.0 / size;
    vec2 frag = v_uv * size;
    float minDim = min(size.x, size.y);
    float detail = smoothstep(8.0, 48.0, minDim);

    // Distancia al borde por rayos sobre la máscara (10 x 8).
    float reach = max(4.0, uOutline + 10.0);
    float dEdge = reach;
    const int NRAYS = 10;
    const int RSTEPS = 8;
    const float TAU = 6.28318530718;
    for (int k = 0; k < NRAYS; ++k) {
        float ang = (float(k) + 0.5) * (TAU / float(NRAYS));
        vec2 dir = vec2(cos(ang), sin(ang));
        float rPrev = 0.0;
        float aPrev = mask;
        for (int st = 1; st <= RSTEPS; ++st) {
            float r = reach * float(st) / float(RSTEPS);
            float a = maskAt(v_uv + dir * r * px);
            if (a < 0.5 && aPrev >= 0.5) {
                float t = clamp((aPrev - 0.5) / (aPrev - a), 0.0, 1.0);
                dEdge = min(dEdge, rPrev + t * (r - rPrev));
                break;
            }
            rPrev = r;
            aPrev = a;
        }
    }

    float channels = clamp(uChannels, 0.0, 1.0);
    float flow = clamp(uFlow, 0.0, 1.0);
    float tintAmt = clamp(uTint, 0.0, 1.0);

    // Ejes diagonales: los canales corren a 135° (dirección alongDir) y
    // se reparten a lo ancho de acrossDir, en píxeles para conservar un
    // grosor legible igual en barras, menús y chips.
    const vec2 acrossDir = vec2(0.70710678, 0.70710678);
    const vec2 alongDir = vec2(0.70710678, -0.70710678);
    float acrossPx = dot(frag, acrossDir);
    float alongPx = dot(frag, alongDir);

    float period = clamp(0.28 * minDim + 0.06 * max(size.x, size.y), 34.0, 160.0);
    period *= mix(1.25, 0.85, channels);
    float c = acrossPx / period + 0.035 * sin(alongPx / period * 2.4);
    float id = floor(c);
    float f = fract(c);
    float edge = min(f, 1.0 - f);

    // Cristal oscuro con un leve tinte de la paleta activa.
    vec3 dark = mix(uFill.rgb, uShade.rgb, 0.72);
    dark = mix(dark, uPrimary.rgb, tintAmt * 0.16);
    dark *= mix(1.10, 0.92, v_uv.y);
    vec3 col = dark;

    // Acento por canal, variando entre primario, secundario y terciario.
    float h1 = hash(vec2(id, 1.37));
    float h2 = hash(vec2(id, 5.91));
    vec3 accent = mix(uPrimary.rgb, uSecondary.rgb, step(0.5, h1));
    accent = mix(accent, uTertiary.rgb, step(0.78, h2));

    // Interior del canal: ligeramente teñido, con cáustica sutil.
    float inside = smoothstep(0.04, 0.20, edge);
    float core = smoothstep(0.12, 0.46, edge);
    vec3 channelGlass = mix(dark, accent, 0.10 * inside);
    col = mix(col, channelGlass, inside * 0.85);

    float warp = sin(acrossPx * 0.07 + alongPx * 0.03);
    float caust = abs(sin(acrossPx * 0.09 + warp * 1.7) * sin(alongPx * 0.11 - warp));
    caust = pow(caust, 4.0);
    col += mix(accent, uLight.rgb, 0.30) * caust * inside * 0.12 * detail;

    // Haces de luz recorriendo el canal, con fase y velocidad espacial
    // distintas según el índice del canal (estático pero con lectura
    // de flujo: frente nítido y cola que se apaga).
    float al = alongPx / period;
    float g1 = fract(al * (0.80 + 0.70 * h1) + h2 * 1.7);
    float beam1 = smoothstep(0.0, 0.18, g1) * (1.0 - smoothstep(0.18, 0.52, g1));
    float g2 = fract(al * (1.30 + 0.50 * h2) + h1 * 2.3 + 0.35);
    float beam2 = smoothstep(0.0, 0.10, g2) * (1.0 - smoothstep(0.10, 0.36, g2));
    float beam = clamp(beam1 * 0.85 + beam2 * 0.55, 0.0, 1.0);
    beam *= inside * mix(0.45, 1.0, core) * flow;
    vec3 beamCol = mix(accent, uLight.rgb, 0.35);
    col += beamCol * beam * (0.60 + 0.35 * flow);

    // Muros luminosos entre canales con halo suave hacia el interior.
    float sigma = clamp(1.4 / period, 0.011, 0.050);
    float wall = exp(-pow(edge / sigma, 2.0));
    float wallGlow = exp(-pow(edge / (sigma * 4.5), 2.0));
    col += accent * wallGlow * 0.20 * (0.45 + 0.55 * channels);
    vec3 wallCol = mix(accent, uLight.rgb, 0.45);
    col = mix(col, wallCol, clamp(wall * (0.55 + 0.35 * channels), 0.0, 0.92));

    // Borde primario con tinta exterior y glow interior.
    float glow = exp(-max(dEdge - uOutline, 0.0) / max(2.0, 3.0 + 5.0 * detail));
    col += mix(uPrimary.rgb, uLight.rgb, 0.25) * glow * 0.32;

    float lineW = max(0.60, uOutline);
    if (dEdge < lineW) {
        float t = clamp(dEdge / lineW, 0.0, 1.0);
        col = mix(uPrimary.rgb, uInk.rgb, 0.60 - 0.35 * t);
    }

    col = clamp(col, 0.0, 1.0);
    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
