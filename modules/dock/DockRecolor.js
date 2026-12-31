// Recoloreado y estilos de los iconos del dock.
//
// Los iconos de app no deben convertirse en siluetas planas: su identidad
// importa. Este módulo calcula, sin Qt ni QML, el plan puro que consumen
// DockTint.qml (shader de proyección/estilos) y el MultiEffect de DockApp
// (ajustes finos y halo). El algoritmo de color es propio de Kabuto Shell
// (GPL-3.0): trabaja en sRGB lineal y OKLab, separa la paleta en neutros y
// acentos, preserva el rango de luminancia y el detalle del icono y garantiza
// contraste contra la superficie activa.
//
// Estilos disponibles (`styleInput`, 5º argumento opcional de plan):
// - auto: elige un estilo según tema/estado; en reposo y estados activos usa
//   proyección (`tint`) mejorada y en hover realza el color original con halo.
// - tint: proyección perceptual a la paleta activa con luminancia preservada.
// - duotone: mapa de luminancia entre sombra y luz/acento de la paleta.
// - mono: monocromo con contraste por luminancia, conservando el dibujo.
// - glow: color original con tinte suave y halo fuerte de acento.
// - original: sin teñir; conserva el color y deja sólo el halo de estado.
//
// Estado y campos del plan:
// - paletteMix: cuánto se mezcla la transformación con el icono original
//   (0.2..0.85; 0 en `original` y apagado; nunca 1.0, que borraría identidad).
// - tint/tintContrast: acento representativo con contraste mínimo contra la
//   superficie.
// - brightness/contrast/saturation: ajustes suaves del MultiEffect.
// - haloColor/haloOpacity/haloBlur: halo del shadow de MultiEffect.
// - shadowColor/highlightColor: extremos de luminancia para duotono/mono.
// - surfaceColor/contrastFloor/detail/mode: datos para el shader.
//
// Toda la lógica es pura (sin dependencias externas) para poder probarla con
// node: colores en hex (#rgb, #rrggbb, #rrggbbaa), rgb()/rgba() o componentes
// { r, g, b, a } (0..1 como QML, o 0..255 si algún canal supera 1).

"use strict";

// Límites del plan. La mezcla de paleta de los estilos con tinte nunca llega
// a 1.0: eso borraría la identidad del icono. Su mínimo coincide con el
// slider (20 %) para que apagarlo sea cuestión del interruptor y no de un
// tinte casi invisible. `original` usa 0 porque no tiñe. Los demás valores
// siguen los rangos que entiende MultiEffect (brightness/contrast -1..1,
// saturation -1.., halo 0..1).
var LIMITS = {
    paletteMixMin: 0.2,
    paletteMixMax: 0.85,
    brightnessMin: -0.12,
    brightnessMax: 0.15,
    lightBrightnessMin: -0.06,
    contrastMin: 0.0,
    contrastMax: 0.25,
    saturationMin: -0.20,
    saturationMax: 0.25,
    haloOpacityMin: 0.0,
    haloOpacityMax: 0.80,
    haloBlurMin: 0.0,
    haloBlurMax: 1.0,
    detailMin: 0.0,
    detailMax: 1.0
};

// Estilos canónicos que acepta normalizeStyle/plan.
var STYLES = ["auto", "tint", "duotone", "mono", "glow", "original"];

// Modo numérico para el uniform `mode` del shader:
// 1 tint, 2 duotone, 3 mono, 4 glow, 5 original.
var STYLE_MODES = {
    tint: 1,
    duotone: 2,
    mono: 3,
    glow: 4,
    original: 5
};

var STYLE_ALIASES = {
    auto: "auto",
    automatic: "auto",
    tint: "tint",
    projection: "tint",
    proyeccion: "tint",
    duotone: "duotone",
    duo: "duotone",
    mono: "mono",
    monochrome: "mono",
    monocromo: "mono",
    glow: "glow",
    halo: "glow",
    brillo: "glow",
    original: "original",
    none: "original",
    color: "original"
};

// Contraste mínimo del halo contra la superficie para que se lea en ambos
// extremos sin convertirse en una mancha. El tinte usa el minContrast de
// cada perfil (3.0..3.5).
var HALO_MIN_CONTRAST = 2.5;

// Contraste mínimo de los extremos duotono/mono contra la superficie.
var SHADOW_MIN_CONTRAST = 2.8;
var INK_MIN_CONTRAST = 4.5;

// Umbral de croma OKLab para separar neutros/superficies de acentos.
var NEUTRAL_CHROMA = 0.05;

// Color neutro de relleno cuando el recolor está apagado: la capa de paleta
// no se instancia y MultiEffect queda neutro, pero el plan debe seguir
// trayendo hex válidos.
var NEUTRAL_COLOR = "#808080";

// Perfiles por estado para la base `tint` (también la usan los estados de
// `auto` que no son hover). Los valores se eligen según la superficie (clara u
// oscura) porque el mismo ajuste no funciona en ambos extremos:
//
// - idle: integra el icono en la paleta sin apagarlo. Mezcla moderada de la
//   proyección, desaturación leve y un brillo casi neutro. En oscuro se sube
//   un poco el brillo para no dejar iconos muertos; en claro se baja muy poco
//   para ganar contraste sin oscurecer de más.
// - running: realce con la paleta activa (más mezcla que idle) y halo suave.
// - focused: más proyección que running, halo más marcado y algo más de
//   contraste.
// - hovered: recupera el color y el brillo del icono (mezcla mínima) y
//   enciende el halo para que el feedback sea inequívoco.
// - pressed: respuesta táctil inmediata con la paleta y halo medio.
//
// tint: qué token temático usar como base ("muted", "accent", "hover").
// tintMix: cuánto se mezcla esa base con la superficie para integrarla.
// minContrast: contraste mínimo del tinte contra la superficie (WCAG no
// textual ~3:1; se sube en estados activos).
var PROFILES = {
    idle: {
        paletteMix: { light: 0.56, dark: 0.52 },
        brightness: { light: -0.02, dark: 0.03 },
        contrast: { light: 0.04, dark: 0.03 },
        saturation: { light: -0.10, dark: -0.08 },
        haloOpacity: { light: 0.0, dark: 0.0 },
        haloBlur: 0.40,
        tint: "accent",
        tintMix: 0.18,
        minContrast: 3.0
    },
    running: {
        paletteMix: { light: 0.68, dark: 0.64 },
        brightness: { light: 0.0, dark: 0.05 },
        contrast: { light: 0.06, dark: 0.05 },
        saturation: { light: -0.04, dark: 0.0 },
        haloOpacity: { light: 0.24, dark: 0.28 },
        haloBlur: 0.50,
        tint: "accent",
        tintMix: 0.08,
        minContrast: 3.2
    },
    focused: {
        paletteMix: { light: 0.80, dark: 0.76 },
        brightness: { light: 0.02, dark: 0.08 },
        contrast: { light: 0.08, dark: 0.07 },
        saturation: { light: 0.02, dark: 0.04 },
        haloOpacity: { light: 0.42, dark: 0.46 },
        haloBlur: 0.62,
        tint: "accent",
        tintMix: 0.04,
        minContrast: 3.5
    },
    hovered: {
        paletteMix: { light: 0.20, dark: 0.20 },
        brightness: { light: 0.05, dark: 0.10 },
        contrast: { light: 0.03, dark: 0.02 },
        saturation: { light: 0.10, dark: 0.12 },
        haloOpacity: { light: 0.58, dark: 0.62 },
        haloBlur: 0.54,
        tint: "hover",
        tintMix: 0.0,
        minContrast: 3.0
    },
    pressed: {
        paletteMix: { light: 0.60, dark: 0.56 },
        brightness: { light: 0.0, dark: 0.05 },
        contrast: { light: 0.06, dark: 0.05 },
        saturation: { light: -0.02, dark: 0.02 },
        haloOpacity: { light: 0.34, dark: 0.38 },
        haloBlur: 0.48,
        tint: "accent",
        tintMix: 0.08,
        minContrast: 3.2
    }
};

