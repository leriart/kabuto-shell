"""La forma del shell se elige aparte del estilo y de la paleta."""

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
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
FORMA_PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "FormaPanel.qml"
APPEARANCE_PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "AppearancePanel.qml"
SHELL_PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _shape_payload() -> dict:
    script = r"""
"use strict";
const S = require(__LOADER__)(__MODULE__);
const base = S.profile("liquid-glass");
const before = JSON.stringify(base);
const auto = S.applyShape("liquid-glass", { bar: "auto", dock: "auto", corners: "auto" });
const custom = S.applyShape("liquid-glass", { bar: "lip", dock: "default", corners: "square" });
const island = S.applyShape("liquid-glass", { bar: "lip", dock: "island" });
const cut = S.applyShape("liquid-glass", { bar: "contained", dock: "integrated", corners: "cut" });
const lithicRound = S.applyShape("lithic", { corners: "round" });
const retroRound = S.applyShape("retro", { corners: "round" });
const kabutoAuto = S.applyShape("kabuto", { bar: "auto", dock: "auto", corners: "auto" });
const invalid = S.applyShape("liquid-glass", { bar: "nope", dock: "nope", corners: "nope" });
const unknownProfile = S.applyShape("no-existe", { bar: "pill" });
process.stdout.write(JSON.stringify({
  before, after: JSON.stringify(S.profile("liquid-glass")),
  auto, custom, island, cut, lithicRound, retroRound, kabutoAuto, invalid, unknownProfile
}));
""".replace("__MODULE__", json.dumps(str(STYLE_PROFILES))).replace(
    "__LOADER__", json.dumps(str(STYLE_LOADER))
)
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_apply_shape_overrides_only_the_requested_axes() -> None:
    data = _shape_payload()

    # No muta el catálogo original.
    assert data["before"] == data["after"]
    # auto mantiene la forma propia del perfil.
    auto = data["auto"]
    assert auto["bar"]["shape"] == "pill"
    assert auto["dock"]["variant"] == "floating"
    assert auto["corners"] == "round"
    assert auto["roundness"] == 14
    # Barra, dock y esquinas se pueden cambiar por separado.
    custom = data["custom"]
    assert custom["bar"]["shape"] == "lip"
    assert custom["dock"]["variant"] == "default"
    assert custom["corners"] == "round"
    assert custom["roundness"] == 0
    assert custom["chamfer"] == 0
    assert custom["id"] == "liquid-glass"
    # "island" es el alias amigable de la isla (dock flotante) y no toca la barra.
    island = data["island"]
    assert island["bar"]["shape"] == "lip"
    assert island["dock"]["variant"] == "floating"
    # El chaflán a 45° activa corners "cut" y anula el redondeo.
    cut = data["cut"]
    assert cut["bar"]["shape"] == "contained"
    assert cut["dock"]["variant"] == "integrated"
    assert cut["corners"] == "cut"
    assert cut["roundness"] == 0
    assert cut["chamfer"] == 8
    # Un perfil cortado puede volver a esquinas redondeadas.
    assert data["lithicRound"]["corners"] == "round"
    assert data["lithicRound"]["chamfer"] == 0
    assert data["lithicRound"]["roundness"] == 16
    assert data["retroRound"]["corners"] == "round"
    assert data["retroRound"]["roundness"] == 16
    assert data["retroRound"]["chamfer"] == 0
    # Entradas inválidas se ignoran sin romper la forma del perfil.
    assert data["invalid"]["bar"]["shape"] == "pill"
    assert data["invalid"]["dock"]["variant"] == "floating"
    assert data["invalid"]["corners"] == "round"
    assert data["unknownProfile"]["id"] == "kabuto"
    assert data["unknownProfile"]["bar"]["shape"] == "pill"


