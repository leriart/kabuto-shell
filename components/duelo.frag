#version 440
// Superficie Duelo Arcade para Kabuto Shell (GPL-3.0), original.
// Se usa como máscara alfa de la silueta de StyledSurface: bandas
// diagonales de color, semitono a 45° que crece hacia abajo a la
// derecha, brillo cálido de marquesina arriba, marco doble (contorno
// de tinta + línea de oro/carmesí) y franja de chevrones diagonales
// cerca del borde. Estática: no anima ni gasta GPU en reposo.
//
// Hornear con:  qsb --qt6 -o duelo.frag.qsb duelo.frag

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uW;
    float uH;
    vec4 uFill;      // relleno base (azul noche del perfil)
    vec4 uShade;     // sombra y huecos oscuros
    vec4 uLight;     // luz del brillo de marquesina
    vec4 uInk;       // tinta del contorno
    vec4 uPrimary;   // carmesí
    vec4 uSecondary; // oro
    vec4 uTertiary;  // cian
    float uOutline;  // grosor del contorno de tinta en px
    float uHalftone; // fuerza de la trama de semitono (0 a 1)
    float uFlash;    // intensidad del brillo de marquesina (0 a 1)
    float uTint;     // cuanto carmesí tiñe el relleno (0 a 1)
};

layout(binding = 1) uniform sampler2D source;

// Mascara con relleno de cero fuera de la textura, igual que pixel.frag.
float maskAt(vec2 uv) {
    vec2 P = uv * vec2(uW, uH);
    if (P.x < -0.5 || P.x > uW + 0.5 || P.y < -0.5 || P.y > uH + 0.5)
        return 0.0;
    float a = texture(source, clamp(uv, vec2(0.0), vec2(1.0))).a;
    vec2 pad = clamp(0.5 + min(P, vec2(uW, uH) - P), vec2(0.0), vec2(1.0));
    return a * min(pad.x, pad.y);
}

// Distancia al borde de la silueta por 10 rayos x 8 pasos.
float edgeDistance(float mask, vec2 uv, vec2 px, float reach) {
    if (mask < 0.5)
        return 0.0;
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
            float a = maskAt(uv + dir * r * px);
            if (a < 0.5 && aPrev >= 0.5) {
                float t = clamp((aPrev - 0.5) / max(aPrev - a, 1e-4), 0.0, 1.0);
                dEdge = min(dEdge, rPrev + t * (r - rPrev));
                break;
            }
            rPrev = r;
            aPrev = a;
        }
    }
    return dEdge;
}

float band(float x, float a, float b, float aa) {
    return smoothstep(a - aa, a + aa, x) * (1.0 - smoothstep(b - aa, b + aa, x));
}

