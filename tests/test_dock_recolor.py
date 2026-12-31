"""Recoloreado y estilos de los iconos del dock.

La lógica pura vive en ``modules/dock/DockRecolor.js`` y se ejecuta con node
para comprobar el plan de estado que alimenta el tinte: estilos
(auto/tint/duotone/mono/glow/original), mezcla de la proyección a paleta
(``paletteMix``), ajustes de brillo/contraste/saturación, contraste mínimo del
tinte, extremos duotono/mono y halo de acento. El color lo aplica
``DockTint.qml`` con shaders propios de Kabuto Shell (GPL-3.0) en sRGB
lineal/OKLab que separan neutros y acentos, preservan luminancia/detalle y
normalizan el contraste contra la superficie. Además se revisa estáticamente
que ``DockApp.qml`` integre la capa sin volver a una colorización plana y que
los ``.qsb`` compilados existan junto a sus fuentes.
"""

from __future__ import annotations

import json
import math
import re
import shutil
import subprocess
from pathlib import Path
from typing import Any, cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
HARNESS = REPOSITORY_ROOT / "tests" / "support" / "dock_recolor_harness.js"
RECOLOR_JS = REPOSITORY_ROOT / "modules" / "dock" / "DockRecolor.js"
DOCK_APP = REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml"
DOCK_TINT = REPOSITORY_ROOT / "modules" / "dock" / "DockTint.qml"
SHADER_DIR = REPOSITORY_ROOT / "modules" / "dock" / "shaders"
VERT_SHADER = SHADER_DIR / "docktint.vert"
FRAG_SHADER = SHADER_DIR / "docktint.frag"
VERT_QSB = SHADER_DIR / "docktint.vert.qsb"
FRAG_QSB = SHADER_DIR / "docktint.frag.qsb"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"

HEX_COLOR = re.compile(r"^#[0-9a-f]{6}$")
HEX_LITERAL = re.compile(r"#[0-9a-fA-F]{3,8}\b")
LIGHT_THEMES = ("perla", "ghost")
DARK_THEMES = ("mambaNegra", "oled", "material")
THEMES = LIGHT_THEMES + DARK_THEMES
STATES = ("idle", "running", "focused", "hovered", "pressed")
STYLES = ("tint", "duotone", "mono", "glow", "original")
STYLE_MODES = {
    "tint": 1,
    "duotone": 2,
    "mono": 3,
    "glow": 4,
    "original": 5,
}


def _node_payload() -> dict[str, Any]:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, str(HARNESS)],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return cast("dict[str, Any]", json.loads(result.stdout))


PAYLOAD = _node_payload()


def _plan(theme: str, state: str) -> dict[str, Any]:
    return cast("dict[str, Any]", PAYLOAD["plans"][theme][state])


def _disabled_plan(theme: str, state: str) -> dict[str, Any]:
    return cast("dict[str, Any]", PAYLOAD["disabledPlans"][theme][state])


def _assert_finite_numbers(plan: dict[str, Any]) -> None:
    for key in (
        "paletteMix",
        "tintContrast",
        "minContrast",
        "brightness",
        "contrast",
        "saturation",
        "haloOpacity",
        "haloBlur",
        "contrastFloor",
        "detail",
        "surfaceMix",
    ):
        value = plan[key]
        assert isinstance(value, (int, float)) and not isinstance(value, bool)
        assert math.isfinite(value), key


def _style_plan(style: str, theme: str, state: str) -> dict[str, Any]:
    return cast(
        "dict[str, Any]",
        PAYLOAD["styles"]["plans"][style][theme][state],
    )


def _style_contrast(style: str, theme: str, state: str) -> dict[str, float]:
    return cast(
        "dict[str, float]",
        PAYLOAD["styles"]["contrasts"][style][theme][state],
    )


def test_color_math_understands_hex_rgb_and_qml_color_objects() -> None:
    parsed = PAYLOAD["colorMath"]["parse"]

    assert parsed["hexShort"]["r"] == pytest.approx(0xAA / 255)
    assert parsed["hexShort"]["g"] == pytest.approx(0xBB / 255)
    assert parsed["hexShort"]["b"] == pytest.approx(0xCC / 255)
    assert parsed["hexAlpha"]["a"] == pytest.approx(0x80 / 255)
    assert parsed["hexLong"] == {
        "r": pytest.approx(0x11 / 255),
        "g": pytest.approx(0x22 / 255),
        "b": pytest.approx(0x33 / 255),
        "a": 1,
    }
    assert parsed["rgb"] == {
        "r": 1,
        "g": 0,
        "b": pytest.approx(128 / 255),
        "a": 1,
    }
    assert parsed["rgba"]["a"] == pytest.approx(0.5)
    # Componentes 0..1 (QML QColor) y 0..255 (origen externo) coinciden.
    assert parsed["qmlObject"] == {
        "r": 1,
        "g": 0.5,
        "b": 0,
        "a": 1,
    }
    assert parsed["byteObject"] == {
        "r": 1,
        "g": pytest.approx(128 / 255),
        "b": 0,
        "a": 1,
    }
    assert parsed["arrayObject"] == {
        "r": 0,
        "g": 0.5,
        "b": 1,
        "a": 1,
    }
    assert parsed["invalid"] is None
    assert parsed["empty"] is None


def test_mixing_clamps_and_contrast_are_deterministic() -> None:
    math = PAYLOAD["colorMath"]

    assert math["hex"]["short"] == "#aabbcc"
    assert math["hex"]["mixHalf"] == "#808080"
    assert math["hex"]["mixQuarter"] == "#404040"
    assert math["hex"]["mixClampedHigh"] == "#ffffff"
    assert math["hex"]["mixClampedLow"] == "#000000"
    assert math["luminance"]["black"] == 0
    assert math["luminance"]["white"] == pytest.approx(1)
    assert math["contrast"]["blackWhite"] == pytest.approx(21)
    assert math["contrast"]["whiteBlack"] == pytest.approx(21)
    assert math["contrast"]["same"] == pytest.approx(1)
    assert math["clamps"] == {
        "low": 0,
        "high": 1,
        "middle": 0.4,
        "nan": 0,
        "clamp01": 1,
        "clampSigned": -1,
    }


def test_ensure_contrast_reaches_the_target_with_the_minimal_mix() -> None:
    contrast = PAYLOAD["colorMath"]["contrast"]

    assert contrast["inputLow"] < 2.0
    assert HEX_COLOR.match(contrast["ensured"])
    assert contrast["ensuredRatio"] >= 4.5
    # No se va a blanco/negro puro: conserva el tono del acento.
    assert contrast["ensured"] not in ("#000000", "#ffffff")


