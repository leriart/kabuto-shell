// Perfiles visuales de Kabuto Shell.
//
// Cada perfil reúne forma, sombra, tipografía, disposición de barra/dock y
// tratamiento de superficies (sólido, degradado o trama halftone). Los siete
// estilos inspirados en Ambxst están reimplementados con datos propios y
// tokens del tema; "kabuto" conserva el aspecto clásico de la shell y absorbe
// los antiguos Ambxst Default/Caelestiax, que no aportaban una forma distinta. Los
// cuatro perfiles "ryoku-*" complementan el catálogo con lecturas propias de
// los lenguajes Lithic, Material, Adwaita y Fluent (papel/tinta/oro con
// chaflanes, tonos Material, libadwaita limpio y Mica oscuro).
//
// El módulo es puro (sin QML ni acceso a archivos) y se carga tanto con node
// como desde QML: las funciones devuelven siempre copias para que nadie
// modifique el catálogo interno.

"use strict";

var DEFAULT_PROFILE = "kabuto";

var PROFILE_IDS = [
    "kabuto",
    "dotsquared",
    "frutiger-aero",
    "frutiger-aqua",
    "gnome",
    "liquid-glass",
    "manga",
    "retro",
    "ryoku-lithic",
    "ryoku-material",
    "ryoku-adwaita",
    "ryoku-fluent"
];

var SURFACE_VARIANTS = [
    "bg", "popup", "bar", "dock", "rail", "card", "chip", "pane", "common",
    // Superficies de controles y botones (equivalentes a srFocus, srPrimary,
    // srPrimaryFocus y srInternalBg de Ambxst, y sus equivalentes Ryoku):
    // dejan que el tema/preset pinte también los botones, no sólo los paneles.
    "focus", "primary", "primaryFocus", "internalbg"
];

var SURFACE_KINDS = ["solid", "linear", "radial", "halftone"];

var PALETTE_STYLES = ["material", "oled", "perla", "ghost", "mamba-negra"];

// Tokens M3 que consume el resto de la shell. Se resuelven todos aunque el
// perfil sólo sobrescriba algunos.
var M3_TOKENS = [
    "surface",
    "surfaceContainerLowest",
    "surfaceContainerLow",
    "surfaceContainer",
    "surfaceContainerHigh",
    "surfaceContainerHighest",
    "fgSurface",
    "fgSurfaceVariant",
    "outline",
    "outlineVariant",
    "primary",
    "fgPrimary",
    "secondary",
    "tertiary",
    "error",
    "errorContainer",
    "fgErrorContainer"
];

var EXTRA_ROLES = [
    "background", "surfaceDim", "surfaceBright", "surfaceVariant",
    "surfaceTint", "onSurface", "onSurfaceVariant", "onPrimary",
    "onErrorContainer", "primaryContainer", "primaryFixed",
    "primaryFixedDim", "secondaryContainer", "secondaryFixed",
    "secondaryFixedDim", "tertiaryContainer", "tertiaryFixed",
    "tertiaryFixedDim", "blueContainer", "greenContainer", "cyan",
    "overBackground", "overSurface", "overSurfaceVariant",
    "overPrimary", "overPrimaryContainer", "overSecondary",
    "overSecondaryContainer", "overTertiary", "overTertiaryContainer",
    "overError", "overErrorContainer", "overWhite", "overWhiteContainer",
    "white", "inverseSurface", "inverseOnSurface", "shadow"
];

var ROLE_ALIASES = {
    onSurface: "fgSurface",
    onSurfaceVariant: "fgSurfaceVariant",
    onPrimary: "fgPrimary",
    onErrorContainer: "fgErrorContainer",
    background: "surface",
    // Roles propios del lenguaje Ambxst. resolvePalette() los deriva de la
    // paleta M3 (surface/overBackground -> surface y surfaceBright, etc.)
    // para que los degradados, halftones y bordes de los perfiles se
    // comporten como en Ambxst sin depender de claves extra en colors.json.
    overBackground: "fgSurface",
    overSurface: "fgSurface",
    overSurfaceVariant: "fgSurfaceVariant",
    overPrimary: "fgPrimary",
    overErrorContainer: "fgErrorContainer",
    inverseSurface: "fgSurface",
    inverseOnSurface: "surface",
    shadow: "#000000",
    scrim: "#000000"
};

// ── Paletas fijas de los estilos que no dependen de matugen ───────────────

var AERO_COLORS = {
    background: "#E8F6FF",
    surface: "#F4FBFF",
    surfaceDim: "#CFE7F7",
    surfaceBright: "#FFFFFF",
    surfaceVariant: "#D0E6F5",
    surfaceTint: "#2F8FD3",
    surfaceContainerLowest: "#FFFFFF",
    surfaceContainerLow: "#EAF5FD",
    surfaceContainer: "#E1F0FB",
    surfaceContainerHigh: "#D5E9F7",
    surfaceContainerHighest: "#C6E0F2",
    fgSurface: "#0E2A3B",
    fgSurfaceVariant: "#3B5A6D",
    fgPrimary: "#FFFFFF",
    outline: "#5D7F94",
    outlineVariant: "#A9C9DC",
    primary: "#1686D1",
    primaryContainer: "#B7E2FF",
    secondary: "#2C9E86",
    secondaryContainer: "#C2F0E4",
    secondaryFixed: "#9FE3D2",
    tertiary: "#5A8AD8",
    tertiaryContainer: "#D7E8FF",
    error: "#B3261E",
    errorContainer: "#F9DEDC",
    fgErrorContainer: "#410E0B",
    blueContainer: "#B9E4FF",
    greenContainer: "#C7F2E2",
    cyan: "#7FD8E8",
    inverseSurface: "#0E2A3B",
    inverseOnSurface: "#EAF7FF",
    shadow: "#0B2A3D"
};

var AQUA_COLORS = {
    background: "#99D0FC",
    surface: "#1686D1",
    surfaceDim: "#0D75BC",
    surfaceBright: "#99D0FC",
    surfaceVariant: "#1A548B",
    surfaceTint: "#99D0FC",
    surfaceContainerLowest: "#99D0FC",
    surfaceContainerLow: "#1686D1",
    surfaceContainer: "#128ADB",
    surfaceContainerHigh: "#0D75BC",
    surfaceContainerHighest: "#1A548B",
    fgSurface: "#FFFFFF",
    fgSurfaceVariant: "#E3F3FF",
    fgPrimary: "#062B49",
    outline: "#4DA1DA",
    outlineVariant: "#4DA1DA",
    primary: "#99D0FC",
    primaryContainer: "#0D75BC",
    secondary: "#769CDB",
    secondaryContainer: "#128ADB",
    secondaryFixed: "#99D0FC",
    tertiary: "#4DD0E1",
    tertiaryContainer: "#0D75BC",
    error: "#7A1C1C",
    errorContainer: "#4D1010",
    fgErrorContainer: "#FFE3E3",
    blueContainer: "#1686D1",
    greenContainer: "#0D75BC",
    cyan: "#7FE7F5",
    inverseSurface: "#1A548B",
    inverseOnSurface: "#E3F3FF",
    shadow: "#0D4B7A"
};

var GNOME_COLORS = {
    background: "#000000",
    surface: "#181818",
    surfaceDim: "#000000",
    surfaceBright: "#303030",
    surfaceVariant: "#1A1A1A",
    surfaceTint: "#3584E4",
    surfaceContainerLowest: "#000000",
    surfaceContainerLow: "#000000",
    surfaceContainer: "#000000",
    surfaceContainerHigh: "#0F0F0F",
    surfaceContainerHighest: "#1A1A1A",
    fgSurface: "#FFFFFF",
    fgSurfaceVariant: "#B5B5B5",
    fgPrimary: "#FFFFFF",
    outline: "#777777",
    outlineVariant: "#303030",
    primary: "#3584E4",
    primaryContainer: "#1B4B7A",
    secondary: "#62A0EA",
    secondaryContainer: "#1F3A57",
    secondaryFixed: "#9ECBFF",
    tertiary: "#9141AC",
    tertiaryContainer: "#4A2357",
    error: "#E01B24",
    errorContainer: "#5C1114",
    fgErrorContainer: "#FFDAD6",
    blueContainer: "#1B4B7A",
    greenContainer: "#1D4A2E",
    cyan: "#5BC8E8",
    inverseSurface: "#FFFFFF",
    inverseOnSurface: "#000000",
    shadow: "#000000"
};

