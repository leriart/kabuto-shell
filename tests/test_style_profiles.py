"""Contrato de los perfiles visuales de Kabuto Shell.

Ejecuta theme/StyleProfiles.js con node y comprueba el contrato estático de
ThemeStyle/Theme/StyledSurface. Los siete perfiles Ambxst reproducen las
recetas reales de sus presets (theme/bar/dock) sin copiar código AGPL; los
cuatro perfiles Ryoku separan lenguaje de diseño y paleta; y los seis perfiles
originales (Neón, Aurora, Nord, Tokyo Night, Gruvbox y Brutalista) añaden
lenguajes propios de paleta fija; la pareja ReCore/ReCore Paper reproduce el
terminal retro de ReCord/ReCore en oscuro y papel; y Nothing, Waybar, Tablero
y Breeze aportan cuatro lecturas inspiradas en otras shells. Cada uno debe conservar una
identidad propia de color, textura, forma, tipografía, sombra y disposición de
barra/dock.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = (
    REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
)
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
STYLED_SURFACE = REPOSITORY_ROOT / "components" / "StyledSurface.qml"

EXPECTED_IDS = [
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
    "mamba-anime",
]

NEW_PROFILE_IDS = [
    "neon", "aurora", "nord", "tokyo-night", "gruvbox", "brutalist",
]

SHELL_PROFILE_IDS = ["nothing", "waybar", "dashboard", "breeze"]

RECORE_PROFILE_IDS = ["recore", "recore-paper"]

AMBYST_IDS = [
    "dotsquared", "frutiger-aero", "frutiger-aqua", "gnome",
    "liquid-glass", "manga", "retro",
]

SURFACE_VARIANTS = [
    "bg", "popup", "bar", "dock", "rail", "card", "chip", "pane", "common",
    "focus", "primary", "primaryFocus", "internalbg",
]

CONTROL_VARIANTS = ["focus", "primary", "primaryFocus", "internalbg"]

HEX_COLOR = re.compile(r"^#[0-9a-fA-F]{6}$")
# accent_soft conserva el alfa de los tokens de ReCord (#e9422129); el resto de
# roles de paleta son hex opacos de 6 cifras.
HEX_COLOR_ALPHA = re.compile(r"^#[0-9a-fA-F]{8}$")

NODE_SCRIPT = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const palette = {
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
const lightPalette = {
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

function surfacesWith(id, base) {
    const p = S.profile(S.normalizeId(id));
    return S.resolveSurfaces(p, S.resolvePalette(p, base));
}

const pBefore = JSON.stringify(S.profile("kabuto"));
const sBefore = JSON.stringify(S.resolveSurfaces("kabuto", palette));
const lithicBefore = JSON.stringify(S.profile("lithic"));
const pCopy = S.profile("kabuto");
pCopy.bar.shape = "roto";
pCopy.surfaces.bg.stops[0][0] = "#123456";
const lCopy = S.profile("lithic");
lCopy.corner.button = 99;
lCopy.colors.primary = "#000000";
const sCopy = S.resolveSurfaces("kabuto", palette);
sCopy.bg.stops[0].color = "#123456";
sCopy.bg.border.width = 99;
const listCopy = S.profiles();
listCopy[0].name = "Otro";
listCopy[10].corner.card = 77;
listCopy.push({ id: "falso" });

const profilesBeforeShape = JSON.stringify(S.profiles());
const autoAll = Object.fromEntries(S.ids().map((id) => [
    id, S.applyShape(id, { bar: "auto", dock: "auto", corners: "auto" })
]));
const shapeLiquidCustom = S.applyShape("liquid-glass", {
    bar: "lip", dock: "default", corners: "square"
});
const shapeLiquidCut = S.applyShape("liquid-glass", {
    bar: "contained", dock: "integrated", corners: "cut"
});
const shapeLiquidPill = S.applyShape("liquid-glass", {
    bar: "pill", dock: "floating", corners: "round"
});
const shapeLithicRound = S.applyShape("lithic", { corners: "round" });
const shapeLithicCut = S.applyShape("lithic", { corners: "cut" });
const shapeRetroRound = S.applyShape("retro", { corners: "round" });
const shapeKabutoAuto = S.applyShape("kabuto", {
    bar: "auto", dock: "auto", corners: "auto"
});
const shapeInvalid = S.applyShape("liquid-glass", {
    bar: "nope", dock: "nope", corners: "nope"
});
const shapeUnknown = S.applyShape("no-existe", { bar: "pill" });
const shapeDots = S.applyShape("dotsquared", {
    bar: "pill", dock: "floating", corners: "auto"
});
const shapeAdwaitaCut = S.applyShape("adwaita", {
    bar: "contained", dock: "floating", corners: "cut"
});

const out = {
    ids: S.ids(),
    defaultId: S.DEFAULT_PROFILE,
    variants: S.SURFACE_VARIANTS,
    profiles: S.profiles().map((p) => ({
        id: p.id,
        name: p.name,
        kanji: p.kanji,
        description: p.description,
        builtin: p.builtin,
        icons: p.icons,
        media: p.media,
        crt: p.crt,
        palette: p.palette,
        colors: p.colors,
        roundness: p.roundness,
        corners: p.corners,
        chamfer: p.chamfer,
        screenCorners: p.screenCorners,
        corner: p.corner ? p.corner : null,
        steps: p.steps ? p.steps : null,
        shadows: p.shadows,
        fonts: p.fonts,
        bar: p.bar,
        dock: p.dock,
        rawSurfaces: p.surfaces,
        surfaces: surfacesWith(p.id, palette),
        surfacesLight: surfacesWith(p.id, lightPalette),
        resolvedPalette: S.resolvePalette(p, palette),
        resolvedPaletteLight: S.resolvePalette(p, lightPalette)
    })),
    immutability: {
        profileUnchanged: JSON.stringify(S.profile("kabuto")) === pBefore,
        surfacesUnchanged: JSON.stringify(S.resolveSurfaces("kabuto", palette)) === sBefore,
        lithicUnchanged: JSON.stringify(S.profile("lithic")) === lithicBefore,
        listUnchanged: S.profile("kabuto").name === "Kabuto"
            && S.profiles().length === 44
            && S.profile("lithic").corner.button === 4
    },
    validation: {
        invalidProfileFallback: S.profile("no-existe").id,
        invalidNormalize: S.normalizeId("no-existe"),
        invalidFind: S.findProfile("no-existe"),
        invalidIsValid: S.isValidId("no-existe"),
        emptyIsValid: S.isValidId(""),
        kabutoIsValid: S.isValidId("kabuto"),
        upperNormalize: S.normalizeId("  Kabuto "),
        legacyAmbxstDefault: S.normalizeId("ambxst-default"),
        legacyCaelestiax: S.normalizeId("caelestiax"),
        legacyIsValid: S.isValidId("ambxst-default"),
        radiusKabuto: S.radiusOf("kabuto"),
        radiusTopKabuto: S.radiusTopOf("kabuto"),
        radiusRetro: S.radiusOf("retro"),
        radiusTopRetro: S.radiusTopOf("retro"),
        radiusGlass: S.radiusOf("liquid-glass"),
        radiusTopGlass: S.radiusTopOf("liquid-glass"),
        radiusLithic: S.radiusOf("lithic"),
        radiusTopLithic: S.radiusTopOf("lithic"),
        radiusMaterial: S.radiusOf("material"),
        radiusAdwaita: S.radiusOf("adwaita"),
        radiusFluent: S.radiusOf("fluent"),
        legacyLithicNormalize: S.normalizeId("ryoku-lithic"),
        legacyMaterialNormalize: S.normalizeId("ryoku-material"),
        legacyAdwaitaNormalize: S.normalizeId("ryoku-adwaita"),
        legacyFluentNormalize: S.normalizeId("ryoku-fluent"),
        legacyLithicValid: S.isValidId("ryoku-lithic"),
        radiusInvalid: S.radiusOf("texto-invalido"),
        cornersOf: Object.fromEntries(
            S.ids().map((id) => [id, S.cornersOf(id)])),
        chamferOf: Object.fromEntries(
            S.ids().map((id) => [id, S.chamferOf(id)])),
        fallbackSurfaces: (() => {
            const invalid = S.normalizeId("no-existe");
            const profile = S.profile(invalid);
            return S.resolveSurfaces(
                profile,
                S.resolvePalette(profile, palette));
        })(),
        profileRadii: Object.fromEntries(
            S.ids().map((id) => [id, S.radiusOf(id)]))
    },
    colorResolution: {
        override: S.resolveColor("primary", palette, "frutiger-aqua"),
        base: S.resolveColor("primary", palette, "kabuto"),
        cyan: S.resolveColor("cyan", palette, "frutiger-aqua"),
        hex: S.resolveColor("#ABC", palette, "kabuto")
    },
    shape: {
        before: profilesBeforeShape,
        after: JSON.stringify(S.profiles()),
        autoAll,
        custom: shapeLiquidCustom,
        cut: shapeLiquidCut,
        pill: shapeLiquidPill,
        lithicRound: shapeLithicRound,
        lithicCut: shapeLithicCut,
        retroRound: shapeRetroRound,
        kabutoAuto: shapeKabutoAuto,
        invalid: shapeInvalid,
        unknown: shapeUnknown,
        dots: shapeDots,
        adwaitaCut: shapeAdwaitaCut
    }
};
process.stdout.write(JSON.stringify(out));
"""


def _node_available() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def load_profiles_data() -> dict:
    node = _node_available()
    script = NODE_SCRIPT.replace("__MODULE__", json.dumps(str(STYLE_PROFILES))).replace(
        "__LOADER__", json.dumps(str(STYLE_LOADER))
    )
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


@pytest.fixture(scope="module")
def data() -> dict:
    return load_profiles_data()


def by_id(data: dict) -> dict[str, dict]:
    return {profile["id"]: profile for profile in data["profiles"]}


def all_surface_colors(surface: dict) -> list[str]:
    colors = [stop["color"] for stop in surface["stops"]]
    if surface.get("halftone"):
        colors.append(surface["halftone"]["dotColor"])
        colors.append(surface["halftone"]["backgroundColor"])
    colors.append(surface["border"]["color"])
    colors.append(surface["itemColor"])
    return colors


def raw_surface(profile: dict, variant: str) -> dict:
    return profile["rawSurfaces"][variant]


def luminance(hex_color: str) -> float:
    value = hex_color.lstrip("#")
    channels = [int(value[index:index + 2], 16) / 255.0 for index in (0, 2, 4)]

    def linear(channel: float) -> float:
        if channel <= 0.03928:
            return channel / 12.92
        return ((channel + 0.055) / 1.055) ** 2.4

    r, g, b = (linear(channel) for channel in channels)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(foreground: str, background: str) -> float:
    first = luminance(foreground)
    second = luminance(background)
    lighter, darker = max(first, second), min(first, second)
    return (lighter + 0.05) / (darker + 0.05)


def mix_hex(first: str, second: str, amount: float) -> str:
    a = [int(first[index:index + 2], 16) for index in (1, 3, 5)]
    b = [int(second[index:index + 2], 16) for index in (1, 3, 5)]
    return "#" + "".join(
        f"{round(a[i] * (1 - amount) + b[i] * amount):02x}" for i in range(3)
    )


def js_mix_hex(first: str, second: str, amount: float) -> str:
    """Igual que StyleProfiles.mixHexColors (Math.round de JS)."""
    a = [int(first[index:index + 2], 16) for index in (1, 3, 5)]
    b = [int(second[index:index + 2], 16) for index in (1, 3, 5)]
    return "#" + "".join(
        f"{int(a[i] * (1 - amount) + b[i] * amount + 0.5):02x}"
        for i in range(3)
    )


def effective_samples(surface: dict, resolved_palette: dict) -> list[str]:
    if surface["kind"] == "halftone":
        colors = [
            surface["halftone"]["backgroundColor"],
            surface["halftone"]["dotColor"],
        ]
    else:
        colors = sorted({stop["color"] for stop in surface["stops"]})
    opacity = surface["opacity"]
    if opacity < 0.999:
        backdrop = resolved_palette.get(
            "background", resolved_palette["surface"]
        )
        colors = [mix_hex(backdrop, color, opacity) for color in colors]
    return colors


def test_the_forty_four_profiles_exist_with_unique_ids(data: dict) -> None:
    assert data["ids"] == EXPECTED_IDS
    assert [profile["id"] for profile in data["profiles"]] == EXPECTED_IDS
    assert data["defaultId"] == "kabuto"
    assert len(set(profile["id"] for profile in data["profiles"])) == 44


def test_every_profile_has_metadata_and_shape_tokens(data: dict) -> None:
    allowed_palettes = {None, "material", "oled", "perla", "ghost", "mamba-negra"}
    allowed_bar_shapes = {"lip", "contained", "pill", "bezel"}
    allowed_pill_styles = {"default", "squished"}
    allowed_positions = {"top", "bottom", "left", "right"}
    allowed_docks = {"default", "floating", "integrated", "pill", "bezel"}
    allowed_roundness = {0, 8, 12, 14, 16, 20, 24}
    allowed_corners = {"round", "cut"}

    for profile in data["profiles"]:
        pid = profile["id"]
        assert profile["name"].strip()
        assert profile["kanji"].strip()
        assert profile["description"].strip()
        assert len(profile["description"]) >= 30, pid
        assert profile["palette"] in allowed_palettes
        assert profile["roundness"] in allowed_roundness
        assert profile["corners"] in allowed_corners
        assert isinstance(profile["chamfer"], int)
        assert profile["chamfer"] >= 0
        if profile["corners"] == "cut":
            assert profile["chamfer"] > 0
            assert profile["roundness"] == 0
        else:
            assert profile["chamfer"] == 0
        assert isinstance(profile["screenCorners"], bool)
        if profile["roundness"] == 0 or profile["corners"] == "cut":
            assert profile["screenCorners"] is False, pid
        assert profile["fonts"]["kind"] in {"sans", "condensed", "mono"}
        assert profile["fonts"]["family"].strip()
        assert profile["fonts"]["serif"].strip()
        assert profile["fonts"]["jp"].strip()
        assert profile["fonts"]["mono"].strip()
        assert isinstance(profile["fonts"]["size"], int)
        assert profile["fonts"]["size"] >= 10
        assert profile["bar"]["shape"] in allowed_bar_shapes
        assert profile["bar"]["pillStyle"] in allowed_pill_styles
        assert profile["bar"]["squished"] == (
            profile["bar"]["pillStyle"] == "squished"
        )
        assert profile["bar"]["position"] in allowed_positions
        assert profile["dock"]["variant"] in allowed_docks
        assert profile["dock"]["position"] in allowed_positions
        assert isinstance(profile["bar"]["contain"], bool)
        assert isinstance(profile["bar"]["frame"], bool)
        assert isinstance(profile["bar"]["showBorder"], bool)
        assert isinstance(profile["bar"]["showShadow"], bool)
        assert isinstance(profile["bar"]["transparent"], bool)
        assert isinstance(profile["bar"]["frameThickness"], (int, float))
        assert profile["bar"]["frameThickness"] >= 0
        assert isinstance(profile["dock"]["margin"], (int, float))
        assert profile["dock"]["margin"] >= 0
        assert isinstance(profile["dock"]["spacing"], (int, float))
        assert profile["dock"]["spacing"] >= 0
        assert 0 <= profile["shadows"]["opacity"] <= 1
        assert 0 <= profile["shadows"]["blur"] <= 1
        assert isinstance(profile["shadows"]["offsetX"], (int, float))
        assert isinstance(profile["shadows"]["offsetY"], (int, float))
        assert HEX_COLOR.match(profile["shadows"]["color"])
        if profile.get("colors"):
            for role, value in profile["colors"].items():
                if role in {"accent_soft", "shimmer"}:
                    assert HEX_COLOR_ALPHA.match(value), f"{pid}: {role}={value}"
                else:
                    assert HEX_COLOR.match(value), f"{pid}: {role}={value}"
        # Iconos: lineales de Kabuto por defecto; ReCore usa pixel de ReCord.
        assert profile["icons"] in {"line", "pixel"}
        expected_icons = (
            "pixel" if pid in {"recore", "recore-paper"} else "line"
        )
        assert profile["icons"] == expected_icons, pid
        # Medios del héroe: opacidades acotadas y tinte opcional por rol/hex.
        media = profile["media"]
        assert 0 <= media["imageOpacity"] <= 1
        assert 0 <= media["tintOpacity"] <= 1
        assert media["tintColor"] is None or isinstance(media["tintColor"], str)
        # CRT: presente en todos los perfiles y desactivado de fábrica.
        crt = profile["crt"]
        assert set(crt) == {
            "enabled", "scanlines", "grain", "vignette", "frame", "beam",
            "beamOpacity", "beamDuration", "flicker", "scanlineStep",
            "cornerArm", "glow",
        }
        assert crt["enabled"] is False
        assert crt["beam"] is False
        assert crt["flicker"] is False
        for key in ("scanlines", "grain", "vignette", "frame",
                    "beamOpacity", "glow"):
            assert 0 <= crt[key] <= 1, f"{pid}.crt.{key}"
        assert 1 <= crt["beamDuration"] <= 120
        assert 1 <= crt["scanlineStep"] <= 16
        assert 0 <= crt["cornerArm"] <= 64
        if profile["corner"] is not None:
            assert isinstance(profile["corner"], dict)
            assert profile["corner"], pid
            for part, value in profile["corner"].items():
                assert isinstance(part, str) and part
                assert isinstance(value, (int, float))
                assert value >= 0
        if profile["steps"] is not None:
            assert isinstance(profile["steps"], list)
            assert len(profile["steps"]) >= 2
            maxima = [entry[0] for entry in profile["steps"]]
            assert maxima == sorted(maxima)
            assert maxima[-1] >= 99
            assert all(len(entry) == 2 and entry[1] >= 0
                       for entry in profile["steps"])

    assert by_id(data)["kabuto"]["kanji"] == "兜"


@pytest.mark.parametrize("variant", SURFACE_VARIANTS)
def test_every_profile_resolves_every_surface(data: dict, variant: str) -> None:
    allowed_kinds = {"solid", "linear", "radial", "halftone"}
    for profile in data["profiles"]:
        for palette_key in ("surfaces", "surfacesLight"):
            surface = profile[palette_key][variant]
            assert surface["variant"] == variant
            assert surface["kind"] in allowed_kinds
            assert 0 <= surface["opacity"] <= 1
            assert surface["stops"], f"{profile['id']}.{variant} sin paradas"
            for color in all_surface_colors(surface):
                assert HEX_COLOR.match(color), (
                    f"{profile['id']}.{variant}: color inválido {color}"
                )
            if surface["kind"] == "halftone":
                halftone = surface["halftone"]
                assert halftone is not None
                assert HEX_COLOR.match(halftone["dotColor"])
                assert HEX_COLOR.match(halftone["backgroundColor"])
                assert halftone["dotMax"] >= 0
            assert surface["border"]["width"] >= 0
            # El radial de Ambxst trabaja en coordenadas normalizadas; el
            # centro debe seguir dentro del lienzo.
            if surface["kind"] == "radial":
                assert 0 <= surface["centerX"] <= 1
                assert 0 <= surface["centerY"] <= 1


def test_surface_recipes_use_only_palette_roles(data: dict) -> None:
    """Las recetas no inventan hex: citan roles resueltos por la paleta."""
    for profile in data["profiles"]:
        resolved_palette = profile["resolvedPalette"]
        for variant in SURFACE_VARIANTS:
            raw = raw_surface(profile, variant)
            refs: list[str] = []
            for entry in raw["stops"]:
                color = entry[0] if isinstance(entry, list) else entry["color"]
                refs.append(color)
            refs.append(raw["border"]["color"])
            refs.append(raw["itemColor"])
            if raw.get("halftone"):
                refs.append(raw["halftone"]["dotColor"])
                refs.append(raw["halftone"]["backgroundColor"])
            for ref in refs:
                assert isinstance(ref, str) and ref, (
                    f"{profile['id']}.{variant}: rol vacío"
                )
                assert not ref.startswith("#"), (
                    f"{profile['id']}.{variant}: hex literal {ref} fuera de paleta"
                )
                assert ref in resolved_palette, (
                    f"{profile['id']}.{variant}: rol desconocido {ref}"
                )


def test_item_colors_have_readable_contrast_on_every_surface(data: dict) -> None:
    """itemColor mantiene al menos 3:1 (AA de controles) en todos los fondos.

    Se evalúan las paradas efectivas de cada degradado/sólido o el fondo y
    puntos del halftone, componiendo la opacidad sobre el fondo de la paleta
    resuelta. Los controles (focus/primary/primaryFocus/internalbg) quedan
    cubiertos por esta misma regla, sin excepciones.
    """
    for profile in data["profiles"]:
        for palette_key, surface_key in (
            ("resolvedPalette", "surfaces"),
            ("resolvedPaletteLight", "surfacesLight"),
        ):
            resolved_palette = profile[palette_key]
            for variant in SURFACE_VARIANTS:
                surface = profile[surface_key][variant]
                assert HEX_COLOR.match(surface["itemColor"])
                samples = effective_samples(surface, resolved_palette)
                assert samples
                minimum = min(
                    contrast(surface["itemColor"], sample)
                    for sample in samples
                )
                assert minimum >= 3.0, (
                    f"{profile['id']}.{variant}: itemColor "
                    f"{surface['itemColor']} sobre {samples} = {minimum:.2f}"
                )