def test_state_resolution_applies_a_clear_priority() -> None:
    states = PAYLOAD["states"]

    assert states["strings"] == {
        "idle": "idle",
        "running": "running",
        "focused": "focused",
        "hovered": "hovered",
        "pressed": "pressed",
        "unknown": "idle",
        "empty": "idle",
        "nullValue": "idle",
    }
    assert states["flags"] == {
        "pressedWins": "pressed",
        "hoverWins": "hovered",
        "focusedWins": "focused",
        "runningOnly": "running",
        "instanceCount": "running",
        "idleFlags": "idle",
        "touchPressed": "pressed",
        "explicitState": "focused",
    }


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
@pytest.mark.parametrize("state", STATES)
def test_every_plan_stays_inside_safe_multi_effect_ranges(
    theme: str, state: str
) -> None:
    plan = _plan(theme, state)

    assert plan["enabled"] is True
    assert plan["state"] == state
    assert plan["lightSurface"] is (theme in LIGHT_THEMES)
    _assert_finite_numbers(plan)
    assert 0.2 <= plan["paletteMix"] <= 0.85
    assert "colorization" not in plan
    assert "colorizationColor" not in plan
    assert -0.12 <= plan["brightness"] <= 0.15
    assert 0.0 <= plan["contrast"] <= 0.25
    assert -0.20 <= plan["saturation"] <= 0.25
    assert 0.0 <= plan["haloOpacity"] <= 0.80
    assert 0.0 <= plan["haloBlur"] <= 1.0
    assert HEX_COLOR.match(plan["tint"])
    assert HEX_COLOR.match(plan["haloColor"])
    assert 0.0 <= plan["surfaceMix"] <= 0.25
    # El tinte y el halo mantienen contraste suficiente contra la superficie.
    assert PAYLOAD["contrastFromOutput"][theme][state] >= plan["minContrast"]
    assert PAYLOAD["haloContrastFromOutput"][theme][state] >= 2.5


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
def test_idle_preserves_icon_identity_instead_of_a_flat_silhouette(theme: str) -> None:
    idle = _plan(theme, "idle")
    running = _plan(theme, "running")
    focused = _plan(theme, "focused")

    # Idle: tinte claramente visible con la paleta, sin silueta plana.
    assert 0.45 <= idle["paletteMix"] <= 0.65
    # Los estados activos suben el acento sin llegar a bloques planos.
    assert idle["paletteMix"] < running["paletteMix"] < focused["paletteMix"]
    assert focused["paletteMix"] <= 0.85
    assert idle["haloOpacity"] == 0.0
    assert running["haloOpacity"] > 0.0
    assert focused["haloOpacity"] > running["haloOpacity"]


@pytest.mark.parametrize("theme", DARK_THEMES)
def test_dark_surfaces_avoid_dull_icons_and_recover_color_on_hover(
    theme: str,
) -> None:
    idle = _plan(theme, "idle")
    hovered = _plan(theme, "hovered")
    focused = _plan(theme, "focused")

    # En oscuro el reposo no apaga el icono: brillo positivo y saturación
    # casi intacta.
    assert idle["brightness"] >= 0.0
    assert idle["saturation"] >= -0.10
    assert focused["brightness"] > idle["brightness"]
    assert hovered["brightness"] > idle["brightness"]
    # Hover devuelve el color original (menos tinte) y sube saturación/brillo.
    assert 0.0 < hovered["paletteMix"] < idle["paletteMix"] <= 0.60
    assert hovered["saturation"] > idle["saturation"]
    assert hovered["haloOpacity"] > idle["haloOpacity"]


@pytest.mark.parametrize("theme", LIGHT_THEMES)
def test_light_surfaces_keep_contrast_without_overdarkening(theme: str) -> None:
    for state in STATES:
        plan = _plan(theme, state)
        ratio = PAYLOAD["contrastFromOutput"][theme][state]

        assert plan["lightSurface"] is True
        # No se oscurece de más en papel.
        assert plan["brightness"] >= -0.06
        assert plan["paletteMix"] <= 0.85
        # Contraste mínimo del tinte contra la superficie clara.
        assert ratio >= 3.0
        assert ratio >= plan["minContrast"]
        assert plan["tintContrast"] >= plan["minContrast"]

    idle = _plan(theme, "idle")
    hovered = _plan(theme, "hovered")
    focused = _plan(theme, "focused")
    running = _plan(theme, "running")

    assert hovered["brightness"] > idle["brightness"]
    assert 0.0 < hovered["paletteMix"] < idle["paletteMix"]
    assert focused["brightness"] > idle["brightness"]
    assert running["haloOpacity"] > 0.0
    assert focused["haloOpacity"] > running["haloOpacity"]


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
def test_focus_has_accent_halo_and_hover_is_the_brightest_feedback(theme: str) -> None:
    focused = _plan(theme, "focused")
    hovered = _plan(theme, "hovered")
    running = _plan(theme, "running")

    assert focused["paletteMix"] > running["paletteMix"]
    assert focused["haloOpacity"] > running["haloOpacity"] > 0.0
    assert focused["haloBlur"] >= running["haloBlur"]
    # El halo usa el acento (glowColor) o un tono cercano con contraste.
    assert focused["haloColor"] == PAYLOAD["themes"][theme]["primary"].lower()
    assert hovered["haloOpacity"] >= running["haloOpacity"]


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
def test_hover_really_recovers_the_original_icon_colors(theme: str) -> None:
    idle = _plan(theme, "idle")
    running = _plan(theme, "running")
    focused = _plan(theme, "focused")
    hovered = _plan(theme, "hovered")

    # Progresión clara de tinte: hover es el estado que menos coloriza, así
    # que conserva casi todo el color original del icono.
    assert (
        0.0
        < hovered["paletteMix"]
        < idle["paletteMix"]
        < running["paletteMix"]
        < focused["paletteMix"]
    )
    assert hovered["paletteMix"] <= 0.20
    assert hovered["saturation"] > idle["saturation"]
    assert hovered["brightness"] > idle["brightness"]
    assert hovered["haloOpacity"] > running["haloOpacity"]
    assert hovered["haloOpacity"] <= 0.80


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
def test_pressed_gives_tactile_accent_with_a_medium_halo(theme: str) -> None:
    idle = _plan(theme, "idle")
    running = _plan(theme, "running")
    focused = _plan(theme, "focused")
    pressed = _plan(theme, "pressed")

    assert idle["paletteMix"] < pressed["paletteMix"] <= running["paletteMix"]
    assert running["haloOpacity"] < pressed["haloOpacity"] < focused["haloOpacity"]
    assert 0.0 < pressed["haloBlur"] <= 1.0


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
@pytest.mark.parametrize("state", STATES)
def test_disabled_plan_is_neutral_and_leaves_the_icon_untouched(
    theme: str, state: str
) -> None:
    plan = _disabled_plan(theme, state)

    assert plan["enabled"] is False
    assert plan["state"] == state
    assert plan["lightSurface"] is (theme in LIGHT_THEMES)
    _assert_finite_numbers(plan)
    assert plan["paletteMix"] == 0
    assert plan["brightness"] == 0
    assert plan["contrast"] == 0
    assert plan["saturation"] == 0
    assert plan["haloOpacity"] == 0
    assert plan["haloBlur"] == 0
    assert plan["surfaceMix"] == 0
    assert HEX_COLOR.match(plan["tint"])
    assert HEX_COLOR.match(plan["haloColor"])


