.pragma library
// Perfiles visuales de Kabuto Shell (44 perfiles).
//
// Cada perfil reúne forma, sombra, tipografía, disposición de barra/dock y
// tratamiento de superficies (sólido, degradado o trama halftone). Los siete
// estilos inspirados en Ambxst están reimplementados con datos propios y
// tokens del tema; "kabuto" conserva el aspecto clásico de la shell y absorbe
// los antiguos Ambxst Default/Caelestiax, que no aportaban una forma distinta.
// Lithic, Material, Adwaita y Fluent completan el catálogo base con lecturas
// propias (papel/tinta/oro con chaflanes, tonos Material, libadwaita limpio y
// Mica oscuro). Neón, Aurora, Nord, Tokyo Night, Gruvbox y Brutalista amplían
// el catálogo con seis lenguajes originales de paleta fija y recetas propias.
// La pareja ReCore (terminal oscuro) y ReCore Paper (papel cálido) añade dos
// lenguajes de paleta fija basados en los tokens reales de ReCord/ReCore:
// señal naranja, paneles rectos, dither fino, tipografía Pixel Operator y
// barra/dock en banda bezel. Nothing (inspirado en Nothing Phone/OS), Waybar,
// Tablero (shells de widgets tipo Eww/AGS) y Breeze (KDE Plasma) completan el
// catálogo con cuatro lecturas de paleta fija inspiradas en otras shells.
// Cómic y Neón sobre cristal adaptan las apariencias nuevas de Caparazon
// Shell. Marea Ukiyo, Musgo Umbrío, Yume Pastel, Tetsu-Oni, Duelo Arcade, HUD
// Orbital, Nácar lunar y Cauce de luz aportan ocho lenguajes originales de
// anime, videojuegos, arte y fenómenos inventados. Pixel 8 Bits, Pixel Mamba,
// Tinta Acuarela, Acuarela Mamba y Terminal CRT adaptan las cinco apariencias
// nuevas de Caparazon Shell con las recetas de superficies de Kabuto.
//
// Cada perfil tiene una identidad visual propia: paleta característica cuando
// su lenguaje lo exige (Aero, Aqua, Manga, Retro, GNOME, Lithic, Adwaita,
// Fluent, Neón, Aurora, Nord, Tokyo Night, Gruvbox, Brutalista, ReCore,
// ReCore Paper, Nothing, Waybar, Tablero y Breeze) o paleta dinámica del
// sistema (Kabuto, Dotsquared, Material y Liquid Glass), además de forma,
// tipografía y superficies distintas.
//
// Los siete perfiles Ambxst trasladan las recetas reales de los presets
// (theme.json/bar.json/dock.json): tipos de gradiente, paradas, centros,
// ángulos, halftone, opacidad, borde y roles se conservan; `bar.frame`,
// `bar.frameThickness`, `bar.contain`, `bar.pillStyle` y `dock.variant`
// traducen frameEnabled/frameThickness/containBar/pillStyle/theme de Ambxst.
// Los cuatro perfiles Ryoku separan lenguaje (geometría por parte en `corner`
// y `steps`, tipografía y sombra) de paleta (fija propia o dinámica).
//
// Metadatos opcionales (QML los ignora si no los consume):
//   screenCorners: boolean — enableCorners de Ambxst / esquinas de pantalla.
//   bar.transparent: boolean — srBarBg.opacity < 0.01 (barra de módulos).
//   corner: {parte: valor} — tabla de cortes (Lithic, valor en px) o radios
//     (Material/Adwaita/Fluent, 999 = píldora) por parte, al estilo Ryoku.
//   steps: [[corteMax, radio], ...] — conversión de corte libre a radio en
//     los lenguajes redondos de Ryoku (la última entrada es el resto).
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
    "lithic",
    "material",
    "adwaita",
    "fluent",
    "neon",
    "aurora",
    "nord",
    "tokyo-night",
    "gruvbox",
    "brutalist",
    "recore",
    "recore-paper",
    "nothing",
    "waybar",
    "dashboard",
    "breeze",
    "comic",
    "neon-glass",
    "marea-ukiyo",
    "musgo-umbrio",
    "yume-pastel",
    "tetsu-oni",
    "duelo-arcade",
    "hud-orbital",
    "nacar-lunar",
    "cauce-de-luz",
    "pixel",
    "pixel-mamba",
    "acuarela",
    "acuarela-mamba",
    "crt",
    "texture",
    "vidrio-mamba",
    "tinta-mamba",
    "cristal-anime",
    "mamba-anime"
];

// Ids antiguos que siguen aceptándose al leer style.json o la CLI. Los
// perfiles ya no llevan el prefijo retirado en su id ni en su nombre visible.
var LEGACY_PROFILE_IDS = {
    "ryoku-lithic": "lithic",
    "ryoku-material": "material",
    "ryoku-adwaita": "adwaita",
    "ryoku-fluent": "fluent"
};

// Registro runtime de rices (perfiles personalizados) cargados por ThemeStyle
// desde ~/.config/kabuto/rices.json. Sin rices cargados el catálogo sigue
// siendo exactamente el de los 44 perfiles base. Los ids custom son
// "rice-<...>"; nunca pueden colisionar con los builtin.
var CUSTOM_PROFILES = [];
var CUSTOM_ID_PATTERN = /^rice-[a-z0-9][a-z0-9-]*$/;
var CUSTOM_PROFILE_LIMIT = 128;

// Overrides persistidos de los perfiles integrados (clave = id builtin). A
// diferencia de los rices, conservan el mismo id y builtin:true; el catálogo
// PROFILES queda intacto y factoryProfile() siempre devuelve el original.
// Sin overrides cargados, el comportamiento es exactamente el de fábrica.
var BUILTIN_OVERRIDES = {};

// Mapas índice del registro: evitan recorrer PROFILE_IDS/PROFILES/rices en
// cada llamada. Se mantienen en sincronía con setBuiltinOverrides() y
// setCustomProfiles().
var BUILTIN_ID_LOOKUP = {};
(function buildBuiltinIdLookup() {
    for (var i = 0; i < PROFILE_IDS.length; ++i)
        BUILTIN_ID_LOOKUP[PROFILE_IDS[i]] = PROFILE_IDS[i];
    var legacy = Object.keys(LEGACY_PROFILE_IDS);
    for (var j = 0; j < legacy.length; ++j)
        BUILTIN_ID_LOOKUP[legacy[j]] = LEGACY_PROFILE_IDS[legacy[j]];
})();
var BUILTIN_RAW_BY_ID = {};
var CUSTOM_BY_ID = {};

// Cachés de resolución (paleta y superficies). El registro sólo muta por
// setCustomProfiles()/setBuiltinOverrides()/resetBuiltinOverride(), que
// invalidan todo y suben REGISTRY_REVISION. Las entradas guardan objetos
// internos inmutables y las funciones públicas devuelven copias para que un
// consumidor no pueda corromper la caché compartida entre QML.
var REGISTRY_REVISION = 0;
var PALETTE_CACHE = {};
var SURFACES_CACHE = {};
var SURFACE_CACHE = {};
var PALETTE_CACHE_LIMIT = 256;
var SURFACES_CACHE_LIMIT = 128;
var SURFACE_CACHE_LIMIT = 256;
var CACHE_STATS = {
    paletteHits: 0,
    paletteMisses: 0,
    surfacesHits: 0,
    surfacesMisses: 0,
    surfaceHits: 0,
    surfaceMisses: 0
};

// Acentos ReCore sugeridos por Kabuto inspirados en los tokens de ReCord
// (señal naranja, ámbar loud, verde live/fósforo, hielo y papel). No son
// paletas oficiales de ReCord: son presets para withAccent().
var RECORE_ACCENTS = [
    { id: "signal", name: "Señal", color: "#e94221" },
    { id: "amber", name: "Ámbar", color: "#dda052" },
    { id: "phosphor", name: "Fósforo", color: "#79b59a" },
    { id: "ice", name: "Hielo", color: "#7fb7d9" },
    { id: "paper", name: "Papel", color: "#d4b496" }
];

var SURFACE_VARIANTS = [
    "bg", "popup", "bar", "dock", "rail", "card", "chip", "pane", "common",
    // Superficies de controles y botones (equivalentes a srFocus, srPrimary,
    // srPrimaryFocus y srInternalBg de Ambxst, y sus equivalentes M3):
    // dejan que el tema/preset pinte también los botones, no sólo los paneles.
    "focus", "primary", "primaryFocus", "internalbg"
];

var SURFACE_KINDS = ["solid", "linear", "radial", "halftone"];

var PALETTE_STYLES = ["material", "oled", "perla", "ghost", "mamba-negra"];

// Fuente de la paleta de cada perfil visual:
//   profile   — usa sus propios colores (de fábrica o del editor).
//   active    — ignora sus colores y deriva de la paleta activa del tema.
//   wallpaper — deriva de la paleta M3 extraída del fondo (con caída a la
//               paleta activa si todavía no existe).
var PALETTE_MODES = ["profile", "active", "wallpaper"];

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
    "red", "lightRed", "green", "lightGreen", "blue", "lightBlue",
    "yellow", "lightYellow", "lightCyan", "magenta", "lightMagenta",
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
    scrim: "#000000",
    // Roles privados de los perfiles con paleta fija. En modo "profile"
    // mandan sus colores propios (se resuelven antes que el alias); al usar
    // la paleta activa o la del fondo, cada rol se traduce a un rol M3
    // equivalente para que selectores y superficies no caigan a negro.
    // Frutiger Aqua.
    aquaFocusTop: "surfaceContainerHigh",
    aquaFocusMid: "surfaceContainerHighest",
    aquaFocusDeep: "surfaceContainerHigh",
    aquaFocusEnd: "surfaceContainer",
    aquaFocusBorder: "outlineVariant",
    aquaPrimaryTop: "primary",
    aquaPrimaryMid: "primary",
    aquaPrimaryCore: "primary",
    aquaPrimaryDeep: "primaryContainer",
    aquaPrimaryEnd: "primaryContainer",
    // Lithic.
    goldInk: "primary",
    onGold: "fgPrimary",
    // Neón.
    neonVioletDeep: "surfaceContainer",
    neonPanel: "surfaceContainer",
    neonPanelHigh: "surfaceContainerHigh",
    neonDeep: "surfaceContainerLow",
    neonIndigo: "surfaceContainerLow",
    neonInk: "fgPrimary",
    neonCyan: "primary",
    neonMagenta: "tertiary",
    neonViolet: "secondary",
    neonBorderCyan: "primary",
    neonBorderMagenta: "tertiary",
    neonBorderViolet: "secondary",
    neonFocusTop: "surfaceContainerHigh",
    neonFocusBottom: "surfaceContainerHighest",
    // Aurora.
    auroraNight: "surfaceContainerLowest",
    auroraDeep: "surfaceContainerLow",
    auroraMid: "surfaceContainer",
    auroraGlass: "surfaceContainerHigh",
    auroraTealDeep: "surfaceContainer",
    auroraVioletDeep: "surfaceContainerHigh",
    auroraGlowTeal: "primaryContainer",
    auroraGlowViolet: "secondaryContainer",
    auroraTeal: "primary",
    auroraTealBright: "primary",
    auroraCyan: "primary",
    auroraBlue: "secondary",
    auroraViolet: "tertiary",
    auroraGreen: "secondary",
    auroraGreenDeep: "secondaryContainer",
    auroraBorderTeal: "primary",
    auroraBorderViolet: "tertiary",
    auroraText: "fgSurface",
    auroraInk: "fgPrimary",
    auroraFocusTop: "surfaceContainerHigh",
    auroraFocusEnd: "surfaceContainerHighest",
    // Nord.
    nordFrost: "primary",
    nordAuroraGreen: "tertiary",
    // Tokyo Night.
    tokyoDeep: "surfaceContainerLow",
    tokyoIndigo: "surfaceContainer",
    tokyoCyan: "primary",
    tokyoBlue: "secondary",
    tokyoPurple: "tertiary",
    tokyoBlueDeep: "primaryContainer",
    tokyoPurpleDeep: "tertiaryContainer",
    tokyoCyanDeep: "secondaryContainer",
    tokyoInk: "fgPrimary",
    tokyoText: "fgSurface",
    tokyoGreen: "secondary",
    tokyoOrange: "tertiary",
    // Gruvbox.
    gruvboxBg: "surface",
    gruvboxDeep: "surfaceContainerLowest",
    gruvboxMedium: "surfaceContainer",
    gruvboxPanel: "surfaceContainerHigh",
    gruvboxLight: "surfaceContainerHighest",
    gruvboxFocus: "surfaceContainerHighest",
    gruvboxYellow: "primary",
    gruvboxOrange: "primaryContainer",
    gruvboxCream: "fgSurface",
    gruvboxInk: "fgPrimary",
    // Brutalista (pasteles y tinta traducidos a contenedores M3).
    brutalistCream: "surfaceContainerLowest",
    brutalistPaper: "surfaceContainerLow",
    brutalistWhite: "surfaceContainerHigh",
    brutalistInk: "fgSurface",
    brutalistShade: "fgSurface",
    brutalistYellow: "primaryContainer",
    brutalistCyan: "secondaryContainer",
    brutalistPink: "tertiaryContainer",
    brutalistLavender: "secondaryContainer",
    brutalistGreen: "greenContainer",
    brutalistOrange: "tertiaryContainer",
    // ReCore / ReCore Paper.
    panel: "surfaceContainer",
    rail: "surfaceContainerLow",
    sidebar: "surfaceContainerLow",
    void: "surfaceContainerLowest",
    raised: "surfaceContainerHigh",
    field: "surfaceContainerHigh",
    tooltip: "surfaceContainerHighest",
    line: "outlineVariant",
    lineHot: "outline",
    text: "fgSurface",
    active: "surfaceContainerHighest",
    accent: "primary",
    accent_hover: "primaryContainer",
    on_accent: "fgPrimary",
    // Nothing.
    nothingDot: "outlineVariant",
    nothingDotSoft: "outlineVariant",
    nothingGrid: "outlineVariant",
    nothingPanel: "surfaceContainer",
    nothingPanelHigh: "surfaceContainerHigh",
    nothingInk: "fgSurface",
    nothingText: "fgSurface",
    nothingMuted: "fgSurfaceVariant",
    nothingRed: "primary",
    nothingRedDeep: "primaryContainer",
    // Waybar.
    waybarBg: "surfaceContainerLowest",
    waybarPanel: "surfaceContainer",
    waybarPanelHigh: "surfaceContainerHigh",
    waybarPanelDeep: "surfaceContainerLow",
    waybarLime: "primary",
    waybarLimeDeep: "primaryContainer",
    waybarBlue: "primary",
    waybarBlueDeep: "primaryContainer",
    waybarAmber: "tertiary",
    waybarInk: "fgPrimary",
    waybarText: "fgSurface",
    waybarMuted: "fgSurfaceVariant",
    waybarBorder: "outlineVariant",
    // Tablero (dashboard).
    dashboardBg: "surfaceContainerLowest",
    dashboardDeep: "surfaceContainerLowest",
    dashboardPlum: "surfaceContainer",
    dashboardPlumHigh: "surfaceContainerHigh",
    dashboardCard: "surfaceContainer",
    dashboardCoral: "primary",
    dashboardCoralDeep: "primaryContainer",
    dashboardMint: "secondary",
    dashboardMintDeep: "secondaryContainer",
    dashboardLavender: "tertiary",
    dashboardLavenderDeep: "tertiaryContainer",
    dashboardInk: "fgPrimary",
    dashboardText: "fgSurface",
    dashboardMuted: "fgSurfaceVariant",
    // Breeze.
    breezeBg: "surfaceContainerLowest",
    breezePanel: "surfaceContainer",
    breezePanelHigh: "surfaceContainerHigh",
    breezePanelLow: "surfaceContainerLow",
    breezePanelDeep: "surfaceContainerLowest",
    breezeBlue: "primary",
    breezeBlueDeep: "primaryContainer",
    breezeGreen: "secondary",
    breezeOrange: "tertiary",
    breezeInk: "fgPrimary",
    breezeText: "fgSurface",
    breezeMuted: "fgSurfaceVariant",
    breezeBorder: "outlineVariant"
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
    // Tinta oscura de los controles/inversos: suficientemente profunda para
    // leerse incluso sobre las paradas oscuras (#0D75BC, #1A548B) de Aqua.
    fgPrimary: "#021B2F",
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
    shadow: "#0D4B7A",
    // Paradas propias del preset Frutiger Aqua que no coinciden con los
    // roles M3; viven aquí para que las superficies sólo citen roles.
    aquaFocusTop: "#324CC8",
    aquaFocusMid: "#182183",
    aquaFocusDeep: "#050C2D",
    aquaFocusEnd: "#090A3B",
    aquaFocusBorder: "#273192",
    aquaPrimaryTop: "#5A76C3",
    aquaPrimaryMid: "#44519F",
    aquaPrimaryCore: "#222E89",
    aquaPrimaryDeep: "#1B2A55",
    aquaPrimaryEnd: "#2A4083"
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
    shadow: "#000000",
    // El preset GNOME de Ambxst usa overPrimaryContainer como relleno de
    // srPrimaryFocus; en su tema oscuro lo dejamos azul profundo para que el
    // texto claro de overPrimary mantenga el contraste.
    overPrimaryContainer: "#1B4B7A"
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

// Lithic: papel cálido, tinta oscura y un oro reservado para el acento.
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

// Adwaita: gris suave de libadwaita (sidebar < ventana < tarjeta), vistas
// blancas, tinta oscura y un único azul sobrio. Valores de la guía de Ryoku:
// #EBEBED / #FAFAFB / #FFFFFF y acento #3584E4.
var ADWAITA_COLORS = {
    background: "#FAFAFB",
    surface: "#FAFAFB",
    surfaceDim: "#EBEBED",
    surfaceBright: "#FFFFFF",
    surfaceVariant: "#EBEBED",
    surfaceTint: "#3584E4",
    surfaceContainerLowest: "#FFFFFF",
    surfaceContainerLow: "#FFFFFF",
    surfaceContainer: "#F3F3F5",
    surfaceContainerHigh: "#EBEBED",
    surfaceContainerHighest: "#E1E1E4",
    fgSurface: "#1D1D20",
    fgSurfaceVariant: "#5E5E62",
    fgPrimary: "#FFFFFF",
    outline: "#8B8B90",
    outlineVariant: "#C8C8CC",
    primary: "#3584E4",
    primaryContainer: "#D6E6FA",
    secondary: "#2EC27E",
    secondaryContainer: "#D7F2E1",
    secondaryFixed: "#D6E6FA",
    tertiary: "#9141AC",
    tertiaryContainer: "#EBD7F2",
    error: "#E01B24",
    errorContainer: "#FDE7E9",
    fgErrorContainer: "#410E0B",
    blueContainer: "#D6E6FA",
    greenContainer: "#D7F2E1",
    cyan: "#2B8FA8",
    inverseSurface: "#2C2C2C",
    inverseOnSurface: "#FAFAFB",
    shadow: "#000000",
    onSurface: "#1D1D20",
    onSurfaceVariant: "#5E5E62",
    onPrimary: "#FFFFFF",
    onErrorContainer: "#410E0B",
    accent: "#3584E4"
};

// Fluent: Mica oscuro por capas (#202020/#2B2B2B/#333333) con azul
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

// Neón: cyberpunk oscuro violeta con acentos cian y magenta, tinta clara y
// paradas propias para degradados luminosos y sombra con acento.
var NEON_COLORS = {
    background: "#07030F",
    surface: "#0D0719",
    surfaceDim: "#05020B",
    surfaceBright: "#261345",
    surfaceVariant: "#1A0E30",
    surfaceTint: "#35F2FF",
    surfaceContainerLowest: "#080412",
    surfaceContainerLow: "#110823",
    surfaceContainer: "#160B2D",
    surfaceContainerHigh: "#1E103B",
    surfaceContainerHighest: "#29164F",
    fgSurface: "#F4EBFF",
    fgSurfaceVariant: "#BCA9DC",
    fgPrimary: "#061018",
    outline: "#7A5CB0",
    outlineVariant: "#3C2468",
    primary: "#35F2FF",
    primaryContainer: "#134A5C",
    secondary: "#FF3BD4",
    secondaryContainer: "#4E124A",
    secondaryFixed: "#FFC2F2",
    tertiary: "#B26BFF",
    tertiaryContainer: "#3D1E66",
    error: "#FF5C7A",
    errorContainer: "#4A1022",
    fgErrorContainer: "#FFD9E1",
    blueContainer: "#173A66",
    greenContainer: "#124A44",
    cyan: "#35F2FF",
    inverseSurface: "#F4EBFF",
    inverseOnSurface: "#0D0719",
    shadow: "#8A2BFF",
    onSurface: "#F4EBFF",
    onSurfaceVariant: "#BCA9DC",
    onPrimary: "#061018",
    onErrorContainer: "#FFD9E1",
    overBackground: "#F4EBFF",
    overSurface: "#F4EBFF",
    overSurfaceVariant: "#BCA9DC",
    overPrimary: "#061018",
    overPrimaryContainer: "#D9FBFF",
    overSecondary: "#170312",
    overSecondaryContainer: "#FFD9F8",
    overTertiary: "#12041F",
    overTertiaryContainer: "#F0DCFF",
    overError: "#2A0309",
    overErrorContainer: "#FFD9E1",
    overWhite: "#061018",
    overWhiteContainer: "#061018",
    white: "#FFFFFF",
    neonDeep: "#05020B",
    neonInk: "#07030F",
    neonPanel: "#120826",
    neonPanelHigh: "#1A0E36",
    neonVioletDeep: "#150A2E",
    neonIndigo: "#0E0620",
    neonCyan: "#35F2FF",
    neonMagenta: "#FF3BD4",
    neonViolet: "#B26BFF",
    neonVioletMid: "#7A3BE8",
    neonFocusTop: "#231249",
    neonFocusBottom: "#150A2E",
    neonMagentaDeep: "#4E124A",
    neonCyanDeep: "#0F3C4A",
    neonBorderCyan: "#35F2FF",
    neonBorderMagenta: "#FF3BD4",
    neonBorderViolet: "#B26BFF",
    neonText: "#F4EBFF"
};

// Aurora: noche azul-verdosa con auroras cian, violeta y verde; las recetas
// translúcidas se componen sobre el fondo nocturno.
var AURORA_COLORS = {
    background: "#050C14",
    surface: "#081420",
    surfaceDim: "#040910",
    surfaceBright: "#1A3848",
    surfaceVariant: "#0E2232",
    surfaceTint: "#5CF2D6",
    surfaceContainerLowest: "#061019",
    surfaceContainerLow: "#0A1A28",
    surfaceContainer: "#0D2132",
    surfaceContainerHigh: "#122B40",
    surfaceContainerHighest: "#18384F",
    fgSurface: "#E8FFFA",
    fgSurfaceVariant: "#A8D1D4",
    fgPrimary: "#03151C",
    outline: "#4E8390",
    outlineVariant: "#1E4A5C",
    primary: "#5CF2D6",
    primaryContainer: "#134B55",
    secondary: "#9C8CFF",
    secondaryContainer: "#2E2B63",
    secondaryFixed: "#D5CEFF",
    tertiary: "#7CF29B",
    tertiaryContainer: "#1B4E32",
    error: "#FF7A8A",
    errorContainer: "#4A1622",
    fgErrorContainer: "#FFDCE1",
    blueContainer: "#12334F",
    greenContainer: "#153F36",
    cyan: "#5CF2D6",
    inverseSurface: "#E8FFFA",
    inverseOnSurface: "#081420",
    shadow: "#02080F",
    onSurface: "#E8FFFA",
    onSurfaceVariant: "#A8D1D4",
    onPrimary: "#03151C",
    onErrorContainer: "#FFDCE1",
    overBackground: "#E8FFFA",
    overSurface: "#E8FFFA",
    overSurfaceVariant: "#A8D1D4",
    overPrimary: "#03151C",
    overPrimaryContainer: "#DCFFF8",
    overSecondary: "#0B0720",
    overSecondaryContainer: "#E6E1FF",
    overTertiary: "#041A0E",
    overTertiaryContainer: "#D6FFE2",
    overError: "#2A070D",
    overErrorContainer: "#FFDCE1",
    overWhite: "#03151C",
    overWhiteContainer: "#03151C",
    white: "#FFFFFF",
    auroraNight: "#040A12",
    auroraDeep: "#06121E",
    auroraMid: "#0A1C2B",
    auroraTealDeep: "#0B2E35",
    auroraTeal: "#2BBFA8",
    auroraTealBright: "#52F0D2",
    auroraCyan: "#37D7E8",
    auroraBlue: "#2A9CE8",
    auroraViolet: "#8B7CFF",
    auroraVioletDeep: "#241E52",
    auroraGreenDeep: "#123D2E",
    auroraGreen: "#63E68A",
    auroraInk: "#031014",
    auroraText: "#E8FFFA",
    auroraGlass: "#0C2233",
    auroraGlowTeal: "#1A6E72",
    auroraGlowViolet: "#3A2E78",
    auroraFocusTop: "#16445A",
    auroraFocusEnd: "#0B2235",
    auroraBorderTeal: "#5CF2D6",
    auroraBorderViolet: "#9C8CFF"
};

// Nord: paleta fría azul-grisácea fija (Polar Night, Snow Storm y Frost) con
// acentos aurora sobrios.
var NORD_COLORS = {
    background: "#2E3440",
    surface: "#343B48",
    surfaceDim: "#272C36",
    surfaceBright: "#4C566A",
    surfaceVariant: "#3B4252",
    surfaceTint: "#88C0D0",
    surfaceContainerLowest: "#2B303B",
    surfaceContainerLow: "#303743",
    surfaceContainer: "#3B4252",
    surfaceContainerHigh: "#434C5E",
    surfaceContainerHighest: "#4C566A",
    fgSurface: "#ECEFF4",
    fgSurfaceVariant: "#D8DEE9",
    fgPrimary: "#2E3440",
    outline: "#7B88A1",
    outlineVariant: "#4C566A",
    primary: "#88C0D0",
    primaryContainer: "#3B5662",
    secondary: "#81A1C1",
    secondaryContainer: "#34475A",
    secondaryFixed: "#B8D7E8",
    tertiary: "#B48EAD",
    tertiaryContainer: "#4A3A52",
    error: "#BF616A",
    errorContainer: "#5A2A31",
    fgErrorContainer: "#FFE3E5",
    blueContainer: "#34475A",
    greenContainer: "#3B4F3E",
    cyan: "#8FBCBB",
    inverseSurface: "#ECEFF4",
    inverseOnSurface: "#2E3440",
    shadow: "#1B1F27",
    onSurface: "#ECEFF4",
    onSurfaceVariant: "#D8DEE9",
    onPrimary: "#2E3440",
    onErrorContainer: "#FFE3E5",
    overBackground: "#ECEFF4",
    overSurface: "#ECEFF4",
    overSurfaceVariant: "#D8DEE9",
    overPrimary: "#2E3440",
    overPrimaryContainer: "#E8F4F6",
    overSecondary: "#1E2630",
    overSecondaryContainer: "#E8F0F8",
    overTertiary: "#1E121C",
    overTertiaryContainer: "#F4E8F2",
    overError: "#1F0A0D",
    overErrorContainer: "#FFE3E5",
    overWhite: "#2E3440",
    overWhiteContainer: "#2E3440",
    white: "#FFFFFF",
    nordPolar: "#2E3440",
    nordSnow: "#ECEFF4",
    nordFrost: "#88C0D0",
    nordFrostDeep: "#5E81AC",
    nordAuroraGreen: "#A3BE8C",
    nordAuroraRed: "#BF616A",
    nordAuroraYellow: "#EBCB8B",
    nordInk: "#1B1F27",
    nordPanel: "#343B48"
};