def test_kabuto_keeps_the_classic_theme(data: dict) -> None:
    kabuto = by_id(data)["kabuto"]
    assert kabuto["palette"] is None
    assert kabuto["colors"] is None
    assert kabuto["roundness"] == 16
    assert kabuto["corners"] == "round"
    assert kabuto["chamfer"] == 0
    assert kabuto["screenCorners"] is False
    assert kabuto["corner"] is None
    assert kabuto["steps"] is None
    assert kabuto["shadows"] == {
        "opacity": 0.30, "blur": 0.45, "offsetX": 0, "offsetY": 2,
        "color": "#000000"
    }
    assert kabuto["fonts"]["family"] == "Noto Sans Display"
    assert kabuto["fonts"]["serif"] == "Noto Serif"
    assert kabuto["fonts"]["jp"] == "Noto Sans CJK JP"
    assert kabuto["fonts"]["mono"] == "Noto Sans Mono"
    assert kabuto["bar"]["shape"] == "lip"
    assert kabuto["bar"]["pillStyle"] == "default"
    assert kabuto["bar"]["contain"] is False
    assert kabuto["bar"]["frame"] is False
    assert kabuto["bar"]["transparent"] is False
    assert kabuto["bar"]["showShadow"] is True
    assert kabuto["dock"]["variant"] == "default"
    assert all(s["kind"] == "solid" for s in kabuto["rawSurfaces"].values())
    # Base canónica del Kabuto original: hover/interior = chipHover
    # (surfaceContainerHighest) y las tarjetas popup llevan borde de 1 px.
    assert kabuto["surfaces"]["focus"]["stops"][0]["color"].lower() == "#36343b"
    assert kabuto["surfaces"]["internalbg"]["stops"][0]["color"].lower() == "#36343b"
    assert kabuto["surfaces"]["popup"]["border"]["width"] == 1
    assert kabuto["surfaces"]["bar"]["border"]["width"] == 0
    assert data["validation"]["radiusKabuto"] == 16
    assert data["validation"]["radiusTopKabuto"] == 18


def test_dotsquared_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["dotsquared"]
    assert profile["palette"] == "material"
    assert profile["colors"] is None
    assert profile["roundness"] == 0
    assert profile["screenCorners"] is False
    assert profile["shadows"] == {
        "opacity": 0.5, "blur": 0, "offsetX": 1, "offsetY": 1,
        "color": "#000000"
    }
    assert profile["fonts"]["kind"] == "mono"
    assert profile["fonts"]["family"] == "Terminus"
    assert profile["bar"]["shape"] == "pill"
    assert profile["bar"]["pillStyle"] == "squished"
    assert profile["bar"]["squished"] is True
    assert profile["bar"]["frame"] is False
    assert profile["bar"]["showShadow"] is True
    assert profile["bar"]["transparent"] is True
    assert profile["bar"]["position"] == "top"
    assert profile["dock"] == {
        "variant": "floating", "margin": 4, "spacing": 4, "position": "left"
    }
    assert raw_surface(profile, "bar") == raw_surface(profile, "bg")
    assert raw_surface(profile, "dock") == raw_surface(profile, "bg")
    assert raw_surface(profile, "chip") == raw_surface(profile, "bg")
    # srBg / srPopup / srInternalBg / srFocus / srCommon: halftone exacto.
    bg = raw_surface(profile, "bg")
    assert bg["kind"] == "halftone"
    assert bg["halftone"]["dotMin"] == pytest.approx(2.040334302325581)
    assert bg["halftone"]["dotMax"] == 2
    assert bg["halftone"]["dotColor"] == "background"
    assert bg["halftone"]["backgroundColor"] == "surface"
    assert bg["border"] == {"color": "surfaceVariant", "width": 1}
    popup = raw_surface(profile, "popup")
    assert popup["halftone"]["dotMin"] == pytest.approx(2.0494186046511627)
    assert popup["halftone"]["dotMax"] == pytest.approx(2.0100532945736433)
    assert popup["halftone"]["dotColor"] == "surfaceDim"
    assert popup["halftone"]["backgroundColor"] == "surfaceBright"
    assert raw_surface(profile, "rail")["kind"] == "linear"
    assert raw_surface(profile, "pane")["kind"] == "linear"
    assert raw_surface(profile, "card")["kind"] == "halftone"
    assert raw_surface(profile, "card")["halftone"]["dotMin"] == pytest.approx(
        2.003391472868217
    )
    focus = raw_surface(profile, "focus")
    assert focus["kind"] == "halftone"
    assert focus["halftone"]["dotColor"] == "surface"
    assert focus["halftone"]["backgroundColor"] == "surfaceBright"
    assert focus["border"] == {"color": "surfaceTint", "width": 1}
    primary = raw_surface(profile, "primary")
    assert primary["kind"] == "linear"
    assert primary["stops"] == [["primary", 0]]
    assert primary["border"] == {"color": "overPrimaryContainer", "width": 1}
    assert raw_surface(profile, "primaryFocus")["stops"] == [
        ["overPrimaryContainer", 0]
    ]
    internal = raw_surface(profile, "internalbg")
    assert internal["kind"] == "halftone"
    assert internal["halftone"]["dotMin"] == pytest.approx(1.9670542635658914)
    assert internal["halftone"]["dotColor"] == "surface"
    assert internal["halftone"]["backgroundColor"] == "background"
    # La trama es visible con paletas oscuras y claras.
    for palette_key in ("surfaces", "surfacesLight"):
        ht = profile[palette_key]["bg"]["halftone"]
        assert ht["dotColor"].lower() != ht["backgroundColor"].lower()
    assert data["validation"]["radiusRetro"] == 0
    assert data["validation"]["radiusTopRetro"] == 0


def test_frutiger_aero_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["frutiger-aero"]
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#e8f6ff"
    assert profile["colors"]["blueContainer"].lower() == "#b9e4ff"
    assert profile["colors"]["greenContainer"].lower() == "#c7f2e2"
    assert profile["roundness"] == 16
    assert profile["screenCorners"] is True
    assert profile["shadows"]["opacity"] == pytest.approx(0.25)
    assert profile["shadows"]["blur"] == 1
    assert profile["bar"]["shape"] == "pill"
    assert profile["bar"]["frame"] is False
    assert profile["bar"]["frameThickness"] == 6
    assert profile["bar"]["showBorder"] is False
    assert profile["bar"]["showShadow"] is True
    assert profile["bar"]["transparent"] is True
    assert profile["dock"] == {
        "variant": "floating", "margin": 4, "spacing": 4, "position": "bottom"
    }
    # srBg / srPopup / srInternalBg: radial azul-verde desde (0.5, 0).
    bg = raw_surface(profile, "bg")
    assert bg["kind"] == "radial"
    assert bg["opacity"] == pytest.approx(0.8)
    assert bg["centerX"] == pytest.approx(0.5)
    assert bg["centerY"] == 0
    assert bg["stops"] == [
        ["blueContainer", 0], ["surfaceContainerLowest", 0.5],
        ["blueContainer", 0.501], ["greenContainer", 1],
    ]
    assert bg["border"] == {"color": "surfaceBright", "width": 0}
    popup = raw_surface(profile, "popup")
    assert popup["kind"] == "radial"
    assert popup["stops"] == [
        ["blueContainer", 0], ["surfaceContainerLowest", 0.5],
        ["surface", 0.501], ["greenContainer", 1],
    ]
    assert popup["border"] == {"color": "surfaceBright", "width": 2}
    assert raw_surface(profile, "bar") == bg
    assert raw_surface(profile, "dock") == bg
    assert raw_surface(profile, "chip") == bg
    internal = raw_surface(profile, "internalbg")
    assert internal["kind"] == "radial"
    assert internal["border"] == {"color": "surfaceBright", "width": 2}
    rail = raw_surface(profile, "rail")
    assert rail["kind"] == "radial"
    assert rail["opacity"] == pytest.approx(0.7)
    assert rail["stops"] == [
        ["surface", 0], ["surfaceContainerLowest", 0.5],
        ["surface", 0.501], ["background", 1],
    ]
    assert rail["border"] == {"color": "surfaceBright", "width": 2}
    assert raw_surface(profile, "pane") == rail
    card = raw_surface(profile, "card")
    assert card["kind"] == "linear"
    assert card["opacity"] == pytest.approx(0.7)
    assert card["stops"] == [["surface", 0], ["surfaceContainerLowest", 1]]
    assert card["border"] == {"color": "secondaryFixed", "width": 2}
    assert raw_surface(profile, "common") == card
    focus = raw_surface(profile, "focus")
    assert focus["kind"] == "radial"
    assert focus["opacity"] == pytest.approx(0.5)
    assert focus["stops"] == [
        ["surfaceBright", 0], ["surfaceBright", 0.501],
        ["surfaceContainerLowest", 0.5], ["surfaceContainerLowest", 1],
    ]
    assert focus["border"] == {"color": "surfaceContainerLowest", "width": 2}
    primary = raw_surface(profile, "primary")
    assert primary["kind"] == "radial"
    assert primary["opacity"] == pytest.approx(0.8)
    assert primary["centerY"] == pytest.approx(0.02842531922043011)
    assert primary["stops"][0] == ["primaryFixedDim", 0]
    assert primary["stops"][-1] == ["primaryFixedDim", 1]
    assert primary["border"] == {"color": "primaryFixed", "width": 2}
    primary_focus = raw_surface(profile, "primaryFocus")
    assert primary_focus["kind"] == "radial"
    assert primary_focus["opacity"] == pytest.approx(0.5)
    assert primary_focus["border"] == {"color": "primaryFixed", "width": 2}
    # Colores fijos: no depende de la paleta activa.
    assert profile["surfaces"] == profile["surfacesLight"]


def test_frutiger_aqua_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["frutiger-aqua"]
    assert profile["palette"] is None
    assert profile["colors"] is not None
    values = {value.lower() for value in profile["colors"].values()}
    for expected in ("#99d0fc", "#1686d1", "#0d75bc", "#128adb",
                     "#1a548b", "#769cdb"):
        assert expected in values
    assert profile["roundness"] == 16
    assert profile["screenCorners"] is True
    assert profile["shadows"]["opacity"] == 0
    assert profile["bar"]["shape"] == "pill"
    assert profile["bar"]["frame"] is False
    assert profile["bar"]["showBorder"] is False
    assert profile["bar"]["showShadow"] is False
    assert profile["bar"]["position"] == "bottom"
    assert profile["bar"]["transparent"] is False
    assert profile["dock"] == {
        "variant": "integrated", "margin": 4, "spacing": 4, "position": "bottom"
    }
    bar = profile["surfaces"]["bar"]
    assert bar["kind"] == "radial"
    assert bar["opacity"] == pytest.approx(0.81)
    assert bar["centerX"] == pytest.approx(0.5240780409946236)
    assert bar["centerY"] == 0
    assert [stop["color"].lower() for stop in bar["stops"]] == [
        "#769cdb", "#769cdb", "#1a548b", "#1a548b"
    ]
    assert bar["border"] == {"color": "#99d0fc", "width": 0}
    bg = raw_surface(profile, "bg")
    assert bg["kind"] == "linear"
    assert bg["opacity"] == pytest.approx(0.81)
    assert bg["border"] == {"color": "outline", "width": 2}
    assert profile["surfaces"]["bg"]["border"]["color"].lower() == "#4da1da"
    popup = raw_surface(profile, "popup")
    assert popup["opacity"] == pytest.approx(0.9)
    assert popup["border"] == {"color": "outline", "width": 2}
    assert profile["surfaces"]["popup"]["border"]["color"].lower() == "#4da1da"
    assert raw_surface(profile, "dock") == bg
    assert raw_surface(profile, "chip") == bg
    assert raw_surface(profile, "rail")["kind"] == "radial"
    assert raw_surface(profile, "pane")["kind"] == "radial"
    assert raw_surface(profile, "card")["kind"] == "linear"
    assert raw_surface(profile, "common")["kind"] == "linear"
    focus = raw_surface(profile, "focus")
    assert focus["kind"] == "linear"
    assert focus["opacity"] == pytest.approx(0.8)
    assert focus["border"] == {"color": "aquaFocusBorder", "width": 2}
    assert profile["surfaces"]["focus"]["border"]["color"].lower() == "#273192"
    resolved_focus = profile["surfaces"]["focus"]
    assert [stop["color"].lower() for stop in resolved_focus["stops"]] == [
        "#324cc8", "#182183", "#050c2d", "#090a3b"
    ]
    primary = raw_surface(profile, "primary")
    assert primary["kind"] == "radial"
    assert primary["centerY"] == pytest.approx(0.02842531922043011)
    assert primary["border"] == {"color": "primaryFixed", "width": 2}
    primary_focus = raw_surface(profile, "primaryFocus")
    assert primary_focus["kind"] == "radial"
    assert primary_focus["opacity"] == pytest.approx(0.5)
    assert primary_focus["border"] == {"color": "primaryFixed", "width": 2}
    internal = raw_surface(profile, "internalbg")
    assert internal["kind"] == "radial"
    assert internal["opacity"] == pytest.approx(0.8)
    assert internal["border"] == {"color": "outline", "width": 2}
    assert profile["surfaces"]["internalbg"]["border"]["color"].lower() == (
        "#4da1da"
    )
    pane_border = profile["surfaces"]["pane"]["border"]["color"]
    assert pane_border.lower() == profile["colors"]["cyan"].lower()
    assert data["colorResolution"]["override"].lower() == "#99d0fc"
    assert data["colorResolution"]["cyan"].lower() == "#7fe7f5"


def test_gnome_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["gnome"]
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#000000"
    assert profile["colors"]["primary"].lower() == "#3584e4"
    assert profile["roundness"] == 16
    assert profile["screenCorners"] is True
    assert profile["shadows"] == {
        "opacity": 0.5, "blur": 1, "offsetX": 0, "offsetY": 0,
        "color": "#000000"
    }
    assert all(
        surface["kind"] == "solid"
        for surface in profile["surfaces"].values()
    )
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["frameThickness"] == 0
    assert profile["bar"]["contain"] is True
    assert profile["bar"]["showBorder"] is False
    assert profile["bar"]["showShadow"] is True
    assert profile["bar"]["position"] == "top"
    assert profile["bar"]["transparent"] is False
    assert profile["dock"] == {
        "variant": "floating", "margin": 4, "spacing": 4, "position": "bottom"
    }
    # Sólo srPopup lleva borde (surfaceBright, 2 px).
    assert raw_surface(profile, "popup")["border"] == {
        "color": "surfaceBright", "width": 2
    }
    for variant in SURFACE_VARIANTS:
        if variant == "popup":
            continue
        assert raw_surface(profile, variant)["border"]["width"] == 0, variant
    assert profile["surfaces"]["bar"]["border"]["width"] == 0
    assert profile["surfaces"]["popup"]["border"]["width"] == 2
    assert profile["surfaces"]["primary"]["stops"][0]["color"].lower() == "#3584e4"
    assert profile["surfaces"]["primaryFocus"]["stops"][0]["color"].lower() == (
        "#1b4b7a"
    )
    assert profile["surfaces"] == profile["surfacesLight"]


def test_liquid_glass_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["liquid-glass"]
    assert profile["palette"] == "oled"
    assert profile["colors"] is None
    assert profile["roundness"] == 14
    assert profile["screenCorners"] is True
    assert data["validation"]["radiusGlass"] == 14
    assert data["validation"]["radiusTopGlass"] == 16
    assert profile["shadows"]["opacity"] == pytest.approx(0.5)
    assert profile["shadows"]["blur"] == 1
    assert profile["bar"]["shape"] == "pill"
    assert profile["bar"]["frame"] is False
    assert profile["bar"]["showBorder"] is False
    assert profile["bar"]["showShadow"] is True
    assert profile["bar"]["transparent"] is True
    assert profile["bar"]["contain"] is True  # containBar del preset; sin frame no contiene
    assert profile["dock"] == {
        "variant": "floating", "margin": 4, "spacing": 4, "position": "bottom"
    }
    kinds = {surface["kind"] for surface in profile["surfaces"].values()}
    assert kinds == {"linear", "radial"}
    bg = raw_surface(profile, "bg")
    assert bg["kind"] == "radial"
    assert bg["opacity"] == pytest.approx(0.3)
    assert bg["centerX"] == pytest.approx(0.401377688172043)
    assert bg["centerY"] == pytest.approx(0.3990255376344086)
    assert bg["stops"] == [["background", 0.25], ["overBackground", 0.75]]
    assert bg["border"] == {"color": "surfaceVariant", "width": 0}
    assert raw_surface(profile, "bar") == bg
    assert raw_surface(profile, "dock") == bg
    assert raw_surface(profile, "chip") == bg
    popup = raw_surface(profile, "popup")
    assert popup["kind"] == "linear"
    assert popup["opacity"] == pytest.approx(0.3)
    assert popup["stops"] == [["background", 0], ["overSurfaceVariant", 1]]
    assert popup["border"] == {"color": "surfaceVariant", "width": 1}
    focus = raw_surface(profile, "focus")
    assert focus["kind"] == "radial"
    assert focus["opacity"] == pytest.approx(0.5)
    assert focus["stops"] == [["surfaceBright", 0], ["overSurfaceVariant", 1]]
    primary = raw_surface(profile, "primary")
    assert primary["kind"] == "radial"
    assert primary["opacity"] == pytest.approx(0.5)
    assert primary["centerX"] == pytest.approx(0.6005124327956989)
    assert primary["centerY"] == pytest.approx(0.6032006048387096)
    assert primary["stops"] == [["primary", 0.25], ["overBackground", 0.75]]
    assert primary["border"] == {"color": "primary", "width": 0}
    primary_focus = raw_surface(profile, "primaryFocus")
    assert primary_focus["kind"] == "radial"
    assert primary_focus["opacity"] == pytest.approx(0.7)
    assert primary_focus["centerX"] == pytest.approx(0.40072664650537637)
    assert primary_focus["centerY"] == pytest.approx(0.4031628024193548)
    assert primary_focus["stops"] == [
        ["overPrimaryContainer", 0.25], ["overBackground", 0.75]
    ]
    internal = raw_surface(profile, "internalbg")
    assert internal["kind"] == "radial"
    assert internal["opacity"] == pytest.approx(0.2)
    assert internal["stops"] == [["background", 0], ["overSurfaceVariant", 1]]
    # Sigue una paleta dinámica: oscura y clara producen cristales distintos.
    assert profile["surfaces"] != profile["surfacesLight"]


def test_manga_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["manga"]
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#ffffff"
    assert profile["colors"]["primary"].lower() == "#d7263d"
    assert profile["roundness"] == 16
    assert profile["screenCorners"] is True
    assert profile["shadows"] == {
        "opacity": 0.5, "blur": 1, "offsetX": 0, "offsetY": 0,
        "color": "#000000"
    }
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["frameThickness"] == 8
    assert profile["bar"]["contain"] is False
    assert profile["bar"]["showBorder"] is False
    assert profile["bar"]["showShadow"] is True
    assert profile["bar"]["transparent"] is True
    assert profile["bar"]["position"] == "top"
    assert profile["dock"] == {
        "variant": "default", "margin": 4, "spacing": 4, "position": "bottom"
    }
    # El preset Manga es halftone en todas las superficies.
    assert all(
        surface["kind"] == "halftone"
        for surface in profile["surfaces"].values()
    )
    bg = raw_surface(profile, "bg")
    assert bg["halftone"] == {
        "dotMin": 0, "dotMax": 2, "start": 0, "end": 1,
        "dotColor": "background", "backgroundColor": "surface"
    }
    assert bg["border"] == {"color": "surfaceBright", "width": 0}
    assert raw_surface(profile, "bar") == bg
    assert raw_surface(profile, "dock") == bg
    popup = raw_surface(profile, "popup")
    assert popup["halftone"]["dotColor"] == "surface"
    assert popup["halftone"]["backgroundColor"] == "background"
    focus = raw_surface(profile, "focus")
    assert focus["halftone"]["dotColor"] == "surfaceVariant"
    assert focus["halftone"]["backgroundColor"] == "surfaceContainerLowest"
    primary = raw_surface(profile, "primary")
    assert primary["halftone"]["dotColor"] == "primaryFixed"
    assert primary["halftone"]["backgroundColor"] == "primary"
    primary_focus = raw_surface(profile, "primaryFocus")
    assert primary_focus["halftone"]["dotColor"] == "primary"
    assert primary_focus["halftone"]["backgroundColor"] == "primaryFixed"
    assert primary_focus["halftone"]["dotMax"] == pytest.approx(
        1.9963942307692308
    )
    internal = raw_surface(profile, "internalbg")
    assert internal["halftone"]["dotColor"] == "background"
    assert internal["halftone"]["backgroundColor"] == "surface"
    # Color fijo: no depende de la paleta activa.
    assert profile["surfaces"] == profile["surfacesLight"]
    assert profile["surfaces"]["primary"]["itemColor"].lower() == "#000000"


def test_retro_follows_ambxst_preset_recipes(data: dict) -> None:
    profile = by_id(data)["retro"]
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#f2ecd9"
    assert profile["colors"]["primary"].lower() == "#1f6f54"
    assert profile["roundness"] == 0
    assert profile["screenCorners"] is False
    assert profile["shadows"] == {
        "opacity": 0.5, "blur": 0, "offsetX": 1, "offsetY": 1,
        "color": "#1B1710"
    }
    assert profile["fonts"]["kind"] == "mono"
    assert profile["fonts"]["family"] == "Terminus"
    assert profile["fonts"]["size"] == 12
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["frameThickness"] == 4
    assert profile["bar"]["contain"] is True
    assert profile["bar"]["showBorder"] is True
    assert profile["bar"]["showShadow"] is True
    assert profile["bar"]["position"] == "bottom"
    assert profile["bar"]["transparent"] is False
    assert profile["dock"] == {
        "variant": "integrated", "margin": 4, "spacing": 4, "position": "left"
    }
    bar = raw_surface(profile, "bar")
    assert bar["kind"] == "halftone"
    assert bar["halftone"]["dotMin"] == 2
    assert bar["halftone"]["dotMax"] == 2
    assert bar["halftone"]["dotColor"] == "surfaceBright"
    assert bar["halftone"]["backgroundColor"] == "surfaceDim"
    assert bar["border"] == {"color": "surfaceTint", "width": 1}
    assert raw_surface(profile, "bg")["kind"] == "halftone"
    assert raw_surface(profile, "dock")["kind"] == "halftone"
    assert raw_surface(profile, "card")["kind"] == "halftone"
    assert raw_surface(profile, "chip")["kind"] == "halftone"
    assert raw_surface(profile, "focus")["kind"] == "halftone"
    assert raw_surface(profile, "popup")["halftone"]["dotMax"] == pytest.approx(
        2.0100532945736433
    )
    assert raw_surface(profile, "rail")["kind"] == "linear"
    assert raw_surface(profile, "pane")["kind"] == "linear"
    assert raw_surface(profile, "internalbg")["kind"] == "linear"
    assert raw_surface(profile, "internalbg")["stops"] == [["outlineVariant", 0]]
    assert raw_surface(profile, "internalbg")["border"] == {
        "color": "overSurfaceVariant", "width": 1
    }
    primary = raw_surface(profile, "primary")
    assert primary["stops"] == [["primary", 0]]
    assert primary["border"] == {"color": "overPrimaryContainer", "width": 1}
    assert raw_surface(profile, "primaryFocus")["stops"] == [
        ["overPrimaryContainer", 0]
    ]
    for surface in profile["rawSurfaces"].values():
        assert surface["border"]["width"] <= 1
    assert profile["surfaces"] == profile["surfacesLight"]


