#version 440
// Superficie HUD Orbital para Kabuto Shell (GPL-3.0), original.
// Interfaz sci-fi de pilotaje sobre la máscara alfa de StyledSurface:
// gradiente oscuro de cristal, scanlines horizontales finas, rejilla
// técnica con cruces, brackets en L en las esquinas, ticks de
// telemetría cerca de los bordes superior e inferior, y doble filo
// (contorno tenue + línea luminosa primario/cian con halo). Estática.
//
// Hornear con:  qsb --qt6 -o orbital.frag.qsb orbital.frag

layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float uW;
    float uH;
    vec4 uFill;      // relleno base oscuro
    vec4 uShade;     // sombra del gradiente
    vec4 uLight;     // brillo de cristal y líneas de rejilla
    vec4 uInk;       // tinta de contraste para contorno y remates
    vec4 uPrimary;   // acento primario de la paleta activa
    vec4 uSecondary; // acento secundario (ticks mayores)
    vec4 uTertiary;  // acento cian/terciario
    float uOutline;  // grosor del contorno exterior en px
    float uScan;     // fuerza de las scanlines (0 a 1)
    float uGrid;     // fuerza de la rejilla y cruces (0 a 1)
    float uTint;     // cuanto primario tiñe el fondo (0 a 1)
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
    float unit = clamp(minDim / 110.0, 0.75, 2.2);

    // Geometría de borde: contorno exterior + hueco + filo luminoso.
    float outlineW = clamp(uOutline, 0.0, minDim * 0.28);
    float rimStart = outlineW + 2.0;
    float rimW = 1.8;
    float rimEnd = rimStart + rimW;
    // Pasada fina para contorno y filo; pasada amplia y suave para el halo.
    float dEdge = edgeDistance(mask, v_uv, px, rimEnd + 2.0);
    float haloReach = max(14.0, 10.0 * unit);
    float dGlow = edgeDistance(mask, v_uv, px, rimEnd + haloReach);

    float gy = clamp(v_uv.y, 0.0, 1.0);
    float gx = clamp(v_uv.x, 0.0, 1.0);
    float tint = clamp(uTint, 0.0, 1.0);

    // Gradiente oscuro de cristal con velo de acento y viñeta leve.
    vec3 col = mix(uFill.rgb, uShade.rgb, 0.18 + 0.52 * gy);
    col = mix(col, uLight.rgb, 0.06 * (1.0 - gy));
    col = mix(col, uPrimary.rgb, tint * 0.32);
    float vig = 1.0 - 0.10 * smoothstep(0.25, 0.95, length((v_uv - 0.5) * vec2(1.0, 1.15)));
    col *= vig;

    // Color del filo: primario arriba-izquierda, cian hacia abajo-derecha.
    float rimMix = smoothstep(0.12, 0.88, clamp(gx * 0.55 + gy * 0.45, 0.0, 1.0));
    vec3 rimCol = mix(uPrimary.rgb, uTertiary.rgb, rimMix);

    // Rejilla técnica sutil y cruces en las intersecciones.
    float cellSize = clamp(minDim * 0.55, 24.0, 48.0);
    vec2 gp = (frag - vec2(cellSize * 0.5)) / cellSize;
    vec2 gd = abs(fract(gp + 0.5) - 0.5) * cellSize;
    float gridVis = detail * mix(0.45, 1.0, smoothstep(34.0, 96.0, minDim));
    float gridAmp = clamp(uGrid, 0.0, 1.0) * gridVis;
    float gridLine = 1.0 - smoothstep(0.55, 1.55, min(gd.x, gd.y));
    vec3 gridCol = mix(uLight.rgb, uTertiary.rgb, 0.35);
    col = mix(col, gridCol, gridLine * gridAmp * 0.10);

    float arm = max(3.0, cellSize * 0.12);
    float hArm = (1.0 - smoothstep(0.85, 1.85, gd.y))
               * (1.0 - smoothstep(arm - 0.8, arm + 0.8, gd.x));
    float vArm = (1.0 - smoothstep(0.85, 1.85, gd.x))
               * (1.0 - smoothstep(arm - 0.8, arm + 0.8, gd.y));
    float crossMask = max(hArm, vArm);
    vec3 crossCol = mix(uTertiary.rgb, uInk.rgb, 0.25);
    col = mix(col, crossCol, crossMask * gridAmp * 0.52);

    // Scanlines horizontales finas, atenuadas en superficies pequeñas.
    float scanAmp = clamp(uScan, 0.0, 1.0) * detail;
    float scanWave = 0.5 + 0.5 * cos(frag.y * (6.28318530718 / 3.0));
    col *= 1.0 - 0.17 * scanAmp * scanWave;
    col += rimCol * 0.012 * scanAmp * scanWave;

    // Halo interior del filo (sólo dentro de la línea luminosa).
    float tHalo = max(dGlow - rimEnd, 0.0);
    float haloFall = exp(-tHalo / max(haloReach * 0.42, 1.0));
    float haloCut = 1.0 - smoothstep(haloReach * 0.55, haloReach, tHalo);
    float halo = haloFall * haloCut * smoothstep(rimEnd - 0.75, rimEnd + 0.75, dEdge);
    col += rimCol * halo * 0.24;

    // Marcas de esquina tipo bracket en L, con tamaño adaptado al alto.
    float bInset = rimEnd + 3.0 + 2.2 * unit;
    float bArm = clamp(minDim * 0.5 - bInset - 2.0, 4.0, min(60.0, 24.0 * unit));
    float bracketVis = smoothstep(24.0, 44.0, minDim);

    // Ticks de telemetría en los bordes superior e inferior.
    float tickPeriod = max(8.0, cellSize * 0.5);
    float tickIndex = floor(frag.x / tickPeriod + 0.5);
    float tickPhase = fract(frag.x / tickPeriod + 0.5) - 0.5;
    float tickX = abs(tickPhase) * tickPeriod;
    float major = 1.0 - step(0.5, mod(tickIndex, 4.0));
    float tickStart = rimEnd + 1.5;
    float tickLen = mix(2.2 * unit, 4.4 * unit, major);
    float tickXMask = 1.0 - smoothstep(0.65, 1.65, tickX);
    float topCover = smoothstep(tickStart - 0.75, tickStart + 0.75, frag.y)
                   * (1.0 - smoothstep(tickStart + tickLen - 0.75, tickStart + tickLen + 0.75, frag.y));
    float dBot = uH - frag.y;
    float bottomCover = smoothstep(tickStart - 0.75, tickStart + 0.75, dBot)
                      * (1.0 - smoothstep(tickStart + tickLen - 0.75, tickStart + tickLen + 0.75, dBot));
    float sideClear = smoothstep(bInset + bArm + 4.0, bInset + bArm + 12.0, min(frag.x, uW - frag.x));
    float tickVis = detail * smoothstep(22.0, 42.0, minDim);
    float tickMask = max(topCover, bottomCover) * tickXMask * sideClear * tickVis;
    vec3 tickCol = mix(rimCol, uSecondary.rgb, 0.20 + 0.55 * major);
    col = mix(col, tickCol, tickMask * (0.55 + 0.25 * major));

    // Brackets en L: primario en esquinas TL/BR, cian en TR/BL.
    vec2 c = min(frag, vec2(uW, uH) - frag);
    float bh = 1.0;
    float bAA = 0.75;
    float dV = abs(c.x - bInset);
    float dH = abs(c.y - bInset);
    float vLine = 1.0 - smoothstep(bh - bAA, bh + bAA, dV);
    float hLine = 1.0 - smoothstep(bh - bAA, bh + bAA, dH);
    float inY = smoothstep(bInset - bAA, bInset + bAA, c.y)
              * (1.0 - smoothstep(bInset + bArm - bAA, bInset + bArm + bAA, c.y));
    float inX = smoothstep(bInset - bAA, bInset + bAA, c.x)
              * (1.0 - smoothstep(bInset + bArm - bAA, bInset + bArm + bAA, c.x));
    float bracketMask = max(vLine * inY, hLine * inX) * bracketVis;

    float leftSide = 1.0 - step(0.5 * uW, frag.x);
    float topSide = 1.0 - step(0.5 * uH, frag.y);
    float sameCorner = 1.0 - abs(leftSide - topSide);
    vec3 bracketCol = mix(uTertiary.rgb, uPrimary.rgb, sameCorner);
    bracketCol = mix(bracketCol, uInk.rgb, 0.18);
    float bGlowV = exp(-dV / 3.0) * inY;
    float bGlowH = exp(-dH / 3.0) * inX;
    col += bracketCol * max(bGlowV, bGlowH) * 0.12 * bracketVis;
    col = mix(col, bracketCol, bracketMask);

    // Hueco oscuro entre el contorno y el filo luminoso.
    float gapMask = smoothstep(outlineW - 0.75, outlineW + 0.75, dEdge)
                  * (1.0 - smoothstep(rimStart - 0.75, rimStart + 0.75, dEdge));
    col = mix(col, uShade.rgb, 0.65 * gapMask);

    // Filo luminoso primario/cian.
    float rimMask = smoothstep(rimStart - 0.75, rimStart + 0.75, dEdge)
                  * (1.0 - smoothstep(rimEnd - 0.75, rimEnd + 0.75, dEdge));
    vec3 rimBright = mix(rimCol, uInk.rgb, 0.22);
    col = mix(col, rimBright, rimMask);

    // Contorno exterior tenue de tinta.
    if (outlineW > 0.01) {
        float inkMask = 1.0 - smoothstep(outlineW - 0.75, outlineW + 0.75, dEdge);
        vec3 edgeInk = mix(uShade.rgb, uInk.rgb, 0.42);
        col = mix(col, edgeInk, inkMask);
    }

    fragColor = vec4(col, 1.0) * mask * qt_Opacity;
}