// Ajustes por estilo sobre PROFILES. Cada estado conserva la progresión de
// mezcla y halo; `glow` en hovered mantiene los números históricos de hover
// para que `auto` siga cumpliendo el contrato por defecto.
var STYLE_OVERRIDES = {
    tint: {},
    duotone: {
        idle: {
            paletteMix: { light: 0.62, dark: 0.58 },
            brightness: { light: -0.01, dark: 0.03 },
            contrast: { light: 0.03, dark: 0.03 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.0, dark: 0.0 },
            haloBlur: 0.45,
            tint: "accent",
            tintMix: 0.10,
            minContrast: 3.0
        },
        running: {
            paletteMix: { light: 0.72, dark: 0.68 },
            brightness: { light: 0.0, dark: 0.04 },
            contrast: { light: 0.04, dark: 0.04 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.26, dark: 0.30 },
            haloBlur: 0.52,
            tint: "accent",
            tintMix: 0.06,
            minContrast: 3.2
        },
        focused: {
            paletteMix: { light: 0.82, dark: 0.78 },
            brightness: { light: 0.02, dark: 0.06 },
            contrast: { light: 0.06, dark: 0.06 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.44, dark: 0.48 },
            haloBlur: 0.64,
            tint: "accent",
            tintMix: 0.04,
            minContrast: 3.5
        },
        hovered: {
            paletteMix: { light: 0.46, dark: 0.46 },
            brightness: { light: 0.04, dark: 0.08 },
            contrast: { light: 0.03, dark: 0.02 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.58, dark: 0.62 },
            haloBlur: 0.54,
            tint: "hover",
            tintMix: 0.0,
            minContrast: 3.0
        },
        pressed: {
            paletteMix: { light: 0.64, dark: 0.60 },
            brightness: { light: 0.0, dark: 0.04 },
            contrast: { light: 0.04, dark: 0.04 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.34, dark: 0.38 },
            haloBlur: 0.48,
            tint: "accent",
            tintMix: 0.08,
            minContrast: 3.2
        }
    },
    mono: {
        idle: {
            paletteMix: { light: 0.68, dark: 0.64 },
            brightness: { light: -0.01, dark: 0.02 },
            contrast: { light: 0.06, dark: 0.06 },
            saturation: { light: -0.18, dark: -0.16 },
            haloOpacity: { light: 0.0, dark: 0.0 },
            haloBlur: 0.42,
            tint: "accent",
            tintMix: 0.10,
            minContrast: 3.2
        },
        running: {
            paletteMix: { light: 0.76, dark: 0.72 },
            brightness: { light: 0.0, dark: 0.04 },
            contrast: { light: 0.08, dark: 0.08 },
            saturation: { light: -0.18, dark: -0.16 },
            haloOpacity: { light: 0.24, dark: 0.28 },
            haloBlur: 0.50,
            tint: "accent",
            tintMix: 0.06,
            minContrast: 3.2
        },
        focused: {
            paletteMix: { light: 0.84, dark: 0.80 },
            brightness: { light: 0.02, dark: 0.06 },
            contrast: { light: 0.12, dark: 0.12 },
            saturation: { light: -0.18, dark: -0.16 },
            haloOpacity: { light: 0.42, dark: 0.46 },
            haloBlur: 0.62,
            tint: "accent",
            tintMix: 0.04,
            minContrast: 3.5
        },
        hovered: {
            paletteMix: { light: 0.56, dark: 0.54 },
            brightness: { light: 0.05, dark: 0.09 },
            contrast: { light: 0.06, dark: 0.05 },
            saturation: { light: -0.14, dark: -0.12 },
            haloOpacity: { light: 0.58, dark: 0.62 },
            haloBlur: 0.54,
            tint: "hover",
            tintMix: 0.0,
            minContrast: 3.0
        },
        pressed: {
            paletteMix: { light: 0.72, dark: 0.68 },
            brightness: { light: 0.0, dark: 0.04 },
            contrast: { light: 0.08, dark: 0.08 },
            saturation: { light: -0.16, dark: -0.14 },
            haloOpacity: { light: 0.34, dark: 0.38 },
            haloBlur: 0.48,
            tint: "accent",
            tintMix: 0.08,
            minContrast: 3.2
        }
    },
    glow: {
        idle: {
            paletteMix: { light: 0.24, dark: 0.24 },
            brightness: { light: 0.03, dark: 0.04 },
            contrast: { light: 0.02, dark: 0.03 },
            saturation: { light: 0.04, dark: 0.06 },
            haloOpacity: { light: 0.32, dark: 0.36 },
            haloBlur: 0.72,
            tint: "accent",
            tintMix: 0.10,
            minContrast: 3.0
        },
        running: {
            paletteMix: { light: 0.26, dark: 0.26 },
            brightness: { light: 0.04, dark: 0.06 },
            contrast: { light: 0.02, dark: 0.03 },
            saturation: { light: 0.06, dark: 0.08 },
            haloOpacity: { light: 0.48, dark: 0.52 },
            haloBlur: 0.76,
            tint: "accent",
            tintMix: 0.06,
            minContrast: 3.2
        },
        focused: {
            paletteMix: { light: 0.30, dark: 0.30 },
            brightness: { light: 0.06, dark: 0.08 },
            contrast: { light: 0.03, dark: 0.04 },
            saturation: { light: 0.08, dark: 0.10 },
            haloOpacity: { light: 0.64, dark: 0.68 },
            haloBlur: 0.84,
            tint: "accent",
            tintMix: 0.04,
            minContrast: 3.5
        },
        hovered: {
            paletteMix: { light: 0.20, dark: 0.20 },
            brightness: { light: 0.05, dark: 0.10 },
            contrast: { light: 0.03, dark: 0.02 },
            saturation: { light: 0.10, dark: 0.12 },
            haloOpacity: { light: 0.58, dark: 0.62 },
            haloBlur: 0.78,
            tint: "hover",
            tintMix: 0.0,
            minContrast: 3.0
        },
        pressed: {
            paletteMix: { light: 0.24, dark: 0.24 },
            brightness: { light: 0.04, dark: 0.06 },
            contrast: { light: 0.02, dark: 0.03 },
            saturation: { light: 0.06, dark: 0.08 },
            haloOpacity: { light: 0.52, dark: 0.56 },
            haloBlur: 0.74,
            tint: "accent",
            tintMix: 0.08,
            minContrast: 3.2
        }
    },
    original: {
        idle: {
            paletteMix: { light: 0.0, dark: 0.0 },
            brightness: { light: 0.0, dark: 0.0 },
            contrast: { light: 0.0, dark: 0.0 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.0, dark: 0.0 },
            haloBlur: 0.50,
            tint: "accent",
            tintMix: 0.0,
            minContrast: 3.0
        },
        running: {
            paletteMix: { light: 0.0, dark: 0.0 },
            brightness: { light: 0.0, dark: 0.0 },
            contrast: { light: 0.0, dark: 0.0 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.20, dark: 0.24 },
            haloBlur: 0.52,
            tint: "accent",
            tintMix: 0.0,
            minContrast: 3.2
        },
        focused: {
            paletteMix: { light: 0.0, dark: 0.0 },
            brightness: { light: 0.0, dark: 0.0 },
            contrast: { light: 0.0, dark: 0.0 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.36, dark: 0.40 },
            haloBlur: 0.64,
            tint: "accent",
            tintMix: 0.0,
            minContrast: 3.5
        },
        hovered: {
            paletteMix: { light: 0.0, dark: 0.0 },
            brightness: { light: 0.0, dark: 0.0 },
            contrast: { light: 0.0, dark: 0.0 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.50, dark: 0.54 },
            haloBlur: 0.58,
            tint: "hover",
            tintMix: 0.0,
            minContrast: 3.0
        },
        pressed: {
            paletteMix: { light: 0.0, dark: 0.0 },
            brightness: { light: 0.0, dark: 0.0 },
            contrast: { light: 0.0, dark: 0.0 },
            saturation: { light: 0.0, dark: 0.0 },
            haloOpacity: { light: 0.28, dark: 0.32 },
            haloBlur: 0.50,
            tint: "accent",
            tintMix: 0.0,
            minContrast: 3.2
        }
    }
};