def test_theme_resolves_effective_profile_with_shape_overrides() -> None:
    theme = THEME.read_text(encoding="utf-8")

    assert "readonly property var shapeOverrides:" in theme
    assert 'readonly property string shapeBarPreference: ThemeStyle.shapeBar || "auto"' in theme
    assert 'readonly property string shapeDockPreference: ThemeStyle.shapeDock || "auto"' in theme
    assert 'readonly property string shapeCornersPreference: ThemeStyle.shapeCorners || "auto"' in theme
    assert 'readonly property string shapeNotchPreference: ThemeStyle.shapeNotch || "auto"' in theme
    assert "bar: theme.shapeBarPreference" in theme
    assert "dock: theme.shapeDockPreference" in theme
    assert "corners: theme.shapeCornersPreference" in theme
    assert "notch: theme.shapeNotchPreference" in theme
    assert "StyleProfiles.applyShape(" in theme
    assert "StyleProfiles.profile(theme.profileId)" in theme
    assert "readonly property string barShape: theme.barStyle.shape" in theme
    assert "readonly property string dockVariant: theme.dockStyle.variant" in theme
    assert "readonly property string notchShape:" in theme
    assert 'if (preference === "lip" || preference === "contained"' in theme
    assert "return theme.barShape;" in theme
    assert "StyleProfiles.roundnessOf(theme.styleProfile)" in theme
    assert "StyleProfiles.cornersOf(theme.styleProfile)" in theme
    # Formas nuevas que applyShape no conoce: Theme resuelve el override sin
    # tocar el perfil ni la paleta.
    assert 'if (preference === "island" || preference === "bezel")' in theme
    assert 'return Object.assign({}, base, { shape: preference });' in theme
    assert 'if (preference === "pill" || preference === "bezel")' in theme
    assert 'return Object.assign({}, base, { variant: preference });' in theme
    assert '|| preference === "tab"' in theme
    assert '|| preference === "island")' in theme
    assert 'if (theme.barShape === "bezel")' in theme
    assert 'return "tab";' in theme


def test_theme_style_persists_shape_independently_from_profile_and_palette() -> None:
    contents = THEME_STYLE.read_text(encoding="utf-8")

    for token in (
        'property string shapeBar: "auto"',
        'property string shapeDock: "auto"',
        'property string shapeCorners: "auto"',
        'property string shapeNotch: "auto"',
        'readonly property var shapeBarOptions: ["auto", "lip", "contained", "pill", "island", "bezel"]',
        'readonly property var shapeDockOptions: ["auto", "default", "floating", "integrated", "pill", "bezel"]',
        'readonly property var shapeCornerOptions: ["auto", "round", "square", "cut"]',
        'readonly property var shapeNotchOptions: ["auto", "lip", "contained", "pill", "tab", "island"]',
        "function normalizeShapeBar(value)",
        "function normalizeShapeDock(value)",
        "function normalizeShapeNotch(value)",
        "function setShapeBar(value)",
        "function setShapeDock(value)",
        "function setShapeCorners(value)",
        "function setShapeNotch(value)",
        "function setShape(bar, dock, corners)",
        "root.shapeBarOptions.indexOf(adapterBar)",
        'const adapterDock = adapter.shapeDock === "island"',
        "root.shapeDockOptions.indexOf(adapterDock)",
        "root.shapeCornerOptions.indexOf(adapter.shapeCorners)",
        "root.shapeNotchOptions.indexOf(adapterNotch)",
        "onShapeBarChanged: if (!root.syncing) root.save()",
        "onShapeDockChanged: if (!root.syncing) root.save()",
        "onShapeCornersChanged: if (!root.syncing) root.save()",
        "onShapeNotchChanged: if (!root.syncing) root.save()",
        '\\"shapeBar\\":',
        '\\"shapeDock\\":',
        '\\"shapeCorners\\":',
        '\\"shapeNotch\\":',
    ):
        assert token in contents, token

    # Alias y migración tolerante para las formas nuevas.
    for alias in ('"band"', '"capsule"', '"bezel"', '"pill"', '"island"', '"tab"'):
        assert alias in contents, alias
    assert 'if (value === "island")' in contents
    assert 'value = "floating";' in contents
    assert 'if (value === "capsule")' in contents
    assert 'value = "pill";' in contents
    assert 'if (value === "band")' in contents
    assert 'value = "bezel";' in contents
    assert 'if (value === "band")' in contents
    assert 'return "tab";' in contents