// Tokyo Night: azul índigo profundo con acentos azul, violeta y cian y
// degradados nocturnos.
var TOKYO_NIGHT_COLORS = {
    background: "#1A1B26",
    surface: "#1F2335",
    surfaceDim: "#16161E",
    surfaceBright: "#3B4261",
    surfaceVariant: "#24283B",
    surfaceTint: "#7AA2F7",
    surfaceContainerLowest: "#16161E",
    surfaceContainerLow: "#1B1E2E",
    surfaceContainer: "#24283B",
    surfaceContainerHigh: "#292E42",
    surfaceContainerHighest: "#343B58",
    fgSurface: "#C0CAF5",
    fgSurfaceVariant: "#9AA5CE",
    fgPrimary: "#16161E",
    outline: "#565F89",
    outlineVariant: "#3B4261",
    primary: "#7AA2F7",
    primaryContainer: "#2A3C68",
    secondary: "#BB9AF7",
    secondaryContainer: "#3A2E63",
    secondaryFixed: "#E0D4FF",
    tertiary: "#7DCFFF",
    tertiaryContainer: "#234A5C",
    error: "#F7768E",
    errorContainer: "#4A1F2A",
    fgErrorContainer: "#FFD9E0",
    blueContainer: "#283A5E",
    greenContainer: "#233D33",
    cyan: "#7DCFFF",
    inverseSurface: "#C0CAF5",
    inverseOnSurface: "#1A1B26",
    shadow: "#0D1020",
    onSurface: "#C0CAF5",
    onSurfaceVariant: "#9AA5CE",
    onPrimary: "#16161E",
    onErrorContainer: "#FFD9E0",
    overBackground: "#C0CAF5",
    overSurface: "#C0CAF5",
    overSurfaceVariant: "#9AA5CE",
    overPrimary: "#16161E",
    overPrimaryContainer: "#DCE6FF",
    overSecondary: "#140B26",
    overSecondaryContainer: "#EEE4FF",
    overTertiary: "#08191F",
    overTertiaryContainer: "#DDF6FF",
    overError: "#2A0A12",
    overErrorContainer: "#FFD9E0",
    overWhite: "#16161E",
    overWhiteContainer: "#16161E",
    white: "#FFFFFF",
    tokyoDeep: "#141520",
    tokyoIndigo: "#1E2038",
    tokyoBlue: "#7AA2F7",
    tokyoPurple: "#BB9AF7",
    tokyoCyan: "#7DCFFF",
    tokyoBlueDeep: "#26365F",
    tokyoPurpleDeep: "#352A5C",
    tokyoCyanDeep: "#1B3F52",
    tokyoInk: "#16161E",
    tokyoText: "#C0CAF5",
    tokyoGreen: "#9ECE6A",
    tokyoOrange: "#FF9E64"
};

// Gruvbox: paleta cálida oscura fija con marrón, crema, verde, amarillo y
// naranja.
var GRUVBOX_COLORS = {
    background: "#282828",
    surface: "#32302F",
    surfaceDim: "#1D2021",
    surfaceBright: "#504945",
    surfaceVariant: "#3C3836",
    surfaceTint: "#FABD2F",
    surfaceContainerLowest: "#1D2021",
    surfaceContainerLow: "#282828",
    surfaceContainer: "#3C3836",
    surfaceContainerHigh: "#504945",
    surfaceContainerHighest: "#665C54",
    fgSurface: "#FBF1C7",
    fgSurfaceVariant: "#D5C4A1",
    fgPrimary: "#282828",
    outline: "#928374",
    outlineVariant: "#665C54",
    primary: "#FABD2F",
    primaryContainer: "#5A4A24",
    secondary: "#B8BB26",
    secondaryContainer: "#42461C",
    secondaryFixed: "#E6E89A",
    tertiary: "#FE8019",
    tertiaryContainer: "#59351A",
    error: "#FB4934",
    errorContainer: "#4E201C",
    fgErrorContainer: "#FBF1C7",
    blueContainer: "#334B4E",
    greenContainer: "#3C4A25",
    cyan: "#8EC07C",
    inverseSurface: "#FBF1C7",
    inverseOnSurface: "#282828",
    shadow: "#1D2021",
    onSurface: "#FBF1C7",
    onSurfaceVariant: "#D5C4A1",
    onPrimary: "#282828",
    onErrorContainer: "#FBF1C7",
    overBackground: "#FBF1C7",
    overSurface: "#FBF1C7",
    overSurfaceVariant: "#D5C4A1",
    overPrimary: "#282828",
    overPrimaryContainer: "#FFF1C9",
    overSecondary: "#1A1C07",
    overSecondaryContainer: "#F0F2C0",
    overTertiary: "#2A1303",
    overTertiaryContainer: "#FFE2CC",
    overError: "#2A0704",
    overErrorContainer: "#FBF1C7",
    overWhite: "#282828",
    overWhiteContainer: "#282828",
    white: "#FFFFFF",
    gruvboxBg: "#282828",
    gruvboxDeep: "#1D2021",
    gruvboxMedium: "#3C3836",
    gruvboxLight: "#504945",
    gruvboxBrown: "#665C54",
    gruvboxGray: "#928374",
    gruvboxCream: "#FBF1C7",
    gruvboxCreamDim: "#D5C4A1",
    gruvboxInk: "#282828",
    gruvboxYellow: "#FABD2F",
    gruvboxOrange: "#FE8019",
    gruvboxGreen: "#B8BB26",
    gruvboxAqua: "#8EC07C",
    gruvboxPanel: "#32302F",
    gruvboxFocus: "#4A4038"
};

// Brutalista: papel crema, tinta negra y bloques pastel planos de alto
// contraste con sombra dura y bordes de 2 px.
var BRUTALIST_COLORS = {
    background: "#FFF8E7",
    surface: "#FFF4D6",
    surfaceDim: "#F2E2B8",
    surfaceBright: "#FFFFFF",
    surfaceVariant: "#FFE9A8",
    surfaceTint: "#FF5CA8",
    surfaceContainerLowest: "#FFFFFF",
    surfaceContainerLow: "#FFFDF2",
    surfaceContainer: "#FFF3CC",
    surfaceContainerHigh: "#FFE39A",
    surfaceContainerHighest: "#FFD6EC",
    fgSurface: "#111111",
    fgSurfaceVariant: "#333333",
    fgPrimary: "#FFF8E7",
    outline: "#111111",
    outlineVariant: "#111111",
    primary: "#111111",
    primaryContainer: "#FFFFFF",
    secondary: "#FF5CA8",
    secondaryContainer: "#FFD6EC",
    secondaryFixed: "#FFD6EC",
    tertiary: "#8BE8FF",
    tertiaryContainer: "#A6ECFF",
    error: "#D63031",
    errorContainer: "#FFD6D6",
    fgErrorContainer: "#111111",
    blueContainer: "#A6ECFF",
    greenContainer: "#C6F6A0",
    cyan: "#8BE8FF",
    inverseSurface: "#111111",
    inverseOnSurface: "#FFF8E7",
    shadow: "#111111",
    onSurface: "#111111",
    onSurfaceVariant: "#333333",
    onPrimary: "#FFF8E7",
    onErrorContainer: "#111111",
    overBackground: "#111111",
    overSurface: "#111111",
    overSurfaceVariant: "#333333",
    overPrimary: "#FFF8E7",
    overPrimaryContainer: "#111111",
    overSecondary: "#111111",
    overSecondaryContainer: "#111111",
    overTertiary: "#111111",
    overTertiaryContainer: "#111111",
    overError: "#FFFFFF",
    overErrorContainer: "#111111",
    overWhite: "#111111",
    overWhiteContainer: "#111111",
    white: "#FFFFFF",
    brutalistCream: "#FFF8E7",
    brutalistInk: "#111111",
    brutalistYellow: "#FFE45C",
    brutalistPink: "#FFB3D1",
    brutalistCyan: "#A6ECFF",
    brutalistLavender: "#D4C4FF",
    brutalistGreen: "#C6F6A0",
    brutalistOrange: "#FFC48A",
    brutalistWhite: "#FFFFFF",
    brutalistPaper: "#FFF8E7",
    brutalistFocus: "#FFE45C",
    brutalistShade: "#111111"
};

// ReCore (oscuro): paleta fija del tema ReCore de ReCord, terminal
// retroinspirado en REPLACED. Señal naranja #e94221 sobre void/negro cálido,
// tinta bone y acentos teal/verde/ámbar/violeta. Los tokens propios de ReCord
// (rail, sidebar, panel, raised, field, hover, active, line, paper, teal…)
// viven aquí como roles para que las recetas citen sólo nombres de rol.
var RECORE_COLORS = {
    background: "#050605",
    surface: "#080907",
    surfaceDim: "#050605",
    surfaceBright: "#1f221b",
    surfaceVariant: "#131511",
    surfaceTint: "#e94221",
    surfaceContainerLowest: "#050605",
    surfaceContainerLow: "#080907",
    surfaceContainer: "#0e100c",
    surfaceContainerHigh: "#131511",
    surfaceContainerHighest: "#191c16",
    fgSurface: "#e4cdb1",
    fgSurfaceVariant: "#a58979",
    fgPrimary: "#050605",
    outline: "#2c241d",
    outlineVariant: "#2c241d",
    primary: "#e94221",
    primaryContainer: "#28160f",
    primaryFixed: "#f28c6d",
    primaryFixedDim: "#b13219",
    secondary: "#a58979",
    secondaryContainer: "#1a120e",
    secondaryFixed: "#a58979",
    secondaryFixedDim: "#8c7b6c",
    tertiary: "#4f9a8e",
    tertiaryContainer: "#14322a",
    tertiaryFixed: "#4f9a8e",
    tertiaryFixedDim: "#14322a",
    error: "#ff4626",
    errorContainer: "#3a120a",
    fgErrorContainer: "#ffd9d0",
    blueContainer: "#14322a",
    greenContainer: "#14322a",
    cyan: "#4f9a8e",
    red: "#ff4626",
    lightRed: "#ff6247",
    green: "#79b59a",
    lightGreen: "#93c9b0",
    blue: "#4f9a8e",
    lightBlue: "#79b59a",
    yellow: "#dda052",
    lightYellow: "#edc07a",
    lightCyan: "#79b59a",
    magenta: "#a57ab8",
    lightMagenta: "#c39bd4",
    onSurface: "#e4cdb1",
    onSurfaceVariant: "#a58979",
    onPrimary: "#050605",
    onErrorContainer: "#ffd9d0",
    overBackground: "#e4cdb1",
    overSurface: "#e4cdb1",
    overSurfaceVariant: "#a58979",
    overPrimary: "#050605",
    overPrimaryContainer: "#e4cdb1",
    overSecondary: "#050605",
    overSecondaryContainer: "#e4cdb1",
    overTertiary: "#050605",
    overTertiaryContainer: "#e4cdb1",
    overError: "#050605",
    overErrorContainer: "#ffd9d0",
    overWhite: "#050605",
    overWhiteContainer: "#050605",
    white: "#ffffff",
    inverseSurface: "#e4cdb1",
    inverseOnSurface: "#050605",
    shadow: "#050605",
    // Tokens de ReCord (src/00-tokens.css) y ReCore (theme.rs, RECORE_DARK).
    tint: "#fff3d6",
    accent: "#e94221",
    signal: "#e94221",
    signalHot: "#ed6545",
    signalSoft: "#f28c6d",
    signalDim: "#b13219",
    signalDeep: "#752111",
    oxide: "#b22e17",
    void: "#050605",
    ink: "#080907",
    coal: "#0b0d0a",
    panel: "#0e100c",
    raised: "#131511",
    high: "#191c16",
    higher: "#1f221b",
    line: "#2c241d",
    lineHot: "#582113",
    edge: "#050605",
    outline_field: "#2c241d",
    paper: "#d4b496",
    cream: "#f0dec6",
    bone: "#e4cdb1",
    smoke: "#a58979",
    ash: "#8c7b6c",
    faint: "#6f5d4f",
    teal: "#4f9a8e",
    tealDeep: "#14322a",
    nightTeal: "#051f1c",
    amber: "#dda052",
    purple: "#a57ab8",
    offline: "#6f655a",
    rail: "#080907",
    sidebar: "#0e100c",
    chat: "#080907",
    stage: "#080907",
    field: "#050605",
    sunken: "#050605",
    hover: "#1a120e",
    active: "#28160f",
    row_hover: "#170f0c",
    text: "#e4cdb1",
    muted: "#8c7b6c",
    accent_hover: "#ed6545",
    on_accent: "#050605",
    accent_soft: "#e9422129",
    danger: "#ff4626",
    danger_hover: "#ff6247",
    on_danger: "#050605",
    live: "#79b59a",
    loud: "#dda052",
    link: "#f28c6d",
    button_default: "#131511",
    button_default_hover: "#191c16",
    overlay: "#ffffff",
    shimmer: "#ffffff10",
    reply_spine: "#2c241d",
    outline_chat: "#2c241d",
    tooltip: "#191c16",
    avatar: "#8c7b6c",
    recoreTealWash: "#151e19"
};

// ReCore Paper: variante clara del tema ReCore de ReCord (RECORE_LIGHT) sobre
// papel cálido, con la misma señal naranja #e94221 y tinta #2a1d14.
var RECORE_LIGHT_COLORS = {
    background: "#efe4d0",
    surface: "#f3e9d7",
    surfaceDim: "#e4d6bd",
    surfaceBright: "#f3e9d7",
    surfaceVariant: "#e4d6bd",
    surfaceTint: "#e94221",
    surfaceContainerLowest: "#efe4d0",
    surfaceContainerLow: "#f3e9d7",
    surfaceContainer: "#e4d6bd",
    surfaceContainerHigh: "#dccdb2",
    surfaceContainerHighest: "#d3c2a5",
    fgSurface: "#2a1d14",
    fgSurfaceVariant: "#57422f",
    fgPrimary: "#000000",
    outline: "#b7a383",
    outlineVariant: "#b7a383",
    primary: "#e94221",
    primaryContainer: "#edc7b0",
    primaryFixed: "#edc7b0",
    primaryFixedDim: "#e94221",
    secondary: "#57422f",
    secondaryContainer: "#f0d7c2",
    secondaryFixed: "#57422f",
    secondaryFixedDim: "#6b5644",
    tertiary: "#1f6b5f",
    tertiaryContainer: "#d0cbb4",
    tertiaryFixed: "#1f6b5f",
    tertiaryFixedDim: "#2f7d5b",
    error: "#c22a10",
    errorContainer: "#f4d2c8",
    fgErrorContainer: "#3d1208",
    blueContainer: "#cfe2d8",
    greenContainer: "#d8e5d0",
    cyan: "#1f6b5f",
    red: "#c22a10",
    lightRed: "#a9230e",
    green: "#2f7d5b",
    lightGreen: "#4f9a8e",
    blue: "#1f6b5f",
    lightBlue: "#2f7d5b",
    yellow: "#9a5f10",
    lightYellow: "#b87720",
    lightCyan: "#4f9a8e",
    magenta: "#6f3f85",
    lightMagenta: "#8a5aa2",
    onSurface: "#2a1d14",
    onSurfaceVariant: "#57422f",
    onPrimary: "#000000",
    onErrorContainer: "#3d1208",
    overBackground: "#2a1d14",
    overSurface: "#2a1d14",
    overSurfaceVariant: "#57422f",
    overPrimary: "#000000",
    overPrimaryContainer: "#2a1d14",
    overSecondary: "#f3e9d7",
    overSecondaryContainer: "#2a1d14",
    overTertiary: "#f3e9d7",
    overTertiaryContainer: "#2a1d14",
    overError: "#efe4d0",
    overErrorContainer: "#3d1208",
    overWhite: "#2a1d14",
    overWhiteContainer: "#2a1d14",
    white: "#ffffff",
    inverseSurface: "#2a1d14",
    inverseOnSurface: "#f3e9d7",
    shadow: "#2a1d14",
    // Tokens de ReCord (modo claro) y ReCore (theme.rs, RECORE_LIGHT).
    tint: "#2a0d04",
    accent: "#e94221",
    signal: "#e94221",
    signalHot: "#c3371b",
    signalSoft: "#992c15",
    signalDim: "#b13219",
    signalDeep: "#752111",
    oxide: "#b22e17",
    void: "#efe4d0",
    ink: "#f3e9d7",
    coal: "#eadec8",
    panel: "#e4d6bd",
    raised: "#dccdb2",
    high: "#d3c2a5",
    higher: "#c8b697",
    line: "#b7a383",
    lineHot: "#e6a488",
    edge: "#a89474",
    outline_field: "#b7a383",
    paper: "#3d2c1f",
    cream: "#170f0a",
    bone: "#2a1d14",
    smoke: "#57422f",
    ash: "#6b5644",
    faint: "#8a7560",
    teal: "#1f6b5f",
    tealDeep: "#1f6b5f",
    nightTeal: "#efe4d0",
    amber: "#9a5f10",
    purple: "#6f3f85",
    offline: "#8a7d6e",
    rail: "#f3e9d7",
    sidebar: "#e4d6bd",
    chat: "#f3e9d7",
    stage: "#f3e9d7",
    field: "#efe4d0",
    sunken: "#efe4d0",
    hover: "#f0d7c2",
    active: "#edc7b0",
    row_hover: "#f2ddca",
    text: "#2a1d14",
    muted: "#6b5644",
    accent_hover: "#c3371b",
    on_accent: "#000000",
    accent_soft: "#e9422129",
    danger: "#c22a10",
    danger_hover: "#a9230e",
    on_danger: "#efe4d0",
    live: "#2f7d5b",
    loud: "#9a5f10",
    link: "#992c15",
    button_default: "#dccdb2",
    button_default_hover: "#d3c2a5",
    overlay: "#000000",
    shimmer: "#ffffff80",
    reply_spine: "#b7a383",
    outline_chat: "#b7a383",
    tooltip: "#f3e9d7",
    avatar: "#8a7560",
    recoreTealWash: "#d0cbb4"
};

// Nothing: inspirado en Nothing Phone / Nothing OS. Blanco y negro de alto
// contraste sobre OLED, trama de puntos matrix y el rojo característico de
// la casa como único acento cromático. El resto de estados son grises.
var NOTHING_COLORS = {
    background: "#000000",
    surface: "#0B0B0B",
    surfaceDim: "#050505",
    surfaceBright: "#262626",
    surfaceVariant: "#171717",
    surfaceTint: "#D71920",
    surfaceContainerLowest: "#000000",
    surfaceContainerLow: "#080808",
    surfaceContainer: "#101010",
    surfaceContainerHigh: "#181818",
    surfaceContainerHighest: "#242424",
    fgSurface: "#F5F5F5",
    fgSurfaceVariant: "#A8A8A8",
    fgPrimary: "#FFFFFF",
    outline: "#5C5C5C",
    outlineVariant: "#303030",
    primary: "#D71920",
    primaryContainer: "#3B0B0E",
    secondary: "#E8E8E8",
    secondaryContainer: "#262626",
    secondaryFixed: "#D4D4D4",
    tertiary: "#9C9C9C",
    tertiaryContainer: "#2B2B2B",
    error: "#FF6B6B",
    errorContainer: "#4A1416",
    fgErrorContainer: "#FFDAD8",
    blueContainer: "#1E2833",
    greenContainer: "#1F2B22",
    cyan: "#C8C8C8",
    red: "#D71920",
    lightRed: "#FF6B6B",
    green: "#A8A8A8",
    lightGreen: "#C8C8C8",
    blue: "#9AA3AD",
    lightBlue: "#C4CBD2",
    yellow: "#D4D4D4",
    lightYellow: "#ECECEC",
    lightCyan: "#DEDEDE",
    magenta: "#B8B8B8",
    lightMagenta: "#D8D8D8",
    onSurface: "#F5F5F5",
    onSurfaceVariant: "#A8A8A8",
    onPrimary: "#FFFFFF",
    onErrorContainer: "#FFDAD8",
    overBackground: "#F5F5F5",
    overSurface: "#F5F5F5",
    overSurfaceVariant: "#A8A8A8",
    overPrimary: "#FFFFFF",
    overPrimaryContainer: "#F5F5F5",
    overSecondary: "#000000",
    overSecondaryContainer: "#F5F5F5",
    overTertiary: "#000000",
    overTertiaryContainer: "#F5F5F5",
    overError: "#000000",
    overErrorContainer: "#0B0B0B",
    overWhite: "#000000",
    overWhiteContainer: "#000000",
    white: "#FFFFFF",
    inverseSurface: "#F5F5F5",
    inverseOnSurface: "#0B0B0B",
    shadow: "#000000",
    nothingDot: "#383838",
    nothingDotSoft: "#262626",
    nothingGrid: "#1E1E1E",
    nothingPanel: "#101010",
    nothingPanelHigh: "#181818",
    nothingInk: "#000000",
    nothingText: "#F5F5F5",
    nothingMuted: "#A8A8A8",
    nothingRed: "#D71920",
    nothingRedDeep: "#3B0B0E"
};

// Waybar: grafito modular con lima cítrica, cian y ámbar sobre paneles
// planos de 1 px, sin sombra y con tipografía monoespaciada de 12 px.
var WAYBAR_COLORS = {
    background: "#0E1116",
    surface: "#141920",
    surfaceDim: "#090C10",
    surfaceBright: "#2B3440",
    surfaceVariant: "#1C2430",
    surfaceTint: "#B6E04A",
    surfaceContainerLowest: "#0B0E13",
    surfaceContainerLow: "#10151C",
    surfaceContainer: "#171D26",
    surfaceContainerHigh: "#1F2732",
    surfaceContainerHighest: "#2A3542",
    fgSurface: "#E8EEF5",
    fgSurfaceVariant: "#A9B7C6",
    fgPrimary: "#0E1116",
    outline: "#5A6B7C",
    outlineVariant: "#334150",
    primary: "#B6E04A",
    primaryContainer: "#2B3A18",
    secondary: "#5FC9E8",
    secondaryContainer: "#1A3542",
    secondaryFixed: "#BDEBFA",
    tertiary: "#F2A65A",
    tertiaryContainer: "#4A3018",
    error: "#FF6B7A",
    errorContainer: "#4A1820",
    fgErrorContainer: "#FFD9DD",
    blueContainer: "#183042",
    greenContainer: "#24381C",
    cyan: "#5FC9E8",
    red: "#FF6B7A",
    lightRed: "#FF8C98",
    green: "#B6E04A",
    lightGreen: "#D2F27A",
    blue: "#5FC9E8",
    lightBlue: "#9EE0F5",
    yellow: "#F2C14E",
    lightYellow: "#FFD97A",
    lightCyan: "#A8E6F7",
    magenta: "#D58CE8",
    lightMagenta: "#E9B8F5",
    onSurface: "#E8EEF5",
    onSurfaceVariant: "#A9B7C6",
    onPrimary: "#0E1116",
    onErrorContainer: "#FFD9DD",
    overBackground: "#E8EEF5",
    overSurface: "#E8EEF5",
    overSurfaceVariant: "#A9B7C6",
    overPrimary: "#0E1116",
    overPrimaryContainer: "#EAF7C9",
    overSecondary: "#06131A",
    overSecondaryContainer: "#DDF6FD",
    overTertiary: "#1A0F03",
    overTertiaryContainer: "#FFE7CC",
    overError: "#20070B",
    overErrorContainer: "#FFD9DD",
    overWhite: "#0E1116",
    overWhiteContainer: "#0E1116",
    white: "#FFFFFF",
    inverseSurface: "#E8EEF5",
    inverseOnSurface: "#0E1116",
    shadow: "#000000",
    waybarBg: "#0E1116",
    waybarPanel: "#141A22",
    waybarPanelHigh: "#1D2530",
    waybarPanelDeep: "#0B0E13",
    waybarLime: "#B6E04A",
    waybarLimeDeep: "#2B3A18",
    waybarBlue: "#5FC9E8",
    waybarBlueDeep: "#1A3542",
    waybarAmber: "#F2A65A",
    waybarInk: "#0E1116",
    waybarText: "#E8EEF5",
    waybarMuted: "#A9B7C6",
    waybarBorder: "#334150"
};

// Tablero: inspirado en shells de widgets como Eww/AGS. Ciruela profundo con
// tarjetas muy redondeadas, cristales al 90-96 %, sombra difusa y acentos
// coral, menta y lavanda.
var DASHBOARD_COLORS = {
    background: "#140F1C",
    surface: "#1C1527",
    surfaceDim: "#0E0A15",
    surfaceBright: "#3A2E4D",
    surfaceVariant: "#2A2039",
    surfaceTint: "#FF8A70",
    surfaceContainerLowest: "#110C18",
    surfaceContainerLow: "#181120",
    surfaceContainer: "#21182D",
    surfaceContainerHigh: "#2C2039",
    surfaceContainerHighest: "#392A48",
    fgSurface: "#F8F0FF",
    fgSurfaceVariant: "#C8B8D9",
    fgPrimary: "#26130E",
    outline: "#7E6A96",
    outlineVariant: "#443357",
    primary: "#FF8A70",
    primaryContainer: "#5A2A2C",
    secondary: "#6FE3C1",
    secondaryContainer: "#1F4740",
    secondaryFixed: "#B8F5E5",
    tertiary: "#B99CFF",
    tertiaryContainer: "#3D2C66",
    error: "#FF6B8A",
    errorContainer: "#4A1828",
    fgErrorContainer: "#FFD9E2",
    blueContainer: "#223A5A",
    greenContainer: "#1F4738",
    cyan: "#6FE3C1",
    red: "#FF6B8A",
    lightRed: "#FF91A8",
    green: "#6FE3C1",
    lightGreen: "#9BF0D6",
    blue: "#8CB4FF",
    lightBlue: "#B8CFFF",
    yellow: "#FFD37A",
    lightYellow: "#FFE3A8",
    lightCyan: "#A8F0E0",
    magenta: "#B99CFF",
    lightMagenta: "#D5C4FF",
    onSurface: "#F8F0FF",
    onSurfaceVariant: "#C8B8D9",
    onPrimary: "#26130E",
    onErrorContainer: "#FFD9E2",
    overBackground: "#F8F0FF",
    overSurface: "#F8F0FF",
    overSurfaceVariant: "#C8B8D9",
    overPrimary: "#26130E",
    overPrimaryContainer: "#FFE4DC",
    overSecondary: "#062019",
    overSecondaryContainer: "#DDFBF1",
    overTertiary: "#170B2E",
    overTertiaryContainer: "#EDE4FF",
    overError: "#240912",
    overErrorContainer: "#FFD9E2",
    overWhite: "#140F1C",
    overWhiteContainer: "#140F1C",
    white: "#FFFFFF",
    inverseSurface: "#F8F0FF",
    inverseOnSurface: "#1C1527",
    shadow: "#0E0A15",
    dashboardBg: "#140F1C",
    dashboardDeep: "#0E0A15",
    dashboardPlum: "#1C1527",
    dashboardPlumHigh: "#2A2039",
    dashboardCard: "#21182D",
    dashboardCoral: "#FF8A70",
    dashboardCoralDeep: "#5A2A2C",
    dashboardMint: "#6FE3C1",
    dashboardMintDeep: "#1F4740",
    dashboardLavender: "#B99CFF",
    dashboardLavenderDeep: "#3D2C66",
    dashboardInk: "#26130E",
    dashboardText: "#F8F0FF",
    dashboardMuted: "#C8B8D9"
};

// Breeze: inspirado en KDE Plasma Breeze. Gris azulado sobrio, paneles con
// degradado tenue, azul cielo como acento principal y verde/naranja de estado.
var BREEZE_COLORS = {
    background: "#1B1E20",
    surface: "#202427",
    surfaceDim: "#16191B",
    surfaceBright: "#3B4146",
    surfaceVariant: "#2A2F33",
    surfaceTint: "#3DAEE9",
    surfaceContainerLowest: "#141719",
    surfaceContainerLow: "#1B1F22",
    surfaceContainer: "#23272B",
    surfaceContainerHigh: "#2B3035",
    surfaceContainerHighest: "#353B40",
    fgSurface: "#EFF0F1",
    fgSurfaceVariant: "#BEC3C7",
    fgPrimary: "#081A24",
    outline: "#77828B",
    outlineVariant: "#444C52",
    primary: "#3DAEE9",
    primaryContainer: "#17465C",
    secondary: "#27AE60",
    secondaryContainer: "#194C31",
    secondaryFixed: "#A8E8C4",
    tertiary: "#F67400",
    tertiaryContainer: "#5A2F10",
    error: "#DA4453",
    errorContainer: "#4E1A21",
    fgErrorContainer: "#FFD9DD",
    blueContainer: "#1B4A66",
    greenContainer: "#1D4531",
    cyan: "#3DAEE9",
    red: "#DA4453",
    lightRed: "#F06A77",
    green: "#27AE60",
    lightGreen: "#5FD08C",
    blue: "#3DAEE9",
    lightBlue: "#7DC8F0",
    yellow: "#F6C343",
    lightYellow: "#FFD96E",
    lightCyan: "#8AD5F2",
    magenta: "#D58CE8",
    lightMagenta: "#E9B8F5",
    onSurface: "#EFF0F1",
    onSurfaceVariant: "#BEC3C7",
    onPrimary: "#081A24",
    onErrorContainer: "#FFD9DD",
    overBackground: "#EFF0F1",
    overSurface: "#EFF0F1",
    overSurfaceVariant: "#BEC3C7",
    overPrimary: "#081A24",
    overPrimaryContainer: "#D8F1FF",
    overSecondary: "#06180D",
    overSecondaryContainer: "#D7F5E3",
    overTertiary: "#1F0E00",
    overTertiaryContainer: "#FFE4CC",
    overError: "#24070B",
    overErrorContainer: "#FFD9DD",
    overWhite: "#1B1E20",
    overWhiteContainer: "#1B1E20",
    white: "#FFFFFF",
    inverseSurface: "#EFF0F1",
    inverseOnSurface: "#1B1E20",
    shadow: "#0B0D0E",
    breezeBg: "#1B1E20",
    breezePanel: "#202427",
    breezePanelHigh: "#2B3035",
    breezePanelLow: "#1B1F22",
    breezePanelDeep: "#16191B",
    breezeBlue: "#3DAEE9",
    breezeBlueDeep: "#17465C",
    breezeGreen: "#27AE60",
    breezeOrange: "#F67400",
    breezeInk: "#081A24",
    breezeText: "#EFF0F1",
    breezeMuted: "#BEC3C7",
    breezeBorder: "#444C52"
};

