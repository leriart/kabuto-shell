"""Contrato de los visualizadores ambientales de Kabuto Shell.

Oleaje (swell), LED (led), Aurora (aurora), Brasas (embers) y Destellos
(sparkles) adaptan los estilos ambientales de Caparazón Shell (GPL-3.0) al
motor propio de Kabuto: reciben los niveles ya suavizados de
VisualizerMotion/VisualizerFeed (sampler compartido SpectrumFeed), pintan con
un Canvas en la caja de colocación y no leen waves.json por su cuenta ni
instancian los cinco campos a la vez.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
MUSIC = REPOSITORY_ROOT / "modules" / "music"
ENGINE = MUSIC / "visualizer"
VIEW = ENGINE / "VisualizerView.qml"
VIZ_ITEM = ENGINE / "VizItem.qml"
SETTINGS = MUSIC / "MusicSettings.qml"
CATALOG = ENGINE / "lib" / "viz.js"
QMLLDIR = ENGINE / "qmldir"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")

AMBIENT = {
    "swell": ("Oleaje", ENGINE / "SwellField.qml"),
    "led": ("LED", ENGINE / "LedField.qml"),
    "aurora": ("Aurora", ENGINE / "AuroraField.qml"),
    "embers": ("Brasas", ENGINE / "EmbersField.qml"),
    "sparkles": ("Destellos", ENGINE / "SparklesField.qml"),
}


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_each_ambient_field_exists_and_uses_motion_levels_not_waves_json() -> None:
    assert not (MUSIC / "LevelsSource.qml").exists()
    for key, (label, path) in AMBIENT.items():
        assert path.is_file(), key
        body = contents(path)
        assert "Canvas {" in body, key
        assert "renderStrategy: Canvas.Threaded" in body, key
        assert "renderTarget: Canvas.FramebufferObject" in body, key
        assert "property var levels: []" in body, key
        assert "property bool active" in body, key
        assert "property bool playing" in body, key
        for color in ("primaryColor", "secondaryColor", "tertiaryColor"):
            assert f"property color {color}: Theme.m3" in body, key
        # No leen el sampler ni waves.json por su cuenta: todo viene de
        # VisualizerView -> VisualizerMotion -> levels.
        assert "waves.json" not in body, key
        assert "SpectrumFeed" not in body, key
        assert "LevelsSource" not in body, key
        assert "FileView" not in body, key
        assert "onLevelsChanged" in body, key
        assert "requestPaint()" in body, key
        assert 'import "../../../theme"' in body, key
        assert "Caparazón" in body and "GPL-3.0" in body, key
        assert "QtQuick.Controls" not in body, key
        assert not HEX_COLOR.search(body), f"{key}: hex fijo en QML"


def test_ambient_fields_are_declared_and_wired_with_one_active_loader() -> None:
    view = contents(VIEW)
    qmldir = contents(QMLLDIR)
    item = contents(VIZ_ITEM)

    for key, (label, path) in AMBIENT.items():
        type_name = path.stem
        assert f"{type_name} 1.0 {path.name}" in qmldir, key
        assert f"{type_name} {{" in view, key
        assert f'root.style === "{key}"' in view, key
        assert f'key: "{key}"' in contents(CATALOG)
        assert f'label: "{label}"' in contents(CATALOG)

    # VisualizerView declara los ambientales y no pinta SpectrumField con
    # ellos; VisualizerMotion sigue activo porque no se le excluye.
    assert "readonly property bool ambientStyle: root.style === \"swell\"" in view
    assert "readonly property bool ambient: root.ambientStyle" in view
    assert "readonly property bool isAmbient: root.ambientStyle" in view
    assert "&& !root.ambient" in view
    spectrum_block = view.split("SpectrumField {", 1)[1].split("AuraField {", 1)[0]
    assert "!root.aura" in spectrum_block
    assert "!root.lightning" in spectrum_block
    assert "!root.ambient" in spectrum_block
    motion_block = view.split("VisualizerMotion {", 1)[1].split("// Paleta", 1)[0]
    assert "!root.aura" in motion_block
    assert "!root.ambient" not in motion_block
    assert "!root.lightning" not in motion_block
    feed_block = view.split("VisualizerFeed {", 1)[1].split("}", 1)[0]
    assert "!root.ambient" not in feed_block

    # Una sola capa/Loader: sourceComponent elige sólo el campo activo, con
    # la caja de colocación, giro/inclinación, fundido y colores de la vista.
    ambient_block = view.split("id: ambientLayer", 1)[1]
    assert "Loader {" in ambient_block
    assert "sourceComponent: root.style === \"swell\"" in ambient_block
    assert "visible: root.active && root.visible && root.ambient" in ambient_block
    assert "x: field.boxRect.x" in ambient_block
    assert "y: field.boxRect.y" in ambient_block
    assert "width: field.boxRect.width" in ambient_block
    assert "height: field.boxRect.height" in ambient_block
    assert "opacity: motion.fade * root.silenceFade" in ambient_block
    assert "PlaceMath.boxMatrix(" in ambient_block
    assert "Matrix4x4 {" in ambient_block
    assert ambient_block.count("levels: motion.levels") == 5
    assert ambient_block.count("playing: motion.sounding || motion.demoing") == 5
    assert ambient_block.count("primaryColor: root.toColor(root.ramp[0])") == 5
    assert ambient_block.count("secondaryColor: root.toColor(root.ramp[4])") == 5
    assert ambient_block.count("tertiaryColor: root.toColor(root.ramp[7])") == 5

    # VizItem conserva la clave ambiental y la normaliza con Viz.isAmbient.
    assert "readonly property bool isAmbient: Viz.isAmbient(item.styleId)" in item


def test_catalog_has_the_five_ambient_styles_and_rules() -> None:
    catalog = contents(CATALOG)
    for key, (label, _) in AMBIENT.items():
        assert (
            f'{{ key: "{key}", label: "{label}", kind: "ambient"'
            in catalog
        ), key
    assert "function isAmbient(key)" in catalog
    assert "isAmbient," in catalog
    assert "!isAmbient(id)" in catalog
    assert "!isAmbient(id)" in catalog.split("function mirrorApplies", 1)[1]


def test_settings_persist_ambient_styles_and_panel_hides_unused_controls() -> None:
    settings = contents(SETTINGS)
    panel = contents(PANEL)

    assert "function canonicalStyle(value)" in settings
    assert "Viz.knownStyles.indexOf" in settings
    assert "function setDesktopVisualizerStyle(value)" in settings
    assert 'adapter.desktopVisualizerStyle = root.desktopVisualizerStyle' in settings
    assert "Viz.isAmbient(root.desktopVisualizerStyle)" in settings
    assert "readonly property bool vizIsAmbient" in settings

    # Configs pinta los estilos desde Viz.styles y oculta Bandas, Espejo y
    # Voltear en los ambientales; el resto de controles sin efecto ya los
    # ocultan las reglas de Viz (forma, grosor, crecimiento, polar, reflejo,
    # brillo, segmentos y picos).
    assert "readonly property var desktopVisualizerRows: Viz.styles" in panel
    assert "readonly property bool vizAmbient: Viz.isAmbient(root.vizStyle)" in panel
    assert "29 estilos" in panel
    assert "visible: !root.vizAura && !root.vizAmbient" in panel
    assert "!root.vizAmbient" in panel.split("id: vizMirrorChip", 1)[1].split("}", 1)[0]
    assert "!root.vizAmbient" in panel.split("id: vizFlipChip", 1)[1].split("}", 1)[0]
    # Colocación y Color siguen disponibles: los ambientales ocupan la caja.
    placement = panel.split("id: visualizerCard", 1)[1]
    assert 'visible: !root.vizAura && root.vizStyle !== "frame"' in placement
