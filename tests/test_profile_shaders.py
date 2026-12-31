"""Shaders de máscara de las apariencias portadas de Caparazon Shell.

Los perfiles Cómic, Pixel 8 Bits, Pixel Mamba, Tinta Acuarela, Acuarela
Mamba, Terminal CRT y Neón sobre cristal deben verse como en el shell
original: StyledSurface dibuja la silueta como máscara alfa y cada
ShaderEffect (con su .qsb precompilado) pinta el estilo sobre ella.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
COMPONENTS = REPOSITORY_ROOT / "components"
STYLED_SURFACE = COMPONENTS / "StyledSurface.qml"
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"

SHADER_PROFILE_IDS = [
    "comic", "tinta-mamba", "pixel", "pixel-mamba", "acuarela",
    "acuarela-mamba", "crt", "neon-glass", "cristal-anime", "mamba-anime",
    "marea-ukiyo", "musgo-umbrio", "yume-pastel", "tetsu-oni",
    "duelo-arcade", "hud-orbital", "nacar-lunar", "cauce-de-luz",
]

SHADERS = {
    "comic": ("ComicSurface.qml", "comic"),
    "pixel": ("PixelSurface.qml", "pixel"),
    "acuarela": ("AcuarelaSurface.qml", "acuarela"),
    "crt": ("CrtSurface.qml", "crt"),
    "ukiyo": ("UkiyoSurface.qml", "ukiyo"),
    "musgo": ("MusgoSurface.qml", "musgo"),
    "yume": ("YumeSurface.qml", "yume"),
    "tetsu": ("TetsuSurface.qml", "tetsu"),
    "duelo": ("DueloSurface.qml", "duelo"),
    "orbital": ("OrbitalSurface.qml", "orbital"),
    "nacar": ("NacarSurface.qml", "nacar"),
    "cauce": ("CauceSurface.qml", "cauce"),
}

# Uniformes característicos de cada fragment shader.
EXPECTED_UNIFORMS = {
    "comic": ("uWobble", "uDotSize", "uDotAmount", "smoothstep(0.35, 1.0, t)"),
    "pixel": ("uPixel", "uDither", "uBevel", "uOutline"),
    "acuarela": ("uWash", "uGrain", "uTint", "uTertiary"),
    "crt": ("uScan", "uGrille", "uGlow", "uOutline"),
    "liquidglass": ("uNeon", "uAnime", "uPrimary", "uBevel"),
    "ukiyo": ("uGrain", "uWaves", "uTint", "uSecondary"),
    "musgo": ("uSpores", "uDew", "uTint", "fbm("),
    "yume": ("uRibbon", "uSparkle", "uTint", "uPrimary"),
    "tetsu": ("uHatch", "uSheen", "uTint", "uSecondary"),
    "duelo": ("uHalftone", "uFlash", "uTint", "uSecondary"),
    "orbital": ("uScan", "uGrid", "uTint", "uPrimary"),
    "nacar": ("uIridescence", "uShimmer", "uTint", "uTertiary"),
    "cauce": ("uChannels", "uFlow", "uTint", "uPrimary"),
}


@pytest.mark.parametrize("key", sorted(SHADERS))
def test_mask_shader_wrappers_and_compiled_qsb_exist(key: str) -> None:
    wrapper_name, shader_name = SHADERS[key]
    wrapper = (COMPONENTS / wrapper_name).read_text(encoding="utf-8")
    assert "ShaderEffect {" in wrapper
    assert "property var source" in wrapper
    assert f'vertexShader: Qt.resolvedUrl("{shader_name}.vert.qsb")' in wrapper
    assert f'fragmentShader: Qt.resolvedUrl("{shader_name}.frag.qsb")' in wrapper
    for suffix in ("vert", "frag"):
        source = COMPONENTS / f"{shader_name}.{suffix}"
        assert source.is_file() and source.stat().st_size > 500
        qsb = COMPONENTS / f"{shader_name}.{suffix}.qsb"
        assert qsb.is_file() and qsb.stat().st_size > 1000


@pytest.mark.parametrize("key", sorted(EXPECTED_UNIFORMS))
def test_mask_shaders_keep_the_original_effect(key: str) -> None:
    frag = (COMPONENTS / f"{key}.frag").read_text(encoding="utf-8")
    for token in EXPECTED_UNIFORMS[key]:
        assert token in frag, f"{key}.frag sin {token}"


def test_neon_glass_uses_the_liquid_glass_shader_with_neon_enabled() -> None:
    wrapper = (COMPONENTS / "NeonGlass.qml").read_text(encoding="utf-8")
    assert wrapper.count("property real uTime:") == 1
    assert "property real neonAmount: 1.0" in wrapper
    assert "property real animeAmount: 0.0" in wrapper
    assert "property real uAnime: root.animeAmount" in wrapper
    assert "property real uNeon: root.neonAmount" in wrapper
    assert 'vertexShader: Qt.resolvedUrl("liquidglass.vert.qsb")' in wrapper
    assert 'fragmentShader: Qt.resolvedUrl("liquidglass.frag.qsb")' in wrapper
    assert "Theme.animeGlass" not in wrapper
    assert "Theme.liquidGlass" not in wrapper
    assert "Theme.neonGlass" not in wrapper
    for suffix in ("vert", "frag"):
        assert (COMPONENTS / f"liquidglass.{suffix}").is_file()
        qsb = COMPONENTS / f"liquidglass.{suffix}.qsb"
        assert qsb.is_file() and qsb.stat().st_size > 500


def test_shader_wrappers_accept_preview_palette_colors() -> None:
    for name in ("ComicSurface.qml", "PixelSurface.qml",
                 "AcuarelaSurface.qml", "CrtSurface.qml"):
        wrapper = (COMPONENTS / name).read_text(encoding="utf-8")
        assert "primaryColor" in wrapper, name
    for name in ("UkiyoSurface.qml", "MusgoSurface.qml",
                 "YumeSurface.qml", "TetsuSurface.qml",
                 "DueloSurface.qml", "OrbitalSurface.qml",
                 "NacarSurface.qml", "CauceSurface.qml"):
        wrapper = (COMPONENTS / name).read_text(encoding="utf-8")
        assert "primaryColor" in wrapper, name
        assert "secondaryColor" in wrapper, name
        assert "tertiaryColor" in wrapper, name
        assert "shadeColor" in wrapper and "lightColor" in wrapper, name
    acuarela = (COMPONENTS / "AcuarelaSurface.qml").read_text(encoding="utf-8")
    crt = (COMPONENTS / "CrtSurface.qml").read_text(encoding="utf-8")
    assert "tertiaryColor" in acuarela and "uTertiary: root.tertiaryColor" in acuarela
    assert "tertiaryColor" in crt and "uTertiary: root.tertiaryColor" in crt


def test_shader_profiles_are_flagged_as_high_consumption() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = (
        "const S = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(STYLE_PROFILES)) + ");"
        "const ids = " + json.dumps(SHADER_PROFILE_IDS) + ";"
        "process.stdout.write(JSON.stringify({"
        "high: Object.fromEntries(S.ids().map((id) => [id, S.isHighConsumption(id)])),"
        "shaders: Object.fromEntries(ids.map((id) => [id, S.shaderOf(id)])),"
        "rice: S.isHighConsumption({ id: 'rice-x', baseProfile: 'pixel' }),"
        "plain: S.isHighConsumption('kabuto')"
        "}));"
    )
    result = subprocess.run(  # noqa: S603
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    for profile_id in SHADER_PROFILE_IDS:
        assert data["shaders"][profile_id], profile_id
        assert data["high"][profile_id] is True, profile_id
    for profile_id, flagged in data["high"].items():
        if profile_id not in SHADER_PROFILE_IDS:
            assert flagged is False, profile_id
    assert data["rice"] is True
    assert data["plain"] is False

    theme = THEME.read_text(encoding="utf-8")
    assert "StyleProfiles.shaderOf(theme.styleProfile)" in theme
    assert "readonly property bool profileUsesShader:" in theme
    assert "readonly property bool profileHighConsumption:" in theme

    panel = (REPOSITORY_ROOT / "modules" / "secondmenu"
             / "StyleProfilesPanel.qml").read_text(encoding="utf-8")
    assert "function isHighConsumption(id)" in panel
    assert "StyleProfiles.isHighConsumption(id)" in panel
    assert "profileCard.highConsumption" in panel
    assert 'text: "Alto consumo"' in panel
    assert "Theme.m3ErrorContainer" in panel
    assert "Theme.m3OnErrorContainer" in panel
    assert "usan shaders de máscara y gastan más GPU" in panel


def test_styled_surface_dispatches_the_shader_profiles() -> None:
    contents = STYLED_SURFACE.read_text(encoding="utf-8")
    for token in (
        "StyleProfiles.shaderOf(",
        "root.previewProfile && root.previewData",
        "readonly property bool shaderActive:",
        "id: shaderLoader",
        '"StyledComicMask.qml"', '"StyledPixelMask.qml"',
        '"StyledAcuarelaMask.qml"', '"StyledCrtMask.qml"',
        '"StyledNeonMask.qml"', '"StyledUkiyoMask.qml"',
        '"StyledMusgoMask.qml"', '"StyledYumeMask.qml"',
        '"StyledTetsuMask.qml"', '"StyledDueloMask.qml"',
        '"StyledOrbitalMask.qml"', '"StyledNacarMask.qml"',
        '"StyledCauceMask.qml"',
        "root.outlinePath(ctx, 0, 0, w, h",
        "shaderBoostAccent", "boostedAccent",
        "property color shaderComicFill",
        "property color shaderPixelFill",
        "property color shaderWashFill",
        "property color shaderCrtFill",
        "property real shaderGlassAlpha",
        "property color surfaceFill",
        "shaderDarkChrome", "function activeShaderMask()",
    ):
        assert token in contents, token
    # La máscara sustituye al Canvas normal y sólo se instancia cuando la
    # superficie puede verse. Contrato preciso del crash de Qt 6.7
    # (f255494): Loader asíncrono, sin Connections dentro del árbol
    # cargado, repintado en onLoaded. En kabuto (shaderKind "") el Loader
    # no crea ningún Canvas ni shader dormido.
    assert "ShaderEffectSource" not in contents
    assert "asynchronous: true" in contents
    assert 'active: root.shaderActive && root.shaderKind !== ""' in contents
    assert "item.host = root;" in contents
    assert "item.requestPaint();" in contents
    assert "visible: active" in contents
    assert "opacity: root.backgroundOpacity" in contents
    assert "&& !root.shaderSurface" in contents
    assert "function repaintShaderMask()" in contents
    # Las máscaras viven en QML propios y conservan su ShaderEffect con los
    # uniformes enlazados a la StyledSurface dueña (`host`).
    masks = {
        "StyledComicMask.qml": "ComicSurface",
        "StyledPixelMask.qml": "PixelSurface",
        "StyledAcuarelaMask.qml": "AcuarelaSurface",
        "StyledCrtMask.qml": "CrtSurface",
        "StyledNeonMask.qml": "NeonGlass",
        "StyledUkiyoMask.qml": "UkiyoSurface",
        "StyledMusgoMask.qml": "MusgoSurface",
        "StyledYumeMask.qml": "YumeSurface",
        "StyledTetsuMask.qml": "TetsuSurface",
        "StyledDueloMask.qml": "DueloSurface",
        "StyledOrbitalMask.qml": "OrbitalSurface",
        "StyledNacarMask.qml": "NacarSurface",
        "StyledCauceMask.qml": "CauceSurface",
    }
    for mask_name, effect in masks.items():
        mask = (COMPONENTS / mask_name).read_text(encoding="utf-8")
        assert f"layer.effect: {effect} {{" in mask, mask_name
        assert "onPaint: if (maskCanvas.host)" in mask, mask_name
        assert "maskCanvas.host.paintShaderMask(maskCanvas)" in mask, mask_name
    # Las vistas previas usan la paleta resuelta del perfil previsualizado.
    assert "root.previewPalette : Theme.m3Colors" in contents
    assert "root.shaderPalette.surfaceContainerHigh" in contents
    # Mismos niveles que Caparazon: acento oscurecido en el exterior y
    # shader suave en las tarjetas interiores.
    assert "Qt.darker(root.shaderPrimaryColor" in contents
    assert "shaderOuter" in contents and "shaderPopup" in contents
    assert "shaderGlassAccentFill" in contents
    assert "shaderAnimeGlass" in contents
    assert 'root.shaderKind === "anime-glass"' in contents
    neon_mask = (COMPONENTS / "StyledNeonMask.qml").read_text(encoding="utf-8")
    assert "neonAmount: maskCanvas.host && maskCanvas.host.shaderAnimeGlass\n            ? 0.0 : 1.0" in neon_mask
    assert "animeAmount: maskCanvas.host && maskCanvas.host.shaderAnimeGlass\n            ? 1.0 : 0.0" in neon_mask
