"""Ciclo de vida de la máscara de shader de StyledSurface.

Fija el contrato que sustituye a la protección burda del crash de Qt 6.7
(f255494, «sin Loader dinámico»): un único ``shaderLoader`` asíncrono
instancia sólo la máscara QML del ``shaderKind`` activo; en
kabuto/fastSolid (``shaderKind === ""``) y con la superficie oculta, a
opacidad 0, sin tamaño o en Modo Gaming (``shaderActive`` falso) no se
crea ningún Canvas ni ShaderEffect dormido. Cada máscara vive en su propio
QML (``Styled*Mask.qml``) con la superficie dueña en ``host``, de modo que
StyledSurface no declara 13 ``Component`` por instancia. El árbol cargado
no contiene ningún ``Connections`` (el desencadenante documentado del crash)
y ``activeShaderMask``/``repaintShaderMask`` usan ``shaderLoader.item``
con guardas, repintando en ``onLoaded``.

La matriz kind→máscara se verifica contra ``StyleProfiles.js`` (fuente
de verdad de ``shaderOf``) con node, y la lógica pura de
``activeShaderMask``/``repaintShaderMask`` se ejecuta en un harness node
con un ``shaderLoader`` simulado.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
COMPONENTS = REPOSITORY_ROOT / "components"
STYLED_SURFACE = COMPONENTS / "StyledSurface.qml"
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"

# shaderKind -> (archivo de máscara, tipo de efecto, kind(s) del switch).
EXPECTED = {
    "comic": ("StyledComicMask.qml", "ComicSurface", ["comic"]),
    "pixel": ("StyledPixelMask.qml", "PixelSurface", ["pixel"]),
    "acuarela": ("StyledAcuarelaMask.qml", "AcuarelaSurface", ["acuarela"]),
    "crt": ("StyledCrtMask.qml", "CrtSurface", ["crt"]),
    "neon-glass": ("StyledNeonMask.qml", "NeonGlass",
                   ["neon-glass", "anime-glass"]),
    "ukiyo": ("StyledUkiyoMask.qml", "UkiyoSurface", ["ukiyo"]),
    "musgo": ("StyledMusgoMask.qml", "MusgoSurface", ["musgo"]),
    "yume": ("StyledYumeMask.qml", "YumeSurface", ["yume"]),
    "tetsu": ("StyledTetsuMask.qml", "TetsuSurface", ["tetsu"]),
    "duelo": ("StyledDueloMask.qml", "DueloSurface", ["duelo"]),
    "orbital": ("StyledOrbitalMask.qml", "OrbitalSurface", ["orbital"]),
    "nacar": ("StyledNacarMask.qml", "NacarSurface", ["nacar"]),
    "cauce": ("StyledCauceMask.qml", "CauceSurface", ["cauce"]),
}

# Todos los shaderKind distintos que shaderOf puede devolver (14: neon y
# anime comparten NeonGlass).
ALL_KINDS = sorted(
    {kind for _, _, kinds in EXPECTED.values() for kind in kinds}
)


def contents() -> str:
    return STYLED_SURFACE.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _extract_functions(source: str, names: list[str]) -> str:
    pieces: list[str] = []
    for name in names:
        start = source.index(f"function {name}(")
        opening = source.index("{", start)
        depth = 0
        in_string = False
        index = opening
        while index < len(source):
            char = source[index]
            if in_string:
                if char == "\\":
                    index += 2
                    continue
                if char == '"':
                    in_string = False
                index += 1
                continue
            if char == '"':
                in_string = True
            elif char == "/" and index + 1 < len(source) and source[index + 1] == "/":
                newline = source.find("\n", index)
                index = len(source) if newline == -1 else newline
                continue
            elif char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    pieces.append(source[start : index + 1])
                    break
            index += 1
        else:
            raise AssertionError(f"función sin cerrar: {name}")
    return "\n".join(pieces)


def _shader_loader_block(source: str) -> str:
    start = source.index("    Loader {\n        id: shaderLoader")
    end = source.index("\n    }\n", start)
    return source[start:end + 6]


@pytest.mark.parametrize("kind", ALL_KINDS)
def test_switch_dispatches_each_kind_to_its_component(kind: str) -> None:
    # Cada kind devuelve exactamente su máscara QML; neon/anime comparten.
    loader = _shader_loader_block(contents())
    mask_file, _, _ = EXPECTED[
        kind if kind in EXPECTED else "neon-glass"
    ]
    assert f'case "{kind}":' in loader
    assert f'return "{mask_file}";' in loader


def test_loader_creates_nothing_without_an_active_shader() -> None:
    """kabuto/fastSolid y superficies no pintables: Loader inactivo."""
    source = contents()
    loader = _shader_loader_block(source)
    assert "asynchronous: true" in loader
    assert "active: root.shaderActive &&" in loader
    assert 'root.shaderKind !== ""' in loader
    assert "visible: active" in loader
    assert "opacity: root.backgroundOpacity" in loader
    assert 'default: return "";' in loader
    assert "item.host = root;" in loader
    assert "item.requestPaint();" in loader

    # shaderActive exige render activo (no GameMode), visible, opacidad
    # y tamaño: cualquiera de esas puertas apaga el Loader.
    assert "readonly property bool shaderRenderActive: root.shaderSurface" in source
    assert "&& !GameMode.active" in source
    assert "readonly property bool shaderActive: root.shaderRenderActive && root.visible" in source
    assert "&& root.opacity > 0 && root.width > 0 && root.height > 0" in source
    # fastSolid (kabuto) nunca es superficie con shader.
    assert "&& !root.shaderSurface" in source


@pytest.mark.parametrize(
    "kind", sorted(EXPECTED), ids=sorted(EXPECTED)
)
def test_each_component_paints_one_mask_with_its_effect(kind: str) -> None:
    mask_file, effect_type, _ = EXPECTED[kind]
    block = (COMPONENTS / mask_file).read_text(encoding="utf-8")
    assert block.count("Canvas {") == 1
    assert "id: maskCanvas" in block
    assert "property Item host: null" in block
    assert "layer.enabled: true" in block
    assert f"layer.effect: {effect_type} {{" in block
    assert "onPaint: if (maskCanvas.host)" in block
    assert "maskCanvas.host.paintShaderMask(maskCanvas)" in block
    assert "Connections {" not in block
    # Uniformes de tamaño siempre presentes (regla del shader de máscara).
    assert "uW: Math.max(1, maskCanvas.host ? maskCanvas.host.width : 1)" in block
    assert "uH: Math.max(1, maskCanvas.host ? maskCanvas.host.height : 1)" in block


def test_no_sleeping_static_masks_remain() -> None:
    """Ningún Canvas de máscara estático ni Component dormido en StyledSurface."""
    source = contents()
    for mask_id in ("comicMask", "pixelMask", "acuarelaMask", "crtMask",
                    "neonMask", "ukiyoMask", "musgoMask", "yumeMask",
                    "tetsuMask", "dueloMask", "orbitalMask", "nacarMask",
                    "cauceMask"):
        assert f"id: {mask_id}" not in source, mask_id
        assert f"paintShaderMask({mask_id}" not in source, mask_id
    for comp_id in ("comicShader", "pixelShader", "acuarelaShader",
                    "crtShader", "neonShader", "ukiyoShader", "musgoShader",
                    "yumeShader", "tetsuShader", "dueloShader",
                    "orbitalShader", "nacarShader", "cauceShader"):
        assert f"id: {comp_id}" not in source, comp_id
    # Ninguna máscara inline: las 13 viven en archivos QML compartidos y se
    # instancian sólo al cargar el shaderKind activo.
    assert "id: maskCanvas" not in source
    assert "layer.effect: " not in source
    assert "Component {" in source
    assert source.count("Component {") <= 2  # canvas normal + textura
    mask_files = sorted({mask for mask, _, _ in EXPECTED.values()})
    assert len(mask_files) == 13
    for mask_file in mask_files:
        block = (COMPONENTS / mask_file).read_text(encoding="utf-8")
        assert block.count("id: maskCanvas") == 1
        assert block.count("layer.effect: ") == 1
    # Y un único Loader de máscaras.
    assert source.count("id: shaderLoader") == 1


def test_loaded_tree_has_no_connections_crash_trigger() -> None:
    """Contrato preciso del crash Qt 6.7: sin Connections al cargar."""
    source = contents()
    loader = _shader_loader_block(source)
    assert "Connections {" not in loader
    for mask_file in sorted({mask for mask, _, _ in EXPECTED.values()}):
        mask = (COMPONENTS / mask_file).read_text(encoding="utf-8")
        assert "Connections {" not in mask, mask_file
    # La única Connections del archivo es la de la raíz (fuera del árbol
    # cargado), que repinta al cambiar lip/repaintToken.
    assert source.count("Connections {") == 1
    for token in (
        "function onLipChanged() { root.repaintShaderMask() }",
        "function onLipSideChanged() { root.repaintShaderMask() }",
        "function onRepaintTokenChanged() { root.repaintShaderMask() }",
    ):
        assert token in source, token


def test_solid_surface_covers_the_async_mask_until_it_paints() -> None:
    """Ni carga inicial ni cambio de perfil dejan un fotograma vacío."""
    source = contents()
    assert "property bool shaderMaskPainted: false" in source
    assert (
        "visible: root.fastSolid\n"
        "            || (root.shaderActive && !root.shaderMaskPainted)"
    ) in source
    assert "root.shaderMaskPainted = true;" in source
    assert source.count("root.shaderMaskPainted = false;") >= 2


def test_active_shader_mask_and_repaint_use_guarded_loader_item() -> None:
    source = contents()
    active = _extract_functions(source, ["activeShaderMask"])
    assert "if (!root.shaderActive || root.shaderKind === \"\")" in active
    assert "return shaderLoader.item ? shaderLoader.item : null;" in active
    # Ningún acceso a ids internos de los Component (fuera de ámbito).
    for internal_id in ("comicMaskCanvas", "pixelMaskCanvas"):
        assert internal_id not in source

    repaint = _extract_functions(source, ["repaintShaderMask"])
    assert repaint.index("if (!root.shaderActive)") < repaint.index(
        "root.activeShaderMask()")
    assert 'typeof mask.requestPaint === "function"' in repaint


def test_shader_mask_lifecycle_handlers_repaint_on_every_transition() -> None:
    """Perfil, tamaño, opacidad, visibilidad y GameMode repintan.

    GameMode apaga ``shaderRenderActive`` → ``shaderActive`` falso → el
    Loader se desactiva; al salir, ``onShaderActiveChanged`` recarga y
    ``onLoaded`` repinta. Un cambio de perfil entre dos kinds con shader
    no alterna ``shaderActive``: lo cubren ``sourceComponent`` +
    ``onLoaded`` (y el handler explícito de ``onShaderKindChanged``).
    """
    source = contents()
    for handler in (
        "onProfileIdChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onRadiusChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onResolvedRadiusChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onCutCornersChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onChamferSizeChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onFlushSideChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onWidthChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onHeightChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onShaderSurfaceChanged: if (root.shaderSurface) root.repaintShaderMask()",
        "onShaderActiveChanged: {",
        "if (root.shaderActive)",
        "onOpacityChanged: root.scheduleSurfacePaint()",
    ):
        assert handler in source, handler
    assert "onShaderKindChanged: {" in source
    assert "root.repaintShaderMask();" in source
    assert "onVisibleChanged: {" in source
    assert "root.repaintShaderMask();" in source


def test_shader_kinds_match_style_profiles_catalogue() -> None:
    """La matriz kind→Component cubre exactamente shaderOf/style profiles."""
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = (
        "const S = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(STYLE_PROFILES)) + ");"
        "process.stdout.write(JSON.stringify({"
        "kinds: S.ids().map((id) => S.shaderOf(id)),"
        "kabuto: S.shaderOf('kabuto')"
        "}));"
    )
    result = subprocess.run(  # noqa: S603
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["kabuto"] == ""
    seen = {kind for kind in data["kinds"] if kind}
    assert seen == set(ALL_KINDS)

    # Cada kind del catálogo tiene su case en el switch del Loader.
    loader = _shader_loader_block(contents())
    for kind in sorted(seen):
        assert f'case "{kind}":' in loader, kind


def test_lifecycle_logic_with_guarded_loader_item() -> None:
    """activeShaderMask/repaintShaderMask ejecutados con un Loader falso."""
    source = contents()
    functions = _extract_functions(
        source, ["activeShaderMask", "repaintShaderMask"])
    script = r"""