def test_forma_panel_offers_independent_shape_controls() -> None:
    contents = FORMA_PANEL.read_text(encoding="utf-8")

    for token in (
        "ColumnLayout {",
        'label: "Del estilo"',
        'label: "Labio"',
        'label: "Contenida"',
        'label: "Píldora"',
        'key: "default", label: "Labio"',
        'label: "Isla"',
        'label: "Integrado"',
        'label: "Bisel"',
        'label: "Banda"',
        'label: "Pestaña"',
        'label: "Redondeadas"',
        'label: "Rectas"',
        'label: "Chaflán 45°"',
        "ThemeStyle.setShapeBar(key)",
        "ThemeStyle.setShapeDock(key)",
        "ThemeStyle.setShapeCorners(key)",
        "ThemeStyle.setShapeNotch(key)",
        'text: "Notch táctil"',
        "model: shapePanel.notchOptions",
        "kind: \"notch\"",
        "selected: ThemeStyle.shapeNotch === modelData.key",
        "onPicked: (key) => shapePanel.pickNotch(key)",
        'ThemeStyle.setShape("auto", "auto", "auto")',
        'ThemeStyle.setShapeNotch("auto")',
        "Theme.surfaceItemColor(",
        "component ShapePreviewCard: StyledSurface {",
        "Canvas {",
        "function paintPreview(",
        "function shellLipPath(",
        'shellLipPath(ctx, 8, 4, w - 16, 24, 6, "top")',
        'shellLipPath(ctx, 8, h - 26, w - 16, 24, 6, "bottom")',
        'shellLipPath(ctx, w - 18, 5, 14, h - 10, 4.5, "right")',
        "function barBezelPath(",
        "function dockBezelPath(",
        "function notchTabPath(",
        'if (effective === "island")',
        'if (effective === "bezel")',
        'if (effective === "tab")',
        "previewColumns",
        "columns: shapePanel.previewColumns",
        "GridLayout {",
        "Accessible.role: Accessible.Button",
        'onPicked: (key) => shapePanel.pickBar(key)',
        'onPicked: (key) => shapePanel.pickDock(key)',
        "selected: ThemeStyle.shapeBar === modelData.key",
        "selected: ThemeStyle.shapeDock === modelData.key",
        "key: \"island\"",
        "key: \"bezel\"",
        "key: \"tab\"",
    ):
        assert token in contents, token
    assert 'label: "Clásico"' not in contents
    assert "QtQuick.Controls" not in contents
    assert not HEX_COLOR.search(contents)
    # Las tarjetas de forma se pueden enfocar y activar con teclado.
    assert "activeFocusOnTab: true" in contents
    assert "Accessible.focusable: true" in contents
    assert "Keys.onPressed: function(event)" in contents
    assert "border.color: Theme.m3Primary" in contents
    # No depende de presets/escenas.
    assert "Preset" not in contents


def test_appearance_and_shell_panels_use_forma_not_presets() -> None:
    appearance = APPEARANCE_PANEL.read_text(encoding="utf-8")
    shell = SHELL_PANEL.read_text(encoding="utf-8")

    assert "FormaPanel {" in appearance
    assert "StyleProfilesPanel {" in appearance
    assert "PresetsPanel {" not in appearance
    assert 'label: "Perfiles"' not in appearance
    assert "FormaPanel" in appearance
    assert "PresetsPanel {" not in shell


def test_island_is_the_friendly_alias_of_floating_dock() -> None:
    style = THEME_STYLE.read_text(encoding="utf-8")
    panel = FORMA_PANEL.read_text(encoding="utf-8")
    assert 'if (value === "island")' in style
    assert 'value = "floating";' in style
    assert 'adapter.shapeDock === "island"' in style
    assert 'label: "Isla"' in panel
    assert 'label: "Isla", note: "Dock flotante' in panel


def _extract_function(source: str, name: str) -> str:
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
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar en ThemeStyle.qml: {name}")


