"""Recoloreado de los iconos del dock.

La lógica pura vive en ``modules/dock/DockRecolor.js`` y se ejecuta con node
para comprobar el plan que recibe MultiEffect: colorización fraccional,
ajustes de brillo/contraste/saturación, contraste mínimo del tinte y halo de
acento. Además se revisa estáticamente que ``DockApp.qml`` aplique ese plan de
forma reactiva y sin volver a convertir los iconos en siluetas planas.
"""

from __future__ import annotations

import json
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
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"

HEX_COLOR = re.compile(r"^#[0-9a-f]{6}$")
LIGHT_THEMES = ("perla", "ghost")
DARK_THEMES = ("mambaNegra", "oled", "material")
STATES = ("idle", "running", "focused", "hovered", "pressed")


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

    assert plan["state"] == state
    assert plan["colorization"] > 0.0
    assert plan["colorization"] < 0.60
    assert -0.15 <= plan["brightness"] <= 0.15
    assert 0.0 <= plan["contrast"] <= 0.25
    assert -0.25 <= plan["saturation"] <= 0.25
    assert 0.0 <= plan["haloOpacity"] <= 0.85
    assert 0.0 <= plan["haloBlur"] <= 1.0
    assert HEX_COLOR.match(plan["colorizationColor"])
    assert plan["tint"] == plan["colorizationColor"]
    assert HEX_COLOR.match(plan["haloColor"])
    assert 0.0 <= plan["surfaceMix"] <= 0.25


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
def test_idle_preserves_icon_identity_instead_of_a_flat_silhouette(theme: str) -> None:
    idle = _plan(theme, "idle")
    running = _plan(theme, "running")
    focused = _plan(theme, "focused")

    # Idle: colorización moderada/baja, nunca total.
    assert 0.05 <= idle["colorization"] <= 0.30
    # Los estados activos suben el acento sin llegar a bloques planos.
    assert idle["colorization"] < running["colorization"] < focused["colorization"]
    assert focused["colorization"] <= 0.55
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
    assert 0.0 < hovered["colorization"] < idle["colorization"]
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
        assert plan["colorization"] <= 0.55
        # Contraste mínimo del tinte contra la superficie clara.
        assert ratio >= 3.0
        assert ratio >= plan["minContrast"]
        assert plan["tintContrast"] >= plan["minContrast"]

    idle = _plan(theme, "idle")
    hovered = _plan(theme, "hovered")
    focused = _plan(theme, "focused")
    running = _plan(theme, "running")

    assert hovered["brightness"] > idle["brightness"]
    assert hovered["colorization"] < idle["colorization"]
    assert focused["brightness"] > idle["brightness"]
    assert running["haloOpacity"] > 0.0
    assert focused["haloOpacity"] > running["haloOpacity"]


@pytest.mark.parametrize("theme", LIGHT_THEMES + DARK_THEMES)
def test_focus_has_accent_halo_and_hover_is_the_brightest_feedback(theme: str) -> None:
    focused = _plan(theme, "focused")
    hovered = _plan(theme, "hovered")
    running = _plan(theme, "running")

    assert focused["colorization"] > running["colorization"]
    assert focused["haloOpacity"] > running["haloOpacity"] > 0.0
    assert focused["haloBlur"] >= running["haloBlur"]
    # El halo usa el acento (glowColor) o un tono cercano con contraste.
    assert focused["haloColor"] == PAYLOAD["themes"][theme]["primary"].lower()
    assert hovered["haloOpacity"] >= running["haloOpacity"]


def test_plans_are_deterministic_and_accept_qml_color_components() -> None:
    assert PAYLOAD["plans"] == PAYLOAD["repeatPlans"]
    assert PAYLOAD["qmlObjectPlan"] == PAYLOAD["hexPlan"]


def test_missing_or_invalid_inputs_fall_back_to_a_valid_plan() -> None:
    fallbacks = PAYLOAD["fallbacks"]
    perla_idle = _plan("perla", "idle")

    for key in ("emptyThemeIdle", "undefinedThemeRunning", "invalidState",
                "invalidColors", "missingTokens"):
        plan = fallbacks[key]
        assert HEX_COLOR.match(plan["colorizationColor"])
        assert 0.0 < plan["colorization"] < 0.60
        assert 0.0 <= plan["haloOpacity"] <= 0.85

    assert fallbacks["invalidState"]["state"] == "idle"
    assert fallbacks["invalidState"] == perla_idle
    assert fallbacks["missingTokens"]["lightSurface"] is True


def dock_app_contents() -> str:
    return DOCK_APP.read_text(encoding="utf-8")


def test_the_recolor_module_is_pure_and_node_testable() -> None:
    contents = RECOLOR_JS.read_text(encoding="utf-8")

    assert "module.exports" in contents
    assert "Qt." not in contents
    assert "Math.random" not in contents
    assert "new Date" not in contents
    # Sin dependencias externas: sólo lógica y aritmética.
    assert "require(" not in contents


def test_the_dock_app_applies_the_recolor_plan_reactively() -> None:
    contents = dock_app_contents()

    assert 'import "DockRecolor.js" as DockRecolor' in contents
    assert "readonly property string iconState:" in contents
    assert "readonly property var recolorTheme:" in contents
    assert "readonly property var recolorPlan: DockRecolor.plan(" in contents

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


def test_the_dock_app_binds_every_multi_effect_parameter_to_the_plan() -> None:
    contents = dock_app_contents()

    expected_bindings = (
        "colorization: root.recolorPlan.colorization",
        "colorizationColor: root.recolorPlan.colorizationColor",
        "brightness: root.recolorPlan.brightness",
        "contrast: root.recolorPlan.contrast",
        "saturation: root.recolorPlan.saturation",
        "shadowColor: root.recolorPlan.haloColor",
        "shadowOpacity: root.recolorPlan.haloOpacity",
        "shadowBlur: root.recolorPlan.haloBlur",
        "shadowHorizontalOffset: 0",
        "shadowVerticalOffset: 0",
    )
    for binding in expected_bindings:
        assert binding in contents

    # Ya no se convierte el icono en una silueta plana.
    assert "colorization: 1.0" not in contents
    assert "colorizationColor: root.iconColor" not in contents
    assert "shadowColor: Theme.glowColor" not in contents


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
    assert "implicitSize: 24" in contents
    assert "hoverWobble" in contents
    assert "resetTilt" in contents
    assert "id: runningDot" in contents
    assert "visible: root.instanceCount > 1" in contents
    assert "onPressAndHold:" in contents
    assert "signal menuRequested(var anchorItem)" in contents
    assert "root.longPressHandled" in contents
    assert "root.touchPressed" in contents
    assert "function iconSourceFromCandidates()" in contents


def test_theme_tokens_used_by_dock_app_exist_in_theme() -> None:
    theme_contents = THEME.read_text(encoding="utf-8")
    declared = set(re.findall(
        r"^\s*(?:readonly\s+)?property\s+\w+\s+([A-Za-z_][A-Za-z0-9_]*)\s*:",
        theme_contents,
        re.MULTILINE,
    ))
    used = set(re.findall(
        r"(?<![\w.])Theme\.([A-Za-z_][A-Za-z0-9_]*)",
        dock_app_contents(),
    ))

    assert used
    assert used - declared == set()