def test_every_profile_has_a_distinct_visual_identity(data: dict) -> None:
    profiles = data["profiles"]

    assert len({p["name"] for p in profiles}) == len(profiles)
    assert len({p["kanji"] for p in profiles}) == len(profiles)
    assert len({p["description"] for p in profiles}) == len(profiles)
    signatures = set()
    recipe_signatures = set()
    fixed_palettes = []
    for profile in profiles:
        surface_kinds = tuple(sorted({
            s["kind"] for s in profile["surfaces"].values()
        }))
        signature = (
            profile["palette"],
            profile["colors"] is not None,
            profile["roundness"],
            profile["corners"],
            profile["chamfer"],
            profile["screenCorners"],
            profile["corner"] is not None,
            profile["steps"] is not None,
            profile["fonts"]["kind"],
            profile["fonts"]["family"],
            profile["fonts"]["size"],
            profile["bar"]["shape"],
            profile["bar"]["pillStyle"],
            profile["bar"]["frame"],
            profile["bar"]["frameThickness"],
            profile["bar"]["contain"],
            profile["bar"]["showBorder"],
            profile["bar"]["showShadow"],
            profile["bar"]["transparent"],
            profile["bar"]["position"],
            profile["dock"]["variant"],
            profile["dock"]["margin"],
            profile["dock"]["spacing"],
            profile["dock"]["position"],
            profile["shadows"]["opacity"],
            profile["shadows"]["blur"],
            profile["shadows"]["offsetX"],
            profile["shadows"]["offsetY"],
            profile["shadows"]["color"].lower(),
            surface_kinds,
        )
        assert signature not in signatures, f"{profile['id']} repite otra identidad"
        signatures.add(signature)

        recipe = json.dumps(
            {
                "surfaces": profile["rawSurfaces"],
                "bar": profile["bar"],
                "dock": profile["dock"],
                "shadows": profile["shadows"],
                "roundness": profile["roundness"],
                "corners": profile["corners"],
                "fonts": profile["fonts"],
            },
            sort_keys=True,
        )
        assert recipe not in recipe_signatures, (
            f"{profile['id']} repite la receta visual de otro perfil"
        )
        recipe_signatures.add(recipe)

        if profile["colors"] is not None:
            normalized = json.dumps(profile["colors"], sort_keys=True)
            assert normalized not in fixed_palettes, (
                f"{profile['id']} repite la paleta fija de otro perfil"
            )
            fixed_palettes.append(normalized)

    assert len(signatures) == len(profiles)
    assert len(recipe_signatures) == len(profiles)
    assert len(fixed_palettes) == 24
    # Los cuatro estilos Ryoku llevan tabla de partes; Lithic no usa steps.
    ryoku = by_id(data)
    for pid in ("lithic", "material", "adwaita", "fluent"):
        assert ryoku[pid]["corner"] is not None, pid
    assert ryoku["lithic"]["steps"] is None
    for pid in ("material", "adwaita", "fluent"):
        assert ryoku[pid]["steps"] is not None, pid


def test_profiles_return_copies_and_validate_ids(data: dict) -> None:
    assert data["immutability"] == {
        "profileUnchanged": True,
        "surfacesUnchanged": True,
        "lithicUnchanged": True,
        "listUnchanged": True,
    }
    validation = data["validation"]
    assert validation["invalidProfileFallback"] == "kabuto"
    assert validation["invalidNormalize"] == "kabuto"
    assert validation["invalidFind"] is None
    assert validation["invalidIsValid"] is False
    assert validation["emptyIsValid"] is False
    assert validation["kabutoIsValid"] is True
    assert validation["upperNormalize"] == "kabuto"
    assert validation["legacyLithicNormalize"] == "lithic"
    assert validation["legacyMaterialNormalize"] == "material"
    assert validation["legacyAdwaitaNormalize"] == "adwaita"
    assert validation["legacyFluentNormalize"] == "fluent"
    assert validation["legacyLithicValid"] is True
    assert validation["legacyAmbxstDefault"] == "kabuto"
    assert validation["legacyCaelestiax"] == "kabuto"
    assert validation["legacyIsValid"] is False
    assert data["colorResolution"]["base"].lower() == "#d0bcff"
    assert data["colorResolution"]["hex"].lower() == "#aabbcc"
    assert data["validation"]["cornersOf"]["lithic"] == "cut"
    assert data["validation"]["chamferOf"]["lithic"] == 8
    assert data["validation"]["cornersOf"]["kabuto"] == "round"
    assert data["validation"]["chamferOf"]["kabuto"] == 0


def test_apply_shape_overrides_without_mutating_catalog(data: dict) -> None:
    shape = data["shape"]
    assert shape["before"] == shape["after"]
    profiles = by_id(data)

    # auto reproduce exactamente la forma del perfil, sin tocar metadatos.
    for profile_id in data["ids"]:
        auto = shape["autoAll"][profile_id]
        original = profiles[profile_id]
        for key in (
            "id", "roundness", "corners", "chamfer", "screenCorners",
            "corner", "steps", "shadows", "fonts", "bar", "dock",
        ):
            assert auto.get(key) == original.get(key), f"{profile_id}.{key}"

    # Barra, dock y esquinas se pueden cambiar por separado.
    custom = shape["custom"]
    assert custom["bar"]["shape"] == "lip"
    assert custom["dock"]["variant"] == "default"
    assert custom["corners"] == "round"
    assert custom["roundness"] == 0
    assert custom["chamfer"] == 0
    assert custom["id"] == "liquid-glass"

    # El chaflán a 45° activa corners "cut" y anula el redondeo.
    cut = shape["cut"]
    assert cut["bar"]["shape"] == "contained"
    assert cut["dock"]["variant"] == "integrated"
    assert cut["corners"] == "cut"
    assert cut["roundness"] == 0
    assert cut["chamfer"] == 8

    pill = shape["pill"]
    assert pill["bar"]["shape"] == "pill"
    assert pill["dock"]["variant"] == "floating"
    assert pill["corners"] == "round"
    assert pill["roundness"] == 14

    # Un perfil cortado puede volver a esquinas redondeadas y conserva su
    # tabla de partes; el corte explícito no la muta.
    lithic_round = shape["lithicRound"]
    assert lithic_round["corners"] == "round"
    assert lithic_round["chamfer"] == 0
    assert lithic_round["roundness"] == 16
    assert lithic_round["corner"] == profiles["lithic"]["corner"]
    assert shape["lithicCut"]["corners"] == "cut"
    assert shape["lithicCut"]["chamfer"] == 8
    assert shape["lithicCut"]["corner"] == profiles["lithic"]["corner"]
    assert shape["retroRound"]["corners"] == "round"
    assert shape["retroRound"]["roundness"] == 16
    assert shape["retroRound"]["chamfer"] == 0
    assert shape["adwaitaCut"]["corners"] == "cut"
    assert shape["adwaitaCut"]["roundness"] == 0
    assert shape["adwaitaCut"]["chamfer"] == 8
    assert shape["adwaitaCut"]["corner"] == profiles["adwaita"]["corner"]
    assert shape["adwaitaCut"]["steps"] == profiles["adwaita"]["steps"]
    assert shape["kabutoAuto"]["bar"]["shape"] == "lip"
    assert shape["dots"]["bar"]["shape"] == "pill"
    assert shape["dots"]["dock"]["variant"] == "floating"
    assert shape["dots"]["bar"]["squished"] is True
    assert shape["dots"]["screenCorners"] is False

    # Entradas inválidas se ignoran sin romper la forma del perfil.
    assert shape["invalid"]["bar"]["shape"] == "pill"
    assert shape["invalid"]["dock"]["variant"] == "floating"
    assert shape["invalid"]["corners"] == "round"
    assert shape["unknown"]["id"] == "kabuto"
    assert shape["unknown"]["bar"]["shape"] == "pill"


def test_theme_style_persists_the_visual_profile() -> None:
    contents = THEME_STYLE.read_text(encoding="utf-8")

    assert 'import "StyleProfiles.js" as StyleProfiles' in contents
    assert 'property string profile: "kabuto"' in contents
    assert contents.count('property string profile: "kabuto"') >= 2
    assert "function setProfile(value)" in contents
    assert "function applyProfile(value)" in contents
    assert "StyleProfiles.isValidId(value)" in contents
    assert "StyleProfiles.normalizeId(value)" in contents
    assert "StyleProfiles.profile(normalized)" in contents
    assert "root.setStyle(nextStyle)" in contents
    assert 'normalized !== "kabuto"' in contents
    assert "onProfileChanged" in contents
    assert '\\"profile\\":' in contents
    assert "StyleProfiles.isValidId(adapter.profile)" in contents
    assert "StyleProfiles.normalizeId(adapter.profile)" in contents
    # Los cambios externos (CLI style, edición de style.json) se aplican en
    # caliente en cada recarga, no sólo la primera vez.
    assert "Se aplica en cada recarga" in contents
    assert "root.syncing = true;" in contents
    assert "if (root.loaded)\n                return;" not in contents
    assert "root.syncing = false;" in contents
    # Los contratos previos de style/auto siguen presentes.
    assert 'property string style: "material"' in contents
    assert "property bool auto: false" in contents
    assert '\\"style\\":' in contents
    assert '\\"auto\\":' in contents


def test_theme_exposes_profile_surfaces_and_tokens() -> None:
    contents = THEME.read_text(encoding="utf-8")

    assert 'import "StyleProfiles.js" as StyleProfiles' in contents
    assert "readonly property string profileId:" in contents
    assert "readonly property var styleProfile:" in contents
    assert "StyleProfiles.profile(theme.profileId)" in contents
    assert "readonly property int roundness:" in contents
    assert "readonly property string corners:" in contents
    assert "readonly property int chamfer:" in contents
    assert "StyleProfiles.cornersOf(" in contents
    assert "StyleProfiles.chamferOf(" in contents
    assert "readonly property int radius:" in contents
    assert "readonly property int radiusTop:" in contents
    assert "readonly property var surfaces:" in contents
    assert "StyleProfiles.resolveSurfaces(" in contents
    assert "function surfaceFor(" in contents
    assert "readonly property var m3Colors:" in contents
    assert "StyleProfiles.resolvePalette(" in contents
    assert "readonly property var barStyle:" in contents
    assert "readonly property var dockStyle:" in contents
    assert "readonly property real shadowOpacity:" in contents
    assert "readonly property real shadowBlur:" in contents
    assert "readonly property int shadowOffsetY:" in contents
    assert "readonly property int shadowOffsetX:" in contents
    assert "readonly property string fontUI:" in contents
    assert "readonly property string fontSerif:" in contents
    assert "readonly property string fontJP:" in contents
    assert "theme.styleProfile.fonts.family" in contents
    assert "theme.styleProfile.fonts.serif" in contents
    assert "theme.styleProfile.fonts.jp" in contents
    assert "theme.styleProfile.shadows.opacity" in contents
    assert "theme.styleProfile.shadows.blur" in contents
    assert "theme.styleProfile.shadows.offsetY" in contents
    assert "theme.styleProfile.bar" in contents
    assert "theme.styleProfile.dock" in contents
    assert "theme.roundness === 0 ? 0 : theme.roundness + 2" in contents


def test_styled_surface_draws_profile_surfaces_with_canvas() -> None:
    assert STYLED_SURFACE.is_file()
    contents = STYLED_SURFACE.read_text(encoding="utf-8")

    assert "QtQuick.Controls" not in contents
    assert 'import "../theme"' in contents
    assert 'property string variant: "card"' in contents
    assert 'property string profileId: ""' in contents
    assert "property int radius: -1" in contents
    assert "default property alias content:" in contents
    assert "Canvas {" in contents
    assert "Theme.surfaces" in contents
    assert "Theme.radius" in contents
    assert "requestPaint()" in contents
    assert "createLinearGradient" in contents
    assert "createRadialGradient" in contents
    assert "halftone" in contents
    assert "dotMin" in contents
    assert "dotMax" in contents
    assert "roundedPath" in contents
    assert "chamferPath" in contents
    assert "chamferSize" in contents
    assert "cutCorners" in contents
    assert "globalAlpha" in contents
    # La superficie no inventa colores hex: todo sale del tema/perfil.
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)


def test_styled_surface_previews_any_profile(data: dict) -> None:
    contents = STYLED_SURFACE.read_text(encoding="utf-8")

    assert 'import "../theme/StyleProfiles.js" as StyleProfiles' in contents
    assert "StyleProfiles.isValidId(root.profileId)" in contents
    assert "StyleProfiles.profile(root.profileId)" in contents
    assert "StyleProfiles.resolveSurfaces(" in contents
    assert "StyleProfiles.resolvePalette(" in contents
    assert "Theme.basePalette" in contents
    assert "StyleProfiles.radiusOf(root.profileId)" in contents
    assert "StyleProfiles.cornersOf(root.previewData)" in contents
    assert "StyleProfiles.chamferOf(root.previewData)" in contents
    assert "onProfileIdChanged" in contents
    assert "QtQuick.Controls" not in contents
    # Los radios de vista previa salen del catálogo puro.
    radii = data["validation"]["profileRadii"]
    assert radii["retro"] == 0
    assert radii["liquid-glass"] == 14
    assert radii["kabuto"] == 16
    assert radii["dotsquared"] == 0
    assert radii["gnome"] == 16
    assert radii["lithic"] == 0
    assert radii["material"] == 24
    assert radii["adwaita"] == 12
    assert radii["fluent"] == 8
    assert data["validation"]["radiusLithic"] == 0
    assert data["validation"]["radiusTopLithic"] == 0
    assert data["validation"]["radiusMaterial"] == 24
    assert data["validation"]["radiusAdwaita"] == 12
    assert data["validation"]["radiusFluent"] == 8
    assert data["validation"]["radiusInvalid"] == 16
    assert data["validation"]["cornersOf"]["lithic"] == "cut"
    assert data["validation"]["chamferOf"]["lithic"] == 8
    assert data["validation"]["cornersOf"]["kabuto"] == "round"
    assert data["validation"]["chamferOf"]["kabuto"] == 0


def test_theme_surfaces_for_previews_and_falls_back_to_kabuto(data: dict) -> None:
    contents = THEME.read_text(encoding="utf-8")

    assert "function surfacesFor(id)" in contents
    assert "StyleProfiles.normalizeId(id)" in contents
    assert "StyleProfiles.profile(" in contents
    assert "StyleProfiles.resolvePalette(profile, theme.basePaletteFor(profile))" in contents
    assert "StyleProfiles.resolveSurfaces(" in contents

    for profile in data["profiles"]:
        for variant in SURFACE_VARIANTS:
            surface = profile["surfaces"][variant]
            assert surface["kind"] in {"solid", "linear", "radial", "halftone"}
            for color in all_surface_colors(surface):
                assert HEX_COLOR.match(color)

    fallback = data["validation"]["fallbackSurfaces"]
    assert fallback == by_id(data)["kabuto"]["surfaces"]
    for variant in SURFACE_VARIANTS:
        assert fallback[variant]["variant"] == variant
        assert fallback[variant]["kind"] == "solid"
        assert HEX_COLOR.match(fallback[variant]["color"])
    assert fallback["common"]["border"]["width"] == 0


def test_qmldir_keeps_theme_singletons() -> None:
    contents = QMLDIR.read_text(encoding="utf-8")

    assert "singleton Theme " in contents
    assert "singleton ThemeStyle " in contents
    assert "singleton MatugenPalette " in contents


def test_ambxst_palette_roles_are_derived_like_ambxst_colors() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const palette = {
    surface: "#131319",
    surfaceContainerLowest: "#0e0e14",
    surfaceContainerLow: "#1b1b22",
    surfaceContainer: "#1f1f26",
    surfaceContainerHigh: "#2a2930",
    surfaceContainerHighest: "#35343b",
    fgSurface: "#e4e1eb",
    fgSurfaceVariant: "#c7c5d5",
    outline: "#918f9e",
    outlineVariant: "#464552",
    primary: "#c1c1ff",
    fgPrimary: "#1e1c8b",
    secondary: "#c3c2f2",
    tertiary: "#ffb869",
    error: "#ffb4ab",
    errorContainer: "#93000a",
    fgErrorContainer: "#ffdad6"
};
const r = S.resolvePalette("liquid-glass", palette);
const aero = S.resolvePalette("frutiger-aero", palette);
const manga = S.resolvePalette("manga", palette);
const retro = S.resolvePalette("retro", palette);
const dynamic = S.resolvePalette("material", palette);
const dots = S.resolvePalette("dotsquared", palette);
process.stdout.write(JSON.stringify({ r, aero, manga, retro, dynamic, dots }));
""".replace("__MODULE__", json.dumps(str(STYLE_PROFILES))).replace(
        "__LOADER__", json.dumps(str(STYLE_LOADER))
    )
    result = subprocess.run(  # noqa: S603
        [node, "-e", script], capture_output=True, text=True, timeout=60, check=False
    )
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    r = out["r"]

    # Ambxst Colors.qml: surface = background teñido con overBackground al
    # 10 %; surfaceBright al 20 %. background conserva el tono base.
    assert r["background"].lower() == "#131319"
    assert r["overBackground"].lower() == "#e4e1eb"
    assert r["overSurfaceVariant"].lower() == "#c7c5d5"
    assert r["surface"].lower() == "#28282e"
    assert r["surfaceBright"].lower() == "#3d3c43"
    assert r["surface"] != r["background"]
    assert r["surfaceBright"] != r["surface"]
    for role in (
        "surfaceDim", "surfaceVariant", "surfaceTint", "primaryContainer",
        "overPrimaryContainer", "primaryFixed", "primaryFixedDim",
        "secondaryContainer", "secondaryFixed", "secondaryFixedDim",
        "tertiaryContainer", "tertiaryFixed", "tertiaryFixedDim",
        "overPrimary", "overSecondary", "overTertiary", "overError",
        "overErrorContainer", "overWhiteContainer", "white",
    ):
        assert re.match(r"^#[0-9a-f]{6}$", r[role]), f"{role}={r[role]}"

    # Los perfiles con paleta característica conservan sus colores aunque
    # cambie la paleta activa; los dinámicos derivan los roles de ella.
    assert out["manga"]["background"].lower() == "#ffffff"
    assert out["manga"]["surface"].lower() == "#ededed"
    assert out["retro"]["background"].lower() == "#f2ecd9"
    assert out["retro"]["primary"].lower() == "#1f6f54"
    assert out["aero"]["background"].lower() == "#e8f6ff"
    assert out["aero"]["blueContainer"].lower() == "#b9e4ff"
    assert out["dynamic"]["background"].lower() == "#131319"
    assert out["dynamic"]["surface"].lower() == "#28282e"
    assert out["dynamic"]["surfaceBright"].lower() == "#3d3c43"
    assert out["dots"]["background"].lower() == "#131319"
    assert out["dots"]["surface"].lower() == "#28282e"

    # Paleta extendida de Ambxst: los tonos de acento se derivan para todos
    # los perfiles y cambian junto con la superficie clara u oscura.
    for role in (
        "red", "lightRed", "green", "lightGreen", "blue", "lightBlue",
        "yellow", "lightYellow", "cyan", "lightCyan", "magenta",
        "lightMagenta",
    ):
        assert re.match(r"^#[0-9a-f]{6}$", r[role]), f"{role}={r[role]}"
        for name in ("aero", "manga", "retro", "dynamic", "dots"):
            assert re.match(
                r"^#[0-9a-f]{6}$", out[name][role]
            ), f"{name}.{role}={out[name][role]}"
    assert len({r[role] for role in (
        "red", "green", "blue", "yellow", "cyan", "magenta"
    )}) == 6
    assert r["lightRed"] != r["red"]
    assert out["dynamic"]["red"] == r["red"]
    # Un perfil con acento propio lo conserva (Frutiger Aero define cyan).
    assert out["aero"]["cyan"] == "#7fd8e8"


def test_ambxst_halftone_profiles_keep_visible_contrast() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const dark = {
    surface: "#000000", surfaceContainerLowest: "#000000",
    surfaceContainerLow: "#080808", surfaceContainer: "#0f0f0f",
    surfaceContainerHigh: "#161616", surfaceContainerHighest: "#1e1e1e",
    fgSurface: "#f2f2f2", fgSurfaceVariant: "#b8b8b8", outline: "#6e6e6e",
    outlineVariant: "#2a2a2a", primary: "#a5a5ff", fgPrimary: "#02008b",
    secondary: "#adacf2", tertiary: "#ff9825", error: "#ff9285",
    errorContainer: "#930009", fgErrorContainer: "#ffc9c3"
};
const surfaces = S.resolveSurfaces("dotsquared", dark);
const manga = S.resolveSurfaces("manga", dark);
const retro = S.resolveSurfaces("retro", dark);
process.stdout.write(JSON.stringify({
    dots: surfaces,
    mangaKinds: Object.values(manga).map(s => s.kind),
    retroKinds: Object.values(retro).map(s => s.kind),
    mangaBg: manga.bg.halftone,
    retroBar: retro.bar.halftone
}));
""".replace("__MODULE__", json.dumps(str(STYLE_PROFILES))).replace(
        "__LOADER__", json.dumps(str(STYLE_LOADER))
    )
    result = subprocess.run(  # noqa: S603
        [node, "-e", script], capture_output=True, text=True, timeout=60, check=False
    )
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    dots = out["dots"]
    # Dotsquared mantiene la trama halftone con contraste visible.
    assert dots["bg"]["kind"] == "halftone"
    assert dots["bar"]["kind"] == "halftone"
    assert dots["focus"]["kind"] == "halftone"
    assert dots["internalbg"]["kind"] == "halftone"
    assert dots["bg"]["halftone"]["dotColor"].lower() != (
        dots["bg"]["halftone"]["backgroundColor"].lower()
    )
    assert dots["common"]["halftone"]["dotColor"].lower() != (
        dots["common"]["halftone"]["backgroundColor"].lower()
    )
    # Manga usa halftone en todo; Retro alterna halftone y lineales, con
    # tramas visibles en barra y fondo.
    assert set(out["mangaKinds"]) == {"halftone"}
    assert set(out["retroKinds"]) == {"halftone", "linear"}
    assert out["mangaBg"]["dotColor"].lower() != (
        out["mangaBg"]["backgroundColor"].lower()
    )
    assert out["retroBar"]["dotColor"].lower() != (
        out["retroBar"]["backgroundColor"].lower()
    )


