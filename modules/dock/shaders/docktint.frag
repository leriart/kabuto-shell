#version 440

// Tinte y estilos de los iconos del dock de Kabuto Shell (GPL-3.0).
//
// Implementación original de Kabuto Shell: trabaja en sRGB lineal y OKLab,
// separa la paleta en neutros/superficies y acentos/cromáticos, proyecta cada
// píxel conservando su luminancia y su detalle y normaliza el contraste final
// contra la superficie. El alfa premultiplicado del icono se conserva intacto.
// `mode`: 1 tint, 2 duotone, 3 mono, 4 glow, 5 original.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D paletteTexture;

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

vec3 srgbToLinear(vec3 color) {
    vec3 c = clamp(color, 0.0, 1.0);
    bvec3 low = lessThanEqual(c, vec3(0.04045));
    vec3 linearLow = c / 12.92;
    vec3 linearHigh = pow((c + 0.055) / 1.055, vec3(2.4));
    return mix(linearHigh, linearLow, low);
}

vec3 linearToSrgb(vec3 color) {
    vec3 c = clamp(color, 0.0, 1.0);
    bvec3 low = lessThanEqual(c, vec3(0.0031308));
    vec3 srgbLow = 12.9232102 * c;
    vec3 srgbHigh = 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055;
    return mix(srgbHigh, srgbLow, low);
}

float luminanceOf(vec3 linearColor) {
    return dot(linearColor, vec3(0.2126, 0.7152, 0.0722));
}

float contrastOf(float first, float second) {
    float lighter = max(first, second);
    float darker = min(first, second);
    return (lighter + 0.05) / (darker + 0.05);
}

float cbrtSigned(float value) {
    return sign(value) * pow(abs(value), 1.0 / 3.0);
}

// sRGB lineal -> OKLab (Björn Ottosson).
vec3 linearToOklab(vec3 linearColor) {
    float l = 0.4122214708 * linearColor.r
        + 0.5363325363 * linearColor.g
        + 0.0514459929 * linearColor.b;
    float m = 0.2119034982 * linearColor.r
        + 0.6806995451 * linearColor.g
        + 0.1073969566 * linearColor.b;
    float s = 0.0883024619 * linearColor.r
        + 0.2817188376 * linearColor.g
        + 0.6299787005 * linearColor.b;
    float l_ = cbrtSigned(l);
    float m_ = cbrtSigned(m);
    float s_ = cbrtSigned(s);
    return vec3(
        0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_);
}