def test_new_shapes_are_saved_and_loaded_by_theme_style() -> None:
    node = _node()
    source = THEME_STYLE.read_text(encoding="utf-8")
    functions = "\n".join(
        _extract_function(source, name)
        for name in (
            "normalizeShapeBar",
            "normalizeShapeDock",
            "normalizeShapeNotch",
            "normalizeShellOpacity",
            "normalizeTextureOpacity",
            "normalizeShellOutlineWidth",
            "normalizeShellOutlineColor",
            "setShapeBar",
            "setShapeDock",
            "setShapeNotch",
            "setShape",
            "setShellOpacity",
            "save",
            "onLoaded",
        )
    )
    harness = r"""
"use strict";
const arrays = {
  bar: JSON.parse(__BAR__),
  dock: JSON.parse(__DOCK__),
  notch: JSON.parse(__NOTCH__)
};
const root = {
  styles: ["material", "oled", "perla", "ghost", "mamba-negra"],
  paletteSources: ["accent", "wallpaper"],
  shapeBarOptions: arrays.bar,
  shapeDockOptions: arrays.dock,
  shapeCornerOptions: ["auto", "round", "square", "cut"],
  shapeNotchOptions: arrays.notch,
  style: "material",
  autoStyle: false,
  profile: "kabuto",
  paletteSource: "accent",
  shapeBar: "auto",
  shapeDock: "auto",
  shapeCorners: "auto",
  shapeNotch: "auto",
  screenCorners: true,
  shellOpacity: 1.0,
  textureSource: "",
  textureOpacity: 0.68,
  shellOutline: false,
  shellOutlineWidth: 1.5,
  shellOutlineColor: "",
  syncing: false,
  loaded: false,
  configPath: "/tmp/style.json",
  applyAutoStyle() {}
};
const writer = { command: [], running: false };
const adapter = {};
const TextureMedia = {
  cleanText: (v) => typeof v === "string"
    ? v.replace(/[\r\n\t]+/g, " ").trim().slice(0, 4096) : ""
};
const StyleProfiles = {
  isValidId: (v) => v === "kabuto" || v === "liquid-glass",
  normalizeId: (v) => v
};
__FUNCTIONS__
root.normalizeShapeBar = normalizeShapeBar;
root.normalizeShapeDock = normalizeShapeDock;
root.normalizeShapeNotch = normalizeShapeNotch;
root.normalizeShellOpacity = normalizeShellOpacity;
root.normalizeTextureOpacity = normalizeTextureOpacity;
root.normalizeShellOutlineWidth = normalizeShellOutlineWidth;
root.normalizeShellOutlineColor = normalizeShellOutlineColor;
root.setShapeBar = setShapeBar;
root.setShapeDock = setShapeDock;
root.setShapeNotch = setShapeNotch;
root.setShellOpacity = setShellOpacity;
root.setShape = setShape;
root.save = save;
root.applyAutoStyle = () => {};

const setters = {};
setters.barIsland = [setShapeBar("island"), root.shapeBar];
setters.barBezelAlias = [setShapeBar("band"), root.shapeBar];
setters.barCapsuleAlias = [setShapeBar("capsule"), root.shapeBar];
setters.barInvalid = setShapeBar("nope");
root.shapeBar = "auto";
setters.dockPill = [setShapeDock("pill"), root.shapeDock];
setters.dockCapsuleAlias = [setShapeDock("capsule"), root.shapeDock];
setters.dockBezelAlias = [setShapeDock("band"), root.shapeDock];
setters.dockIslandAlias = [setShapeDock("island"), root.shapeDock];
setters.dockInvalid = setShapeDock("nope");
root.shapeDock = "auto";
setters.notchTab = [setShapeNotch("tab"), root.shapeNotch];
setters.notchBandAlias = [setShapeNotch("band"), root.shapeNotch];
setters.notchIsland = [setShapeNotch("island"), root.shapeNotch];
setters.notchCapsuleAlias = [setShapeNotch("capsule"), root.shapeNotch];
setters.notchInvalid = setShapeNotch("nope");
root.shapeNotch = "auto";
setters.setShape = [
  setShape("bezel", "pill", "square"),
  root.shapeBar, root.shapeDock, root.shapeCorners
];

root.shapeBar = "island";
root.shapeDock = "bezel";
root.shapeCorners = "cut";
root.shapeNotch = "tab";
root.setShellOpacity(0.65);
root.loaded = true;
save();
const saved = JSON.parse(writer.command[3]);
// El Process writer termina antes de cualquier recarga de style.json.
writer.running = false;
root.savePending = false;
root.pendingSavePayload = "";
const opacityChecks = {
  normal: root.normalizeShellOpacity(0.72),
  low: root.normalizeShellOpacity(0.1),
  high: root.normalizeShellOpacity(2),
  invalid: root.normalizeShellOpacity("x"),
  setter: [root.setShellOpacity(0.5), root.shellOpacity],
};

function load(shapes) {
  Object.assign(adapter, {
    style: "material", auto: false, profile: "kabuto",
    paletteSource: "accent", shapeBar: "auto", shapeDock: "auto",
    shapeCorners: "auto", shapeNotch: "auto", screenCorners: true,
    shellOpacity: 1.0, shellOutline: false, shellOutlineWidth: 1.5,
    shellOutlineColor: ""
  }, shapes);
  onLoaded();
  return [root.shapeBar, root.shapeDock, root.shapeCorners, root.shapeNotch];
}
const loaded = {
  direct: load({ shapeBar: "island", shapeDock: "pill", shapeNotch: "tab" }),
  bezel: load({ shapeBar: "bezel", shapeDock: "bezel", shapeNotch: "island" }),
  aliases: load({
    shapeBar: "band", shapeDock: "capsule",
    shapeCorners: "square", shapeNotch: "capsule"
  }),
  dockIsland: load({ shapeDock: "island" }),
  invalid: load({
    shapeBar: "nope", shapeDock: "nope", shapeNotch: "nope"
  })
};
process.stdout.write(JSON.stringify({ setters, saved, loaded, opacityChecks }));
""".replace("__BAR__", json.dumps(json.dumps(["auto", "lip", "contained", "pill", "island", "bezel"]))) \
   .replace("__DOCK__", json.dumps(json.dumps(["auto", "default", "floating", "integrated", "pill", "bezel"]))) \
   .replace("__NOTCH__", json.dumps(json.dumps(["auto", "lip", "contained", "pill", "tab", "island"]))) \
   .replace("__FUNCTIONS__", functions)
    result = subprocess.run(  # noqa: S603
        [node, "-e", harness], capture_output=True, text=True, timeout=60, check=False
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    setters = payload["setters"]
    assert setters["barIsland"] == [True, "island"]
    assert setters["barBezelAlias"] == [True, "bezel"]
    assert setters["barCapsuleAlias"] == [True, "island"]
    assert setters["barInvalid"] is False
    assert setters["dockPill"] == [True, "pill"]
    assert setters["dockCapsuleAlias"] == [True, "pill"]
    assert setters["dockBezelAlias"] == [True, "bezel"]
    assert setters["dockIslandAlias"] == [True, "floating"]
    assert setters["dockInvalid"] is False
    assert setters["notchTab"] == [True, "tab"]
    assert setters["notchBandAlias"] == [True, "tab"]
    assert setters["notchIsland"] == [True, "island"]
    assert setters["notchCapsuleAlias"] == [True, "island"]
    assert setters["notchInvalid"] is False
    assert setters["setShape"] == [True, "bezel", "pill", "square"]

    assert payload["saved"]["shapeBar"] == "island"
    assert payload["saved"]["shapeDock"] == "bezel"
    assert payload["saved"]["shapeCorners"] == "cut"
    assert payload["saved"]["shapeNotch"] == "tab"
    assert payload["saved"]["shellOpacity"] == 0.65
    assert payload["opacityChecks"] == {
        "normal": 0.72,
        "low": 0.4,
        "high": 1,
        "invalid": 1,
        "setter": [True, 0.5],
    }

    loaded = payload["loaded"]
    assert loaded["direct"] == ["island", "pill", "auto", "tab"]
    assert loaded["bezel"] == ["bezel", "bezel", "auto", "island"]
    assert loaded["aliases"] == ["bezel", "pill", "square", "island"]
    assert loaded["dockIsland"] == ["auto", "floating", "auto", "auto"]
    assert loaded["invalid"] == ["auto", "auto", "auto", "auto"]


def test_bar_dock_and_notch_implement_the_new_shapes() -> None:
    bar = (REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml").read_text(
        encoding="utf-8")
    dock = (REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml").read_text(
        encoding="utf-8")
    notch = (REPOSITORY_ROOT / "modules" / "touch" / "WindowNotch.qml").read_text(
        encoding="utf-8")

    # Barra: isla flotante más estrecha y bisel a ancho completo con overhang
    # para el lado pegado al filo.
    assert 'readonly property bool islandShape: Theme.barShape === "island"' in bar
    assert 'readonly property bool bezelShape: Theme.barShape === "bezel"' in bar
    assert "readonly property int islandSideMargin:" in bar
    assert "bar.islandSideMargin" in bar
    assert "Theme.barShape === \"bezel\" ? 0" in bar
    assert "readonly property int bezelOverhang:" in bar
    assert "readonly property int surfaceOverhangLeft:" in bar
    assert "readonly property int surfaceOverhangTop:" in bar
    assert "Theme.barShape === \"island\" ? 8" in bar
    assert "bar.surfaceOverhangLeft" in bar
    assert "bar.surfaceOverhangTop" in bar
    assert "bar.surfaceOverhangBottom" in bar
    assert "Theme.barShape === \"pill\" ? 4" in bar
    assert "Theme.cutCorners ? Theme.chamfer : bar.barRadius" in bar

    # Dock: píldora flotante con lift máximo y radio altura/2; banda pegada al
    # filo a ancho completo con overhang y máscara propios.
    assert 'readonly property bool pillDock: Theme.dockVariant === "pill"' in dock
    assert 'readonly property bool bezelDock: Theme.dockVariant === "bezel"' in dock
    assert "dock.pillDock ? dock.maxFloatingLift" in dock
    assert "if (dock.pillDock)" in dock
    assert "return Math.round(Theme.dockHeight / 2);" in dock
    assert "if (dock.bezelDock)" in dock
    assert "return Math.min(Math.round(Theme.dockHeight / 2), Theme.radiusLarge);" in dock
    assert "readonly property bool edgeFlushDock: dock.integratedDock || dock.bezelDock" in dock
    assert "readonly property int bezelSurfaceX:" in dock
    assert "readonly property int bezelSurfaceY:" in dock
    assert "dock.monitorWidth" in dock
    assert "dock.monitorHeight" in dock

    # Notch: pestaña pegada al borde con flushSide y lift 0; isla flotante con
    # mayor lift, radio y aire vertical propios.
    assert 'if (root.notchShape === "island")' in notch
    assert "readonly property int surfaceRadius: {" in notch
    assert 'flushSide: root.notchShape === "tab" ? root.side : ""' in notch
    assert "Theme.radiusLarge + 4" in notch
    assert "if (root.notchShape === \"tab\")" in notch
    assert "return Math.round(root.notchWidth / 2)" in notch
    assert "root.notchWidth * 0.38" in notch
    assert "Number(Theme.dockStyle.margin) || 4) + 8" in notch


def test_shape_options_support_new_values_and_aliases() -> None:
    style = THEME_STYLE.read_text(encoding="utf-8")
    for expected in (
        'shapeBarOptions: ["auto", "lip", "contained", "pill", "island", "bezel"]',
        'shapeDockOptions: ["auto", "default", "floating", "integrated", "pill", "bezel"]',
        'shapeNotchOptions: ["auto", "lip", "contained", "pill", "tab", "island"]',
    ):
        assert expected in style
    # Los alias históricos y amigables se normalizan antes de validar y al cargar.
    assert 'if (value === "band")\n            value = "bezel";' in style
    assert 'if (value === "capsule")\n            value = "pill";' in style
    assert 'if (value === "band")\n            value = "tab";' in style or (
        'value = "tab";' in style)
    assert 'const adapterBar = root.normalizeShapeBar(adapter.shapeBar);' in style
    assert 'const adapterNotch = root.normalizeShapeNotch(adapter.shapeNotch);' in style
    # Persistencia: los cuatro ejes siguen escribiéndose en style.json.
    save = style[style.index("function save()"):style.index("onStyleChanged")]
    for key in ("shapeBar", "shapeDock", "shapeCorners", "shapeNotch"):
        assert f'\\"{key}\\":' in save