def test_styled_surface_matches_ambxst_radial_and_halftone_math() -> None:
    contents = STYLED_SURFACE.read_text(encoding="utf-8")

    # Radial en coordenadas normalizadas (radius 1 con ctx.scale(w, h)).
    assert "ctx.scale(w, h)" in contents
    assert "ctx.createRadialGradient(cx, cy, 0, cx, cy, 1)" in contents
    assert "ctx.fillRect(0, 0, 1, 1)" in contents
    # Halftone: rejilla de 2 × dotMax, radio dotMax->dotMin y proyección del
    # gradiente, tal como el shader original.
    assert "const cellSize = Math.max(1, dotMax * 2)" in contents
    assert "dotRadius = dotMax + (dotMin - dotMax) * t" in contents
    assert "dotRadius = dotMax * (1 + growth)" in contents
    assert "projection < activeStart" in contents
    assert "projection > activeEnd" in contents


def test_styled_surface_uses_native_rectangle_only_for_simple_solids() -> None:
    contents = STYLED_SURFACE.read_text(encoding="utf-8")

    # La ruta rápida queda acotada a superficies sólidas opacas sin geometría
    # especial ni color propio; cualquier receta compleja sigue en Canvas.
    assert "readonly property bool fastSolid:" in contents
    fast = contents[
        contents.index("readonly property bool fastSolid:"):
        contents.index("// Color de texto/icono")
    ]
    for condition in (
        "!root.previewProfile",
        "!root.cutCorners",
        "!root.lip",
        'root.flushSide === ""',
        "!root.customColor",
        'root.surfaceKind === "solid"',
        "root.surfaceOpacity >= 0.999",
        "root.backgroundOpacity >= 0.999",
        "root.effectiveBorderWidth <= 1",
    ):
        assert condition in fast, condition

    # El fondo sólido usa Rectangle nativo y el Canvas se oculta; el bloque
    # Canvas, paintSurface y los degradados/halftones siguen intactos.
    assert "visible: root.fastSolid" in contents
    assert "visible: !root.fastSolid" in contents
    assert "color: root.surfaceFill" in contents
    assert "radius: root.resolvedRadius" in contents
    assert "border.width: root.effectiveShowBorder && root.effectiveBorderWidth > 0" in contents
    assert "border.color: root.effectiveBorderColor" in contents
    assert "Canvas {" in contents
    assert "onPaint: root.paintSurface()" in contents
    assert "function paintSurface()" in contents
    assert 'kind === "linear"' in contents
    assert 'kind === "radial"' in contents
    assert 'kind === "halftone"' in contents
    assert "root.outlinePath(ctx, 0, 0, w, h, root.resolvedRadius, root.chamferSize);" in contents


def test_control_surfaces_are_present_for_buttons_in_every_profile(data: dict) -> None:
    """Los perfiles incluyen superficies para botones/controles.

    ``focus`` (hover), ``primary`` (activo), ``primaryFocus`` (activo+hover)
    e ``internalbg`` (fondo interior) permiten que el tema/preset pinte
    también los botones, no sólo las tarjetas y los menús.
    """
    for profile in data["profiles"]:
        for variant in CONTROL_VARIANTS:
            assert variant in profile["surfaces"], (
                f"{profile['id']} no define la superficie de control {variant}"
            )
            surface = profile["surfaces"][variant]
            assert surface["stops"]
            assert HEX_COLOR.match(surface["itemColor"])
    assert data["variants"][-4:] == CONTROL_VARIANTS


def test_theme_exposes_item_color_and_styled_surface_carries_it() -> None:
    theme = THEME.read_text(encoding="utf-8")
    styled = STYLED_SURFACE.read_text(encoding="utf-8")

    assert "function surfaceItemColor(name)" in theme
    assert "surface && surface.itemColor ? surface.itemColor : theme.m3OnSurface" in theme
    assert "readonly property color itemColor:" in styled
    assert "root.surface && root.surface.itemColor" in styled
    assert "Theme.m3OnSurface" in styled


def test_duplicate_ambxst_profiles_are_removed_and_fall_back_to_kabuto(
    data: dict,
) -> None:
    assert "ambxst-default" not in data["ids"]
    assert "caelestiax" not in data["ids"]
    assert len(data["ids"]) == 44
    assert data["validation"]["legacyAmbxstDefault"] == "kabuto"
    assert data["validation"]["legacyCaelestiax"] == "kabuto"
    assert data["validation"]["legacyIsValid"] is False


def test_new_original_profiles_have_complete_recipes_and_fixed_palettes(
    data: dict,
) -> None:
    profiles = by_id(data)

    expected = {
        "neon": ("Neón", "電", 16),
        "aurora": ("Aurora", "極", 20),
        "nord": ("Nord", "北", 12),
        "tokyo-night": ("Tokyo Night", "夜", 12),
        "gruvbox": ("Gruvbox", "木", 8),
        "brutalist": ("Brutalista", "塊", 0),
    }

    for profile_id in NEW_PROFILE_IDS:
        assert profile_id in data["ids"], profile_id
        profile = profiles[profile_id]
        name, kanji, roundness = expected[profile_id]
        assert profile["name"] == name
        assert profile["kanji"] == kanji
        assert profile["description"].strip()
        assert len(profile["description"]) >= 30
        assert profile["palette"] is None
        assert profile["colors"] is not None
        assert profile["roundness"] == roundness
        assert profile["corners"] == "round"
        assert profile["chamfer"] == 0
        assert set(profile["rawSurfaces"]) == set(SURFACE_VARIANTS)
        assert set(profile["surfaces"]) == set(SURFACE_VARIANTS)
        assert set(profile["surfacesLight"]) == set(SURFACE_VARIANTS)
        # Paleta fija propia: no se contamina con la paleta dinámica base.
        assert profile["surfaces"] == profile["surfacesLight"]
        assert profile["resolvedPalette"] == profile["resolvedPaletteLight"]
        for palette_key, surface_key in (
            ("resolvedPalette", "surfaces"),
            ("resolvedPaletteLight", "surfacesLight"),
        ):
            resolved_palette = profile[palette_key]
            for variant in SURFACE_VARIANTS:
                surface = profile[surface_key][variant]
                assert HEX_COLOR.match(surface["itemColor"]), (
                    f"{profile_id}.{variant}: itemColor inválido"
                )
                samples = effective_samples(surface, resolved_palette)
                minimum = min(
                    contrast(surface["itemColor"], sample)
                    for sample in samples
                )
                assert minimum >= 3.0, (
                    f"{profile_id}.{variant}: contraste {minimum:.2f} "
                    f"({surface['itemColor']} sobre {samples})"
                )

    # Rasgos propios de cada nuevo lenguaje visual.
    neon = profiles["neon"]
    assert {s["kind"] for s in neon["surfaces"].values()} == {"linear", "radial"}
    assert neon["shadows"]["color"].lower() == "#8a2bff"
    assert neon["fonts"]["kind"] == "condensed"

    aurora = profiles["aurora"]
    assert all(
        surface["opacity"] < 1.0 for surface in aurora["rawSurfaces"].values()
    )
    assert {s["kind"] for s in aurora["surfaces"].values()} == {"linear", "radial"}
    assert aurora["screenCorners"] is True

    nord = profiles["nord"]
    assert {s["kind"] for s in nord["surfaces"].values()} == {"solid", "linear"}
    assert nord["fonts"]["kind"] == "sans"

    tokyo = profiles["tokyo-night"]
    assert tokyo["roundness"] == 12
    assert {s["kind"] for s in tokyo["surfaces"].values()} == {"linear", "radial"}

    gruvbox = profiles["gruvbox"]
    assert gruvbox["roundness"] == 8
    assert {s["kind"] for s in gruvbox["surfaces"].values()} == {"solid", "linear"}

    brutalist = profiles["brutalist"]
    assert brutalist["roundness"] == 0
    assert brutalist["screenCorners"] is False
    assert brutalist["shadows"] == {
        "opacity": 1, "blur": 0, "offsetX": 4, "offsetY": 4,
        "color": "#111111",
    }
    assert brutalist["fonts"]["kind"] in {"mono", "sans"}
    for variant in SURFACE_VARIANTS:
        raw = raw_surface(brutalist, variant)
        assert raw["kind"] == "solid", variant
        assert raw["border"]["width"] == 2, variant
    assert brutalist["surfaces"]["primary"]["itemColor"].lower() == "#fff8e7"


def test_shell_inspired_profiles_have_complete_recipes(data: dict) -> None:
    profiles = by_id(data)
    expected = {
        "nothing": ("Nothing", "無", 24, True),
        "waybar": ("Waybar", "枠", 12, False),
        "dashboard": ("Tablero", "盤", 24, True),
        "breeze": ("Breeze", "風", 14, False),
    }

    for profile_id in SHELL_PROFILE_IDS:
        assert profile_id in data["ids"], profile_id
        profile = profiles[profile_id]
        name, kanji, roundness, screen_corners = expected[profile_id]
        assert profile["name"] == name
        assert profile["kanji"] == kanji
        assert profile["description"].strip()
        assert len(profile["description"]) >= 40
        assert profile["palette"] is None
        assert profile["colors"] is not None
        assert profile["roundness"] == roundness
        assert profile["corners"] == "round"
        assert profile["chamfer"] == 0
        assert profile["screenCorners"] is screen_corners
        assert profile["icons"] == "line"
        assert set(profile["rawSurfaces"]) == set(SURFACE_VARIANTS)
        assert set(profile["surfaces"]) == set(SURFACE_VARIANTS)
        assert profile["surfaces"] == profile["surfacesLight"]
        assert profile["resolvedPalette"] == profile["resolvedPaletteLight"]
        for palette_key, surface_key in (
            ("resolvedPalette", "surfaces"),
            ("resolvedPaletteLight", "surfacesLight"),
        ):
            resolved_palette = profile[palette_key]
            for variant in SURFACE_VARIANTS:
                surface = profile[surface_key][variant]
                assert HEX_COLOR.match(surface["itemColor"]), (
                    f"{profile_id}.{variant}: itemColor inválido"
                )
                samples = effective_samples(surface, resolved_palette)
                minimum = min(
                    contrast(surface["itemColor"], sample) for sample in samples
                )
                assert minimum >= 3.0, (
                    f"{profile_id}.{variant}: contraste {minimum:.2f}"
                )

    nothing = profiles["nothing"]
    assert nothing["colors"]["primary"].lower() == "#d71920"
    assert nothing["colors"]["background"].lower() == "#000000"
    assert nothing["fonts"]["kind"] == "mono"
    assert nothing["shadows"]["blur"] < 0.2
    assert raw_surface(nothing, "bg")["kind"] == "halftone"
    assert raw_surface(nothing, "bar")["kind"] == "halftone"
    assert raw_surface(nothing, "dock")["kind"] == "halftone"
    assert raw_surface(nothing, "card")["kind"] == "halftone"

    waybar = profiles["waybar"]
    assert waybar["bar"]["shape"] == "contained"
    assert waybar["bar"]["showShadow"] is False
    assert waybar["bar"]["transparent"] is True
    assert waybar["dock"]["variant"] == "pill"
    assert waybar["shadows"]["opacity"] == 0
    assert {s["kind"] for s in waybar["surfaces"].values()} == {"solid", "linear"}

    dashboard = profiles["dashboard"]
    assert dashboard["dock"] == {
        "variant": "floating", "margin": 10, "spacing": 8, "position": "bottom",
    }
    assert dashboard["shadows"]["offsetY"] == 5
    assert {s["kind"] for s in dashboard["surfaces"].values()} == {
        "linear", "radial", "solid",
    }
    assert any(
        surface["opacity"] < 1 for surface in dashboard["rawSurfaces"].values()
    )

    breeze = profiles["breeze"]
    assert breeze["roundness"] == 14
    assert breeze["colors"]["primary"].lower() == "#3daee9"
    assert breeze["colors"]["secondary"].lower() == "#27ae60"
    assert breeze["colors"]["tertiary"].lower() == "#f67400"
    assert breeze["dock"] == {
        "variant": "floating", "margin": 6, "spacing": 4, "position": "bottom",
    }
    assert {s["kind"] for s in breeze["surfaces"].values()} == {"solid", "linear"}


def test_comic_and_neon_glass_port_the_new_caparazon_appearances(
    data: dict,
) -> None:
    profiles = by_id(data)

    # Cómic: trama Ben-Day en todas las superficies, con zona limpia arriba
    # a la izquierda (end < 1) y puntos que crecen hacia abajo a la derecha
    # (ángulo 225°; start 0 con dotMin 0).
    comic = profiles["comic"]
    assert comic["name"] == "Cómic"
    assert comic["kanji"] == "画"
    assert comic["palette"] is None
    assert comic["colors"] is None
    assert comic["shadows"] == {
        "opacity": 0.9, "blur": 0, "offsetX": 2, "offsetY": 2,
        "color": "#000000",
    }
    for variant in SURFACE_VARIANTS:
        raw = raw_surface(comic, variant)
        assert raw["kind"] == "halftone", variant
        assert raw["angle"] == 225, variant
        halftone = raw["halftone"]
        assert halftone["start"] == 0, variant
        assert halftone["dotMin"] == 0, variant
        assert 0 < halftone["end"] < 1, variant
        assert halftone["dotMax"] > 0, variant
        assert raw["border"]["width"] >= 1, variant
        resolved = comic["surfaces"][variant]
        assert resolved["angle"] == 225, variant
        assert resolved["halftone"]["dotColor"].lower() != (
            resolved["halftone"]["backgroundColor"].lower()
        )
        assert resolved["halftone"]["end"] == pytest.approx(
            halftone["end"]
        )
    # La paleta dinámica adapta las superficies a claro y oscuro.
    assert (
        comic["surfaces"]["bar"]["halftone"]["backgroundColor"]
        != comic["surfacesLight"]["bar"]["halftone"]["backgroundColor"]
    )

    # Neón sobre cristal: vidrio translúcido con borde de acento primario y
    # acentos de la paleta activa en controles; nunca colores fijos.
    glass = profiles["neon-glass"]
    assert glass["name"] == "Neón sobre cristal"
    assert glass["kanji"] == "灯"
    assert glass["palette"] == "oled"
    assert glass["colors"] is None
    assert glass["bar"]["shape"] == "pill"
    assert glass["dock"]["variant"] == "floating"
    for variant in ("bg", "popup", "bar", "dock", "rail", "card", "chip",
                    "pane", "common", "focus", "internalbg"):
        raw = raw_surface(glass, variant)
        assert raw["kind"] in {"linear", "radial"}, variant
        assert raw["opacity"] < 1.0, variant
    for variant in ("popup", "bar", "dock", "focus"):
        raw = raw_surface(glass, variant)
        assert raw["border"] == {"color": "primary", "width": 2}, variant
    primary = raw_surface(glass, "primary")
    assert primary["stops"] == [
        ["primary", 0], ["secondary", 0.5], ["tertiary", 1]
    ]
    assert primary["border"]["color"] == "primary"
    assert glass["surfaces"]["bar"]["stops"][0]["color"].lower() != (
        glass["surfacesLight"]["bar"]["stops"][0]["color"].lower()
    )


def test_new_creative_profiles_have_distinct_languages(
    data: dict,
) -> None:
    profiles = by_id(data)
    expected = {
        "marea-ukiyo": ("Marea Ukiyo", "浮", True, "cut"),
        "musgo-umbrio": ("Musgo Umbrío", "苔", False, "round"),
        "yume-pastel": ("Yume Pastel", "夢", True, "round"),
        "tetsu-oni": ("Tetsu-Oni", "鉄", False, "cut"),
        "duelo-arcade": ("Duelo Arcade", "闘", True, "cut"),
        "hud-orbital": ("HUD Orbital", "星", False, "round"),
        "nacar-lunar": ("Nácar lunar", "貝", True, "round"),
        "cauce-de-luz": ("Cauce de luz", "渠", False, "cut"),
    }
    for profile_id, (name, kanji, fixed, corners) in expected.items():
        profile = profiles[profile_id]
        assert profile["name"] == name
        assert profile["kanji"] == kanji
        assert (profile["colors"] is not None) is fixed
        assert profile["corners"] == corners
        assert profile["description"].strip()
        assert set(profile["rawSurfaces"]) == set(SURFACE_VARIANTS)
        if fixed:
            # Paleta fija: las superficies no dependen de la paleta base.
            assert profile["surfaces"] == profile["surfacesLight"]
        else:
            # Dinámica: las paradas cambian entre paleta oscura y clara.
            assert profile["surfaces"]["common"] != profile["surfacesLight"]["common"]

    ukiyo = profiles["marea-ukiyo"]
    assert ukiyo["bar"]["pillStyle"] == "squished"
    assert ukiyo["bar"]["squished"] is True
    assert ukiyo["dock"]["variant"] == "pill"
    assert ukiyo["dock"]["position"] == "right"
    assert ukiyo["chamfer"] == 12

    musgo = profiles["musgo-umbrio"]
    assert musgo["roundness"] == 20
    assert musgo["screenCorners"] is True
    assert musgo["surfaces"]["bg"]["kind"] == "halftone"
    assert musgo["surfaces"]["bg"]["angle"] == 45

    yume = profiles["yume-pastel"]
    assert yume["roundness"] == 24
    assert yume["bar"]["position"] == "bottom"
    assert yume["dock"]["variant"] == "pill"
    assert yume["colors"]["primary"].lower() == "#a63a6b"

    tetsu = profiles["tetsu-oni"]
    assert tetsu["bar"]["shape"] == "bezel"
    assert tetsu["dock"]["variant"] == "integrated"
    assert tetsu["dock"]["position"] == "right"
    assert tetsu["surfaces"]["bg"]["angle"] == 135

    duelo = profiles["duelo-arcade"]
    assert duelo["bar"]["shape"] == "contained"
    assert duelo["surfaces"]["bar"]["kind"] == "halftone"
    assert duelo["surfaces"]["bar"]["angle"] == 45
    assert duelo["colors"]["primary"].lower() == "#fa2f52"

    orbital = profiles["hud-orbital"]
    assert orbital["fonts"]["kind"] == "mono"
    assert orbital["bar"]["shape"] == "bezel"
    assert orbital["surfaces"]["bar"]["kind"] == "halftone"
    assert orbital["surfaces"]["bar"]["angle"] == 90

    nacar = profiles["nacar-lunar"]
    assert nacar["bar"]["shape"] == "lip"
    assert nacar["dock"]["variant"] == "pill"
    assert nacar["colors"]["nacrePearl"].lower() == "#fbf6ff"

    cauce = profiles["cauce-de-luz"]
    assert cauce["bar"]["position"] == "right"
    assert cauce["dock"]["position"] == "left"
    assert cauce["surfaces"]["internalbg"]["angle"] == 135


def test_caparazon_new_appearance_profiles_are_adapted(data: dict) -> None:
    profiles = by_id(data)
    expected = {
        "pixel": ("Pixel 8 Bits", "素", 0),
        "pixel-mamba": ("Pixel Mamba", "蛇", 0),
        "acuarela": ("Tinta Acuarela", "彩", 20),
        "acuarela-mamba": ("Acuarela Mamba", "墨", 24),
        "crt": ("Terminal CRT", "管", 8),
    }
    for profile_id, (name, kanji, roundness) in expected.items():
        profile = profiles[profile_id]
        assert profile["name"] == name
        assert profile["kanji"] == kanji
        assert profile["description"].strip()
        assert profile["palette"] is None
        assert profile["colors"] is None
        assert profile["roundness"] == roundness
        assert profile["corners"] == "round"
        assert profile["icons"] == "line"
        assert set(profile["rawSurfaces"]) == set(SURFACE_VARIANTS)
        assert profile["surfaces"]["common"] != profile["surfacesLight"]["common"]

    pixel = profiles["pixel"]
    assert pixel["screenCorners"] is False
    assert pixel["bar"]["frame"] is True
    assert pixel["bar"]["frameThickness"] == 4
    assert pixel["dock"]["variant"] == "integrated"
    assert raw_surface(pixel, "bg")["kind"] == "halftone"
    assert raw_surface(pixel, "bg")["angle"] == 225
    assert raw_surface(pixel, "bar")["kind"] == "halftone"
    assert raw_surface(pixel, "bar")["halftone"]["end"] == pytest.approx(0.72)

    pixel_mamba = profiles["pixel-mamba"]
    assert pixel_mamba["shadows"]["color"].lower() == "#000000"
    assert pixel_mamba["shadows"]["blur"] == 0
    assert pixel_mamba["dock"]["variant"] == "floating"
    assert raw_surface(pixel_mamba, "popup")["kind"] == "halftone"
    assert raw_surface(pixel_mamba, "popup")["angle"] == 45
    assert raw_surface(pixel_mamba, "primary")["stops"] == [
        ["primary", 0], ["tertiary", 1]
    ]

    acuarela = profiles["acuarela"]
    assert acuarela["screenCorners"] is True
    assert acuarela["dock"]["variant"] == "floating"
    assert raw_surface(acuarela, "bg")["kind"] == "radial"
    assert raw_surface(acuarela, "primary")["border"]["color"] == "primary"

    acuarela_mamba = profiles["acuarela-mamba"]
    assert acuarela_mamba["bar"]["shape"] == "pill"
    assert acuarela_mamba["dock"]["variant"] == "pill"
    assert raw_surface(acuarela_mamba, "card")["angle"] == 35
    assert raw_surface(acuarela_mamba, "primary")["angle"] == 110
    assert raw_surface(acuarela_mamba, "primary")["border"]["color"] == "primary"

    crt = profiles["crt"]
    assert crt["screenCorners"] is False
    assert crt["bar"]["showShadow"] is False
    assert crt["dock"]["variant"] == "integrated"
    assert crt["fonts"]["kind"] == "mono"
    assert raw_surface(crt, "bar")["stops"] == [["surfaceContainerLowest", 0]]
    assert raw_surface(crt, "primary")["itemColor"] == "fgPrimary"