// Marea Ukiyo: grabado xilográfico de azul prusia, papel washi y sello
// bermellón, con planos de tinta y bokashi suave.
var UKIYO_COLORS = {
    background: "#EFE2CA",
    surface: "#F5EAD6",
    surfaceDim: "#E3D2B5",
    surfaceBright: "#FFF8EB",
    surfaceVariant: "#D8C5A7",
    surfaceTint: "#B53822",
    surfaceContainerLowest: "#FFF9EE",
    surfaceContainerLow: "#F8EFDE",
    surfaceContainer: "#F0E3CC",
    surfaceContainerHigh: "#E6D5B9",
    surfaceContainerHighest: "#D7C2A2",
    fgSurface: "#18283D",
    fgSurfaceVariant: "#48586C",
    outline: "#5E6A7A",
    outlineVariant: "#B6A486",
    primary: "#B53822",
    fgPrimary: "#FFF8EC",
    primaryContainer: "#F1C1B2",
    secondary: "#234E6C",
    secondaryContainer: "#1A3C56",
    tertiary: "#966A24",
    tertiaryContainer: "#E8D0A0",
    error: "#9C2A1E",
    errorContainer: "#F2C4B8",
    fgErrorContainer: "#3B0C06"
};

// Yume Pastel: ensueño shōjo de paleta pastel fija (fresa, lavanda, menta y
// oro estrella) sobre cristal translúcido, con barra y dock en píldora.
var YUME_COLORS = {
    background: "#FFF3F8",
    surface: "#FBEAF3",
    surfaceDim: "#EED4E5",
    surfaceBright: "#FFF9FC",
    surfaceVariant: "#F2DCEC",
    surfaceTint: "#8E5BC4",
    surfaceContainerLowest: "#FFF9FC",
    surfaceContainerLow: "#FDEEF6",
    surfaceContainer: "#F8E3EF",
    surfaceContainerHigh: "#F1D7E8",
    surfaceContainerHighest: "#E9C9DE",
    fgSurface: "#2E1F3D",
    fgSurfaceVariant: "#5C456B",
    fgPrimary: "#FFFFFF",
    outline: "#8A6A8E",
    outlineVariant: "#D7B8CC",
    primary: "#A63A6B",
    primaryContainer: "#F2C9DC",
    primaryFixed: "#F4C7DA",
    primaryFixedDim: "#E39FBE",
    secondary: "#6A4C93",
    secondaryContainer: "#DCD2F5",
    secondaryFixed: "#D8CCF2",
    secondaryFixedDim: "#C4B4E8",
    tertiary: "#B07A1E",
    tertiaryContainer: "#FBE9C2",
    tertiaryFixed: "#F6DDA8",
    tertiaryFixedDim: "#E8C57A",
    error: "#A82A4A",
    errorContainer: "#FFD8E0",
    fgErrorContainer: "#3D0B1B",
    overPrimary: "#FFFFFF",
    overPrimaryContainer: "#2E1F3D",
    overSecondary: "#FFFFFF",
    overSecondaryContainer: "#2E1F3D",
    overTertiary: "#2E1F3D",
    overTertiaryContainer: "#2E1F3D",
    overError: "#FFFFFF",
    overErrorContainer: "#3D0B1B",
    overSurface: "#2E1F3D",
    overSurfaceVariant: "#5C456B",
    overBackground: "#2E1F3D",
    inverseSurface: "#2E1F3D",
    inverseOnSurface: "#FFF3F8",
    shadow: "#5B3A7A",
    white: "#FFFFFF"
};

// Nácar lunar: paleta fija de vidrio opalino pálido (lila, rosa y aqua) con
// tinta de berenjena y acentos profundos de rosa, iris y verde mar.
var NACAR_COLORS = {
    background: "#ECEAF6",
    surface: "#F5F2FC",
    surfaceDim: "#DED9EE",
    surfaceBright: "#FFFDFF",
    surfaceVariant: "#E5DFF2",
    surfaceTint: "#A83766",
    surfaceContainerLowest: "#FFFDFF",
    surfaceContainerLow: "#F9F6FF",
    surfaceContainer: "#F1EDFA",
    surfaceContainerHigh: "#EAE4F6",
    surfaceContainerHighest: "#E2DAF1",
    fgSurface: "#1B1730",
    fgSurfaceVariant: "#4C4564",
    fgPrimary: "#FFF8FC",
    outline: "#7B7094",
    outlineVariant: "#C9BFDF",
    primary: "#A83766",
    primaryContainer: "#FFD4E1",
    primaryFixed: "#FFD4E1",
    primaryFixedDim: "#F2A7C2",
    secondary: "#1F7A80",
    secondaryContainer: "#C6EEEE",
    secondaryFixed: "#C6EEEE",
    secondaryFixedDim: "#8FD3D6",
    tertiary: "#5B45B8",
    tertiaryContainer: "#E2D9FF",
    tertiaryFixed: "#E2D9FF",
    tertiaryFixedDim: "#B7A6F2",
    error: "#B32643",
    errorContainer: "#FFD9E2",
    fgErrorContainer: "#4A0B1C",
    onSurface: "#1B1730",
    onSurfaceVariant: "#4C4564",
    onPrimary: "#FFF8FC",
    onErrorContainer: "#4A0B1C",
    inverseSurface: "#2E2948",
    inverseOnSurface: "#F8F4FF",
    shadow: "#3C2F63",
    // Paradas nacaradas del perfil: todas claras para sostener la tinta oscura.
    nacrePearl: "#FBF6FF",
    nacreGlow: "#FFF4FA",
    nacrePink: "#FADFE9",
    nacreRose: "#F6CBDD",
    nacreLilac: "#E9E2FA",
    nacreAqua: "#DCF4F3",
    nacreMist: "#E3F6F4",
    nacreSea: "#C4E8E7",
    nacreIris: "#DDD3FA",
    nacreDeep: "#CDBFE9"
};

