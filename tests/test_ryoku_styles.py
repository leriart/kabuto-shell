"""Perfiles visuales complementarios inspirados en los lenguajes de Ryoku.

Comprueba los cuatro perfiles ``ryoku-*``: metadatos y paletas propias,
geometría de esquina (CutRect con chaflanes en Lithic), rasgos de cada
lenguaje (Material tonal, Adwaita claro, Fluent Mica oscuro), resolución de
superficies, inmutabilidad y el contrato estático de StyledSurface/Theme para
el corte a 45°.

No copia código de Ryoku: los perfiles se describen con los datos y el motor
de superficies propios de Kabuto Shell.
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
STYLED_SURFACE = REPOSITORY_ROOT / "components" / "StyledSurface.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"

RYOKU_IDS = [
    "ryoku-lithic",
    "ryoku-material",
    "ryoku-adwaita",
    "ryoku-fluent",
]

SURFACE_VARIANTS = [
    "bg", "popup", "bar", "dock", "rail", "card", "chip", "pane", "common",
    "focus", "primary", "primaryFocus", "internalbg"
]

EXTRA_ROLES = [
    "background", "surfaceDim", "surfaceBright", "surfaceVariant",
    "surfaceTint", "onSurface", "onSurfaceVariant", "onPrimary",
    "onErrorContainer", "primaryContainer", "secondaryContainer",
    "tertiaryContainer", "blueContainer", "greenContainer", "cyan",
    "secondaryFixed", "inverseSurface", "inverseOnSurface", "shadow",
]

HEX_COLOR = re.compile(r"^#[0-9a-fA-F]{6}$")

NODE_SCRIPT = r"""
"use strict";
const S = require(__MODULE__);