var MANGA_COLORS = {
    background: "#FFFFFF",
    surface: "#EDEDED",
    surfaceDim: "#DADADA",
    surfaceBright: "#DEDEDE",
    surfaceVariant: "#E0E0E0",
    surfaceTint: "#111111",
    surfaceContainerLowest: "#FFFFFF",
    surfaceContainerLow: "#F7F7F7",
    surfaceContainer: "#F1F1F1",
    surfaceContainerHigh: "#E6E6E6",
    surfaceContainerHighest: "#D8D8D8",
    fgSurface: "#0A0A0A",
    fgSurfaceVariant: "#3A3A3A",
    fgPrimary: "#FFFFFF",
    outline: "#111111",
    outlineVariant: "#9A9A9A",
    primary: "#D7263D",
    primaryContainer: "#FFE1E5",
    secondary: "#111111",
    secondaryContainer: "#E5E5E5",
    secondaryFixed: "#FFFFFF",
    tertiary: "#2B59C3",
    tertiaryContainer: "#DDE6FF",
    error: "#B00020",
    errorContainer: "#FFDAD6",
    fgErrorContainer: "#410002",
    blueContainer: "#DDE6FF",
    greenContainer: "#D7F2E4",
    cyan: "#2B59C3",
    inverseSurface: "#111111",
    inverseOnSurface: "#FFFFFF",
    shadow: "#000000"
};

var RETRO_COLORS = {
    background: "#F2ECD9",
    surface: "#EBE3CE",
    surfaceDim: "#D8CFB8",
    surfaceBright: "#FBF7EA",
    surfaceVariant: "#D5CAB0",
    surfaceTint: "#1D5C45",
    surfaceContainerLowest: "#FBF7EA",
    surfaceContainerLow: "#F2ECD9",
    surfaceContainer: "#E8E0CA",
    surfaceContainerHigh: "#DDD3BA",
    surfaceContainerHighest: "#CFC3A8",
    fgSurface: "#161510",
    fgSurfaceVariant: "#3E3A2D",
    fgPrimary: "#F7F2E3",
    outline: "#231F17",
    outlineVariant: "#8C8069",
    primary: "#1F6F54",
    primaryContainer: "#CBE8D9",
    secondary: "#8A3A2A",
    secondaryContainer: "#F2D5CE",
    secondaryFixed: "#D7E8DA",
    tertiary: "#8A6A1F",
    tertiaryContainer: "#F3E4B5",
    error: "#A5231B",
    errorContainer: "#F7D6D1",
    fgErrorContainer: "#3B0A07",
    blueContainer: "#C9DDF0",
    greenContainer: "#CDE8D4",
    cyan: "#2B7C8A",
    inverseSurface: "#161510",
    inverseOnSurface: "#F2ECD9",
    shadow: "#1B1710"
};

// Ryoku Lithic: papel cálido, tinta oscura y un oro reservado para el acento.
// Los minerales (jade, lapis, ámbar, jasper) son estados fijos, no acentos.
var LITHIC_COLORS = {
    background: "#EFE6D3",
    surface: "#F6F0E1",
    surfaceDim: "#E3D8C2",
    surfaceBright: "#FDF9EF",
    surfaceVariant: "#E7DECB",
    surfaceTint: "#B8892E",
    surfaceContainerLowest: "#FBF6EA",
    surfaceContainerLow: "#F5EEDD",
    surfaceContainer: "#F0E7D4",
    surfaceContainerHigh: "#E8DDC6",
    surfaceContainerHighest: "#DDD0B6",
    fgSurface: "#1B1813",
    fgSurfaceVariant: "#4B4336",
    fgPrimary: "#1B1405",
    outline: "#3A3328",
    outlineVariant: "#A79B84",
    primary: "#B8892E",
    primaryContainer: "#EAD8AC",
    secondary: "#2F7A5C",
    secondaryContainer: "#CDE7D7",
    secondaryFixed: "#B7DCC6",
    tertiary: "#2E5E9E",
    tertiaryContainer: "#D2E0F6",
    error: "#B23A2E",
    errorContainer: "#F4D2CD",
    fgErrorContainer: "#4A0F0A",
    blueContainer: "#D2E0F6",
    greenContainer: "#CDE7D7",
    cyan: "#3C7F8C",
    inverseSurface: "#1B1813",
    inverseOnSurface: "#F6F0E1",
    shadow: "#1B1813",
    onSurface: "#1B1813",
    onSurfaceVariant: "#4B4336",
    onPrimary: "#1B1405",
    onErrorContainer: "#4A0F0A",
    gold: "#B8892E",
    onGold: "#1B1405",
    goldInk: "#8A6418",
    jade: "#2F7A5C",
    lapis: "#2E5E9E",
    amber: "#C77A18",
    jasper: "#B23A2E",
    paper: "#F6F0E1",
    ink: "#1B1813",
    vein: "#A79B84"
};

// Ryoku Adwaita: gris cálido de ventana, vistas blancas y un azul sobrio.
var ADWAITA_COLORS = {
    background: "#F6F5F4",
    surface: "#F6F5F4",
    surfaceDim: "#E6E4E1",
    surfaceBright: "#FFFFFF",
    surfaceVariant: "#E8E7E5",
    surfaceTint: "#3584E4",
    surfaceContainerLowest: "#FFFFFF",
    surfaceContainerLow: "#FAF9F8",
    surfaceContainer: "#F1F0EE",
    surfaceContainerHigh: "#E8E7E5",
    surfaceContainerHighest: "#DEDCDA",
    fgSurface: "#1E1E1E",
    fgSurfaceVariant: "#5E5C5A",
    fgPrimary: "#FFFFFF",
    outline: "#8A8886",
    outlineVariant: "#D6D4D1",
    primary: "#3584E4",
    primaryContainer: "#D6E6FA",
    secondary: "#5E5C64",
    secondaryContainer: "#E4E2E1",
    secondaryFixed: "#D6E6FA",
    tertiary: "#9141AC",
    tertiaryContainer: "#EBD7F2",
    error: "#C01C28",
    errorContainer: "#F9DADB",
    fgErrorContainer: "#410E0B",
    blueContainer: "#D6E6FA",
    greenContainer: "#D7EEDB",
    cyan: "#2B8FA8",
    inverseSurface: "#2C2C2C",
    inverseOnSurface: "#F6F5F4",
    shadow: "#000000",
    onSurface: "#1E1E1E",
    onSurfaceVariant: "#5E5C5A",
    onPrimary: "#FFFFFF",
    onErrorContainer: "#410E0B",
    accent: "#3584E4"
};

// Ryoku Fluent: Mica oscuro por capas (#202020/#2B2B2B/#333333) con azul
// cielo de acento y tinta clara.
var FLUENT_COLORS = {
    background: "#1B1B1B",
    surface: "#202020",
    surfaceDim: "#181818",
    surfaceBright: "#454545",
    surfaceVariant: "#2B2B2B",
    surfaceTint: "#60CDFF",
    surfaceContainerLowest: "#181818",
    surfaceContainerLow: "#242424",
    surfaceContainer: "#2B2B2B",
    surfaceContainerHigh: "#333333",
    surfaceContainerHighest: "#3D3D3D",
    fgSurface: "#FFFFFF",
    fgSurfaceVariant: "#C8C8C8",
    fgPrimary: "#0A1A24",
    outline: "#8A8A8A",
    outlineVariant: "#4A4A4A",
    primary: "#60CDFF",
    primaryContainer: "#1E3A4A",
    secondary: "#4CC2FF",
    secondaryContainer: "#1B3442",
    secondaryFixed: "#BDE9FF",
    tertiary: "#9A8CFF",
    tertiaryContainer: "#302A55",
    error: "#FF99A4",
    errorContainer: "#5A1A22",
    fgErrorContainer: "#FFDAD6",
    blueContainer: "#1E3A4A",
    greenContainer: "#1E3B2B",
    cyan: "#60CDFF",
    inverseSurface: "#F3F3F3",
    inverseOnSurface: "#1B1B1B",
    shadow: "#000000",
    onSurface: "#FFFFFF",
    onSurfaceVariant: "#C8C8C8",
    onPrimary: "#0A1A24",
    onErrorContainer: "#FFDAD6",
    accent: "#60CDFF",
    mica: "#2B2B2B",
    micaAlt: "#333333"
};

