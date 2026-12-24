"""Contrato de los perfiles visuales de Kabuto Shell.

Ejecuta theme/StyleProfiles.js con node y comprueba el contrato estático de
ThemeStyle/Theme/StyledSurface. Los perfiles adaptan las ideas de los presets
de Ambxst sin copiar su código: cada uno debe conservar su identidad de
colores, textura, forma, tipografía y disposición de barra/dock.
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
]

SURFACE_VARIANTS = [
    "bg", "popup", "bar", "dock", "rail", "card", "chip", "pane", "common",
    "focus", "primary", "primaryFocus", "internalbg"
]

HEX_COLOR = re.compile(r"^#[0-9a-fA-F]{6}$")

NODE_SCRIPT = r"""
"use strict";
const S = require(__MODULE__);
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

const pBefore = JSON.stringify(S.profile("kabuto"));
const sBefore = JSON.stringify(S.resolveSurfaces("kabuto", palette));
const pCopy = S.profile("kabuto");
pCopy.bar.shape = "roto";
pCopy.surfaces.bg.stops[0][0] = "#123456";
const sCopy = S.resolveSurfaces("kabuto", palette);
sCopy.bg.stops[0].color = "#123456";
sCopy.bg.border.width = 99;
const listCopy = S.profiles();
listCopy[0].name = "Otro";
listCopy.push({ id: "falso" });