def test_disabled_plan_is_the_same_on_light_and_dark_surfaces() -> None:
    light = _disabled_plan("perla", "idle")
    dark = _disabled_plan("mambaNegra", "idle")

    assert light["lightSurface"] is True
    assert dark["lightSurface"] is False
    for key, value in light.items():
        if key == "lightSurface":
            continue
        assert dark[key] == value


def test_disabled_plan_survives_invalid_inputs() -> None:
    plan = PAYLOAD["disabledInvalid"]

    assert plan["enabled"] is False
    assert plan["state"] == "idle"
    _assert_finite_numbers(plan)
    assert plan["paletteMix"] == 0
    assert plan["brightness"] == 0
    assert plan["haloOpacity"] == 0
    assert HEX_COLOR.match(plan["tint"])
    assert HEX_COLOR.match(plan["haloColor"])


def test_plans_are_deterministic_and_accept_qml_color_components() -> None:
    assert PAYLOAD["plans"] == PAYLOAD["repeatPlans"]
    assert PAYLOAD["qmlObjectPlan"] == PAYLOAD["hexPlan"]
    # Las llamadas de dos argumentos y con enabled=true explícito coinciden.
    assert PAYLOAD["explicitEnabledPlan"] == PAYLOAD["hexPlan"]
    assert PAYLOAD["undefinedEnabledPlan"] == PAYLOAD["hexPlan"]


def test_missing_or_invalid_inputs_fall_back_to_a_valid_plan() -> None:
    fallbacks = PAYLOAD["fallbacks"]
    perla_idle = _plan("perla", "idle")

    for key in ("emptyThemeIdle", "undefinedThemeRunning", "invalidState",
                "invalidColors", "missingTokens"):
        plan = fallbacks[key]
        _assert_finite_numbers(plan)
        assert HEX_COLOR.match(plan["tint"])
        assert HEX_COLOR.match(plan["haloColor"])
        assert 0.2 <= plan["paletteMix"] <= 0.85
        assert 0.0 <= plan["haloOpacity"] <= 0.80

    assert fallbacks["invalidState"]["state"] == "idle"
    assert fallbacks["invalidState"] == perla_idle
    assert fallbacks["missingTokens"]["lightSurface"] is True

    odd = PAYLOAD["oddInputPlan"]
    _assert_finite_numbers(odd)
    assert odd["state"] == "idle"
    assert HEX_COLOR.match(odd["tint"])
    assert HEX_COLOR.match(odd["haloColor"])
    assert 0.2 <= odd["paletteMix"] <= 0.85


def dock_app_contents() -> str:
    return DOCK_APP.read_text(encoding="utf-8")


def dock_tint_contents() -> str:
    return DOCK_TINT.read_text(encoding="utf-8")


def compact(source: str) -> str:
    return re.sub(r"\s+", "", source)


def test_the_recolor_module_is_pure_and_node_testable() -> None:
    contents = RECOLOR_JS.read_text(encoding="utf-8")

    assert "module.exports" in contents
    assert "Qt." not in contents
    assert "Math.random" not in contents
    assert "new Date" not in contents
    # Sin dependencias externas: sólo lógica y aritmética.
    assert "require(" not in contents
    # El plan ya no habla de colorización MultiEffect: el color lo pone la
    # proyección a paleta de DockTint.
    assert "colorization" not in contents.lower()


def test_plans_expose_palette_mix_not_legacy_colorization_fields() -> None:
    for group in ("plans", "disabledPlans"):
        for theme_plans in PAYLOAD[group].values():
            for plan in theme_plans.values():
                assert "paletteMix" in plan
                assert "colorization" not in plan
                assert "colorizationColor" not in plan


def test_dock_tint_palette_uses_theme_tokens_without_hardcoded_colors() -> None:
    contents = dock_tint_contents()

    assert "property var palette:" in contents
    tokens = set(re.findall(
        r"(?<![\w.])Theme\.([A-Za-z_][A-Za-z0-9_]*)",
        contents,
    ))
    expected = {
        "m3Background",
        "m3OverBackground",
        "m3Shadow",
        "m3Surface",
        "m3SurfaceBright",
        "m3SurfaceDim",
        "m3SurfaceContainer",
        "m3SurfaceContainerHigh",
        "m3SurfaceContainerHighest",
        "m3SurfaceContainerLow",
        "m3SurfaceContainerLowest",
        "m3Primary",
        "m3Secondary",
        "m3Tertiary",
        "m3Red",
        "m3LightRed",
        "m3Green",
        "m3LightGreen",
        "m3Blue",
        "m3LightBlue",
        "m3Yellow",
        "m3LightYellow",
        "m3Cyan",
        "m3LightCyan",
        "m3Magenta",
        "m3LightMagenta",
    }
    assert expected <= tokens
    assert len(expected) == 26

    palette = re.search(
        r"property var palette:\s*\[(.*?)\]\s*\n\s*readonly property int paletteSize",
        contents,
        re.S,
    )
    assert palette is not None
    palette_tokens = re.findall(
        r"Theme\.([A-Za-z_][A-Za-z0-9_]*)",
        palette.group(1),
    )
    assert palette_tokens == [
        "m3Background", "m3OverBackground", "m3Shadow",
        "m3Surface", "m3SurfaceBright", "m3SurfaceDim",
        "m3SurfaceContainer", "m3SurfaceContainerHigh",
        "m3SurfaceContainerHighest", "m3SurfaceContainerLow",
        "m3SurfaceContainerLowest", "m3Primary", "m3Secondary",
        "m3Tertiary", "m3Red", "m3LightRed", "m3Green",
        "m3LightGreen", "m3Blue", "m3LightBlue", "m3Yellow",
        "m3LightYellow", "m3Cyan", "m3LightCyan", "m3Magenta",
        "m3LightMagenta",
    ]

    # Sin colores hexadecimales fijos ni Qt.rgba con constantes.
    assert HEX_LITERAL.findall(contents) == []
    assert "Qt.rgba" not in contents
    # El slider acepta 0.2..1.0 y DockTint lo acota a ese rango.
    assert "Math.max(0.2, Math.min(1.0, value))" in contents