// ── Constructores de superficies ──────────────────────────────────────────

function solid(role, opacity, borderColor, borderWidth, itemColor) {
    return {
        kind: "solid",
        opacity: opacity === undefined ? 1 : opacity,
        angle: 0,
        centerX: 0.5,
        centerY: 0.5,
        stops: [[role, 0]],
        border: { color: borderColor || role, width: borderWidth || 0 },
        itemColor: itemColor || "fgSurface"
    };
}

function linear(stops, opacity, angle, borderColor, borderWidth, itemColor) {
    return {
        kind: "linear",
        opacity: opacity === undefined ? 1 : opacity,
        angle: angle || 0,
        centerX: 0.5,
        centerY: 0.5,
        stops: stops,
        border: { color: borderColor || "outline", width: borderWidth || 0 },
        itemColor: itemColor || "fgSurface"
    };
}

function radial(stops, opacity, centerX, centerY, borderColor, borderWidth, itemColor) {
    return {
        kind: "radial",
        opacity: opacity === undefined ? 1 : opacity,
        angle: 0,
        centerX: centerX === undefined ? 0.5 : centerX,
        centerY: centerY === undefined ? 0 : centerY,
        stops: stops,
        border: { color: borderColor || "outline", width: borderWidth || 0 },
        itemColor: itemColor || "fgSurface"
    };
}

function halftone(stops, opacity, dotMin, dotMax, start, end,
                  dotColor, backgroundColor, borderColor, borderWidth, itemColor) {
    return {
        kind: "halftone",
        opacity: opacity === undefined ? 1 : opacity,
        angle: 0,
        centerX: 0.5,
        centerY: 0.5,
        stops: stops,
        halftone: {
            dotMin: dotMin === undefined ? 0 : dotMin,
            dotMax: dotMax === undefined ? 2 : dotMax,
            start: start === undefined ? 0 : start,
            end: end === undefined ? 1 : end,
            dotColor: dotColor || "primary",
            backgroundColor: backgroundColor || "surface"
        },
        border: { color: borderColor || "outline", width: borderWidth || 0 },
        itemColor: itemColor || "fgSurface"
    };
}

// ── Catálogo de perfiles ──────────────────────────────────────────────────