// Detalle que conserva cada estilo (0..1) para el shader.
var STYLE_DETAIL = {
    tint: 1.0,
    duotone: 0.88,
    mono: 1.0,
    glow: 0.72,
    original: 1.0
};

var FALLBACK_THEME = {
    surface: "#211f26",
    surfaceContainer: "#211f26",
    surfaceContainerHigh: "#2b2930",
    primary: "#d0bcff",
    secondary: "#ccc2dc",
    tertiary: "#efb8c8",
    onSurface: "#e6e0e9",
    onSurfaceVariant: "#cac4d0",
    onPrimary: "#381e72"
};

var NAMED_COLORS = {
    transparent: { r: 0, g: 0, b: 0, a: 0 },
    black: { r: 0, g: 0, b: 0, a: 1 },
    white: { r: 1, g: 1, b: 1, a: 1 }
};

function clamp(value, min, max) {
    var n = Number(value);
    if (!isFinite(n))
        return min;
    if (n < min)
        return min;
    if (n > max)
        return max;
    return n;
}

function clamp01(value) {
    return clamp(value, 0, 1);
}

function clampSigned(value) {
    return clamp(value, -1, 1);
}

function roundNumber(value, digits) {
    var factor = Math.pow(10, digits === undefined ? 3 : digits);
    var result = Math.round(Number(value) * factor) / factor;
    return result === 0 ? 0 : result;
}

function hexByte(value) {
    var byte = Math.round(clamp01(value) * 255);
    var text = byte.toString(16);
    return text.length < 2 ? "0" + text : text;
}

// Color interno normalizado: componentes 0..1 y alfa 0..1. Devuelve null si
// el valor no representa un color reconocible.
function parseColor(value) {
    if (value === null || value === undefined)
        return null;

    if (typeof value === "string") {
        var text = value.trim();
        if (text.length === 0)
            return null;

        var named = NAMED_COLORS[text.toLowerCase()];
        if (named)
            return { r: named.r, g: named.g, b: named.b, a: named.a };

        if (text.charAt(0) === "#") {
            var hex = text.slice(1);
            if (!/^[0-9a-fA-F]+$/.test(hex))
                return null;
            if (hex.length === 3 || hex.length === 4) {
                var r3 = parseInt(hex.charAt(0) + hex.charAt(0), 16) / 255;
                var g3 = parseInt(hex.charAt(1) + hex.charAt(1), 16) / 255;
                var b3 = parseInt(hex.charAt(2) + hex.charAt(2), 16) / 255;
                var a3 = hex.length === 4
                    ? parseInt(hex.charAt(3) + hex.charAt(3), 16) / 255
                    : 1;
                return { r: r3, g: g3, b: b3, a: a3 };
            }
            if (hex.length === 6 || hex.length === 8) {
                var r6 = parseInt(hex.slice(0, 2), 16) / 255;
                var g6 = parseInt(hex.slice(2, 4), 16) / 255;
                var b6 = parseInt(hex.slice(4, 6), 16) / 255;
                var a6 = hex.length === 8
                    ? parseInt(hex.slice(6, 8), 16) / 255
                    : 1;
                return { r: r6, g: g6, b: b6, a: a6 };
            }
            return null;
        }

        var rgb = /^rgba?\(([^)]+)\)$/i.exec(text);
        if (rgb) {
            var parts = rgb[1].split(",");
            if (parts.length < 3)
                return null;
            var channels = [];
            for (var i = 0; i < 3; ++i) {
                var raw = String(parts[i]).trim();
                var number = parseFloat(raw);
                if (!isFinite(number))
                    return null;
                channels.push(raw.indexOf("%") >= 0 ? number / 100 : number / 255);
            }
            var alpha = 1;
            if (parts.length >= 4) {
                var rawAlpha = String(parts[3]).trim();
                alpha = parseFloat(rawAlpha);
                if (!isFinite(alpha))
                    return null;
                if (rawAlpha.indexOf("%") >= 0)
                    alpha /= 100;
            }
            return {
                r: clamp01(channels[0]),
                g: clamp01(channels[1]),
                b: clamp01(channels[2]),
                a: clamp01(alpha)
            };
        }
        return null;
    }

    if (typeof value === "object") {
        var red;
        var green;
        var blue;
        var opacity = 1;
        if (Array.isArray(value)) {
            if (value.length < 3)
                return null;
            red = Number(value[0]);
            green = Number(value[1]);
            blue = Number(value[2]);
            if (value.length >= 4)
                opacity = Number(value[3]);
        } else {
            if (value.r === undefined || value.g === undefined
                    || value.b === undefined)
                return null;
            red = Number(value.r);
            green = Number(value.g);
            blue = Number(value.b);
            if (value.a !== undefined)
                opacity = Number(value.a);
        }
        if (!isFinite(red) || !isFinite(green) || !isFinite(blue)
                || !isFinite(opacity))
            return null;

        // Los QColor de QML exponen canales 0..1; otros orígenes usan 0..255.
        if (red > 1 || green > 1 || blue > 1) {
            red /= 255;
            green /= 255;
            blue /= 255;
        }
        if (opacity > 1)
            opacity /= 255;
        return {
            r: clamp01(red),
            g: clamp01(green),
            b: clamp01(blue),
            a: clamp01(opacity)
        };
    }

    return null;
}

function mixRgb(first, second, amount) {
    var a = parseColor(first);
    var b = parseColor(second);
    if (!a)
        return b ? { r: b.r, g: b.g, b: b.b, a: b.a } : null;
    if (!b)
        return { r: a.r, g: a.g, b: a.b, a: a.a };
    var t = clamp01(amount);
    return {
        r: a.r * (1 - t) + b.r * t,
        g: a.g * (1 - t) + b.g * t,
        b: a.b * (1 - t) + b.b * t,
        a: 1
    };
}

function toHex(color) {
    var parsed = parseColor(color);
    if (!parsed)
        return "#000000";
    return "#" + hexByte(parsed.r) + hexByte(parsed.g) + hexByte(parsed.b);
}