def test_dock_tint_uses_palette_shader_and_compiled_qsb() -> None:
    contents = dock_tint_contents()

    for path in (VERT_SHADER, FRAG_SHADER, VERT_QSB, FRAG_QSB):
        assert path.is_file(), f"falta {path}"
        assert path.stat().st_size > 0, f"{path} está vacío"
    assert VERT_SHADER.stat().st_size > 200
    assert FRAG_SHADER.stat().st_size > 500
    # Los .qsb se versionan ya compilados: el runtime no compila GLSL.
    assert VERT_QSB.stat().st_size > 1000
    assert FRAG_QSB.stat().st_size > 1000

    assert "ShaderEffect {" in contents
    assert "ShaderEffectSource {" in contents
    assert "hideSource: true" in contents
    assert "property Item sourceItem: null" in contents
    assert "property bool active: true" in contents
    assert "property real intensity: 1.0" in contents
    assert "property real sharpness: 20.0" in contents
    assert 'vertexShader: Qt.resolvedUrl("shaders/docktint.vert.qsb")' in contents
    assert 'fragmentShader: Qt.resolvedUrl("shaders/docktint.frag.qsb")' in contents
    assert "property var source: iconTextureSource" in contents
    assert "property var paletteTexture: paletteTextureSource" in contents
    # Textura Nx1 con una sola Canvas + ShaderEffectSource: un solo objeto
    # pinta los 26 píxeles de la paleta en vez de 26 Rectangle por icono. El
    # shader sigue muestreando celdas (i+0.5)/N, así que la proyección y los
    # estilos no cambian; sólo desaparecen los objetos por icono.
    assert "Canvas {" in contents
    assert "id: paletteSourceItem" in contents
    assert "renderTarget: Canvas.Image" in contents
    assert "renderStrategy: Canvas.Immediate" in contents
    assert "antialiasing: false" in contents
    assert "ctx.fillRect(i, 0, 1, 1)" in contents
    assert "root.cssColor(root.palette[i])" in contents
    assert "Repeater {" not in contents
    assert "Rectangle {" not in contents
    assert "model: root.palette" not in contents
    assert "id: paletteTextureSource" in contents
    assert "sourceItem: paletteSourceItem" in contents
    assert "width: Math.max(1, root.paletteSize)" in contents
    assert "height: 1" in contents
    # La Canvas se repinta a mano sólo al cambiar la paleta (sin binding
    # continuo) y conserva opacidad 0 + hideSource del patrón anterior.
    assert "function onPaletteChanged()" in contents
    assert "paletteSourceItem.requestPaint();" in contents
    assert "live: false" in contents
    assert "opacity: 0" in contents
    assert "hideSource: true" in contents
    # El ShaderEffect vive en un Component que sólo activa el Loader cuando
    # hay icono, paleta y recolor activo; apagado no se instancia.
    assert "Component {" in contents
    assert "Loader {" in contents
    assert "active: root.drawing" in contents
    normalized = compact(contents)
    assert (
        "readonlypropertybooldrawing:root.active&&root.visible"
        "&&root.sourceItem!==null&&root.paletteSize>0"
    ) in normalized
    assert "function onSourceChanged()" in contents
    assert "function onStatusChanged()" in contents
    assert "iconTextureSource.scheduleUpdate();" in contents


def test_dock_tint_shaders_implement_styles_and_preserve_alpha() -> None:
    vert = VERT_SHADER.read_text(encoding="utf-8")
    frag = FRAG_SHADER.read_text(encoding="utf-8")

    for shader in (vert, frag):
        assert "#version 440" in shader
        # Implementación original de Kabuto Shell: ya no deriva de AmBXST.
        assert "Kabuto Shell" in shader
        assert "GPL-3.0" in shader
        assert "AmBXST" not in shader
    assert "palette.vert" not in vert
    assert "palette.frag" not in frag

    assert "layout(location = 0) in vec4 qt_Vertex" in vert
    assert "layout(location = 1) in vec2 qt_MultiTexCoord0" in vert
    assert "layout(location = 0) out vec2 qt_TexCoord0" in vert
    assert "mat4 qt_Matrix" in vert
    for field in (
        "float paletteSize",
        "float intensity",
        "float sharpness",
        "float mode",
        "float contrastFloor",
        "float detail",
        "vec4 tintColor",
        "vec4 shadowColor",
        "vec4 highlightColor",
        "vec4 surfaceColor",
    ):
        assert field in vert

    assert "layout(binding = 1) uniform sampler2D source;" in frag
    assert "layout(binding = 2) uniform sampler2D paletteTexture;" in frag
    assert "layout(std140, binding = 0) uniform buf" in frag
    # Color en sRGB lineal/OKLab, paleta separada en neutros y acentos,
    # luminancia preservada y suelo de contraste contra la superficie.
    for token in (
        "srgbToLinear",
        "linearToOklab",
        "oklabToLinear",
        "neutralPalette",
        "accentAccum",
        "neutralAccum",
        "colorfulness",
        "rangeFloor",
        "rangeCeil",
        "applyContrastFloor",
        "ubuf.paletteSize",
        "ubuf.intensity",
        "ubuf.sharpness",
        "ubuf.mode",
        "ubuf.contrastFloor",
        "ubuf.detail",
        "ubuf.tintColor",
        "ubuf.shadowColor",
        "ubuf.highlightColor",
        "ubuf.surfaceColor",
    ):
        assert token in frag
    # Rutas de todos los estilos: tint, duotone, mono, glow y original.
    for mode in ("modeInt == 1", "modeInt == 2", "modeInt == 3",
                 "modeInt == 4", "modeInt == 5"):
        assert mode in frag
    # El alfa premultiplicado del icono se conserva en la salida.
    assert "vec4 tex = texture(source, qt_TexCoord0)" in frag
    assert "float alpha = tex.a" in frag
    assert "straight = clamp(tex.rgb / alpha" in frag
    assert "float outAlpha = alpha * ubuf.qt_Opacity" in frag
    assert "fragColor = vec4(finalSrgb * outAlpha, outAlpha)" in frag
    assert HEX_LITERAL.findall(vert) == []
    assert HEX_LITERAL.findall(frag) == []