var PROFILES = [
    {
        id: "kabuto",
        name: "Kabuto",
        kanji: "兜",
        description: "Aspecto clásico de Kabuto Shell: superficies sólidas, esquinas redondeadas y la barra lip de siempre.",
        palette: null,
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.30, blur: 0.45, offsetX: 0, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "lip", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: false, showShadow: true,
            contain: false, squished: false, position: "top"
        },
        dock: { variant: "default", margin: 4, spacing: 4, position: "bottom" },
        surfaces: {
            bg: solid("surfaceContainer", 1, "outlineVariant", 0),
            popup: solid("surfaceContainer", 1, "outlineVariant", 0),
            bar: solid("surfaceContainer", 1, "outlineVariant", 0),
            dock: solid("surfaceContainer", 1, "outlineVariant", 0),
            rail: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            card: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            pane: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            common: solid("surfaceContainer", 1, "outlineVariant", 0),
            focus: solid("surfaceContainerHigh", 1, "outlineVariant", 0, "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: solid("primary", 1, "fgPrimary", 0, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 1, "outlineVariant", 0, "fgSurface")
        }
    },
    {
        id: "dotsquared",
        name: "Dotsquared",
        kanji: "点",
        description: "Oscuro y cuadriculado: esquinas rectas, trama de puntos halftone, sombra dura y tipografía monoespaciada.",
        palette: "material",
        colors: null,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.5, blur: 0, offsetX: 1, offsetY: 1, color: "#000000" },
        fonts: {
            kind: "mono",
            family: "Terminus",
            serif: "Terminus",
            jp: "Noto Sans CJK JP",
            mono: "Terminus",
            size: 11
        },
        bar: {
            shape: "pill", pillStyle: "squished", frame: false,
            frameThickness: 8, showBorder: false, showShadow: false,
            contain: false, squished: true, position: "top"
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "left" },
        surfaces: {
            bg: halftone([["surfaceBright", 0]], 1, 2.04, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1),
            popup: halftone([["background", 0], ["overSurfaceVariant", 1]], 1, 2.05, 2.01, 0, 1,
                "surfaceDim", "surfaceBright", "surfaceTint", 1),
            bar: halftone([["surfaceBright", 0]], 1, 2.04, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1),
            dock: halftone([["surfaceBright", 0]], 1, 2.04, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1),
            rail: halftone([["surface", 0]], 1, 2, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1),
            card: halftone([["surface", 0]], 1, 2, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1),
            chip: linear([["background", 0]], 1, 0, "surfaceVariant", 1),
            pane: linear([["background", 0]], 1, 0, "surfaceVariant", 1),
            common: halftone([["surface", 0]], 1, 2, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1),
            focus: halftone([["surfaceBright", 0]], 1, 2, 2, 0, 1,
                "surface", "surfaceBright", "surfaceTint", 1, "overBackground"),
            primary: linear([["primary", 0]], 1, 0, "overPrimaryContainer", 1,
                "overPrimary"),
            primaryFocus: linear([["overPrimaryContainer", 0]], 1, 0,
                "overBackground", 1, "overPrimary"),
            internalbg: halftone([["outlineVariant", 0]], 1, 1.967, 2, 0, 1,
                "surface", "background", "surfaceVariant", 1, "overBackground")
        }
    },
    {
        id: "frutiger-aero",
        name: "Frutiger Aero",
        kanji: "硝",
        description: "Cristal luminoso de los 2000: superficies claras con degradados azul y verde, bordes finos y dock flotante.",
        palette: "perla",
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.25, blur: 1, offsetX: 0, offsetY: 0, color: "#0B2A3D" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Iosevka Nerd Font Mono",
            size: 14
        },
        bar: {
            shape: "lip", pillStyle: "default", frame: false,
            frameThickness: 8, showBorder: false, showShadow: false,
            contain: false, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        surfaces: {
            bg: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0),
            popup: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 2),
            // srBarBg de Ambxst es transparente en este preset; la barra de
            // Kabuto pinta el cristal bg de los widgets de Ambxst.
            bar: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0),
            dock: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0),
            rail: radial([["surface", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["background", 1]], 0.7, 0.5, 0,
                "surfaceBright", 2),
            card: linear([["surface", 0], ["surfaceContainerLowest", 1]], 0.7, 0,
                "secondaryFixed", 2),
            chip: radial([["surface", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["background", 1]], 0.7, 0.5, 0,
                "surfaceBright", 2),
            pane: radial([["surface", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["background", 1]], 0.7, 0.5, 0,
                "surfaceBright", 2),
            common: linear([["surface", 0], ["surfaceContainerLowest", 1]], 0.7, 0,
                "secondaryFixed", 2),
            focus: radial([["surfaceBright", 0], ["surfaceBright", 0.501],
                ["surfaceContainerLowest", 0.5], ["surfaceContainerLowest", 1]],
                0.5, 0.5, 0, "surfaceContainerLowest", 2, "overBackground"),
            primary: radial([["primaryFixedDim", 0], ["surfaceContainerLowest", 0.5],
                ["primaryContainer", 0.501], ["primaryFixedDim", 1]], 0.8, 0.5,
                0.028425, "primaryFixed", 2, "overPrimary"),
            primaryFocus: radial([["overPrimaryContainer", 0], ["surfaceTint", 0.501],
                ["primaryFixed", 0.5], ["primaryContainer", 1]], 0.5, 0.5, 0,
                "primaryFixed", 2, "overPrimary"),
            internalbg: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 2, "overBackground")
        }
    },
    {
        id: "frutiger-aqua",
        name: "Frutiger Aqua",
        kanji: "水",
        description: "Azul cian vívido: degradados fijos, trama halftone en la barra inferior y dock integrado.",
        palette: null,
        colors: AQUA_COLORS,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0, blur: 1, offsetX: 0, offsetY: 0, color: "#0D4B7A" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Iosevka Nerd Font Mono",
            size: 14
        },
        bar: {
            shape: "lip", pillStyle: "default", frame: false,
            frameThickness: 8, showBorder: true, showShadow: false,
            contain: false, squished: false, position: "bottom"
        },
        dock: { variant: "integrated", margin: 4, spacing: 4, position: "bottom" },
        surfaces: {
            bg: linear([["#99D0FC", 0.003], ["#0D75BC", 0.249],
                ["#1686D1", 0.183], ["#99D0FC", 0.994], ["#1686D1", 0.79]],
                0.81, 0, "#4DA1DA", 2, "overWhiteContainer"),
            popup: linear([["#99D0FC", 0.145], ["#1686D1", 0.306],
                ["#1686D1", 0.37], ["#0D75BC", 0.484], ["#1686D1", 0.642],
                ["#128ADB", 0.776], ["#99D0FC", 0.986]], 0.9, 0,
                "#4DA1DA", 2, "white"),
            bar: radial([["#769CDB", 0], ["#1A548B", 1],
                ["#1A548B", 0.387], ["#769CDB", 0.124]], 0.81, 0.524078, 0,
                "surfaceBright", 0, "overBackground"),
            dock: linear([["#99D0FC", 0.003], ["#0D75BC", 0.249],
                ["#1686D1", 0.183], ["#99D0FC", 0.994], ["#1686D1", 0.79]],
                0.81, 0, "#4DA1DA", 2, "overWhiteContainer"),
            rail: radial([["#99D0FC", 0], ["#1686D1", 0.306],
                ["#1686D1", 0.37], ["#0D75BC", 0.484], ["#1686D1", 0.642],
                ["#128ADB", 0.776], ["#99D0FC", 1]], 0.88, 0.5, 0,
                "cyan", 2, "white"),
            card: linear([["#99D0FC", 0], ["#1686D1", 0.306],
                ["#1686D1", 0.37], ["#0D75BC", 0.484], ["#1686D1", 0.642],
                ["#128ADB", 0.776], ["#99D0FC", 1]], 0.9, 0,
                "cyan", 1, "overBackground"),
            chip: radial([["#1686D1", 0], ["#1686D1", 0.402],
                ["#0D75BC", 0.631], ["#1686D1", 0.827], ["#99D0FC", 1]],
                0.8, 0.5, 0, "#4DA1DA", 2, "white"),
            pane: radial([["#99D0FC", 0], ["#1686D1", 0.306],
                ["#1686D1", 0.37], ["#0D75BC", 0.484], ["#1686D1", 0.642],
                ["#128ADB", 0.776], ["#99D0FC", 1]], 0.88, 0.5, 0,
                "cyan", 2, "white"),
            common: linear([["#99D0FC", 0], ["#1686D1", 0.306],
                ["#1686D1", 0.37], ["#0D75BC", 0.484], ["#1686D1", 0.642],
                ["#128ADB", 0.776], ["#99D0FC", 1]], 0.9, 0,
                "cyan", 1, "overBackground"),
            focus: linear([["#324CC8", 0], ["#090A3B", 0.987],
                ["#182183", 0.517], ["#050C2D", 0.592]], 0.8, 0, "#273192",
                2, "white"),
            primary: radial([["#5A76C3", 0], ["#2A4083", 0.993],
                ["#44519F", 0.417], ["#222E89", 0.557], ["#1B2A55", 0.668]],
                0.8, 0.5, 0.028425, "primaryFixed", 2, "white"),
            primaryFocus: radial([["overPrimaryContainer", 0], ["surfaceTint", 0.501],
                ["primaryFixed", 0.5], ["primaryContainer", 1]], 0.5, 0.5, 0,
                "primaryFixed", 2, "overWhite"),
            internalbg: radial([["#1686D1", 0], ["#1686D1", 0.402],
                ["#0D75BC", 0.631], ["#1686D1", 0.827], ["#99D0FC", 1]], 0.8,
                0.5, 0, "#4DA1DA", 2, "white")
        }
    },
    {
        id: "gnome",
        name: "GNOME",
        kanji: "影",
        description: "Negro OLED puro y superficies sólidas con barra superior contenida y dock flotante.",
        palette: "oled",
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.5, blur: 1, offsetX: 0, offsetY: 0, color: "#000000" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Iosevka Nerd Font Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 0, showBorder: false, showShadow: false,
            contain: true, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        surfaces: {
            bg: solid("background", 1, "surfaceBright", 0),
            popup: solid("background", 1, "surfaceBright", 2),
            bar: solid("background", 1, "surfaceBright", 0),
            dock: solid("background", 1, "surfaceBright", 0),
            rail: solid("surface", 1, "surfaceBright", 0),
            card: solid("surface", 1, "surfaceBright", 0),
            chip: solid("surface", 1, "surfaceBright", 0),
            pane: solid("surface", 1, "surfaceBright", 0),
            common: solid("surface", 1, "surfaceBright", 0),
            focus: solid("surfaceBright", 1, "surfaceBright", 0, "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: solid("primary", 1, "fgPrimary", 0, "fgPrimary"),
            internalbg: solid("background", 1, "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "liquid-glass",
        name: "Liquid Glass",
        kanji: "鏡",
        description: "Cristal oscuro y translúcido: esquinas de 14 px, degradados suaves con opacidad baja, barra contenida y dock flotante.",
        palette: "oled",
        colors: null,
        roundness: 14,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.5, blur: 1, offsetX: 0, offsetY: 0, color: "#000000" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 14
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 8, showBorder: false, showShadow: false,
            contain: true, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        surfaces: {
            bg: radial([["background", 0.25], ["overBackground", 0.75]], 0.3,
                0.401378, 0.399026, "surfaceVariant", 0),
            popup: linear([["background", 0], ["overSurfaceVariant", 1]], 0.3,
                0, "surfaceVariant", 1),
            // srBarBg es transparente en Ambxst; la barra de Kabuto pinta el
            // cristal bg para que la píldora no quede invisible.
            bar: radial([["background", 0.25], ["overBackground", 0.75]], 0.3,
                0.401378, 0.399026, "surfaceVariant", 0),
            dock: radial([["background", 0.25], ["overBackground", 0.75]], 0.3,
                0.401378, 0.399026, "surfaceVariant", 0),
            rail: radial([["surface", 0], ["overSurfaceVariant", 1]], 0.3,
                0.5, 0.5, "surfaceBright", 0),
            card: radial([["surface", 0], ["overSurfaceVariant", 1]], 0.3,
                0.5, 0.5, "surfaceBright", 0),
            chip: radial([["background", 0], ["overSurfaceVariant", 1]], 0.2,
                0.5, 0.5, "surfaceBright", 0),
            pane: radial([["surface", 0], ["overSurfaceVariant", 1]], 0.3,
                0.5, 0.5, "surfaceBright", 0),
            common: radial([["surface", 0], ["overSurfaceVariant", 1]], 0.3,
                0.5, 0.5, "surfaceBright", 0),
            focus: radial([["surfaceBright", 0], ["overSurfaceVariant", 1]], 0.5,
                0.5, 0.5, "surfaceBright", 0, "overBackground"),
            primary: radial([["primary", 0.25], ["overBackground", 0.75]], 0.5,
                0.600512, 0.603201, "primary", 0, "fgPrimary"),
            primaryFocus: radial([["overPrimaryContainer", 0.25],
                ["overBackground", 0.75]], 0.7, 0.400727, 0.403163,
                "overBackground", 0, "fgPrimary"),
            internalbg: radial([["background", 0], ["overSurfaceVariant", 1]], 0.2,
                0.5, 0.5, "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "manga",
        name: "Manga",
        kanji: "漫",
        description: "Blanco y negro de alto contraste con acento rojo, trama halftone y barra con marco.",
        palette: "perla",
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.5, blur: 1, offsetX: 0, offsetY: 0, color: "#000000" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 8, showBorder: false, showShadow: false,
            contain: false, squished: false, position: "top"
        },
        dock: { variant: "default", margin: 4, spacing: 4, position: "bottom" },
        surfaces: {
            bg: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0),
            popup: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "surface", "background", "surfaceBright", 0),
            bar: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0),
            dock: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0),
            rail: halftone([["surface", 0]], 1, 0, 2.044, 0, 1,
                "background", "surfaceBright", "surfaceBright", 0),
            card: halftone([["surface", 0]], 1, 0, 2.044, 0, 1,
                "background", "surfaceBright", "surfaceBright", 0),
            chip: halftone([["surface", 0]], 1, 0, 2.005, 0, 1,
                "surfaceBright", "surface", "surfaceBright", 0),
            pane: halftone([["surface", 0]], 1, 0, 2.005, 0, 1,
                "surfaceBright", "surface", "surfaceBright", 0),
            common: halftone([["surface", 0]], 1, 0, 2.044, 0, 1,
                "background", "surfaceBright", "surfaceBright", 0),
            focus: halftone([["surfaceBright", 0]], 1, 0, 2.048, 0, 1,
                "surfaceVariant", "surfaceContainerLowest", "surfaceBright", 0,
                "overBackground"),
            primary: halftone([["primary", 0]], 1, 0, 2, 0, 1,
                "primaryFixed", "primary", "primary", 0, "overPrimary"),
            primaryFocus: halftone([["overBackground", 0]], 1, 0, 1.996, 0, 1,
                "primary", "primaryFixed", "overBackground", 0, "overPrimary"),
            internalbg: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "retro",
        name: "Retro",
        kanji: "昔",
        description: "Papel y terminal de alto contraste: esquinas rectas, trama halftone, bordes de 1 px, sombra dura, fuente mono pequeña y dock integrado.",
        palette: "perla",
        colors: null,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.5, blur: 0, offsetX: 1, offsetY: 1, color: "#1B1710" },
        fonts: {
            kind: "mono",
            family: "Terminus",
            serif: "Terminus",
            jp: "Noto Sans CJK JP",
            mono: "Terminus",
            size: 11
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 4, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "bottom"
        },
        dock: { variant: "integrated", margin: 4, spacing: 4, position: "left" },
        surfaces: {
            bg: halftone([["surfaceBright", 0]], 1, 2.04, 2, 0, 1,
                "surfaceBright", "surface", "outline", 1),
            popup: halftone([["background", 0], ["overSurfaceVariant", 1]], 1,
                2.05, 2.01, 0, 1, "surfaceBright", "surfaceDim",
                "surfaceTint", 1),
            bar: halftone([["surfaceBright", 0]], 1, 2, 2, 0, 1,
                "surfaceBright", "surfaceDim", "surfaceTint", 1),
            dock: halftone([["surfaceBright", 0]], 1, 2.04, 2, 0, 1,
                "surfaceBright", "surface", "outline", 1),
            rail: linear([["outlineVariant", 0]], 1, 0, "surfaceTint", 1,
                "overBackground"),
            card: halftone([["surface", 0]], 1, 2.003, 2, 0, 1,
                "background", "surface", "surfaceTint", 1),
            chip: linear([["outlineVariant", 0]], 1, 0, "overSurfaceVariant", 1,
                "overBackground"),
            pane: linear([["outlineVariant", 0]], 1, 0, "surfaceTint", 1,
                "overBackground"),
            common: halftone([["surface", 0]], 1, 2.003, 2, 0, 1,
                "background", "surface", "surfaceTint", 1),
            focus: halftone([["surfaceBright", 0]], 1, 2, 2, 0, 1,
                "surface", "surfaceBright", "surfaceTint", 1, "overBackground"),
            primary: linear([["primary", 0]], 1, 0, "overPrimaryContainer", 1,
                "overPrimary"),
            primaryFocus: linear([["overPrimaryContainer", 0]], 1, 0,
                "overBackground", 1, "overPrimary"),
            internalbg: linear([["outlineVariant", 0]], 1, 0,
                "overSurfaceVariant", 1, "overBackground")
        }
    },
    {
        id: "ryoku-lithic",
        name: "Ryoku Lithic",
        kanji: "石",
        description: "Papel cálido, tinta y un solo acento oro: esquinas cortadas a 45°, trama de puntos fina, sombra dura y barra superior contenida.",
        palette: null,
        colors: LITHIC_COLORS,
        roundness: 0,
        corners: "cut",
        chamfer: 8,
        shadows: { opacity: 0.45, blur: 0, offsetX: 2, offsetY: 2, color: "#1B1813" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 8, spacing: 4, position: "bottom" },
        surfaces: {
            bg: halftone([["surface", 0]], 1, 0.8, 1.3, 0, 1,
                "outlineVariant", "background", "outlineVariant", 0, "fgSurface"),
            popup: solid("surfaceContainerLowest", 1, "outline", 1),
            bar: solid("surfaceContainerLow", 1, "outline", 1),
            dock: solid("surfaceContainerLow", 1, "outline", 1),
            rail: halftone([["surfaceContainerLow", 0]], 1, 0.7, 1.1, 0, 1,
                "outlineVariant", "surfaceContainerLow", "outline", 1),
            card: halftone([["surfaceContainerLowest", 0]], 1, 0.7, 1.2, 0, 1,
                "outlineVariant", "surfaceContainerLowest", "outline", 1),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1),
            pane: linear([["surfaceContainerLowest", 0], ["surfaceContainerLow", 1]], 1, 0,
                "outline", 1),
            common: solid("surfaceContainerLow", 1, "outline", 1),
            focus: solid("surfaceContainerHigh", 1, "outlineVariant", 1, "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: solid("primary", 1, "outline", 1, "fgPrimary"),
            internalbg: halftone([["surfaceContainerLow", 0]], 1, 0.6, 1.0, 0, 1,
                "outlineVariant", "surfaceContainerLow", "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "ryoku-material",
        name: "Ryoku Material",
        kanji: "材",
        description: "Material 3 expresivo y tonal: radios amplios, degradados suaves de superficie, barra en píldora y paleta dinámica del acento activo.",
        palette: null,
        colors: null,
        roundness: 24,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.28, blur: 0.7, offsetX: 0, offsetY: 3, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 14
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 8, showBorder: false, showShadow: true,
            contain: true, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        surfaces: {
            bg: linear([["surface", 0], ["surfaceContainer", 1]], 1, 0,
                "outlineVariant", 0),
            popup: linear([["surfaceContainerLow", 0], ["surfaceContainer", 0.55],
                ["surfaceContainerHigh", 1]], 1, 0, "outlineVariant", 0),
            bar: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]], 1, 0,
                "outlineVariant", 0),
            dock: linear([["surfaceContainerLow", 0], ["surfaceContainerHigh", 1]], 1, 0,
                "outlineVariant", 0),
            rail: linear([["surfaceContainerLow", 0], ["surfaceContainer", 1]], 1, 0,
                "outlineVariant", 0),
            card: radial([["surfaceContainerHigh", 0], ["surfaceContainer", 1]], 1,
                0.5, 0, "outlineVariant", 0),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            pane: radial([["surfaceContainerLow", 0], ["surfaceContainerHigh", 1]], 1,
                0.5, 0, "outlineVariant", 0),
            common: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]], 1, 0,
                "outlineVariant", 0),
            focus: linear([["surfaceContainerHigh", 0], ["surfaceContainerHighest", 1]],
                1, 0, "outlineVariant", 0, "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: linear([["primary", 0], ["secondary", 1]], 1, 0,
                "primary", 0, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 1, "outlineVariant", 0, "fgSurface")
        }
    },
    {
        id: "ryoku-adwaita",
        name: "Ryoku Adwaita",
        kanji: "藍",
        description: "Libadwaita limpio y claro: fondo gris cálido, tarjetas blancas, borde fino de 1 px, azul sobrio y dock flotante.",
        palette: null,
        colors: ADWAITA_COLORS,
        roundness: 12,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.22, blur: 0.55, offsetX: 0, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        surfaces: {
            bg: solid("background", 1, "outlineVariant", 0),
            popup: solid("surfaceContainerLowest", 1, "outlineVariant", 1),
            bar: solid("surfaceContainerLowest", 1, "outlineVariant", 1),
            dock: solid("surfaceContainerLowest", 1, "outlineVariant", 1),
            rail: solid("surfaceContainer", 1, "outlineVariant", 1),
            card: solid("surfaceContainerLowest", 1, "outlineVariant", 1),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1),
            pane: solid("surfaceContainerLow", 1, "outlineVariant", 1),
            common: solid("surfaceContainerLowest", 1, "outlineVariant", 1),
            focus: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: solid("primary", 1, "outline", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 1, "outlineVariant", 1, "fgSurface")
        }
    },
    {
        id: "ryoku-fluent",
        name: "Ryoku Fluent",
        kanji: "流",
        description: "Fluent oscuro con capas Mica (#202020/#2B2B2B/#333333), acento azul cielo, bordes finos de 1 px, radios de 8 px y sombra suave.",
        palette: null,
        colors: FLUENT_COLORS,
        roundness: 8,
        corners: "round",
        chamfer: 0,
        shadows: { opacity: 0.38, blur: 0.75, offsetX: 0, offsetY: 4, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 8, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top"
        },
        dock: { variant: "floating", margin: 8, spacing: 4, position: "bottom" },
        surfaces: {
            bg: linear([["background", 0], ["surface", 0.45], ["surfaceContainer", 1]], 1, 0,
                "outlineVariant", 0),
            popup: radial([["surfaceContainer", 0], ["surfaceContainerHigh", 1]], 1,
                0.5, 0, "outlineVariant", 1),
            bar: linear([["surface", 0], ["surfaceContainer", 0.6],
                ["surfaceContainerHigh", 1]], 1, 0, "outlineVariant", 1),
            dock: radial([["surfaceContainerLow", 0], ["surfaceContainerHigh", 1]], 1,
                0.5, 0, "outlineVariant", 1),
            rail: linear([["surface", 0], ["surfaceContainer", 1]], 1, 0,
                "outlineVariant", 1),
            card: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]], 1, 0,
                "outlineVariant", 1),
            chip: solid("surfaceContainer", 1, "outlineVariant", 1),
            pane: radial([["surfaceContainerLow", 0], ["surfaceContainerHigh", 1]], 1,
                0.5, 0, "outlineVariant", 1),
            common: linear([["surface", 0], ["surfaceContainer", 0.55],
                ["surfaceContainerHigh", 1]], 1, 0, "outlineVariant", 1),
            focus: linear([["surfaceContainerHigh", 0], ["surfaceContainerHighest", 1]],
                1, 0, "outlineVariant", 1, "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: linear([["primary", 0], ["secondary", 1]], 1, 0,
                "primary", 1, "fgPrimary"),
            internalbg: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface")
        }
    }
];

