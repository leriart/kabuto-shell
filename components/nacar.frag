#version 440
// Superficie Nácar lunar (original de Kabuto Shell, GPL-3.0).
// Vidrio opalino y madreperla iridiscente para paletas claras: base
// perlada luminosa, bandas de interferencia rosa/aqua/lila, brillo
// especular diagonal, remolinos nacarados finos, motas tenues y un
// borde liláceo con luz interior. Recibe la silueta como máscara alfa
// (solo importa .a del source) y es estático: no anima ni gasta GPU.
//
// Hornear con:  qsb --qt6 -o nacar.frag.qsb nacar.frag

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
    float uIridescence;
    float uShimmer;
    float uTint;
};

layout(binding = 1) uniform sampler2D source;

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash(i);
    float b = hash(i + vec2(1.0, 0.0));
    float c = hash(i + vec2(0.0, 1.0));
    float d = hash(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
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
    float minDim = min(size.x, size.y);
    float detail = smoothstep(8.0, 48.0, minDim);
    vec2 q = (v_uv * size - 0.5 * size) / minDim;

    // Distancia al borde por rayos sobre la máscara (10 x 8).
    float reach = max(3.0, uOutline + 10.0);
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

    float iridAmt = clamp(uIridescence, 0.0, 1.0);
    float shimAmt = clamp(uShimmer, 0.0, 1.0);
    float tintAmt = clamp(uTint, 0.0, 1.0);

    // Paleta nacarada derivada de los tokens: rosa, lila y aqua sobre
    // una perla clara. Todo sale de uPrimary/uSecondary/uTertiary/uLight.
    vec3 pearl = mix(uLight.rgb, uFill.rgb, 0.10);
    vec3 rosa = mix(pearl, uPrimary.rgb, 0.62);
    vec3 lila = mix(pearl, uSecondary.rgb, 0.68);
    vec3 aqua = mix(pearl, uTertiary.rgb, 0.60);
    vec3 base = mix(uFill.rgb, uLight.rgb, 0.55);
    base = mix(base, uPrimary.rgb, 0.06 * tintAmt);

    // Remolinos de fondo que curvan las bandas de interferencia.
    float warpA = noise(q * 2.1 + vec2(1.7, 3.1));
    float warpB = noise(q * 2.1 + vec2(5.3, 0.9));
    float curl = sin((q.x * 1.3 + q.y * 1.0) * 5.5 + warpA * 4.0);

    // Bandas de interferencia suaves (rosa / aqua / lila).
    float phase = (q.x * 1.15 + q.y * 0.85) * 7.5 + curl * 0.9 + warpB * 1.3;
    float wR = pow(0.5 + 0.5 * sin(phase), 1.3);
    float wA = pow(0.5 + 0.5 * sin(phase + 2.0943951), 1.3);
    float wL = pow(0.5 + 0.5 * sin(phase + 4.1887902), 1.3);
    vec3 irid = (rosa * wR + aqua * wA + lila * wL) / max(1e-4, wR + wA + wL);
    vec3 col = mix(base, irid, iridAmt * mix(0.26, 0.52, detail));

    // Finos remolinos nacarados: crestas claras que se desvanecen en
    // chips pequeños gracias a detail.
    float swirlNoise = noise(q * 5.2 + vec2(warpA, warpB) * 1.5);
    float ridge = 0.5 + 0.5 * sin((q.x - q.y * 0.7) * 11.0 + swirlNoise * 6.28318);
    float swirl = smoothstep(0.62, 0.96, ridge) * smoothstep(0.32, 0.78, swirlNoise);
    col = mix(col, mix(lila, pearl, 0.55), swirl * 0.17 * detail * (0.4 + 0.6 * iridAmt));

    // Luz suave superior y brillo especular diagonal.
    col = mix(col, pearl, (1.0 - v_uv.y) * 0.06);
    float diag = q.x + q.y;
    float sheen = exp(-pow((diag + 0.12) / 0.34, 2.0));
    float narrow = exp(-pow((diag - 0.16) / 0.10, 2.0));
    float spec = (sheen * 0.24 + narrow * 0.15) * shimAmt;
    vec3 specCol = mix(pearl, uLight.rgb * 1.10, 0.5);
    col = mix(col, specCol, clamp(spec, 0.0, 0.42));

    // Motas y estrellas tenues en rejilla de ~12 px.
    vec2 starGrid = vec2(max(6.0, minDim / 12.0));
    vec2 sp = v_uv * starGrid;
    vec2 cell = floor(sp);
    vec2 lf = fract(sp) - 0.5;
    float h = hash(cell);
    float star = step(0.84, h) * exp(-dot(lf, lf) / 0.008);
    float twinkle = 0.4 + 0.6 * hash(cell + 4.3);
    col = mix(col, uLight.rgb * 1.12, star * twinkle * detail * shimAmt * 0.55);

    // Luz interior que nace del borde y borde fino liláceo.
    float glow = exp(-max(dEdge - uOutline, 0.0) / max(1.0, 2.6 + 3.0 * detail));
    col = mix(col, uLight.rgb * 1.05, glow * 0.22 * (0.55 + 0.45 * shimAmt));

    float lineW = max(0.55, uOutline);
    vec3 lilacEdge = mix(uSecondary.rgb, uInk.rgb, 0.22);
    lilacEdge = mix(lilacEdge, rosa, 0.18);
    if (dEdge < lineW)
        col = lilacEdge;
    if (dEdge < lineW * 0.45)
        col = mix(lilacEdge, uInk.rgb, 0.35);

    col = clamp(col, 0.0, 1.0);
    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
