#version 440
// Marea Ukiyo: grabado xilográfico (washi, fibra de madera, bokashi, olas
// de tinta y sello bermellón) aplicado sobre la silueta de StyledSurface.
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
    float uGrain;
    float uWaves;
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
    float reach = uOutline + 6.0;
    float dEdge = edgeDistance(v_uv, reach, px);

    // Papel washi teñido con el acento y fibra de madera horizontal.
    vec3 base = mix(uFill.rgb, uPrimary.rgb,
        clamp(uTint * 0.28, 0.0, 0.35));
    float fiber = vnoise(vec2(frag.x * 0.055, frag.y * 0.62));
    float fine = vnoise(vec2(frag.x * 0.19, frag.y * 2.4));
    float grain = fiber * 0.68 + fine * 0.32;
    float ridge = 0.5 + 0.5 * sin(frag.y * 0.85
        + vnoise(frag * 0.025) * 7.0);
    vec3 col = base * mix(0.93, 1.05, grain * 0.75 + ridge * 0.25);
    col *= mix(1.0, 0.94 + 0.10 * grain, clamp(uGrain, 0.0, 1.0) * detail);

    // Bokashi: lavado de tinta azul hacia la parte baja y un borde suave.
    float wash = smoothstep(0.28, 1.0,
        clamp(v_uv.y * 0.72 + v_uv.x * 0.28, 0.0, 1.0));
    col = mix(col, mix(col, uSecondary.rgb, 0.42), wash * 0.32);
    float cornerWash = smoothstep(0.55, 1.0,
        clamp((1.0 - v_uv.x) * 0.45 + (1.0 - v_uv.y) * 0.25, 0.0, 1.0));
    col = mix(col, mix(col, uTertiary.rgb, 0.25), cornerWash * 0.14);

    // Olas de tinta: tres líneas curvas con sombra y espuma clara.
    float waveAmt = clamp(uWaves, 0.0, 1.0) * detail;
    for (int i = 0; i < 3; ++i) {
        float fi = float(i);
        float phase = fi * 1.7 + 0.35;
        float yy = 0.60 + fi * 0.09
            + 0.045 * sin(v_uv.x * 6.2831 * (1.05 + fi * 0.28) + phase)
            + 0.018 * sin(v_uv.x * 6.2831 * (2.35 - fi * 0.2) + phase * 2.1);
        float d = abs(v_uv.y - yy);
        float line = 1.0 - smoothstep(0.004, 0.013, d);
        float foam = 1.0 - smoothstep(0.0, 0.006,
            abs(v_uv.y - yy - 0.014));
        col = mix(col, uSecondary.rgb, line * waveAmt * 0.55);
        col = mix(col, uLight.rgb, foam * waveAmt * 0.22);
    }

    // Sello bermellón arriba a la izquierda en superficies con tamaño.
    float minSide = min(uW, uH);
    float sealSize = clamp(minSide * 0.085, 2.5, 8.0);
    vec2 sealCenter = vec2(sealSize + max(4.0, minSide * 0.10),
        sealSize + max(4.0, minSide * 0.10));
    float showSeal = step(42.0, uW) * step(26.0, uH) * detail;
    float seal = step(abs(frag.x - sealCenter.x), sealSize)
        * step(abs(frag.y - sealCenter.y), sealSize) * showSeal;
    float sealCut = step(abs(frag.x - sealCenter.x), sealSize * 0.42)
        * step(abs(frag.y - sealCenter.y), sealSize * 0.42);
    col = mix(col, uPrimary.rgb, seal * 0.82 * (1.0 - sealCut * 0.55));

    // Contorno de tinta y sombra interior del grabado.
    float ink = 1.0 - smoothstep(uOutline - 0.5, uOutline + 0.5, dEdge);
    float inner = 1.0 - smoothstep(uOutline, uOutline + 9.0, dEdge);
    col = mix(col, mix(col, uSecondary.rgb, 0.4), inner * 0.16);
    col = mix(col, mix(uInk.rgb, uSecondary.rgb, 0.35), ink * 0.88);

    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
