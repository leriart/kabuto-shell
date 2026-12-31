"""Roles privados de perfiles fijos al usar la paleta activa o del fondo.

Los perfiles con paleta propia usan nombres de rol internos (neonPanel,
gruvboxCream, aquaFocusTop, panel de ReCore, brutalistInk...). En modo
"active"/"wallpaper" deben traducirse a roles M3 de la paleta base para que
superficies, selectores y controles mantengan el color del tema en lugar de
caer al surface oscuro (negro).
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
STYLE_LOADER = REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
HEX = re.compile(r"^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _run(script: str) -> dict:
    script = script.replace(
        "__MODULE__", json.dumps(str(STYLE_PROFILES))
    ).replace("__LOADER__", json.dumps(str(STYLE_LOADER)))
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True, text=True, timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_private_roles_map_to_m3_roles_outside_profile_mode() -> None:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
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
function active(id) {
    return Object.assign({}, S.profile(id), { paletteMode: "active" });
}
const full = S.resolvePalette(S.profile("kabuto"), dark);
const cases = {
    full,
    neonCyan: S.resolveColor("neonCyan", full, active("neon")),
    neonMagenta: S.resolveColor("neonMagenta", full, active("neon")),
    neonPanel: S.resolveColor("neonPanel", full, active("neon")),
    neonInk: S.resolveColor("neonInk", full, active("neon")),
    gruvboxYellow: S.resolveColor("gruvboxYellow", full, active("gruvbox")),
    gruvboxCream: S.resolveColor("gruvboxCream", full, active("gruvbox")),
    aquaFocusTop: S.resolveColor("aquaFocusTop", full, active("frutiger-aqua")),
    aquaPrimaryTop: S.resolveColor("aquaPrimaryTop", full, active("frutiger-aqua")),
    brutalistInk: S.resolveColor("brutalistInk", full, active("brutalist")),
    brutalistYellow: S.resolveColor("brutalistYellow", full, active("brutalist")),
    goldInk: S.resolveColor("goldInk", full, active("lithic")),
    onGold: S.resolveColor("onGold", full, active("lithic")),
    recorePanel: S.resolveColor("panel", full, active("recore")),
    recoreAccent: S.resolveColor("accent", full, active("recore")),
    recoreText: S.resolveColor("text", full, active("recore")),
    recoreLine: S.resolveColor("line", full, active("recore")),
    auroraTeal: S.resolveColor("auroraTeal", full, active("aurora")),
    tokyoCyan: S.resolveColor("tokyoCyan", full, active("tokyo-night")),
    nordFrost: S.resolveColor("nordFrost", full, active("nord")),
    // En modo profile mandan los colores propios de fábrica.
    neonCyanProfile: S.resolveColor("neonCyan", dark, "neon"),
    recorePanelProfile: S.resolveColor("panel", dark, "recore")
};
process.stdout.write(JSON.stringify(cases));
"""
    data = _run(script)
    full = data["full"]
    assert data["neonCyan"] == full["primary"]
    assert data["neonMagenta"] == full["tertiary"]
    assert data["neonPanel"] == full["surfaceContainer"]
    assert data["neonInk"] == full["fgPrimary"]
    assert data["gruvboxYellow"] == full["primary"]
    assert data["gruvboxCream"] == full["fgSurface"]
    assert data["aquaFocusTop"] == full["surfaceContainerHigh"]
    assert data["aquaPrimaryTop"] == full["primary"]
    assert data["brutalistInk"] == full["fgSurface"]
    assert data["brutalistYellow"] == full["primaryContainer"]
    assert data["goldInk"] == full["primary"]
    assert data["onGold"] == full["fgPrimary"]
    assert data["recorePanel"] == full["surfaceContainer"]
    assert data["recoreAccent"] == full["primary"]
    assert data["recoreText"] == full["fgSurface"]
    assert data["recoreLine"] == full["outlineVariant"]
    assert data["auroraTeal"] == full["primary"]
    assert data["tokyoCyan"] == full["primary"]
    assert data["nordFrost"] == full["primary"]
    assert data["neonCyanProfile"] == "#35f2ff"
    assert data["recorePanelProfile"] == "#0e100c"


