"""Ciclo de vida de render por icono del dock: la capa tintada sólo vive
cuando tiene que pintar.

Fija, archivo a archivo (`DockApp.qml` y `DockTint.qml`), las decisiones que
resuelven el coste por icono sin degradar la identidad del icono:

- La capa tintada (FBO `layer` + `MultiEffect` + `DockTint` con sus dos
  `ShaderEffectSource`) vive tras un `Loader` gated por `tintActive`:
  recolor encendido, dock activo y delegado visible con tamaño y fuente.
  Al ocultar el dock o apagar el recolor el `Loader` destruye la capa entera
  (sin FBO ni shader vivos), y la `Image` original queda intacta: ningún
  hueco ni doble dibujo, porque el `sourceItem` del shader es siempre la
  `Image` raíz y nunca el icono ya teñido.
- La textura de paleta Nx1 es una sola `Canvas` con un rectángulo de 1 px por
  token (26 en vez de 26 objetos `Rectangle` por icono), repintada a mano
  sólo al cambiar `palette`/`paletteSize`, con `live: false` en el
  `ShaderEffectSource` que la consume. El shader no cambia: sigue muestreando
  celdas ``(i+0.5)/N``.
- `sourceSize` 128 y `asynchronous: false` se conservan: son calidad de
  rasterizado y primer fotograma, no coste en reposo. No se "optimizan".

No se comparte textura entre instancias (haría falta un singleton visual con
ventana o una reescritura arriesgada del grafo) y no se crean singletons
visuales sin ventana: cada `DockTint` conserva su propia textura acotada.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DOCK_APP = REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml"
DOCK_TINT = REPOSITORY_ROOT / "modules/dock/DockTint.qml"


def _contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _matching_brace(contents: str, start: int) -> int:
    """Índice justo después de la llave que cierra la abierta en ``start``."""
    depth = 0
    index = start
    quote: str | None = None
    while index < len(contents):
        char = contents[index]
        if quote is not None:
            if char == "\\":
                index += 2
                continue
            if char == quote:
                quote = None
        elif char in ('"', "'"):
            quote = char
        elif contents.startswith("//", index):
            newline = contents.find("\n", index)
            index = len(contents) if newline < 0 else newline + 1
            continue
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index + 1
        index += 1
    raise AssertionError("bloque sin cerrar")


def _compact(source: str) -> str:
    return re.sub(r"\s+", "", source)


def _tinted_component_block(contents: str) -> str:
    """Bloque del `Component { id: tintedIconComponent ... }` de DockApp."""
    start = contents.index("Component {\n            id: tintedIconComponent")
    end = _matching_brace(contents, contents.index("{", start))
    return contents[start:end]


def _loader_block(contents: str) -> str:
    """Bloque del `Loader { id: tintedIconLoader ... }` de DockApp."""
    start = contents.index("Loader {\n            id: tintedIconLoader")
    end = _matching_brace(contents, contents.index("{", start))
    return contents[start:end]


# ── DockApp: la capa tintada sólo existe con tintActive ───────────────────


def test_tint_active_gates_every_render_cost_term() -> None:
    """tintActive = recolor + dock activo + visible/opaco + tamaño + fuente."""
    contents = _contents(DOCK_APP)
    normalized = _compact(contents)

    assert (
        "readonlypropertybooltintActive:root.recolorEnabled&&root.dockActive"
        "&&root.visible&&root.opacity>0"
        "&&root.width>0&&root.height>0&&root.iconSource!==\"\""
    ) in normalized
    assert "property bool dockActive: true" in contents
    assert "property bool recolorEnabled: true" in contents


def test_tinted_layer_is_lazy_loaded_and_fully_released() -> None:
    """El FBO, el MultiEffect y DockTint viven dentro del Component cargado
    por el Loader: con tintActive falso ni se instancian."""
    contents = _contents(DOCK_APP)
    component = _tinted_component_block(contents)
    loader = _loader_block(contents)

    assert "active: root.tintActive" in loader
    assert "sourceComponent: tintedIconComponent" in loader
    assert "anchors.fill: parent" in loader

    for token in (
        "layer.enabled: true",
        "layer.smooth: true",
        "layer.effect: MultiEffect",
        "DockTint {",
        "id: appTint",
        "sourceItem: appIconImage",
        "active: root.tintActive",
        "brightness: root.recolorPlan.brightness",
        "contrast: root.recolorPlan.contrast",
        "saturation: root.recolorPlan.saturation",
        "shadowEnabled: root.recolorPlan.haloOpacity > 0.01",
    ):
        assert token in component, token

    # No queda una capa tintada declarada fuera del Component (instanciada
    # siempre, aunque visible:false): el único DockTint/ MultiEffect tintado
    # vive dentro del bloque perezoso.
    assert contents.count("DockTint {") == 1
    assert contents.count("layer.effect: MultiEffect") == 1
    assert "visible: root.recolorEnabled && root.dockActive" not in contents


def test_tint_source_is_always_the_root_image_never_the_tinted_icon() -> None:
    """Sin conflicto de captura: el shader lee appIconImage, no la salida
    tintada; al soltar la capa no queda hueco ni doble dibujo."""
    contents = _contents(DOCK_APP)
    component = _tinted_component_block(contents)

    assert "sourceItem: appIconImage" in component
    assert "sourceItem: tintedIcon" not in component
    assert "sourceItem: appTint" not in component
    # La Image raíz (el icono original) es la que se queda al liberar la capa.
    assert "id: appIconImage" in contents
    assert "visible: root.iconSource !== \"\"" in contents


def test_source_size_and_synchronous_load_are_kept() -> None:
    """128 px + carga síncrona son calidad/primer fotograma, no reposo:
    se conservan tal cual y no se negocian por rendimiento."""
    contents = _contents(DOCK_APP)

    assert "sourceSize.width: 128" in contents
    assert "sourceSize.height: 128" in contents
    assert "asynchronous: false" in contents
    assert "smooth: true" in contents
    assert "mipmap: true" in contents
    assert "fillMode: Image.PreserveAspectFit" in contents


def test_dock_active_still_pauses_hover_and_wobble_when_hidden() -> None:
    """Contrato previo intacto: al ocultar el dock no quedan animaciones de
    hover vivas (y con la capa liberada tampoco shaders)."""
    contents = _contents(DOCK_APP)

    assert "enabled: !HandheldMode.enabled && root.dockActive" in contents
    assert "onDockActiveChanged:" in contents
    assert "hoverWobble.stop();" in contents
    assert "root.touchPressed = false;" in contents


# ── DockTint: paleta Nx1 con una sola Canvas, sin 26 objetos ──────────────


def test_palette_texture_is_one_canvas_not_26_rectangles() -> None:
    """Una Canvas 26x1 pinta la paleta: cero Rectangle/Repeater por icono."""
    contents = _contents(DOCK_TINT)

    assert "Canvas {" in contents
    assert "id: paletteSourceItem" in contents
    assert "width: Math.max(1, root.paletteSize)" in contents
    assert "height: 1" in contents
    assert "renderTarget: Canvas.Image" in contents
    assert "renderStrategy: Canvas.Immediate" in contents
    assert "antialiasing: false" in contents
    assert "visible: true" in contents
    assert "opacity: 0" in contents

    on_paint = contents[
        contents.index("onPaint: {"):contents.index("onWidthChanged:", contents.index("onPaint: {"))
    ]
    assert 'ctx.fillStyle = "rgba(0,0,0,0)";' in on_paint
    assert "ctx.fillRect(0, 0, width, height);" in on_paint
    assert "ctx.fillStyle = root.cssColor(root.palette[i]);" in on_paint
    assert "ctx.fillRect(i, 0, 1, 1);" in on_paint

    # Nada de la maquinaria anterior: ni filas de Rectangle ni delegados.
    assert "Rectangle {" not in contents
    assert "Repeater {" not in contents
    assert "Row {" not in contents
    assert "model: root.palette" not in contents


def test_palette_canvas_is_shared_per_window() -> None:
    """La Canvas de paleta se paga una vez por ventana: una host oculta la
    pinta por clave de paleta y cada instancia consume su textura congelada;
    la Canvas de reserva propia (mismo dibujo histórico) cubre el caso sin
    árbol de ventana o con `sharePalette: false`."""
    contents = _contents(DOCK_TINT)

    assert 'objectName: "kabutoDockPaletteHost"' in contents
    assert "paletteHostComponent.createObject(" in contents
    assert "id: sharedPaletteCanvasItem" in contents
    # Canvas efectiva: la compartida si la hay, si no la de reserva.
    assert "readonly property Item paletteSourceItem:" in contents
    assert "root.sharedPaletteCanvas !== null ? root.sharedPaletteCanvas" in contents
    # Compartición activa por defecto y reserva condicionada a no tener host.
    assert "property bool sharePalette: true" in contents
    assert "active: root.paletteHostResolved && (!root.sharePalette || root.paletteHost === null)" in contents
    # El repintado compartido sólo ocurre cuando cambia la clave de paleta.
    assert "paletteKey" in contents
    # Sin singleton ni ventana extra: la host vive bajo la raíz del árbol.
    assert "pragma Singleton" not in contents
    assert "QtObject" not in contents


def test_palette_canvas_repaints_only_when_the_theme_changes() -> None:
    """Repintado manual y acotado: al cambiar palette/paletteSize se pede
    repintar y se programa la textura; sin binding continuo por fotograma."""
    contents = _contents(DOCK_TINT)

    assert "function onPaletteChanged()" in contents
    assert "function onPaletteSizeChanged()" in contents
    assert contents.count("paletteSourceItem.requestPaint();") == 2
    assert contents.count("paletteTextureSource.scheduleUpdate();") >= 2
    assert "live: false" in contents
    assert "live: true" not in contents
    assert "hideSource: true" in contents
    assert "smooth: false" in contents
    assert "recursive: false" in contents


def test_palette_canvas_keeps_the_26_theme_tokens_in_order() -> None:
    """El contrato con el shader no cambia: los mismos 26 tokens, en el
    mismo orden, en celdas Nx1 muestreadas en (i+0.5)/N."""
    contents = _contents(DOCK_TINT)
    palette = re.search(
        r"property var palette:\s*\[(.*?)\]\s*\n\s*readonly property int paletteSize",
        contents,
        re.S,
    )
    assert palette is not None
    tokens = re.findall(r"Theme\.([A-Za-z_][A-Za-z0-9_]*)", palette.group(1))
    assert tokens == [
        "m3Background", "m3OverBackground", "m3Shadow",
        "m3Surface", "m3SurfaceBright", "m3SurfaceDim",
        "m3SurfaceContainer", "m3SurfaceContainerHigh",
        "m3SurfaceContainerHighest", "m3SurfaceContainerLow",
        "m3SurfaceContainerLowest", "m3Primary", "m3Secondary",
        "m3Tertiary", "m3Red", "m3LightRed", "m3Green",
        "m3LightGreen", "m3Blue", "m3LightBlue", "m3Yellow",
        "m3LightYellow", "m3Cyan", "m3LightCyan",
        "m3Magenta", "m3LightMagenta",
    ]
    assert len(tokens) == 26


def test_css_color_helper_converts_theme_colors_for_the_canvas() -> None:
    """cssColor normaliza QColor a rgba() acotado y deja pasar strings."""
    contents = _contents(DOCK_TINT)
    start = contents.index("function cssColor(")
    end = _matching_brace(contents, contents.index("{", start))
    body = contents[start:end]

    assert 'if (value === null || value === undefined)' in body
    assert 'if (typeof value === "string")' in body
    assert "Math.round(Number(value.r) * 255)" in body
    assert "Math.round(Number(value.g) * 255)" in body
    assert "Math.round(Number(value.b) * 255)" in body
    assert "a.toFixed(3)" in body
    # Sin hex literal nuevo en el archivo (los tokens de Theme mandan).
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)


def test_dock_tint_shader_still_lazy_and_live_false() -> None:
    """El ShaderEffect de DockTint sigue tras su Loader gated por `drawing`
    y la textura del icono no se re-renderiza por fotograma."""
    contents = _contents(DOCK_TINT)

    assert "readonly property bool drawing: root.active && root.visible && root.sourceItem !== null && root.paletteSize > 0" in contents
    assert "Loader {" in contents
    assert "active: root.drawing" in contents
    assert "sourceComponent: shaderComponent" in contents
    assert contents.count("live: false") == 2
    assert "function onDrawingChanged()" in contents
    assert "iconTextureSource.scheduleUpdate();" in contents
    # Sin singleton visual compartido: cada DockTint captura su propia fuente.
    assert "pragma Singleton" not in contents
    assert "QtObject {" not in contents