// Duelo Arcade: azul noche de recreativa con carmesí, oro y cian; la paleta
// fija cubre los 17 tokens M3 y los roles extra que citan sus superficies.
var DUELO_ARCADE_COLORS = {
    background: "#0B0718",
    surface: "#14102A",
    surfaceDim: "#080513",
    surfaceBright: "#2E2456",
    surfaceVariant: "#211A42",
    surfaceTint: "#FFC83D",
    surfaceContainerLowest: "#070411",
    surfaceContainerLow: "#100B22",
    surfaceContainer: "#17112F",
    surfaceContainerHigh: "#201941",
    surfaceContainerHighest: "#2D2456",
    fgSurface: "#FFF3DC",
    fgSurfaceVariant: "#D2C2E6",
    fgPrimary: "#17040C",
    outline: "#9A87C4",
    outlineVariant: "#4A3C78",
    primary: "#FA2F52",
    primaryContainer: "#5C1026",
    primaryFixed: "#FFB3C2",
    primaryFixedDim: "#FF6F8A",
    secondary: "#FFC83D",
    secondaryContainer: "#4F3A06",
    secondaryFixed: "#FFE49E",
    secondaryFixedDim: "#FFD15C",
    tertiary: "#38D6FF",
    tertiaryContainer: "#0E3E55",
    tertiaryFixed: "#B4EEFF",
    tertiaryFixedDim: "#74DEFF",
    error: "#FF6B7A",
    errorContainer: "#4D101B",
    fgErrorContainer: "#FFD9DF",
    blueContainer: "#173A5C",
    greenContainer: "#174238",
    cyan: "#38D6FF",
    magenta: "#FF5CC8",
    inverseSurface: "#FFF3DC",
    inverseOnSurface: "#14102A",
    shadow: "#05030C",
    white: "#FFFFFF",
    overBackground: "#FFF3DC",
    overSurface: "#FFF3DC",
    overSurfaceVariant: "#D2C2E6",
    overPrimary: "#17040C",
    overPrimaryContainer: "#FFE3E9",
    overSecondary: "#1A1203",
    overSecondaryContainer: "#FFF0C4",
    overTertiary: "#04161D",
    overTertiaryContainer: "#D9F7FF",
    overError: "#1D0509",
    overErrorContainer: "#FFE4E8",
    overWhite: "#17040C",
    overWhiteContainer: "#17040C",
    onSurface: "#FFF3DC",
    onSurfaceVariant: "#D2C2E6",
    onPrimary: "#17040C",
    onErrorContainer: "#FFD9DF"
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
                  dotColor, backgroundColor, borderColor, borderWidth,
                  itemColor, angle) {
    return {
        kind: "halftone",
        opacity: opacity === undefined ? 1 : opacity,
        angle: angle === undefined ? 0 : angle,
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

// ── Medios, CRT e iconos: presets de Kabuto ───────────────────────────────
//
// media: opacidades del fondo de imagen del héroe de Configs rápidas y del
// tinte que lo cubre. Los perfiles ReCore usan el color de su panel como
// tinte y bajan mucho la imagen para que el terminal no se vuelva oliva.
// crt: valores de la capa CRT opcional. enabled es false por defecto en
// TODOS los perfiles (incluidos ReCore y ReCore Paper): el usuario la activa
// desde el editor. Los valores de ReCore reproducen los tokens de ReCord
// (scanlines/grain/vignette/frame), con el modo papel más suave.
// icons: "line" (familia kanji de Kabuto) o "pixel" (pixel 16x16 de ReCord).
var DEFAULT_MEDIA = {
    imageOpacity: 0.95,
    tintOpacity: 0.34,
    tintColor: null
};

var RECORE_MEDIA_DARK = {
    imageOpacity: 0.16,
    tintOpacity: 0.86,
    tintColor: "panel"
};

var RECORE_MEDIA_PAPER = {
    imageOpacity: 0.14,
    tintOpacity: 0.88,
    tintColor: "panel"
};

var DEFAULT_CRT = {
    enabled: false,
    scanlines: 0.25,
    grain: 0.18,
    vignette: 0.55,
    frame: 0.6,
    beam: false,
    beamOpacity: 0.5,
    beamDuration: 9,
    flicker: false,
    scanlineStep: 3,
    cornerArm: 12,
    glow: 0.05
};

var RECORE_CRT_DARK = {
    enabled: false,
    scanlines: 0.25,
    grain: 0.18,
    vignette: 0.55,
    frame: 0.6,
    beam: false,
    beamOpacity: 0.5,
    beamDuration: 9,
    flicker: false,
    scanlineStep: 3,
    cornerArm: 12,
    glow: 0.05
};

var RECORE_CRT_PAPER = {
    enabled: false,
    scanlines: 0.1,
    grain: 0.18,
    vignette: 0.3,
    frame: 0.6,
    beam: false,
    beamOpacity: 0.5,
    beamDuration: 9,
    flicker: false,
    scanlineStep: 3,
    cornerArm: 12,
    glow: 0.05
};

var CRT_KEYS = [
    "enabled", "scanlines", "grain", "vignette", "frame", "beam",
    "beamOpacity", "beamDuration", "flicker", "scanlineStep", "cornerArm",
    "glow"
];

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
        screenCorners: false,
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
            contain: false, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "default", margin: 4, spacing: 4, position: "bottom" },
        surfaces: {
            bg: solid("surfaceContainer", 1, "outlineVariant", 0),
            popup: solid("surfaceContainer", 1, "outlineVariant", 1),
            bar: solid("surfaceContainer", 1, "outlineVariant", 0),
            dock: solid("surfaceContainer", 1, "outlineVariant", 0),
            rail: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            card: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            pane: solid("surfaceContainerHigh", 1, "outlineVariant", 0),
            common: solid("surfaceContainer", 1, "outlineVariant", 0),
            // Focus e interior equivalen a Theme.chipHover (surfaceContainerHighest)
            // como en el Kabuto original: el hover tiene que separarse de chip.
            focus: solid("surfaceContainerHighest", 1, "outlineVariant", 0, "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: solid("primary", 1, "primary", 0, "fgPrimary"),
            internalbg: solid("surfaceContainerHighest", 1, "outlineVariant", 0, "fgSurface")
        }
    },
    {
        id: "dotsquared",
        name: "Dotsquared",
        kanji: "点",
        description: "Preset Dotsquared de Ambxst: esquinas rectas, trama halftone en fondo, barra y dock, sombra dura, barra de módulos squished y dock flotante a la izquierda.",
        palette: "material",
        colors: null,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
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
            frameThickness: 8, showBorder: false, showShadow: true,
            contain: false, squished: true, position: "top",
            transparent: true
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "left" },
        // Recetas reales de assets/presets/Dotsquared/theme.json. La barra
        // usa srBg porque srBarBg tiene opacidad 0 (modo módulos).
        surfaces: {
            bg: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1, "overBackground"),
            popup: halftone([["background", 0], ["overSurfaceVariant", 1]], 1,
                2.0494186046511627, 2.0100532945736433, 0, 1,
                "surfaceDim", "surfaceBright", "surfaceTint", 1, "overBackground"),
            bar: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1, "overBackground"),
            dock: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1, "overBackground"),
            rail: linear([["background", 0]], 1, 0, "surfaceVariant", 1,
                "overBackground"),
            card: halftone([["surface", 0]], 1, 2.003391472868217, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1, "overBackground"),
            chip: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1, "overBackground"),
            pane: linear([["background", 0]], 1, 0, "surfaceVariant", 1,
                "overBackground"),
            common: halftone([["surface", 0]], 1, 2.003391472868217, 2, 0, 1,
                "background", "surface", "surfaceVariant", 1, "overBackground"),
            focus: halftone([["surfaceBright", 0]], 1, 2, 2, 0, 1,
                "surface", "surfaceBright", "surfaceTint", 1, "overBackground"),
            primary: linear([["primary", 0]], 1, 0, "overPrimaryContainer", 1,
                "overPrimary"),
            primaryFocus: linear([["overPrimaryContainer", 0]], 1, 0,
                "overBackground", 1, "overPrimary"),
            internalbg: halftone([["outlineVariant", 0]], 1,
                1.9670542635658914, 2, 0, 1,
                "surface", "background", "surfaceVariant", 1, "overBackground")
        }
    },
    {
        id: "frutiger-aero",
        name: "Frutiger Aero",
        kanji: "硝",
        description: "Preset Frutiger Aero de Ambxst: cristal radial azul-verde al 80 %, píldoras de módulos con 4 px de aire, dock flotante, sombra muy suave y cuñas de 20 px.",
        palette: null,
        colors: AERO_COLORS,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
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
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 6, showBorder: false, showShadow: true,
            contain: false, squished: false, position: "top",
            transparent: true
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Recetas reales de assets/presets/Frutiger Aero/theme.json; srBarBg
        // es transparente, así que la barra pinta srBg como los widgets.
        surfaces: {
            bg: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0, "overBackground"),
            popup: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 2, "overBackground"),
            bar: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0, "overBackground"),
            dock: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0, "overBackground"),
            rail: radial([["surface", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["background", 1]], 0.7, 0.5, 0,
                "surfaceBright", 2, "overBackground"),
            card: linear([["surface", 0], ["surfaceContainerLowest", 1]], 0.7, 0,
                "secondaryFixed", 2, "overBackground"),
            chip: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 0, "overBackground"),
            pane: radial([["surface", 0], ["surfaceContainerLowest", 0.5],
                ["surface", 0.501], ["background", 1]], 0.7, 0.5, 0,
                "surfaceBright", 2, "overBackground"),
            common: linear([["surface", 0], ["surfaceContainerLowest", 1]], 0.7, 0,
                "secondaryFixed", 2, "overBackground"),
            focus: radial([["surfaceBright", 0], ["surfaceBright", 0.501],
                ["surfaceContainerLowest", 0.5], ["surfaceContainerLowest", 1]],
                0.5, 0.5, 0, "surfaceContainerLowest", 2, "overBackground"),
            primary: radial([["primaryFixedDim", 0], ["surfaceContainerLowest", 0.5],
                ["primaryContainer", 0.501], ["primaryFixedDim", 1]], 0.8, 0.5,
                0.02842531922043011, "primaryFixed", 2, "primary"),
            primaryFocus: radial([["overPrimaryContainer", 0],
                ["surfaceTint", 0.501], ["primaryFixed", 0.5],
                ["primaryContainer", 1]], 0.5, 0.5, 0, "primaryFixed", 2,
                "overPrimary"),
            internalbg: radial([["blueContainer", 0], ["surfaceContainerLowest", 0.5],
                ["blueContainer", 0.501], ["greenContainer", 1]], 0.8, 0.5, 0,
                "surfaceBright", 2, "overBackground")
        }
    },
    {
        id: "frutiger-aqua",
        name: "Frutiger Aqua",
        kanji: "水",
        description: "Preset Frutiger Aqua de Ambxst: franja inferior radial azul al 81 %, píldoras con borde de 2 px, dock integrado y sin sombra de tema.",
        palette: null,
        colors: AQUA_COLORS,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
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
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 8, showBorder: false, showShadow: false,
            contain: false, squished: false, position: "bottom",
            transparent: false
        },
        dock: { variant: "integrated", margin: 4, spacing: 4, position: "bottom" },
        // Recetas de assets/presets/Frutiger Aqua/theme.json. Las paradas
        // literales del preset se guardan como roles de AQUA_COLORS.
        surfaces: {
            bg: linear([["background", 0.003], ["surfaceDim", 0.249],
                ["surface", 0.183], ["background", 0.994], ["surface", 0.79]],
                0.81, 0, "outline", 2, "overWhiteContainer"),
            popup: linear([["background", 0.145], ["surface", 0.306],
                ["surface", 0.37], ["surfaceDim", 0.484], ["surface", 0.642],
                ["surfaceContainer", 0.776], ["background", 0.986]], 0.9, 0,
                "outline", 2, "white"),
            bar: radial([["secondary", 0], ["surfaceVariant", 1],
                ["surfaceVariant", 0.387], ["secondary", 0.124]], 0.81,
                0.5240780409946236, 0, "surfaceBright", 0, "overBackground"),
            dock: linear([["background", 0.003], ["surfaceDim", 0.249],
                ["surface", 0.183], ["background", 0.994], ["surface", 0.79]],
                0.81, 0, "outline", 2, "overWhiteContainer"),
            rail: radial([["background", 0], ["surface", 0.306],
                ["surface", 0.37], ["surfaceDim", 0.484], ["surface", 0.642],
                ["surfaceContainer", 0.776], ["background", 1]], 0.88, 0.5, 0,
                "cyan", 2, "white"),
            card: linear([["background", 0], ["surface", 0.306],
                ["surface", 0.37], ["surfaceDim", 0.484], ["surface", 0.642],
                ["surfaceContainer", 0.776], ["background", 1]], 0.9, 0,
                "cyan", 1, "overBackground"),
            chip: linear([["background", 0.003], ["surfaceDim", 0.249],
                ["surface", 0.183], ["background", 0.994], ["surface", 0.79]],
                0.81, 0, "outline", 2, "overWhiteContainer"),
            pane: radial([["background", 0], ["surface", 0.306],
                ["surface", 0.37], ["surfaceDim", 0.484], ["surface", 0.642],
                ["surfaceContainer", 0.776], ["background", 1]], 0.88, 0.5, 0,
                "cyan", 2, "white"),
            common: linear([["background", 0], ["surface", 0.306],
                ["surface", 0.37], ["surfaceDim", 0.484], ["surface", 0.642],
                ["surfaceContainer", 0.776], ["background", 1]], 0.9, 0,
                "cyan", 1, "overBackground"),
            focus: linear([["aquaFocusTop", 0], ["aquaFocusEnd", 0.987],
                ["aquaFocusMid", 0.517], ["aquaFocusDeep", 0.592]], 0.8, 0,
                "aquaFocusBorder", 2, "white"),
            primary: radial([["aquaPrimaryTop", 0], ["aquaPrimaryEnd", 0.993],
                ["aquaPrimaryMid", 0.417], ["aquaPrimaryCore", 0.557],
                ["aquaPrimaryDeep", 0.668]], 0.8, 0.5, 0.02842531922043011,
                "primaryFixed", 2, "white"),
            primaryFocus: radial([["overPrimaryContainer", 0], ["surfaceTint", 0.501],
                ["primaryFixed", 0.5], ["primaryContainer", 1]], 0.5, 0.5, 0,
                "primaryFixed", 2, "overWhite"),
            internalbg: radial([["surface", 0], ["surface", 0.402],
                ["surfaceDim", 0.631], ["surface", 0.827], ["background", 1]],
                0.8, 0.5, 0, "outline", 2, "white")
        }
    },
    {
        id: "gnome",
        name: "GNOME",
        kanji: "影",
        description: "Preset GNOME de Ambxst: OLED negro puro, barra superior contenida a ancho completo con marco de grosor 0, radio 20, dock flotante y cuñas de 20 px.",
        palette: null,
        colors: GNOME_COLORS,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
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
            frameThickness: 0, showBorder: false, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Recetas de assets/presets/GNOME/theme.json: gradientes de una sola
        // parada equivalentes a sólidos; sólo srPopup conserva borde de 2 px.
        surfaces: {
            bg: solid("background", 1, "surfaceBright", 0, "overBackground"),
            popup: solid("background", 1, "surfaceBright", 2, "overBackground"),
            bar: solid("background", 1, "surfaceBright", 0, "overBackground"),
            dock: solid("background", 1, "surfaceBright", 0, "overBackground"),
            rail: solid("surface", 1, "surfaceBright", 0, "overBackground"),
            card: solid("surface", 1, "surfaceBright", 0, "overBackground"),
            chip: solid("background", 1, "surfaceBright", 0, "overBackground"),
            pane: solid("surface", 1, "surfaceBright", 0, "overBackground"),
            common: solid("surface", 1, "surfaceBright", 0, "overBackground"),
            focus: solid("surfaceBright", 1, "surfaceBright", 0, "overBackground"),
            primary: solid("primary", 1, "primary", 0, "overPrimary"),
            primaryFocus: solid("overPrimaryContainer", 1, "overBackground", 0,
                "overPrimary"),
            internalbg: solid("background", 1, "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "liquid-glass",
        name: "Liquid Glass",
        kanji: "鏡",
        description: "Preset Liquid Glass de Ambxst: cristal radial al 20-70 % con centros desplazados, píldoras de módulos de radio 14, dock flotante a 4 px, borde fino y cuñas de 18 px.",
        palette: "oled",
        colors: null,
        roundness: 14,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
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
            frameThickness: 8, showBorder: false, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: true
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Recetas de assets/presets/Liquid Glass/theme.json. containBar es
        // true en el preset pero frameEnabled=false, así que la barra flota
        // como píldoras; srBarBg (opacidad 0) se sustituye por srBg.
        surfaces: {
            bg: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            popup: linear([["background", 0], ["overSurfaceVariant", 1]],
                0.3, 0, "surfaceVariant", 1, "overBackground"),
            bar: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            dock: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            rail: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            card: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            chip: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            pane: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            common: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            focus: radial([["surfaceBright", 0], ["overSurfaceVariant", 1]],
                0.5, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            primary: radial([["primary", 0.25], ["overBackground", 0.75]],
                0.5, 0.6005124327956989, 0.6032006048387096,
                "primary", 0, "primaryFixed"),
            primaryFocus: radial([["overPrimaryContainer", 0.25],
                ["overBackground", 0.75]], 0.7, 0.40072664650537637,
                0.4031628024193548, "overBackground", 0, "primaryFixed"),
            internalbg: radial([["background", 0], ["overSurfaceVariant", 1]],
                0.2, 0.5, 0.5, "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "manga",
        name: "Manga",
        kanji: "漫",
        description: "Preset Manga de Ambxst: superficies y controles en trama halftone, marco perimetral de 8 px, barra flotante de módulos, dock default con faldones y paleta de cómic en blanco, negro y rojo.",
        palette: null,
        colors: MANGA_COLORS,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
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
            frameThickness: 8, showBorder: false, showShadow: true,
            contain: false, squished: false, position: "top",
            transparent: true
        },
        dock: { variant: "default", margin: 4, spacing: 4, position: "bottom" },
        // Recetas de assets/presets/Manga/theme.json: todo halftone; el
        // marco (frame=true, grosor 8) no contiene la barra (containBar=false)
        // y srBarBg transparente hace que la barra use srBg.
        surfaces: {
            bg: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0, "overBackground"),
            popup: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "surface", "background", "surfaceBright", 0, "overBackground"),
            bar: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0, "overBackground"),
            dock: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0, "overBackground"),
            rail: halftone([["surface", 0]], 1, 0, 2.0048076923076925, 0, 1,
                "surfaceBright", "surface", "surfaceBright", 0, "overBackground"),
            card: halftone([["surface", 0]], 1, 0, 2.0444711538461537, 0, 1,
                "background", "surfaceBright", "surfaceBright", 0, "overBackground"),
            chip: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0, "overBackground"),
            pane: halftone([["surface", 0]], 1, 0, 2.0048076923076925, 0, 1,
                "surfaceBright", "surface", "surfaceBright", 0, "overBackground"),
            common: halftone([["surface", 0]], 1, 0, 2.0444711538461537, 0, 1,
                "background", "surfaceBright", "surfaceBright", 0, "overBackground"),
            focus: halftone([["surfaceBright", 0]], 1, 0, 2.048076923076923, 0, 1,
                "surfaceVariant", "surfaceContainerLowest", "surfaceBright", 0,
                "overBackground"),
            primary: halftone([["primary", 0]], 1, 0, 2, 0, 1,
                "primaryFixed", "primary", "primary", 0, "overPrimary"),
            primaryFocus: halftone([["overBackground", 0]], 1, 0,
                1.9963942307692308, 0, 1,
                "primary", "primaryFixed", "overBackground", 0, "overPrimary"),
            internalbg: halftone([["background", 0]], 1, 0, 2, 0, 1,
                "background", "surface", "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "retro",
        name: "Retro",
        kanji: "昔",
        description: "Preset Retro de Ambxst: papel cálido con trama halftone, marco cuadrado de 4 px, barra inferior contenida, dock integrado al inicio, sombra dura y tipografía monoespaciada.",
        palette: null,
        colors: RETRO_COLORS,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.5, blur: 0, offsetX: 1, offsetY: 1, color: "#1B1710" },
        fonts: {
            kind: "mono",
            family: "Terminus",
            serif: "Terminus",
            jp: "Noto Sans CJK JP",
            mono: "Terminus",
            size: 12
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 4, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "bottom",
            transparent: false
        },
        dock: { variant: "integrated", margin: 4, spacing: 4, position: "left" },
        // Recetas de assets/presets/Retro/theme.json. R=0 apaga radios y
        // cuñas; el marco de 4 px sólo reserva y enmarca la banda inferior.
        surfaces: {
            bg: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "surfaceBright", "surface", "outline", 1, "overBackground"),
            popup: halftone([["background", 0], ["overSurfaceVariant", 1]], 1,
                2.0494186046511627, 2.0100532945736433, 0, 1,
                "surfaceBright", "surfaceDim", "surfaceTint", 1, "overBackground"),
            bar: halftone([["surfaceBright", 0]], 1, 2, 2, 0, 1,
                "surfaceBright", "surfaceDim", "surfaceTint", 1, "overBackground"),
            dock: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "surfaceBright", "surface", "outline", 1, "overBackground"),
            rail: linear([["outlineVariant", 0]], 1, 0, "surfaceTint", 1,
                "overBackground"),
            card: halftone([["surface", 0]], 1, 2.003391472868217, 2, 0, 1,
                "background", "surface", "surfaceTint", 1, "overBackground"),
            chip: halftone([["surfaceBright", 0]], 1, 2.040334302325581, 2, 0, 1,
                "surfaceBright", "surface", "outline", 1, "overBackground"),
            pane: linear([["outlineVariant", 0]], 1, 0, "surfaceTint", 1,
                "overBackground"),
            common: halftone([["surface", 0]], 1, 2.003391472868217, 2, 0, 1,
                "background", "surface", "surfaceTint", 1, "overBackground"),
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
        id: "lithic",
        name: "Lithic",
        kanji: "石",
        description: "Lenguaje Lithic de Ryoku: papel cálido, tinta, un solo acento oro y minerales de estado; cortes a 45° por parte (3/4/8/14), dither fino, hairline vein de 1 px y cromo plano sin sombra.",
        palette: null,
        colors: LITHIC_COLORS,
        roundness: 0,
        corners: "cut",
        chamfer: 8,
        screenCorners: false,
        // Tabla de partes de docs/lithic/style.json: en Lithic el valor es el
        // corte en px (pulsado entre paréntesis en la documentación de Ryoku).
        corner: {
            badge: 3, button: 4, iconButton: 3, chip: 3, chipOn: 3,
            field: 4, search: 8, segmentTrack: 4, segment: 4, segmentOn: 4,
            switchTrack: 4, switchKnob: 3, slider: 4, row: 8, rowHover: 8,
            rowInner: 3, card: 8, tile: 8, pane: 14, menu: 14, menuItem: 4,
            menuItemEdge: 8, dialog: 14, drawer: 14, snackbar: 8, tooltip: 4,
            toolbar: 10, fab: 8, tab: 4, progress: 3, splitInner: 3,
            bar: 8, dock: 8, panel: 14, popover: 8
        },
        // Tabla de sombras de Ryoku: [0, 0, 0] para el cromo. Kabuto hereda
        // así el papel plano sin blur (las sombras manuales de sidebar y
        // notificación quedan fuera del perfil).
        shadows: { opacity: 0, blur: 0, offsetX: 0, offsetY: 0, color: "#1B1813" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 8, spacing: 4, position: "bottom" },
        surfaces: {
            bg: halftone([["surface", 0]], 1, 0.8, 1.3, 0, 1,
                "outlineVariant", "background", "outlineVariant", 0, "fgSurface"),
            popup: solid("surfaceContainerLowest", 1, "outlineVariant", 1),
            bar: solid("surfaceContainerLow", 1, "outlineVariant", 1),
            dock: solid("surfaceContainerLow", 1, "outlineVariant", 1),
            rail: halftone([["surfaceContainerLow", 0]], 1, 0.7, 1.1, 0, 1,
                "outlineVariant", "surfaceContainerLow", "outlineVariant", 1,
                "fgSurface"),
            card: halftone([["surfaceContainerLowest", 0]], 1, 0.7, 1.2, 0, 1,
                "outlineVariant", "surfaceContainerLowest", "outlineVariant", 1,
                "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: linear([["surfaceContainerLowest", 0], ["surfaceContainerLow", 1]], 1, 0,
                "outlineVariant", 1, "fgSurface"),
            common: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface"),
            focus: solid("surfaceContainerHigh", 1, "outline", 1, "fgSurface"),
            primary: solid("primary", 1, "goldInk", 1, "onGold"),
            primaryFocus: solid("primary", 1, "outline", 1, "onGold"),
            internalbg: halftone([["surfaceContainerLow", 0]], 1, 0.6, 1.0, 0, 1,
                "outlineVariant", "surfaceContainerLow", "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "material",
        name: "Material",
        kanji: "材",
        description: "Lenguaje Material de Ryoku: M3 Expressive tonal y dinámico, planos por tono sin contornos, píldora en barra/botones, esquinas por parte (4/8/12/16/28) y muelles visuales.",
        palette: null,
        colors: null,
        roundness: 24,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        // Tabla de partes de docs/material/style.json (999 = píldora).
        corner: {
            badge: 999, button: 999, iconButton: 999, chip: 12, chipOn: 999,
            field: 4, search: 999, segmentTrack: 999, segment: 8, segmentOn: 999,
            switchTrack: 999, switchKnob: 999, slider: 8, row: 16, rowHover: 12,
            rowInner: 4, card: 12, tile: 12, pane: 16, menu: 16, menuItem: 4,
            menuItemEdge: 12, dialog: 28, drawer: 16, snackbar: 4, tooltip: 4,
            toolbar: 999, fab: 16, tab: 0, progress: 999, splitInner: 4,
            bar: 999, dock: 999, panel: 28, popover: 16
        },
        // Conversión de corte libre a radio: [corte máximo, radio].
        steps: [[3, 4], [5, 8], [8, 12], [12, 16], [999, 28]],
        shadows: { opacity: 0.30, blur: 0.55, offsetX: 0, offsetY: 2, color: "#000000" },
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
            frameThickness: 0, showBorder: false, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        // Material de Ryoku separa por tono: planos sólidos, sin líneas ni
        // halftone; la elevación se reserva a lo flotante (shadows).
        surfaces: {
            bg: solid("surface", 1, "outlineVariant", 0, "fgSurface"),
            popup: solid("surfaceContainerHigh", 1, "outlineVariant", 0, "fgSurface"),
            bar: solid("surfaceContainer", 1, "outlineVariant", 0, "fgSurface"),
            dock: solid("surfaceContainerHigh", 1, "outlineVariant", 0, "fgSurface"),
            rail: solid("surfaceContainerLow", 1, "outlineVariant", 0, "fgSurface"),
            card: solid("surfaceContainer", 1, "outlineVariant", 0, "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 0, "fgSurface"),
            pane: solid("surfaceContainerLow", 1, "outlineVariant", 0, "fgSurface"),
            common: solid("surfaceContainer", 1, "outlineVariant", 0, "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "outlineVariant", 0,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: solid("primary", 1, "primary", 0, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 1, "outlineVariant", 0,
                "fgSurface")
        }
    },
    {
        id: "adwaita",
        name: "Adwaita",
        kanji: "藍",
        description: "Lenguaje Adwaita de Ryoku/libadwaita: ventana #FAFAFB, barra lateral #EBEBED, tarjetas blancas, bordes tenues de 1 px, azul sobrio, filas internas rectas y sombra muy suave.",
        palette: null,
        colors: ADWAITA_COLORS,
        roundness: 12,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        // Tabla de partes de docs/adwaita/style.json (999 = píldora).
        corner: {
            badge: 999, button: 9, iconButton: 9, chip: 999, chipOn: 999,
            field: 9, search: 9, segmentTrack: 9, segment: 6, segmentOn: 6,
            switchTrack: 999, switchKnob: 999, slider: 999, row: 12,
            rowHover: 12, rowInner: 0, card: 12, tile: 12, pane: 0,
            menu: 15, menuItem: 9, menuItemEdge: 9, dialog: 15, drawer: 15,
            snackbar: 999, tooltip: 9, toolbar: 15, fab: 9, tab: 9,
            progress: 999, splitInner: 0, bar: 15, dock: 12, panel: 15,
            popover: 15
        },
        steps: [[3, 6], [5, 9], [8, 12], [999, 18]],
        shadows: { opacity: 0.20, blur: 0.55, offsetX: 0, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 15
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        // Adwaita separa por tonos grises/washes y un borde de sombra muy
        // tenue; sin contornos fuertes, todo sólido.
        surfaces: {
            bg: solid("background", 1, "outlineVariant", 0, "fgSurface"),
            popup: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface"),
            bar: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface"),
            dock: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface"),
            rail: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            card: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface"),
            common: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface"),
            focus: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: solid("primary", 1, "outlineVariant", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "fluent",
        name: "Fluent",
        kanji: "流",
        description: "Lenguaje Fluent de Ryoku/WinUI: Mica oscuro por capas planas (#1B1B1B/#202020/#2B2B2B/#333333), contorno de 1 px, radios 4/8, acento azul cielo y sombra sólo en flotantes.",
        palette: null,
        colors: FLUENT_COLORS,
        roundness: 8,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        // Tabla de partes de docs/fluent/style.json (999 = píldora sólo en
        // switch, asa, radio y badge; el resto 4 u 8).
        corner: {
            badge: 999, button: 4, iconButton: 4, chip: 4, chipOn: 4,
            field: 4, search: 4, segmentTrack: 4, segment: 4, segmentOn: 4,
            switchTrack: 999, switchKnob: 999, slider: 2, row: 4, rowHover: 4,
            rowInner: 4, card: 4, tile: 4, pane: 8, menu: 8, menuItem: 4,
            menuItemEdge: 4, dialog: 8, drawer: 8, snackbar: 8, tooltip: 4,
            toolbar: 8, fab: 4, tab: 4, progress: 2, splitInner: 0,
            bar: 8, dock: 8, panel: 8, popover: 8
        },
        steps: [[5, 4], [999, 8]],
        shadows: { opacity: 0.28, blur: 0.75, offsetX: 0, offsetY: 4, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 8, spacing: 4, position: "bottom" },
        // Fluent de Ryoku usa capas Mica sólidas y contorno de 1 px, sin
        // degradados ni blur obligatorio; la elevación queda en flotantes.
        surfaces: {
            bg: solid("background", 1, "outlineVariant", 0, "fgSurface"),
            popup: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            bar: solid("surface", 1, "outlineVariant", 1, "fgSurface"),
            dock: solid("surface", 1, "outlineVariant", 1, "fgSurface"),
            rail: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            card: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            chip: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            pane: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            common: solid("surface", 1, "outlineVariant", 1, "fgSurface"),
            focus: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 0, "fgPrimary"),
            primaryFocus: solid("primary", 1, "outlineVariant", 1, "fgPrimary"),
            internalbg: solid("surfaceContainer", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "neon",
        name: "Neón",
        kanji: "電",
        description: "Neón: cyberpunk oscuro en violeta, cian y magenta, con degradados luminosos, bordes de acento y sombra violácea.",
        palette: null,
        colors: NEON_COLORS,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.55, blur: 0.7, offsetX: 0, offsetY: 3, color: "#8A2BFF" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        // Electricidad cian/violeta/magenta sobre paneles nocturnos.
        surfaces: {
            bg: radial([["neonVioletDeep", 0], ["neonPanel", 0.45],
                ["neonDeep", 1]], 1, 0.25, 0.1, "neonBorderViolet", 0,
                "fgSurface"),
            popup: linear([["neonPanelHigh", 0], ["neonPanel", 0.55],
                ["neonIndigo", 1]], 0.96, 25, "neonCyan", 1, "fgSurface"),
            bar: linear([["neonDeep", 0], ["neonPanel", 0.5],
                ["neonPanelHigh", 1]], 0.94, 0, "neonCyan", 1, "fgSurface"),
            dock: radial([["neonPanelHigh", 0], ["neonVioletDeep", 0.55],
                ["neonDeep", 1]], 0.93, 0.5, 0.2, "neonMagenta", 1,
                "fgSurface"),
            rail: linear([["neonPanel", 0], ["neonPanelHigh", 1]], 0.92, 90,
                "neonViolet", 1, "fgSurface"),
            card: linear([["neonPanel", 0], ["neonPanelHigh", 0.55],
                ["neonVioletDeep", 1]], 0.98, 35, "neonViolet", 1,
                "fgSurface"),
            chip: linear([["neonPanelHigh", 0], ["neonPanel", 1]], 0.95, 0,
                "neonCyan", 1, "fgSurface"),
            pane: linear([["neonVioletDeep", 0], ["neonPanel", 1]], 0.94, 90,
                "neonViolet", 1, "fgSurface"),
            common: linear([["neonPanel", 0], ["neonIndigo", 1]], 0.97, 20,
                "neonCyan", 1, "fgSurface"),
            focus: linear([["neonFocusTop", 0], ["neonFocusBottom", 1]], 0.98,
                90, "neonCyan", 1, "fgSurface"),
            primary: linear([["neonCyan", 0], ["neonViolet", 0.55],
                ["neonMagenta", 1]], 1, 60, "neonBorderCyan", 1, "neonInk"),
            primaryFocus: radial([["neonMagenta", 0], ["neonViolet", 0.6],
                ["neonCyan", 1]], 1, 0.35, 0.15, "neonBorderMagenta", 1,
                "neonInk"),
            internalbg: linear([["neonIndigo", 0], ["neonVioletDeep", 1]],
                0.95, 0, "neonViolet", 1, "fgSurface")
        }
    },
    {
        id: "aurora",
        name: "Aurora",
        kanji: "極",
        description: "Aurora: noche azul-verdosa con auroras radiales cian, violeta y verde, superficies de cristal translúcidas y sombra suave.",
        palette: null,
        colors: AURORA_COLORS,
        roundness: 20,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.35, blur: 0.9, offsetX: 0, offsetY: 4, color: "#02080F" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 15
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 6, position: "bottom" },
        // Cristales translúcidos (opacidad < 1) con brillos aurora.
        surfaces: {
            bg: radial([["auroraTealDeep", 0], ["auroraMid", 0.45],
                ["auroraVioletDeep", 0.75], ["auroraNight", 1]], 0.78, 0.28,
                0.12, "auroraBorderTeal", 0, "auroraText"),
            popup: linear([["auroraDeep", 0], ["auroraMid", 0.5],
                ["auroraTealDeep", 1]], 0.88, 30, "auroraBorderTeal", 1,
                "auroraText"),
            bar: radial([["auroraGlowTeal", 0], ["auroraMid", 0.55],
                ["auroraDeep", 1]], 0.72, 0.5, 0, "auroraBorderTeal", 1,
                "auroraText"),
            dock: linear([["auroraDeep", 0], ["auroraGlass", 0.55],
                ["auroraVioletDeep", 1]], 0.76, 15, "auroraBorderViolet", 1,
                "auroraText"),
            rail: linear([["auroraMid", 0], ["auroraVioletDeep", 1]], 0.68,
                90, "auroraBorderViolet", 1, "auroraText"),
            card: linear([["auroraGlass", 0], ["auroraMid", 0.6],
                ["auroraDeep", 1]], 0.82, 25, "auroraBorderTeal", 1,
                "auroraText"),
            chip: linear([["auroraMid", 0], ["auroraGlass", 1]], 0.74, 0,
                "auroraBorderViolet", 1, "auroraText"),
            pane: radial([["auroraGlowViolet", 0], ["auroraMid", 0.6],
                ["auroraDeep", 1]], 0.7, 0.7, 0.2, "auroraBorderViolet", 1,
                "auroraText"),
            common: linear([["auroraDeep", 0], ["auroraMid", 1]], 0.8, 90,
                "auroraBorderTeal", 1, "auroraText"),
            focus: linear([["auroraFocusTop", 0], ["auroraFocusEnd", 1]],
                0.84, 90, "auroraBorderTeal", 1, "auroraText"),
            primary: linear([["auroraTealBright", 0], ["auroraCyan", 0.5],
                ["auroraViolet", 1]], 0.9, 60, "auroraText", 1, "auroraInk"),
            primaryFocus: radial([["auroraViolet", 0], ["auroraCyan", 0.55],
                ["auroraTealBright", 1]], 0.9, 0.35, 0.2, "auroraText", 1,
                "auroraInk"),
            internalbg: radial([["auroraDeep", 0], ["auroraGlass", 0.6],
                ["auroraNight", 1]], 0.62, 0.5, 0.5, "auroraBorderViolet", 1,
                "auroraText")
        }
    },
    {
        id: "nord",
        name: "Nord",
        kanji: "北",
        description: "Nord: paleta fría azul-grisácea fija, superficies sólidas y lineales sobrias, radio de 12 px y tipografía sans serena.",
        palette: null,
        colors: NORD_COLORS,
        roundness: 12,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.24, blur: 0.4, offsetX: 0, offsetY: 2, color: "#1B1F27" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 8, spacing: 6, position: "bottom" },
        // Sobriedad Polar Night: tonos planos y gradientes lineales suaves.
        surfaces: {
            bg: solid("background", 1, "outlineVariant", 0, "fgSurface"),
            popup: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]],
                1, 90, "outlineVariant", 1, "fgSurface"),
            bar: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            dock: solid("surfaceContainer", 1, "outlineVariant", 1,
                "fgSurface"),
            rail: solid("surfaceContainerLow", 1, "outlineVariant", 0,
                "fgSurface"),
            card: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 1]], 1, 0, "outlineVariant", 1,
                "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: solid("surfaceContainerLow", 1, "outlineVariant", 0,
                "fgSurface"),
            common: solid("surfaceContainer", 1, "outlineVariant", 1,
                "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "outline", 1,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: linear([["nordFrost", 0], ["nordAuroraGreen", 1]],
                1, 90, "primary", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "tokyo-night",
        name: "Tokyo Night",
        kanji: "夜",
        description: "Tokyo Night: azul índigo profundo con acentos azul, violeta y cian, degradados nocturnos y esquinas de 12 px.",
        palette: null,
        colors: TOKYO_NIGHT_COLORS,
        roundness: 12,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.42, blur: 0.65, offsetX: 0, offsetY: 6, color: "#0D1020" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 6, position: "bottom" },
        // Neones nocturnos de Tokio sobre índigo profundo.
        surfaces: {
            bg: radial([["tokyoDeep", 0], ["background", 0.55],
                ["tokyoIndigo", 1]], 1, 0.5, 0, "outlineVariant", 0,
                "fgSurface"),
            popup: linear([["surfaceContainer", 0], ["tokyoIndigo", 1]], 1,
                90, "tokyoCyan", 1, "fgSurface"),
            bar: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]],
                1, 0, "tokyoBlue", 1, "fgSurface"),
            dock: linear([["surfaceContainerHigh", 0], ["tokyoIndigo", 1]], 1,
                90, "tokyoPurple", 1, "fgSurface"),
            rail: linear([["tokyoIndigo", 0], ["surfaceContainer", 1]], 1, 0,
                "tokyoBlue", 1, "fgSurface"),
            card: linear([["surfaceContainerLow", 0], ["surfaceContainer", 1]],
                1, 25, "outlineVariant", 1, "fgSurface"),
            chip: linear([["surfaceContainerHigh", 0], ["surfaceContainer", 1]],
                1, 0, "outlineVariant", 1, "fgSurface"),
            pane: linear([["tokyoDeep", 0], ["surfaceContainer", 1]], 1, 90,
                "tokyoPurple", 1, "fgSurface"),
            common: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]],
                1, 90, "outlineVariant", 1, "fgSurface"),
            focus: linear([["tokyoBlueDeep", 0], ["surfaceContainerHighest", 1]],
                1, 90, "tokyoCyan", 1, "fgSurface"),
            primary: linear([["tokyoBlue", 0], ["tokyoCyan", 1]], 1, 60,
                "tokyoCyan", 1, "tokyoInk"),
            primaryFocus: linear([["tokyoPurple", 0], ["tokyoBlue", 1]], 1, 60,
                "tokyoCyan", 1, "tokyoInk"),
            internalbg: linear([["tokyoDeep", 0], ["surfaceContainerLow", 1]],
                1, 0, "outlineVariant", 1, "fgSurface")
        }
    },
    {
        id: "gruvbox",
        name: "Gruvbox",
        kanji: "木",
        description: "Gruvbox: paleta cálida oscura fija de marrón, crema, verde, amarillo y naranja, con superficies sólidas y lineales de radio 8.",
        palette: null,
        colors: GRUVBOX_COLORS,
        roundness: 8,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.35, blur: 0.25, offsetX: 0, offsetY: 3, color: "#1D2021" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "default", margin: 4, spacing: 4, position: "bottom" },
        // Maderas cálidas, crema y acentos mostaza/naranja.
        surfaces: {
            bg: linear([["gruvboxDeep", 0], ["gruvboxBg", 0.55],
                ["gruvboxMedium", 1]], 1, 0, "outlineVariant", 0, "fgSurface"),
            popup: solid("gruvboxPanel", 1, "outlineVariant", 1, "fgSurface"),
            bar: solid("gruvboxMedium", 1, "outlineVariant", 1, "fgSurface"),
            dock: solid("gruvboxMedium", 1, "outlineVariant", 1, "fgSurface"),
            rail: solid("gruvboxPanel", 1, "outlineVariant", 1, "fgSurface"),
            card: linear([["gruvboxPanel", 0], ["gruvboxMedium", 1]], 1, 90,
                "outlineVariant", 1, "fgSurface"),
            chip: solid("gruvboxLight", 1, "outlineVariant", 1, "fgSurface"),
            pane: linear([["gruvboxDeep", 0], ["gruvboxPanel", 1]], 1, 0,
                "outlineVariant", 1, "fgSurface"),
            common: solid("gruvboxPanel", 1, "outlineVariant", 1, "fgSurface"),
            focus: solid("gruvboxFocus", 1, "outline", 1, "fgSurface"),
            primary: linear([["gruvboxYellow", 0], ["gruvboxOrange", 1]], 1,
                90, "gruvboxCream", 1, "gruvboxInk"),
            primaryFocus: linear([["gruvboxOrange", 0], ["gruvboxYellow", 1]],
                1, 90, "gruvboxCream", 1, "gruvboxInk"),
            internalbg: solid("gruvboxDeep", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "brutalist",
        name: "Brutalista",
        kanji: "塊",
        description: "Brutalista: alto contraste neo-brutalista, radio 0, bloques pastel con tinta, bordes de 2 px y sombra dura sin desenfoque.",
        palette: null,
        colors: BRUTALIST_COLORS,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 1, blur: 0, offsetX: 4, offsetY: 4, color: "#111111" },
        fonts: {
            kind: "mono",
            family: "Noto Sans Mono",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "default", margin: 4, spacing: 8, position: "bottom" },
        // Bloques planos pastel/tinta con contorno negro de 2 px.
        surfaces: {
            bg: solid("brutalistCream", 1, "brutalistInk", 2, "brutalistInk"),
            popup: solid("brutalistWhite", 1, "brutalistInk", 2, "brutalistInk"),
            bar: solid("brutalistYellow", 1, "brutalistInk", 2, "brutalistInk"),
            dock: solid("brutalistCyan", 1, "brutalistInk", 2, "brutalistInk"),
            rail: solid("brutalistPink", 1, "brutalistInk", 2, "brutalistInk"),
            card: solid("brutalistWhite", 1, "brutalistInk", 2, "brutalistInk"),
            chip: solid("brutalistLavender", 1, "brutalistInk", 2,
                "brutalistInk"),
            pane: solid("brutalistGreen", 1, "brutalistInk", 2, "brutalistInk"),
            common: solid("brutalistPaper", 1, "brutalistInk", 2,
                "brutalistInk"),
            focus: solid("brutalistOrange", 1, "brutalistInk", 2,
                "brutalistInk"),
            primary: solid("brutalistInk", 1, "brutalistInk", 2,
                "brutalistCream"),
            primaryFocus: solid("brutalistPink", 1, "brutalistInk", 2,
                "brutalistInk"),
            internalbg: solid("surfaceContainerLow", 1, "brutalistInk", 2,
                "brutalistInk")
        }
    },
    {
        id: "recore",
        name: "ReCore",
        kanji: "核",
        description: "ReCore: terminal retroinspirado en REPLACED con paneles rectos, señal naranja sobre negro cálido, dither fino, tipografía Pixel Operator y barra/dock en banda bezel.",
        palette: null,
        colors: RECORE_COLORS,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.55, blur: 0, offsetX: 2, offsetY: 2, color: "#050605" },
        fonts: {
            kind: "mono",
            family: "Pixel Operator",
            serif: "Pixel Operator",
            jp: "Noto Sans CJK JP",
            mono: "Pixel Operator Mono",
            size: 14
        },
        bar: {
            shape: "bezel", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "bezel", margin: 4, spacing: 4, position: "bottom" },
        // Terminal ReCore fiel a ReCord: superficies planas de sus tokens
        // reales (rail/ink, panel, raised, field, hover/active), líneas de
        // 1 px, popup con lineHot (señal al 34 % sobre panel), sin dither ni
        // lavados verdes inventados. El fondo conserva un radial cálido muy
        // sutil (panel -> rail -> void) como el de 04-shell.css.
        surfaces: {
            bg: radial([["panel", 0], ["rail", 0.55], ["void", 1]], 1,
                0.74, 0, "line", 0, "text"),
            popup: solid("tooltip", 1, "lineHot", 1, "text"),
            bar: solid("panel", 1, "line", 1, "text"),
            dock: solid("panel", 1, "line", 1, "text"),
            rail: solid("rail", 1, "line", 1, "text"),
            card: solid("panel", 1, "line", 1, "text"),
            chip: solid("raised", 1, "line", 1, "text"),
            pane: solid("panel", 1, "line", 1, "text"),
            common: solid("sidebar", 1, "line", 1, "text"),
            focus: solid("active", 1, "accent", 1, "text"),
            primary: solid("accent", 1, "accent_hover", 1, "on_accent"),
            primaryFocus: solid("accent_hover", 1, "accent", 1, "on_accent"),
            internalbg: solid("field", 1, "line", 1, "text")
        }
    },
    {
        id: "recore-paper",
        name: "ReCore Paper",
        kanji: "紙",
        description: "ReCore Paper: variante clara del terminal ReCore sobre papel cálido, señal naranja, paneles rectos con línea ámbar, tipografía Pixel Operator y banda bezel.",
        palette: null,
        colors: RECORE_LIGHT_COLORS,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.55, blur: 0, offsetX: 2, offsetY: 2, color: "#2a1d14" },
        fonts: {
            kind: "mono",
            family: "Pixel Operator",
            serif: "Pixel Operator",
            jp: "Noto Sans CJK JP",
            mono: "Pixel Operator Mono",
            size: 14
        },
        bar: {
            shape: "bezel", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "bezel", margin: 4, spacing: 4, position: "bottom" },
        // Papel ReCore fiel a ReCord (RECORE_LIGHT): superficies planas de
        // papel/panel/raised/field, líneas de 1 px, popup con lineHot ámbar,
        // sin dither ni lavados teal. El fondo mantiene el radial suave
        // rail -> sidebar sobre papel cálido.
        surfaces: {
            bg: radial([["rail", 0], ["sidebar", 1]], 1, 0.5, 0,
                "line", 0, "text"),
            popup: solid("tooltip", 1, "lineHot", 1, "text"),
            bar: solid("panel", 1, "line", 1, "text"),
            dock: solid("panel", 1, "line", 1, "text"),
            rail: solid("rail", 1, "line", 1, "text"),
            card: solid("panel", 1, "line", 1, "text"),
            chip: solid("raised", 1, "line", 1, "text"),
            pane: solid("panel", 1, "line", 1, "text"),
            common: solid("sidebar", 1, "line", 1, "text"),
            focus: solid("active", 1, "accent", 1, "text"),
            primary: solid("accent", 1, "accent_hover", 1, "on_accent"),
            primaryFocus: solid("accent", 1, "accent_hover", 1, "on_accent"),
            internalbg: solid("field", 1, "line", 1, "text")
        }
    },
    {
        id: "nothing",
        name: "Nothing",
        kanji: "無",
        description: "Nothing: inspirado en Nothing Phone y Nothing OS, negro OLED y blanco de alto contraste, trama de puntos matrix, acento rojo, tipografía mono y superficies redondeadas de 24 px.",
        palette: null,
        colors: NOTHING_COLORS,
        roundness: 24,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.42, blur: 0.12, offsetX: 0, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "mono",
            family: "Noto Sans Mono",
            serif: "Noto Sans Mono",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 8, spacing: 2, position: "bottom" },
        // Monocromo industrial: fondo, barra, dock y tarjetas con trama de
        // puntos matrix; el rojo de la casa queda reservado a la selección.
        surfaces: {
            bg: halftone([["nothingPanel", 0]], 1, 1.1, 2.2, 0, 1,
                "nothingDot", "nothingPanel", "nothingGrid", 0, "fgSurface"),
            popup: solid("nothingPanelHigh", 1, "nothingGrid", 1, "fgSurface"),
            bar: halftone([["nothingPanel", 0]], 1, 1, 2, 0, 1,
                "nothingDotSoft", "nothingPanel", "nothingGrid", 1,
                "fgSurface"),
            dock: halftone([["nothingPanelHigh", 0]], 1, 0.9, 1.8, 0, 1,
                "nothingDot", "nothingPanelHigh", "nothingGrid", 1,
                "fgSurface"),
            rail: solid("surfaceContainerLow", 1, "outlineVariant", 0,
                "fgSurface"),
            card: halftone([["nothingPanelHigh", 0]], 1, 0.9, 2, 0, 1,
                "nothingGrid", "nothingPanelHigh", "nothingGrid", 1,
                "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface"),
            common: solid("nothingPanel", 1, "outlineVariant", 1,
                "fgSurface"),
            focus: halftone([["nothingPanelHigh", 0]], 1, 1, 2, 0, 1,
                "nothingDot", "surfaceContainerHigh", "primary", 1,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: linear([["primary", 0], ["nothingRedDeep", 1]],
                1, 90, "primary", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLowest", 1, "outlineVariant",
                1, "fgSurface")
        }
    },
    {
        id: "waybar",
        name: "Waybar",
        kanji: "枠",
        description: "Waybar: inspirado en barras modulares de Wayland, grafito plano con módulos de 1 px sin sombra, acentos lima, cian y ámbar, tipografía monoespaciada y dock en píldora.",
        palette: null,
        colors: WAYBAR_COLORS,
        roundness: 12,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0, blur: 0.2, offsetX: 0, offsetY: 1, color: "#000000" },
        fonts: {
            kind: "mono",
            family: "Noto Sans Mono",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 12
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: true
        },
        dock: { variant: "pill", margin: 6, spacing: 4, position: "bottom" },
        // Módulos planos con contorno de 1 px: nada de sombras ni cristales.
        surfaces: {
            bg: solid("waybarBg", 1, "waybarBorder", 0, "fgSurface"),
            popup: linear([["waybarPanel", 0], ["waybarPanelHigh", 1]], 1,
                90, "waybarLime", 1, "fgSurface"),
            bar: solid("waybarPanel", 1, "waybarBorder", 1, "fgSurface"),
            dock: solid("waybarPanel", 1, "waybarBorder", 1, "fgSurface"),
            rail: solid("waybarPanelDeep", 1, "waybarBorder", 1, "fgSurface"),
            card: solid("waybarPanel", 1, "waybarBorder", 1, "fgSurface"),
            chip: solid("waybarPanelHigh", 1, "waybarBorder", 1, "fgSurface"),
            pane: solid("waybarPanelDeep", 1, "waybarBorder", 1, "fgSurface"),
            common: solid("waybarBg", 1, "waybarBorder", 1, "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "waybarLime", 1,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: linear([["primary", 0], ["secondary", 1]], 1, 90,
                "secondary", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLowest", 1, "waybarBorder", 1,
                "fgSurface")
        }
    },
    {
        id: "dashboard",
        name: "Tablero",
        kanji: "盤",
        description: "Tablero: inspirado en shells de widgets como Eww y AGS, ciruela profundo con tarjetas de 24 px, superficies translúcidas, sombra difusa y acentos coral, menta y lavanda.",
        palette: null,
        colors: DASHBOARD_COLORS,
        roundness: 24,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.38, blur: 0.85, offsetX: 0, offsetY: 5, color: "#0E0A15" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 10, spacing: 8, position: "bottom" },
        // Tarjetas de widget con degradados suaves y cristal translúcido.
        surfaces: {
            bg: radial([["dashboardDeep", 0], ["dashboardBg", 0.55],
                ["dashboardPlumHigh", 1]], 1, 0.32, 0.12, "outlineVariant", 0,
                "fgSurface"),
            popup: linear([["dashboardCard", 0], ["surfaceContainerHigh", 1]],
                0.96, 90, "primary", 1, "fgSurface"),
            bar: linear([["dashboardPlum", 0], ["dashboardPlumHigh", 1]],
                0.94, 0, "outlineVariant", 1, "fgSurface"),
            dock: radial([["surfaceContainerHigh", 0], ["dashboardPlum", 1]],
                0.92, 0.5, 0.2, "secondary", 1, "fgSurface"),
            rail: linear([["dashboardCard", 0], ["dashboardPlumHigh", 1]],
                0.9, 90, "outlineVariant", 1, "fgSurface"),
            card: linear([["dashboardCard", 0], ["surfaceContainerHigh", 1]],
                0.95, 25, "tertiary", 1, "fgSurface"),
            chip: linear([["surfaceContainerHigh", 0], ["dashboardCard", 1]],
                0.96, 0, "secondary", 1, "fgSurface"),
            pane: linear([["dashboardPlum", 0], ["dashboardCard", 1]], 0.94,
                90, "tertiary", 1, "fgSurface"),
            common: linear([["dashboardCard", 0], ["dashboardPlum", 1]],
                0.96, 90, "outlineVariant", 1, "fgSurface"),
            focus: linear([["dashboardLavenderDeep", 0],
                ["surfaceContainerHighest", 1]], 0.98, 90, "primary", 1,
                "fgSurface"),
            primary: linear([["primary", 0], ["tertiary", 1]], 1, 60,
                "primary", 1, "fgPrimary"),
            primaryFocus: radial([["secondary", 0], ["primary", 1]], 1, 0.35,
                0.2, "fgSurface", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 0.95, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "breeze",
        name: "Breeze",
        kanji: "風",
        description: "Breeze: inspirado en KDE Plasma Breeze, gris azulado sobrio con paneles de degradado tenue, bordes finos, radio de 14 px y acentos azul cielo, verde y naranja.",
        palette: null,
        colors: BREEZE_COLORS,
        roundness: 14,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.28, blur: 0.6, offsetX: 0, offsetY: 3, color: "#0B0D0E" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 4, position: "bottom" },
        // Paneles Breeze: gris azulado con brillo lineal muy leve, bordes de
        // 1 px y controles azul cielo.
        surfaces: {
            bg: linear([["breezePanelDeep", 0], ["breezeBg", 0.55],
                ["breezePanel", 1]], 1, 90, "outlineVariant", 0, "fgSurface"),
            popup: linear([["breezePanel", 0], ["breezePanelHigh", 1]], 0.98,
                90, "breezeBlue", 1, "fgSurface"),
            bar: linear([["breezePanel", 0], ["breezePanelHigh", 1]], 0.96,
                0, "breezeBorder", 1, "fgSurface"),
            dock: linear([["breezePanelHigh", 0], ["breezePanel", 1]], 0.96,
                90, "breezeBorder", 1, "fgSurface"),
            rail: solid("breezePanelLow", 1, "outlineVariant", 0, "fgSurface"),
            card: linear([["breezePanelLow", 0], ["breezePanel", 1]], 1, 0,
                "outlineVariant", 1, "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: linear([["breezePanelLow", 0], ["breezeBg", 1]], 1, 90,
                "outlineVariant", 0, "fgSurface"),
            common: linear([["breezePanel", 0], ["breezePanelLow", 1]], 1, 90,
                "outlineVariant", 1, "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "breezeBlue", 1,
                "fgSurface"),
            primary: solid("breezeBlue", 1, "breezeBlue", 1, "fgPrimary"),
            primaryFocus: linear([["secondary", 0], ["primary", 1]], 1, 90,
                "breezeBlue", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "comic",
        name: "Cómic",
        kanji: "画",
        description: "Cómic: tinta y trama Ben-Day con zona limpia arriba a la izquierda y puntos que crecen hacia abajo a la derecha, sobre la paleta activa.",
        palette: null,
        colors: null,
        roundness: 12,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        // Sombra dura de viñeta, sin difuminado, desplazada como el entintado.
        shadows: { opacity: 0.9, blur: 0, offsetX: 2, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Trama a 45° con ángulo 225°: la proyección crece desde la esquina
        // inferior derecha (puntos al máximo) hasta la superior izquierda,
        // donde la zona limpia (end < 1) se queda sin puntos. Los puntos
        // pasan del máximo al mínimo entre ambos extremos, como el shader
        // Cómic de Caparazon Shell con su zona limpia de énfasis.
        surfaces: {
            bg: halftone([["surfaceContainerLow", 0]], 1, 0, 2.2, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 2, "fgSurface", 225),
            popup: halftone([["surfaceContainer", 0]], 1, 0, 2.2, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainer",
                "fgSurface", 2, "fgSurface", 225),
            bar: halftone([["surfaceContainer", 0]], 1, 0, 1.8, 0, 0.72,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 2, "fgSurface", 225),
            dock: halftone([["surfaceContainer", 0]], 1, 0, 2, 0, 0.72,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 2, "fgSurface", 225),
            rail: halftone([["surfaceContainerLow", 0]], 1, 0, 2, 0, 0.7,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 1, "fgSurface", 225),
            card: halftone([["surfaceContainerLow", 0]], 1, 0, 2.2, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 2, "fgSurface", 225),
            chip: halftone([["surfaceContainer", 0]], 1, 0, 1.8, 0, 0.72,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 1, "fgSurface", 225),
            pane: halftone([["surfaceContainerLow", 0]], 1, 0, 2.1, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 1, "fgSurface", 225),
            common: halftone([["surfaceContainer", 0]], 1, 0, 2, 0, 0.7,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 1, "fgSurface", 225),
            focus: halftone([["surfaceContainerHigh", 0]], 1, 0, 2, 0, 0.68,
                "surfaceContainerHighest", "surfaceContainerHigh",
                "fgSurface", 2, "fgSurface", 225),
            primary: halftone([["primary", 0]], 1, 0, 2, 0, 0.7,
                "secondary", "primary", "fgPrimary", 2, "fgPrimary", 225),
            primaryFocus: halftone([["tertiary", 0]], 1, 0, 2, 0, 0.7,
                "primary", "tertiary", "fgPrimary", 2, "fgPrimary", 225),
            internalbg: halftone([["surfaceContainerLow", 0]], 1, 0, 1.8,
                0, 0.72, "surfaceContainerHigh", "surfaceContainerLow",
                "fgSurface", 1, "fgSurface", 225)
        }
    },
    {
        id: "neon-glass",
        name: "Neón sobre cristal",
        kanji: "灯",
        description: "Neón sobre cristal: vidrio oscuro translúcido con borde luminoso del acento de la paleta activa, brillos radiales y dock flotante.",
        palette: "oled",
        colors: null,
        roundness: 14,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.55, blur: 0.8, offsetX: 0, offsetY: 4, color: "#05030F" },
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
            frameThickness: 8, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Cristal con velo translúcido (opacidad < 1) y filo de 2 px en el
        // acento primario, guiño al borde luminoso del estilo Neón de
        // Caparazon Shell sin shader: vidrio oscuro, reflejos radiales y
        // acento de la paleta activa en los controles.
        surfaces: {
            bg: radial([["surfaceContainerLow", 0], ["background", 0.5],
                ["surfaceContainer", 1]], 0.86, 0.28, 0.18, "primary", 1,
                "fgSurface"),
            popup: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.94, 25,
                "primary", 2, "fgSurface"),
            bar: linear([["surfaceContainer", 0], ["background", 0.5],
                ["surfaceContainerLow", 1]], 0.9, 0, "primary", 2,
                "fgSurface"),
            dock: radial([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.92,
                0.5, 0.2, "primary", 2, "fgSurface"),
            rail: linear([["surfaceContainer", 0],
                ["surfaceContainerHigh", 1]], 0.9, 90, "secondary", 1,
                "fgSurface"),
            card: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.93, 35,
                "primary", 1, "fgSurface"),
            chip: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 1]], 0.92, 0, "secondary", 1,
                "fgSurface"),
            pane: linear([["surfaceContainer", 0], ["background", 1]], 0.9,
                90, "primary", 1, "fgSurface"),
            common: linear([["surfaceContainer", 0],
                ["surfaceContainerLow", 1]], 0.95, 20, "primary", 1,
                "fgSurface"),
            focus: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.96, 90, "primary", 2,
                "fgSurface"),
            primary: linear([["primary", 0], ["secondary", 0.5],
                ["tertiary", 1]], 1, 60, "primary", 2, "fgPrimary"),
            primaryFocus: radial([["tertiary", 0], ["secondary", 0.55],
                ["primary", 1]], 1, 0.35, 0.15, "primary", 2, "fgPrimary"),
            internalbg: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 1]], 0.94, 0, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "marea-ukiyo",
        name: "Marea Ukiyo",
        kanji: "浮",
        description: "Marea Ukiyo: grabado xilográfico de azul prusia, papel washi y sello bermellón, con planos de tinta, bokashi suave y esquinas talladas.",
        palette: null,
        colors: UKIYO_COLORS,
        roundness: 0,
        corners: "cut",
        chamfer: 12,
        screenCorners: false,
        shadows: { opacity: 0.42, blur: 0.08, offsetX: 2, offsetY: 3, color: "#1B2B3F" },
        fonts: {
            kind: "sans",
            family: "Noto Serif",
            serif: "Noto Serif",
            jp: "Noto Serif CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        icons: "line",
        bar: {
            shape: "contained", pillStyle: "squished", frame: true,
            frameThickness: 2, showBorder: true, showShadow: true,
            contain: false, squished: true, position: "top",
            transparent: false
        },
        dock: { variant: "pill", margin: 8, spacing: 6, position: "right" },
        surfaces: {
            bg: linear([["surfaceContainerLowest", 0], ["surfaceContainer", 0.58],
                ["surfaceContainerLow", 1]], 1, 90, "outlineVariant", 0, "fgSurface"),
            popup: solid("surfaceContainerLowest", 1, "outline", 1, "fgSurface"),
            bar: linear([["secondary", 0], ["secondaryContainer", 1]], 1, 0,
                "tertiary", 1, "fgPrimary"),
            dock: solid("secondaryContainer", 1, "tertiary", 1, "fgPrimary"),
            rail: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            card: solid("surfaceContainerLow", 1, "outlineVariant", 1, "fgSurface"),
            chip: linear([["surfaceContainer", 0], ["surfaceContainerHigh", 1]], 1,
                90, "outlineVariant", 1, "fgSurface"),
            pane: solid("surfaceContainerLowest", 1, "outlineVariant", 0, "fgSurface"),
            common: solid("surfaceContainer", 1, "outlineVariant", 1, "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "primary", 1, "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: linear([["primary", 0], ["tertiary", 1]], 1, 90,
                "tertiary", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "musgo-umbrio",
        name: "Musgo Umbrío",
        kanji: "苔",
        description: "Musgo Umbrío: jardín de musgo tras la lluvia con cristal de rocío translúcido, trama de esporas, curvas de 20 px y paleta activa.",
        palette: null,
        colors: null,
        roundness: 20,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.34, blur: 0.72, offsetX: 1, offsetY: 3, color: "#0A1A12" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 15
        },
        icons: "line",
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 10, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 10, spacing: 8, position: "bottom" },
        surfaces: {
            bg: halftone([["surfaceContainerLow", 0]], 0.94, 0.4, 1.6, 0, 0.88,
                "surfaceContainerHigh", "surfaceContainerLow",
                "outlineVariant", 0, "fgSurface", 45),
            popup: linear([["surfaceContainerLow", 0], ["surfaceContainerHigh", 1]],
                0.92, 125, "outlineVariant", 1, "fgSurface"),
            bar: radial([["surfaceContainerHigh", 0], ["surfaceContainer", 0.6],
                ["surfaceContainerLow", 1]], 0.86, 0.5, 0.05, "secondary", 1,
                "fgSurface"),
            dock: radial([["surfaceContainer", 0], ["surfaceContainerHigh", 1]],
                0.88, 0.5, 0.1, "secondary", 1, "fgSurface"),
            rail: linear([["surfaceContainerLow", 0], ["surfaceContainer", 1]],
                0.9, 180, "outlineVariant", 1, "fgSurface"),
            card: linear([["surfaceContainerLow", 0], ["surfaceContainerHigh", 1]],
                0.93, 135, "outlineVariant", 1, "fgSurface"),
            chip: solid("surfaceContainerHigh", 0.92, "outlineVariant", 1,
                "fgSurface"),
            pane: radial([["surfaceContainer", 0], ["surfaceContainerLow", 1]],
                0.9, 0.35, 0.2, "outlineVariant", 1, "fgSurface"),
            common: solid("surfaceContainer", 0.94, "outlineVariant", 0,
                "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "secondary", 1,
                "fgSurface"),
            primary: linear([["primary", 0], ["tertiary", 1]], 1, 45,
                "secondary", 1, "fgPrimary"),
            primaryFocus: radial([["secondary", 0], ["primary", 1]], 1, 0.35,
                0.15, "primary", 1, "fgPrimary"),
            internalbg: solid("surfaceContainerLow", 0.96, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "yume-pastel",
        name: "Yume Pastel",
        kanji: "夢",
        description: "Yume Pastel: ensueño shōjo de cristal pastel, lazo rosa y lavanda, barra píldora inferior y tipografía redondeada.",
        palette: null,
        colors: YUME_COLORS,
        roundness: 24,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.32, blur: 1, offsetX: 0, offsetY: 6, color: "#5B3A7A" },
        fonts: {
            kind: "sans",
            family: "Quicksand",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        icons: "line",
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "bottom",
            transparent: false
        },
        dock: { variant: "pill", margin: 8, spacing: 6, position: "bottom" },
        // Cristal pastel translúcido: fondos radiales y lineales suaves que
        // se componen sobre el fondo fresa, con filos de rosa y lavanda.
        surfaces: {
            bg: radial([["background", 0], ["surface", 0.52],
                ["surfaceContainer", 1]], 0.9, 0.28, 0.15,
                "outlineVariant", 0, "fgSurface"),
            popup: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.5], ["surfaceContainerHigh", 1]],
                0.95, 135, "primary", 2, "fgSurface"),
            bar: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.55], ["surfaceContainer", 1]],
                0.86, 90, "primary", 2, "fgSurface"),
            dock: radial([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.6], ["surfaceContainerHigh", 1]],
                0.9, 0.5, 0.15, "secondary", 2, "fgSurface"),
            rail: solid("surfaceContainerLow", 0.92, "outlineVariant", 1,
                "fgSurface"),
            card: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.5], ["surfaceContainerHigh", 1]],
                0.94, 155, "secondary", 2, "fgSurface"),
            chip: solid("surfaceContainerHigh", 0.9, "primary", 1,
                "fgSurface"),
            pane: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 1]], 0.92, 45, "outlineVariant", 1,
                "fgSurface"),
            common: linear([["surfaceContainer", 0],
                ["surfaceContainerHigh", 1]], 0.93, 20, "primary", 1,
                "fgSurface"),
            focus: radial([["primaryFixed", 0],
                ["surfaceContainerHigh", 1]], 0.92, 0.5, 0.2,
                "primary", 2, "fgSurface"),
            primary: linear([["primary", 0], ["secondary", 1]], 1, 135,
                "secondary", 2, "fgPrimary"),
            primaryFocus: linear([["primaryFixed", 0],
                ["primaryFixedDim", 1]], 1, 135, "primary", 2, "fgSurface"),
            internalbg: solid("surfaceContainer", 0.95, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "tetsu-oni",
        name: "Tetsu-Oni",
        kanji: "鉄",
        description: "Tetsu-Oni: acción shōnen de acero y tinta, chaflanes afilados, semitonos diagonales, barra bisel y dock lateral integrado.",
        palette: "mamba-negra",
        colors: null,
        roundness: 0,
        corners: "cut",
        chamfer: 12,
        screenCorners: false,
        // Sombra cel de viñeta: dura y desplazada, sin difuminado.
        shadows: { opacity: 0.75, blur: 0, offsetX: 3, offsetY: 3, color: "#000000" },
        fonts: {
            kind: "condensed",
            family: "Barlow Condensed",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 15
        },
        icons: "line",
        bar: {
            shape: "bezel", pillStyle: "default", frame: true,
            frameThickness: 3, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "integrated", margin: 0, spacing: 6, position: "right" },
        // Paleta activa con contraste de tinta: paneles sólidos, brillo
        // radial y semitono a 135° (opuesto a la trama de Cómic).
        surfaces: {
            bg: halftone([["surfaceContainerLow", 0]], 1, 0, 2.2, 0, 0.78,
                "surfaceContainerHigh", "surfaceContainerLow",
                "primary", 2, "fgSurface", 135),
            popup: solid("surfaceContainer", 1, "primary", 2, "fgSurface"),
            bar: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerLowest", 1]],
                1, 135, "primary", 3, "fgSurface"),
            dock: solid("surfaceContainer", 1, "primary", 2, "fgSurface"),
            rail: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerLow", 1]], 1, 90, "outline", 1,
                "fgSurface"),
            card: halftone([["surfaceContainerLow", 0]], 1, 0, 1.6, 0, 0.85,
                "surfaceContainerHighest", "surfaceContainerLow",
                "primary", 2, "fgSurface", 135),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: linear([["surfaceContainerLow", 0],
                ["surfaceContainerLowest", 1]], 1, 45, "primary", 1,
                "fgSurface"),
            common: solid("surfaceContainer", 1, "outline", 1, "fgSurface"),
            focus: radial([["surfaceContainerHighest", 0],
                ["surfaceContainerHigh", 1]], 1, 0.85, 0.15,
                "primary", 2, "fgSurface"),
            primary: linear([["primary", 0], ["tertiary", 1]], 1, 135,
                "primary", 2, "fgPrimary"),
            primaryFocus: linear([["secondary", 0], ["primary", 1]], 1, 135,
                "secondary", 2, "fgPrimary"),
            internalbg: solid("surfaceContainerLowest", 1, "outline", 1,
                "fgSurface")
        }
    },
    {
        id: "duelo-arcade",
        name: "Duelo Arcade",
        kanji: "闘",
        description: "Duelo Arcade: HUD de recreativa de lucha con esquinas a chaflán, trama de semitono a 45°, carmesí y oro sobre azul noche, marcos gruesos y sombra dura.",
        palette: null,
        colors: DUELO_ARCADE_COLORS,
        roundness: 0,
        corners: "cut",
        chamfer: 12,
        screenCorners: false,
        shadows: { opacity: 0.85, blur: 0, offsetX: 3, offsetY: 4, color: "#07030F" },
        fonts: {
            kind: "condensed",
            family: "DejaVu Sans Condensed",
            serif: "DejaVu Serif Condensed",
            jp: "Noto Sans CJK JP",
            mono: "JetBrains Mono",
            size: 14
        },
        icons: "line",
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 6, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "pill", margin: 10, spacing: 6, position: "bottom" },
        // Recreativa de lucha: fondo radial de vitrina, marquesina halftone
        // a 45°, paneles con degradado diagonal, controles en semitono
        // carmesí/oro y marcos de 2 px con tinta cálida.
        surfaces: {
            bg: radial([["surfaceContainerLow", 0], ["background", 0.55],
                ["surfaceContainerLowest", 1]], 1, 0.5, 0.12, "outlineVariant", 0,
                "fgSurface"),
            popup: linear([["surfaceContainerHigh", 0], ["surfaceContainer", 1]],
                1, 135, "secondary", 2, "fgSurface"),
            bar: halftone([["surfaceContainerLow", 0]], 1, 1.2, 1.9, 0, 1,
                "primary", "surfaceContainerLow", "primary", 2, "fgSurface", 45),
            dock: solid("surfaceContainer", 1, "primary", 2, "fgSurface"),
            rail: linear([["surfaceContainer", 0], ["surfaceContainerLow", 1]],
                1, 90, "outlineVariant", 2, "fgSurface"),
            card: linear([["surfaceContainerHigh", 0], ["surfaceContainer", 1]],
                1, 25, "outlineVariant", 2, "fgSurface"),
            chip: solid("surfaceContainerHighest", 1, "outline", 2, "fgSurface"),
            pane: linear([["surfaceContainerLow", 0], ["surfaceContainer", 1]],
                1, 145, "secondary", 2, "fgSurface"),
            common: solid("surfaceContainer", 1, "outlineVariant", 2,
                "fgSurface"),
            focus: halftone([["surfaceContainerHighest", 0]], 1, 0.6, 1.6,
                0, 1, "primaryContainer", "surfaceContainerHighest",
                "primary", 2, "fgSurface", 45),
            primary: halftone([["primary", 0]], 1, 0.4, 1.8, 0, 1,
                "secondary", "primary", "fgSurface", 2, "fgPrimary", 45),
            primaryFocus: halftone([["secondary", 0]], 1, 0.4, 1.8, 0, 1,
                "primary", "secondary", "fgSurface", 2, "fgPrimary", 45),
            internalbg: solid("surfaceContainerLowest", 1, "outlineVariant", 2,
                "fgSurface")
        }
    },
    {
        id: "hud-orbital",
        name: "HUD Orbital",
        kanji: "星",
        description: "HUD Orbital: interfaz de pilotaje sci-fi con banda bezel, paneles translúcidos de microtrama de escaneo, bordes finos de acento y tipografía monoespaciada.",
        palette: "mamba-negra",
        colors: null,
        roundness: 8,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.45, blur: 0.85, offsetX: 0, offsetY: 4, color: "#08121C" },
        fonts: {
            kind: "mono",
            family: "JetBrains Mono",
            serif: "DejaVu Serif",
            jp: "Noto Sans CJK JP",
            mono: "JetBrains Mono",
            size: 13
        },
        icons: "line",
        bar: {
            shape: "bezel", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "integrated", margin: 0, spacing: 8, position: "bottom" },
        // Pilotaje sci-fi: cristal translúcido que sigue la paleta activa,
        // microtrama halftone de escaneo a 90° en barra y foco, controles con
        // degradado de acento y bordes finos de 1-2 px.
        surfaces: {
            bg: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.5], ["surfaceContainer", 1]],
                0.92, 135, "outlineVariant", 0, "fgSurface"),
            popup: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 1]], 0.94, 25, "primary", 1, "fgSurface"),
            bar: halftone([["surfaceContainer", 0]], 0.93, 0.5, 0.9, 0, 1,
                "surfaceContainerHighest", "surfaceContainer", "primary", 1,
                "fgSurface", 90),
            dock: solid("surfaceContainer", 0.96, "tertiary", 2, "fgSurface"),
            rail: linear([["surfaceContainerLow", 0], ["surfaceContainer", 1]],
                0.95, 90, "outlineVariant", 1, "fgSurface"),
            card: solid("surfaceContainerHigh", 0.94, "outline", 1,
                "fgSurface"),
            chip: solid("surfaceContainerHighest", 0.95, "outlineVariant", 1,
                "fgSurface"),
            pane: linear([["surfaceContainerLow", 0],
                ["surfaceContainerHigh", 1]], 0.93, 180, "tertiary", 1,
                "fgSurface"),
            common: solid("surfaceContainer", 0.97, "outlineVariant", 1,
                "fgSurface"),
            focus: halftone([["surfaceContainerHigh", 0]], 0.96, 0.4, 1.3, 0, 1,
                "outlineVariant", "surfaceContainerHigh", "primary", 2,
                "fgSurface", 90),
            primary: linear([["primary", 0], ["secondary", 0.55],
                ["tertiary", 1]], 1, 60, "primary", 1, "fgPrimary"),
            primaryFocus: linear([["tertiary", 0], ["primary", 1]], 1, 120,
                "secondary", 1, "fgPrimary"),
            internalbg: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 1]], 0.95, 0, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "nacar-lunar",
        name: "Nácar lunar",
        kanji: "貝",
        description: "Nácar lunar: vidrio opalino pálido con reflejos rosa, aqua y lila, tipografía serif, barra labio con filo verde mar y dock píldora flotante.",
        palette: null,
        colors: NACAR_COLORS,
        roundness: 20,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.35, blur: 0.9, offsetX: 0, offsetY: 4, color: "#4B3B7A" },
        fonts: {
            kind: "sans",
            family: "Noto Serif",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 15
        },
        bar: {
            shape: "lip", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: false, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "pill", margin: 8, spacing: 6, position: "bottom" },
        surfaces: {
            bg: radial([["nacreGlow", 0], ["nacrePink", 0.42],
                ["nacreAqua", 1]], 0.84, 0.28, 0.12,
                "outlineVariant", 0, "fgSurface"),
            popup: linear([["nacrePearl", 0], ["nacreLilac", 0.55],
                ["nacreAqua", 1]], 0.92, 35, "outlineVariant", 1,
                "fgSurface"),
            bar: radial([["nacreGlow", 0], ["nacrePink", 0.5],
                ["nacreRose", 1]], 0.8, 0.5, 0, "secondary", 1,
                "fgSurface"),
            dock: linear([["nacreLilac", 0], ["nacrePearl", 0.5],
                ["nacreSea", 1]], 0.86, 90, "secondary", 1, "fgSurface"),
            rail: linear([["nacreLilac", 0], ["nacrePink", 1]], 0.8, 90,
                "outlineVariant", 1, "fgSurface"),
            card: linear([["nacrePearl", 0], ["nacrePink", 0.5],
                ["nacreLilac", 1]], 0.88, 140, "outlineVariant", 1,
                "fgSurface"),
            chip: linear([["nacreAqua", 0], ["nacreGlow", 1]], 0.86, 20,
                "outlineVariant", 1, "fgSurface"),
            pane: radial([["nacreAqua", 0], ["nacreGlow", 0.5],
                ["nacrePink", 1]], 0.85, 0.8, 0.2, "outlineVariant", 1,
                "fgSurface"),
            common: radial([["nacreGlow", 0], ["nacreLilac", 0.55],
                ["nacreIris", 1]], 0.87, 0.3, 0.7, "outlineVariant", 1,
                "fgSurface"),
            focus: linear([["nacreSea", 0], ["nacreMist", 0.5],
                ["nacreAqua", 1]], 0.92, 90, "secondary", 1, "fgSurface"),
            primary: linear([["primary", 0], ["tertiary", 1]], 1, 55,
                "secondary", 1, "fgPrimary"),
            primaryFocus: radial([["tertiary", 0], ["primary", 1]], 1, 0.35,
                0.15, "primary", 1, "fgPrimary"),
            internalbg: linear([["nacrePearl", 0], ["nacreLilac", 1]], 0.82,
                0, "outlineVariant", 1, "fgSurface")
        }
    },
    {
        id: "cauce-de-luz",
        name: "Cauce de luz",
        kanji: "渠",
        description: "Cauce de luz: arquitectura líquida de planos chaflanados, cristal translúcido y canales diagonales; barra vertical a la derecha y dock integrado a la izquierda sobre la paleta activa.",
        palette: "mamba-negra",
        colors: null,
        roundness: 0,
        corners: "cut",
        chamfer: 12,
        screenCorners: false,
        shadows: { opacity: 0.62, blur: 0.22, offsetX: 3, offsetY: 5, color: "#0B0A18" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 15
        },
        bar: {
            shape: "bezel", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "right",
            transparent: false
        },
        dock: { variant: "integrated", margin: 6, spacing: 6, position: "left" },
        surfaces: {
            bg: radial([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.48], ["surfaceContainer", 1]],
                0.82, 0.72, 0.12, "outlineVariant", 0, "fgSurface"),
            popup: linear([["surfaceContainerLow", 0],
                ["surfaceContainerHigh", 1]], 0.9, 135, "primary", 1,
                "fgSurface"),
            bar: radial([["surfaceContainer", 0],
                ["surfaceContainerHigh", 0.5], ["surfaceContainerLow", 1]],
                0.86, 0.5, 0, "primary", 1, "fgSurface"),
            dock: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerHigh", 1]],
                0.88, 90, "primary", 1, "fgSurface"),
            rail: solid("surfaceContainerLow", 0.85, "outlineVariant", 1,
                "fgSurface"),
            card: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.5], ["surfaceContainerHigh", 1]],
                0.93, 135, "outlineVariant", 1, "fgSurface"),
            chip: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 1]], 0.9, 0, "secondary", 1,
                "fgSurface"),
            pane: radial([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.6], ["surfaceContainerHigh", 1]],
                0.84, 0.25, 0.8, "outlineVariant", 1, "fgSurface"),
            common: solid("surfaceContainer", 0.88, "outlineVariant", 1,
                "fgSurface"),
            focus: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.95, 90, "primary", 1,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 1, "fgPrimary"),
            primaryFocus: solid("primary", 1, "secondary", 1, "fgPrimary"),
            internalbg: halftone([["surfaceContainerLow", 0]], 0.9,
                0.7, 1.9, 0, 1, "outlineVariant", "surfaceContainerLow",
                "outlineVariant", 1, "fgSurface", 135)
        }
    },
    {
        id: "pixel",
        name: "Pixel 8 Bits",
        kanji: "素",
        description: "Pixel 8 Bits: consola retro de contornos escalonados, relleno posterizado, tramado ordenado y marcos gruesos sobre la paleta activa.",
        palette: null,
        colors: null,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.9, blur: 0, offsetX: 2, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "mono",
            family: "Noto Sans Mono",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 13
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: true,
            frameThickness: 4, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "integrated", margin: 0, spacing: 4, position: "bottom" },
        surfaces: {
            bg: halftone([["surfaceContainerLowest", 0]], 1, 0, 1.6,
                0, 0.65, "surfaceContainerHigh", "surfaceContainerLowest",
                "outlineVariant", 0, "fgSurface", 225),
            popup: solid("surfaceContainerHigh", 1, "primary", 2, "fgSurface"),
            bar: halftone([["surfaceContainer", 0]], 1, 0, 1.2, 0, 0.72,
                "surfaceContainerHighest", "surfaceContainer", "primary", 2,
                "fgSurface", 225),
            dock: solid("surfaceContainer", 1, "primary", 2, "fgSurface"),
            rail: solid("surfaceContainerLow", 1, "outlineVariant", 2,
                "fgSurface"),
            card: solid("surfaceContainerHigh", 1, "outlineVariant", 2,
                "fgSurface"),
            chip: solid("surfaceContainerHighest", 1, "outline", 2,
                "fgSurface"),
            pane: halftone([["surfaceContainerLow", 0]], 1, 0, 1.4,
                0, 0.7, "surfaceContainerHighest", "surfaceContainerLow",
                "outlineVariant", 1, "fgSurface", 135),
            common: solid("surfaceContainer", 1, "outlineVariant", 2,
                "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "primary", 3,
                "fgSurface"),
            primary: solid("primary", 1, "secondary", 2, "fgPrimary"),
            primaryFocus: solid("secondary", 1, "primary", 2, "fgPrimary"),
            internalbg: solid("surfaceContainerLowest", 1, "outlineVariant", 2,
                "fgSurface")
        }
    },
    {
        id: "pixel-mamba",
        name: "Pixel Mamba",
        kanji: "蛇",
        description: "Pixel Mamba: 8 bits con el acento saturado de Mamba Negra, bloques oscuros, bisel duro y tramado posterizado.",
        palette: null,
        colors: null,
        roundness: 0,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.85, blur: 0, offsetX: 3, offsetY: 3, color: "#000000" },
        fonts: {
            kind: "mono",
            family: "Noto Sans Mono",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 6, position: "bottom" },
        surfaces: {
            bg: linear([["surfaceContainerLowest", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerHigh", 1]],
                1, 135, "primary", 2, "fgSurface"),
            popup: halftone([["surfaceContainer", 0]], 1, 0.5, 1.8, 0,
                0.72, "surfaceContainerHighest", "surfaceContainer",
                "secondary", 2, "fgSurface", 45),
            bar: solid("surfaceContainerLowest", 1, "primary", 2,
                "fgSurface"),
            dock: solid("surfaceContainer", 1, "secondary", 2, "fgSurface"),
            rail: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface"),
            card: solid("surfaceContainerHigh", 1, "primary", 2,
                "fgSurface"),
            chip: halftone([["surfaceContainerLowest", 0]], 1, 0, 1.5,
                0, 0.7, "surfaceContainerHigh", "surfaceContainerLowest",
                "tertiary", 1, "fgSurface", 225),
            pane: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 1]], 1, 180, "outlineVariant", 1,
                "fgSurface"),
            common: solid("surfaceContainer", 1, "outlineVariant", 2,
                "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "tertiary", 3,
                "fgSurface"),
            primary: linear([["primary", 0], ["tertiary", 1]], 1, 90,
                "tertiary", 2, "fgPrimary"),
            primaryFocus: solid("secondary", 1, "primary", 2, "fgPrimary"),
            internalbg: solid("surfaceContainerLowest", 1, "outlineVariant", 2,
                "fgSurface")
        }
    },
    {
        id: "acuarela",
        name: "Tinta Acuarela",
        kanji: "彩",
        description: "Tinta Acuarela: lavado de pigmento con manchas suaves, grano de papel y bordes de tinta irregulares sobre la paleta activa.",
        palette: null,
        colors: null,
        roundness: 20,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.4, blur: 0.85, offsetX: 1, offsetY: 4, color: "#061018" },
        fonts: {
            kind: "sans",
            family: "Noto Serif",
            serif: "Noto Serif",
            jp: "Noto Serif CJK JP",
            mono: "Noto Sans Mono",
            size: 15
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 8, spacing: 6, position: "bottom" },
        surfaces: {
            bg: radial([["surfaceContainerLow", 0], ["surfaceContainer", 0.48],
                ["surfaceContainerHigh", 1]], 0.92, 0.28, 0.18,
                "outlineVariant", 0, "fgSurface"),
            popup: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.5], ["surfaceContainer", 1]],
                0.94, 35, "outlineVariant", 1, "fgSurface"),
            bar: radial([["surfaceContainer", 0],
                ["surfaceContainerHigh", 0.55], ["surfaceContainerLow", 1]],
                0.88, 0.5, 0.05, "secondary", 1, "fgSurface"),
            dock: radial([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.6], ["surfaceContainerHigh", 1]],
                0.9, 0.5, 0.15, "primary", 1, "fgSurface"),
            rail: solid("surfaceContainerLow", 0.9, "outlineVariant", 1,
                "fgSurface"),
            card: radial([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.55], ["surfaceContainerHigh", 1]],
                0.92, 0.75, 0.25, "outlineVariant", 1, "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: radial([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerLowest", 1]],
                0.86, 0.2, 0.8, "outlineVariant", 1, "fgSurface"),
            common: solid("surfaceContainer", 0.95, "outlineVariant", 1,
                "fgSurface"),
            focus: radial([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.94, 0.5, 0.2,
                "secondary", 1, "fgSurface"),
            primary: linear([["primary", 0], ["secondary", 1]], 1, 125,
                "primary", 1, "fgPrimary"),
            primaryFocus: radial([["secondary", 0], ["primary", 1]], 1, 0.35,
                0.15, "tertiary", 1, "fgPrimary"),
            internalbg: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 1]], 0.92, 0, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "acuarela-mamba",
        name: "Acuarela Mamba",
        kanji: "墨",
        description: "Acuarela Mamba: acuarela oscura con pigmentos saturados de Mamba Negra, lavados radiales, filos luminosos y formas redondeadas.",
        palette: null,
        colors: null,
        roundness: 24,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.5, blur: 0.8, offsetX: 0, offsetY: 5, color: "#07050D" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 15
        },
        bar: {
            shape: "pill", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "pill", margin: 8, spacing: 8, position: "bottom" },
        surfaces: {
            bg: radial([["surfaceContainerLow", 0], ["surfaceContainer", 0.5],
                ["surfaceContainerHigh", 1]], 0.9, 0.3, 0.2, "primary", 1,
                "fgSurface"),
            popup: linear([["surfaceContainerLowest", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerHigh", 1]], 0.92,
                145, "secondary", 1, "fgSurface"),
            bar: radial([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerLow", 1]], 0.88,
                0.5, 0, "primary", 2, "fgSurface"),
            dock: radial([["surfaceContainer", 0],
                ["surfaceContainerHigh", 0.55], ["surfaceContainerLowest", 1]],
                0.9, 0.5, 0.15, "secondary", 2, "fgSurface"),
            rail: solid("surfaceContainerLow", 0.9, "outlineVariant", 1,
                "fgSurface"),
            card: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 0.5], ["surfaceContainerHigh", 1]],
                0.94, 35, "primary", 2, "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "secondary", 1,
                "fgSurface"),
            pane: radial([["surfaceContainerLow", 0],
                ["surfaceContainer", 0.55], ["surfaceContainerHigh", 1]], 0.86,
                0.25, 0.75, "outlineVariant", 1, "fgSurface"),
            common: solid("surfaceContainer", 0.95, "outlineVariant", 1,
                "fgSurface"),
            focus: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.95, 90, "secondary", 2,
                "fgSurface"),
            primary: linear([["primary", 0], ["tertiary", 1]], 1, 110,
                "primary", 2, "fgPrimary"),
            primaryFocus: linear([["secondary", 0], ["primary", 1]], 1, 110,
                "secondary", 2, "fgPrimary"),
            internalbg: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 1]], 0.92, 0, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "crt",
        name: "Terminal CRT",
        kanji: "管",
        description: "Terminal CRT: tubo de fósforo oscuro con scanlines, rejilla RGB, viñeta de tubo y borde encendido del acento de la paleta activa.",
        palette: null,
        colors: null,
        roundness: 8,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.5, blur: 0.4, offsetX: 0, offsetY: 2, color: "#000000" },
        fonts: {
            kind: "mono",
            family: "Noto Sans Mono",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: false,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "integrated", margin: 0, spacing: 4, position: "bottom" },
        surfaces: {
            bg: radial([["surfaceContainerLowest", 0], ["background", 0.55],
                ["surfaceContainerLow", 1]], 1, 0.5, 0.08, "outlineVariant", 0,
                "fgSurface"),
            popup: linear([["surfaceContainerLow", 0], ["surfaceContainer", 1]],
                1, 90, "primary", 2, "fgSurface"),
            bar: solid("surfaceContainerLowest", 1, "primary", 2, "fgSurface"),
            dock: solid("surfaceContainerLowest", 1, "primary", 2,
                "fgSurface"),
            rail: solid("surfaceContainerLow", 1, "outlineVariant", 1,
                "fgSurface"),
            card: linear([["surfaceContainerLowest", 0],
                ["surfaceContainerLow", 1]], 1, 180, "outlineVariant", 1,
                "fgSurface"),
            chip: solid("surfaceContainerHigh", 1, "outlineVariant", 1,
                "fgSurface"),
            pane: linear([["surfaceContainerLowest", 0],
                ["surfaceContainer", 1]], 1, 90, "primary", 1, "fgSurface"),
            common: solid("surfaceContainerLowest", 1, "outlineVariant", 1,
                "fgSurface"),
            focus: solid("surfaceContainerHighest", 1, "primary", 2,
                "fgSurface"),
            primary: solid("primary", 1, "primary", 2, "fgPrimary"),
            primaryFocus: linear([["secondary", 0], ["primary", 1]], 1, 90,
                "primary", 2, "fgPrimary"),
            internalbg: solid("background", 1, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "texture",
        name: "Textura",
        kanji: "紋",
        description: "Textura: aplica tu propia imagen, GIF, vídeo o enlace a la barra, dock, menús y tarjetas, con velo y tinte del tema para conservar la legibilidad.",
        palette: null,
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: false,
        shadows: { opacity: 0.35, blur: 0.6, offsetX: 0, offsetY: 3, color: "#000000" },
        fonts: {
            kind: "sans",
            family: "Noto Sans Display",
            serif: "Noto Serif",
            jp: "Noto Sans CJK JP",
            mono: "Noto Sans Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 6, spacing: 6, position: "bottom" },
        surfaces: {
            bg: linear([["surfaceContainerLow", 0], ["background", 1]],
                0.88, 135, "outlineVariant", 1, "fgSurface"),
            popup: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.86, 30,
                "outlineVariant", 1, "fgSurface"),
            bar: linear([["surfaceContainer", 0], ["background", 1]], 0.88,
                0, "outlineVariant", 1, "fgSurface"),
            dock: linear([["surfaceContainerLow", 0],
                ["surfaceContainerHigh", 1]], 0.86, 90, "outlineVariant", 1,
                "fgSurface"),
            rail: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 1]], 0.58, 90, "outlineVariant", 1,
                "fgSurface"),
            card: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerLow", 1]], 0.62, 35, "outlineVariant", 1,
                "fgSurface"),
            chip: linear([["surfaceContainer", 0],
                ["surfaceContainerHigh", 1]], 0.56, 0, "outlineVariant", 1,
                "fgSurface"),
            pane: linear([["surfaceContainerLow", 0], ["background", 1]],
                0.6, 180, "outlineVariant", 1, "fgSurface"),
            common: linear([["surfaceContainerLow", 0],
                ["surfaceContainerHigh", 1]], 0.64, 20, "outlineVariant", 1,
                "fgSurface"),
            focus: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.68, 90, "outlineVariant",
                1, "fgSurface"),
            primary: linear([["primary", 0], ["secondary", 1]], 1, 60,
                "primary", 1, "fgPrimary"),
            primaryFocus: linear([["tertiary", 0], ["primary", 1]], 1, 120,
                "primary", 1, "fgPrimary"),
            internalbg: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 1]], 0.58, 0, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "vidrio-mamba",
        name: "Vidrio Mamba",
        kanji: "玻",
        description: "Vidrio Mamba: cristal radial de Liquid Glass con el acento saturado de Mamba Negra, centros desplazados, píldoras de módulos y dock flotante.",
        palette: "mamba-negra",
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.48, blur: 0.9, offsetX: 0, offsetY: 1, color: "#000000" },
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
            frameThickness: 8, showBorder: false, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: true
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Recetas de assets/presets/Liquid Glass/theme.json. containBar es
        // true en el preset pero frameEnabled=false, así que la barra flota
        // como píldoras; srBarBg (opacidad 0) se sustituye por srBg.
        surfaces: {
            bg: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            popup: linear([["background", 0], ["overSurfaceVariant", 1]],
                0.3, 0, "surfaceVariant", 1, "overBackground"),
            bar: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            dock: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            rail: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            card: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            chip: radial([["background", 0.25], ["overBackground", 0.75]],
                0.3, 0.401377688172043, 0.3990255376344086,
                "surfaceVariant", 0, "overBackground"),
            pane: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            common: radial([["surface", 0], ["overSurfaceVariant", 1]],
                0.3, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            focus: radial([["surfaceBright", 0], ["overSurfaceVariant", 1]],
                0.5, 0.5, 0.5, "surfaceBright", 0, "overBackground"),
            primary: radial([["primary", 0.25], ["overBackground", 0.75]],
                0.5, 0.6005124327956989, 0.6032006048387096,
                "primary", 0, "primaryFixed"),
            primaryFocus: radial([["overPrimaryContainer", 0.25],
                ["overBackground", 0.75]], 0.7, 0.40072664650537637,
                0.4031628024193548, "overBackground", 0, "primaryFixed"),
            internalbg: radial([["background", 0], ["overSurfaceVariant", 1]],
                0.2, 0.5, 0.5, "surfaceBright", 0, "overBackground")
        }
    },
    {
        id: "tinta-mamba",
        name: "Tinta Mamba",
        kanji: "筆",
        description: "Tinta Mamba: trama Ben-Day y entintado de Cómic con el acento saturado de Mamba Negra, sombra dura y zona limpia arriba a la izquierda.",
        palette: "mamba-negra",
        colors: null,
        roundness: 14,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        // Sombra dura de viñeta, sin difuminado, desplazada como el entintado.
        shadows: { opacity: 0.92, blur: 0, offsetX: 2, offsetY: 3, color: "#000000" },
        fonts: {
            kind: "condensed",
            family: "Roboto Condensed",
            serif: "Roboto Condensed",
            jp: "Noto Sans CJK JP",
            mono: "Roboto Mono",
            size: 14
        },
        bar: {
            shape: "contained", pillStyle: "default", frame: false,
            frameThickness: 0, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Trama a 45° con ángulo 225°: la proyección crece desde la esquina
        // inferior derecha (puntos al máximo) hasta la superior izquierda,
        // donde la zona limpia (end < 1) se queda sin puntos. Los puntos
        // pasan del máximo al mínimo entre ambos extremos, como el shader
        // Cómic de Caparazon Shell con su zona limpia de énfasis.
        surfaces: {
            bg: halftone([["surfaceContainerLow", 0]], 1, 0, 2.2, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 2, "fgSurface", 225),
            popup: halftone([["surfaceContainer", 0]], 1, 0, 2.2, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainer",
                "fgSurface", 2, "fgSurface", 225),
            bar: halftone([["surfaceContainer", 0]], 1, 0, 1.8, 0, 0.72,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 2, "fgSurface", 225),
            dock: halftone([["surfaceContainer", 0]], 1, 0, 2, 0, 0.72,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 2, "fgSurface", 225),
            rail: halftone([["surfaceContainerLow", 0]], 1, 0, 2, 0, 0.7,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 1, "fgSurface", 225),
            card: halftone([["surfaceContainerLow", 0]], 1, 0, 2.2, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 2, "fgSurface", 225),
            chip: halftone([["surfaceContainer", 0]], 1, 0, 1.8, 0, 0.72,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 1, "fgSurface", 225),
            pane: halftone([["surfaceContainerLow", 0]], 1, 0, 2.1, 0, 0.66,
                "surfaceContainerHighest", "surfaceContainerLow",
                "fgSurface", 1, "fgSurface", 225),
            common: halftone([["surfaceContainer", 0]], 1, 0, 2, 0, 0.7,
                "surfaceContainerHigh", "surfaceContainer",
                "fgSurface", 1, "fgSurface", 225),
            focus: halftone([["surfaceContainerHigh", 0]], 1, 0, 2, 0, 0.68,
                "surfaceContainerHighest", "surfaceContainerHigh",
                "fgSurface", 2, "fgSurface", 225),
            primary: halftone([["primary", 0]], 1, 0, 2, 0, 0.7,
                "secondary", "primary", "fgPrimary", 2, "fgPrimary", 225),
            primaryFocus: halftone([["tertiary", 0]], 1, 0, 2, 0, 0.7,
                "primary", "tertiary", "fgPrimary", 2, "fgPrimary", 225),
            internalbg: halftone([["surfaceContainerLow", 0]], 1, 0, 1.8,
                0, 0.72, "surfaceContainerHigh", "surfaceContainerLow",
                "fgSurface", 1, "fgSurface", 225)
        }
    },
    {
        id: "cristal-anime",
        name: "Cristal Anime",
        kanji: "映",
        description: "Cristal Anime: vidrio translúcido con luces blancas puras, bisel iluminado, filo perla y destellos, sobre la paleta activa.",
        palette: "oled",
        colors: null,
        roundness: 20,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.5, blur: 0.9, offsetX: 0, offsetY: 4, color: "#05030F" },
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
            frameThickness: 8, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Cristal con velo translúcido (opacidad < 1) y filo de 2 px en el
        // acento primario, guiño al borde luminoso del estilo Neón de
        // Caparazon Shell sin shader: vidrio oscuro, reflejos radiales y
        // acento de la paleta activa en los controles.
        surfaces: {
            bg: radial([["surfaceContainerLow", 0], ["background", 0.5],
                ["surfaceContainer", 1]], 0.86, 0.28, 0.18, "primary", 1,
                "fgSurface"),
            popup: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.94, 25,
                "primary", 2, "fgSurface"),
            bar: linear([["surfaceContainer", 0], ["background", 0.5],
                ["surfaceContainerLow", 1]], 0.9, 0, "primary", 2,
                "fgSurface"),
            dock: radial([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.92,
                0.5, 0.2, "primary", 2, "fgSurface"),
            rail: linear([["surfaceContainer", 0],
                ["surfaceContainerHigh", 1]], 0.9, 90, "secondary", 1,
                "fgSurface"),
            card: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.93, 35,
                "primary", 1, "fgSurface"),
            chip: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 1]], 0.92, 0, "secondary", 1,
                "fgSurface"),
            pane: linear([["surfaceContainer", 0], ["background", 1]], 0.9,
                90, "primary", 1, "fgSurface"),
            common: linear([["surfaceContainer", 0],
                ["surfaceContainerLow", 1]], 0.95, 20, "primary", 1,
                "fgSurface"),
            focus: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.96, 90, "primary", 2,
                "fgSurface"),
            primary: linear([["primary", 0], ["secondary", 0.5],
                ["tertiary", 1]], 1, 60, "primary", 2, "fgPrimary"),
            primaryFocus: radial([["tertiary", 0], ["secondary", 0.55],
                ["primary", 1]], 1, 0.35, 0.15, "primary", 2, "fgPrimary"),
            internalbg: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 1]], 0.94, 0, "outlineVariant", 1,
                "fgSurface")
        }
    },
    {
        id: "mamba-anime",
        name: "Mamba Anime",
        kanji: "幻",
        description: "Mamba Anime: cristal anime con luces blancas puras, destellos y bisel iluminado, teñido con el acento saturado de Mamba Negra.",
        palette: "mamba-negra",
        colors: null,
        roundness: 16,
        corners: "round",
        chamfer: 0,
        screenCorners: true,
        shadows: { opacity: 0.58, blur: 0.8, offsetX: 0, offsetY: 4, color: "#05030F" },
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
            frameThickness: 8, showBorder: true, showShadow: true,
            contain: true, squished: false, position: "top",
            transparent: false
        },
        dock: { variant: "floating", margin: 4, spacing: 4, position: "bottom" },
        // Cristal con velo translúcido (opacidad < 1) y filo de 2 px en el
        // acento primario, guiño al borde luminoso del estilo Neón de
        // Caparazon Shell sin shader: vidrio oscuro, reflejos radiales y
        // acento de la paleta activa en los controles.
        surfaces: {
            bg: radial([["surfaceContainerLow", 0], ["background", 0.5],
                ["surfaceContainer", 1]], 0.86, 0.28, 0.18, "primary", 1,
                "fgSurface"),
            popup: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.94, 25,
                "primary", 2, "fgSurface"),
            bar: linear([["surfaceContainer", 0], ["background", 0.5],
                ["surfaceContainerLow", 1]], 0.9, 0, "primary", 2,
                "fgSurface"),
            dock: radial([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.92,
                0.5, 0.2, "primary", 2, "fgSurface"),
            rail: linear([["surfaceContainer", 0],
                ["surfaceContainerHigh", 1]], 0.9, 90, "secondary", 1,
                "fgSurface"),
            card: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 0.55], ["background", 1]], 0.93, 35,
                "primary", 1, "fgSurface"),
            chip: linear([["surfaceContainerHigh", 0],
                ["surfaceContainer", 1]], 0.92, 0, "secondary", 1,
                "fgSurface"),
            pane: linear([["surfaceContainer", 0], ["background", 1]], 0.9,
                90, "primary", 1, "fgSurface"),
            common: linear([["surfaceContainer", 0],
                ["surfaceContainerLow", 1]], 0.95, 20, "primary", 1,
                "fgSurface"),
            focus: linear([["surfaceContainerHigh", 0],
                ["surfaceContainerHighest", 1]], 0.96, 90, "primary", 2,
                "fgSurface"),
            primary: linear([["primary", 0], ["secondary", 0.5],
                ["tertiary", 1]], 1, 60, "primary", 2, "fgPrimary"),
            primaryFocus: radial([["tertiary", 0], ["secondary", 0.55],
                ["primary", 1]], 1, 0.35, 0.15, "primary", 2, "fgPrimary"),
            internalbg: linear([["surfaceContainerLow", 0],
                ["surfaceContainer", 1]], 0.94, 0, "outlineVariant", 1,
                "fgSurface")
        }
    }
];