def test_recore_profiles_are_fixed_palettes_with_pixel_geometry(data: dict) -> None:
    profiles = by_id(data)

    expected_dark = {
        "rail": "#080907", "sidebar": "#0e100c", "panel": "#0e100c",
        "chat": "#080907", "stage": "#080907", "raised": "#131511",
        "field": "#050605", "sunken": "#050605", "hover": "#1a120e",
        "active": "#28160f", "row_hover": "#170f0c", "line": "#2c241d",
        "edge": "#050605", "outline": "#2c241d", "outline_field": "#2c241d",
        "text": "#e4cdb1", "secondary": "#a58979", "muted": "#8c7b6c",
        "faint": "#6f5d4f", "accent": "#e94221", "accent_hover": "#ed6545",
        "on_accent": "#050605", "accent_soft": "#e9422129",
        "danger": "#ff4626", "danger_hover": "#ff6247",
        "on_danger": "#050605", "live": "#79b59a", "loud": "#dda052",
        "link": "#f28c6d", "button_default": "#131511",
        "button_default_hover": "#191c16", "overlay": "#ffffff",
        "shimmer": "#ffffff10", "reply_spine": "#2c241d",
        "outline_chat": "#2c241d", "tooltip": "#191c16",
        "avatar": "#8c7b6c", "tint": "#fff3d6", "void": "#050605",
        "ink": "#080907", "coal": "#0b0d0a", "high": "#191c16",
        "higher": "#1f221b", "paper": "#d4b496", "cream": "#f0dec6",
        "bone": "#e4cdb1", "smoke": "#a58979", "ash": "#8c7b6c",
        "teal": "#4f9a8e", "tealDeep": "#14322a", "nightTeal": "#051f1c",
        "green": "#79b59a",
        "amber": "#dda052", "red": "#ff4626", "purple": "#a57ab8",
        "offline": "#6f655a", "signal": "#e94221", "signalHot": "#ed6545",
        "signalSoft": "#f28c6d", "signalDim": "#b13219",
        "signalDeep": "#752111", "oxide": "#b22e17", "primary": "#e94221",
        "background": "#050605", "fgSurface": "#e4cdb1",
        "fgPrimary": "#050605", "surfaceContainer": "#0e100c",
        "surfaceContainerLowest": "#050605",
        "surfaceContainerHigh": "#131511",
        "surfaceContainerHighest": "#191c16",
    }
    expected_light = {
        "rail": "#f3e9d7", "sidebar": "#e4d6bd", "panel": "#e4d6bd",
        "chat": "#f3e9d7", "stage": "#f3e9d7", "raised": "#dccdb2",
        "field": "#efe4d0", "sunken": "#efe4d0", "hover": "#f0d7c2",
        "active": "#edc7b0", "row_hover": "#f2ddca", "line": "#b7a383",
        "edge": "#a89474", "outline": "#b7a383", "outline_field": "#b7a383",
        "text": "#2a1d14", "secondary": "#57422f", "muted": "#6b5644",
        "faint": "#8a7560", "accent": "#e94221", "accent_hover": "#c3371b",
        "on_accent": "#000000", "accent_soft": "#e9422129",
        "danger": "#c22a10", "danger_hover": "#a9230e",
        "on_danger": "#efe4d0", "live": "#2f7d5b", "loud": "#9a5f10",
        "link": "#992c15", "button_default": "#dccdb2",
        "button_default_hover": "#d3c2a5", "overlay": "#000000",
        "shimmer": "#ffffff80", "reply_spine": "#b7a383",
        "outline_chat": "#b7a383", "tooltip": "#f3e9d7",
        "avatar": "#8a7560", "tint": "#2a0d04", "void": "#efe4d0",
        "ink": "#f3e9d7", "coal": "#eadec8", "paper": "#3d2c1f",
        "cream": "#170f0a", "bone": "#2a1d14", "smoke": "#57422f",
        "ash": "#6b5644", "teal": "#1f6b5f", "green": "#2f7d5b",
        "amber": "#9a5f10", "red": "#c22a10", "purple": "#6f3f85",
        "offline": "#8a7d6e", "primary": "#e94221",
        "background": "#efe4d0", "fgSurface": "#2a1d14",
        "fgPrimary": "#000000", "surfaceContainer": "#e4d6bd",
        "surfaceContainerLowest": "#efe4d0",
        "surfaceContainerHigh": "#dccdb2",
        "surfaceContainerHighest": "#d3c2a5",
    }
    expected = {
        "recore": ("ReCore", "核", "#050605", expected_dark),
        "recore-paper": ("ReCore Paper", "紙", "#efe4d0", expected_light),
    }

    for profile_id, (name, kanji, background, tokens) in expected.items():
        assert profile_id in data["ids"]
        profile = profiles[profile_id]
        assert profile["name"] == name
        assert profile["kanji"] == kanji
        assert profile["description"].strip()
        assert len(profile["description"]) >= 30
        assert profile["palette"] is None
        assert profile["colors"] is not None
        assert profile["roundness"] == 0
        assert profile["corners"] == "round"
        assert profile["chamfer"] == 0
        assert profile["screenCorners"] is False
        assert profile["shadows"]["opacity"] == pytest.approx(0.55)
        assert profile["shadows"]["blur"] == 0
        assert profile["shadows"]["offsetX"] == 2
        assert profile["shadows"]["offsetY"] == 2
        assert profile["fonts"] == {
            "kind": "mono",
            "family": "Pixel Operator",
            "serif": "Pixel Operator",
            "jp": "Noto Sans CJK JP",
            "mono": "Pixel Operator Mono",
            "size": 14,
        }
        assert profile["bar"]["shape"] == "bezel"
        assert profile["bar"]["pillStyle"] == "default"
        assert profile["bar"]["showBorder"] is True
        assert profile["bar"]["showShadow"] is False
        assert profile["bar"]["contain"] is True
        assert profile["bar"]["position"] == "top"
        assert profile["bar"]["transparent"] is False
        assert profile["dock"] == {
            "variant": "bezel", "margin": 4, "spacing": 4,
            "position": "bottom",
        }
        assert set(profile["rawSurfaces"]) == set(SURFACE_VARIANTS)
        assert set(profile["surfaces"]) == set(SURFACE_VARIANTS)
        assert set(profile["surfacesLight"]) == set(SURFACE_VARIANTS)

        colors = {role: value.lower() for role, value in profile["colors"].items()}
        for role, value in tokens.items():
            assert colors.get(role) == value, f"{profile_id}.{role}"
        assert colors["background"] == background
        assert colors["primary"] == "#e94221"
        assert colors["fgPrimary"] == tokens["on_accent"]

        # Paleta fija: no depende de la paleta clara u oscura del sistema.
        assert profile["surfaces"] == profile["surfacesLight"]
        assert profile["resolvedPalette"] == profile["resolvedPaletteLight"]
        for role in ("surface", "surfaceContainer", "fgSurface", "primary",
                     "tertiary", "error", "rail", "paper", "teal"):
            assert (
                profile["resolvedPalette"][role].lower() == colors[role]
            ), f"{profile_id}.resolved.{role}"

        # Fieles a ReCord: superficies planas, líneas de 1 px y sin dither ni
        # degradados teal inventados. Sólo el fondo conserva un radial suave.
        kinds = {surface["kind"] for surface in profile["surfaces"].values()}
        assert kinds == {"radial", "solid"}, profile_id
        assert raw_surface(profile, "bg")["kind"] == "radial"
        assert raw_surface(profile, "bg")["border"]["width"] == 0
        expected_roles = {
            "recore": {
                "popup": ("tooltip", "#191c16"),
                "bar": ("panel", "#0e100c"),
                "dock": ("panel", "#0e100c"),
                "rail": ("rail", "#080907"),
                "card": ("panel", "#0e100c"),
                "chip": ("raised", "#131511"),
                "pane": ("panel", "#0e100c"),
                "common": ("sidebar", "#0e100c"),
                "focus": ("active", "#28160f"),
                "primary": ("accent", "#e94221"),
                "internalbg": ("field", "#050605"),
            },
            "recore-paper": {
                "popup": ("tooltip", "#f3e9d7"),
                "bar": ("panel", "#e4d6bd"),
                "dock": ("panel", "#e4d6bd"),
                "rail": ("rail", "#f3e9d7"),
                "card": ("panel", "#e4d6bd"),
                "chip": ("raised", "#dccdb2"),
                "pane": ("panel", "#e4d6bd"),
                "common": ("sidebar", "#e4d6bd"),
                "focus": ("active", "#edc7b0"),
                "primary": ("accent", "#e94221"),
                "internalbg": ("field", "#efe4d0"),
            },
        }
        for variant in ("popup", "bar", "dock", "rail", "card", "chip",
                        "pane", "common", "focus", "primary",
                        "primaryFocus", "internalbg"):
            raw = raw_surface(profile, variant)
            assert raw["kind"] == "solid", f"{profile_id}.{variant}"
            assert raw["border"]["width"] == 1, f"{profile_id}.{variant}"
        for variant, (role, expected_color) in expected_roles[profile_id].items():
            raw = raw_surface(profile, variant)
            assert raw["stops"][0][0] == role, f"{profile_id}.{variant}"
            surface = profile["surfaces"][variant]
            assert surface["stops"][0]["color"].lower() == expected_color, (
                f"{profile_id}.{variant}"
            )
        # El popup/tooltip usa el borde lineHot (señal al 34 % sobre panel).
        popup_raw = raw_surface(profile, "popup")
        assert popup_raw["border"]["color"] == "lineHot"
        popup = profile["surfaces"]["popup"]
        assert popup["border"]["color"].lower() == colors["lineHot"]
        assert raw_surface(profile, "focus")["border"]["color"] == "accent"
        assert raw_surface(profile, "primary")["itemColor"] == "on_accent"
        assert raw_surface(profile, "rail")["stops"][0][0] == "rail"
        assert raw_surface(profile, "pane")["stops"][0][0] == "panel"
        # Nada de lavados verdes/teal ni tramas halftone en las recetas.
        for variant in SURFACE_VARIANTS:
            raw = raw_surface(profile, variant)
            assert raw["kind"] != "halftone", f"{profile_id}.{variant}"
            refs = [entry[0] for entry in raw["stops"]]
            refs.append(raw["border"]["color"])
            assert not ({"recoreTealWash", "tealDeep", "nightTeal"} & set(refs)), (
                f"{profile_id}.{variant}: {refs}"
            )
        # Medios del héroe y CRT: tinte de panel fuerte, CRT apagado de fábrica.
        media = profile["media"]
        assert 0.14 <= media["imageOpacity"] <= 0.20
        assert 0.82 <= media["tintOpacity"] <= 0.90
        assert media["tintColor"] == "panel"
        assert profile["icons"] == "pixel"
        crt = profile["crt"]
        assert crt["enabled"] is False
        assert crt["beam"] is False
        assert crt["flicker"] is False
        if profile_id == "recore":
            assert crt["scanlines"] == pytest.approx(0.25)
            assert crt["grain"] == pytest.approx(0.18)
            assert crt["vignette"] == pytest.approx(0.55)
            assert crt["frame"] == pytest.approx(0.6)
        else:
            assert crt["scanlines"] == pytest.approx(0.1)
            assert crt["vignette"] == pytest.approx(0.3)
            assert crt["frame"] == pytest.approx(0.6)

    # La selección primaria es un bloque naranja con tinta legible.
    for profile_id in RECORE_PROFILE_IDS:
        primary = profiles[profile_id]["surfaces"]["primary"]
        assert primary["stops"][0]["color"].lower() == "#e94221"
        assert primary["itemColor"].lower() == (
            "#050605" if profile_id == "recore" else "#000000"
        )
        assert contrast(primary["itemColor"], "#e94221") >= 4.5


def test_recore_profiles_have_high_contrast_item_colors(data: dict) -> None:
    profiles = by_id(data)
    for profile_id in RECORE_PROFILE_IDS:
        profile = profiles[profile_id]
        for palette_key, surface_key in (
            ("resolvedPalette", "surfaces"),
            ("resolvedPaletteLight", "surfacesLight"),
        ):
            resolved_palette = profile[palette_key]
            for variant in SURFACE_VARIANTS:
                surface = profile[surface_key][variant]
                assert HEX_COLOR.match(surface["itemColor"])
                samples = effective_samples(surface, resolved_palette)
                assert samples
                minimum = min(
                    contrast(surface["itemColor"], sample)
                    for sample in samples
                )
                assert minimum >= 4.5, (
                    f"{profile_id}.{variant}: itemColor "
                    f"{surface['itemColor']} sobre {samples} = {minimum:.2f}"
                )


def _run_node_script(script: str) -> dict:
    node = _node_available()
    script = script.replace(
        "__MODULE__", json.dumps(str(STYLE_PROFILES))
    ).replace("__LOADER__", json.dumps(str(STYLE_LOADER)))
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True, text=True, timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_crt_defaults_and_normalization() -> None:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const normalized = S.normalizeCrt({
    enabled: "true",
    scanlines: 2,
    grain: -1,
    vignette: 5,
    frame: 0,
    beam: 1,
    beamOpacity: -2,
    beamDuration: 0,
    flicker: "false",
    scanlineStep: 99,
    cornerArm: -9,
    glow: 4,
    desconocido: 123
});
const fallback = S.normalizeCrt("no-es-objeto", {
    enabled: true, scanlines: 0.4, grain: 0.3, vignette: 0.2,
    frame: 0.1, beam: true, beamOpacity: 0.2, beamDuration: 12,
    flicker: true, scanlineStep: 4, cornerArm: 8, glow: 0.07
});
const fractional = S.normalizeCrt({
    scanlineStep: 3.6,
    cornerArm: 12.4,
    beamDuration: 9.5,
    scanlines: 0.123456,
    enabled: false
});
const all = S.profiles().map((p) => ({
    id: p.id, crt: p.crt, media: p.media, icons: p.icons
}));
process.stdout.write(JSON.stringify({
    normalized, fallback, fractional,
    keys: S.CRT_KEYS,
    defaultCrt: S.DEFAULT_CRT,
    recoreCrt: S.crtOf("recore"),
    paperCrt: S.crtOf("recore-paper"),
    kabutoCrt: S.crtOf("kabuto"),
    recoreMedia: S.mediaOf("recore"),
    paperMedia: S.mediaOf("recore-paper"),
    kabutoMedia: S.mediaOf("kabuto"),
    icons: Object.fromEntries(S.ids().map((id) => [id, S.iconsOf(id)])),
    all
}));
"""
    data = _run_node_script(script)
    assert data["keys"] == [
        "enabled", "scanlines", "grain", "vignette", "frame", "beam",
        "beamOpacity", "beamDuration", "flicker", "scanlineStep",
        "cornerArm", "glow",
    ]
    normalized = data["normalized"]
    assert normalized["enabled"] is True
    assert normalized["scanlines"] == 1
    assert normalized["grain"] == 0
    assert normalized["vignette"] == 1
    assert normalized["frame"] == 0
    assert normalized["beam"] is True
    assert normalized["beamOpacity"] == 0
    assert normalized["beamDuration"] == 1
    assert normalized["flicker"] is False
    assert normalized["scanlineStep"] == 16
    assert normalized["cornerArm"] == 0
    assert normalized["glow"] == 1
    assert "desconocido" not in normalized
    fallback = data["fallback"]
    assert fallback["enabled"] is True
    assert fallback["scanlines"] == pytest.approx(0.4)
    assert fallback["scanlineStep"] == 4
    assert fallback["cornerArm"] == 8
    fractional = data["fractional"]
    assert fractional["scanlineStep"] == 4
    assert fractional["cornerArm"] == 12
    assert fractional["beamDuration"] == 9.5
    assert fractional["scanlines"] == pytest.approx(0.123456)
    assert fractional["enabled"] is False

    # Todos los perfiles de fábrica: CRT apagado, iconos y medios correctos.
    assert all(p["crt"]["enabled"] is False for p in data["all"])
    assert data["recoreCrt"]["enabled"] is False
    assert data["paperCrt"]["enabled"] is False
    assert data["kabutoCrt"]["enabled"] is False
    assert data["recoreCrt"] == {
        **data["defaultCrt"],
        "scanlines": 0.25, "grain": 0.18, "vignette": 0.55, "frame": 0.6,
    }
    assert data["paperCrt"] == {
        **data["defaultCrt"],
        "scanlines": 0.1, "grain": 0.18, "vignette": 0.3, "frame": 0.6,
    }
    assert data["kabutoCrt"] == data["defaultCrt"]
    # Medios: defaults globales y ReCore con tinte de panel.
    assert data["kabutoMedia"] == {
        "imageOpacity": 0.95, "tintOpacity": 0.34, "tintColor": None,
    }
    assert 0.14 <= data["recoreMedia"]["imageOpacity"] <= 0.20
    assert 0.82 <= data["recoreMedia"]["tintOpacity"] <= 0.90
    assert data["recoreMedia"]["tintColor"] == "panel"
    assert 0.14 <= data["paperMedia"]["imageOpacity"] <= 0.20
    assert 0.82 <= data["paperMedia"]["tintOpacity"] <= 0.90
    assert data["paperMedia"]["tintColor"] == "panel"
    for profile_id, icon in data["icons"].items():
        assert icon == (
            "pixel" if profile_id in RECORE_PROFILE_IDS else "line"
        ), profile_id
    for profile in data["all"]:
        expected_media = (
            data["recoreMedia"] if profile["id"] == "recore"
            else data["paperMedia"] if profile["id"] == "recore-paper"
            else data["kabutoMedia"]
        )
        assert profile["media"] == expected_media, profile["id"]


def test_recore_accents_and_with_accent_formulas() -> None:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const original = JSON.stringify(S.profile("recore"));
const originalPaper = JSON.stringify(S.profile("recore-paper"));
const recoreRed = S.withAccent("recore", "#e94221");
const paperRed = S.withAccent("recore-paper", "#e94221");
const amber = S.withAccent("recore", "#dda052");
const paperIce = S.withAccent("recore-paper", "#7fb7d9");
const phosphor = S.withAccent("recore", "#79b59a");
const invalid = S.withAccent("recore", "no-es-color");
const generic = S.withAccent("kabuto", "#3584e4");
const genericInvalid = S.withAccent("kabuto", "no-es-color");
const surfaces = S.resolveSurfaces(phosphor, {});
process.stdout.write(JSON.stringify({
    accents: S.RECORE_ACCENTS,
    recoreRed, paperRed, amber, paperIce, phosphor,
    invalid, generic, genericInvalid, surfacesPrimary: surfaces.primary,
    unchanged: JSON.stringify(S.profile("recore")) === original,
    unchangedPaper: JSON.stringify(S.profile("recore-paper")) === originalPaper
}));
"""
    data = _run_node_script(script)
    accents = {entry["id"]: entry for entry in data["accents"]}
    assert accents["signal"]["color"].lower() == "#e94221"
    assert accents["amber"]["color"].lower() == "#dda052"
    assert accents["phosphor"]["color"].lower() == "#79b59a"
    assert accents["ice"]["color"].lower() == "#7fb7d9"
    assert accents["paper"]["color"].lower() == "#d4b496"
    for entry in data["accents"]:
        assert entry["name"].strip()
        assert HEX_COLOR.match(entry["color"])

    recore = data["recoreRed"]["colors"]
    assert recore["primary"] == "#e94221"
    assert recore["accent"] == "#e94221"
    assert recore["signal"] == "#e94221"
    assert recore["signalHot"] == "#ed6545"
    assert recore["signalSoft"] == "#f28c6d"
    assert recore["signalDim"] == "#b13219"
    assert recore["signalDeep"] == "#752111"
    assert recore["oxide"] == "#b22e17"
    assert recore["accent_hover"] == recore["signalHot"]
    assert recore["accent_soft"] == "#e9422129"
    assert recore["link"] == recore["signalSoft"]
    assert recore["surfaceTint"] == "#e94221"
    assert recore["overPrimary"] == "#050605"
    assert recore["fgPrimary"] == "#050605"
    assert recore["on_accent"] == "#050605"
    assert recore["primaryFixed"] == recore["signalSoft"]
    assert recore["primaryFixedDim"] == recore["signalDim"]

    paper = data["paperRed"]["colors"]
    assert paper["signalHot"] == "#c3371b"
    assert paper["signalSoft"] == "#992c15"
    assert paper["accent_hover"] == "#c3371b"
    assert paper["link"] == "#992c15"
    assert paper["fgPrimary"] == "#000000"
    assert paper["on_accent"] == "#000000"
    assert paper["overPrimary"] == "#000000"
    assert paper["accent_soft"] == "#e9422129"

    # Cualquier acento ReCore deriva las fórmulas color-mix de ReCord con
    # colores normalizados y tinta legible.
    for key in ("amber", "paperIce", "phosphor"):
        profile = data[key]
        colors = profile["colors"]
        accent = colors["primary"]
        assert HEX_COLOR.match(accent)
        tint = "#2a0d04" if key == "paperIce" else "#fff3d6"
        assert colors["signal"] == accent
        assert colors["accent"] == accent
        assert colors["signalHot"] == js_mix_hex(accent, tint, 0.20)
        assert colors["signalSoft"] == js_mix_hex(accent, tint, 0.42)
        assert colors["signalDim"] == js_mix_hex(accent, "#000000", 0.24)
        assert colors["signalDeep"] == js_mix_hex(accent, "#000000", 0.50)
        assert colors["oxide"] == js_mix_hex(accent, "#330000", 0.30)
        assert colors["accent_hover"] == colors["signalHot"]
        assert colors["link"] == colors["signalSoft"]
        assert colors["accent_soft"] == accent + "29"
        assert colors["surfaceTint"] == accent
        assert colors["primaryFixed"] == colors["signalSoft"]
        assert colors["primaryFixedDim"] == colors["signalDim"]
        for role in (
            "primary", "accent", "signal", "signalHot", "signalSoft",
            "signalDim", "signalDeep", "oxide", "accent_hover", "link",
            "surfaceTint", "fgPrimary", "on_accent", "onPrimary",
            "overPrimary", "primaryFixed", "primaryFixedDim",
            "primaryContainer",
        ):
            assert HEX_COLOR.match(colors[role]), f"{key}.{role}={colors[role]}"
        assert HEX_COLOR_ALPHA.match(colors["accent_soft"])
        for ink_role in ("fgPrimary", "on_accent", "overPrimary"):
            assert contrast(colors[ink_role], accent) >= 4.5, (
                f"{key}.{ink_role} sobre {accent}"
            )
    assert data["amber"]["colors"]["primary"] == "#dda052"
    assert data["paperIce"]["colors"]["primary"] == "#7fb7d9"
    assert data["phosphor"]["colors"]["primary"] == "#79b59a"
    assert data["surfacesPrimary"]["stops"][0]["color"].lower() == "#79b59a"

    # Acento inválido devuelve copia intacta; el perfil genérico recibe
    # overrides de acento sin mutar el catálogo.
    assert data["invalid"]["colors"]["primary"] == "#e94221"
    assert data["invalid"]["colors"]["signalHot"] == "#ed6545"
    generic = data["generic"]
    assert generic["colors"]["primary"] == "#3584e4"
    assert generic["colors"]["surfaceTint"] == "#3584e4"
    assert HEX_COLOR.match(generic["colors"]["fgPrimary"])
    assert contrast(generic["colors"]["fgPrimary"], "#3584e4") >= 4.5
    assert data["genericInvalid"]["colors"] is None
    assert data["unchanged"] is True
    assert data["unchangedPaper"] is True