def test_no_fixed_profile_surfaces_fall_to_black_with_light_or_dark_palette() -> None:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const bases = {
    dark: {
        surface: "#141218", surfaceContainerLowest: "#0f0d13",
        surfaceContainerLow: "#1d1b20", surfaceContainer: "#211f26",
        surfaceContainerHigh: "#2b2930", surfaceContainerHighest: "#36343b",
        fgSurface: "#e6e0e9", fgSurfaceVariant: "#cac4d0",
        outline: "#938f99", outlineVariant: "#49454f",
        primary: "#d0bcff", fgPrimary: "#381e72",
        secondary: "#ccc2dc", tertiary: "#efb8c8",
        error: "#f2b8b5", errorContainer: "#8c1d18",
        fgErrorContainer: "#f9dedc"
    },
    light: {
        surface: "#fdf8f3", surfaceContainerLowest: "#ffffff",
        surfaceContainerLow: "#faf3eb", surfaceContainer: "#f4ede4",
        surfaceContainerHigh: "#ede5db", surfaceContainerHighest: "#e5dcd1",
        fgSurface: "#1e1a16", fgSurfaceVariant: "#4d453d",
        outline: "#7f766d", outlineVariant: "#d0c5b9",
        primary: "#7a5900", fgPrimary: "#ffffff",
        secondary: "#6b5f2d", tertiary: "#4a6549",
        error: "#ba1a1a", errorContainer: "#ffdad6",
        fgErrorContainer: "#410002"
    }
};
const out = {};
for (const id of S.ids()) {
    const p = S.profile(id);
    if (!p.colors) continue;
    out[id] = {};
    for (const [name, base] of [["dark", bases.dark], ["light", bases.light]]) {
        const active = Object.assign({}, p, { paletteMode: "active" });
        const surf = S.resolveSurfaces(active, base);
        const colors = [];
        for (const variant of Object.values(surf)) {
            for (const stop of (variant.stops || [])) colors.push(stop.color);
            if (variant.halftone) {
                colors.push(variant.halftone.dotColor);
                colors.push(variant.halftone.backgroundColor);
            }
            colors.push(variant.border.color);
        }
        out[id][name] = {
            colors,
            primary: surf.primary.stops[0].color,
            bg: surf.bg.stops[0].color,
            popup: surf.popup.stops[0].color,
            focus: surf.focus.stops[0].color,
            chip: surf.chip.stops[0].color,
            internalbg: surf.internalbg.stops[0].color
        };
    }
}
process.stdout.write(JSON.stringify(out));
"""
    data = _run(script)
    assert len(data) == 24
    for profile_id, modes in data.items():
        for mode, surfaces in modes.items():
            label = f"{profile_id}.{mode}"
            for color in surfaces["colors"]:
                assert HEX.match(color), f"{label}: color inválido {color}"
                assert color.lower() != "#000000", (
                    f"{label}: superficie negra pura (fallback roto)"
                )
            # El selector principal usa el acento de la paleta, no el surface
            # oscuro de relleno.
            assert surfaces["primary"].lower() != surfaces["bg"].lower(), label
            assert surfaces["primary"].lower() != "#29272d", label
            assert surfaces["focus"].lower() != "#000000", label
            assert surfaces["popup"].lower() != "#000000", label
            assert surfaces["chip"].lower() != "#000000", label
            assert surfaces["internalbg"].lower() != "#000000", label


def test_theme_hero_tint_and_profile_roles_are_mapped() -> None:
    theme = (THEME).read_text(encoding="utf-8")
    assert "StyleProfiles.resolveColor(" in theme
    assert "media.tintColor, theme.m3Colors, theme.styleProfile" in theme