// ── Utilidades puras ───────────────────────────────────────────────────────

function cloneValue(value) {
    if (value === null || typeof value !== "object")
        return value;
    if (Array.isArray(value)) {
        var list = [];
        for (var i = 0; i < value.length; ++i)
            list.push(cloneValue(value[i]));
        return list;
    }
    var out = {};
    var keys = Object.keys(value);
    for (var k = 0; k < keys.length; ++k)
        out[keys[k]] = cloneValue(value[keys[k]]);
    return out;
}

function byteHex(number) {
    var n = Math.round(Number(number));
    if (!isFinite(n))
        n = 0;
    n = Math.max(0, Math.min(255, n));
    var text = n.toString(16);
    return text.length < 2 ? "0" + text : text;
}

function hexFromChannels(r, g, b) {
    function channel(value) {
        var n = Number(value);
        if (!isFinite(n))
            return 0;
        return n <= 1 ? n * 255 : n;
    }
    return "#" + byteHex(channel(r)) + byteHex(channel(g)) + byteHex(channel(b));
}

// Normaliza a #rrggbb. Acepta hex de 3/4/6/8/9 cifras y colores QML con
// componentes {r, g, b}. Si no se reconoce, devuelve el valor de respaldo.
function normalizeColor(value, fallback) {
    if (value === null || value === undefined)
        return fallback || "#000000";

    if (typeof value === "string") {
        var text = value.trim();
        if (text.length === 0)
            return fallback || "#000000";
        var lower = text.toLowerCase();
        if (lower === "white")
            return "#ffffff";
        if (lower === "black")
            return "#000000";
        if (lower === "transparent")
            return "transparent";
        if (text.charAt(0) === "#") {
            var hex = lower.slice(1);
            if (!/^[0-9a-f]+$/.test(hex))
                return fallback || "#000000";
            if (hex.length === 3) {
                return "#" + hex.charAt(0) + hex.charAt(0)
                    + hex.charAt(1) + hex.charAt(1)
                    + hex.charAt(2) + hex.charAt(2);
            }
            if (hex.length === 4) {
                return "#" + hex.charAt(0) + hex.charAt(0)
                    + hex.charAt(1) + hex.charAt(1)
                    + hex.charAt(2) + hex.charAt(2);
            }
            if (hex.length === 6)
                return "#" + hex;
            if (hex.length === 8)
                return "#" + hex.slice(0, 6);
            if (hex.length === 9) {
                // QML puede exportar color como #AARRGGBB.
                return "#" + hex.slice(3);
            }
        }
        return fallback || "#000000";
    }

    if (typeof value === "object") {
        if (value.r !== undefined && value.g !== undefined && value.b !== undefined)
            return hexFromChannels(value.r, value.g, value.b);
    }
    return fallback || "#000000";
}