def test_the_dock_app_applies_the_recolor_plan_reactively() -> None:
    contents = dock_app_contents()

    assert 'import "DockRecolor.js" as DockRecolor' in contents
    assert "property bool recolorEnabled: true" in contents
    assert "property real recolorStrength: 1.0" in contents
    assert 'property string recolorStyle: "auto"' in contents
    assert "readonly property string iconState:" in contents
    assert "readonly property var recolorTheme:" in contents
    normalized = compact(contents)
    assert (
        "readonlypropertyvarrecolorPlan:DockRecolor.plan("
        "root.iconState,root.recolorTheme,root.recolorEnabled,"
        "root.recolorStrength,root.recolorStyle)"
    ) in normalized
    assert "DockTint {" in contents

    # El estado pasa por todos los casos del algoritmo.
    for token in ("pressed", "hovered", "focused", "running", "idle"):
        assert f'"{token}"' in contents
    for prop in ("root.touchPressed", "hover.hovered", "root.focused", "root.running"):
        assert prop in contents

    # El tema se alimenta de tokens de Theme, incluido el tinte y la detección
    # de superficie clara, para reaccionar al estilo activo.
    for token in (
        "Theme.surface",
        "Theme.chip",
        "Theme.chipHover",
        "Theme.m3Primary",
        "Theme.m3OnSurface",
        "Theme.m3OnPrimary",
        "Theme.iconTint",
        "Theme.iconTintMuted",
        "Theme.iconTintHover",
        "Theme.glowColor",
        "Theme.lightSurface",
    ):
        assert token in contents


def test_the_dock_app_binds_palette_tint_and_multi_effect_only_for_finish() -> None:
    contents = dock_app_contents()

    expected_bindings = (
        "sourceItem: appIconImage",
        "active: root.tintActive",
        "intensity: root.recolorPlan.paletteMix",
        "style: root.recolorPlan.effectiveStyle",
        "mode: root.recolorPlan.mode",
        "tintColor: root.recolorPlan.tint",
        "shadowColor: root.recolorPlan.shadowColor",
        "highlightColor: root.recolorPlan.highlightColor",
        "surfaceColor: root.recolorPlan.surfaceColor",
        "contrastFloor: root.recolorPlan.contrastFloor",
        "detail: root.recolorPlan.detail",
        "brightness: root.recolorPlan.brightness",
        "contrast: root.recolorPlan.contrast",
        "saturation: root.recolorPlan.saturation",
        "shadowEnabled: root.recolorPlan.haloOpacity > 0.01",
        "shadowColor: root.recolorPlan.haloColor",
        "shadowOpacity: root.recolorPlan.haloOpacity",
        "shadowBlur: root.recolorPlan.haloBlur",
        "shadowHorizontalOffset: 0",
        "shadowVerticalOffset: 0",
    )
    for binding in expected_bindings:
        assert binding in contents

    # MultiEffect ya no coloriza el icono: el color sale de DockTint con la
    # paleta de Theme; MultiEffect sólo ajusta y pinta el halo.
    assert "colorization" not in contents
    assert "colorizationColor" not in contents
    assert "shadowColor: Theme.glowColor" not in contents


def test_the_recolor_layer_wraps_the_icon_image() -> None:
    """DockTint vive dentro de appIcon y el MultiEffect envuelve su salida.

    La Image conserva sourceSize 128 y no lleva layer.effect; la capa
    tintedIcon alinea DockTint con el icono y deja el MultiEffect sólo para
    ajustes/halo, sin colorización plana.
    """
    contents = dock_app_contents()
    start = contents.index("Item {\n        id: appIcon")
    block = contents[start : contents.index("\n    }", start)]

    assert "Image {" in block
    assert "id: appIconImage" in block
    assert "sourceSize.width: 128" in block
    assert "smooth: true" in block
    assert "mipmap: true" in block
    assert "DockTint {" in block
    assert "id: appTint" in block
    assert "sourceItem: appIconImage" in block
    assert "active: root.tintActive" in block
    assert "intensity: root.recolorPlan.paletteMix" in block
    # La capa vive en un Component tras un Loader gated por tintActive:
    # apagado/oculto ni se instancia (sin FBO ni shader vivos).
    assert "Component {" in block
    assert "id: tintedIconLoader" in block
    assert "active: root.tintActive" in block
    assert "sourceComponent: tintedIconComponent" in block
    assert "layer.enabled: true" in block
    assert "layer.effect: MultiEffect" in block
    assert "brightness: root.recolorPlan.brightness" in block
    assert "contrast: root.recolorPlan.contrast" in block
    assert "saturation: root.recolorPlan.saturation" in block
    assert "colorization" not in block


def test_the_dock_app_keeps_its_visual_and_touch_contracts() -> None:
    contents = dock_app_contents()

    # Contracto de tinte del tema (test_icon_tint/test_theme_tokens).
    assert (
        "readonly property color restingIconColor: "
        "hover.hovered ? Theme.iconTintHover : Theme.iconTintMuted"
    ) in contents
    assert "Theme.textDim" not in contents.split("readonly property color dotColor:")[0]

    # Interacciones y medidas que no deben cambiar.
    assert "implicitWidth: 44" in contents
    assert "implicitHeight: 44" in contents
    assert "id: appIcon" in contents
    assert "width: 29" in contents
    assert "height: 29" in contents
    assert "layer.enabled: true" in contents
    assert "hoverWobble" in contents
    assert "resetTilt" in contents
    assert "id: runningDot" in contents
    assert "visible: root.instanceCount > 1" in contents
    assert "onPressAndHold:" in contents
    assert "signal menuRequested(var anchorItem)" in contents
    assert "root.longPressHandled" in contents
    assert "root.touchPressed" in contents
    assert "function iconSourceFromCandidates()" in contents