// Completa los metadatos comunes de los 44 perfiles base. Los ReCore usan
// iconos pixel de ReCord, medios con tinte de panel y valores CRT de ReCord
// (siempre desactivados por defecto); el resto conserva iconos lineales y
// los valores seguros de DEFAULT_CRT.
(function completeBuiltinProfiles() {
    for (var i = 0; i < PROFILES.length; ++i) {
        var entry = PROFILES[i];
        BUILTIN_RAW_BY_ID[entry.id] = entry;
        entry.builtin = true;
        entry.paletteMode = normalizePaletteMode(entry.paletteMode, "profile");
        if (entry.icons !== "line" && entry.icons !== "pixel")
            entry.icons = (entry.id === "recore" || entry.id === "recore-paper")
                ? "pixel" : "line";
        if (entry.id === "recore")
            entry.media = cloneValue(RECORE_MEDIA_DARK);
        else if (entry.id === "recore-paper")
            entry.media = cloneValue(RECORE_MEDIA_PAPER);
        else if (!entry.media)
            entry.media = cloneValue(DEFAULT_MEDIA);
        var crtDefaults = entry.id === "recore" ? RECORE_CRT_DARK
            : (entry.id === "recore-paper" ? RECORE_CRT_PAPER : DEFAULT_CRT);
        entry.crt = normalizeCrt(entry.crt || crtDefaults, crtDefaults);
        // Nunca se activa CRT por defecto en un perfil de fábrica.
        entry.crt.enabled = false;
    }
})();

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
    for (var k = 0; k < keys.length; ++k) {
        var key = keys[k];
        if (key === "__proto__" || key === "constructor"
                || key === "prototype")
            continue;
        out[key] = cloneValue(value[key]);
    }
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