function isHexColor(value) {
    return typeof value === "string"
        && /^#([0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8,9})$/.test(value.trim());
}

function clamp01(value) {
    var n = Number(value);
    if (!isFinite(n))
        return 0;
    if (n < 0)
        return 0;
    if (n > 1)
        return 1;
    return n;
}

function isValidId(id) {
    if (typeof id !== "string")
        return false;
    var key = id.trim().toLowerCase();
    return PROFILE_IDS.indexOf(key) >= 0;
}

function normalizeId(id) {
    if (typeof id !== "string")
        return DEFAULT_PROFILE;
    var key = id.trim().toLowerCase();
    return PROFILE_IDS.indexOf(key) >= 0 ? key : DEFAULT_PROFILE;
}

function rawProfile(id) {
    var key = normalizeId(id);
    for (var i = 0; i < PROFILES.length; ++i) {
        if (PROFILES[i].id === key)
            return PROFILES[i];
    }
    return PROFILES[0];
}

function profileSource(profileOrId) {
    if (typeof profileOrId === "string")
        return rawProfile(profileOrId);
    if (profileOrId && typeof profileOrId === "object" && profileOrId.id)
        return profileOrId;
    return PROFILES[0];
}

function findProfile(id) {
    if (!isValidId(id))
        return null;
    return cloneValue(rawProfile(id));
}

function profile(id) {
    return cloneValue(rawProfile(id));
}

function defaultProfile() {
    return cloneValue(PROFILES[0]);
}