"use strict";
const functions = __FUNCTIONS__;
let paints = 0;
const mask = { requestPaint() { paints++; } };
const root = { shaderActive: true, shaderKind: "comic" };
const shaderLoader = { item: null };
const api = new Function("root", "shaderLoader", functions + `
    root.activeShaderMask = activeShaderMask;
    return { active: activeShaderMask, repaint: repaintShaderMask };
`)(root, shaderLoader);

// Sin item (kabuto, oculto, cargando o GameMode): null y ningún pintado.
const noItem = { active: api.active(), painted: (api.repaint(), paints) };

// Con item y shader activo: el item y un único requestPaint.
shaderLoader.item = mask;
const withItem = { activeIsMask: api.active() === mask };
api.repaint();
const paintedOnce = paints;

// Sin requestPaint válido no se llama a ciegas.
shaderLoader.item = {};
api.repaint();
const paintedBadItem = paints;

// shaderKind vacío (kabuto/fastSolid) nunca devuelve máscara.
root.shaderKind = "";
shaderLoader.item = mask;
const emptyKind = { active: api.active() };
api.repaint();
const paintedEmptyKind = paints;

process.stdout.write(JSON.stringify({
    noItem, withItem, paintedOnce, paintedBadItem,
    emptyKind, paintedEmptyKind
}));
"""
    script = script.replace("__FUNCTIONS__", json.dumps(functions))
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True,
        timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    assert out["noItem"] == {"active": None, "painted": 0}
    assert out["withItem"] == {"activeIsMask": True}
    assert out["paintedOnce"] == 1
    assert out["paintedBadItem"] == 1
    assert out["emptyKind"] == {"active": None}
    assert out["paintedEmptyKind"] == 1


def test_mask_uniform_bindings_are_preserved() -> None:
    """Los uniformes de cada efecto siguen llegando desde la superficie dueña."""
    masks = "\n".join(
        (COMPONENTS / mask_file).read_text(encoding="utf-8")
        for mask_file in sorted({mask for mask, _, _ in EXPECTED.values()})
    )
    for token in (
        "maskCanvas.host.shaderComicFill",
        "maskCanvas.host.shaderPixelFill",
        "maskCanvas.host.shaderWashFill",
        "maskCanvas.host.shaderCrtFill",
        "maskCanvas.host.surfaceFill",
        "maskCanvas.host.itemColor",
        "maskCanvas.host.shaderGlassAlpha",
        "maskCanvas.host.shaderAnimeGlass",
        "maskCanvas.host.shaderGlassSurfaceColor",
        "maskCanvas.host.shaderPrimaryColor",
        "maskCanvas.host.shaderSecondaryColor",
        "maskCanvas.host.shaderTertiaryColor",
        "maskCanvas.host.shaderSurfaceColor",
    ):
        assert token in masks, token
    neon = (COMPONENTS / "StyledNeonMask.qml").read_text(encoding="utf-8")
    assert "neonAmount: maskCanvas.host && maskCanvas.host.shaderAnimeGlass\n            ? 0.0 : 1.0" in neon
    assert "animeAmount: maskCanvas.host && maskCanvas.host.shaderAnimeGlass\n            ? 1.0 : 0.0" in neon
    # Las rutas .qsb no se pierden: siguen en los wrappers de cada efecto.
    for wrapper in ("ComicSurface.qml", "PixelSurface.qml",
                    "AcuarelaSurface.qml", "CrtSurface.qml", "NeonGlass.qml",
                    "UkiyoSurface.qml", "MusgoSurface.qml", "YumeSurface.qml",
                    "TetsuSurface.qml", "DueloSurface.qml",
                    "OrbitalSurface.qml", "NacarSurface.qml",
                    "CauceSurface.qml"):
        text = (REPOSITORY_ROOT / "components" / wrapper).read_text(
            encoding="utf-8")
        assert ".vert.qsb" in text and ".frag.qsb" in text, wrapper