def test_the_dock_app_can_disable_recolor_and_keeps_interactions() -> None:
    contents = dock_app_contents()

    # El interruptor llega como tercera entrada de plan(), la fuerza como
    # cuarta y el estilo como quinta.
    assert "property bool recolorEnabled: true" in contents
    assert "property real recolorStrength: 1.0" in contents
    assert 'property string recolorStyle: "auto"' in contents
    normalized = compact(contents)
    assert (
        "DockRecolor.plan(root.iconState,root.recolorTheme,"
        "root.recolorEnabled,root.recolorStrength,root.recolorStyle)"
    ) in normalized
    # Apagado: tintActive cae y el Loader de la capa tintada no instancia ni
    # la capa FBO ni DockTint/ShaderEffect; el plan queda neutro y el icono
    # original sigue visible sin shader ni halo.
    assert "readonly property bool tintActive: root.recolorEnabled && root.dockActive" in contents
    assert "active: root.tintActive" in contents
    assert contents.count("active: root.tintActive") == 2
    assert contents.count("visible: root.recolorEnabled") == 0
    assert "shadowEnabled: root.recolorPlan.haloOpacity > 0.01" in contents
    assert _disabled_plan("perla", "idle")["paletteMix"] == 0
    assert _disabled_plan("perla", "idle")["haloOpacity"] == 0
    assert _disabled_plan("mambaNegra", "hovered")["paletteMix"] == 0
    assert _disabled_plan("mambaNegra", "hovered")["haloOpacity"] == 0
    # Hover, wobble, arrastre, pulsación y punto de app abierta siguen igual.
    for token in (
        "hoverWobble",
        "resetTilt",
        "root.dragDeltaX",
        "root.dragDeltaY",
        "onPressAndHold:",
        "onClicked: function(mouse)",
        "id: runningDot",
        "visible: root.running",
        "opacity: root.dragging ? 0.86 : 1",
    ):
        assert token in contents


def test_theme_tokens_used_by_dock_app_exist_in_theme() -> None:
    theme_contents = THEME.read_text(encoding="utf-8")
    declared = set(re.findall(
        r"^\s*(?:readonly\s+)?property\s+\w+\s+([A-Za-z_][A-Za-z0-9_]*)\s*:",
        theme_contents,
        re.MULTILINE,
    ))
    used = set(re.findall(
        r"(?<![\w.])Theme\.([A-Za-z_][A-Za-z0-9_]*)",
        dock_app_contents() + "\n" + dock_tint_contents(),
    ))

    assert used
    assert used - declared == set()


def test_strength_scales_palette_mix_and_clamps_to_safe_range() -> None:
    strength = PAYLOAD["strengthPlans"]
    normalized = strength["normalized"]

    assert normalized == {
        "missing": 1.0,
        "empty": 1.0,
        "low": 0.2,
        "high": 1.0,
        "invalid": 1.0,
        "half": 0.5,
    }
    assert 0.2 <= strength["low"]["paletteMix"] < strength["mid"]["paletteMix"]
    assert strength["mid"]["paletteMix"] < strength["full"]["paletteMix"] <= 0.85
    assert strength["full"]["paletteMix"] == _plan("perla", "idle")["paletteMix"]
    # Valores fuera de rango o inválidos no rompen el plan.
    assert strength["invalid"] == strength["full"]
    assert strength["belowRange"] == strength["low"]
    assert strength["aboveRange"] == strength["full"]
    assert "normalizeStrength" in (
        REPOSITORY_ROOT / "modules" / "dock" / "DockRecolor.js"
    ).read_text(encoding="utf-8")


def test_palette_tint_is_visible_at_rest_and_uses_accent() -> None:
    for theme in LIGHT_THEMES + DARK_THEMES:
        idle = _plan(theme, "idle")
        running = _plan(theme, "running")
        primary = PAYLOAD["themes"][theme]["primary"].lower()

        # El reposo ya no es casi invisible: se nota la paleta activa.
        assert idle["paletteMix"] >= 0.45
        assert running["paletteMix"] >= 0.55
        # El tinte de reposo sale del acento (mezclado con la superficie),
        # no de una tinta gris sin relación con la paleta.
        assert idle["tint"] != "#808080"
        assert PAYLOAD["contrastFromOutput"][theme]["idle"] >= idle["minContrast"]
        if theme in DARK_THEMES:
            # En oscuro el halo de foco sigue siendo el acento exacto.
            assert _plan(theme, "focused")["haloColor"] == primary


def test_style_catalog_and_normalizer_are_exported_and_deterministic() -> None:
    styles = PAYLOAD["styles"]

    assert styles["constants"] == [
        "auto",
        "tint",
        "duotone",
        "mono",
        "glow",
        "original",
    ]
    assert styles["modes"] == STYLE_MODES
    assert styles["normalized"] == {
        "missing": "auto",
        "empty": "auto",
        "auto": "auto",
        "tint": "tint",
        "projection": "tint",
        "duotone": "duotone",
        "mono": "mono",
        "glow": "glow",
        "original": "original",
        "unknown": "auto",
        "nullValue": "auto",
        "number": "auto",
        "object": "duotone",
    }
    exports = RECOLOR_JS.read_text(encoding="utf-8")
    for name in (
        "STYLES",
        "normalizeStyle",
        "paletteProjection",
        "duotonePlan",
        "monoPlan",
    ):
        assert name in exports


def test_auto_style_uses_improved_tint_and_glow_on_hover() -> None:
    for theme in THEMES:
        for state in STATES:
            default_plan = _plan(theme, state)
            tint_plan = _style_plan("tint", theme, state)

            assert default_plan["style"] == "auto"
            assert tint_plan["style"] == "tint"
            assert tint_plan["effectiveStyle"] == "tint"
            if state == "hovered":
                assert default_plan["effectiveStyle"] == "glow"
                assert default_plan["mode"] == STYLE_MODES["glow"]
            else:
                assert default_plan["effectiveStyle"] == "tint"
                assert default_plan["mode"] == STYLE_MODES["tint"]
                for key in (
                    "paletteMix",
                    "tint",
                    "tintContrast",
                    "brightness",
                    "contrast",
                    "saturation",
                    "haloColor",
                    "haloOpacity",
                    "haloBlur",
                    "minContrast",
                    "surfaceMix",
                ):
                    assert default_plan[key] == tint_plan[key], (theme, state, key)

    fallbacks = PAYLOAD["styles"]["fallbacks"]
    default_idle = _plan("perla", "idle")
    default_focused = _plan("perla", "focused")
    assert fallbacks["invalid"] == fallbacks["explicitAuto"] == default_idle
    assert fallbacks["undefinedStyle"] == default_idle
    assert fallbacks["invalidObject"] == default_focused
    assert fallbacks["objectStyle"] == fallbacks["explicitDuotone"]


