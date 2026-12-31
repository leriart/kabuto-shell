"""Modos de encaje del fondo y rotación sólo de favoritas.

La lógica pura vive en ``modules/wallpaper/WallpaperLogic.js`` y se ejecuta
con node. Los contratos QML comprueban que el panel expone el desplegable de
encaje y el interruptor de favoritas, y que la capa aplica el encaje a todas
las imágenes/GIF y a los vídeos sin recargar el medio.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path
from typing import cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LOGIC = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLogic.js"
LAYER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml"
PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_fill_mode_helpers_with_node() -> None:
    script = f"""
const L = require({json.dumps(str(LOGIC))});
const modes = L.fillModes();
modes.push("mutado");
const out = {{
    exported: Array.isArray(L.FILL_MODES)
        ? L.FILL_MODES.slice() : null,
    modes: L.fillModes(),
    aliases: {{
        cover: L.normalizeFillMode("cover"),
        preserveCrop: L.normalizeFillMode("PreserveAspectCrop"),
        contain: L.normalizeFillMode("contain"),
        preserveFit: L.normalizeFillMode("preserve_aspect_fit"),
        fill: L.normalizeFillMode("fill"),
        scale: L.normalizeFillMode("scale"),
        repeat: L.normalizeFillMode("repeat"),
        tile: L.normalizeFillMode("tile"),
        center: L.normalizeFillMode("center"),
        pad: L.normalizeFillMode("pad"),
        canonical: L.normalizeFillMode("crop"),
        unknown: L.normalizeFillMode("inventado"),
        empty: L.normalizeFillMode(""),
        nullValue: L.normalizeFillMode(null)
    }},
    values: {{
        stretch: L.fillModeValue("stretch"),
        stretchAlias: L.fillModeValue("fill"),
        fit: L.fillModeValue("fit"),
        crop: L.fillModeValue("crop"),
        cropAlias: L.fillModeValue("cover"),
        tile: L.fillModeValue("tile"),
        pad: L.fillModeValue("pad"),
        padAlias: L.fillModeValue("center"),
        unknown: L.fillModeValue("inventado"),
        number: L.fillModeValue(2)
    }},
    labels: {{
        crop: L.fillModeLabel("crop"),
        fit: L.fillModeLabel("fit"),
        stretch: L.fillModeLabel("stretch"),
        tile: L.fillModeLabel("tile"),
        pad: L.fillModeLabel("pad"),
        cover: L.fillModeLabel("cover"),
        unknown: L.fillModeLabel("inventado")
    }}
}};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = cast("dict[str, object]", json.loads(result.stdout))

    assert data["exported"] == ["crop", "fit", "stretch", "tile", "pad"]
    assert data["modes"] == ["crop", "fit", "stretch", "tile", "pad"]
    assert data["aliases"] == {
        "cover": "crop",
        "preserveCrop": "crop",
        "contain": "fit",
        "preserveFit": "fit",
        "fill": "stretch",
        "scale": "stretch",
        "repeat": "tile",
        "tile": "tile",
        "center": "pad",
        "pad": "pad",
        "canonical": "crop",
        "unknown": "crop",
        "empty": "crop",
        "nullValue": "crop",
    }
    assert data["values"] == {
        "stretch": 0,
        "stretchAlias": 0,
        "fit": 1,
        "crop": 2,
        "cropAlias": 2,
        "tile": 3,
        "pad": 4,
        "padAlias": 4,
        "unknown": 2,
        "number": 2,
    }
    assert data["labels"] == {
        "crop": "Rellenar (recortar)",
        "fit": "Ajustar",
        "stretch": "Estirar",
        "tile": "Mosaico",
        "pad": "Centrar",
        "cover": "Rellenar (recortar)",
        "unknown": "Rellenar (recortar)",
    }