const out = {
    ids: S.ids(),
    defaultId: S.DEFAULT_PROFILE,
    variants: S.SURFACE_VARIANTS,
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
        shadows: p.shadows,
        fonts: p.fonts,
        bar: p.bar,
        dock: p.dock,
        rawSurfaces: p.surfaces,
        surfaces: S.resolveSurfaces(p.id, palette)
    })),
    immutability: {
        profileUnchanged: JSON.stringify(S.profile("kabuto")) === pBefore,
        surfacesUnchanged: JSON.stringify(S.resolveSurfaces("kabuto", palette)) === sBefore,
        listUnchanged: S.profile("kabuto").name === "Kabuto" && S.profiles().length === 12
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
        legacyLithicValid: S.isValidId("ryoku-lithic"),
        legacyAdwaitaNormalize: S.normalizeId("ryoku-adwaita"),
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


def test_the_twelve_profiles_exist_with_unique_ids(data: dict) -> None:
    assert data["ids"] == EXPECTED_IDS
    assert [profile["id"] for profile in data["profiles"]] == EXPECTED_IDS
    assert data["defaultId"] == "kabuto"
    assert len(set(profile["id"] for profile in data["profiles"])) == 12


def test_every_profile_has_metadata_and_shape_tokens(data: dict) -> None:
    allowed_palettes = {None, "material", "oled", "perla", "ghost", "mamba-negra"}
    allowed_kinds = {"solid", "linear", "radial", "halftone"}
    allowed_bar_shapes = {"lip", "contained", "pill"}
    allowed_docks = {"default", "floating", "integrated"}
    allowed_roundness = {0, 8, 12, 14, 16, 20, 24}
    allowed_corners = {"round", "cut"}

    for profile in data["profiles"]:
        assert profile["name"].strip()
        assert profile["kanji"].strip()
        assert profile["description"].strip()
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
        assert profile["fonts"]["kind"] in {"sans", "condensed", "mono"}
        assert profile["fonts"]["family"].strip()
        assert profile["bar"]["shape"] in allowed_bar_shapes
        assert profile["dock"]["variant"] in allowed_docks
        assert isinstance(profile["bar"]["contain"], bool)
        assert isinstance(profile["bar"]["frame"], bool)
        assert isinstance(profile["bar"]["showBorder"], bool)
        assert isinstance(profile["bar"]["showShadow"], bool)
        assert 0 <= profile["shadows"]["opacity"] <= 1
        assert 0 <= profile["shadows"]["blur"] <= 1
        if profile.get("colors"):
            for role, value in profile["colors"].items():
                assert HEX_COLOR.match(value), f"{profile['id']}: {role}={value}"

    assert by_id(data)["kabuto"]["kanji"] == "兜"


@pytest.mark.parametrize("variant", SURFACE_VARIANTS)
def test_every_profile_resolves_every_surface(data: dict, variant: str) -> None:
    allowed_kinds = {"solid", "linear", "radial", "halftone"}
    for profile in data["profiles"]:
        surface = profile["surfaces"][variant]
        assert surface["variant"] == variant
        assert surface["kind"] in allowed_kinds
        assert 0 <= surface["opacity"] <= 1
        assert surface["stops"], f"{profile['id']}.{variant} sin paradas"
        for color in all_surface_colors(surface):
            assert HEX_COLOR.match(color), (
                f"{profile['id']}.{variant}: color inválido {color}"
            )
        if surface["kind"] == "halftone":
            ht = surface["halftone"]
            assert ht is not None
            assert HEX_COLOR.match(ht["dotColor"])
            assert HEX_COLOR.match(ht["backgroundColor"])
            assert ht["dotMax"] >= 0
        assert surface["border"]["width"] >= 0


def test_kabuto_keeps_the_classic_theme(data: dict) -> None:
    kabuto = by_id(data)["kabuto"]
    assert kabuto["palette"] is None
    assert kabuto["colors"] is None
    assert kabuto["roundness"] == 16
    assert kabuto["shadows"] == {
        "opacity": 0.30, "blur": 0.45, "offsetX": 0, "offsetY": 2,
        "color": "#000000"
    }
    assert kabuto["fonts"]["family"] == "Noto Sans Display"
    assert kabuto["fonts"]["serif"] == "Noto Serif"
    assert kabuto["fonts"]["jp"] == "Noto Sans CJK JP"
    assert kabuto["bar"]["shape"] == "lip"
    assert kabuto["bar"]["contain"] is False
    assert kabuto["bar"]["frame"] is False
    assert kabuto["dock"]["variant"] == "default"
    assert all(s["kind"] == "solid" for s in kabuto["surfaces"].values())
    assert data["validation"]["radiusKabuto"] == 16
    assert data["validation"]["radiusTopKabuto"] == 18


def test_dotsquared_is_square_halftone_and_floating_dock(data: dict) -> None:
    profile = by_id(data)["dotsquared"]
    assert profile["roundness"] == 0
    assert profile["shadows"]["blur"] == 0
    assert profile["shadows"]["offsetX"] == 1
    assert profile["shadows"]["offsetY"] == 1
    assert profile["fonts"]["kind"] == "mono"
    assert profile["dock"]["variant"] == "floating"
    for variant in ("bg", "popup", "common", "bar"):
        assert profile["surfaces"][variant]["kind"] == "halftone"
    assert data["validation"]["radiusRetro"] == 0
    assert data["validation"]["radiusTopRetro"] == 0


def test_frutiger_aero_is_light_glass_with_gradients(data: dict) -> None:
    profile = by_id(data)["frutiger-aero"]
    kinds = {s["kind"] for s in profile["surfaces"].values()}
    assert "radial" in kinds
    assert "linear" in kinds
    assert profile["roundness"] == 16
    assert profile["dock"]["variant"] == "floating"
    assert profile["palette"] is None
    # Color propio de cristal claro azul/verde: no depende de la paleta
    # activa y por eso no se vuelve gris con OLED.
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#e8f6ff"
    assert profile["colors"]["blueContainer"].lower() == "#b9e4ff"
    assert profile["colors"]["greenContainer"].lower() == "#c7f2e2"
    for variant in ("bg", "popup", "pane", "common"):
        assert 0.65 <= profile["surfaces"][variant]["opacity"] <= 0.85
    bar = profile["surfaces"]["bar"]
    assert bar["stops"][0]["color"].lower() == "#b9e4ff"
    assert bar["stops"][-1]["color"].lower() == "#c7f2e2"


def test_frutiger_aqua_uses_fixed_blue_cyan_gradients(data: dict) -> None:
    profile = by_id(data)["frutiger-aqua"]
    assert profile["palette"] is None
    values = {value.lower() for value in profile["colors"].values()}
    for expected in ("#99d0fc", "#1686d1", "#0d75bc", "#128adb",
                     "#1a548b", "#769cdb"):
        assert expected in values
    kinds = {s["kind"] for s in profile["surfaces"].values()}
    assert "linear" in kinds
    assert "radial" in kinds
    # La barra de Frutiger Aqua es un radial azul con paradas hex fijas
    # (srBarBg de Ambxst), no un halftone.
    assert profile["surfaces"]["bar"]["kind"] == "radial"
    assert profile["surfaces"]["bar"]["opacity"] == pytest.approx(0.81)
    assert profile["bar"]["position"] == "bottom"
    assert profile["dock"]["variant"] == "integrated"
    pane_border = profile["surfaces"]["pane"]["border"]["color"]
    assert pane_border.lower() == profile["colors"]["cyan"].lower()
    assert data["colorResolution"]["override"].lower() == "#99d0fc"
    assert data["colorResolution"]["cyan"].lower() == "#7fe7f5"


def test_gnome_is_pure_black_oled_with_contained_top_bar(data: dict) -> None:
    profile = by_id(data)["gnome"]
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#000000"
    assert profile["colors"]["primary"].lower() == "#3584e4"
    assert all(s["kind"] == "solid" for s in profile["surfaces"].values())
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["contain"] is True
    assert profile["bar"]["frameThickness"] == 1
    assert profile["bar"]["showBorder"] is True
    assert profile["bar"]["position"] == "top"
    assert profile["dock"]["variant"] == "floating"


def test_liquid_glass_is_translucent_gradient_glass(data: dict) -> None:
    profile = by_id(data)["liquid-glass"]
    assert profile["roundness"] == 14
    assert data["validation"]["radiusGlass"] == 14
    assert data["validation"]["radiusTopGlass"] == 16
    kinds = {s["kind"] for s in profile["surfaces"].values()}
    assert "radial" in kinds
    assert "linear" in kinds
    assert profile["colors"] is None
    for variant in ("bg", "popup", "bar", "dock", "pane", "common", "card"):
        assert 0.55 <= profile["surfaces"][variant]["opacity"] <= 0.8
    # Cristal legible: el relleno usa tonos de superficie (no la tinta
    # overBackground) y lleva borde fino para separarse del fondo.
    assert profile["surfaces"]["bar"]["border"]["width"] == 1
    assert profile["surfaces"]["dock"]["border"]["width"] == 1
    assert profile["surfaces"]["popup"]["border"]["width"] == 1
    bar = profile["surfaces"]["bar"]
    for stop in bar["stops"]:
        color = stop["color"].lower()
        assert color == "#2b2930" or color == "#211f26"
        assert color != "#e6e0e9"
    dock = profile["surfaces"]["dock"]
    assert dock["kind"] == "radial"
    assert dock["centerY"] == pytest.approx(0.35)
    assert profile["surfaces"]["focus"]["kind"] == "linear"
    assert profile["surfaces"]["primary"]["kind"] == "solid"
    assert profile["bar"]["contain"] is True
    assert profile["dock"]["variant"] == "floating"


def test_manga_is_high_contrast_comic_with_framed_bar(data: dict) -> None:
    profile = by_id(data)["manga"]
    assert profile["roundness"] == 16
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#ffffff"
    assert profile["colors"]["primary"].lower() == "#d7263d"
    kinds = {s["kind"] for s in profile["surfaces"].values()}
    assert "solid" in kinds
    assert "linear" in kinds
    assert "halftone" not in kinds
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frameThickness"] == 2
    assert profile["bar"]["showBorder"] is True
    assert profile["surfaces"]["bar"]["border"]["width"] == 2
    assert profile["dock"]["variant"] == "default"
    assert profile["surfaces"]["dock"]["kind"] != "solid"
    assert profile["surfaces"]["primary"]["itemColor"].lower() == "#ffffff"


def test_retro_is_square_paper_terminal_with_integrated_dock(data: dict) -> None:
    profile = by_id(data)["retro"]
    assert profile["roundness"] == 0
    assert data["validation"]["radiusRetro"] == 0
    assert data["validation"]["radiusTopRetro"] == 0
    assert profile["shadows"]["blur"] == 0
    assert profile["shadows"]["offsetX"] == 1
    assert profile["shadows"]["offsetY"] == 1
    assert profile["fonts"]["kind"] == "mono"
    assert profile["fonts"]["family"] == "Noto Sans Mono"
    assert profile["fonts"]["size"] == 12
    assert profile["palette"] is None
    assert profile["colors"] is not None
    assert profile["colors"]["background"].lower() == "#f2ecd9"
    assert profile["colors"]["primary"].lower() == "#1f6f54"
    assert profile["dock"]["variant"] == "integrated"
    assert profile["bar"]["shape"] == "contained"
    assert profile["bar"]["frame"] is True
    assert profile["bar"]["frameThickness"] == 1
    assert profile["bar"]["showBorder"] is True
    assert profile["bar"]["showShadow"] is True
    kinds = {s["kind"] for s in profile["surfaces"].values()}
    assert "solid" in kinds
    assert "linear" in kinds
    assert "halftone" not in kinds
    for surface in profile["surfaces"].values():
        assert surface["border"]["width"] <= 1


def test_every_profile_has_a_distinct_visual_identity(data: dict) -> None:
    profiles = data["profiles"]

    assert len({p["name"] for p in profiles}) == len(profiles)
    assert len({p["kanji"] for p in profiles}) == len(profiles)
    signatures = set()
    for profile in profiles:
        surface_kinds = tuple(sorted({s["kind"] for s in profile["surfaces"].values()}))
        signature = (
            profile["palette"],
            profile["colors"] is not None,
            profile["roundness"],
            profile["corners"],
            profile["fonts"]["family"],
            profile["fonts"]["size"],
            profile["bar"]["shape"],
            profile["bar"]["position"],
            profile["dock"]["variant"],
            profile["dock"]["position"],
            surface_kinds,
        )
        assert signature not in signatures, f"{profile['id']} repite otra identidad"
        signatures.add(signature)
    assert len(signatures) == len(profiles)


def test_profiles_return_copies_and_validate_ids(data: dict) -> None:
    assert data["immutability"] == {
        "profileUnchanged": True,
        "surfacesUnchanged": True,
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
    assert data["colorResolution"]["base"].lower() == "#d0bcff"
    assert data["colorResolution"]["hex"].lower() == "#aabbcc"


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
    assert data["validation"]["radiusInvalid"] == 16  # id inválido cae a kabuto
    assert data["validation"]["cornersOf"]["lithic"] == "cut"
    assert data["validation"]["chamferOf"]["lithic"] == 8
    assert data["validation"]["cornersOf"]["kabuto"] == "round"
    assert data["validation"]["chamferOf"]["kabuto"] == 0


def test_theme_surfaces_for_previews_and_falls_back_to_kabuto(data: dict) -> None:
    contents = THEME.read_text(encoding="utf-8")

    assert "function surfacesFor(id)" in contents
    assert "StyleProfiles.normalizeId(id)" in contents
    assert "StyleProfiles.profile(" in contents
    assert "StyleProfiles.resolvePalette(profile, theme.basePalette)" in contents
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
const S = require(__MODULE__);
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
const dynamic = S.resolvePalette("material", palette);
process.stdout.write(JSON.stringify({ r, aero, manga, dynamic }));
""".replace("__MODULE__", json.dumps(str(STYLE_PROFILES)))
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
    assert out["aero"]["background"].lower() == "#e8f6ff"
    assert out["aero"]["blueContainer"].lower() == "#b9e4ff"
    assert out["dynamic"]["background"].lower() == "#131319"
    assert out["dynamic"]["surface"].lower() == "#28282e"
    assert out["dynamic"]["surfaceBright"].lower() == "#3d3c43"


def test_ambxst_halftone_profile_keeps_visible_contrast() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = r"""
"use strict";
const S = require(__MODULE__);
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
process.stdout.write(JSON.stringify({
    bg: surfaces.bg.halftone,
    common: surfaces.common.halftone,
    bgKind: surfaces.bg.kind,
    barKind: surfaces.bar.kind,
    mangaKinds: Object.values(S.resolveSurfaces("manga", dark)).map(s => s.kind),
    retroKinds: Object.values(S.resolveSurfaces("retro", dark)).map(s => s.kind)
}));
""".replace("__MODULE__", json.dumps(str(STYLE_PROFILES)))
    result = subprocess.run(  # noqa: S603
        [node, "-e", script], capture_output=True, text=True, timeout=60, check=False
    )
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    # Dotsquared mantiene la trama halftone con contraste visible.
    assert out["bgKind"] == "halftone"
    assert out["barKind"] == "halftone"
    assert out["bg"]["dotColor"].lower() != out["bg"]["backgroundColor"].lower()
    assert out["common"]["dotColor"].lower() != out["common"]["backgroundColor"].lower()
    # Manga y Retro ya no repiten la trama de puntos: usan paneles y bordes.
    assert "halftone" not in out["mangaKinds"]
    assert "halftone" not in out["retroKinds"]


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


def test_control_surfaces_are_present_for_buttons_in_every_profile(data: dict) -> None:
    """Los perfiles incluyen superficies para botones/controles.

    ``focus`` (hover), ``primary`` (activo), ``primaryFocus`` (activo+hover)
    e ``internalbg`` (fondo interior) permiten que el tema/preset pinte
    también los botones, no sólo las tarjetas y los menús.
    """
    for profile in data["profiles"]:
        for variant in ("focus", "primary", "primaryFocus", "internalbg"):
            assert variant in profile["surfaces"], (
                f"{profile['id']} no define la superficie de control {variant}"
            )
            surface = profile["surfaces"][variant]
            assert surface["stops"]
            assert HEX_COLOR.match(surface["itemColor"])
    assert data["variants"][-4:] == [
        "focus", "primary", "primaryFocus", "internalbg"
    ]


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
    assert len(data["ids"]) == 12
    assert data["validation"]["legacyAmbxstDefault"] == "kabuto"
    assert data["validation"]["legacyCaelestiax"] == "kabuto"
    assert data["validation"]["legacyIsValid"] is False