function mixColors(first, second, amount) {
    return toHex(mixRgb(first, second, amount));
}

function linearChannel(channel) {
    var c = clamp01(channel);
    return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}

function srgbChannelToLinear(channel) {
    return linearChannel(channel);
}

function linearToSrgbChannel(channel) {
    var c = clamp01(channel);
    return c <= 0.0031308
        ? 12.9232102 * c
        : 1.055 * Math.pow(c, 1 / 2.4) - 0.055;
}

function rgbToLinear(color) {
    var parsed = parseColor(color);
    if (!parsed)
        return { r: 0, g: 0, b: 0, a: 1 };
    return {
        r: linearChannel(parsed.r),
        g: linearChannel(parsed.g),
        b: linearChannel(parsed.b),
        a: parsed.a
    };
}

function linearToRgb(linear, alpha) {
    var source = linear && typeof linear === "object" ? linear : {};
    return {
        r: clamp01(linearToSrgbChannel(source.r)),
        g: clamp01(linearToSrgbChannel(source.g)),
        b: clamp01(linearToSrgbChannel(source.b)),
        a: alpha === undefined ? 1 : clamp01(alpha)
    };
}

function mixLinearRgb(first, second, amount) {
    var a = typeof first === "string" ? rgbToLinear(first) : first;
    var b = typeof second === "string" ? rgbToLinear(second) : second;
    if (!a)
        a = { r: 0, g: 0, b: 0 };
    if (!b)
        b = { r: 0, g: 0, b: 0 };
    var t = clamp01(amount);
    return {
        r: a.r * (1 - t) + b.r * t,
        g: a.g * (1 - t) + b.g * t,
        b: a.b * (1 - t) + b.b * t
    };
}

function relativeLuminance(color) {
    var parsed = parseColor(color);
    if (!parsed)
        return 0;
    return linearChannel(parsed.r) * 0.2126
        + linearChannel(parsed.g) * 0.7152
        + linearChannel(parsed.b) * 0.0722;
}

function contrastRatio(first, second) {
    var a = parseColor(first);
    var b = parseColor(second);
    if (!a || !b)
        return 1;
    var la = relativeLuminance(a);
    var lb = relativeLuminance(b);
    var lighter = Math.max(la, lb);
    var darker = Math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
}

function isLightColor(color) {
    var parsed = parseColor(color);
    if (!parsed)
        return false;
    // Misma ponderación que Theme.lightSurface en QML.
    return parsed.r * 0.299 + parsed.g * 0.587 + parsed.b * 0.114 > 0.5;
}

function pickColor(candidates, fallback) {
    for (var i = 0; i < candidates.length; ++i) {
        var parsed = parseColor(candidates[i]);
        if (parsed)
            return parsed;
    }
    return parseColor(fallback) || { r: 0, g: 0, b: 0, a: 1 };
}

function cbrt(value) {
    if (value === 0)
        return 0;
    return value < 0 ? -Math.pow(-value, 1 / 3) : Math.pow(value, 1 / 3);
}

// Conversión sRGB -> OKLab (Björn Ottosson). Trabaja en lineal para la
// distancia perceptual y para separar luminancia de cromaticidad.
function labFromLinear(linear) {
    var r = linear && isFinite(Number(linear.r)) ? Number(linear.r) : 0;
    var g = linear && isFinite(Number(linear.g)) ? Number(linear.g) : 0;
    var b = linear && isFinite(Number(linear.b)) ? Number(linear.b) : 0;
    var l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b;
    var m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b;
    var s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b;
    var l_ = cbrt(l);
    var m_ = cbrt(m);
    var s_ = cbrt(s);
    return {
        L: 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
        a: 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
        b: 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    };
}

function rgbToOklab(color) {
    return labFromLinear(rgbToLinear(color));
}

function linearFromLab(lab) {
    var source = lab && typeof lab === "object" ? lab : {};
    var L = Number(source.L);
    var a = Number(source.a);
    var b = Number(source.b);
    if (!isFinite(L))
        L = 0;
    if (!isFinite(a))
        a = 0;
    if (!isFinite(b))
        b = 0;
    var l_ = L + 0.3963377774 * a + 0.2158037573 * b;
    var m_ = L - 0.1055613458 * a - 0.0638541728 * b;
    var s_ = L - 0.0894841775 * a - 1.2914855480 * b;
    var l = l_ * l_ * l_;
    var m = m_ * m_ * m_;
    var s = s_ * s_ * s_;
    return {
        r: 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        g: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        b: -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    };
}

function oklabToRgb(lab) {
    var linear = linearFromLab(lab);
    return linearToRgb(linear, 1);
}

function oklabChroma(color) {
    var lab = rgbToOklab(color);
    return Math.sqrt(lab.a * lab.a + lab.b * lab.b);
}

function smoothstep(edge0, edge1, value) {
    var x = clamp01((Number(value) - edge0) / (edge1 - edge0));
    return x * x * (3 - 2 * x);
}

// Mezcla el color hacia un ancla hasta alcanzar el contraste pedido contra el
// fondo. Se prefiere el acento (preferredFallback) para no perder el tono; si
// ni siquiera el acento llega, se usa la tinta de la superficie y, por último,
// blanco/negro. Se elige la mezcla mínima para no oscurecer ni aclarar de más.
function ensureContrast(color, background, minRatio, preferredFallback,
        inkFallback) {
    var foreground = parseColor(color);
    var back = parseColor(background);
    if (!foreground || !back)
        return foreground || parseColor(FALLBACK_THEME.onSurface);

    var target = Number(minRatio);
    if (!isFinite(target))
        target = 3.0;
    target = clamp(target, 1.0, 21.0);

    var current = contrastRatio(foreground, back);
    if (current >= target)
        return { r: foreground.r, g: foreground.g, b: foreground.b, a: 1 };

    var candidates = [
        parseColor(preferredFallback),
        parseColor(inkFallback),
        parseColor("#000000"),
        parseColor("#ffffff")
    ];
    var anchor = null;
    for (var i = 0; i < candidates.length; ++i) {
        var candidate = candidates[i];
        if (!candidate)
            continue;
        if (contrastRatio(candidate, back) >= target) {
            anchor = candidate;
            break;
        }
    }
    if (!anchor) {
        // Ni los extremos llegan (fondo de luminancia media y objetivo muy
        // alto): devuelve el candidato con más contraste disponible.
        var best = foreground;
        var bestRatio = current;
        for (var j = 0; j < candidates.length; ++j) {
            if (!candidates[j])
                continue;
            var ratio = contrastRatio(candidates[j], back);
            if (ratio > bestRatio) {
                best = candidates[j];
                bestRatio = ratio;
            }
        }
        return { r: best.r, g: best.g, b: best.b, a: 1 };
    }

    // Búsqueda binaria de la mezcla mínima que alcanza el objetivo.
    var low = 0.0;
    var high = 1.0;
    for (var step = 0; step < 24; ++step) {
        var mid = (low + high) / 2;
        var mixed = mixRgb(foreground, anchor, mid);
        if (contrastRatio(mixed, back) >= target)
            high = mid;
        else
            low = mid;
    }
    var result = mixRgb(foreground, anchor, high);
    return { r: result.r, g: result.g, b: result.b, a: 1 };
}