def test_custom_rice_registry_sanitize_and_creation() -> None:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const initial = {
    count: S.profiles().length,
    idsLen: S.ids().length,
    isValidCustom: S.isValidId("rice-x"),
    isCustom: S.isCustomId("rice-x")
};
const bad = [
    S.sanitizeCustomProfile(null),
    S.sanitizeCustomProfile([]),
    S.sanitizeCustomProfile({ id: "kabuto", baseProfile: "recore" }),
    S.sanitizeCustomProfile({ id: "rice-", baseProfile: "recore" }),
    S.sanitizeCustomProfile({ id: "tema-normal", baseProfile: "recore" })
];
const polluted = JSON.parse(
    '{"id":"RICE-Polluted","baseProfile":"recore",' +
    '"name":"  Mi \\"Rice\\" <x>  ","kanji":"試","description":"  desc  ",' +
    '"__proto__":{"polluted":true},' +
    '"colors":{"__proto__":{"x":1},"primary":"#abc","accent_soft":"#11223344",' +
    '"secondary":"nope","constructor":"#000"},' +
    '"roundness":999,"corners":"cut","chamfer":999,"screenCorners":true,' +
    '"shadows":{"opacity":9,"blur":-1,"offsetX":999,"offsetY":"x","color":"#zzz"},' +
    '"fonts":{"kind":"raro","family":"","serif":"Serif X","jp":"JP","mono":"Mono X","size":999},' +
    '"bar":{"shape":"nope","pillStyle":"squished","frame":1,"frameThickness":99,"position":"nope"},' +
    '"dock":{"variant":"nope","margin":-1,"spacing":999,' +
    '"position":"top"},' +
    '"media":{"imageOpacity":9,"tintOpacity":-2,"tintColor":"#abc"},' +
    '"icons":"pixel",' +
    '"crt":{"enabled":true,"scanlines":9,"scanlineStep":0,"cornerArm":999,"beamDuration":999},' +
    '"surfaces":{"card":{"kind":"solid","opacity":9,' +
    '"stops":[["accent",-1],["#abc",5],["__proto__",0]],' +
    '"border":{"color":"#def","width":99},"itemColor":"#abcdef"},' +
    '"bg":{"kind":"nope"}}' +
    '}'
);
const sanitized = S.sanitizeCustomProfile(polluted, "recore");
const pollutedFlag = Object.prototype.polluted;
S.setCustomProfiles([
    { id: "rice-uno", baseProfile: "recore", name: "Uno",
      description: "Rice de prueba basado en ReCore." },
    { id: "rice-uno", baseProfile: "kabuto", name: "Duplicado" },
    { id: "kabuto", baseProfile: "recore", name: "Inválido" },
    sanitized
]);
const loadedBefore = S.customProfiles();
const clone = S.profile("rice-uno");
clone.name = "Mutado";
clone.surfaces.card.stops[0][0] = "lineHot";
const loadedAfter = S.customProfiles();
const resolved = S.resolveSurfaces("rice-uno", {});
const accented = S.withAccent("rice-uno", "#dda052");
const shaped = S.applyShape("rice-uno", { bar: "pill", corners: "cut" });
const created = S.createRice("recore-paper", "rice-mipapel", "Mi Papel",
    "紙", "Descripción de prueba para un rice basado en ReCore Paper.");
const auto = S.createRice("kabuto", "", "Auto", "", "");
const customFields = S.createRiceProfile("recore", "rice-custom", {
    name: "Custom",
    roundness: 12,
    corners: "round",
    screenCorners: true,
    colors: { primary: "#123456" },
    surfaces: {
        card: {
            kind: "solid",
            stops: [["primary", 0], ["#abc", 1]],
            border: { color: "#def", width: 2 },
            itemColor: "#fff"
        }
    }
});
const registry = {
    ids: S.ids(),
    profilesLen: S.profiles().length,
    customLen: S.customProfiles().length,
    isValid: S.isValidId("RICE-UNO"),
    normalize: S.normalizeId("  RICE-UNO "),
    find: S.findProfile("rice-uno"),
    profileUno: S.profile("rice-uno"),
    isBuiltinKabuto: S.isBuiltinId("kabuto"),
    isBuiltinLegacy: S.isBuiltinId("ryoku-lithic"),
    isBuiltinCustom: S.isBuiltinId("rice-uno"),
    isCustom: S.isCustomId("rice-uno"),
    isCustomBuiltin: S.isCustomId("kabuto"),
    paletteStyle: S.paletteStyle("rice-uno"),
    customAfter: S.customProfiles()
};
S.setCustomProfiles([]);
const cleared = {
    idsLen: S.ids().length,
    profilesLen: S.profiles().length,
    customLen: S.customProfiles().length,
    isValid: S.isValidId("rice-uno"),
    isCustom: S.isCustomId("rice-uno"),
    legacyValid: S.isValidId("ryoku-lithic")
};
process.stdout.write(JSON.stringify({
    initial, bad, sanitized, pollutedFlag,
    loadedBefore, loadedAfter, resolved, accentedPrimary: accented.colors.primary,
    shaped, created, auto, customFields, registry, cleared
}));
"""
    data = _run_node_script(script)
    assert data["initial"] == {
        "count": 44, "idsLen": 44,
        "isValidCustom": False, "isCustom": False,
    }
    assert data["bad"] == [None, None, None, None, None]
    assert data.get("pollutedFlag") is None

    sanitized = data["sanitized"]
    assert sanitized["id"] == "rice-polluted"
    assert sanitized["builtin"] is False
    assert sanitized["baseProfile"] == "recore"
    assert sanitized["name"] == 'Mi "Rice" <x>'
    assert sanitized["kanji"] == "試"
    assert sanitized["description"] == "desc"
    assert sanitized["palette"] is None
    assert sanitized["roundness"] == 0  # cut fuerza roundness 0
    assert sanitized["corners"] == "cut"
    assert sanitized["chamfer"] == 64
    assert sanitized["screenCorners"] is False
    assert sanitized["icons"] == "pixel"
    assert sanitized["colors"]["primary"] == "#aabbcc"
    assert sanitized["colors"]["accent_soft"] == "#11223344"
    assert "constructor" not in sanitized["colors"]
    assert "__proto__" not in sanitized["colors"]
    assert sanitized["shadows"]["opacity"] == 1
    assert sanitized["shadows"]["blur"] == 0
    assert sanitized["shadows"]["offsetX"] == 64
    assert sanitized["shadows"]["color"] == "#050605"
    assert sanitized["fonts"]["kind"] == "mono"
    assert sanitized["fonts"]["family"] == "Pixel Operator"
    assert sanitized["fonts"]["serif"] == "Serif X"
    assert sanitized["fonts"]["size"] == 32
    assert sanitized["bar"]["shape"] == "bezel"
    assert sanitized["bar"]["pillStyle"] == "squished"
    assert sanitized["bar"]["squished"] is True
    assert sanitized["bar"]["frame"] is True
    assert sanitized["bar"]["frameThickness"] == 24
    assert sanitized["dock"]["variant"] == "bezel"
    assert sanitized["dock"]["margin"] == 0
    assert sanitized["dock"]["spacing"] == 64
    assert sanitized["dock"]["position"] == "top"
    assert sanitized["media"]["imageOpacity"] == 1
    assert sanitized["media"]["tintOpacity"] == 0
    assert sanitized["media"]["tintColor"] == "#aabbcc"
    assert sanitized["crt"] == {
        **{"enabled": True, "scanlines": 1, "grain": 0.18,
           "vignette": 0.55, "frame": 0.6, "beam": False,
           "beamOpacity": 0.5, "beamDuration": 120, "flicker": False,
           "scanlineStep": 1, "cornerArm": 64, "glow": 0.05},
    }
    assert set(sanitized["surfaces"]) == set(SURFACE_VARIANTS)
    card = sanitized["surfaces"]["card"]
    assert card["kind"] == "solid"
    assert card["opacity"] == 1
    assert card["stops"] == [["accent", 0], ["#aabbcc", 1]]
    assert card["border"] == {"color": "#ddeeff", "width": 16}
    assert card["itemColor"] == "#abcdef"
    # Una variante no indicada conserva la receta plana del base recore.
    bg = sanitized["surfaces"]["bg"]
    assert bg["kind"] == "radial"
    assert bg["stops"][0][0] == "panel"
    assert bg["border"]["width"] == 0

    # Registro: sólo ids custom únicos y válidos; clones inmutables.
    registry = data["registry"]
    assert registry["ids"][:44] == EXPECTED_IDS
    assert registry["ids"][44:] == ["rice-uno", "rice-polluted"]
    assert registry["profilesLen"] == 46
    assert registry["customLen"] == 2
    assert registry["isValid"] is True
    assert registry["normalize"] == "rice-uno"
    assert registry["find"]["id"] == "rice-uno"
    assert registry["profileUno"]["name"] == "Uno"
    assert registry["isBuiltinKabuto"] is True
    assert registry["isBuiltinLegacy"] is True
    assert registry["isBuiltinCustom"] is False
    assert registry["isCustom"] is True
    assert registry["isCustomBuiltin"] is False
    assert registry["paletteStyle"] is None
    assert data["loadedBefore"][0]["name"] == "Uno"
    assert data["loadedBefore"][0]["surfaces"]["card"]["stops"][0][0] == "panel"
    assert data["loadedAfter"][0]["name"] == "Uno"
    assert data["loadedAfter"][0]["surfaces"]["card"]["stops"][0][0] == "panel"
    assert data["resolved"]["primary"]["stops"][0]["color"].lower() == "#e94221"
    assert data["resolved"]["card"]["stops"][0]["color"].lower() == "#0e100c"
    assert data["accentedPrimary"] == "#dda052"
    assert data["shaped"]["id"] == "rice-uno"
    assert data["shaped"]["bar"]["shape"] == "pill"
    assert data["shaped"]["corners"] == "cut"

    created = data["created"]
    assert created["id"] == "rice-mipapel"
    assert created["name"] == "Mi Papel"
    assert created["kanji"] == "紙"
    assert created["builtin"] is False
    assert created["baseProfile"] == "recore-paper"
    assert created["icons"] == "pixel"
    assert created["media"]["tintOpacity"] == pytest.approx(0.88)
    assert created["crt"]["enabled"] is False
    assert created["crt"]["scanlines"] == pytest.approx(0.1)
    assert created["colors"]["rail"] == "#f3e9d7"
    assert data["auto"]["id"] == "rice-kabuto"
    assert data["auto"]["baseProfile"] == "kabuto"
    assert data["auto"]["name"] == "Auto"
    assert data["auto"]["icons"] == "line"

    custom_fields = data["customFields"]
    assert custom_fields["id"] == "rice-custom"
    assert custom_fields["roundness"] == 12
    assert custom_fields["corners"] == "round"
    assert custom_fields["chamfer"] == 0
    assert custom_fields["screenCorners"] is True
    assert custom_fields["colors"]["primary"] == "#123456"
    assert custom_fields["colors"]["panel"] == "#0e100c"
    card = custom_fields["surfaces"]["card"]
    assert card["kind"] == "solid"
    assert card["stops"] == [["primary", 0], ["#aabbcc", 1]]
    assert card["border"] == {"color": "#ddeeff", "width": 2}
    assert custom_fields["surfaces"]["rail"]["stops"][0][0] == "rail"

    cleared = data["cleared"]
    assert cleared == {
        "idsLen": 44, "profilesLen": 44, "customLen": 0,
        "isValid": False, "isCustom": False, "legacyValid": True,
    }


def _extract_theme_style_function(source: str, name: str) -> str:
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


def test_theme_style_rice_runtime_harness() -> None:
    source = THEME_STYLE.read_text(encoding="utf-8")
    names = (
        "setProfile", "copyPlain", "mergePartial", "isCustomProfile",
        "hasProfileOverride", "valuesEqual", "customProfileById",
        "applyCustomList", "applyBuiltinOverrideMap", "reconcileProfile",
        "ricesPayload", "canonicalRicesValue", "canonicalRicesText",
        "scheduleRicesSave", "flushRices",
        "markRicesMissing", "applyRicesText", "createRice",
        "saveProfileOverride", "resetProfileOverride", "saveRice",
        "deleteRice", "resetRice", "setCrtOption", "resetCrt",
    )
    functions = "\n".join(_extract_theme_style_function(source, name) for name in names)
    script = r"""
"use strict";
const StyleProfiles = require(__LOADER__)(__MODULE__);
const root = {
    loaded: true, syncing: false, profile: "kabuto", style: "material",
    autoStyle: false, paletteSource: "accent", customProfiles: [],
    builtinOverrides: {}, profileRevision: 0, ricesLoaded: false,
    ricesCorrupt: false, ricesDirty: false, ricesWriting: false,
    ricesExtra: {}, lastRicesPayload: "", inflightRicesPayload: "",
    configDir: "/tmp/kabuto", ricesPath: "/tmp/kabuto/rices.json",
    saveCalls: 0,
    save() { root.saveCalls += 1; }
};
const ricesSaveTimer = {
    restarts: 0,
    restart() { this.restarts += 1; }
};
const ricesRetryTimer = {
    restarts: 0,
    restart() { this.restarts += 1; }
};
const ricesWriter = {
    running: false,
    command: []
};
__FUNCTIONS__
root.setProfile = setProfile;
root.copyPlain = copyPlain;
root.mergePartial = mergePartial;
root.isCustomProfile = isCustomProfile;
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
root.flushRices = flushRices;
root.markRicesMissing = markRicesMissing;
root.applyRicesText = applyRicesText;
root.createRice = createRice;
root.saveProfileOverride = saveProfileOverride;
root.resetProfileOverride = resetProfileOverride;
root.saveRice = saveRice;
root.deleteRice = deleteRice;
root.resetRice = resetRice;
root.setCrtOption = setCrtOption;
root.resetCrt = resetCrt;

const initial = {
    ids: StyleProfiles.ids().length,
    profiles: StyleProfiles.profiles().length
};

// style.json apunta a un rice aún sin cargar: no se pisa antes de rices.json.
root.ricesLoaded = false;
root.loaded = true;
root.profile = "rice-futuro";
root.saveCalls = 0;
const pendingReconcile = root.reconcileProfile();
const pending = {
    result: pendingReconcile,
    profile: root.profile,
    saves: root.saveCalls
};
root.markRicesMissing();
const missing = {
    loaded: root.ricesLoaded,
    profile: root.profile,
    saves: root.saveCalls,
    revision: root.profileRevision,
    ids: StyleProfiles.ids().length
};

// Carga externa válida con clave superior desconocida y comillas/salto.
const externalName = 'Rice "externo"\nlinea';
const externalText = JSON.stringify({
    version: 1,
    customTop: { keep: true },
    rices: [{
        id: "rice-externo",
        baseProfile: "recore",
        name: externalName,
        kanji: "外",
        description: "Rice externo con comillas y salto.",
        crt: { enabled: true, scanlines: 0.5 }
    }]
});
root.profile = "rice-externo";
root.loaded = true;
root.ricesDirty = false;
const revBeforeExt = root.profileRevision;
root.applyRicesText(externalText);
const external = {
    loaded: root.ricesLoaded,
    corrupt: root.ricesCorrupt,
    custom: root.customProfiles.length,
    profile: root.profile,
    valid: StyleProfiles.isValidId("rice-externo"),
    revisionBumped: root.profileRevision > revBeforeExt,
    extra: root.ricesExtra,
    name: StyleProfiles.profile("rice-externo").name,
    crt: StyleProfiles.crtOf("rice-externo"),
    payload: JSON.parse(root.ricesPayload())
};
// El eco de nuestra propia escritura o el mismo contenido no reinicia nada.
const revAfterExt = root.profileRevision;
root.applyRicesText(externalText + "\n");
const echoIgnored = root.profileRevision === revAfterExt
    && root.customProfiles.length === 1;
// JSON corrupto: se conserva el registro bueno y no se marca para sobrescribir.
root.applyRicesText("{ no json");
const corruptTolerance = {
    corrupt: root.ricesCorrupt,
    custom: root.customProfiles.length,
    registryValid: StyleProfiles.isCustomId("rice-externo"),
    revisionSame: root.profileRevision === revAfterExt,
    dirty: root.ricesDirty
};

// Reinicio limpio para crear/guardar/borrar/CRT.
StyleProfiles.setCustomProfiles([]);
StyleProfiles.setBuiltinOverrides({});
Object.assign(root, {
    loaded: true, syncing: false, profile: "kabuto", customProfiles: [],
    builtinOverrides: {}, profileRevision: 0, ricesLoaded: true,
    ricesCorrupt: false, ricesDirty: false, ricesWriting: false,
    ricesExtra: {}, lastRicesPayload: "", inflightRicesPayload: "",
    saveCalls: 0
});
ricesWriter.running = false;
ricesWriter.command = [];

const newId = root.createRice("recore", 'Mi "Rice"', "米",
    'Descripción con "comillas" y\nsalto de línea');
const created = {
    id: newId,
    profile: root.profile,
    isCustom: StyleProfiles.isCustomId(newId),
    isCustomProfile: root.isCustomProfile(newId),
    info: StyleProfiles.profile(newId),
    revision: root.profileRevision,
    dirty: root.ricesDirty,
    timer: ricesSaveTimer.restarts,
    customCount: root.customProfiles.length
};
root.flushRices();
const payloadText = ricesWriter.ricesStdinPayload || "";
const writer = {
    writing: root.ricesWriting,
    dirty: root.ricesDirty,
    payload: JSON.parse(payloadText),
    // El payload completo viaja por stdin a `kabuto-state replace` (sin
    // límite de argv); el comando no interpola nada del usuario.
    command: ricesWriter.command.join(" "),
    path: ricesWriter.command[2],
    stdinEnabled: ricesWriter.stdinEnabled === true
};
// Mientras el writer está ocupado, un cambio nuevo queda pendiente.
root.ricesDirty = true;
root.flushRices();
const queued = { dirty: root.ricesDirty, writing: root.ricesWriting };
ricesWriter.running = false;
root.ricesWriting = false;
root.lastRicesPayload = root.inflightRicesPayload;
root.ricesDirty = false;
const revBeforeEcho = root.profileRevision;
root.applyRicesText(root.lastRicesPayload + "\n");
const echoAfterWrite = root.profileRevision === revBeforeEcho
    && root.customProfiles.length === 1;

// Guardado parcial: completa desde el perfil existente/base sin cambiar activo.
const revBeforeSave = root.profileRevision;
const savePartialOk = root.saveRice({
    id: newId, crt: { enabled: true, scanlines: 2 }
});
const partial = {
    ok: savePartialOk,
    profile: root.profile,
    revisionBumped: root.profileRevision === revBeforeSave + 1,
    name: StyleProfiles.profile(newId).name,
    crt: StyleProfiles.crtOf(newId),
    dirty: root.ricesDirty
};
const builtinSaveOk = root.saveRice({ id: "kabuto" });
const invalidSaves = [
    root.saveRice(null),
    root.saveRice([]),
    root.saveRice({ id: "no-rice" }),
    root.saveRice({ name: "sin id" })
];
const newPartialOk = root.saveRice({
    id: "rice-nuevo", baseProfile: "recore", name: "Nuevo"
});
const afterNewPartial = {
    ok: newPartialOk,
    count: root.customProfiles.length,
    active: root.profile,
    name: StyleProfiles.profile("rice-nuevo").name,
    base: StyleProfiles.profile("rice-nuevo").baseProfile,
    colorsPrimary: StyleProfiles.profile("rice-nuevo").colors.primary
};

// resetRice restaura la copia limpia del base conservando id/nombre/kanji/base.
root.saveRice({
    id: newId, name: "Cambiado", icons: "line", roundness: 12,
    corners: "round", colors: { primary: "#112233" }
});
const beforeReset = StyleProfiles.profile(newId);
const resetOk = root.resetRice(newId);
const afterReset = StyleProfiles.profile(newId);
const reset = {
    ok: resetOk,
    before: {
        name: beforeReset.name,
        icons: beforeReset.icons,
        primary: beforeReset.colors.primary
    },
    after: {
        id: afterReset.id,
        name: afterReset.name,
        kanji: afterReset.kanji,
        base: afterReset.baseProfile,
        icons: afterReset.icons,
        roundness: afterReset.roundness,
        primary: afterReset.colors.primary,
        crt: afterReset.crt
    }
};
const resetMissing = root.resetRice("rice-inexistente");

// setCrtOption sobre builtin guarda override con el MISMO id; clampa valores.
root.setProfile("kabuto");
const revBeforeCrt = root.profileRevision;
const customBeforeCrt = root.customProfiles.length;
const crtBuiltinOk = root.setCrtOption("enabled", true);
const crtBuiltinInfo = StyleProfiles.profile("kabuto");
const crtBuiltin = {
    ok: crtBuiltinOk,
    id: root.profile,
    name: crtBuiltinInfo.name,
    overridden: root.hasProfileOverride("kabuto"),
    crt: StyleProfiles.crtOf("kabuto"),
    isCustom: StyleProfiles.isCustomId(root.profile),
    activeIsCustom: root.isCustomProfile(root.profile),
    customCount: root.customProfiles.length,
    customBefore: customBeforeCrt,
    revisionBumped: root.profileRevision > revBeforeCrt
};
const clampOk = root.setCrtOption("scanlines", 9);
const cornerOk = root.setCrtOption("cornerArm", 999);
const badKey = root.setCrtOption("nope", 1);
const crtCustom = {
    clampOk, cornerOk, badKey, crt: StyleProfiles.crtOf(root.profile)
};
const resetCrtOk = root.resetCrt();
const crtReset = {
    ok: resetCrtOk,
    crt: StyleProfiles.crtOf(root.profile),
    name: StyleProfiles.profile(root.profile).name,
    overridden: root.hasProfileOverride("kabuto")
};
root.setProfile("kabuto");
const resetCrtBuiltin = root.resetCrt();

