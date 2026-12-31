"""Fuente de paleta por perfil visual: profile, active y wallpaper.

Comprueba con node la lógica pura de StyleProfiles (modos, resolución,
sanitizado de rices/overrides y withAccent), el runtime de
ThemeStyle.setProfilePaletteMode y los contratos estáticos de Theme,
ThemeStyle y MatugenPalette.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = (
    REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
)
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
PALETTE = REPOSITORY_ROOT / "theme" / "MatugenPalette.qml"


def _node_available() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _run_node_script(script: str) -> dict:
    node = _node_available()
    script = script.replace(
        "__MODULE__", json.dumps(str(STYLE_PROFILES))
    ).replace("__LOADER__", json.dumps(str(STYLE_LOADER)))
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función sin cerrar en ThemeStyle.qml: {name}")


DARK_PALETTE = r"""
const dark = {
    surface: "#141218",
    surfaceContainerLowest: "#0f0d13",
    surfaceContainerLow: "#1d1b20",
    surfaceContainer: "#211f26",
    surfaceContainerHigh: "#2b2930",
    surfaceContainerHighest: "#36343b",
    fgSurface: "#e6e0e9",
    fgSurfaceVariant: "#cac4d0",
    outline: "#938f99",
    outlineVariant: "#49454f",
    primary: "#d0bcff",
    fgPrimary: "#381e72",
    secondary: "#ccc2dc",
    tertiary: "#efb8c8",
    error: "#f2b8b5",
    errorContainer: "#8c1d18",
    fgErrorContainer: "#f9dedc"
};
const light = {
    surface: "#fdf8f3",
    surfaceContainerLowest: "#ffffff",
    surfaceContainerLow: "#faf3eb",
    surfaceContainer: "#f4ede4",
    surfaceContainerHigh: "#ede5db",
    surfaceContainerHighest: "#e5dcd1",
    fgSurface: "#1e1a16",
    fgSurfaceVariant: "#4d453d",
    outline: "#7f766d",
    outlineVariant: "#d0c5b9",
    primary: "#7a5900",
    fgPrimary: "#ffffff",
    secondary: "#6b5f2d",
    tertiary: "#4a6549",
    error: "#ba1a1a",
    errorContainer: "#ffdad6",
    fgErrorContainer: "#410002"
};
"""


def test_palette_modes_normalization_and_resolution() -> None:
    script = (
        r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
"""
        + DARK_PALETTE
        + r"""
const factory = S.profiles().map((p) => ({
    id: p.id,
    paletteMode: p.paletteMode
}));
const normalize = {
    trimLower: S.normalizePaletteMode(" Active ", "profile"),
    upper: S.normalizePaletteMode("WALLPAPER", "profile"),
    invalidFallback: S.normalizePaletteMode("raro", "wallpaper"),
    invalidAndBadFallback: S.normalizePaletteMode("raro", "nope"),
    missing: S.normalizePaletteMode(undefined, "active"),
    nullAll: S.normalizePaletteMode(null, null),
    fallbackTrim: S.normalizePaletteMode("", " Active ")
};
const modeOf = {
    factoryNeon: S.paletteModeOf("neon"),
    profileObject: S.paletteModeOf({ id: "neon", paletteMode: "wallpaper" }),
    upperObject: S.paletteModeOf({ id: "neon", paletteMode: " Active " }),
    invalidObject: S.paletteModeOf({ id: "neon", paletteMode: "raro" }),
    missingObject: S.paletteModeOf({ id: "neon" }),
    unknownId: S.paletteModeOf("no-existe")
};
const ownPalette = {
    neon: S.hasOwnPalette("neon"),
    kabuto: S.hasOwnPalette("kabuto"),
    recore: S.hasOwnPalette("recore"),
    activeNeon: S.hasOwnPalette({ id: "neon", paletteMode: "active", colors: { primary: "#35f2ff" } }),
    wallpaperRecore: S.hasOwnPalette({ id: "recore", paletteMode: "wallpaper", colors: { primary: "#e94221" } })
};
const neonProfileDark = S.resolvePalette("neon", dark);
const neonProfileLight = S.resolvePalette("neon", light);
const nordProfileDark = S.resolvePalette("nord", dark);
const dynamicDark = S.resolvePalette("kabuto", dark);
const dynamicLight = S.resolvePalette("kabuto", light);
const neonBase = S.profile("neon");
const neonActive = Object.assign({}, neonBase, { paletteMode: "active" });
const neonWallpaper = Object.assign({}, neonBase, { paletteMode: "wallpaper" });
const activeDark = S.resolvePalette(neonActive, dark);
const activeLight = S.resolvePalette(neonActive, light);
const wallDark = S.resolvePalette(neonWallpaper, dark);
const wallLight = S.resolvePalette(neonWallpaper, light);
const colorResolution = {
    profile: S.resolveColor("primary", dark, "neon"),
    activeObject: S.resolveColor("primary", dark, neonActive),
    wallpaperObject: S.resolveColor("primary", dark, neonWallpaper),
    noIdActive: S.resolveColor("primary", dark, {
        paletteMode: "active",
        colors: { primary: "#ff0000" }
    }),
    noIdProfile: S.resolveColor("primary", dark, {
        paletteMode: "profile",
        colors: { primary: "#ff0000" }
    }),
    stringOverride: (() => {
        S.setBuiltinOverrides({ neon: { paletteMode: "active" } });
        const value = S.resolveColor("primary", dark, "neon");
        S.setBuiltinOverrides({});
        return value;
    })()
};
const surfacesActive = S.resolveSurfaces(neonActive, dark);
const surfacesProfile = S.resolveSurfaces("neon", dark);
process.stdout.write(JSON.stringify({
    modes: S.PALETTE_MODES,
    factory,
    normalize,
    modeOf,
    ownPalette,
    neonProfileDark,
    neonProfileLight,
    nordProfileDark,
    dynamicDark,
    dynamicLight,
    activeDark,
    activeLight,
    wallDark,
    wallLight,
    colorResolution,
    surfacesActivePrimary: surfacesActive.primary.stops[0].color,
    surfacesProfilePrimary: surfacesProfile.primary.stops[0].color
}));
"""
    )
    data = _run_node_script(script)

    assert data["modes"] == ["profile", "active", "wallpaper"]
    assert len(data["factory"]) == 44
    assert all(entry["paletteMode"] == "profile" for entry in data["factory"])
    assert data["normalize"] == {
        "trimLower": "active",
        "upper": "wallpaper",
        "invalidFallback": "wallpaper",
        "invalidAndBadFallback": "profile",
        "missing": "active",
        "nullAll": "profile",
        "fallbackTrim": "active",
    }
    assert data["modeOf"] == {
        "factoryNeon": "profile",
        "profileObject": "wallpaper",
        "upperObject": "active",
        "invalidObject": "profile",
        "missingObject": "profile",
        "unknownId": "profile",
    }
    assert data["ownPalette"] == {
        "neon": True,
        "kabuto": False,
        "recore": True,
        "activeNeon": False,
        "wallpaperRecore": False,
    }

    # En "profile" los perfiles fijos conservan exactamente sus colores.
    neon_dark = data["neonProfileDark"]
    assert neon_dark["primary"].lower() == "#35f2ff"
    assert neon_dark["surface"].lower() == "#0d0719"
    assert data["neonProfileLight"] == neon_dark
    assert data["nordProfileDark"]["primary"].lower() == "#88c0d0"

    # En "active"/"wallpaper" se ignoran los colores propios y se deriva de
    # la paleta base recibida (clara y oscura cambian superficie y acento).
    active_dark = data["activeDark"]
    active_light = data["activeLight"]
    dynamic_dark = data["dynamicDark"]
    dynamic_light = data["dynamicLight"]
    assert active_dark["primary"].lower() == "#d0bcff"
    assert active_dark == dynamic_dark
    assert active_light["primary"].lower() == "#7a5900"
    assert active_light == dynamic_light
    assert active_dark["surface"] != neon_dark["surface"]
    assert active_dark["primary"] != neon_dark["primary"]
    assert active_light["surface"] != active_dark["surface"]
    assert active_light["primary"] != active_dark["primary"]
    # Para una misma base, wallpaper y active resuelven igual (el fondo sólo
    # cambia la paleta base que entrega Theme.basePaletteFor).
    assert data["wallDark"] == active_dark
    assert data["wallLight"] == active_light
    assert data["activeDark"]["surface"].lower() == dynamic_dark["surface"].lower()

    assert data["colorResolution"] == {
        "profile": "#35f2ff",
        "activeObject": "#d0bcff",
        "wallpaperObject": "#d0bcff",
        "noIdActive": "#d0bcff",
        "noIdProfile": "#ff0000",
        "stringOverride": "#d0bcff",
    }
    # Las recetas de superficies usan la paleta derivada: los roles privados
    # del perfil fijo (neonCyan, etc.) se traducen a roles M3 y no caen a
    # negro/surface.
    assert data["surfacesProfilePrimary"].lower() == "#35f2ff"
    assert data["surfacesActivePrimary"].lower() == active_dark["primary"].lower()