vec3 oklabToLinear(vec3 lab) {
    float l_ = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
    float m_ = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
    float s_ = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
    float l = l_ * l_ * l_;
    float m = m_ * m_ * m_;
    float s = s_ * s_ * s_;
    return vec3(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

vec3 mixOklab(vec3 firstLinear, vec3 secondLinear, float amount) {
    vec3 a = linearToOklab(firstLinear);
    vec3 b = linearToOklab(secondLinear);
    return clamp(oklabToLinear(mix(a, b, clamp(amount, 0.0, 1.0))),
        0.0, 1.0);
}

// Empuja una mezcla hacia el ancla de contraste sólo si no alcanza el suelo
// pedido. La búsqueda binaria conserva el tono y el detalle del resto.
vec3 applyContrastFloor(vec3 colorLinear, vec3 surfaceLinear,
        vec3 darkAnchorLinear, vec3 lightAnchorLinear, float floorValue) {
    vec3 color = clamp(colorLinear, 0.0, 1.0);
    vec3 surface = clamp(surfaceLinear, 0.0, 1.0);
    float surfaceLum = luminanceOf(surface);
    float colorLum = luminanceOf(color);
    float target = clamp(floorValue, 1.0, 21.0);
    if (contrastOf(colorLum, surfaceLum) >= target)
        return color;

    bool lightSurface = surfaceLum > 0.34;
    vec3 anchor = lightSurface ? darkAnchorLinear : lightAnchorLinear;
    vec3 extreme = lightSurface ? vec3(0.0) : vec3(1.0);
    if (contrastOf(luminanceOf(clamp(anchor, 0.0, 1.0)), surfaceLum)
            < target)
        anchor = extreme;
    anchor = clamp(anchor, 0.0, 1.0);

    float low = 0.0;
    float high = 1.0;
    for (int i = 0; i < 10; ++i) {
        float mid = (low + high) * 0.5;
        vec3 candidate = clamp(mix(color, anchor, mid), 0.0, 1.0);
        if (contrastOf(luminanceOf(candidate), surfaceLum) >= target)
            high = mid;
        else
            low = mid;
    }
    return clamp(mix(color, anchor, high), 0.0, 1.0);
}

void main() {
    vec4 tex = texture(source, qt_TexCoord0);
    float alpha = tex.a;
    float outAlpha = alpha * ubuf.qt_Opacity;
    if (alpha <= 0.0001) {
        fragColor = vec4(0.0, 0.0, 0.0, outAlpha);
        return;
    }

    // Las texturas de Qt Quick llegan premultiplicadas: se trabaja con el
    // color recto (sRGB -> lineal) y se vuelve a premultiplicar al salir.
    vec3 straight = clamp(tex.rgb / alpha, 0.0, 1.0);
    vec3 straightLinear = srgbToLinear(straight);
    vec3 inputLab = linearToOklab(straightLinear);
    float inputLum = luminanceOf(straightLinear);
    float inputChroma = length(inputLab.yz);
    float colorfulness = smoothstep(0.02, 0.16, inputChroma);
    float amount = clamp(ubuf.intensity, 0.0, 1.0);
    int modeInt = int(ubuf.mode + 0.5);

    vec3 surfaceLinear = srgbToLinear(clamp(ubuf.surfaceColor.rgb, 0.0, 1.0));
    vec3 surfaceLab = linearToOklab(surfaceLinear);
    float surfaceSrgbLuma = dot(clamp(ubuf.surfaceColor.rgb, 0.0, 1.0),
        vec3(0.299, 0.587, 0.114));
    bool lightSurface = surfaceSrgbLuma > 0.5;

    // Proyección a la paleta: se separan neutros y acentos y se normaliza
    // cada grupo por separado para que un icono vivo no caiga en un fondo.
    vec3 neutralAccum = vec3(0.0);
    float neutralWeight = 0.0;
    vec3 accentAccum = vec3(0.0);
    float accentWeight = 0.0;
    float nearestDist = 1000000.0;
    vec3 nearestColor = straightLinear;
    int size = int(ubuf.paletteSize + 0.5);
    float sharpness = max(ubuf.sharpness, 0.001);

    for (int i = 0; i < 64; ++i) {
        if (i >= size)
            break;
        float u = (float(i) + 0.5) / max(ubuf.paletteSize, 1.0);
        vec3 paletteSrgb = clamp(
            texture(paletteTexture, vec2(u, 0.5)).rgb, 0.0, 1.0);
        vec3 paletteLinear = srgbToLinear(paletteSrgb);
        vec3 paletteLab = linearToOklab(paletteLinear);
        float paletteLum = luminanceOf(paletteLinear);
        float paletteChroma = length(paletteLab.yz);
        float paletteRange = max(max(paletteSrgb.r, paletteSrgb.g),
            paletteSrgb.b) - min(min(paletteSrgb.r, paletteSrgb.g),
            paletteSrgb.b);
        bool neutralPalette = paletteChroma < 0.05 || paletteRange < 0.10;

        vec3 diff = inputLab - paletteLab;
        float distSq = diff.x * diff.x * 2.6
            + diff.y * diff.y + diff.z * diff.z;
        nearestDist = min(nearestDist, distSq);
        if (distSq <= nearestDist)
            nearestColor = paletteLinear;
        float lumDelta = inputLum - paletteLum;
        float weight = exp(-sharpness * distSq)
            * exp(-3.0 * lumDelta * lumDelta);
        if (neutralPalette)
            weight *= 1.0 - 0.82 * colorfulness;
        else
            weight *= 0.55 + 0.45 * colorfulness;
        if (inputLum > 0.55 && paletteLum < 0.16)
            weight *= 0.08;
        if (inputLum < 0.08 && paletteLum > 0.82)
            weight *= 0.12;

        if (neutralPalette) {
            neutralAccum += paletteLinear * weight;
            neutralWeight += weight;
        } else {
            accentAccum += paletteLinear * weight;
            accentWeight += weight;
        }
    }

    vec3 combinedColor = nearestColor;
    float combinedWeight = neutralWeight + accentWeight;
    if (combinedWeight > 0.00001)
        combinedColor = (neutralAccum + accentAccum) / combinedWeight;
    vec3 neutralColor = neutralWeight > 0.00001
        ? neutralAccum / neutralWeight : combinedColor;
    vec3 accentColor = accentWeight > 0.00001
        ? accentAccum / accentWeight : combinedColor;
    vec3 projectedLinear = mix(neutralColor, accentColor, colorfulness);
    vec3 projectedLab = linearToOklab(projectedLinear);

    // Mapeo de luminancia: conserva el detalle relativo dentro de una ventana
    // separada de la superficie (oscuro no apaga; claro no lava).
    float rangeFloor = lightSurface
        ? 0.015
        : max(0.14, surfaceLab.x + 0.16);
    float rangeCeil = lightSurface
        ? min(0.76, surfaceLab.x - 0.14)
        : 0.985;
    rangeCeil = max(rangeCeil, rangeFloor + 0.12);
    float detailValue = clamp(ubuf.detail, 0.0, 1.0);
    float baseL = rangeFloor + (rangeCeil - rangeFloor)
        * clamp(inputLab.x, 0.0, 1.0);
    float midL = (rangeFloor + rangeCeil) * 0.5;
    float mappedL = midL + (baseL - midL) * (0.55 + 0.45 * detailValue);
    mappedL = clamp(mappedL, 0.02, 0.985);
    vec3 colorizedLinear = clamp(
        oklabToLinear(vec3(mappedL, projectedLab.y, projectedLab.z)),
        0.0, 1.0);

    vec3 tintLinear = srgbToLinear(clamp(ubuf.tintColor.rgb, 0.0, 1.0));
    vec3 shadowLinear = srgbToLinear(clamp(ubuf.shadowColor.rgb, 0.0, 1.0));
    vec3 highlightLinear = srgbToLinear(
        clamp(ubuf.highlightColor.rgb, 0.0, 1.0));

    // Duotono/mono: luminancia del icono -> extremo oscuro/claro del plan.
    float tone = mix(clamp(inputLum, 0.0, 1.0),
        smoothstep(0.015, 0.9, inputLum), 0.35 + 0.65 * detailValue);
    vec3 duotoneLinear = mixOklab(shadowLinear, highlightLinear, tone);
    vec3 monoLinear = mixOklab(shadowLinear, highlightLinear,
        mix(clamp(inputLum, 0.0, 1.0),
            smoothstep(0.01, 0.94, inputLum), detailValue));

    vec3 resultLinear = straightLinear;
    if (modeInt == 1) {
        // Proyección a la paleta con luminancia preservada.
        resultLinear = mix(straightLinear, colorizedLinear, amount);
    } else if (modeInt == 2) {
        // Duotono: dos tonos del tema con detalle por luminancia.
        float duoAmount = clamp(amount * 1.15 + 0.10, 0.0, 1.0);
        resultLinear = mix(straightLinear, duotoneLinear, duoAmount);
    } else if (modeInt == 3) {
        // Monocromo con contraste por luminancia y dibujo conservado.
        float monoAmount = clamp(amount * 1.20 + 0.15, 0.0, 1.0);
        resultLinear = mix(straightLinear, monoLinear, monoAmount);
    } else if (modeInt == 4) {
        // Brillo: color original con tinte suave; el halo fuerte lo pinta el
        // MultiEffect con haloColor/haloOpacity del plan.
        vec3 softTint = mix(straightLinear,
            mix(colorizedLinear, tintLinear, 0.12),
            clamp(amount * 0.80, 0.0, 0.75));
        resultLinear = softTint;
    } else if (modeInt == 5) {
        // Original: sin teñir; sólo el halo de estado del MultiEffect.
        resultLinear = straightLinear;
    } else {
        resultLinear = mix(straightLinear, colorizedLinear, amount);
    }

    // Suelo de contraste contra la superficie (excepto en `original`, que
    // conserva el color del icono tal cual).
    if (modeInt != 5) {
        resultLinear = applyContrastFloor(resultLinear, surfaceLinear,
            shadowLinear, highlightLinear, ubuf.contrastFloor);
    }

    vec3 finalSrgb = linearToSrgb(clamp(resultLinear, 0.0, 1.0));
    fragColor = vec4(finalSrgb * outAlpha, outAlpha);
}
