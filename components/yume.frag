#version 440
// Yume Pastel: cristal pastel de ensueño con cintas ondulantes y destellos
// de estrella; shader original aplicado sobre la silueta de StyledSurface.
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
    float uRibbon;
    float uSparkle;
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

void main() {
    float mask = maskAt(v_uv);
    if (mask < 0.004) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 px = vec2(1.0 / max(1.0, uW), 1.0 / max(1.0, uH));
    vec2 frag = v_uv * vec2(uW, uH);
    float detail = smoothstep(10.0, 48.0, min(uW, uH));
    float dEdge = edgeDistance(v_uv, uOutline + 7.0, px);

    float tint = clamp(uTint, 0.0, 1.0);
    // Base de cristal pastel rosa-lavanda con luz de la esquina superior.
    vec3 c1 = mix(uFill.rgb, uPrimary.rgb, 0.10 + 0.14 * tint);
    vec3 c2 = mix(uFill.rgb, uSecondary.rgb, 0.14 + 0.08 * tint);
    float g = clamp(v_uv.x * 0.38 + v_uv.y * 0.62, 0.0, 1.0);
    vec3 col = mix(c1, c2, smoothstep(0.08, 0.92, g));

    float halo = smoothstep(0.65, 0.0,
        length((v_uv - vec2(0.24, 0.16)) * vec2(1.0, 0.82)));
    col = mix(col, uLight.rgb, halo * 0.20);
    float halo2 = smoothstep(0.45, 0.0,
        length((v_uv - vec2(0.82, 0.78)) * vec2(0.9, 1.0)));
    col = mix(col, mix(uSecondary.rgb, uLight.rgb, 0.45), halo2 * 0.14);

    // Cintas ondulantes de tres pigmentos con filo de luz.
    float ribAmt = clamp(uRibbon, 0.0, 1.0) * detail;
    for (int i = 0; i < 3; ++i) {
        float fi = float(i);
        float yOff = 0.25 + fi * 0.22
            + 0.065 * sin(v_uv.x * 6.2831 * (0.85 + fi * 0.22) + fi * 1.3);
        float d = abs(v_uv.y - yOff);
        float band = 1.0 - smoothstep(0.014, 0.034, d);
        float line = 1.0 - smoothstep(0.002, 0.007, d);
        vec3 rc = i == 0 ? uPrimary.rgb
            : (i == 1 ? uSecondary.rgb : uTertiary.rgb);
        col = mix(col, mix(col, rc, 0.32), band * ribAmt * 0.48);
        col = mix(col, mix(uLight.rgb, rc, 0.25), line * ribAmt * 0.45);
    }

    // Destellos de estrella de cuatro puntas en dos escalas.
    float stars = 0.0;
    for (int layer = 0; layer < 2; ++layer) {
        float cellSize = layer == 0 ? 34.0 : 51.0;
        vec2 g = frag / cellSize + float(layer) * 23.7;
        vec2 id = floor(g);
        vec2 f = fract(g) - 0.5;
        float h = hash(id + float(layer) * 3.3);
        if (h > 0.74) {
            vec2 o = vec2(hash(id + 1.7), hash(id + 4.9)) - 0.5;
            vec2 p = abs(f - o * 0.5);
            float cross = smoothstep(0.022, 0.0, min(p.x, p.y))
                * smoothstep(layer == 0 ? 0.18 : 0.14, 0.02, p.x + p.y);
            float core = smoothstep(0.05, 0.0, length(p));
            stars += cross * 0.75 + core * 0.55;
        }
    }
    float starAmt = clamp(uSparkle, 0.0, 1.0) * detail;
    col = mix(col, mix(uLight.rgb, uTertiary.rgb, 0.18),
        clamp(stars, 0.0, 1.0) * starAmt * 0.62);

    // Borde de cristal: degradado rosa-oro con línea interior clara.
    float edge = 1.0 - smoothstep(uOutline - 0.4, uOutline + 0.7, dEdge);
    float innerLine = 1.0 - smoothstep(0.7, 1.6,
        abs(dEdge - (uOutline + 2.0)));
    vec3 edgeCol = mix(uPrimary.rgb, uTertiary.rgb,
        0.5 + 0.5 * sin((v_uv.x + v_uv.y) * 6.2831));
    col = mix(col, edgeCol, edge * 0.72);
    col = mix(col, uLight.rgb, innerLine * 0.28);
    col = mix(col, uInk.rgb,
        (1.0 - smoothstep(0.0, 0.8, abs(dEdge - uOutline * 0.5)))
        * 0.18);

    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