function isRiceId(id) {
    if (typeof id !== "string")
        return false;
    return CUSTOM_ID_PATTERN.test(id.trim().toLowerCase());
}

function builtinCanonicalId(id) {
    if (typeof id !== "string")
        return null;
    var key = id.trim().toLowerCase();
    if (Object.prototype.hasOwnProperty.call(BUILTIN_ID_LOOKUP, key))
        return BUILTIN_ID_LOOKUP[key];
    return null;
}

function findCustomRaw(id) {
    if (!isRiceId(id))
        return null;
    var key = id.trim().toLowerCase();
    if (Object.prototype.hasOwnProperty.call(CUSTOM_BY_ID, key))
        return CUSTOM_BY_ID[key];
    return null;
}

function customCanonicalId(id) {
    if (!isRiceId(id))
        return null;
    var key = id.trim().toLowerCase();
    return findCustomRaw(key) ? key : null;
}

function canonicalId(id) {
    var builtin = builtinCanonicalId(id);
    if (builtin !== null)
        return builtin;
    return customCanonicalId(id);
}

function isValidId(id) {
    return canonicalId(id) !== null;
}

function isBuiltinId(id) {
    return builtinCanonicalId(id) !== null;
}

function isCustomId(id) {
    return customCanonicalId(id) !== null;
}

function normalizeId(id) {
    var key = canonicalId(id);
    return key === null ? DEFAULT_PROFILE : key;
}

function factoryRawProfile(id) {
    var key = builtinCanonicalId(id);
    if (key === null)
        return null;
    return Object.prototype.hasOwnProperty.call(BUILTIN_RAW_BY_ID, key)
        ? BUILTIN_RAW_BY_ID[key] : null;
}

function overrideRawFor(id) {
    if (typeof id !== "string")
        return null;
    var key = builtinCanonicalId(id);
    if (key === null)
        return null;
    if (!Object.prototype.hasOwnProperty.call(BUILTIN_OVERRIDES, key))
        return null;
    var entry = BUILTIN_OVERRIDES[key];
    return isPlainRecord(entry) ? entry : null;
}

function hasBuiltinOverride(id) {
    return overrideRawFor(id) !== null;
}