// Fuerza del tinte (0.2..1.0). Sin valor o inválido usa 1.0, el recolor
// completo que tiñe claramente con la paleta activa.
function normalizeStrength(value) {
    if (value === null || value === undefined || value === "")
        return 1.0;
    var number = Number(value);
    if (!isFinite(number))
        return 1.0;
    return clamp(number, 0.2, 1.0);
}

function normalizeStyle(value) {
    if (value && typeof value === "object" && typeof value.style === "string")
        value = value.style;
    if (typeof value !== "string")
        return "auto";
    var key = value.trim().toLowerCase();
    if (STYLE_ALIASES[key])
        return STYLE_ALIASES[key];
    return "auto";
}

function resolveState(value) {
    if (typeof value === "string") {
        var normalized = value.trim().toLowerCase();
        if (PROFILES[normalized])
            return normalized;
        return "idle";
    }
    if (value && typeof value === "object") {
        if (typeof value.state === "string") {
            var explicit = value.state.trim().toLowerCase();
            if (PROFILES[explicit])
                return explicit;
        }
        if (value.pressed === true || value.touchPressed === true)
            return "pressed";
        if (value.hovered === true)
            return "hovered";
        if (value.focused === true)
            return "focused";
        if (value.running === true || Number(value.instanceCount) > 0)
            return "running";
    }
    return "idle";
}

function normalizeTheme(input) {
    var source = input && typeof input === "object" ? input : {};
    var surface = pickColor([
        source.surfaceContainer,
        source.surface,
        source.m3SurfaceContainer,
        source.m3Surface,
        source.surfaceContainerHigh,
        source.background
    ], FALLBACK_THEME.surface);
    var primary = pickColor([
        source.primary,
        source.accent,
        source.m3Primary
    ], FALLBACK_THEME.primary);
    var onSurface = pickColor([
        source.onSurface,
        source.m3OnSurface,
        source.ink
    ], FALLBACK_THEME.onSurface);
    var onSurfaceVariant = pickColor([
        source.onSurfaceVariant,
        source.m3OnSurfaceVariant,
        source.iconTintMuted
    ], FALLBACK_THEME.onSurfaceVariant);
    var onPrimary = pickColor([
        source.onPrimary,
        source.m3OnPrimary
    ], FALLBACK_THEME.onPrimary);
    var glowColor = pickColor([
        source.glowColor,
        source.glow
    ], primary);
    var lightSurface = typeof source.lightSurface === "boolean"
        ? source.lightSurface
        : isLightColor(surface);

    // Mismos valores por defecto que Theme.qml cuando falta algún token.
    var iconTint = pickColor([source.iconTint],
        lightSurface ? mixRgb(primary, surface, 0.30) : onSurface);
    var iconTintMuted = pickColor([source.iconTintMuted],
        lightSurface ? iconTint : onSurfaceVariant);
    var iconTintHover = pickColor([source.iconTintHover],
        lightSurface ? mixRgb(primary, surface, 0.50) : onSurface);

    var surfaceContainerHigh = pickColor([
        source.surfaceContainerHigh,
        source.chip,
        source.m3SurfaceContainerHigh
    ], mixRgb(surface, onSurface, 0.08));
    var secondary = pickColor([
        source.secondary,
        source.m3Secondary,
        source.accentSecondary
    ], primary);
    var tertiary = pickColor([
        source.tertiary,
        source.m3Tertiary
    ], primary);
    var red = pickColor([source.red, source.m3Red], primary);
    var green = pickColor([source.green, source.m3Green], primary);
    var blue = pickColor([source.blue, source.m3Blue], primary);
    var yellow = pickColor([source.yellow, source.m3Yellow], primary);
    var cyan = pickColor([source.cyan, source.m3Cyan], primary);
    var magenta = pickColor([source.magenta, source.m3Magenta], primary);

    // Paleta de proyección: si llega una lista explícita se respeta; si no,
    // se compone con los roles del tema (superficies + acentos).
    var palette = [];
    if (Array.isArray(source.palette)) {
        for (var i = 0; i < source.palette.length; ++i) {
            var explicit = parseColor(source.palette[i]);
            if (explicit)
                palette.push(toHex(explicit));
        }
    }
    if (palette.length === 0) {
        palette = [
            toHex(surface),
            toHex(surfaceContainerHigh),
            toHex(onSurfaceVariant),
            toHex(onSurface),
            toHex(primary),
            toHex(secondary),
            toHex(tertiary),
            toHex(red),
            toHex(green),
            toHex(blue),
            toHex(yellow),
            toHex(cyan),
            toHex(magenta)
        ];
    }

    return {
        surface: surface,
        surfaceContainerHigh: surfaceContainerHigh,
        primary: primary,
        secondary: secondary,
        tertiary: tertiary,
        onSurface: onSurface,
        onSurfaceVariant: onSurfaceVariant,
        onPrimary: onPrimary,
        glowColor: glowColor,
        iconTint: iconTint,
        iconTintMuted: iconTintMuted,
        iconTintHover: iconTintHover,
        palette: palette,
        lightSurface: lightSurface
    };
}

function baseTintFor(profile, theme) {
    if (profile.tint === "accent")
        return theme.lightSurface ? theme.iconTint : theme.primary;
    if (profile.tint === "hover")
        return theme.iconTintHover;
    return theme.iconTintMuted;
}

// Elige el estilo concreto de `auto` según tema y estado. En hover el icono
// recupera su color con un halo de acento; en reposo y estados activos la
// proyección equilibrada a la paleta es la base.
function chooseAutoStyle(theme, state) {
    if (state === "hovered")
        return "glow";
    if (theme && theme.lightSurface && state === "idle")
        return "tint";
    return "tint";
}

function effectiveStyleFor(style, theme, state) {
    var normalized = normalizeStyle(style);
    if (normalized === "auto")
        return chooseAutoStyle(theme, state);
    return normalized;
}

function mergeProfile(base, override) {
    var result = {
        paletteMix: {
            light: base.paletteMix.light,
            dark: base.paletteMix.dark
        },
        brightness: {
            light: base.brightness.light,
            dark: base.brightness.dark
        },
        contrast: {
            light: base.contrast.light,
            dark: base.contrast.dark
        },
        saturation: {
            light: base.saturation.light,
            dark: base.saturation.dark
        },
        haloOpacity: {
            light: base.haloOpacity.light,
            dark: base.haloOpacity.dark
        },
        haloBlur: base.haloBlur,
        tint: base.tint,
        tintMix: base.tintMix,
        minContrast: base.minContrast
    };
    if (!override)
        return result;
    var keys = ["paletteMix", "brightness", "contrast", "saturation",
        "haloOpacity"];
    for (var i = 0; i < keys.length; ++i) {
        var key = keys[i];
        if (override[key]) {
            if (override[key].light !== undefined)
                result[key].light = override[key].light;
            if (override[key].dark !== undefined)
                result[key].dark = override[key].dark;
        }
    }
    if (override.haloBlur !== undefined)
        result.haloBlur = override.haloBlur;
    if (override.tint !== undefined)
        result.tint = override.tint;
    if (override.tintMix !== undefined)
        result.tintMix = override.tintMix;
    if (override.minContrast !== undefined)
        result.minContrast = override.minContrast;
    return result;
}

function profileFor(style, state) {
    var base = PROFILES[state] || PROFILES.idle;
    var overrides = STYLE_OVERRIDES[style];
    if (!overrides || !overrides[state])
        return mergeProfile(base, null);
    return mergeProfile(base, overrides[state]);
}

