"""Rayos (lightning): el estilo añadido desde Caparazón al motor de Kabuto."""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
ENGINE = REPOSITORY_ROOT / "modules" / "music" / "visualizer"
LIGHTNING = ENGINE / "LightningField.qml"
VIEW = ENGINE / "VisualizerView.qml"
CATALOG = ENGINE / "lib" / "viz.js"
QMLLDIR = ENGINE / "qmldir"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_lightning_field_is_theme_driven_and_has_no_fixed_hex_colors() -> None:
    contents_text = contents(LIGHTNING)

    assert "Canvas {" in contents_text
    assert "ctx.clearRect" in contents_text
    assert "function css(color, alpha)" in contents_text
    assert "root.css(cLow" in contents_text
    assert "root.css(cMid" in contents_text
    assert "root.css(cHigh" in contents_text
    assert 'import "../../../theme"' in contents_text
    assert "QtQuick.Controls" not in contents_text
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents_text)
    assert "deriveLow" not in contents_text
    # H5: halo+núcleo con doble trazo, nunca sombra difusa por frame.
    assert "shadowBlur" not in contents_text
    assert "shadowColor" not in contents_text
    assert "ctx.lineWidth = 6;" in contents_text
    assert "ctx.lineWidth = bars > 60 ? 5 : 6.5;" in contents_text
    assert "ctx.globalAlpha = 0.4;" in contents_text


def test_lightning_is_in_the_catalog_and_has_no_irrelevant_controls() -> None:
    catalog = contents(CATALOG)

    assert '{ key: "lightning", label: "Rayos", kind: "lightning"' in catalog
    assert "function isLightning(key)" in catalog
    assert "isLightning," in catalog
    # Rayos no es polar, no usa el shader SDF ni el campo aura.
    assert "id !== \"lightning\"" in catalog


def test_visualizer_view_routes_lightning_to_its_own_field() -> None:
    view = contents(VIEW)
    qmldir = contents(QMLLDIR)

    assert "LightningField 1.0 LightningField.qml" in qmldir
    assert "readonly property bool lightning: root.style === \"lightning\"" in view
    assert "visible: root.active && root.visible && !root.aura && !root.lightning" in view
    assert "LightningField {" in view
    assert "colorLow: root.toColor(root.ramp[0])" in view
    assert "colorMid: root.toColor(root.ramp[3])" in view
    assert "colorHigh: root.toColor(root.ramp[7])" in view
    assert "intensity: root.cfg ? root.cfg.bloom : 0.7" in view