function rawProfile(id) {
    var key = normalizeId(id);
    var builtin = builtinCanonicalId(key);
    if (builtin !== null) {
        var overridden = overrideRawFor(builtin);
        if (overridden !== null)
            return overridden;
        return factoryRawProfile(builtin) || PROFILES[0];
    }
    if (Object.prototype.hasOwnProperty.call(CUSTOM_BY_ID, key))
        return CUSTOM_BY_ID[key];
    return PROFILES[0];
}

function profileSource(profileOrId) {
    if (typeof profileOrId === "string")
        return rawProfile(profileOrId);
    if (profileOrId && typeof profileOrId === "object" && profileOrId.id)
        return profileOrId;
    return PROFILES[0];
}

// Original de fábrica sin overrides. Para un id builtin devuelve una copia
// intacta de PROFILES; para un rice devuelve su entrada actual y null si el id
// no existe.
function factoryProfile(id) {
    if (typeof id !== "string")
        return null;
    var builtin = builtinCanonicalId(id);
    if (builtin !== null) {
        var raw = factoryRawProfile(builtin);
        return raw ? cloneValue(raw) : null;
    }
    if (isRiceId(id)) {
        var custom = findCustomRaw(id);
        return custom ? cloneValue(custom) : null;
    }
    return null;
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
    for (var i = 0; i < PROFILES.length; ++i) {
        var overridden = overrideRawFor(PROFILES[i].id);
        out.push(cloneValue(overridden !== null ? overridden : PROFILES[i]));
    }
    for (var j = 0; j < CUSTOM_PROFILES.length; ++j)
        out.push(cloneValue(CUSTOM_PROFILES[j]));
    return out;
}

function ids() {
    var out = PROFILE_IDS.slice();
    for (var i = 0; i < CUSTOM_PROFILES.length; ++i)
        out.push(CUSTOM_PROFILES[i].id);
    return out;
}

function customProfiles() {
    var out = [];
    for (var i = 0; i < CUSTOM_PROFILES.length; ++i)
        out.push(cloneValue(CUSTOM_PROFILES[i]));
    return out;
}

function setCustomProfiles(list) {
    var next = [];
    if (Array.isArray(list)) {
        for (var i = 0; i < list.length && next.length < CUSTOM_PROFILE_LIMIT; ++i) {
            var item = list[i];
            var sanitized = sanitizeCustomProfile(item,
                isPlainRecord(item) && typeof item.baseProfile === "string"
                    ? item.baseProfile : "kabuto");
            if (!sanitized)
                continue;
            var duplicate = false;
            for (var j = 0; j < next.length; ++j) {
                if (next[j].id === sanitized.id) {
                    duplicate = true;
                    break;
                }
            }
            if (!duplicate)
                next.push(sanitized);
        }
    }
    while (CUSTOM_PROFILES.length > 0)
        CUSTOM_PROFILES.pop();
    for (var k = 0; k < next.length; ++k)
        CUSTOM_PROFILES.push(next[k]);
    CUSTOM_BY_ID = {};
    for (var c = 0; c < CUSTOM_PROFILES.length; ++c)
        CUSTOM_BY_ID[CUSTOM_PROFILES[c].id] = CUSTOM_PROFILES[c];
    invalidateResolutionCaches();
    return CUSTOM_PROFILES.length;
}

// Registro de overrides de perfiles integrados. Acepta un mapa {id: parche}
// (también vale un perfil completo); cada entrada se sanea siempre contra el
// original de fábrica, conservando id y builtin:true. Las claves inválidas o
// de rices se ignoran.
function setBuiltinOverrides(map) {
    var source = isPlainRecord(map) ? map : {};
    var keys = Object.keys(source);
    var pending = [];
    for (var i = 0; i < keys.length; ++i) {
        var builtin = builtinCanonicalId(keys[i]);
        if (builtin === null)
            continue;
        var raw = ownValue(source, keys[i]);
        if (!isPlainRecord(raw))
            continue;
        pending.push({ id: builtin, raw: raw });
    }
    var names = Object.keys(BUILTIN_OVERRIDES);
    for (var c = 0; c < names.length; ++c)
        delete BUILTIN_OVERRIDES[names[c]];
    for (var p = 0; p < pending.length; ++p) {
        var sanitized = sanitizeBuiltinOverride(pending[p].raw, pending[p].id);
        if (sanitized)
            BUILTIN_OVERRIDES[pending[p].id] = sanitized;
    }
    invalidateResolutionCaches();
    return Object.keys(BUILTIN_OVERRIDES).length;
}

function builtinOverrides() {
    var out = {};
    var keys = Object.keys(BUILTIN_OVERRIDES);
    for (var i = 0; i < keys.length; ++i)
        out[keys[i]] = cloneValue(BUILTIN_OVERRIDES[keys[i]]);
    return out;
}

function resetBuiltinOverride(id) {
    if (typeof id !== "string")
        return false;
    var key = builtinCanonicalId(id);
    if (key === null || !Object.prototype.hasOwnProperty.call(BUILTIN_OVERRIDES, key))
        return false;
    delete BUILTIN_OVERRIDES[key];
    invalidateResolutionCaches();
    return true;
}

// ── Validación, CRT, medios, acentos y rices ──────────────────────────────

function isPlainRecord(value) {
    return value !== null && typeof value === "object"
        && !Array.isArray(value);
}

function ownValue(record, key) {
    if (!isPlainRecord(record))
        return undefined;
    return Object.prototype.hasOwnProperty.call(record, key)
        ? record[key] : undefined;
}

function isSafeRoleName(value) {
    if (typeof value !== "string")
        return false;
    var text = value.trim();
    if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(text))
        return false;
    return text !== "__proto__" && text !== "constructor"
        && text !== "prototype";
}

// Un rol de color válido es un token M3/extra conocido, un alias o una clave
// propia de la paleta del perfil (p. ej. panel, line o accent de ReCore).
function isColorRole(value, profileOrId) {
    if (!isSafeRoleName(value))
        return false;
    var key = String(value).trim();
    if (Object.prototype.hasOwnProperty.call(ROLE_ALIASES, key))
        return true;
    if (M3_TOKENS.indexOf(key) >= 0 || EXTRA_ROLES.indexOf(key) >= 0)
        return true;
    var source = profileOrId === undefined || profileOrId === null
        ? null : profileSource(profileOrId);
    return isPlainRecord(source) && isPlainRecord(source.colors)
        && Object.prototype.hasOwnProperty.call(source.colors, key);
}

