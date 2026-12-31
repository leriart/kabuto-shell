#version 440
// Musgo Umbrío: jardín de musgo húmedo con esporas y gotas de rocío; textura
// orgánica original aplicada sobre la silueta de StyledSurface.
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
    float uSpores;
    float uDew;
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

float fbm(vec2 p) {
    float v = 0.0;
    float a = 0.55;
    for (int i = 0; i < 4; ++i) {
        v += a * vnoise(p);
        p = p * 2.07 + vec2(13.1, 7.7);
        a *= 0.5;
    }
    return v;
}

void main() {
    float mask = maskAt(v_uv);
    if (mask < 0.004) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 px = vec2(1.0 / max(1.0, uW), 1.0 / max(1.0, uH));
    vec2 frag = v_uv * vec2(uW, uH);
    float detail = smoothstep(12.0, 56.0, min(uW, uH));
    float dEdge = edgeDistance(v_uv, uOutline + 8.0, px);

    // Musgo: manchas orgánicas con borde húmedo y verde de los acentos.
    vec2 warp = vec2(fbm(frag * 0.012 + 1.7), fbm(frag * 0.012 + 8.3));
    float moss = fbm(frag * 0.024 + warp * 1.4);
    float clump = smoothstep(0.32, 0.78, moss);
    vec3 mossGreen = mix(uSecondary.rgb, uTertiary.rgb,
        clamp(0.35 + 0.5 * moss, 0.0, 1.0));
    vec3 base = mix(uShade.rgb, uFill.rgb,
        clamp(0.30 + 0.55 * moss, 0.0, 1.0));
    vec3 col = mix(base, mossGreen, (0.16 + 0.22 * clump)
        * clamp(uTint, 0.0, 1.0));
    col = mix(col, uShade.rgb, (1.0 - clump) * 0.18);

    // Esporas: polvo brillante disperso en dos escalas.
    float spores = 0.0;
    for (int layer = 0; layer < 2; ++layer) {
        float cellSize = layer == 0 ? 13.0 : 21.0;
        vec2 g = frag / cellSize + float(layer) * 17.3;
        vec2 id = floor(g);
        vec2 f = fract(g) - 0.5;
        float h = hash(id);
        vec2 off = vec2(hash(id + 2.1), hash(id + 5.7)) - 0.5;
        float radius = mix(0.08, 0.16, hash(id + 9.2));
        float d = length(f - off * 0.55);
        float dotMask = smoothstep(radius, radius * 0.35, d)
            * step(0.76, h);
        spores += dotMask;
    }
    float sporeAmt = clamp(uSpores, 0.0, 1.0) * detail;
    col = mix(col, uLight.rgb, clamp(spores, 0.0, 1.0) * sporeAmt * 0.55);
    col += mix(uLight.rgb, uPrimary.rgb, 0.35)
        * clamp(spores, 0.0, 1.0) * sporeAmt * 0.10;

    // Rocío: gotas grandes con brillo desplazado y borde oscuro.
    vec2 dg = frag / 52.0;
    vec2 did = floor(dg);
    vec2 df = fract(dg) - 0.5;
    float dh = hash(did + vec2(4.7, 1.3));
    vec2 doff = vec2(hash(did + 8.1), hash(did + 2.9)) - 0.5;
    float dr = mix(0.12, 0.23, hash(did + 6.4));
    vec2 dp = df - doff * 0.5;
    float dd = length(dp);
    float drop = smoothstep(dr, dr * 0.72, dd) * step(0.62, dh);
    float dropHi = smoothstep(dr * 0.36, 0.0,
        length(dp + vec2(dr * 0.32, dr * 0.34)))
        * step(0.62, dh);
    float dropRim = smoothstep(dr * 0.86, dr, dd)
        * smoothstep(dr, dr * 0.75, dd) * step(0.62, dh);
    float dewAmt = clamp(uDew, 0.0, 1.0) * detail;
    col = mix(col, uShade.rgb, dropRim * dewAmt * 0.55);
    col = mix(col, mix(uLight.rgb, uPrimary.rgb, 0.25),
        drop * dewAmt * 0.24);
    col = mix(col, uLight.rgb, dropHi * dewAmt * 0.75);

    // Borde de musgo húmedo, sin tinta dura: sombra suave y luz interior.
    float rim = 1.0 - smoothstep(uOutline, uOutline + 1.5, dEdge);
    float glow = 1.0 - smoothstep(uOutline, uOutline + 10.0, dEdge);
    col = mix(col, uLight.rgb, glow * 0.08);
    col = mix(col, mix(uInk.rgb, uShade.rgb, 0.45), rim * 0.72);

    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