// setCrtOption sobre ReCore conserva sus valores ReCord y sólo enciende beam,
// guardando override con el mismo id sin crear un rice.
root.setProfile("recore");
const recoreBeamOk = root.setCrtOption("beam", true);
const recoreOverridden = StyleProfiles.profile(root.profile);
const recoreCrt = {
    ok: recoreBeamOk,
    name: recoreOverridden.name,
    overridden: root.hasProfileOverride("recore"),
    crt: recoreOverridden.crt,
    profile: root.profile
};

// deleteRice del activo cae a su baseProfile y guarda style.json.
const deleteId = root.createRice("recore-paper", "Borrable", "紙",
    "Rice temporal para probar el borrado con fallback al base.");
const deleteBase = StyleProfiles.profile(deleteId).baseProfile;
root.saveCalls = 0;
const deleteOk = root.deleteRice(deleteId);
const deletion = {
    ok: deleteOk,
    profile: root.profile,
    base: deleteBase,
    isCustomAfter: StyleProfiles.isCustomId(deleteId),
    customCount: root.customProfiles.length,
    saves: root.saveCalls,
    validActive: StyleProfiles.isValidId(root.profile)
};
const nonActiveId = root.createRice("kabuto", "Otro", "他",
    "Otro rice temporal para borrar sin cambiar el activo.");
root.setProfile("kabuto");
root.saveCalls = 0;
const beforeDeleteProfile = root.profile;
const delNonActive = root.deleteRice(nonActiveId);
const deletionNonActive = {
    ok: delNonActive,
    profile: root.profile,
    saves: root.saveCalls,
    same: root.profile === beforeDeleteProfile
};
const invalidDeletes = [
    root.deleteRice("kabuto"),
    root.deleteRice("no-rice"),
    root.deleteRice(null),
    root.deleteRice(deleteId)
];

process.stdout.write(JSON.stringify({
    initial, pending, missing, external, echoIgnored, corruptTolerance,
    created, writer, queued, echoAfterWrite, partial, invalidSaves,
    builtinSaveOk, afterNewPartial, reset, resetMissing, crtBuiltin,
    crtCustom, crtReset, resetCrtBuiltin, recoreCrt, deletion,
    deletionNonActive, invalidDeletes
}));
"""
    script = script.replace("__FUNCTIONS__", functions)
    data = _run_node_script(script)
    assert data["initial"] == {"ids": 44, "profiles": 44}
    assert data["pending"] == {
        "result": False, "profile": "rice-futuro", "saves": 0,
    }
    assert data["missing"]["loaded"] is True
    assert data["missing"]["profile"] == "kabuto"
    assert data["missing"]["saves"] == 1
    assert data["missing"]["revision"] == 1
    assert data["missing"]["ids"] == 44

    external = data["external"]
    assert external["loaded"] is True
    assert external["corrupt"] is False
    assert external["custom"] == 1
    assert external["profile"] == "rice-externo"
    assert external["valid"] is True
    assert external["revisionBumped"] is True
    assert external["extra"] == {"customTop": {"keep": True}}
    assert external["name"] == 'Rice "externo"\nlinea'
    assert external["crt"]["enabled"] is True
    assert external["crt"]["scanlines"] == pytest.approx(0.5)
    assert external["crt"]["vignette"] == pytest.approx(0.55)
    assert external["payload"]["version"] == 1
    assert external["payload"]["customTop"] == {"keep": True}
    assert external["payload"]["rices"][0]["id"] == "rice-externo"
    assert data["echoIgnored"] is True
    corrupt = data["corruptTolerance"]
    assert corrupt == {
        "corrupt": True, "custom": 1, "registryValid": True,
        "revisionSame": True, "dirty": False,
    }

    created = data["created"]
    assert created["id"] == "rice-recore"
    assert created["profile"] == "rice-recore"
    assert created["isCustom"] is True
    assert created["isCustomProfile"] is True
    assert created["info"]["baseProfile"] == "recore"
    assert created["info"]["name"] == 'Mi "Rice"'
    assert created["info"]["kanji"] == "米"
    assert created["info"]["description"] == 'Descripción con "comillas" y\nsalto de línea'
    assert created["revision"] >= 1
    assert created["dirty"] is True
    assert created["timer"] >= 1
    assert created["customCount"] == 1

    writer = data["writer"]
    assert writer["writing"] is True
    assert writer["dirty"] is False
    assert writer["command"] == "kabuto-state replace /tmp/kabuto/rices.json"
    assert writer["path"] == "/tmp/kabuto/rices.json"
    assert writer["stdinEnabled"] is True
    assert writer["payload"]["version"] == 1
    saved_rice = writer["payload"]["rices"][0]
    assert saved_rice["id"] == "rice-recore"
    assert saved_rice["name"] == 'Mi "Rice"'
    assert saved_rice["description"] == 'Descripción con "comillas" y\nsalto de línea'
    assert data["queued"] == {"dirty": True, "writing": True}
    assert data["echoAfterWrite"] is True

    partial = data["partial"]
    assert partial["ok"] is True
    assert partial["profile"] == "rice-recore"
    assert partial["revisionBumped"] is True
    assert partial["name"] == 'Mi "Rice"'
    assert partial["crt"]["enabled"] is True
    assert partial["crt"]["scanlines"] == 1
    assert partial["crt"]["grain"] == pytest.approx(0.18)
    assert partial["crt"]["vignette"] == pytest.approx(0.55)
    assert partial["dirty"] is True
    assert data["builtinSaveOk"] is True
    assert data["invalidSaves"] == [False, False, False, False]
    assert data["afterNewPartial"] == {
        "ok": True, "count": 2, "active": "rice-recore",
        "name": "Nuevo", "base": "recore", "colorsPrimary": "#e94221",
    }

    reset = data["reset"]
    assert reset["ok"] is True
    assert reset["before"] == {
        "name": "Cambiado", "icons": "line", "primary": "#112233",
    }
    assert reset["after"]["id"] == "rice-recore"
    assert reset["after"]["name"] == "Cambiado"
    assert reset["after"]["kanji"] == "米"
    assert reset["after"]["base"] == "recore"
    assert reset["after"]["icons"] == "pixel"
    assert reset["after"]["roundness"] == 0
    assert reset["after"]["primary"] == "#e94221"
    assert reset["after"]["crt"]["enabled"] is False
    assert reset["after"]["crt"]["scanlines"] == pytest.approx(0.25)
    assert data["resetMissing"] is False

    crt_builtin = data["crtBuiltin"]
    assert crt_builtin["ok"] is True
    assert crt_builtin["id"] == "kabuto"
    assert crt_builtin["name"] == "Kabuto"
    assert crt_builtin["overridden"] is True
    assert crt_builtin["crt"]["enabled"] is True
    assert crt_builtin["isCustom"] is False
    assert crt_builtin["activeIsCustom"] is False
    assert crt_builtin["customCount"] == crt_builtin["customBefore"]
    assert crt_builtin["revisionBumped"] is True
    crt_custom = data["crtCustom"]
    assert crt_custom["clampOk"] is True
    assert crt_custom["cornerOk"] is True
    assert crt_custom["badKey"] is False
    assert crt_custom["crt"]["enabled"] is True
    assert crt_custom["crt"]["scanlines"] == 1
    assert crt_custom["crt"]["cornerArm"] == 64
    crt_reset = data["crtReset"]
    assert crt_reset["ok"] is True
    assert crt_reset["name"] == "Kabuto"
    assert crt_reset["overridden"] is False
    assert crt_reset["crt"]["enabled"] is False
    assert crt_reset["crt"]["scanlines"] == pytest.approx(0.25)
    assert crt_reset["crt"]["cornerArm"] == 12
    assert crt_reset["crt"]["glow"] == pytest.approx(0.05)
    assert data["resetCrtBuiltin"] is False

    recore_crt = data["recoreCrt"]
    assert recore_crt["ok"] is True
    assert recore_crt["profile"] == "recore"
    assert recore_crt["name"] == "ReCore"
    assert recore_crt["overridden"] is True
    assert recore_crt["crt"]["enabled"] is False
    assert recore_crt["crt"]["beam"] is True
    assert recore_crt["crt"]["scanlines"] == pytest.approx(0.25)
    assert recore_crt["crt"]["vignette"] == pytest.approx(0.55)
    assert recore_crt["crt"]["frame"] == pytest.approx(0.6)

    deletion = data["deletion"]
    assert deletion["ok"] is True
    assert deletion["base"] == "recore-paper"
    assert deletion["profile"] == "recore-paper"
    assert deletion["isCustomAfter"] is False
    assert deletion["validActive"] is True
    assert deletion["saves"] >= 1
    assert deletion["customCount"] >= 2
    deletion_non = data["deletionNonActive"]
    assert deletion_non["ok"] is True
    assert deletion_non["profile"] == "kabuto"
    assert deletion_non["saves"] == 0
    assert deletion_non["same"] is True
    assert data["invalidDeletes"] == [False, False, False, False]


def test_builtin_profile_overrides_merge_and_keep_factory_intact() -> None:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const factoryBefore = JSON.stringify(S.profiles());
const recoreFactory = JSON.stringify(S.factoryProfile("recore"));
const count = S.setBuiltinOverrides({
    recore: {
        colors: {
            primary: "#3366cc",
            accent: "#3366cc",
            panel: "#101010"
        },
        icons: "line",
        roundness: 10,
        corners: "round",
        media: { imageOpacity: 0.25, tintOpacity: 0.8, tintColor: "accent" },
        crt: { enabled: true, scanlines: 0.4 },
        surfaces: {
            card: {
                kind: "solid",
                opacity: 0.9,
                stops: [["panel", 0]],
                border: { color: "line", width: 2 },
                itemColor: "text"
            }
        }
    },
    "recore-paper": {
        icons: "line",
        colors: { primary: "no-es-hex", accent: "#zzz" }
    },
    kabuto: { colors: { primary: "#ff0000" } },
    "rice-falso": { icons: "pixel" },
    "no-existe": { icons: "pixel" }
});
const p = S.profile("recore");
const pBefore = S.profile("recore");
const factory = S.factoryProfile("recore");
const paper = S.profile("recore-paper");
const resolvedPalette = S.resolvePalette("recore", {});
const resolvedSurfaces = S.resolveSurfaces("recore", {});
const accented = S.withAccent("recore", "#dda052");
const snapshot = {
    crt: S.crtOf("recore"),
    media: S.mediaOf("recore"),
    icons: S.iconsOf("recore"),
    color: S.resolveColor("primary", {}, "recore"),
    hasOverride: S.hasBuiltinOverride("recore"),
    kabutoPrimary: S.profile("kabuto").colors
        ? S.profile("kabuto").colors.primary : null
};
const listed = S.profiles().find((item) => item.id === "recore");
const ids = S.ids();
const mapClone = S.builtinOverrides();
mapClone.recore.colors.primary = "#000000";
p.colors.primary = "#000000";
p.surfaces.card.stops[0][0] = "#ffffff";
const mapStillPrimary = S.profile("recore").colors.primary;
const mapOverrideKeys = Object.keys(S.builtinOverrides()).length;
S.resetBuiltinOverride("recore-paper");
const afterReset = S.profile("recore-paper");
S.setBuiltinOverrides({ recore: { icons: "raro" } });
const invalidIcons = S.iconsOf("recore");
S.setBuiltinOverrides({});
process.stdout.write(JSON.stringify({
    count,
    factoryUnchanged: JSON.stringify(S.profiles()) === factoryBefore
        && JSON.stringify(S.factoryProfile("recore")) === recoreFactory,
    p: pBefore, factory, paper, resolvedPalette, resolvedSurfaces, accented,
    listedHasOverride: listed.colors.primary === "#3366cc"
        && listed.surfaces.card.opacity === 0.9,
    idsCount: ids.length,
    idsHasRice: ids.indexOf("rice-falso") >= 0,
    mapStillPrimary, mapOverrideKeys,
    paperAfterReset: {
        icons: afterReset.icons,
        primary: afterReset.colors.primary
    },
    kabutoPrimary: snapshot.kabutoPrimary,
    hasOverride: snapshot.hasOverride,
    hasOverrideRice: S.hasBuiltinOverride("kabuto-x"),
    invalidIcons,
    recoreCrt: snapshot.crt,
    recoreMedia: snapshot.media,
    recoreIcons: snapshot.icons,
    recoreColor: snapshot.color,
    afterClear: {
        recorePrimary: S.profile("recore").colors.primary,
        recoreIcons: S.profile("recore").icons,
        recoreCardOpacity: S.profile("recore").surfaces.card.opacity,
        hasOverride: S.hasBuiltinOverride("recore"),
        overrides: S.builtinOverrides()
    }
}));
"""
    data = _run_node_script(script)
    assert data["count"] == 3
    assert data["factoryUnchanged"] is True
    p = data["p"]
    assert p["id"] == "recore"
    assert p["builtin"] is True
    assert "baseProfile" not in p
    assert p["colors"]["primary"] == "#3366cc"
    assert p["colors"]["panel"] == "#101010"
    assert p["icons"] == "line"
    assert p["roundness"] == 10
    assert p["surfaces"]["card"]["opacity"] == pytest.approx(0.9)
    assert p["surfaces"]["card"]["border"]["width"] == 2
    assert p["surfaces"]["card"]["border"]["color"] == "line"
    assert p["surfaces"]["card"]["stops"] == [["panel", 0]]
    factory = data["factory"]
    assert factory["colors"]["primary"] == "#e94221"
    assert factory["icons"] == "pixel"
    assert factory["surfaces"]["card"]["opacity"] == 1
    assert factory["crt"]["enabled"] is False
    assert factory["media"]["imageOpacity"] == pytest.approx(0.16)
    assert data["recoreCrt"]["enabled"] is True
    assert data["recoreCrt"]["scanlines"] == pytest.approx(0.4)
    assert data["recoreMedia"]["imageOpacity"] == pytest.approx(0.25)
    assert data["recoreMedia"]["tintOpacity"] == pytest.approx(0.8)
    assert data["recoreMedia"]["tintColor"] == "accent"
    assert data["recoreIcons"] == "line"
    assert data["recoreColor"] == "#3366cc"
    assert data["resolvedPalette"]["primary"] == "#3366cc"
    assert data["resolvedPalette"]["panel"] == "#101010"
    card = data["resolvedSurfaces"]["card"]
    assert card["stops"][0]["color"] == "#101010"
    assert card["opacity"] == pytest.approx(0.9)
    assert card["border"]["width"] == 2
    assert data["listedHasOverride"] is True
    assert data["idsCount"] == 44
    assert data["idsHasRice"] is False
    assert data["mapStillPrimary"] == "#3366cc"
    assert data["mapOverrideKeys"] == 3
    # Un hex inválido no pisa los colores de fábrica; el icono sí se aplica.
    assert data["paper"]["icons"] == "line"
    assert data["paper"]["colors"]["primary"] == "#e94221"
    assert data["paperAfterReset"] == {"icons": "pixel", "primary": "#e94221"}
    assert data["kabutoPrimary"] == "#ff0000"
    # withAccent recolorea el acento pero conserva superficies y demás campos.
    accented = data["accented"]
    assert accented["colors"]["primary"] == "#dda052"
    assert accented["surfaces"]["card"]["opacity"] == pytest.approx(0.9)
    assert accented["surfaces"]["card"]["stops"] == [["panel", 0]]
    assert accented["roundness"] == 10
    assert accented["icons"] == "line"
    assert accented["crt"]["enabled"] is True
    assert data["hasOverride"] is True
    assert data["hasOverrideRice"] is False
    # Un valor de iconos desconocido cae al del perfil de fábrica (pixel).
    assert data["invalidIcons"] == "pixel"
    assert data["afterClear"] == {
        "recorePrimary": "#e94221",
        "recoreIcons": "pixel",
        "recoreCardOpacity": 1,
        "hasOverride": False,
        "overrides": {},
    }


def test_theme_style_builtin_override_and_icon_style_runtime() -> None:
    source = THEME_STYLE.read_text(encoding="utf-8")
    names = (
        "copyPlain", "mergePartial", "hasProfileOverride", "valuesEqual",
        "applyBuiltinOverrideMap", "reconcileProfile", "ricesPayload",
        "canonicalRicesValue", "canonicalRicesText",
        "scheduleRicesSave", "markRicesMissing", "applyRicesText",
        "saveProfileOverride", "resetProfileOverride", "saveRice",
        "deleteRice", "resetRice", "setIconStyle", "normalizeIconStyle",
        "setCrtOption", "resetCrt",
    )
    functions = "\n".join(_extract_theme_style_function(source, name) for name in names)
    script = r"""
"use strict";
const StyleProfiles = require(__LOADER__)(__MODULE__);
const root = {
    loaded: true, syncing: false, profile: "recore", style: "material",
    autoStyle: false, paletteSource: "accent", customProfiles: [],
    builtinOverrides: {}, profileRevision: 0, ricesLoaded: true,
    ricesCorrupt: false, ricesDirty: false, ricesWriting: false,
    ricesExtra: { futuro: { keep: true } }, lastRicesPayload: "",
    inflightRicesPayload: "", iconStyle: "auto",
    iconStyleOptions: ["auto", "line", "pixel"],
    saveCalls: 0,
    save() { root.saveCalls += 1; }
};
const ricesSaveTimer = { restarts: 0, restart() { this.restarts += 1; } };
const ricesRetryTimer = { restarts: 0, restart() { this.restarts += 1; } };
const ricesWriter = { running: false, command: [] };
__FUNCTIONS__
root.copyPlain = copyPlain;
root.mergePartial = mergePartial;
root.hasProfileOverride = hasProfileOverride;
root.valuesEqual = valuesEqual;
root.applyBuiltinOverrideMap = applyBuiltinOverrideMap;
root.reconcileProfile = reconcileProfile;
root.ricesPayload = ricesPayload;
root.canonicalRicesValue = canonicalRicesValue;
root.canonicalRicesText = canonicalRicesText;
root.scheduleRicesSave = scheduleRicesSave;
root.markRicesMissing = markRicesMissing;
root.applyRicesText = applyRicesText;
root.saveProfileOverride = saveProfileOverride;
root.resetProfileOverride = resetProfileOverride;
root.saveRice = saveRice;
root.deleteRice = deleteRice;
root.resetRice = resetRice;
root.setIconStyle = setIconStyle;
root.normalizeIconStyle = normalizeIconStyle;
root.setCrtOption = setCrtOption;
root.resetCrt = resetCrt;

const revBefore = root.profileRevision;
const saveOk = root.saveRice({
    id: "recore",
    colors: { primary: "#123456", accent: "#123456" },
    icons: "line"
});
const saved = {
    ok: saveOk,
    profile: root.profile,
    active: root.profile,
    isCustom: StyleProfiles.isCustomId("recore"),
    customCount: root.customProfiles.length,
    hasOverride: root.hasProfileOverride("recore"),
    revisionBumped: root.profileRevision > revBefore,
    primary: StyleProfiles.resolvePalette("recore", {}).primary,
    icons: StyleProfiles.iconsOf("recore"),
    cardPanel: StyleProfiles.profile("recore").surfaces.card.stops[0][0]
};
const payload = JSON.parse(root.ricesPayload());

// Un parche parcial de CRT no pierde el override de colores/iconos.
const partialCrtOk = root.setCrtOption("beam", true);
const afterCrt = StyleProfiles.profile("recore");
const partial = {
    ok: partialCrtOk,
    beam: afterCrt.crt.beam,
    primary: StyleProfiles.resolvePalette("recore", {}).primary,
    icons: afterCrt.icons,
    hasOverride: root.hasProfileOverride("recore")
};

// Edición externa de rices.json con overrides + claves desconocidas.
const external = JSON.stringify({
    version: 1,
    futuro: { keep: true },
    rices: [],
    overrides: {
        nord: {
            colors: { primary: "#abcdef" },
            icons: "pixel",
            crt: { enabled: true, scanlines: 0.3 }
        }
    }
});
root.ricesDirty = false;
root.ricesWriting = false;
root.lastRicesPayload = "";
const revBeforeExt = root.profileRevision;
root.applyRicesText(external);
const externalLoaded = {
    revisionBumped: root.profileRevision > revBeforeExt,
    overrideNord: root.hasProfileOverride("nord"),
    overrideRecore: root.hasProfileOverride("recore"),
    nordPrimary: StyleProfiles.resolvePalette("nord", {}).primary,
    nordIcons: StyleProfiles.iconsOf("nord"),
    nordCrt: StyleProfiles.crtOf("nord"),
    payload: JSON.parse(root.ricesPayload())
};

// resetRice sobre integrado RESTABLECE el override sin borrar rices.
const resetBuiltinOk = root.resetRice("nord");
const afterResetNord = StyleProfiles.profile("nord");
const resetBuiltin = {
    ok: resetBuiltinOk,
    hasOverride: root.hasProfileOverride("nord"),
    primary: afterResetNord.colors.primary,
    icons: afterResetNord.icons
};
const deleteBuiltin = root.deleteRice("recore");

// Reset completo del override de ReCore vuelve al original de fábrica.
const saveForResetOk = root.saveProfileOverride({
    id: "recore",
    colors: { primary: "#222222" }
});
const resetRecoreOk = root.resetProfileOverride("recore");
const afterClear = {
    saveOk: saveForResetOk,
    ok: resetRecoreOk,
    hasOverride: root.hasProfileOverride("recore"),
    primary: StyleProfiles.resolvePalette("recore", {}).primary,
    icons: StyleProfiles.iconsOf("recore"),
    beam: StyleProfiles.crtOf("recore").beam,
    resetMissing: root.resetProfileOverride("nord")
};

// Guardar el original de fábrica de un perfil con hex en mayúsculas no deja
// un override fantasma; guardar un borrador de fábrica completo lo elimina.
const factorySaveEmptyOk = root.saveProfileOverride({ id: "nord" });
const factorySaveEmptyPruned = !root.hasProfileOverride("nord");
const nordEditOk = root.saveProfileOverride({
    id: "nord",
    colors: { primary: "#123456" }
});
const nordEdited = root.hasProfileOverride("nord")
    && StyleProfiles.resolvePalette("nord", {}).primary === "#123456";
const nordRestoreOk = root.saveProfileOverride(StyleProfiles.factoryProfile("nord"));
const nordRestorePruned = !root.hasProfileOverride("nord")
    && StyleProfiles.resolvePalette("nord", {}).primary.toLowerCase() === "#88c0d0";

// Recarga completa desde rices.json: el override conserva id, colores e
// iconos sin convertirse en rice.
const reloadSaveOk = root.saveProfileOverride({
    id: "recore",
    colors: { primary: "#123456", accent: "#123456" },
    icons: "line"
});
const reloadPayload = root.ricesPayload();
StyleProfiles.setCustomProfiles([]);
StyleProfiles.setBuiltinOverrides({});
root.customProfiles = [];
root.builtinOverrides = {};
root.profile = "recore";
root.ricesDirty = false;
root.ricesWriting = false;
root.lastRicesPayload = "";
root.inflightRicesPayload = "";
root.applyRicesText(reloadPayload);
const reload = {
    saveOk: reloadSaveOk,
    profile: root.profile,
    primary: StyleProfiles.resolvePalette("recore", {}).primary,
    icons: StyleProfiles.iconsOf("recore"),
    hasOverride: root.hasProfileOverride("recore"),
    customCount: root.customProfiles.length
};

// Selector global de iconos.
const iconSet = [
    root.setIconStyle("pixel"),
    root.iconStyle,
    root.setIconStyle("line"),
    root.iconStyle,
    root.setIconStyle("auto"),
    root.iconStyle,
    root.setIconStyle("raro"),
    root.iconStyle,
    root.normalizeIconStyle("PIXEL"),
    root.normalizeIconStyle("otro")
];

process.stdout.write(JSON.stringify({
    saved, payload, partial, externalLoaded, resetBuiltin,
    deleteBuiltin, afterClear, factorySaveEmptyOk, factorySaveEmptyPruned,
    nordEditOk, nordEdited, nordRestoreOk, nordRestorePruned, reload, iconSet
}));
"""
    script = script.replace("__FUNCTIONS__", functions)
    data = _run_node_script(script)
    saved = data["saved"]
    assert saved["ok"] is True
    assert saved["profile"] == "recore"
    assert saved["isCustom"] is False
    assert saved["customCount"] == 0
    assert saved["hasOverride"] is True
    assert saved["revisionBumped"] is True
    assert saved["primary"] == "#123456"
    assert saved["icons"] == "line"
    assert saved["cardPanel"] == "panel"
    payload = data["payload"]
    assert payload["version"] == 1
    assert payload["futuro"] == {"keep": True}
    assert payload["rices"] == []
    assert payload["overrides"]["recore"]["id"] == "recore"
    assert payload["overrides"]["recore"]["builtin"] is True
    assert payload["overrides"]["recore"]["colors"]["primary"] == "#123456"
    partial = data["partial"]
    assert partial["ok"] is True
    assert partial["beam"] is True
    assert partial["primary"] == "#123456"
    assert partial["icons"] == "line"
    assert partial["hasOverride"] is True
    ext = data["externalLoaded"]
    assert ext["revisionBumped"] is True
    assert ext["overrideNord"] is True
    assert ext["overrideRecore"] is False
    assert ext["nordPrimary"] == "#abcdef"
    assert ext["nordIcons"] == "pixel"
    assert ext["nordCrt"]["enabled"] is True
    assert ext["nordCrt"]["scanlines"] == pytest.approx(0.3)
    assert ext["payload"]["futuro"] == {"keep": True}
    assert ext["payload"]["overrides"]["nord"]["id"] == "nord"
    assert data["resetBuiltin"]["ok"] is True
    assert data["resetBuiltin"]["hasOverride"] is False
    assert data["resetBuiltin"]["primary"].lower() == "#88c0d0"
    assert data["resetBuiltin"]["icons"] == "line"
    assert data["deleteBuiltin"] is False
    assert data["afterClear"] == {
        "saveOk": True,
        "ok": True,
        "hasOverride": False,
        "primary": "#e94221",
        "icons": "pixel",
        "beam": False,
        "resetMissing": False,
    }
    assert data["factorySaveEmptyOk"] is True
    assert data["factorySaveEmptyPruned"] is True
    assert data["nordEditOk"] is True
    assert data["nordEdited"] is True
    assert data["nordRestoreOk"] is True
    assert data["nordRestorePruned"] is True
    assert data["reload"] == {
        "saveOk": True,
        "profile": "recore",
        "primary": "#123456",
        "icons": "line",
        "hasOverride": True,
        "customCount": 0,
    }
    assert data["iconSet"] == [
        True, "pixel", True, "line", True, "auto", False, "auto",
        "pixel", "auto",
    ]

    source_checks = (
        "property string iconStyle: \"auto\"",
        "iconStyleOptions: [\"auto\", \"line\", \"pixel\"]",
        "function setIconStyle(value)",
        "function hasProfileOverride(id)",
        "function saveProfileOverride(profile)",
        "function resetProfileOverride(id)",
        "function normalizeIconStyle(value)",
    )
    for marker in source_checks:
        assert marker in source, marker
    assert '\\"iconStyle\\":\\"' in source
    assert '? "auto" : key' in source