// Separa una lista de colores en neutros/superficies y acentos/cromáticos.
function buildPaletteEntries(palette) {
    var entries = [];
    if (!Array.isArray(palette))
        return entries;
    for (var i = 0; i < palette.length; ++i) {
        var parsed = parseColor(palette[i]);
        if (!parsed)
            continue;
        var lab = rgbToOklab(parsed);
        var linear = rgbToLinear(parsed);
        var chroma = Math.sqrt(lab.a * lab.a + lab.b * lab.b);
        var maxChannel = Math.max(parsed.r, parsed.g, parsed.b);
        var minChannel = Math.min(parsed.r, parsed.g, parsed.b);
        var neutral = chroma < NEUTRAL_CHROMA
            || (maxChannel - minChannel) < 0.10;
        entries.push({
            hex: toHex(parsed),
            lab: lab,
            linear: linear,
            luminance: relativeLuminance(parsed),
            chroma: chroma,
            neutral: neutral
        });
    }
    return entries;
}

function weightedAverage(entries, weights) {
    var sr = 0;
    var sg = 0;
    var sb = 0;
    var total = 0;
    for (var i = 0; i < entries.length; ++i) {
        var w = weights[i];
        if (!(w > 0))
            continue;
        total += w;
        sr += entries[i].linear.r * w;
        sg += entries[i].linear.g * w;
        sb += entries[i].linear.b * w;
    }
    if (!(total > 0))
        return null;
    return { r: sr / total, g: sg / total, b: sb / total };
}

// Proyección perceptual de un color a una paleta:
// - distancia en OKLab con más peso en la luminosidad;
// - separación explícita neutros/superficies vs acentos/cromáticos: un color
//   vivo no cae en un fondo oscuro y un gris no se tiñe de más;
// - preserva el rango de luminancia del icono (mapeo L) y el detalle;
// - guarda de luminancia y contraste mínimo final contra la superficie.
function paletteProjection(color, palette, options) {
    var opts = options && typeof options === "object" ? options : {};
    var parsed = parseColor(color);
    if (!parsed)
        parsed = parseColor(FALLBACK_THEME.onSurface);
    var surface = parseColor(opts.surface) || parseColor(FALLBACK_THEME.surface);
    var accentFallback = parseColor(opts.accent) || parseColor(opts.primary);
    var minContrastTarget = Number(opts.minContrast);
    if (!isFinite(minContrastTarget))
        minContrastTarget = 3.0;
    minContrastTarget = clamp(minContrastTarget, 1.0, 21.0);
    var sharpnessValue = Number(opts.sharpness);
    if (!isFinite(sharpnessValue) || sharpnessValue <= 0)
        sharpnessValue = 20.0;
    sharpnessValue = clamp(sharpnessValue, 0.001, 64.0);
    var detail = opts.detail === undefined ? 1.0 : clamp01(opts.detail);

    var entries = buildPaletteEntries(palette);
    if (entries.length === 0) {
        var fallbackTheme = normalizeTheme(opts.theme || opts);
        entries = buildPaletteEntries(fallbackTheme.palette);
    }
    if (entries.length === 0)
        entries = buildPaletteEntries([FALLBACK_THEME.primary]);

    var inputLab = rgbToOklab(parsed);
    var inputLinear = rgbToLinear(parsed);
    var inputLuminance = relativeLuminance(parsed);
    var inputChroma = Math.sqrt(inputLab.a * inputLab.a
        + inputLab.b * inputLab.b);
    var colorfulness = smoothstep(0.02, 0.16, inputChroma);
    var surfaceLight = typeof opts.lightSurface === "boolean"
        ? opts.lightSurface
        : isLightColor(surface);

    var weights = [];
    var combined = [];
    var combinedWeights = [];
    var accentEntries = [];
    var accentWeights = [];
    var neutralEntries = [];
    var neutralWeights = [];
    var accentWeightTotal = 0;
    var neutralWeightTotal = 0;

    for (var i = 0; i < entries.length; ++i) {
        var entry = entries[i];
        var dL = inputLab.L - entry.lab.L;
        var da = inputLab.a - entry.lab.a;
        var db = inputLab.b - entry.lab.b;
        var distSq = dL * dL * 2.6 + da * da + db * db;
        var lumDelta = inputLuminance - entry.luminance;
        var weight = Math.exp(-sharpnessValue * distSq)
            * Math.exp(-3.0 * lumDelta * lumDelta);
        // Un color cromático evita los neutros/superficies; un color gris
        // evita que los acentos dominen la mezcla.
        if (entry.neutral)
            weight *= 1.0 - 0.82 * colorfulness;
        else
            weight *= 0.55 + 0.45 * colorfulness;
        // Guarda extra de luminancia: una entrada brillante no debe caer en
        // un fondo muy oscuro (y viceversa).
        if (inputLuminance > 0.55 && entry.luminance < 0.16)
            weight *= 0.08;
        if (inputLuminance < 0.08 && entry.luminance > 0.82)
            weight *= 0.12;
        if (!isFinite(weight) || weight < 0)
            weight = 0;
        weights.push(weight);
        combinedWeights.push(weight);
        if (entry.neutral) {
            neutralEntries.push(entry);
            neutralWeights.push(weight);
            neutralWeightTotal += weight;
        } else {
            accentEntries.push(entry);
            accentWeights.push(weight);
            accentWeightTotal += weight;
        }
    }

    var combinedColor = weightedAverage(entries, combinedWeights);
    if (!combinedColor) {
        // Si todos los pesos se van a cero (paleta y color muy alejados), se
        // cae a la entrada más cercana en OKLab.
        var nearest = 0;
        var nearestDist = Infinity;
        for (var n = 0; n < entries.length; ++n) {
            var e = entries[n];
            var dl = inputLab.L - e.lab.L;
            var aa = inputLab.a - e.lab.a;
            var bb = inputLab.b - e.lab.b;
            var d = dl * dl + aa * aa + bb * bb;
            if (d < nearestDist) {
                nearestDist = d;
                nearest = n;
            }
        }
        combinedColor = entries[nearest].linear;
        weights[nearest] = 1;
        combinedWeights[nearest] = 1;
        if (entries[nearest].neutral) {
            neutralEntries = [entries[nearest]];
            neutralWeights = [1];
            neutralWeightTotal = 1;
            accentEntries = [];
            accentWeights = [];
            accentWeightTotal = 0;
        } else {
            accentEntries = [entries[nearest]];
            accentWeights = [1];
            accentWeightTotal = 1;
            neutralEntries = [];
            neutralWeights = [];
            neutralWeightTotal = 0;
        }
    }

    // Cada grupo se normaliza por separado: así un color vivo no compite por
    // peso contra un fondo claro/oscurio cercano en luminancia, sino que su
    // cromaticidad elige el grupo de acentos antes de mapear la luminancia.
    var accentColor = weightedAverage(accentEntries, accentWeights);
    var neutralColor = weightedAverage(neutralEntries, neutralWeights);
    if (!accentColor)
        accentColor = neutralColor || combinedColor;
    if (!neutralColor)
        neutralColor = accentColor || combinedColor;
    if (!accentColor)
        accentColor = combinedColor;
    if (!neutralColor)
        neutralColor = combinedColor;

    var accentShare = colorfulness;
    var neutralShare = 1 - accentShare;
    var projectedLinear = mixLinearRgb(neutralColor, accentColor, colorfulness);
    var projectedLab = labFromLinear(projectedLinear);

    // Mapeo de luminancia: comprime el rango del icono dentro de una ventana
    // que se separa de la superficie (en oscuro nunca queda muerto; en claro
    // nunca queda lavado) y conserva el detalle relativo.
    var surfaceLab = rgbToOklab(surface);
    var rangeFloor = surfaceLight
        ? 0.015
        : Math.max(0.14, surfaceLab.L + 0.16);
    var rangeCeil = surfaceLight
        ? Math.min(0.76, surfaceLab.L - 0.14)
        : 0.985;
    if (rangeCeil < rangeFloor + 0.12)
        rangeCeil = rangeFloor + 0.12;
    var baseL = rangeFloor + (rangeCeil - rangeFloor) * clamp01(inputLab.L);
    var midL = (rangeFloor + rangeCeil) * 0.5;
    var mappedL = midL + (baseL - midL) * (0.55 + 0.45 * detail);
    mappedL = clamp(mappedL, 0.02, 0.985);

    var mappedLab = {
        L: mappedL,
        a: projectedLab.a,
        b: projectedLab.b
    };
    var mapped = oklabToRgb(mappedLab);
    var ensured = ensureContrast(mapped, surface, minContrastTarget,
        accentFallback, parseColor(opts.onSurface)
            || parseColor(FALLBACK_THEME.onSurface));

    var projectedHex = toHex(linearToRgb(projectedLinear, 1));
    var mappedHex = toHex(mapped);
    var finalHex = toHex(ensured);

    return {
        input: toHex(parsed),
        paletteColor: projectedHex,
        projected: mappedHex,
        color: finalHex,
        luminance: roundNumber(inputLuminance, 4),
        projectedLuminance: roundNumber(relativeLuminance(projectedHex), 4),
        colorLuminance: roundNumber(relativeLuminance(finalHex), 4),
        contrast: roundNumber(contrastRatio(finalHex, surface), 3),
        minContrast: roundNumber(minContrastTarget, 3),
        accentShare: roundNumber(accentShare, 3),
        neutralShare: roundNumber(neutralShare, 3),
        chroma: roundNumber(inputChroma, 4),
        alpha: roundNumber(parsed.a, 3),
        paletteSize: entries.length,
        lightSurface: surfaceLight
    };
}