const darkPalette = {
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

function surfacesFor(id, basePalette) {
    const profile = S.profile(S.normalizeId(id));
    return S.resolveSurfaces(
        profile,
        S.resolvePalette(profile, basePalette));
}

const pBefore = JSON.stringify(S.profile("ryoku-lithic"));
const sBefore = JSON.stringify(S.resolveSurfaces("ryoku-lithic", darkPalette));

const pCopy = S.profile("ryoku-lithic");
pCopy.name = "Otro";
pCopy.corners = "round";
pCopy.chamfer = 0;
pCopy.colors.primary = "#000000";
pCopy.surfaces.popup.border.width = 99;
pCopy.bar.shape = "lip";
const pCopySurfaces = surfacesFor("ryoku-lithic", darkPalette);
pCopySurfaces.card.stops[0].color = "#000000";
pCopySurfaces.card.border.width = 99;
const listCopy = S.profiles();
listCopy[10].name = "Otro";
listCopy[10].colors.primary = "#000000";
listCopy.push({ id: "falso" });

const out = {
    ids: S.ids(),
    m3Tokens: S.M3_TOKENS,
    profiles: S.profiles().map((p) => ({
        id: p.id,
        name: p.name,
        kanji: p.kanji,
        description: p.description,
        palette: p.palette,
        colors: p.colors,
        roundness: p.roundness,
        corners: p.corners,
        chamfer: p.chamfer,
        cornersOf: S.cornersOf(p.id),
        chamferOf: S.chamferOf(p.id),
        shadows: p.shadows,
        fonts: p.fonts,
        bar: p.bar,
        dock: p.dock,
        rawSurfaces: p.surfaces,
        surfaces: S.resolveSurfaces(p.id, darkPalette),
        surfacesForDark: surfacesFor(p.id, darkPalette),
        surfacesForLight: surfacesFor(p.id, lightPalette),
        missingM3Tokens: p.colors
            ? S.M3_TOKENS.filter((key) => p.colors[key] === undefined)
            : []
    })),
    surfacesFor: Object.fromEntries(
        S.ids().concat(["no-existe"]).map((id) => [
            id, surfacesFor(id, darkPalette)
        ])),
    kabutoSurfacesFor: surfacesFor("kabuto", darkPalette),
    resolvedLithic: S.resolvePalette("ryoku-lithic", darkPalette),
    resolvedAdwaita: S.resolvePalette("ryoku-adwaita", darkPalette),
    resolvedFluent: S.resolvePalette("ryoku-fluent", darkPalette),
    immutability: {
        profileUnchanged: JSON.stringify(S.profile("ryoku-lithic")) === pBefore,
        surfacesUnchanged:
            JSON.stringify(S.resolveSurfaces("ryoku-lithic", darkPalette)) === sBefore,
        cornersStillCut: S.cornersOf("ryoku-lithic") === "cut",
        chamferStill8: S.chamferOf("ryoku-lithic") === 8,
        nameStill: S.profile("ryoku-lithic").name === "Ryoku Lithic",
        listUnchanged: S.profiles().length === 12
    },
    fallbacks: {
        invalidId: S.normalizeId("no-existe"),
        invalidProfileId: S.profile("no-existe").id,
        invalidSurfacesFor: surfacesFor("no-existe", darkPalette),
        invalidCorners: S.cornersOf("no-existe"),
        invalidChamfer: S.chamferOf("no-existe"),
        kabutoCorners: S.cornersOf("kabuto"),
        kabutoChamfer: S.chamferOf("kabuto")
    }
};
process.stdout.write(JSON.stringify(out));
"""


def _node_available() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


@pytest.fixture(scope="module")
def data() -> dict:
    node = _node_available()
    script = NODE_SCRIPT.replace("__MODULE__", json.dumps(str(STYLE_PROFILES)))
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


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


def test_the_four_ryoku_profiles_are_at_the_end_of_the_catalog(data: dict) -> None:
    assert data["ids"][-4:] == RYOKU_IDS
    assert [profile["id"] for profile in data["profiles"]][-4:] == RYOKU_IDS
    assert len(data["ids"]) == 12


def test_ryoku_profiles_have_their_own_metadata(data: dict) -> None:
    expected = {
        "ryoku-lithic": ("Ryoku Lithic", "石"),
        "ryoku-material": ("Ryoku Material", "材"),
        "ryoku-adwaita": ("Ryoku Adwaita", "藍"),
        "ryoku-fluent": ("Ryoku Fluent", "流"),
    }
    profiles = by_id(data)

    for profile_id, (name, kanji) in expected.items():
        profile = profiles[profile_id]
        assert profile["name"] == name
        assert profile["kanji"] == kanji
        assert profile["description"].strip()
        assert len(profile["description"]) >= 40
        assert profile["palette"] is None

    kanji = [profile["kanji"] for profile in data["profiles"]]
    assert len(set(kanji)) == len(kanji), "los kanjis de los perfiles no se repiten"


def test_every_ryoku_profile_resolves_all_surfaces_with_valid_hex(data: dict) -> None:
    allowed_kinds = {"solid", "linear", "radial", "halftone"}
    profiles = by_id(data)

    for profile_id in RYOKU_IDS:
        profile = profiles[profile_id]
        assert profile["roundness"] >= 0
        assert profile["corners"] in {"round", "cut"}
        assert isinstance(profile["chamfer"], int)
        assert profile["fonts"]["kind"] in {"sans", "condensed", "mono"}
        assert profile["fonts"]["family"].strip()
        assert profile["bar"]["shape"] in {"contained", "pill"}
        assert profile["bar"]["shape"] != "lip"
        assert profile["dock"]["variant"] == "floating"
        assert 0 <= profile["shadows"]["opacity"] <= 1
        assert 0 <= profile["shadows"]["blur"] <= 1

        for variant in SURFACE_VARIANTS:
            surface = profile["surfaces"][variant]
            assert surface["variant"] == variant
            assert surface["kind"] in allowed_kinds
            assert surface["stops"]
            for color in all_surface_colors(surface):
                assert HEX_COLOR.match(color), (
                    f"{profile_id}.{variant}: color inválido {color}"
                )
            assert surface["border"]["width"] >= 0
            assert 0 <= surface["opacity"] <= 1

        if profile["colors"] is not None:
            assert profile["colors"], f"{profile_id} sin paleta fija"
            for role, value in profile["colors"].items():
                assert HEX_COLOR.match(value), f"{profile_id}: {role}={value}"
            assert profile["missingM3Tokens"] == [], (
                f"{profile_id} no define todos los tokens M3: "
                f"{profile['missingM3Tokens']}"
            )
            for role in EXTRA_ROLES:
                assert role in profile["colors"], (
                    f"{profile_id} no define el rol extra {role}"
                )


def test_ryoku_lithic_is_paper_ink_gold_with_cut_corners(data: dict) -> None:
    profile = by_id(data)["ryoku-lithic"]
    colors = profile["colors"]

    assert profile["corners"] == "cut"
    assert profile["cornersOf"] == "cut"
    assert profile["chamfer"] == 8
    assert profile["chamferOf"] == 8
    assert profile["roundness"] == 0
    assert profile["palette"] is None
    assert profile["shadows"]["blur"] == 0
    assert profile["shadows"]["offsetX"] != 0 or profile["shadows"]["offsetY"] != 0
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["contain"] is True
    assert profile["bar"]["position"] == "top"
    assert profile["dock"]["variant"] == "floating"

    # Papel cálido claro, tinta oscura y alto contraste.
    assert luminance(colors["background"]) > 0.7
    assert luminance(colors["surface"]) > 0.7
    assert luminance(colors["fgSurface"]) < 0.08
    assert contrast(colors["fgSurface"], colors["background"]) >= 7.0
    assert colors["background"].lower() != colors["surface"].lower()

    # Un solo oro como acento y minerales fijos para los estados.
    assert colors["primary"].lower() == "#b8892e"
    assert colors["gold"].lower() == "#b8892e"
    for mineral in ("jade", "lapis", "amber", "jasper"):
        assert mineral in colors
        assert HEX_COLOR.match(colors[mineral])
    assert len({
        colors["jade"].lower(), colors["lapis"].lower(),
        colors["amber"].lower(), colors["jasper"].lower()
    }) == 4

    # Trama fina de papel/puntos y borde de tinta de 1 px.
    kinds = {surface["kind"] for surface in profile["surfaces"].values()}
    assert "halftone" in kinds
    assert "linear" in kinds
    for variant in ("bg", "rail", "card"):
        surface = profile["surfaces"][variant]
        assert surface["kind"] == "halftone"
        assert surface["halftone"] is not None
        assert surface["halftone"]["dotMax"] <= 2.0
    for variant in ("popup", "bar", "dock", "chip", "pane", "common"):
        assert profile["surfaces"][variant]["border"]["width"] == 1
    assert profile["surfaces"]["popup"]["border"]["color"].lower() == (
        colors["outline"].lower()
    )

    # La paleta fija no depende de la paleta dinámica activa.
    assert profile["surfacesForDark"] == profile["surfacesForLight"]

    # El motor de color conserva los minerales como roles resueltos.
    resolved = data["resolvedLithic"]
    for mineral in ("jade", "lapis", "amber", "jasper", "gold", "paper", "ink"):
        assert resolved[mineral].lower() == colors[mineral].lower()


def test_ryoku_material_is_expressive_tonal_and_dynamic(data: dict) -> None:
    profile = by_id(data)["ryoku-material"]

    assert profile["palette"] is None
    assert profile["colors"] is None
    assert profile["roundness"] >= 20
    assert profile["corners"] == "round"
    assert profile["chamfer"] == 0
    assert profile["bar"]["shape"] == "pill"
    assert profile["bar"]["contain"] is True
    assert profile["dock"]["variant"] == "floating"

    kinds = {surface["kind"] for surface in profile["surfaces"].values()}
    assert "linear" in kinds
    assert "radial" in kinds
    assert "halftone" not in kinds
    # Material separa por tono, no por líneas.
    for surface in profile["surfaces"].values():
        assert surface["border"]["width"] == 0

    # Sigue la paleta dinámica: cambia con la paleta base (Material You).
    assert profile["surfacesForDark"] != profile["surfacesForLight"]
    assert profile["surfaces"]["popup"]["stops"][0]["color"].lower() == "#1d1b20"
    assert profile["surfaces"]["popup"]["stops"][-1]["color"].lower() == "#2b2930"


def test_ryoku_adwaita_is_clean_light_libadwaita(data: dict) -> None:
    profile = by_id(data)["ryoku-adwaita"]
    colors = profile["colors"]

    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["roundness"] == 12
    assert profile["corners"] == "round"
    assert profile["chamfer"] == 0
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["contain"] is True
    assert profile["dock"]["variant"] == "floating"

    assert colors["background"].lower() == "#f6f5f4"
    assert colors["surfaceContainerLowest"].lower() == "#ffffff"
    assert colors["primary"].lower() == "#3584e4"
    assert colors["fgSurface"].lower() == "#1e1e1e"
    assert luminance(colors["background"]) > 0.8
    assert luminance(colors["fgSurface"]) < 0.08

    for surface in profile["surfaces"].values():
        assert surface["kind"] == "solid"
    for variant in ("popup", "bar", "dock", "rail", "card", "chip", "pane", "common"):
        assert profile["surfaces"][variant]["border"]["width"] == 1
    assert profile["surfacesForDark"] == profile["surfacesForLight"]
    resolved = data["resolvedAdwaita"]
    assert resolved["primary"].lower() == "#3584e4"
    assert resolved["background"].lower() == "#f6f5f4"


def test_ryoku_fluent_is_dark_mica_with_layered_gradients(data: dict) -> None:
    profile = by_id(data)["ryoku-fluent"]
    colors = profile["colors"]

    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["roundness"] == 8
    assert profile["corners"] == "round"
    assert profile["chamfer"] == 0
    assert profile["bar"]["shape"] == "pill"
    assert profile["bar"]["showBorder"] is True
    assert profile["dock"]["variant"] == "floating"

    assert colors["background"].lower() in {"#1b1b1b", "#202020"}
    assert colors["surface"].lower() == "#202020"
    assert colors["surfaceContainer"].lower() == "#2b2b2b"
    assert colors["surfaceContainerHigh"].lower() == "#333333"
    assert colors["primary"].lower() in {"#60cdff", "#4cc2ff"}
    assert luminance(colors["background"]) < 0.05
    assert luminance(colors["fgSurface"]) > 0.85

    kinds = {surface["kind"] for surface in profile["surfaces"].values()}
    assert "linear" in kinds
    assert "radial" in kinds
    assert "halftone" not in kinds
    for variant in ("popup", "bar", "dock", "rail", "card", "chip", "pane", "common"):
        assert profile["surfaces"][variant]["border"]["width"] == 1
    assert profile["shadows"]["blur"] > 0
    assert profile["shadows"]["opacity"] > 0
    assert profile["surfacesForDark"] == profile["surfacesForLight"]
    resolved = data["resolvedFluent"]
    assert resolved["primary"].lower() == "#60cdff"
    assert resolved["mica"].lower() == "#2b2b2b"
    assert resolved["micaAlt"].lower() == "#333333"


def test_ryoku_profiles_return_copies(data: dict) -> None:
    assert data["immutability"] == {
        "profileUnchanged": True,
        "surfacesUnchanged": True,
        "cornersStillCut": True,
        "chamferStill8": True,
        "nameStill": True,
        "listUnchanged": True,
    }


def test_styled_surface_implements_cutrect_and_uses_it_for_cut_profiles() -> None:
    assert STYLED_SURFACE.is_file()
    contents = STYLED_SURFACE.read_text(encoding="utf-8")

    assert "QtQuick.Controls" not in contents
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)

    # Polígono de ocho vértices con chaflanes a 45°.
    assert "function chamferPath(ctx, x, y, w, h, cut)" in contents
    assert "ctx.moveTo(x + c, y)" in contents
    assert "ctx.lineTo(x + w - c, y)" in contents
    assert "ctx.lineTo(x + w, y + c)" in contents
    assert "ctx.lineTo(x + w, y + h - c)" in contents
    assert "ctx.lineTo(x + w - c, y + h)" in contents
    assert "ctx.lineTo(x + c, y + h)" in contents
    assert "ctx.lineTo(x, y + h - c)" in contents
    assert "ctx.lineTo(x, y + c)" in contents
    assert "ctx.closePath()" in contents

    # outlinePath elige chamferPath cuando el perfil es cut, sin depender del
    # radio (radius explícito o 0 incluidos).
    outline = contents[
        contents.index("function outlinePath("):contents.index("function stopColor(")
    ]
    assert "if (root.cutCorners)" in outline
    assert "root.chamferPath(ctx, x, y, w, h, cut)" in outline
    assert "else" in outline
    assert "root.roundedPath(ctx, x, y, w, h, radius)" in outline

    # El recorte del relleno/gradiente/halftone y el borde usan el mismo
    # trazado; el chaflán activo sale del perfil o de la vista previa.
    assert contents.count("root.outlinePath(") >= 2
    assert "root.chamferSize" in contents
    assert "StyleProfiles.cornersOf(root.previewData) === \"cut\"" in contents
    assert "StyleProfiles.chamferOf(root.previewData)" in contents
    assert "Theme.corners === \"cut\"" in contents
    assert "Theme.chamfer" in contents
    assert "onCutCornersChanged" in contents
    assert "onChamferSizeChanged" in contents
    assert "ctx.clip()" in contents
    assert "ctx.stroke()" in contents


def test_theme_exposes_corner_geometry_for_cut_profiles() -> None:
    contents = THEME.read_text(encoding="utf-8")

    assert "readonly property string corners:" in contents
    assert "StyleProfiles.cornersOf(theme.styleProfile)" in contents
    assert "readonly property int chamfer:" in contents
    assert "StyleProfiles.chamferOf(theme.styleProfile)" in contents
    assert "readonly property bool cutCorners:" in contents


def test_theme_surfaces_for_resolves_the_twelve_profiles_and_fallback(
    data: dict,
) -> None:
    contents = THEME.read_text(encoding="utf-8")

    assert "function surfacesFor(id)" in contents
    assert "StyleProfiles.profile(StyleProfiles.normalizeId(id))" in contents
    assert "StyleProfiles.resolvePalette(profile, theme.basePalette)" in contents
    assert "StyleProfiles.resolveSurfaces(" in contents

    for profile_id in data["ids"]:
        surfaces = data["surfacesFor"][profile_id]
        assert set(surfaces) == set(SURFACE_VARIANTS)
        for variant, surface in surfaces.items():
            assert surface["variant"] == variant
            assert surface["kind"] in {"solid", "linear", "radial", "halftone"}
            for color in all_surface_colors(surface):
                assert HEX_COLOR.match(color), f"{profile_id}.{variant}: {color}"

    assert data["fallbacks"]["invalidId"] == "kabuto"
    assert data["fallbacks"]["invalidProfileId"] == "kabuto"
    assert data["fallbacks"]["invalidSurfacesFor"] == data["kabutoSurfacesFor"]
    assert data["fallbacks"]["invalidCorners"] == "round"
    assert data["fallbacks"]["invalidChamfer"] == 0
    assert data["fallbacks"]["kabutoCorners"] == "round"
    assert data["fallbacks"]["kabutoChamfer"] == 0
    assert data["surfacesFor"]["no-existe"] == data["surfacesFor"]["kabuto"]