@pytest.mark.parametrize("style", STYLES)
@pytest.mark.parametrize("theme", THEMES)
@pytest.mark.parametrize("state", STATES)
def test_every_style_plan_stays_inside_safe_ranges_and_contrast(
    style: str, theme: str, state: str
) -> None:
    plan = _style_plan(style, theme, state)
    contrasts = _style_contrast(style, theme, state)

    assert plan["enabled"] is True
    assert plan["state"] == state
    assert plan["lightSurface"] is (theme in LIGHT_THEMES)
    assert plan["style"] == style
    assert plan["effectiveStyle"] == style
    assert plan["mode"] == STYLE_MODES[style]
    _assert_finite_numbers(plan)
    assert "colorization" not in plan
    assert "colorizationColor" not in plan
    if style == "original":
        assert plan["paletteMix"] == 0
    else:
        assert 0.2 <= plan["paletteMix"] <= 0.85
    assert -0.12 <= plan["brightness"] <= 0.15
    assert 0.0 <= plan["contrast"] <= 0.25
    assert -0.20 <= plan["saturation"] <= 0.25
    assert 0.0 <= plan["haloOpacity"] <= 0.80
    assert 0.0 <= plan["haloBlur"] <= 1.0
    assert HEX_COLOR.match(plan["tint"])
    assert HEX_COLOR.match(plan["haloColor"])
    assert HEX_COLOR.match(plan["shadowColor"])
    assert HEX_COLOR.match(plan["highlightColor"])
    assert HEX_COLOR.match(plan["surfaceColor"])
    assert plan["surfaceColor"] == PAYLOAD["themes"][theme]["surface"].lower()
    assert 0.0 <= plan["surfaceMix"] <= 0.25
    assert 0.0 <= plan["detail"] <= 1.0
    assert plan["contrastFloor"] == plan["minContrast"]
    assert 3.0 <= plan["minContrast"] <= 3.5
    # Todos los colores representativos mantienen contraste contra la
    # superficie, también los extremos de duotono/mono.
    assert contrasts["tint"] >= plan["minContrast"]
    assert contrasts["halo"] >= 2.5
    assert contrasts["shadow"] >= plan["minContrast"]
    assert contrasts["highlight"] >= plan["minContrast"]
    if plan["lightSurface"]:
        assert plan["brightness"] >= -0.06
    assert (
        PAYLOAD["styles"]["repeatPlans"][style][theme]
        == _style_plan(style, theme, "focused")
    )


@pytest.mark.parametrize("theme", THEMES)
@pytest.mark.parametrize("state", STATES)
def test_duotone_mono_glow_and_original_keep_their_semantics(
    theme: str, state: str
) -> None:
    duo = _style_plan("duotone", theme, state)
    mono = _style_plan("mono", theme, state)
    glow = _style_plan("glow", theme, state)
    orig = _style_plan("original", theme, state)
    duo_contrast = _style_contrast("duotone", theme, state)
    mono_contrast = _style_contrast("mono", theme, state)
    glow_contrast = _style_contrast("glow", theme, state)

    # Duotono: dos tonos distintos, sin desaturar después el resultado.
    assert duo["saturation"] == 0
    assert duo["paletteMix"] > 0
    assert duo["tint"] == duo["highlightColor"]
    assert duo["shadowColor"] != duo["highlightColor"]
    assert duo_contrast["shadow"] >= duo["minContrast"]
    assert duo_contrast["highlight"] >= duo["minContrast"]

    # Monocromo: grafito/tinta con contraste por luminancia y detalle.
    assert -0.20 <= mono["saturation"] < 0
    assert mono["paletteMix"] >= 0.5
    assert mono["tint"] == mono["highlightColor"]
    assert mono["shadowColor"] != mono["highlightColor"]
    assert max(
        mono_contrast["shadow"], mono_contrast["highlight"]
    ) >= 4.5

    # Brillo: tinte suave + halo fuerte de acento, también en reposo.
    assert 0.2 <= glow["paletteMix"] <= 0.30
    assert glow["saturation"] >= 0
    assert glow["haloOpacity"] >= 0.30
    assert glow["haloBlur"] >= 0.70
    assert glow_contrast["halo"] >= 2.5
    assert glow["haloOpacity"] > orig["haloOpacity"]

    # Original: sin teñir ni ajustes; halo opcional por estado.
    assert orig["paletteMix"] == 0
    assert orig["brightness"] == 0
    assert orig["contrast"] == 0
    assert orig["saturation"] == 0
    assert orig["mode"] == STYLE_MODES["original"]
    if state == "idle":
        assert orig["haloOpacity"] == 0
    else:
        assert orig["haloOpacity"] > 0
    if theme in LIGHT_THEMES:
        assert orig["minContrast"] >= 3.0


def test_disabled_plan_with_every_style_is_neutral_and_keeps_metadata() -> None:
    for style in STYLES:
        plan = PAYLOAD["styles"]["disabledPlans"][style]

        assert plan["enabled"] is False
        assert plan["style"] == style
        assert plan["effectiveStyle"] == style
        assert plan["mode"] == STYLE_MODES[style]
        _assert_finite_numbers(plan)
        assert plan["paletteMix"] == 0
        assert plan["brightness"] == 0
        assert plan["contrast"] == 0
        assert plan["saturation"] == 0
        assert plan["haloOpacity"] == 0
        assert plan["haloBlur"] == 0
        assert plan["surfaceMix"] == 0
        assert plan["detail"] == 0
        assert plan["minContrast"] == 0
        assert plan["contrastFloor"] == 1
        for key in ("tint", "haloColor", "shadowColor", "highlightColor",
                    "surfaceColor"):
            assert HEX_COLOR.match(plan[key])