def test_the_layer_updates_fill_mode_hot_for_images_and_videos() -> None:
    layer = contents(LAYER)

    assert "function imageFillMode(value)" in layer
    assert "function videoFillMode(value)" in layer
    assert "WallpaperLogic.fillModeValue(value)" in layer
    # Todas las capas (A y B, imagen y GIF) usan el encaje configurado.
    assert layer.count("fillMode: root.imageFillMode(WallpaperSettings.fillMode)") == 4
    assert layer.count("fillMode: root.videoFillMode(WallpaperSettings.fillMode)") == 2
    # Mapeo completo de Image/AnimatedImage (0..4).
    image_fn = layer.split("function imageFillMode(value)", 1)[1].split(
        "function videoFillMode(value)", 1
    )[0]
    for token in (
        "Image.Stretch",
        "Image.PreserveAspectFit",
        "Image.PreserveAspectCrop",
        "Image.Tile",
        "Image.Pad",
    ):
        assert token in image_fn, token
    # Vídeo: Stretch, PreserveAspectCrop y tile/pad caen a PreserveAspectFit.
    video_fn = layer.split("function videoFillMode(value)", 1)[1].split(
        "function rendererReady(index)", 1
    )[0]
    assert "VideoOutput.Stretch" in video_fn
    assert "VideoOutput.PreserveAspectCrop" in video_fn
    assert "VideoOutput.PreserveAspectFit" in video_fn
    assert "mode === 3" not in video_fn
    assert "mode === 4" not in video_fn


def test_the_panel_exposes_fill_mode_dropdown_and_rotation_favorites_switch() -> None:
    panel = contents(PANEL)
    settings = contents(SETTINGS)

    assert "readonly property var fillModeOptions:" in panel
    options_block = panel.split("readonly property var fillModeOptions:", 1)[1].split(
        "readonly property var transitionOptions:", 1
    )[0]
    assert "WallpaperLogic.fillModes()" in options_block
    assert "WallpaperLogic.fillModeLabel(key)" in options_block
    assert "function fillModeNote(key)" in panel

    assert "id: fillModeRow" in panel
    assert "id: fillModeDropdown" in panel
    dropdown = panel.split("id: fillModeDropdown", 1)[1].split("}", 1)[0]
    assert "options: root.fillModeOptions" in dropdown
    assert "value: WallpaperSettings.fillMode" in dropdown
    assert "onPicked: (key) => WallpaperSettings.setFillMode(key)" in dropdown
    assert 'text: "Encaje"' in panel
    assert "text: root.fillModeNote(WallpaperSettings.fillMode)" in panel
    # Elevación y rueda igual que el desplegable de esquema.
    assert "z: fillModeDropdown.open ? 40 : 0" in panel
    assert "z: (schemeDropdown.open || fillModeDropdown.open) ? 20 : 0" in panel
    assert "if (fillModeDropdown.open) {" in panel
    assert "fillModeDropdown.scrollByWheel(angle !== 0 ? angle : pixel);" in panel

    # Interruptor de rotación sólo de favoritas, visible con la rotación.
    label_at = panel.index('label: "Solo favoritas"')
    switch_start = panel.rfind("SettingSwitch {", 0, label_at)
    switch = panel[switch_start : panel.index("}", label_at)]
    assert "visible: WallpaperSettings.rotationEnabled" in switch
    assert "value: WallpaperSettings.rotationFavoritesOnly" in switch
    assert "WallpaperSettings.setRotationFavoritesOnly(" in switch
    assert "!WallpaperSettings.rotationFavoritesOnly" in switch
    # La persistencia y la lógica del maestro están cableadas.
    assert "function setFillMode(value)" in settings
    assert "WallpaperLogic.fillModeValue(root.fillMode)" in settings
    assert "function setRotationFavoritesOnly(value)" in settings
    assert "root.rotationPool(), root.current, root.rotationOrder" in settings

    assert "QtQuick.Controls" not in panel
    assert HEX_COLOR.search(panel) is None