// Acepta #rgb, #rgba, #rrggbb y #rrggbbaa y devuelve el hex en minúsculas
// con su alfa intacto (4 -> 8 cifras, 3 -> 6 cifras). null si no es válido.
function storedHex(value) {
    if (typeof value !== "string")
        return null;
    var text = value.trim().toLowerCase();
    if (!/^#([0-9a-f]{3}|[0-9a-f]{4}|[0-9a-f]{6}|[0-9a-f]{8})$/.test(text))
        return null;
    var hex = text.slice(1);
    if (hex.length === 3) {
        hex = hex.charAt(0) + hex.charAt(0) + hex.charAt(1)
            + hex.charAt(1) + hex.charAt(2) + hex.charAt(2);
    } else if (hex.length === 4) {
        hex = hex.charAt(0) + hex.charAt(0) + hex.charAt(1)
            + hex.charAt(1) + hex.charAt(2) + hex.charAt(2)
            + hex.charAt(3) + hex.charAt(3);
    }
    return "#" + hex;
}

function sanitizeColorRef(value, fallback) {
    if (typeof value === "string") {
        var text = value.trim();
        var hex = storedHex(text);
        if (hex !== null)
            return normalizeColor(hex, "#000000");
        if (isSafeRoleName(text))
            return text;
    }
    if (isHexColor(value))
        return normalizeColor(value);
    return fallback === undefined ? null : fallback;
}

function clampedNumber(value, fallback, min, max, integer) {
    var number = typeof value === "number" ? value
        : (typeof value === "string" && value.trim().length > 0
            ? Number(value) : NaN);
    if (!isFinite(number))
        number = Number(fallback);
    if (!isFinite(number))
        number = min;
    if (number < min)
        number = min;
    if (number > max)
        number = max;
    if (integer)
        number = Math.round(number);
    return number;
}

function boolOr(value, fallback) {
    if (typeof value === "boolean")
        return value;
    if (value === 1 || value === "1")
        return true;
    if (value === 0 || value === "0")
        return false;
    if (typeof value === "string") {
        var text = value.trim().toLowerCase();
        if (text === "true" || text === "on")
            return true;
        if (text === "false" || text === "off")
            return false;
    }
    return fallback === true;
}

function cleanText(value, fallback, maxLength) {
    if (typeof value !== "string")
        return fallback;
    var text = value.trim();
    if (text.length === 0)
        return fallback;
    if (text.length > maxLength)
        text = text.slice(0, maxLength);
    return text;
}

function crtBool(value, fallback) {
    if (typeof value === "boolean")
        return value;
    if (value === 1 || value === "1")
        return true;
    if (value === 0 || value === "0")
        return false;
    if (typeof value === "string") {
        var text = value.trim().toLowerCase();
        if (text === "true" || text === "on" || text === "yes")
            return true;
        if (text === "false" || text === "off" || text === "no"
                || text === "")
            return false;
    }
    return fallback === true;
}

// Normaliza y acota los valores CRT opcionales. Acepta un objeto parcial y
// completa el resto con `fallback` (o DEFAULT_CRT). enabled es booleano y
// siempre arranca en false en los perfiles de fábrica; el usuario lo activa.
function normalizeCrt(value, fallback) {
    var base = isPlainRecord(fallback) ? fallback : DEFAULT_CRT;
    var input = isPlainRecord(value) ? value : {};
    function pick(key) {
        var candidate = ownValue(input, key);
        if (candidate !== undefined && candidate !== null)
            return candidate;
        var fromBase = ownValue(base, key);
        if (fromBase !== undefined && fromBase !== null)
            return fromBase;
        return DEFAULT_CRT[key];
    }
    function num(key, min, max, integer) {
        var fb = ownValue(base, key);
        if (fb === undefined || fb === null)
            fb = DEFAULT_CRT[key];
        return clampedNumber(pick(key), fb, min, max, integer);
    }
    function flag(key) {
        var fb = ownValue(base, key);
        if (typeof fb !== "boolean")
            fb = DEFAULT_CRT[key] === true;
        return crtBool(pick(key), fb);
    }
    return {
        enabled: flag("enabled"),
        scanlines: num("scanlines", 0, 1, false),
        grain: num("grain", 0, 1, false),
        vignette: num("vignette", 0, 1, false),
        frame: num("frame", 0, 1, false),
        beam: flag("beam"),
        beamOpacity: num("beamOpacity", 0, 1, false),
        beamDuration: num("beamDuration", 1, 120, false),
        flicker: flag("flicker"),
        scanlineStep: num("scanlineStep", 1, 16, true),
        cornerArm: num("cornerArm", 0, 64, true),
        glow: num("glow", 0, 1, false)
    };
}

function crtOf(profileOrId) {
    var p = profileSource(profileOrId);
    var raw = p && p.crt !== undefined ? p.crt : DEFAULT_CRT;
    return normalizeCrt(raw, DEFAULT_CRT);
}

// Medios del héroe: opacidad de la imagen y del tinte (0..1) y rol o hex
// opcional para el color del tinte (null usa surfaceContainer del tema).
function mediaOf(profileOrId) {
    var p = profileSource(profileOrId);
    var raw = p && isPlainRecord(p.media) ? p.media : {};
    var image = clampedNumber(ownValue(raw, "imageOpacity"),
        DEFAULT_MEDIA.imageOpacity, 0, 1, false);
    var tint = clampedNumber(ownValue(raw, "tintOpacity"),
        DEFAULT_MEDIA.tintOpacity, 0, 1, false);
    var rawTint = ownValue(raw, "tintColor");
    var tintColor = null;
    if (typeof rawTint === "string" && rawTint.trim().length > 0)
        tintColor = sanitizeColorRef(rawTint, null);
    return {
        imageOpacity: image,
        tintOpacity: tint,
        tintColor: tintColor
    };
}

function iconsOf(profileOrId) {
    var p = profileSource(profileOrId);
    return p && p.icons === "pixel" ? "pixel" : "line";
}

function accentInk(accent, colors) {
    var candidates = [];
    function add(value) {
        if (!isHexColor(value))
            return;
        var hex = normalizeColor(value);
        if (candidates.indexOf(hex) < 0)
            candidates.push(hex);
    }
    add(colors.on_accent);
    add(colors.fgPrimary);
    add(colors.void);
    add(colors.ink);
    add("#050605");
    add("#000000");
    add("#ffffff");
    add(colors.cream);
    add(colors.text);
    add(colors.bone);
    var preferred = isHexColor(colors.on_accent)
        ? normalizeColor(colors.on_accent)
        : (isHexColor(colors.fgPrimary)
            ? normalizeColor(colors.fgPrimary) : null);
    if (preferred && contrastRatio(preferred, accent) >= 4.5)
        return preferred;
    var best = preferred || "#000000";
    var bestScore = contrastRatio(best, accent);
    for (var i = 0; i < candidates.length; ++i) {
        var score = contrastRatio(candidates[i], accent);
        if (score > bestScore + 0.0001) {
            best = candidates[i];
            bestScore = score;
        }
    }
    return best;
}

// Devuelve una copia del perfil con el acento recoloreado usando las
// fórmulas color-mix de ReCord: signalHot 80/20 con tint, signalSoft 58/42,
// signalDim 76 % + negro 24 %, signalDeep 50/50 con negro, oxide 70 % + #300
// al 30 %, link = signalSoft, accent_hover = signalHot. La tinta de los
// controles (fgPrimary/on_accent/overPrimary) se elige legible (>= 4.5:1).
function withAccent(profileOrId, accentHex) {
    var source = profileSource(profileOrId);
    var p = cloneValue(source);
    var hasColors = isPlainRecord(p.colors);
    var colors = hasColors ? cloneValue(p.colors) : null;
    var originalAccent = null;
    if (colors) {
        if (isHexColor(colors.primary))
            originalAccent = normalizeColor(colors.primary);
        else if (isHexColor(colors.accent))
            originalAccent = normalizeColor(colors.accent);
        else if (isHexColor(colors.signal))
            originalAccent = normalizeColor(colors.signal);
    }
    var accent;
    if (isHexColor(accentHex))
        accent = normalizeColor(accentHex);
    else if (originalAccent)
        accent = originalAccent;
    else
        return p;
    if (!colors)
        colors = {};
    var tint = isHexColor(colors.tint) ? normalizeColor(colors.tint) : "#ffffff";
    var panel = isHexColor(colors.panel) ? normalizeColor(colors.panel)
        : (isHexColor(colors.surfaceContainer)
            ? normalizeColor(colors.surfaceContainer)
            : (isHexColor(colors.surface)
                ? normalizeColor(colors.surface) : "#141218"));
    var ink = accentInk(accent, colors);
    var signalHot = mixHexColors(accent, tint, 0.20);
    var signalSoft = mixHexColors(accent, tint, 0.42);
    var signalDim = mixHexColors(accent, "#000000", 0.24);
    var signalDeep = mixHexColors(accent, "#000000", 0.50);
    var oxide = mixHexColors(accent, "#330000", 0.30);
    colors.primary = accent;
    colors.accent = accent;
    colors.signal = accent;
    colors.signalHot = signalHot;
    colors.signalSoft = signalSoft;
    colors.signalDim = signalDim;
    colors.signalDeep = signalDeep;
    colors.oxide = oxide;
    colors.accent_hover = signalHot;
    colors.accent_soft = accent + "29";
    colors.link = signalSoft;
    colors.surfaceTint = accent;
    colors.primaryContainer = mixHexColors(panel, accent, 0.16);
    colors.primaryFixed = signalSoft;
    colors.primaryFixedDim = signalDim;
    colors.fgPrimary = ink;
    colors.onPrimary = ink;
    colors.overPrimary = ink;
    colors.on_accent = ink;
    p.colors = colors;
    // Un acento propio sólo se ve en modo "profile"; si el perfil estaba
    // derivando de la paleta activa/fondo, vuelve a sus colores.
    p.paletteMode = "profile";
    return p;
}

function sanitizeStops(raw, fallbackStops) {
    var out = [];
    if (Array.isArray(raw)) {
        for (var i = 0; i < raw.length && out.length < 8; ++i) {
            var entry = raw[i];
            var colorRef = null;
            var position = 0;
            if (Array.isArray(entry)) {
                colorRef = sanitizeColorRef(entry[0], null);
                position = entry.length > 1 ? entry[1] : 0;
            } else if (isPlainRecord(entry)) {
                colorRef = sanitizeColorRef(ownValue(entry, "color"), null);
                position = ownValue(entry, "position");
            }
            if (!colorRef)
                continue;
            out.push([colorRef, clampedNumber(position, 0, 0, 1, false)]);
        }
    }
    if (out.length === 0) {
        if (Array.isArray(fallbackStops)) {
            var fallback = [];
            for (var j = 0; j < fallbackStops.length && fallback.length < 8; ++j) {
                var source = fallbackStops[j];
                var ref = null;
                var pos = 0;
                if (Array.isArray(source)) {
                    ref = sanitizeColorRef(source[0], "surface") || "surface";
                    pos = source.length > 1 ? source[1] : 0;
                } else if (isPlainRecord(source)) {
                    ref = sanitizeColorRef(ownValue(source, "color"), "surface")
                        || "surface";
                    pos = ownValue(source, "position");
                }
                if (!ref)
                    continue;
                fallback.push([ref, clampedNumber(pos, 0, 0, 1, false)]);
            }
            if (fallback.length > 0) {
                fallback.sort(function(a, b) { return a[1] - b[1]; });
                return fallback;
            }
        }
        return [["surface", 0]];
    }
    out.sort(function(a, b) { return a[1] - b[1]; });
    return out;
}

function sanitizeSurface(input, base) {
    var fallback = isPlainRecord(base) ? base : solid("surface", 1, "outline", 0);
    var src = isPlainRecord(input) ? input : {};
    var fallbackKind = SURFACE_KINDS.indexOf(fallback.kind) >= 0
        ? fallback.kind : "solid";
    var kind = SURFACE_KINDS.indexOf(ownValue(src, "kind")) >= 0
        ? ownValue(src, "kind") : fallbackKind;
    var fallbackOpacity = clampedNumber(fallback.opacity, 1, 0, 1, false);
    var fallbackAngle = clampedNumber(fallback.angle, 0, -360, 360, false);
    var fallbackCX = clampedNumber(fallback.centerX, 0.5, 0, 1, false);
    var fallbackCY = clampedNumber(fallback.centerY, 0.5, 0, 1, false);
    var opacityValue = ownValue(src, "opacity");
    var opacity = clampedNumber(opacityValue !== undefined ? opacityValue : fallbackOpacity,
        fallbackOpacity, 0, 1, false);
    var angleValue = ownValue(src, "angle");
    var angle = clampedNumber(angleValue !== undefined ? angleValue : fallbackAngle,
        fallbackAngle, -360, 360, false);
    var cxValue = ownValue(src, "centerX");
    var centerX = clampedNumber(cxValue !== undefined ? cxValue : fallbackCX,
        fallbackCX, 0, 1, false);
    var cyValue = ownValue(src, "centerY");
    var centerY = clampedNumber(cyValue !== undefined ? cyValue : fallbackCY,
        fallbackCY, 0, 1, false);
    var stops = sanitizeStops(ownValue(src, "stops"), fallback.stops);
    var inputHt = ownValue(src, "halftone");
    var halftone = null;
    if (inputHt !== null && (kind === "halftone" || inputHt !== undefined
            || isPlainRecord(fallback.halftone))) {
        var hb = isPlainRecord(fallback.halftone) ? fallback.halftone : {
            dotMin: 0, dotMax: 2, start: 0, end: 1,
            dotColor: "primary", backgroundColor: "surface"
        };
        var hi = isPlainRecord(inputHt) ? inputHt : {};
        var pickHt = function(key) {
            var value = ownValue(hi, key);
            return value !== undefined ? value : ownValue(hb, key);
        };
        halftone = {
            dotMin: clampedNumber(pickHt("dotMin"), hb.dotMin, 0, 16, false),
            dotMax: clampedNumber(pickHt("dotMax"), hb.dotMax, 0, 16, false),
            start: clampedNumber(pickHt("start"), hb.start, 0, 1, false),
            end: clampedNumber(pickHt("end"), hb.end, 0, 1, false),
            dotColor: sanitizeColorRef(pickHt("dotColor"), "primary") || "primary",
            backgroundColor: sanitizeColorRef(pickHt("backgroundColor"), "surface")
                || "surface"
        };
    }
    var fb = isPlainRecord(fallback.border) ? fallback.border : {
        color: "outline", width: 0
    };
    var bi = isPlainRecord(ownValue(src, "border")) ? ownValue(src, "border") : {};
    var borderColorValue = ownValue(bi, "color");
    var borderWidthValue = ownValue(bi, "width");
    var fallbackWidth = clampedNumber(fb.width, 0, 0, 16, false);
    var border = {
        color: sanitizeColorRef(borderColorValue !== undefined
            ? borderColorValue : fb.color, "outline") || "outline",
        width: clampedNumber(borderWidthValue !== undefined
            ? borderWidthValue : fallbackWidth, fallbackWidth, 0, 16, false)
    };
    var itemValue = ownValue(src, "itemColor");
    var itemColor = sanitizeColorRef(itemValue !== undefined
        ? itemValue : fallback.itemColor, "fgSurface") || "fgSurface";
    var out = {
        kind: kind,
        opacity: opacity,
        angle: angle,
        centerX: centerX,
        centerY: centerY,
        stops: stops,
        border: border,
        itemColor: itemColor
    };
    if (halftone)
        out.halftone = halftone;
    return out;
}

function sanitizeColorMap(input, baseColors) {
    var out = isPlainRecord(baseColors) ? cloneValue(baseColors) : null;
    var hadBase = out !== null;
    if (isPlainRecord(input)) {
        if (!out)
            out = {};
        var keys = Object.keys(input);
        for (var i = 0; i < keys.length && i < 512; ++i) {
            var key = keys[i];
            if (!isSafeRoleName(key))
                continue;
            var value = storedHex(ownValue(input, key));
            if (value !== null)
                out[key] = value;
        }
    }
    if (!hadBase && out !== null && Object.keys(out).length === 0)
        return null;
    return out;
}

function sanitizeShadows(input, base) {
    var fb = isPlainRecord(base) ? base : {
        opacity: 0.3, blur: 0.45, offsetX: 0, offsetY: 2, color: "#000000"
    };
    var src = isPlainRecord(input) ? input : {};
    function pick(key) {
        var value = ownValue(src, key);
        return value !== undefined ? value : ownValue(fb, key);
    }
    return {
        opacity: clampedNumber(pick("opacity"), fb.opacity, 0, 1, false),
        blur: clampedNumber(pick("blur"), fb.blur, 0, 1, false),
        offsetX: clampedNumber(pick("offsetX"), fb.offsetX, -64, 64, false),
        offsetY: clampedNumber(pick("offsetY"), fb.offsetY, -64, 64, false),
        color: storedHex(pick("color")) || storedHex(fb.color) || "#000000"
    };
}

function sanitizeFonts(input, base) {
    var fb = isPlainRecord(base) ? base : {
        kind: "sans", family: "Noto Sans Display", serif: "Noto Serif",
        jp: "Noto Sans CJK JP", mono: "Noto Sans Mono", size: 13
    };
    var src = isPlainRecord(input) ? input : {};
    var kindValue = ownValue(src, "kind");
    var kind = ["sans", "condensed", "mono"].indexOf(kindValue) >= 0
        ? kindValue : (["sans", "condensed", "mono"].indexOf(fb.kind) >= 0
            ? fb.kind : "sans");
    function text(key) {
        var value = ownValue(src, key);
        return cleanText(value !== undefined ? value : ownValue(fb, key),
            cleanText(ownValue(fb, key), "Noto Sans Display", 120), 120);
    }
    var sizeValue = ownValue(src, "size");
    return {
        kind: kind,
        family: text("family"),
        serif: text("serif"),
        jp: text("jp"),
        mono: text("mono"),
        size: Math.round(clampedNumber(sizeValue !== undefined
            ? sizeValue : fb.size, fb.size, 8, 32, true))
    };
}

function sanitizeBar(input, base) {
    var fb = isPlainRecord(base) ? base : {
        shape: "lip", pillStyle: "default", frame: false,
        frameThickness: 0, showBorder: false, showShadow: true,
        contain: false, squished: false, position: "top", transparent: false
    };
    var src = isPlainRecord(input) ? input : {};
    function pick(key) {
        var value = ownValue(src, key);
        return value !== undefined ? value : ownValue(fb, key);
    }
    var shapeValue = pick("shape");
    var allowedShapes = ["lip", "contained", "pill", "bezel", "island"];
    var fallbackShape = allowedShapes.indexOf(fb.shape) >= 0 ? fb.shape : "lip";
    var shape = allowedShapes.indexOf(shapeValue) >= 0
        ? shapeValue : fallbackShape;
    var pillValue = pick("pillStyle");
    var fallbackPill = fb.pillStyle === "squished" ? "squished" : "default";
    var pillStyle = (pillValue === "squished" || pillValue === "default")
        ? pillValue : (boolOr(pick("squished"), false)
            ? "squished" : fallbackPill);
    var positionValue = pick("position");
    var allowedPositions = ["top", "bottom", "left", "right"];
    var fallbackPosition = allowedPositions.indexOf(fb.position) >= 0
        ? fb.position : "top";
    var position = allowedPositions.indexOf(positionValue) >= 0
        ? positionValue : fallbackPosition;
    return {
        shape: shape,
        pillStyle: pillStyle,
        frame: boolOr(pick("frame"), false),
        frameThickness: clampedNumber(pick("frameThickness"),
            fb.frameThickness, 0, 24, false),
        showBorder: boolOr(pick("showBorder"), false),
        showShadow: boolOr(pick("showShadow"), true),
        contain: boolOr(pick("contain"), false),
        squished: pillStyle === "squished",
        position: position,
        transparent: boolOr(pick("transparent"), false)
    };
}

function sanitizeDock(input, base) {
    var fb = isPlainRecord(base) ? base : {
        variant: "default", margin: 4, spacing: 4, position: "bottom"
    };
    var src = isPlainRecord(input) ? input : {};
    function pick(key) {
        var value = ownValue(src, key);
        return value !== undefined ? value : ownValue(fb, key);
    }
    var variantValue = pick("variant");
    var allowedVariants = ["default", "floating", "integrated", "pill", "bezel"];
    var fallbackVariant = allowedVariants.indexOf(fb.variant) >= 0
        ? fb.variant : "default";
    var variant = allowedVariants.indexOf(variantValue) >= 0
        ? variantValue : fallbackVariant;
    var positionValue = pick("position");
    var allowedPositions = ["top", "bottom", "left", "right"];
    var fallbackPosition = allowedPositions.indexOf(fb.position) >= 0
        ? fb.position : "bottom";
    var position = allowedPositions.indexOf(positionValue) >= 0
        ? positionValue : fallbackPosition;
    return {
        variant: variant,
        margin: clampedNumber(pick("margin"), fb.margin, 0, 64, false),
        spacing: clampedNumber(pick("spacing"), fb.spacing, 0, 64, false),
        position: position
    };
}

function nextRiceId(baseProfileOrId) {
    var baseKey = builtinCanonicalId(baseProfileOrId);
    if (baseKey === null) {
        var source = profileSource(baseProfileOrId);
        baseKey = builtinCanonicalId(source && source.baseProfile);
        if (baseKey === null)
            baseKey = DEFAULT_PROFILE;
    }
    var stem = "rice-" + baseKey;
    if (!findCustomRaw(stem) && !isBuiltinId(stem))
        return stem;
    for (var n = 2; n < 1000; ++n) {
        var candidate = stem + "-" + n;
        if (!findCustomRaw(candidate) && !isBuiltinId(candidate))
            return candidate;
    }
    return stem + "-" + Date.now();
}

// Convierte una entrada de rices.json (o un objeto del editor) en un perfil
// custom completo y seguro: id "rice-...", builtin:false, baseProfile
// builtin válido, sin prototipos raros y con todos los valores acotados. Si
// faltan campos se completan desde el perfil base. Devuelve null si el id o
// la entrada no son válidos.
function sanitizeCustomProfile(input, fallbackBaseId, baseOverride) {
    if (!isPlainRecord(input))
        return null;
    var rawId = ownValue(input, "id");
    var id = typeof rawId === "string" ? rawId.trim().toLowerCase() : "";
    if (!CUSTOM_ID_PATTERN.test(id) || isBuiltinId(id))
        return null;
    var requestedBase = ownValue(input, "baseProfile");
    var baseKey = builtinCanonicalId(requestedBase);
    if (baseKey === null)
        baseKey = builtinCanonicalId(fallbackBaseId);
    if (baseKey === null)
        baseKey = DEFAULT_PROFILE;
    var base = isPlainRecord(baseOverride)
        ? baseOverride : rawProfile(baseKey);

    var palette = base.palette;
    var paletteValue = ownValue(input, "palette");
    if (paletteValue === null)
        palette = null;
    else if (typeof paletteValue === "string"
            && PALETTE_STYLES.indexOf(paletteValue) >= 0)
        palette = paletteValue;

    var roundnessValue = ownValue(input, "roundness");
    var roundness = Math.round(clampedNumber(roundnessValue !== undefined
        ? roundnessValue : base.roundness, base.roundness, 0, 48, true));
    var cornersValue = ownValue(input, "corners");
    var corners = cornersValue === "cut" ? "cut"
        : (cornersValue === "round" ? "round"
            : (base.corners === "cut" ? "cut" : "round"));
    var chamfer = 0;
    if (corners === "cut") {
        roundness = 0;
        var baseChamfer = base.chamfer > 0 ? base.chamfer : 8;
        var chamferValue = ownValue(input, "chamfer");
        chamfer = Math.round(clampedNumber(chamferValue !== undefined
            ? chamferValue : baseChamfer, baseChamfer, 1, 64, true));
    }
    var screenValue = ownValue(input, "screenCorners");
    var screenCorners = screenValue === undefined
        ? base.screenCorners === true : boolOr(screenValue, base.screenCorners === true);
    if (roundness === 0 || corners === "cut")
        screenCorners = false;

    var baseSurfaces = isPlainRecord(base.surfaces) ? base.surfaces : {};
    var inputSurfaces = isPlainRecord(ownValue(input, "surfaces"))
        ? ownValue(input, "surfaces") : {};
    var surfaces = {};
    for (var v = 0; v < SURFACE_VARIANTS.length; ++v) {
        var variant = SURFACE_VARIANTS[v];
        var baseVariant = isPlainRecord(baseSurfaces[variant])
            ? baseSurfaces[variant] : baseSurfaces.common;
        var inputVariant = ownValue(inputSurfaces, variant);
        surfaces[variant] = sanitizeSurface(
            isPlainRecord(inputVariant) ? inputVariant : undefined,
            baseVariant);
    }

    var baseMedia = mediaOf(base);
    var mediaInput = isPlainRecord(ownValue(input, "media"))
        ? ownValue(input, "media") : {};
    var imageValue = ownValue(mediaInput, "imageOpacity");
    var tintValue = ownValue(mediaInput, "tintOpacity");
    var tintRef = ownValue(mediaInput, "tintColor");
    var tintColor = baseMedia.tintColor;
    if (tintRef !== undefined) {
        if (tintRef === null || tintRef === "")
            tintColor = null;
        else
            tintColor = sanitizeColorRef(tintRef, baseMedia.tintColor);
    }
    var media = {
        imageOpacity: clampedNumber(imageValue !== undefined
            ? imageValue : baseMedia.imageOpacity, baseMedia.imageOpacity,
            0, 1, false),
        tintOpacity: clampedNumber(tintValue !== undefined
            ? tintValue : baseMedia.tintOpacity, baseMedia.tintOpacity,
            0, 1, false),
        tintColor: tintColor
    };

    var iconsValue = ownValue(input, "icons");
    var icons = iconsValue === "pixel" ? "pixel"
        : (iconsValue === "line" ? "line"
            : (base.icons === "pixel" ? "pixel" : "line"));

    var baseCrt = normalizeCrt(base.crt, DEFAULT_CRT);
    var crtValue = ownValue(input, "crt");
    var crt = normalizeCrt(crtValue !== undefined ? crtValue : baseCrt, baseCrt);

    var colors = sanitizeColorMap(ownValue(input, "colors"), base.colors);
    var paletteMode = normalizePaletteMode(
        ownValue(input, "paletteMode"), paletteModeOf(base));

    var out = {
        id: id,
        name: cleanText(ownValue(input, "name"), base.name, 80),
        kanji: cleanText(ownValue(input, "kanji"), base.kanji, 12),
        description: cleanText(ownValue(input, "description"),
            base.description, 600),
        builtin: false,
        baseProfile: baseKey,
        palette: palette,
        paletteMode: paletteMode,
        colors: colors,
        roundness: roundness,
        corners: corners,
        chamfer: chamfer,
        screenCorners: screenCorners,
        shadows: sanitizeShadows(ownValue(input, "shadows"), base.shadows),
        fonts: sanitizeFonts(ownValue(input, "fonts"), base.fonts),
        bar: sanitizeBar(ownValue(input, "bar"), base.bar),
        dock: sanitizeDock(ownValue(input, "dock"), base.dock),
        icons: icons,
        media: media,
        crt: crt,
        surfaces: surfaces
    };
    if (base.corner !== undefined)
        out.corner = cloneValue(base.corner);
    if (base.steps !== undefined)
        out.steps = cloneValue(base.steps);
    return out;
}

// Sanea un override de perfil integrado conservando su id builtin y
// builtin:true. Siempre parte del perfil de fábrica, nunca del override
// anterior, para que restablecer un campo no arrastre valores viejos.
function sanitizeBuiltinOverride(input, builtinId) {
    if (!isPlainRecord(input))
        return null;
    var baseKey = builtinCanonicalId(builtinId);
    if (baseKey === null)
        return null;
    var base = factoryRawProfile(baseKey);
    if (!base)
        return null;
    var synthetic = cloneValue(input);
    synthetic.id = "rice-override";
    synthetic.baseProfile = baseKey;
    var sanitized = sanitizeCustomProfile(synthetic, baseKey, base);
    if (!sanitized)
        return null;
    sanitized.id = baseKey;
    sanitized.builtin = true;
    delete sanitized.baseProfile;
    return sanitized;
}

function createRiceProfile(baseProfileOrId, id, fields) {
    var source = profileSource(baseProfileOrId);
    var baseKey = builtinCanonicalId(baseProfileOrId);
    var sourceIsCustom = !isBuiltinId(baseProfileOrId)
        && isPlainRecord(source);
    if (baseKey === null) {
        var sourceBase = source && source.baseProfile;
        baseKey = builtinCanonicalId(sourceBase);
        if (baseKey === null)
            baseKey = DEFAULT_PROFILE;
    }
    var input = {};
    if (sourceIsCustom && isPlainRecord(source)) {
        var sourceCopy = cloneValue(source);
        var sourceKeys = Object.keys(sourceCopy);
        for (var s = 0; s < sourceKeys.length; ++s) {
            var sourceKey = sourceKeys[s];
            if (sourceKey === "__proto__" || sourceKey === "constructor"
                    || sourceKey === "prototype")
                continue;
            input[sourceKey] = sourceCopy[sourceKey];
        }
    }
    if (isPlainRecord(fields)) {
        var keys = Object.keys(fields);
        for (var i = 0; i < keys.length; ++i) {
            var key = keys[i];
            if (key === "__proto__" || key === "constructor"
                    || key === "prototype")
                continue;
            input[key] = fields[key];
        }
    }
    var wantedId = typeof id === "string" && id.trim().length > 0
        ? id.trim().toLowerCase() : "";
    if (!isRiceId(wantedId))
        wantedId = nextRiceId(baseKey);
    input.id = wantedId;
    input.baseProfile = baseKey;
    return sanitizeCustomProfile(input, baseKey);
}

function createRice(baseId, id, name, kanji, description) {
    var source = profileSource(baseId);
    var baseKey = builtinCanonicalId(baseId);
    if (baseKey === null) {
        baseKey = builtinCanonicalId(source && source.baseProfile);
        if (baseKey === null)
            baseKey = DEFAULT_PROFILE;
    }
    var fields = {};
    if (!isBuiltinId(baseId) && isPlainRecord(source)) {
        var copy = cloneValue(source);
        var keys = Object.keys(copy);
        for (var i = 0; i < keys.length; ++i) {
            var key = keys[i];
            if (key === "__proto__" || key === "constructor"
                    || key === "prototype")
                continue;
            fields[key] = copy[key];
        }
    }
    fields.name = name === undefined || name === null
        ? (fields.name || source.name) : name;
    fields.kanji = kanji === undefined || kanji === null
        ? (fields.kanji || source.kanji) : kanji;
    fields.description = description === undefined || description === null
        ? (fields.description || source.description) : description;
    return createRiceProfile(baseKey, id, fields);
}

// Normaliza la fuente de paleta del perfil (profile|active|wallpaper). Si el
// valor no es válido cae al respaldo normalizado y, en última instancia, a
// "profile".
function normalizePaletteMode(value, fallback) {
    var key = typeof value === "string"
        ? value.trim().toLowerCase() : "";
    if (PALETTE_MODES.indexOf(key) >= 0)
        return key;
    var fb = typeof fallback === "string"
        ? fallback.trim().toLowerCase() : "";
    if (PALETTE_MODES.indexOf(fb) >= 0)
        return fb;
    return "profile";
}

function paletteModeOf(profileOrId) {
    var p = profileSource(profileOrId);
    return normalizePaletteMode(p && p.paletteMode, "profile");
}

// true si el perfil aporta colores propios y su modo permite usarlos.
function hasOwnPalette(profileOrId) {
    var p = profileSource(profileOrId);
    return paletteModeOf(p) === "profile"
        && isPlainRecord(p && p.colors)
        && Object.keys(p.colors).length > 0;
}

function paletteStyle(profileOrId) {
    var p = profileSource(profileOrId);
    return p.palette ? String(p.palette) : null;
}

// Perfiles que se pintan con un shader de máscara (ShaderEffect) en
// StyledSurface. Comparten alto consumo de GPU y la UI los marca como tales.
var SHADER_PROFILES = {
    comic: "comic",
    "tinta-mamba": "comic",
    pixel: "pixel",
    "pixel-mamba": "pixel",
    acuarela: "acuarela",
    "acuarela-mamba": "acuarela",
    crt: "crt",
    "neon-glass": "neon-glass",
    "cristal-anime": "anime-glass",
    "mamba-anime": "anime-glass",
    "marea-ukiyo": "ukiyo",
    "musgo-umbrio": "musgo",
    "yume-pastel": "yume",
    "tetsu-oni": "tetsu",
    "duelo-arcade": "duelo",
    "hud-orbital": "orbital",
    "nacar-lunar": "nacar",
    "cauce-de-luz": "cauce"
};

// Devuelve el tipo de shader del perfil ("" si es una superficie normal).
function shaderOf(profileOrId) {
    var p = profileSource(profileOrId);
    if (!p)
        return "";
    var id = typeof profileOrId === "string"
        ? normalizeId(profileOrId) : normalizeId(p.id);
    if (Object.prototype.hasOwnProperty.call(SHADER_PROFILES, id))
        return SHADER_PROFILES[id];
    var base = p.baseProfile ? String(p.baseProfile) : "";
    if (base && base !== p.id) {
        var baseId = normalizeId(base);
        if (Object.prototype.hasOwnProperty.call(SHADER_PROFILES, baseId))
            return SHADER_PROFILES[baseId];
    }
    return "";
}

function usesShader(profileOrId) {
    return shaderOf(profileOrId) !== "";
}

// Alias explícito para la insignia «Alto consumo» del selector y editor.
function isHighConsumption(profileOrId) {
    return usesShader(profileOrId);
}

// Perfil que pinta una textura multimedia elegida por el usuario en sus
// superficies (imagen, GIF, vídeo o enlace). Los rices derivados la heredan.
var TEXTURE_PROFILES = { texture: true };

function usesTexture(profileOrId) {
    var p = profileSource(profileOrId);
    if (!p)
        return false;
    var id = typeof profileOrId === "string"
        ? normalizeId(profileOrId) : normalizeId(p.id);
    if (Object.prototype.hasOwnProperty.call(TEXTURE_PROFILES, id))
        return true;
    var base = p.baseProfile ? normalizeId(String(p.baseProfile)) : "";
    return base !== "" && Object.prototype.hasOwnProperty.call(
        TEXTURE_PROFILES, base);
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
    if (profileOrId && typeof profileOrId === "object" && profileOrId.colors) {
        if (normalizePaletteMode(profileOrId.paletteMode, "profile") === "profile")
            overrides = profileOrId.colors;
    } else if (typeof profileOrId === "string" && isValidId(profileOrId)) {
        var p = rawProfile(profileOrId);
        if (paletteModeOf(p) === "profile")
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

function hexChannels(value) {
    var hex = normalizeColor(value, "#000000").slice(1);
    return [
        parseInt(hex.slice(0, 2), 16) / 255,
        parseInt(hex.slice(2, 4), 16) / 255,
        parseInt(hex.slice(4, 6), 16) / 255
    ];
}

function hslToHex(hue, saturation, lightness) {
    var h = ((hue % 1) + 1) % 1;
    var s = clamp01(saturation);
    var l = clamp01(lightness);
    var r = l;
    var g = l;
    var b = l;
    if (s > 0.0001) {
        var q = l < 0.5 ? l * (1 + s) : l + s - l * s;
        var p = 2 * l - q;
        function channel(t) {
            var v = ((t % 1) + 1) % 1;
            if (v * 6 < 1)
                return p + (q - p) * v * 6;
            if (v * 2 < 1)
                return q;
            if (v * 3 < 2)
                return p + (q - p) * (2 / 3 - v) * 6;
            return p;
        }
        r = channel(h + 1 / 3);
        g = channel(h);
        b = channel(h - 1 / 3);
    }
    return "#" + byteHex(Math.round(r * 255))
        + byteHex(Math.round(g * 255))
        + byteHex(Math.round(b * 255));
}

function hexToHsl(value) {
    var channels = hexChannels(value);
    var r = channels[0];
    var g = channels[1];
    var b = channels[2];
    var max = Math.max(r, g, b);
    var min = Math.min(r, g, b);
    var l = (max + min) / 2;
    var h = 0;
    var s = 0;
    if (max !== min) {
        var d = max - min;
        s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
        if (max === r)
            h = (g - b) / d + (g < b ? 6 : 0);
        else if (max === g)
            h = (b - r) / d + 2;
        else
            h = (r - g) / d + 4;
        h /= 6;
    }
    return { h: h, s: s, l: l };
}

function lightenHex(value, amount) {
    var hsl = hexToHsl(value);
    return hslToHex(hsl.h, hsl.s, clamp01(hsl.l + amount));
}

// Contraste WCAG entre dos colores hex: se usa para que itemColor siempre sea
// legible sobre las superficies de control, también cuando una receta real de
// Ambxst mezcla paradas claras y oscuras o aplica opacidad.
function hexLuminance(hex) {
    var value = normalizeColor(hex, "#000000").slice(1);
    var channels = [
        parseInt(value.slice(0, 2), 16) / 255,
        parseInt(value.slice(2, 4), 16) / 255,
        parseInt(value.slice(4, 6), 16) / 255
    ];
    function linear(channel) {
        return channel <= 0.03928
            ? channel / 12.92
            : Math.pow((channel + 0.055) / 1.055, 2.4);
    }
    return 0.2126 * linear(channels[0])
        + 0.7152 * linear(channels[1])
        + 0.0722 * linear(channels[2]);
}

function contrastRatio(first, second) {
    var a = hexLuminance(first);
    var b = hexLuminance(second);
    var lighter = Math.max(a, b);
    var darker = Math.min(a, b);
    return (lighter + 0.05) / (darker + 0.05);
}

function minimumContrast(color, samples) {
    if (samples.length === 0)
        return 21;
    var worst = 21;
    for (var i = 0; i < samples.length; ++i) {
        var ratio = contrastRatio(color, samples[i]);
        if (ratio < worst)
            worst = ratio;
    }
    return worst;
}

// Elige la tinta de la superficie: respeta el itemColor de la receta si ya
// tiene contraste suficiente (>= 3:1, umbral AA para controles/UI) contra las
// paradas efectivas; si no, prueba roles de tinta de la propia paleta y se
// queda con el de mayor contraste mínimo. No inventa colores: todo sale de la
// paleta resuelta.
function legibleItemColor(preferred, resolvedPalette, kind, stops, halftone, opacity) {
    var samples = [];
    if (kind === "halftone" && halftone) {
        samples.push(halftone.backgroundColor);
        samples.push(halftone.dotColor);
    } else {
        for (var s = 0; s < stops.length; ++s)
            samples.push(stops[s].color);
    }
    if (samples.length === 0)
        samples.push(resolveColor("surface", resolvedPalette, null));
    if (opacity < 0.999) {
        var backdrop = normalizeColor(
            resolvedPalette.background || resolvedPalette.surface, "#000000");
        for (var b = 0; b < samples.length; ++b)
            samples[b] = mixHexColors(backdrop, samples[b], opacity);
    }

    var base = normalizeColor(preferred, "#000000");
    var best = base;
    var bestScore = minimumContrast(base, samples);
    if (bestScore >= 3.0)
        return base;

    var roles = [
        "fgSurface", "overBackground", "fgPrimary", "overPrimary",
        "overWhite", "white", "surface", "surfaceContainerLowest",
        "surfaceContainerHighest", "shadow"
    ];
    var seen = [base];
    for (var r = 0; r < roles.length; ++r) {
        var candidate = resolvedPalette[roles[r]];
        if (!isHexColor(candidate))
            continue;
        var normalized = normalizeColor(candidate, "#000000");
        if (seen.indexOf(normalized) >= 0)
            continue;
        seen.push(normalized);
        var score = minimumContrast(normalized, samples);
        if (score > bestScore + 0.001) {
            best = normalized;
            bestScore = score;
        }
    }
    return best;
}

// ── Caché de resolución ───────────────────────────────────────────────────
// Las claves son estables respecto a las entradas que consume cada cálculo:
// - por id de perfil: id canónico + revisión del registro (los mapas índice
//   ya resuelven overrides/rices O(1));
// - por objeto de perfil: modo de paleta + colores (+ superficies si aplica),
//   para que un borrador editado o una vista previa no compartan resultado
//   con una versión anterior;
// - por paleta base: serialización de sus claves/valores.
function serializedKey(value) {
    if (value === null || value === undefined)
        return "null";
    if (typeof value !== "object")
        return typeof value + ":" + String(value);
    try {
        var text = JSON.stringify(value);
        return text === undefined ? "null" : text;
    } catch (error) {
        return "!";
    }
}

function paletteInputKey(palette) {
    return serializedKey(palette && typeof palette === "object" ? palette : {});
}

function sourcePaletteKey(profileOrId, p) {
    if (typeof profileOrId === "string")
        return "s:" + REGISTRY_REVISION + ":" + normalizeId(profileOrId);
    var mode = normalizePaletteMode(p && p.paletteMode, "profile");
    var colors = p && p.colors && typeof p.colors === "object"
        ? p.colors : null;
    return "o:" + mode + ":" + serializedKey(colors);
}

function sourceSurfacesKey(profileOrId, p) {
    if (typeof profileOrId === "string")
        return "s:" + REGISTRY_REVISION + ":" + normalizeId(profileOrId);
    var mode = normalizePaletteMode(p && p.paletteMode, "profile");
    var colors = p && p.colors && typeof p.colors === "object"
        ? p.colors : null;
    return "o:" + mode + ":" + serializedKey(colors)
        + ":" + serializedKey(p && p.surfaces);
}

function copyPalette(palette) {
    var out = {};
    var keys = Object.keys(palette);
    for (var i = 0; i < keys.length; ++i)
        out[keys[i]] = palette[keys[i]];
    return out;
}

function invalidateResolutionCaches() {
    REGISTRY_REVISION += 1;
    PALETTE_CACHE = {};
    SURFACES_CACHE = {};
    SURFACE_CACHE = {};
}

function cacheStats() {
    return {
        revision: REGISTRY_REVISION,
        paletteHits: CACHE_STATS.paletteHits,
        paletteMisses: CACHE_STATS.paletteMisses,
        surfacesHits: CACHE_STATS.surfacesHits,
        surfacesMisses: CACHE_STATS.surfacesMisses,
        surfaceHits: CACHE_STATS.surfaceHits,
        surfaceMisses: CACHE_STATS.surfaceMisses,
        paletteEntries: Object.keys(PALETTE_CACHE).length,
        surfacesEntries: Object.keys(SURFACES_CACHE).length,
        surfaceEntries: Object.keys(SURFACE_CACHE).length
    };
}

function resetCacheStats() {
    CACHE_STATS = {
        paletteHits: 0,
        paletteMisses: 0,
        surfacesHits: 0,
        surfacesMisses: 0,
        surfaceHits: 0,
        surfaceMisses: 0
    };
}

function resolvedPaletteFor(profileOrId, p, palette, returnCopy) {
    var base = palette && typeof palette === "object" ? palette : {};
    var key = sourcePaletteKey(profileOrId, p) + "|" + serializedKey(base);
    if (Object.prototype.hasOwnProperty.call(PALETTE_CACHE, key)) {
        CACHE_STATS.paletteHits += 1;
        var hit = PALETTE_CACHE[key];
        return returnCopy ? copyPalette(hit) : hit;
    }
    CACHE_STATS.paletteMisses += 1;
    var result = computePalette(p, base);
    if (Object.keys(PALETTE_CACHE).length >= PALETTE_CACHE_LIMIT)
        PALETTE_CACHE = {};
    PALETTE_CACHE[key] = result;
    return returnCopy ? copyPalette(result) : result;
}

// Completa la paleta con los roles que usan los presets de Ambxst. Ambxst
// no pinta los roles M3 en crudo: en Colors.qml deriva surface/surfaceBright
// mezclando background con onBackground (10 % / 20 %), y expone además
// over*, surfaceVariant, surfaceTint, *Container y *Fixed. Sin esta capa,
// los halftones de Dotsquared/Manga quedaban del mismo color que el fondo y
// los cristales de Liquid Glass perdían el contraste del cristal.
function computePalette(p, base) {
    // En "active"/"wallpaper" los colores propios quedan latentes en el
    // perfil pero no participan: la paleta se deriva de la base recibida.
    var useProfileColors = paletteModeOf(p) === "profile";
    var overrides = useProfileColors
        && p.colors && typeof p.colors === "object" ? p.colors : {};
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
    fill("white", "#ffffff");
    fill("overWhite", out.fgPrimary || "#ffffff");
    fill("overWhiteContainer", out.fgPrimary || out.fgSurface || "#ffffff");

    // Paleta extendida de Ambxst: sus plantillas de matugen mezclan estos
    // tonos con el color fuente y los usan para teñir fondos e iconos.
    var surfaceLight = hexLuminance(out.surfaceContainer || out.surface
        || out.background || "#000000") > 0.5;
    var extended = [
        ["red", 0.985, 1.0, 0.849, 0.979, 0.324, 0.424],
        ["green", 0.380, 0.432, 0.710, 0.399, 0.404, 0.296],
        ["blue", 0.664, 1.0, 0.876, 0.661, 0.253, 0.457],
        ["yellow", 0.218, 0.439, 0.665, 0.217, 0.453, 0.273],
        ["cyan", 0.526, 0.623, 0.698, 0.520, 1.0, 0.231],
        ["magenta", 0.792, 0.714, 0.835, 0.786, 0.249, 0.418]
    ];
    for (var e = 0; e < extended.length; ++e) {
        var entry = extended[e];
        var accent = surfaceLight
            ? hslToHex(entry[4], entry[5], entry[6])
            : hslToHex(entry[1], entry[2], entry[3]);
        var key = entry[0];
        var lightKey = "light" + key.charAt(0).toUpperCase() + key.slice(1);
        fill(key, accent);
        fill(lightKey, lightenHex(out[key] || accent, 0.05));
    }

    // Asegura que el resto de roles extra tengan un valor hex normalizado.
    for (var r = 0; r < EXTRA_ROLES.length; ++r) {
        var role = EXTRA_ROLES[r];
        if (out[role] === undefined)
            out[role] = resolveColorSeen(role, merged, null, []);
    }

    return out;
}

function resolvePalette(profileOrId, palette) {
    var p = profileSource(profileOrId);
    return resolvedPaletteFor(profileOrId, p, palette, true);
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
        itemColor: legibleItemColor(
            resolveColor(raw.itemColor || "fgSurface", resolvedPalette, null),
            resolvedPalette, kind, stops, ht, opacity),
        color: stops[0].color
    };
}

function resolveSurface(profileOrId, variant, palette) {
    var p = profileSource(profileOrId);
    var key = sourceSurfacesKey(profileOrId, p) + "|"
        + paletteInputKey(palette) + "|" + String(variant || "card");
    if (Object.prototype.hasOwnProperty.call(SURFACE_CACHE, key)) {
        CACHE_STATS.surfaceHits += 1;
        return cloneValue(SURFACE_CACHE[key]);
    }
    CACHE_STATS.surfaceMisses += 1;
    var resolved = resolvedPaletteFor(profileOrId, p, palette, false);
    var surface = resolveSurfaceWithPalette(p, variant, resolved);
    if (Object.keys(SURFACE_CACHE).length >= SURFACE_CACHE_LIMIT)
        SURFACE_CACHE = {};
    SURFACE_CACHE[key] = surface;
    return cloneValue(surface);
}

function resolveSurfaces(profileOrId, palette) {
    var p = profileSource(profileOrId);
    var key = sourceSurfacesKey(profileOrId, p) + "|"
        + paletteInputKey(palette);
    if (Object.prototype.hasOwnProperty.call(SURFACES_CACHE, key)) {
        CACHE_STATS.surfacesHits += 1;
        return cloneValue(SURFACES_CACHE[key]);
    }
    CACHE_STATS.surfacesMisses += 1;
    var resolved = resolvedPaletteFor(profileOrId, p, palette, false);
    var out = {};
    for (var i = 0; i < SURFACE_VARIANTS.length; ++i) {
        var variant = SURFACE_VARIANTS[i];
        out[variant] = resolveSurfaceWithPalette(p, variant, resolved);
    }
    if (Object.keys(SURFACES_CACHE).length >= SURFACES_CACHE_LIMIT)
        SURFACES_CACHE = {};
    SURFACES_CACHE[key] = out;
    return cloneValue(out);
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
    if (dock === "island")
        dock = "floating";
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
    PALETTE_MODES: PALETTE_MODES,
    M3_TOKENS: M3_TOKENS,
    PROFILES: PROFILES,
    CUSTOM_PROFILES: CUSTOM_PROFILES,
    RECORE_ACCENTS: RECORE_ACCENTS,
    DEFAULT_CRT: DEFAULT_CRT,
    DEFAULT_MEDIA: DEFAULT_MEDIA,
    CRT_KEYS: CRT_KEYS,
    isValidId: isValidId,
    normalizeId: normalizeId,
    findProfile: findProfile,
    profile: profile,
    defaultProfile: defaultProfile,
    profiles: profiles,
    ids: ids,
    paletteStyle: paletteStyle,
    SHADER_PROFILES: SHADER_PROFILES,
    shaderOf: shaderOf,
    usesShader: usesShader,
    isHighConsumption: isHighConsumption,
    TEXTURE_PROFILES: TEXTURE_PROFILES,
    usesTexture: usesTexture,
    normalizePaletteMode: normalizePaletteMode,
    paletteModeOf: paletteModeOf,
    hasOwnPalette: hasOwnPalette,
    roundness: roundnessOf,
    radiusOf: radiusOf,
    radiusTopOf: radiusTopOf,
    cornersOf: cornersOf,
    chamferOf: chamferOf,
    isBuiltinId: isBuiltinId,
    isCustomId: isCustomId,
    isRiceId: isRiceId,
    setCustomProfiles: setCustomProfiles,
    customProfiles: customProfiles,
    setBuiltinOverrides: setBuiltinOverrides,
    builtinOverrides: builtinOverrides,
    hasBuiltinOverride: hasBuiltinOverride,
    resetBuiltinOverride: resetBuiltinOverride,
    factoryProfile: factoryProfile,
    sanitizeBuiltinOverride: sanitizeBuiltinOverride,
    sanitizeCustomProfile: sanitizeCustomProfile,
    createRiceProfile: createRiceProfile,
    createRice: createRice,
    nextRiceId: nextRiceId,
    normalizeCrt: normalizeCrt,
    crtOf: crtOf,
    mediaOf: mediaOf,
    iconsOf: iconsOf,
    isColorRole: isColorRole,
    withAccent: withAccent,
    normalizeColor: normalizeColor,
    isHexColor: isHexColor,
    resolveColor: resolveColor,
    resolvePalette: resolvePalette,
    resolveSurface: resolveSurface,
    resolveSurfaces: resolveSurfaces,
    cacheStats: cacheStats,
    resetCacheStats: resetCacheStats,
    applyShape: applyShape,
    copyProfile: copyProfile
};

if (typeof module !== "undefined" && module && module.exports)
    module.exports = StyleProfiles;