def test_style_strength_scales_mix_and_original_ignores_it() -> None:
    strength = PAYLOAD["styles"]["strengthPlans"]

    assert (
        0.2
        <= strength["duotoneLow"]["paletteMix"]
        < strength["duotoneMid"]["paletteMix"]
        < strength["duotoneFull"]["paletteMix"]
        <= 0.85
    )
    assert (
        0.2
        <= strength["glowLow"]["paletteMix"]
        < strength["glowFull"]["paletteMix"]
        <= 0.30
    )
    # La fuerza escala la mezcla de paleta, no el halo del estado.
    assert strength["glowFull"]["haloOpacity"] == strength["glowLow"]["haloOpacity"]
    assert strength["duotoneFull"] == _style_plan("duotone", "perla", "idle")
    assert strength["glowFull"] == _style_plan("glow", "perla", "focused")
    assert strength["originalLow"] == strength["originalFull"]
    assert strength["originalLow"]["paletteMix"] == 0
    assert strength["originalLow"]["haloOpacity"] == 0


def test_duotone_and_mono_plans_are_distinct_contrast_safe_and_deterministic() -> None:
    styles = PAYLOAD["styles"]
    themes = PAYLOAD["themes"]

    for theme in THEMES:
        duo = styles["duotonePlans"][theme]
        mono = styles["monoPlans"][theme]
        for plan in (duo, mono):
            assert HEX_COLOR.match(plan["shadowColor"])
            assert HEX_COLOR.match(plan["highlightColor"])
            assert HEX_COLOR.match(plan["surfaceColor"])
            assert HEX_COLOR.match(plan["tint"])
            assert plan["surfaceColor"] == themes[theme]["surface"].lower()
            assert plan["shadowColor"] != plan["highlightColor"]
            assert plan["shadowLuminance"] < plan["highlightLuminance"]
            assert plan["shadowContrast"] >= plan["contrastFloor"]
            assert plan["highlightContrast"] >= plan["contrastFloor"]
            assert plan["contrastFloor"] == pytest.approx(3.3)
            assert plan["lightSurface"] is (theme in LIGHT_THEMES)
        assert duo["tint"] == duo["highlightColor"]
        assert mono["tint"] == mono["highlightColor"]
        assert mono["inkColor"] in (mono["shadowColor"], mono["highlightColor"])
    assert styles["duotoneRepeat"] == styles["duotonePlans"]["perla"]
    assert styles["monoRepeat"] == styles["monoPlans"]["material"]


def test_oklab_and_linear_helpers_are_consistent() -> None:
    math = PAYLOAD["colorMath"]

    assert math["oklab"]["grayChroma"] < 0.01
    assert math["oklab"]["colorChroma"] > 0.08
    assert math["oklab"]["roundTrip"] == "#6750a4"
    assert math["oklab"]["linearBlack"] == {
        "r": 0,
        "g": 0,
        "b": 0,
        "a": 1,
    }
    for channel in ("r", "g", "b"):
        assert math["oklab"]["linearWhite"][channel] == pytest.approx(1)


def test_palette_projection_separates_accents_and_preserves_contrast() -> None:
    styles = PAYLOAD["styles"]
    projection = styles["projection"]

    for theme_cases in projection.values():
        for result in theme_cases.values():
            for key in ("input", "color", "projected", "paletteColor"):
                assert HEX_COLOR.match(result[key]), key
            for key in (
                "luminance",
                "projectedLuminance",
                "colorLuminance",
                "contrast",
                "minContrast",
                "accentShare",
                "neutralShare",
                "chroma",
                "paletteSize",
            ):
                value = result[key]
                assert isinstance(value, (int, float))
                assert math.isfinite(value)
            assert result["minContrast"] == pytest.approx(3.2)
            assert result["contrast"] >= 3.2
            assert result["accentShare"] + result["neutralShare"] == pytest.approx(1.0)
            assert result["paletteSize"] >= 4

    # Los colores vivos eligen el grupo de acentos y no caen en un fondo
    # oscuro/neutro aunque su luminancia sea alta.
    for theme_id in ("perla", "material", "black"):
        for color_id in ("red", "yellow", "blue"):
            result = projection[theme_id][color_id]
            assert result["accentShare"] > 0.5, (theme_id, color_id)
            assert result["colorLuminance"] > 0.10, (theme_id, color_id)

    # En oscuro un color apagado se eleva hasta el suelo de contraste; en
    # claro un blanco lavado se separa del papel.
    dark_red = projection["material"]["red"]
    assert dark_red["colorLuminance"] > dark_red["luminance"]
    dark_dark = projection["material"]["dark"]
    assert dark_dark["colorLuminance"] > dark_dark["luminance"]
    white_light = projection["perla"]["white"]
    assert white_light["colorLuminance"] < white_light["luminance"]
    assert projection["perla"]["dark"]["neutralShare"] > (
        projection["perla"]["dark"]["accentShare"]
    )
    assert projection["material"]["dark"]["neutralShare"] > 0.5

    # Determinismo y equivalencia entre hex y componentes QML.
    assert styles["projectionRepeat"] == projection["material"]["red"]
    assert styles["projectionQml"] == styles["projectionHex"]

    invalid = styles["projectionInvalid"]
    assert HEX_COLOR.match(invalid["color"])
    assert invalid["paletteSize"] >= 1
    assert invalid["contrast"] >= invalid["minContrast"]
    for key in ("luminance", "colorLuminance", "accentShare", "neutralShare"):
        assert math.isfinite(invalid[key])
    # El alfa de entrada se conserva al proyectar.
    alpha_result = styles["projectionAlpha"]
    assert alpha_result["alpha"] == pytest.approx(0x80 / 255, abs=0.001)
    assert projection["material"]["red"]["alpha"] == 1


def test_dock_tint_exposes_style_and_plan_colors_to_the_shader() -> None:
    contents = dock_tint_contents()

    for declaration in (
        "property string style:",
        "property int mode:",
        "property color shadowColor: Theme.",
        "property color highlightColor: Theme.",
        "property color tintColor: Theme.",
        "property color surfaceColor: Theme.",
        "property real contrastFloor:",
        "property real detail:",
        "property real mode: root.boundedMode",
        "property color tintColor: root.tintColor",
        "property color shadowColor: root.shadowColor",
        "property color highlightColor: root.highlightColor",
        "property color surfaceColor: root.surfaceColor",
        "property real contrastFloor: root.boundedContrastFloor",
        "property real detail: root.boundedDetail",
    ):
        assert declaration in contents, declaration
    assert HEX_LITERAL.findall(contents) == []
    assert "Qt.rgba" not in contents
    # Sigue sin instanciar shader si está apagado y refresca la textura sin
    # parpadeos al cambiar de estado o de estilo.
    assert "active: root.drawing" in contents
    assert "function onDrawingChanged()" in contents