void main() {
    float mask = maskAt(v_uv);
    if (mask < 0.004) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 px = vec2(1.0 / max(1.0, uW), 1.0 / max(1.0, uH));
    vec2 frag = v_uv * vec2(uW, uH);
    float minDim = min(uW, uH);
    float detail = smoothstep(8.0, 48.0, min(uW, uH));
    float unit = clamp(minDim / 90.0, 0.7, 2.6);

    // Marco: contorno + hueco + línea interior + hueco + chevrones.
    // Todo cabe en reach para que 8 pasos por rayo midan con precisión.
    float outlineW = clamp(uOutline, 0.0, minDim * 0.28);
    float frameK = mix(0.55, 1.0, smoothstep(24.0, 72.0, minDim));
    float gapW = mix(1.0, 1.9, detail) * frameK;
    float innerW = mix(1.25, 2.3, detail) * frameK;
    float gap2W = mix(0.55, 1.25, detail) * frameK;
    float chevW = mix(1.6, 4.6, detail) * frameK;
    float innerA = outlineW + gapW;
    float innerB = innerA + innerW;
    float chevA = innerB + gap2W;
    float chevB = chevA + chevW;
    float reach = chevB + 2.5;
    float dEdge = edgeDistance(mask, v_uv, px, reach);

    float tint = clamp(uTint, 0.0, 1.0);
    vec3 col = mix(uFill.rgb, uShade.rgb, 0.18 + 0.30 * clamp(v_uv.y, 0.0, 1.0));
    col = mix(col, uLight.rgb, 0.05 * (1.0 - clamp(v_uv.y, 0.0, 1.0)));
    col = mix(col, uPrimary.rgb, tint * 0.25);

    // Bandas diagonales a 45°: carmesí ancho, oro y un filo cian.
    float period = 46.0 * unit;
    float bf = fract((frag.x + frag.y) / period);
    float aaB = 1.4 / period;
    float bandPrimary = band(bf, 0.08, 0.34, aaB);
    float bandSecondary = band(bf, 0.47, 0.54, aaB);
    float bandTertiary = band(bf, 0.67, 0.72, aaB);
    col = mix(col, uPrimary.rgb, bandPrimary * (0.25 + 0.10 * tint));
    col = mix(col, uSecondary.rgb, bandSecondary * 0.42);
    col = mix(col, uTertiary.rgb, bandTertiary * 0.40);

    // Semitono a 45° que crece hacia la esquina inferior derecha; la
    // zona superior izquierda queda limpia para leer el contenido.
    float zone = clamp(0.55 * (1.0 - clamp(v_uv.y, 0.0, 1.0)) + 0.45 * clamp(v_uv.x, 0.0, 1.0), 0.0, 1.0);
    float texFine = detail * mix(0.30, 1.0, smoothstep(36.0, 96.0, minDim));
    float s = clamp(uHalftone, 0.0, 1.0) * smoothstep(0.22, 0.96, zone) * texFine;
    float cell = clamp(minDim * 0.022, 5.5, 10.0);
    vec2 hq = vec2(frag.x + frag.y, frag.x - frag.y) * 0.70710678 / cell;
    float hd = length(fract(hq) - 0.5);
    float radius = sqrt(s) * 0.56;
    float hAA = 1.35 / cell;
    float dots = 1.0 - smoothstep(radius - hAA, radius + hAA, hd);
    dots *= smoothstep(0.0, 0.06, s);
    vec3 dotCol = mix(uPrimary.rgb, uShade.rgb, 0.32 + 0.30 * bandPrimary);
    col = mix(col, dotCol, dots * 0.84 * mix(0.55, 1.0, detail));

    // Brillo de marquesina: bloom cálido cenital con núcleo centrado.
    float flash = clamp(uFlash, 0.0, 1.0);
    float topFall = exp(-frag.y / max(uH * 0.20, 5.0));
    float cx = (v_uv.x - 0.5) / 0.42;
    float centerGlow = exp(-cx * cx);
    vec3 marqueeHot = mix(uSecondary.rgb, vec3(1.0), 0.45);
    vec3 marqueeCol = mix(uSecondary.rgb, marqueeHot, 0.55);
    float glow = flash * topFall * (0.25 + 0.65 * centerGlow);
    col += marqueeCol * glow * 0.60;
    vec3 coreCol = mix(uSecondary.rgb, vec3(1.0), 0.65);
    col += coreCol * flash * pow(topFall, 2.4) * pow(centerGlow, 2.0) * 0.45;

    // Franja de chevrones diagonales alternando oro y cian.
    float aaE = 0.75;
    float chevPeriod = max(6.5, 9.0 * mix(0.85, 1.35, detail));
    float chevBand = smoothstep(chevA - aaE, chevA + aaE, dEdge)
                   * (1.0 - smoothstep(chevB - aaE, chevB + aaE, dEdge));
    float chevFine = mix(0.25, 1.0, smoothstep(36.0, 84.0, minDim));
    float chevVis = chevBand * mix(0.55, 1.0, detail) * chevFine;
    float cPhase = fract((frag.x - frag.y) / chevPeriod);
    float caa = 1.15 / chevPeriod;
    float stripe = smoothstep(0.20 - caa, 0.20 + caa, cPhase)
                 * (1.0 - smoothstep(0.68 - caa, 0.68 + caa, cPhase));
    float stripeId = floor((frag.x - frag.y) / chevPeriod);
    float alt = mod(stripeId, 2.0);
    vec3 chevCol = mix(uSecondary.rgb, uTertiary.rgb, alt);
    col = mix(col, uShade.rgb, 0.74 * chevVis);
    col = mix(col, chevCol, stripe * chevVis * 0.95);

    // Hueco oscuro y línea interior de oro con tramos carmesí.
    float gapMask = smoothstep(outlineW - aaE, outlineW + aaE, dEdge)
                  * (1.0 - smoothstep(innerA - aaE, innerA + aaE, dEdge));
    col = mix(col, uShade.rgb, 0.55 * gapMask);

    float lineWave = 0.5 + 0.5 * sin((frag.x - frag.y) * (6.28318530718 / max(24.0, 42.0 * unit)));
    float crimsonMix = smoothstep(0.55, 0.90, lineWave);
    vec3 lineCol = mix(uSecondary.rgb, uPrimary.rgb, crimsonMix * 0.92);
    float marqueeAmt = clamp(flash * topFall * (0.35 + 0.65 * centerGlow) * 1.35, 0.0, 0.85);
    lineCol = mix(lineCol, marqueeHot, marqueeAmt * 0.60);
    float innerMask = smoothstep(innerA - aaE, innerA + aaE, dEdge)
                    * (1.0 - smoothstep(innerB - aaE, innerB + aaE, dEdge));
    col = mix(col, lineCol, innerMask);

    // Contorno exterior de tinta.
    if (outlineW > 0.01) {
        float inkMask = 1.0 - smoothstep(outlineW - aaE, outlineW + aaE, dEdge);
        col = mix(col, uInk.rgb, inkMask);
    }

    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