def test_theme_icon_style_global_override_and_style_json_persistence() -> None:
    source = THEME_STYLE.read_text(encoding="utf-8")
    theme = THEME.read_text(encoding="utf-8")
    functions = "\n".join(
        _extract_theme_style_function(source, name)
        for name in ("save", "setIconStyle", "normalizeIconStyle",
                     "normalizeTextureOpacity", "normalizeShellOutlineWidth",
                     "normalizeShellOutlineColor", "onLoaded")
    )
    script = r"""
"use strict";
const StyleProfiles = {
    isValidId: (v) => v === "kabuto" || v === "recore",
    normalizeId: (v) => v,
    isRiceId: () => false
};
const root = {
    styles: ["material", "oled", "perla", "ghost", "mamba-negra"],
    paletteSources: ["accent", "wallpaper"],
    iconStyleOptions: ["auto", "line", "pixel"],
    shapeBarOptions: ["auto", "lip", "contained", "pill", "island", "bezel"],
    shapeDockOptions: ["auto", "default", "floating", "integrated", "pill", "bezel"],
    shapeCornerOptions: ["auto", "round", "square", "cut"],
    shapeNotchOptions: ["auto", "lip", "contained", "pill", "tab", "island"],
    style: "material", autoStyle: false, profile: "kabuto",
    paletteSource: "accent", iconStyle: "auto",
    shapeBar: "auto", shapeDock: "auto", shapeCorners: "auto",
    shapeNotch: "auto", screenCorners: true, shellOpacity: 1.0,
    textureSource: "", textureOpacity: 0.68,
    shellOutline: false, shellOutlineWidth: 1.5, shellOutlineColor: "",
    syncing: false, loaded: false, ricesLoaded: false, configPath: "/tmp/style.json",
    normalizeShapeBar: (v) => v === "band" ? "bezel" : v,
    normalizeShapeDock: (v) => v === "band" ? "bezel" : v,
    normalizeShapeNotch: (v) => v === "band" ? "tab" : v,
    normalizeShellOpacity: (v) => typeof v === "number" ? v : 1.0,
    applyAutoStyle() {}
};
const writer = { command: [], running: false };
const TextureMedia = {
  cleanText: (v) => typeof v === "string"
    ? v.replace(/[\r\n\t]+/g, " ").trim().slice(0, 4096) : ""
};
const adapter = { iconStyle: "auto", style: "material", auto: false,
    profile: "kabuto", paletteSource: "accent", shapeBar: "auto",
    shapeDock: "auto", shapeCorners: "auto", shapeNotch: "auto",
    screenCorners: true, shellOpacity: 1.0 };
__FUNCTIONS__
root.save = save;
root.setIconStyle = setIconStyle;
root.normalizeIconStyle = normalizeIconStyle;
root.normalizeTextureOpacity = normalizeTextureOpacity;
root.normalizeShellOutlineWidth = normalizeShellOutlineWidth;
root.normalizeShellOutlineColor = normalizeShellOutlineColor;
const setLine = root.setIconStyle("pixel");
root.loaded = true;
save();
const savedPixel = JSON.parse(writer.command[3]);
// El escritor termina: la siguiente escritura puede salir ya.
writer.running = false;
root.savePending = false;
root.pendingSavePayload = "";
const setAuto = root.setIconStyle("auto");
const autoValue = root.iconStyle;
save();
const savedAuto = JSON.parse(writer.command[3]);
writer.running = false;
root.savePending = false;
root.pendingSavePayload = "";
const invalidSet = root.setIconStyle("raro");
root.syncing = true;
adapter.iconStyle = "line";
onLoaded();
const loadedLine = root.iconStyle;
adapter.iconStyle = "raro";
onLoaded();
const loadedInvalid = root.iconStyle;
root.syncing = false;
process.stdout.write(JSON.stringify({
    setLine, savedPixel, setAuto, autoValue, savedAuto, invalidSet,
    loadedLine, loadedInvalid
}));
"""
    script = script.replace("__FUNCTIONS__", functions)
    data = _run_node_script(script)
    assert data["setLine"] is True
    assert data["savedPixel"]["iconStyle"] == "pixel"
    assert data["savedPixel"]["style"] == "material"
    assert data["savedPixel"]["profile"] == "kabuto"
    assert data["setAuto"] is True
    assert data["autoValue"] == "auto"
    assert data["savedAuto"]["iconStyle"] == "auto"
    assert data["invalidSet"] is False
    assert data["loadedLine"] == "line"
    assert data["loadedInvalid"] == "auto"

    # Theme.qml resuelve el override global sólo si no es auto; el estilo del
    # perfil sigue expuesto aparte (profileIconStyle) para el editor/selector.
    for marker in (
        "readonly property string iconStylePreference:",
        "readonly property string profileIconStyle:",
        'theme.styleProfile.icons === "pixel" ? "pixel" : "line"',
        "if (preference === \"line\" || preference === \"pixel\")",
        "return preference;",
        "return theme.profileIconStyle;",
        "ThemeStyle.iconStyle || \"auto\"",
    ):
        assert marker in theme, marker
    for marker in (
        'readonly property var iconStyleOptions: ["auto", "line", "pixel"]',
        'property string iconStyle: "auto"',
        "function setIconStyle(value)",
        'property string iconStyle: "auto"',
        "onIconStyleChanged:",
        "root.iconStyle = (adapter.iconStyle === \"line\"",
    ):
        assert marker in source, marker


def test_theme_style_save_queues_rapid_changes() -> None:
    source = THEME_STYLE.read_text(encoding="utf-8")
    functions = "\n".join(
        _extract_theme_style_function(source, name)
        for name in ("save", "finishSave", "setAutoStyle")
    )
    script = r"""
"use strict";
const root = {
    loaded: true, syncing: false, style: "material", autoStyle: false,
    profile: "kabuto", paletteSource: "accent", iconStyle: "auto",
    shapeBar: "auto", shapeDock: "auto", shapeCorners: "auto",
    shapeNotch: "auto", screenCorners: true, shellOpacity: 1.0,
    textureSource: "", textureOpacity: 0.68,
    normalizeTextureOpacity: (v) => typeof v === "number" ? v : 0.68,
    shellOutline: false, shellOutlineWidth: 1.5, shellOutlineColor: "",
    normalizeShellOutlineWidth: (v) => typeof v === "number" ? v : 1.5,
    configPath: "/tmp/style.json", savePending: false,
    pendingSavePayload: ""
};
const writer = { command: [], running: false };
__FUNCTIONS__
root.save = save;
root.finishSave = finishSave;
root.setAutoStyle = setAutoStyle;
const out = {};
root.save();
out.first = JSON.parse(writer.command[3]);
out.firstRunning = writer.running;
root.autoStyle = true;
root.style = "oled";
root.save();
out.queued = {
    running: writer.running,
    savePending: root.savePending,
    commandStillFirst: JSON.parse(writer.command[3]).style,
    pending: JSON.parse(root.pendingSavePayload)
};
writer.running = false;
root.finishSave();
out.second = JSON.parse(writer.command[3]);
out.afterFinish = {
    running: writer.running,
    savePending: root.savePending,
    pendingEmpty: root.pendingSavePayload === ""
};
// setAutoStyle agrupa auto + estilo en un solo guardado.
let saves = 0;
root.autoStyle = false;
root.style = "material";
root.syncing = false;
root.save = function() { saves += 1; };
root.applyAutoStyle = function() {
    if (!root.autoStyle)
        return;
    root.style = "oled";
};
const autoResult = [root.setAutoStyle(true), root.autoStyle,
    root.style, root.syncing, saves];
out.auto = autoResult;
process.stdout.write(JSON.stringify(out));
""".replace("__FUNCTIONS__", functions)
    data = _run_node_script(script)
    assert data["first"]["style"] == "material"
    assert data["firstRunning"] is True
    assert data["queued"]["running"] is True
    assert data["queued"]["savePending"] is True
    assert data["queued"]["commandStillFirst"] == "material"
    assert data["queued"]["pending"]["style"] == "oled"
    assert data["queued"]["pending"]["auto"] is True
    assert data["second"]["style"] == "oled"
    assert data["second"]["auto"] is True
    assert data["afterFinish"] == {
        "running": True, "savePending": False, "pendingEmpty": True,
    }
    assert data["auto"] == [None, True, "oled", False, 1]


def test_theme_style_rice_crt_and_reset_use_factory_base() -> None:
    source = THEME_STYLE.read_text(encoding="utf-8")
    names = (
        "setProfile", "copyPlain", "mergePartial", "isCustomProfile",
        "hasProfileOverride", "valuesEqual", "customProfileById",
        "applyCustomList", "applyBuiltinOverrideMap", "reconcileProfile",
        "ricesPayload", "scheduleRicesSave", "saveProfileOverride",
        "saveRice", "createRice", "resetRice", "setCrtOption", "resetCrt",
    )
    functions = "\n".join(
        _extract_theme_style_function(source, name) for name in names
    )
    script = r"""
"use strict";
const StyleProfiles = require(__LOADER__)(__MODULE__);
const root = {
    loaded: true, syncing: false, profile: "recore", style: "material",
    autoStyle: false, paletteSource: "accent", customProfiles: [],
    builtinOverrides: {}, profileRevision: 0, ricesLoaded: true,
    ricesCorrupt: false, ricesDirty: false, ricesWriting: false,
    ricesExtra: {}, lastRicesPayload: "", inflightRicesPayload: "",
    configDir: "/tmp/kabuto", ricesPath: "/tmp/kabuto/rices.json",
    saveCalls: 0,
    save() { root.saveCalls += 1; }
};
const ricesSaveTimer = { restarts: 0, restart() { this.restarts += 1; } };
__FUNCTIONS__
root.setProfile = setProfile;
root.copyPlain = copyPlain;
root.mergePartial = mergePartial;
root.isCustomProfile = isCustomProfile;
root.hasProfileOverride = hasProfileOverride;
root.valuesEqual = valuesEqual;
root.customProfileById = customProfileById;
root.applyCustomList = applyCustomList;
root.applyBuiltinOverrideMap = applyBuiltinOverrideMap;
root.reconcileProfile = reconcileProfile;
root.ricesPayload = ricesPayload;
root.scheduleRicesSave = scheduleRicesSave;
root.saveProfileOverride = saveProfileOverride;
root.saveRice = saveRice;
root.createRice = createRice;
root.resetRice = resetRice;
root.setCrtOption = setCrtOption;
root.resetCrt = resetCrt;

const factory = StyleProfiles.factoryProfile("recore");
const overrideOk = root.saveProfileOverride({
    id: "recore", roundness: 24, icons: "line",
    colors: { primary: "#123456", accent: "#123456" },
    crt: { enabled: true, scanlines: 1 }
});
const riceId = root.createRice("recore", "Rice Base", "基",
    "Rice para comprobar el restablecimiento de fábrica.");
const setBeam = root.setCrtOption("beam", true);
const riceBefore = StyleProfiles.crtOf(riceId);
const resetCrtOk = root.resetCrt();
const riceAfterCrt = StyleProfiles.crtOf(riceId);
const recoreAfter = StyleProfiles.profile("recore");
root.saveRice({
    id: riceId, roundness: 16, icons: "line",
    colors: { primary: "#abcdef", accent: "#abcdef" },
    crt: { enabled: true, scanlines: 0.9 }
});
const resetRiceOk = root.resetRice(riceId);
const riceAfterRice = StyleProfiles.profile(riceId);
const out = {
    overrideOk, setBeam, resetCrtOk, resetRiceOk,
    riceBeforeEnabled: riceBefore.enabled,
    riceBeforeBeam: riceBefore.beam,
    riceAfterCrt,
    factoryCrt: StyleProfiles.crtOf(factory),
    recoreOverride: {
        roundness: recoreAfter.roundness,
        icons: recoreAfter.icons,
        primary: recoreAfter.colors.primary,
        crt: recoreAfter.crt
    },
    riceAfterRice: {
        roundness: riceAfterRice.roundness,
        icons: riceAfterRice.icons,
        primary: riceAfterRice.colors.primary.toLowerCase(),
        crt: riceAfterRice.crt
    },
    factory: {
        roundness: factory.roundness,
        icons: factory.icons,
        primary: factory.colors.primary.toLowerCase(),
        crt: StyleProfiles.crtOf(factory)
    }
};
process.stdout.write(JSON.stringify(out));
""".replace("__FUNCTIONS__", functions)
    data = _run_node_script(script)
    assert data["overrideOk"] is True
    assert data["setBeam"] is True
    assert data["riceBeforeEnabled"] is True
    assert data["riceBeforeBeam"] is True
    assert data["resetCrtOk"] is True
    assert data["riceAfterCrt"] == data["factoryCrt"]
    # El override del integrado base sigue intacto: no se usó como fábrica.
    assert data["recoreOverride"]["roundness"] == 24
    assert data["recoreOverride"]["icons"] == "line"
    assert data["recoreOverride"]["primary"] == "#123456"
    assert data["recoreOverride"]["crt"]["enabled"] is True
    assert data["recoreOverride"]["crt"]["scanlines"] == 1
    assert data["resetRiceOk"] is True
    assert data["riceAfterRice"]["roundness"] == data["factory"]["roundness"]
    assert data["riceAfterRice"]["icons"] == data["factory"]["icons"]
    assert data["riceAfterRice"]["primary"] == data["factory"]["primary"]
    assert data["riceAfterRice"]["crt"] == data["factory"]["crt"]


def test_theme_exposes_crt_media_icons_and_custom_profile_tokens() -> None:
    theme = THEME.read_text(encoding="utf-8")
    style = THEME_STYLE.read_text(encoding="utf-8")
    quick = (
        REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
    ).read_text(encoding="utf-8")

    # Theme.qml: tokens exactos de medios, CRT, tipografía mono, iconos y
    # perfil custom; styleProfile depende de profileRevision para refresco.
    assert "ThemeStyle.profileRevision" in theme
    assert "readonly property real heroImageOpacity:" in theme
    assert "readonly property real heroTintOpacity:" in theme
    assert "readonly property color heroTintColor:" in theme
    assert "StyleProfiles.mediaOf(theme.styleProfile)" in theme
    assert "readonly property string fontMono:" in theme
    assert 'theme.styleProfile.fonts.mono || "Noto Sans Mono"' in theme
    assert "readonly property bool profileIsCustom:" in theme
    assert "readonly property string profileBaseId:" in theme
    assert "readonly property string iconStyle:" in theme
    assert 'theme.styleProfile.icons === "pixel" ? "pixel" : "line"' in theme
    assert "readonly property var crtConfig: StyleProfiles.crtOf(" in theme
    for token in (
        "crtEnabled", "crtScanlines", "crtGrain", "crtVignette", "crtFrame",
        "crtBeam", "crtBeamOpacity", "crtBeamDuration", "crtFlicker",
        "crtScanlineStep", "crtCornerArm", "crtGlow",
    ):
        assert f"{token}:" in theme
    assert "readonly property bool crtEnabled: theme.crtConfig.enabled === true" in theme

    # El héroe de Configs rápidas usa los tokens del perfil, sin constantes:
    # el tinte sale de Theme.heroTintColor y su opacidad del perfil.
    assert "opacity: Theme.heroImageOpacity" in quick
    assert "Qt.rgba(Theme.heroTintColor.r, Theme.heroTintColor.g," in quick
    assert "Theme.heroTintColor.b, Theme.heroTintOpacity)" in quick
    assert "opacity: 0.95" not in quick

    # ThemeStyle: API y persistencia de rices/CRT.
    for marker in (
        'readonly property string ricesPath: root.configDir + "/rices.json"',
        "property var customProfiles: []",
        "property int profileRevision: 0",
        "property bool ricesLoaded: false",
        "function isCustomProfile(id)",
        "function createRice(baseId, name, kanji, description)",
        "function saveRice(profile)",
        "function deleteRice(id)",
        "function resetRice(id)",
        "function setCrtOption(key, value)",
        "function resetCrt()",
        "StyleProfiles.setCustomProfiles(",
        "StyleProfiles.customProfiles()",
        "StyleProfiles.sanitizeCustomProfile(",
        "JSON.stringify(out)",
        '"kabuto-state", "replace", root.ricesPath',
        "stdinEnabled: false",
        "ricesWriter.write(ricesWriter.ricesStdinPayload)",
        "interval: 90",
        "id: ricesWriter",
        "watchChanges: true",
    ):
        assert marker in style, marker
    # La escritura de rices es un reemplazo total vía stdin a kabuto-state:
    # el payload nunca viaja en argv ni se interpola en un script.
    assert style.count("StyleProfiles.setCustomProfiles(") >= 2
    # No se pisa el perfil rice antes de cargar rices.json.
    assert "root.profile = requestedProfile;" in style
    assert "root.ricesLoaded === true" in style