function duotonePlan(themeInput, strengthInput, minContrastInput) {
    var theme = normalizeTheme(themeInput);
    var strength = normalizeStrength(strengthInput);
    var target = Number(minContrastInput);
    if (!isFinite(target))
        target = 3.0;
    target = clamp(target, 1.0, 21.0);
    var surface = theme.surface;
    var highlightTarget = Math.max(3.05, target + 0.05);

    var shadowSeed;
    var highlightSeed;
    var shadowTarget;
    if (theme.lightSurface) {
        shadowSeed = mixRgb(theme.onSurface, theme.primary, 0.38);
        shadowTarget = Math.max(4.2, target + 0.8);
        highlightSeed = mixRgb(theme.primary, surface, 0.18);
    } else {
        shadowSeed = mixRgb(surface, theme.primary, 0.34 + 0.10 * strength);
        shadowTarget = Math.max(SHADOW_MIN_CONTRAST, target + 0.05);
        highlightSeed = mixRgb(theme.primary, theme.onSurface, 0.26);
    }
    var shadow = ensureContrast(shadowSeed, surface, shadowTarget,
        theme.primary, theme.onSurface);
    var highlight = ensureContrast(highlightSeed, surface, highlightTarget,
        theme.primary, theme.onSurface);
    if (relativeLuminance(shadow) > relativeLuminance(highlight)) {
        var swap = shadow;
        shadow = highlight;
        highlight = swap;
    }
    var shadowHex = toHex(shadow);
    var highlightHex = toHex(highlight);
    return {
        shadowColor: shadowHex,
        highlightColor: highlightHex,
        surfaceColor: toHex(surface),
        tint: highlightHex,
        shadowContrast: roundNumber(contrastRatio(shadowHex, surface), 3),
        highlightContrast: roundNumber(
            contrastRatio(highlightHex, surface), 3),
        shadowLuminance: roundNumber(relativeLuminance(shadowHex), 4),
        highlightLuminance: roundNumber(relativeLuminance(highlightHex), 4),
        contrastFloor: roundNumber(target, 3),
        lightSurface: theme.lightSurface
    };
}

function monoPlan(themeInput, strengthInput, minContrastInput) {
    var theme = normalizeTheme(themeInput);
    var strength = normalizeStrength(strengthInput);
    var target = Number(minContrastInput);
    if (!isFinite(target))
        target = 3.0;
    target = clamp(target, 1.0, 21.0);
    var surface = theme.surface;
    var inkSeed = mixRgb(theme.onSurface, theme.primary,
        theme.lightSurface ? 0.14 : 0.22);
    var ink = ensureContrast(inkSeed, surface,
        Math.max(INK_MIN_CONTRAST, target + 0.8), theme.onSurface,
        theme.primary);
    var midTarget = Math.max(SHADOW_MIN_CONTRAST, target + 0.05);
    var midSeed = mixRgb(surface, ink, 0.28 + 0.12 * strength);
    var mid = ensureContrast(midSeed, surface, midTarget, ink, theme.onSurface);
    var shadow;
    var highlight;
    if (theme.lightSurface) {
        shadow = ink;
        highlight = mid;
    } else {
        shadow = mid;
        highlight = ink;
    }
    if (relativeLuminance(shadow) > relativeLuminance(highlight)) {
        var swap = shadow;
        shadow = highlight;
        highlight = swap;
    }
    var shadowHex = toHex(shadow);
    var highlightHex = toHex(highlight);
    return {
        shadowColor: shadowHex,
        highlightColor: highlightHex,
        inkColor: toHex(ink),
        surfaceColor: toHex(surface),
        tint: highlightHex,
        shadowContrast: roundNumber(contrastRatio(shadowHex, surface), 3),
        highlightContrast: roundNumber(
            contrastRatio(highlightHex, surface), 3),
        shadowLuminance: roundNumber(relativeLuminance(shadowHex), 4),
        highlightLuminance: roundNumber(relativeLuminance(highlightHex), 4),
        contrastFloor: roundNumber(target, 3),
        lightSurface: theme.lightSurface
    };
}

// Plan neutro para cuando el usuario apaga el recoloreado: DockTint no
// instancia el shader y MultiEffect no toca el icono original (sin mezcla de
// paleta, sin ajustes y sin halo). Sólo cambia lightSurface según el tema; el
// resto es constante para que el apagado se comporte igual en superficies
// claras y oscuras.
function disabledPlan(state, theme, style, effectiveStyle) {
    return {
        state: state,
        enabled: false,
        lightSurface: theme.lightSurface,
        style: style,
        effectiveStyle: effectiveStyle,
        mode: STYLE_MODES[effectiveStyle] || 1,
        paletteMix: roundNumber(0, 3),
        tint: NEUTRAL_COLOR,
        tintContrast: roundNumber(1, 3),
        minContrast: roundNumber(0, 3),
        brightness: roundNumber(0, 3),
        contrast: roundNumber(0, 3),
        saturation: roundNumber(0, 3),
        haloColor: NEUTRAL_COLOR,
        haloOpacity: roundNumber(0, 3),
        haloBlur: roundNumber(0, 3),
        shadowColor: NEUTRAL_COLOR,
        highlightColor: NEUTRAL_COLOR,
        surfaceColor: NEUTRAL_COLOR,
        contrastFloor: roundNumber(1, 3),
        detail: roundNumber(0, 3),
        surfaceMix: roundNumber(0, 3)
    };
}