function profiles() {
    var out = [];
    for (var i = 0; i < PROFILES.length; ++i)
        out.push(cloneValue(PROFILES[i]));
    return out;
}

function ids() {
    return PROFILE_IDS.slice();
}

function paletteStyle(profileOrId) {
    var p = profileSource(profileOrId);
    return p.palette ? String(p.palette) : null;
}

function roundnessOf(profileOrId) {
    var p = profileSource(profileOrId);
    var value = Number(p.roundness);
    if (!isFinite(value) || value < 0)
        return 0;
    return Math.round(value);
}

function radiusOf(profileOrId) {
    return roundnessOf(profileOrId);
}

function radiusTopOf(profileOrId) {
    var r = roundnessOf(profileOrId);
    return r === 0 ? 0 : r + 2;
}

// Geometría de esquina: "round" usa el radio del perfil; "cut" dibuja un
// chaflán a 45° (CutRect) de `chamfer` píxeles. Los perfiles anteriores
// conservan "round" con chaflán 0.
function cornersOf(profileOrId) {
    var p = profileSource(profileOrId);
    return p && p.corners === "cut" ? "cut" : "round";
}

function chamferOf(profileOrId) {
    var p = profileSource(profileOrId);
    if (cornersOf(p) !== "cut")
        return 0;
    var value = Number(p.chamfer);
    if (!isFinite(value) || value <= 0)
        return 8;
    return Math.min(64, Math.round(value));
}

// Resuelve un nombre de rol (o un hex) contra la paleta y los overrides del
// perfil. Los overrides del perfil tienen prioridad.
function resolveColor(ref, palette, profileOrId) {
    return resolveColorSeen(ref, palette || {}, profileOrId, []);
}

function resolveColorSeen(ref, palette, profileOrId, seen) {
    if (ref && typeof ref === "object") {
        if (ref.id && typeof ref.id === "string")
            return resolveColorSeen("surface", palette, ref, seen);
        return normalizeColor(ref);
    }
    if (typeof ref === "string" && isHexColor(ref))
        return normalizeColor(ref);

    var key = String(ref === null || ref === undefined ? "" : ref);
    if (key.length === 0)
        return normalizeColor(palette.surface || palette.background, "#141218");

    if (seen.indexOf(key) >= 0)
        return normalizeColor(palette.surface || palette.background, "#141218");

    var overrides = null;
    if (profileOrId && typeof profileOrId === "object" && profileOrId.colors)
        overrides = profileOrId.colors;
    else if (typeof profileOrId === "string" && isValidId(profileOrId)) {
        var p = rawProfile(profileOrId);
        overrides = p.colors;
    }

    if (overrides && overrides[key] !== undefined)
        return normalizeColor(overrides[key], "#000000");
    if (palette && palette[key] !== undefined)
        return normalizeColor(palette[key], "#000000");

    var alias = ROLE_ALIASES[key];
    if (alias && alias !== key) {
        if (isHexColor(alias))
            return normalizeColor(alias);
        seen.push(key);
        return resolveColorSeen(alias, palette, profileOrId, seen);
    }

    if (palette && palette.surface !== undefined)
        return normalizeColor(palette.surface, "#141218");
    return "#141218";
}

// Mezcla dos colores hex (o nombres) en sRGB. `amount` 0 = first, 1 = second.
function mixHexColors(first, second, amount) {
    var a = normalizeColor(first, "#000000");
    var b = normalizeColor(second, "#000000");
    var t = clamp01(amount);
    function channel(hex, index) {
        return parseInt(hex.slice(1 + index * 2, 3 + index * 2), 16) || 0;
    }
    var r = Math.round(channel(a, 0) * (1 - t) + channel(b, 0) * t);
    var g = Math.round(channel(a, 1) * (1 - t) + channel(b, 1) * t);
    var bl = Math.round(channel(a, 2) * (1 - t) + channel(b, 2) * t);
    return "#" + byteHex(r) + byteHex(g) + byteHex(bl);
}

// Completa la paleta con los roles que usan los presets de Ambxst. Ambxst
// no pinta los roles M3 en crudo: en Colors.qml deriva surface/surfaceBright
// mezclando background con onBackground (10 % / 20 %), y expone además
// over*, surfaceVariant, surfaceTint, *Container y *Fixed. Sin esta capa,
// los halftones de Dotsquared/Manga quedaban del mismo color que el fondo y
// los cristales de Liquid Glass perdían el contraste del cristal.
function resolvePalette(profileOrId, palette) {
    var p = profileSource(profileOrId);
    var base = palette && typeof palette === "object" ? palette : {};
    var overrides = p.colors && typeof p.colors === "object" ? p.colors : {};
    var merged = {};
    var baseKeys = Object.keys(base);
    for (var i = 0; i < baseKeys.length; ++i)
        merged[baseKeys[i]] = base[baseKeys[i]];
    var overrideKeys = Object.keys(overrides);
    for (var j = 0; j < overrideKeys.length; ++j)
        merged[overrideKeys[j]] = overrides[overrideKeys[j]];
    var fixed = overrideKeys.length > 0;

    var out = {};
    var keys = Object.keys(merged);
    for (var k = 0; k < keys.length; ++k)
        out[keys[k]] = resolveColorSeen(keys[k], merged, null, []);

    // Tokens M3 base (aunque la paleta de entrada no los traiga todos).
    for (var t = 0; t < M3_TOKENS.length; ++t) {
        if (out[M3_TOKENS[t]] === undefined)
            out[M3_TOKENS[t]] = resolveColorSeen(M3_TOKENS[t], merged, null, []);
    }

    var background = merged.background !== undefined
        ? normalizeColor(merged.background, out.surface)
        : normalizeColor(out.surface, "#141218");
    var overBackground = merged.overBackground !== undefined
        ? normalizeColor(merged.overBackground, out.fgSurface)
        : normalizeColor(out.fgSurface, "#e6e0e9");

    if (!fixed) {
        // Igual que Ambxst Colors.qml: el fondo de los containers es la base
        // y surface/surfaceBright son ese fondo teñido con la tinta.
        out.background = background;
        out.overBackground = overBackground;
        out.surface = mixHexColors(background, overBackground, 0.10);
        out.surfaceBright = mixHexColors(background, overBackground, 0.20);
        out.surfaceDim = background;
        out.surfaceVariant = mixHexColors(
            out.surfaceContainerHighest || out.surface,
            out.outline || out.outlineVariant || "#49454f", 0.45);
        out.surfaceTint = out.primary;
    } else {
        if (merged.background === undefined)
            out.background = background;
        if (merged.surface === undefined)
            out.surface = mixHexColors(background, overBackground, 0.10);
        if (merged.surfaceBright === undefined)
            out.surfaceBright = mixHexColors(background, overBackground, 0.20);
        if (merged.surfaceDim === undefined)
            out.surfaceDim = background;
        if (merged.surfaceVariant === undefined)
            out.surfaceVariant = mixHexColors(
                out.surfaceContainerHighest || out.surface,
                out.outline || out.outlineVariant || "#49454f", 0.45);
        if (merged.surfaceTint === undefined)
            out.surfaceTint = out.primary;
        if (merged.overBackground === undefined)
            out.overBackground = overBackground;
        if (merged.overSurface === undefined)
            out.overSurface = normalizeColor(out.fgSurface, overBackground);
        if (merged.overSurfaceVariant === undefined)
            out.overSurfaceVariant = normalizeColor(out.fgSurfaceVariant, overBackground);
    }

    function has(role) {
        return merged[role] !== undefined && merged[role] !== null;
    }
    function fill(role, value) {
        if (!has(role))
            out[role] = normalizeColor(value, "#000000");
    }

    var surfaceLowest = out.surfaceContainerLowest || out.surface;
    var primary = out.primary || "#d0bcff";
    var secondary = out.secondary || primary;
    var tertiary = out.tertiary || primary;
    var error = out.error || "#f2b8b5";

    fill("overPrimary", out.fgPrimary || out.overBackground);
    fill("overPrimaryContainer", out.fgSurface || out.overBackground);
    fill("overSecondary", out.fgPrimary || out.overBackground);
    fill("overSecondaryContainer", out.fgSurface || out.overBackground);
    fill("overTertiary", out.fgPrimary || out.overBackground);
    fill("overTertiaryContainer", out.fgSurface || out.overBackground);
    fill("overError", out.fgPrimary || out.overBackground);
    fill("overErrorContainer", out.fgErrorContainer || out.fgSurface || out.overBackground);

    fill("primaryContainer", mixHexColors(background, primary, 0.35));
    fill("secondaryContainer", mixHexColors(background, secondary, 0.30));
    fill("tertiaryContainer", mixHexColors(background, tertiary, 0.30));
    fill("primaryFixed", mixHexColors("#ffffff", primary, 0.30));
    fill("primaryFixedDim", mixHexColors("#ffffff", primary, 0.50));
    fill("secondaryFixed", mixHexColors("#ffffff", secondary, 0.35));
    fill("secondaryFixedDim", mixHexColors("#ffffff", secondary, 0.55));
    fill("tertiaryFixed", mixHexColors("#ffffff", tertiary, 0.35));
    fill("tertiaryFixedDim", mixHexColors("#ffffff", tertiary, 0.55));
    fill("blueContainer", mixHexColors(surfaceLowest, secondary, 0.32));
    fill("greenContainer", mixHexColors(surfaceLowest, secondary, 0.22));
    fill("cyan", mixHexColors(tertiary, out.fgSurface || "#ffffff", 0.15));
    fill("white", "#ffffff");
    fill("overWhite", out.fgPrimary || "#ffffff");
    fill("overWhiteContainer", out.fgPrimary || out.fgSurface || "#ffffff");

    // Asegura que el resto de roles extra tengan un valor hex normalizado.
    for (var r = 0; r < EXTRA_ROLES.length; ++r) {
        var role = EXTRA_ROLES[r];
        if (out[role] === undefined)
            out[role] = resolveColorSeen(role, merged, null, []);
    }
    return out;
}