def test_palette_mode_sanitize_overrides_rices_and_accent() -> None:
    script = (
        r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
"""
        + DARK_PALETTE
        + r"""
const oldRice = S.sanitizeCustomProfile({
    id: "rice-viejo",
    baseProfile: "neon",
    name: "Viejo",
    description: "Rice antiguo sin paletteMode."
}, "neon");
const activeRice = S.sanitizeCustomProfile({
    id: "rice-active",
    baseProfile: "neon",
    paletteMode: " Active ",
    colors: { primary: "#123456" }
}, "neon");
const wallpaperRice = S.sanitizeCustomProfile({
    id: "rice-wall",
    baseProfile: "neon",
    paletteMode: "wallpaper"
}, "neon");
const invalidRice = S.sanitizeCustomProfile({
    id: "rice-invalid",
    baseProfile: "kabuto",
    paletteMode: "raro"
}, "kabuto");
const baseWallpaper = S.profile("neon");
baseWallpaper.paletteMode = "wallpaper";
const inheritedRice = S.sanitizeCustomProfile({
    id: "rice-hereda",
    baseProfile: "neon"
}, "neon", baseWallpaper);
const invalidInherited = S.sanitizeCustomProfile({
    id: "rice-hereda-mal",
    baseProfile: "neon",
    paletteMode: "raro"
}, "neon", baseWallpaper);

const latentPrimary = activeRice.colors.primary;
const activeResolved = S.resolvePalette(activeRice, dark).primary;
const backToProfile = S.resolvePalette(
    Object.assign({}, activeRice, { paletteMode: "profile" }), dark).primary;

// Override de un integrado: sólo cambia paletteMode; fábrica intacta.
const factoryBefore = JSON.stringify(S.factoryProfile("neon"));
S.setBuiltinOverrides({
    neon: { paletteMode: "active" },
    nord: { paletteMode: "raro" }
});
const neonOverride = S.profile("neon");
const nordOverride = S.profile("nord");
const overrideResolved = S.resolvePalette("neon", dark).primary;
const overridePayload = S.builtinOverrides();
S.setBuiltinOverrides({});
const neonCleared = S.profile("neon");
const activeOverrideProfile = Object.assign({}, S.profile("neon"), {
    paletteMode: "wallpaper"
});
S.setBuiltinOverrides({ neon: { paletteMode: "wallpaper" } });
const shapedBuiltin = S.applyShape("neon", { bar: "pill", corners: "auto" });
const clonedBuiltin = S.profile("neon");
S.setBuiltinOverrides({});

// Rices: creación, herencia de otro rice y conservación de colores latentes.
const created = S.createRiceProfile("neon", "rice-creada", {
    paletteMode: "wallpaper"
});
const createdDefault = S.createRiceProfile("neon", "rice-creada2", {});
S.setCustomProfiles([created]);
const copied = S.createRiceProfile("rice-creada", "rice-copia", {});
const pureRice = S.createRice("neon", "rice-pura", "Pura", "純",
    "Rice puro basado en Neón sin modo de paleta explícito.");
const shapedRice = S.applyShape(created, { bar: "pill", corners: "auto" });
const clonedRice = S.profile("rice-creada");
S.setCustomProfiles([]);

// withAccent: un acento propio force "profile"; el early-return lo conserva.
const neonActive = Object.assign({}, S.profile("neon"), { paletteMode: "active" });
const accented = S.withAccent(neonActive, "#ff0000");
const invalidCopy = S.withAccent(
    Object.assign({}, S.profile("kabuto"), { paletteMode: "active" }),
    "no-es-color");
const invalidWithColors = S.withAccent(neonActive, "no-es-color");

process.stdout.write(JSON.stringify({
    oldRice,
    activeRice,
    wallpaperRice,
    invalidRice,
    inheritedRice,
    invalidInherited,
    latentPrimary,
    activeResolved,
    backToProfile,
    factoryUnchanged: JSON.stringify(S.factoryProfile("neon")) === factoryBefore,
    neonOverride,
    nordOverride,
    overrideResolved,
    overridePayload,
    neonCleared,
    shapedBuiltin,
    clonedBuiltin,
    created,
    createdDefault,
    copied,
    pureRice,
    shapedRice,
    clonedRice,
    accented,
    invalidCopy,
    invalidWithColors
}));
"""
    )
    data = _run_node_script(script)

    assert data["oldRice"]["paletteMode"] == "profile"
    assert data["activeRice"]["paletteMode"] == "active"
    assert data["wallpaperRice"]["paletteMode"] == "wallpaper"
    assert data["invalidRice"]["paletteMode"] == "profile"
    assert data["inheritedRice"]["paletteMode"] == "wallpaper"
    assert data["invalidInherited"]["paletteMode"] == "wallpaper"
    # Los colores latentes del perfil base se conservan al cambiar de modo.
    assert data["activeRice"]["colors"]["primary"] == "#123456"
    assert data["latentPrimary"] == "#123456"
    assert data["activeResolved"].lower() == "#d0bcff"
    assert data["backToProfile"].lower() == "#123456"

    assert data["factoryUnchanged"] is True
    assert data["neonOverride"]["paletteMode"] == "active"
    assert data["neonOverride"]["colors"]["primary"].lower() == "#35f2ff"
    assert data["overrideResolved"].lower() == "#d0bcff"
    assert data["overridePayload"]["neon"]["paletteMode"] == "active"
    assert data["nordOverride"]["paletteMode"] == "profile"
    assert data["neonCleared"]["paletteMode"] == "profile"
    assert data["shapedBuiltin"]["paletteMode"] == "wallpaper"
    assert data["shapedBuiltin"]["bar"]["shape"] == "pill"
    assert data["clonedBuiltin"]["paletteMode"] == "wallpaper"

    assert data["created"]["paletteMode"] == "wallpaper"
    assert data["created"]["colors"]["primary"].lower() == "#35f2ff"
    assert data["createdDefault"]["paletteMode"] == "profile"
    assert data["copied"]["paletteMode"] == "wallpaper"
    assert data["pureRice"]["paletteMode"] == "profile"
    assert data["shapedRice"]["paletteMode"] == "wallpaper"
    assert data["clonedRice"]["paletteMode"] == "wallpaper"

    assert data["accented"]["paletteMode"] == "profile"
    assert data["accented"]["colors"]["primary"] == "#ff0000"
    assert data["invalidCopy"]["paletteMode"] == "active"
    assert data["invalidCopy"]["colors"] is None
    # Un perfil con colores propios y acento inválido aplica su acento
    # original (no es el early-return) y sale en modo profile.
    assert data["invalidWithColors"]["paletteMode"] == "profile"
    assert data["invalidWithColors"]["colors"]["primary"] == "#35f2ff"


def test_theme_style_set_profile_palette_mode_runtime() -> None:
    source = THEME_STYLE.read_text(encoding="utf-8")
    names = (
        "setProfilePaletteMode", "copyPlain", "mergePartial",
        "hasProfileOverride", "valuesEqual", "customProfileById",
        "applyCustomList", "applyBuiltinOverrideMap", "reconcileProfile",
        "ricesPayload", "canonicalRicesValue", "canonicalRicesText",
        "scheduleRicesSave", "applyRicesText",
        "saveProfileOverride", "resetProfileOverride", "saveRice",
    )
    functions = "\n".join(_extract_function(source, name) for name in names)
    script = (
        r"""
"use strict";
const StyleProfiles = require(__LOADER__)(__MODULE__);
const root = {
    loaded: true, syncing: false, profile: "neon", style: "material",
    autoStyle: false, paletteSource: "accent", customProfiles: [],
    builtinOverrides: {}, profileRevision: 0, ricesLoaded: true,
    ricesCorrupt: false, ricesDirty: false, ricesWriting: false,
    ricesExtra: {}, lastRicesPayload: "", inflightRicesPayload: "",
    configDir: "/tmp/kabuto", ricesPath: "/tmp/kabuto/rices.json",
    saveCalls: 0,
    save() { root.saveCalls += 1; }
};
const ricesSaveTimer = { restarts: 0, restart() { this.restarts += 1; } };
const ricesRetryTimer = { restarts: 0, restart() { this.restarts += 1; } };
const ricesWriter = { running: false, command: [] };
__FUNCTIONS__
root.setProfilePaletteMode = setProfilePaletteMode;
root.copyPlain = copyPlain;
root.mergePartial = mergePartial;
root.hasProfileOverride = hasProfileOverride;
root.valuesEqual = valuesEqual;
root.customProfileById = customProfileById;
root.applyCustomList = applyCustomList;
root.applyBuiltinOverrideMap = applyBuiltinOverrideMap;
root.reconcileProfile = reconcileProfile;
root.ricesPayload = ricesPayload;
root.canonicalRicesValue = canonicalRicesValue;
root.canonicalRicesText = canonicalRicesText;
root.scheduleRicesSave = scheduleRicesSave;
root.applyRicesText = applyRicesText;
root.saveProfileOverride = saveProfileOverride;
root.resetProfileOverride = resetProfileOverride;
root.saveRice = saveRice;
"""
        + DARK_PALETTE
        + r"""
const invalidMode = root.setProfilePaletteMode("raro");
const nullMode = root.setProfilePaletteMode(null);
const activeOk = root.setProfilePaletteMode("active");
const neonActive = StyleProfiles.profile("neon");
const activeResolved = StyleProfiles.resolvePalette("neon", dark).primary;
const payloadActive = JSON.parse(root.ricesPayload());
const resetOk = root.resetProfileOverride("neon");
const afterReset = {
    override: root.hasProfileOverride("neon"),
    paletteMode: StyleProfiles.profile("neon").paletteMode,
    primary: StyleProfiles.resolvePalette("neon", dark).primary
};

// Integrado sin override: pasar a "profile" no deja un override fantasma.
root.profile = "nord";
const profileBuiltinOk = root.setProfilePaletteMode("profile");
const profileBuiltinOverride = root.hasProfileOverride("nord");

// ReCore en wallpaper conserva sus colores latentes (tintas privadas) pero
// resolvePalette ya no los aplica.
root.profile = "recore";
const recoreOk = root.setProfilePaletteMode("wallpaper");
const recoreProfile = StyleProfiles.profile("recore");
const recoreResolved = StyleProfiles.resolvePalette("recore", dark).primary;
root.resetProfileOverride("recore");

// Rice: saveRice fusiona el modo sin perder nombre ni colores.
const riceCreateOk = root.saveRice({
    id: "rice-neon",
    baseProfile: "neon",
    name: "Neon Rice"
});
root.profile = "rice-neon";
const riceWallOk = root.setProfilePaletteMode("wallpaper");
const riceWallpaper = StyleProfiles.profile("rice-neon");
const riceWallResolved = StyleProfiles.resolvePalette("rice-neon", dark).primary;
const riceProfileOk = root.setProfilePaletteMode("profile");
const riceBack = StyleProfiles.profile("rice-neon");
const riceBackResolved = StyleProfiles.resolvePalette("rice-neon", dark).primary;
const ricePayload = JSON.parse(root.ricesPayload());

// Perfil activo inválido.
root.profile = "no-existe";
const invalidProfile = root.setProfilePaletteMode("active");

// Edición externa de rices.json: overrides/rices con y sin paletteMode.
const external = JSON.stringify({
    version: 1,
    rices: [{
        id: "rice-ext",
        baseProfile: "nord",
        name: "Ext",
        description: "Rice externo con modo wallpaper.",
        paletteMode: "wallpaper"
    }],
    overrides: {
        neon: { paletteMode: "active" },
        kabuto: { crt: { enabled: true } }
    }
});
root.profile = "kabuto";
root.ricesDirty = false;
root.ricesWriting = false;
root.lastRicesPayload = "";
root.applyRicesText(external);
const externalState = {
    neonMode: StyleProfiles.profile("neon").paletteMode,
    neonResolved: StyleProfiles.resolvePalette("neon", dark).primary,
    kabutoMode: StyleProfiles.profile("kabuto").paletteMode,
    extMode: StyleProfiles.profile("rice-ext").paletteMode,
    payload: JSON.parse(root.ricesPayload())
};

process.stdout.write(JSON.stringify({
    invalidMode, nullMode, activeOk, neonActive, activeResolved,
    payloadActive, resetOk, afterReset, profileBuiltinOk,
    profileBuiltinOverride, recoreOk, recoreProfile, recoreResolved,
    riceCreateOk, riceWallOk, riceWallpaper, riceWallResolved,
    riceProfileOk, riceBack, riceBackResolved, ricePayload,
    invalidProfile, externalState,
    saveCalls: root.saveCalls,
    style: root.style,
    paletteSource: root.paletteSource
}));
"""
    )
    script = script.replace("__FUNCTIONS__", functions)
    data = _run_node_script(script)

    assert data["invalidMode"] is False
    assert data["nullMode"] is False
    assert data["activeOk"] is True
    assert data["neonActive"]["paletteMode"] == "active"
    # Sólo cambia el modo: los colores fijos quedan latentes e intactos.
    assert data["neonActive"]["colors"]["primary"].lower() == "#35f2ff"
    assert data["activeResolved"].lower() == "#d0bcff"
    assert data["payloadActive"]["overrides"]["neon"]["paletteMode"] == "active"
    assert data["resetOk"] is True
    assert data["afterReset"] == {
        "override": False,
        "paletteMode": "profile",
        "primary": "#35f2ff",
    }
    assert data["profileBuiltinOk"] is True
    assert data["profileBuiltinOverride"] is False
    assert data["recoreOk"] is True
    assert data["recoreProfile"]["paletteMode"] == "wallpaper"
    assert data["recoreProfile"]["colors"]["primary"].lower() == "#e94221"
    assert data["recoreProfile"]["colors"]["ash"] is not None
    assert data["recoreResolved"].lower() == "#d0bcff"

    assert data["riceCreateOk"] is True
    assert data["riceWallOk"] is True
    assert data["riceWallpaper"]["paletteMode"] == "wallpaper"
    assert data["riceWallpaper"]["name"] == "Neon Rice"
    assert data["riceWallpaper"]["colors"]["primary"].lower() == "#35f2ff"
    assert data["riceWallResolved"].lower() == "#d0bcff"
    assert data["riceProfileOk"] is True
    assert data["riceBack"]["paletteMode"] == "profile"
    assert data["riceBackResolved"].lower() == "#35f2ff"
    saved_rice = data["ricePayload"]["rices"][0]
    assert saved_rice["id"] == "rice-neon"
    assert saved_rice["paletteMode"] == "profile"

    assert data["invalidProfile"] is False
    ext = data["externalState"]
    assert ext["neonMode"] == "active"
    assert ext["neonResolved"].lower() == "#d0bcff"
    assert ext["kabutoMode"] == "profile"
    assert ext["extMode"] == "wallpaper"
    assert ext["payload"]["overrides"]["neon"]["paletteMode"] == "active"
    assert ext["payload"]["rices"][0]["paletteMode"] == "wallpaper"
    # setProfilePaletteMode no guarda style.json ni toca la fuente global.
    assert data["saveCalls"] == 0
    assert data["style"] == "material"
    assert data["paletteSource"] == "accent"


def test_theme_theme_style_palette_mode_contracts() -> None:
    theme = THEME.read_text(encoding="utf-8")
    style = THEME_STYLE.read_text(encoding="utf-8")
    matugen = PALETTE.read_text(encoding="utf-8")

    assert (
        "readonly property string profilePaletteMode: "
        "StyleProfiles.paletteModeOf(theme.styleProfile)" in theme
    )
    assert (
        "readonly property bool wallpaperPaletteAvailable: "
        "MatugenPalette.hasWallpaperColors" in theme
    )
    assert "function basePaletteFor(profileOrId)" in theme
    assert 'StyleProfiles.paletteModeOf(profileOrId) === "wallpaper"' in theme
    assert "MatugenPalette.hasWallpaperColors" in theme
    assert "return MatugenPalette.wallpaperBasePalette;" in theme
    assert "function paletteFor(profileOrId)" in theme
    assert "theme.basePaletteFor(profile)" in theme
    assert (
        "StyleProfiles.resolvePalette(theme.styleProfile, "
        "theme.basePaletteFor(theme.styleProfile))" in theme
    )
    assert "theme.basePaletteFor(profile)" in theme
    assert (
        "readonly property bool recorePalette: "
        'theme.profilePaletteMode === "profile"' in theme
    )

    assert "function setProfilePaletteMode(value)" in style
    mode_body = _extract_function(style, "setProfilePaletteMode")
    assert "StyleProfiles.PALETTE_MODES.indexOf(mode) === -1" in mode_body
    assert "StyleProfiles.isValidId(root.profile)" in mode_body
    assert "root.saveProfileOverride({" in mode_body
    assert "root.saveRice({" in mode_body
    assert mode_body.count("paletteMode: mode") == 2
    assert "paletteFile" not in mode_body
    assert "paletteSource" not in mode_body
    assert "root.save()" not in mode_body

    # MatugenPalette conserva colorsFile y añade el segundo FileView.
    assert 'path: root.cacheDir + "/kabuto/" + ThemeStyle.paletteFile' in matugen
    assert "id: colorsFile" in matugen
    assert "onFileChanged: colorsFile.reload()" in matugen
    assert "id: wallpaperColorsFile" in matugen
    assert "ThemeStyle.wallpaperPalettePathFor(ThemeStyle.style)" in matugen
    assert "property bool hasWallpaperColors: false" in matugen
    assert "onLoaded: root.hasWallpaperColors = true" in matugen
    assert "onLoadFailed: root.hasWallpaperColors = false" in matugen
    assert "onPathChanged:" in matugen
    assert "readonly property var wallpaperBasePalette:" in matugen
    base_block = matugen.split(
        "readonly property var wallpaperBasePalette:", 1
    )[1].split("})", 1)[0]
    assert "wallpaperAdapter" in base_block
    assert "paletteAdapter" not in base_block
    assert "hasWallpaperPalette" not in base_block
    for role in (
        "surface", "surfaceContainerLowest", "surfaceContainerLow",
        "surfaceContainer", "surfaceContainerHigh", "surfaceContainerHighest",
        "fgSurface", "fgSurfaceVariant", "outline", "outlineVariant",
        "primary", "fgPrimary", "secondary", "tertiary", "error",
        "errorContainer", "fgErrorContainer",
    ):
        assert f"{role}: wallpaperAdapter.{role}" in base_block
    assert matugen.count("id: wallpaperAdapter") == 1
    reload_block = matugen.split("function reload()", 1)[1].split("}", 1)[0]
    assert "wallpaperColorsFile.reload();" in reload_block
    timer_block = matugen.split("Timer {", 1)[1].split("}", 1)[0]
    assert "wallpaperColorsFile.reload();" in timer_block
    # La red de seguridad corre cada sesenta segundos: `watchChanges` ya
    # avisa al momento cuando el motor publica una paleta nueva.
    assert "interval: 60000" in matugen
    assert "watchChanges: true" in matugen
    assert 'printErrors: false' in matugen
    assert matugen.count("watchChanges: true") >= 3