// Calcula el plan de recolor y estilo para un estado y un tema.
//
// `stateInput` puede ser un nombre ("idle", "running", "focused", "hovered",
// "pressed") o un objeto de flags { pressed, hovered, focused, running }.
// `themeInput` acepta los tokens de Theme (surface/surfaceContainer, primary,
// secondary, tertiary, onSurface, iconTint, iconTintMuted, iconTintHover,
// glowColor, lightSurface, palette, ...) como hex, rgb() o componentes
// { r, g, b, a }.
// `enabledInput` permite apagar el recolor: sólo `false` lo desactiva; las
// llamadas de dos argumentos siguen activas por compatibilidad.
// `strengthInput` (0.2..1.0, por defecto 1.0) escala la mezcla de paleta para
// que el usuario pueda suavizarla sin volver al tinte casi invisible.
// `styleInput` (auto/tint/duotone/mono/glow/original; por defecto auto) elige
// el estilo de icono.
//
// Devuelve valores para DockTint y el MultiEffect que lo acompaña:
// - paletteMix 0.2..0.85 (0 si está apagado o en original): mezcla con el
//   icono original; conserva la identidad sin volverlo plano
// - tint/tintContrast: tinte de acento representativo con contraste mínimo
// - shadowColor/highlightColor: extremos de luminancia para duotono/mono
// - surfaceColor/contrastFloor/detail/mode: datos del shader
// - brightness/contrast/saturation como desplazamientos de MultiEffect
// - haloColor/haloOpacity/haloBlur para el shadow (glow sin desplazamiento)
function plan(stateInput, themeInput, enabledInput, strengthInput, styleInput) {
    var state = resolveState(stateInput);
    var theme = normalizeTheme(themeInput);
    var style = normalizeStyle(styleInput);
    var effectiveStyle = effectiveStyleFor(style, theme, state);
    if (enabledInput === false)
        return disabledPlan(state, theme, style, effectiveStyle);

    var profile = profileFor(effectiveStyle, state);
    var mode = theme.lightSurface ? "light" : "dark";
    var strength = normalizeStrength(strengthInput);

    var tintBase = baseTintFor(profile, theme);
    var tintMixed = mixRgb(tintBase, theme.surface, profile.tintMix);
    // Margen extra para que el redondeo a hex no deje el contraste justo por
    // debajo del mínimo.
    var accentAdjusted = ensureContrast(tintMixed, theme.surface,
        profile.minContrast + 0.05, theme.primary, theme.onSurface);
    var accentHex = toHex(accentAdjusted);

    var duo = duotonePlan(theme, strength, profile.minContrast);
    var mono = effectiveStyle === "mono"
        ? monoPlan(theme, strength, profile.minContrast) : null;

    var tintHex;
    var shadowHex;
    var highlightHex;
    if (effectiveStyle === "duotone") {
        tintHex = duo.highlightColor;
        shadowHex = duo.shadowColor;
        highlightHex = duo.highlightColor;
    } else if (effectiveStyle === "mono") {
        tintHex = mono.highlightColor;
        shadowHex = mono.shadowColor;
        highlightHex = mono.highlightColor;
    } else if (effectiveStyle === "glow") {
        tintHex = accentHex;
        shadowHex = duo.shadowColor;
        highlightHex = accentHex;
    } else if (effectiveStyle === "original") {
        tintHex = accentHex;
        shadowHex = duo.shadowColor;
        highlightHex = duo.highlightColor;
    } else {
        tintHex = accentHex;
        shadowHex = duo.shadowColor;
        highlightHex = accentHex;
    }

    var paletteMix;
    if (effectiveStyle === "original") {
        paletteMix = 0;
    } else {
        paletteMix = clamp(profile.paletteMix[mode] * strength,
            LIMITS.paletteMixMin, LIMITS.paletteMixMax);
    }
    var brightness = clamp(profile.brightness[mode],
        LIMITS.brightnessMin, LIMITS.brightnessMax);
    if (theme.lightSurface)
        brightness = Math.max(brightness, LIMITS.lightBrightnessMin);
    var contrast = clamp(profile.contrast[mode],
        LIMITS.contrastMin, LIMITS.contrastMax);
    var saturation = clamp(profile.saturation[mode],
        LIMITS.saturationMin, LIMITS.saturationMax);
    var haloOpacity = clamp(profile.haloOpacity[mode],
        LIMITS.haloOpacityMin, LIMITS.haloOpacityMax);
    var haloBlur = clamp(profile.haloBlur,
        LIMITS.haloBlurMin, LIMITS.haloBlurMax);
    var detail = STYLE_DETAIL[effectiveStyle];
    if (detail === undefined)
        detail = 1.0;
    detail = clamp(detail, LIMITS.detailMin, LIMITS.detailMax);

    var haloAdjusted = ensureContrast(theme.glowColor, theme.surface,
        HALO_MIN_CONTRAST, theme.primary, theme.onSurface);
    var haloHex = toHex(haloAdjusted);

    var tintFinal = parseColor(tintHex);
    var tintContrast = contrastRatio(tintFinal, theme.surface);

    return {
        state: state,
        enabled: true,
        lightSurface: theme.lightSurface,
        style: style,
        effectiveStyle: effectiveStyle,
        mode: STYLE_MODES[effectiveStyle] || 1,
        paletteMix: roundNumber(paletteMix, 3),
        tint: tintHex,
        tintContrast: roundNumber(tintContrast, 3),
        minContrast: roundNumber(profile.minContrast, 3),
        brightness: roundNumber(brightness, 3),
        contrast: roundNumber(contrast, 3),
        saturation: roundNumber(saturation, 3),
        haloColor: haloHex,
        haloOpacity: roundNumber(haloOpacity, 3),
        haloBlur: roundNumber(haloBlur, 3),
        shadowColor: shadowHex,
        highlightColor: highlightHex,
        surfaceColor: toHex(theme.surface),
        contrastFloor: roundNumber(profile.minContrast, 3),
        detail: roundNumber(detail, 3),
        surfaceMix: roundNumber(profile.tintMix, 3)
    };
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        LIMITS: LIMITS,
        PROFILES: PROFILES,
        STYLES: STYLES,
        STYLE_MODES: STYLE_MODES,
        STYLE_OVERRIDES: STYLE_OVERRIDES,
        clamp: clamp,
        clamp01: clamp01,
        clampSigned: clampSigned,
        parseColor: parseColor,
        toHex: toHex,
        mixColors: mixColors,
        mixRgb: mixRgb,
        srgbToLinear: rgbToLinear,
        linearToRgb: linearToRgb,
        linearToSrgbChannel: linearToSrgbChannel,
        rgbToOklab: rgbToOklab,
        oklabToRgb: oklabToRgb,
        oklabChroma: oklabChroma,
        relativeLuminance: relativeLuminance,
        contrastRatio: contrastRatio,
        ensureContrast: ensureContrast,
        normalizeStrength: normalizeStrength,
        normalizeStyle: normalizeStyle,
        resolveState: resolveState,
        normalizeTheme: normalizeTheme,
        paletteProjection: paletteProjection,
        duotonePlan: duotonePlan,
        monoPlan: monoPlan,
        plan: plan
    };
}