function resolveStops(rawStops, resolvedPalette) {
    var stops = [];
    if (Array.isArray(rawStops)) {
        for (var i = 0; i < rawStops.length; ++i) {
            var entry = rawStops[i];
            if (Array.isArray(entry)) {
                stops.push({
                    color: resolveColor(entry[0], resolvedPalette, null),
                    position: clamp01(entry[1])
                });
            } else if (entry && typeof entry === "object") {
                stops.push({
                    color: resolveColor(entry.color, resolvedPalette, null),
                    position: clamp01(entry.position)
                });
            }
        }
    }
    if (stops.length === 0)
        stops.push({ color: resolveColor("surface", resolvedPalette, null), position: 0 });
    stops.sort(function(a, b) { return a.position - b.position; });
    return stops;
}

function resolveSurfaceWithPalette(p, variant, resolvedPalette) {
    var key = String(variant || "card");
    var raw = p.surfaces && p.surfaces[key]
        ? p.surfaces[key]
        : (p.surfaces && p.surfaces.common
            ? p.surfaces.common
            : solid("surface", 1, "outline", 0));

    var stops = resolveStops(raw.stops, resolvedPalette);
    var kind = SURFACE_KINDS.indexOf(raw.kind) >= 0 ? raw.kind : "solid";
    var opacity = raw.opacity === undefined ? 1 : clamp01(raw.opacity);
    var ht = null;
    if (raw.halftone) {
        ht = {
            dotMin: Number(raw.halftone.dotMin) || 0,
            dotMax: Number(raw.halftone.dotMax) || 0,
            start: Number(raw.halftone.start) || 0,
            end: raw.halftone.end === undefined ? 1 : Number(raw.halftone.end),
            dotColor: resolveColor(raw.halftone.dotColor || "primary", resolvedPalette, null),
            backgroundColor: resolveColor(raw.halftone.backgroundColor || "surface",
                resolvedPalette, null)
        };
    }
    var border = raw.border && typeof raw.border === "object"
        ? raw.border
        : { color: "outline", width: 0 };
    var borderWidth = Number(border.width);
    if (!isFinite(borderWidth) || borderWidth < 0)
        borderWidth = 0;

    return {
        variant: key,
        kind: kind,
        opacity: opacity,
        angle: isFinite(Number(raw.angle)) ? Number(raw.angle) : 0,
        centerX: raw.centerX === undefined ? 0.5 : Number(raw.centerX),
        centerY: raw.centerY === undefined ? 0.5 : Number(raw.centerY),
        stops: stops,
        halftone: ht,
        border: {
            color: resolveColor(border.color || "outline", resolvedPalette, null),
            width: borderWidth
        },
        itemColor: resolveColor(raw.itemColor || "fgSurface", resolvedPalette, null),
        color: stops[0].color
    };
}

function resolveSurface(profileOrId, variant, palette) {
    var p = profileSource(profileOrId);
    var resolved = resolvePalette(p, palette);
    return resolveSurfaceWithPalette(p, variant, resolved);
}

function resolveSurfaces(profileOrId, palette) {
    var p = profileSource(profileOrId);
    var resolved = resolvePalette(p, palette);
    var out = {};
    for (var i = 0; i < SURFACE_VARIANTS.length; ++i) {
        var variant = SURFACE_VARIANTS[i];
        out[variant] = resolveSurfaceWithPalette(p, variant, resolved);
    }
    return out;
}

// Aplica la forma del shell (barra, dock y esquinas) de forma independiente
// al perfil visual y a la paleta. Cada eje admite "auto" para respetar la
// forma propia del perfil; los demás valores la sobrescriben sin tocar el
// resto de la receta (superficies, sombras, tipografía).
function applyShape(profileOrId, shape) {
    var p = cloneValue(profileSource(profileOrId));
    var s = shape && typeof shape === "object" ? shape : {};

    var bar = String(s.bar || "auto");
    if (["lip", "contained", "pill"].indexOf(bar) >= 0)
        p.bar.shape = bar;

    var dock = String(s.dock || "auto");
    if (["default", "floating", "integrated"].indexOf(dock) >= 0)
        p.dock.variant = dock;

    var corners = String(s.corners || "auto");
    if (corners === "square") {
        p.corners = "round";
        p.roundness = 0;
        p.chamfer = 0;
    } else if (corners === "cut") {
        p.corners = "cut";
        p.roundness = 0;
        p.chamfer = p.chamfer > 0 ? p.chamfer : 8;
    } else if (corners === "round") {
        if (p.corners === "cut") {
            p.corners = "round";
            p.chamfer = 0;
        }
        if (!(p.roundness > 0))
            p.roundness = 16;
    }
    return p;
}

function copyProfile(profileValue) {
    return cloneValue(profileValue);
}

var StyleProfiles = {
    DEFAULT_PROFILE: DEFAULT_PROFILE,
    PROFILE_IDS: PROFILE_IDS,
    SURFACE_VARIANTS: SURFACE_VARIANTS,
    SURFACE_KINDS: SURFACE_KINDS,
    PALETTE_STYLES: PALETTE_STYLES,
    M3_TOKENS: M3_TOKENS,
    PROFILES: PROFILES,
    isValidId: isValidId,
    normalizeId: normalizeId,
    findProfile: findProfile,
    profile: profile,
    defaultProfile: defaultProfile,
    profiles: profiles,
    ids: ids,
    paletteStyle: paletteStyle,
    roundness: roundnessOf,
    radiusOf: radiusOf,
    radiusTopOf: radiusTopOf,
    cornersOf: cornersOf,
    chamferOf: chamferOf,
    normalizeColor: normalizeColor,
    isHexColor: isHexColor,
    resolveColor: resolveColor,
    resolvePalette: resolvePalette,
    resolveSurface: resolveSurface,
    resolveSurfaces: resolveSurfaces,
    applyShape: applyShape,
    copyProfile: copyProfile
};

if (typeof module !== "undefined" && module && module.exports)
    module.exports = StyleProfiles;
