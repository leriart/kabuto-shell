"""Presupuesto de memoria de render en los archivos calientes de la shell.

Fija, archivo a archivo, las decisiones de GPU/RAM derivadas de la
documentación oficial de Qt 6 / Quickshell:

- `Image.mipmaps` por defecto es `false` y mipmap cuesta al inicializar y
  al renderizar, además de excluir la textura del atlas global y romper
  el batching del scene graph. Sólo tiene sentido donde hay reducción
  real (imagen grande mostrada pequeña) con coste asumido a conciencia.
- `MultiEffect`: blur y sombra son los efectos más pesados; el rango
  documentado de `blurMax` es 2..64 y `blurMultiplier` extiende el radio
  sin más lookups. Cambiar `blurMax`, `blurEnabled`, `maskEnabled`,
  `shadowEnabled` o el padding **durante** una animación recompila el
  shader o redimensiona el ítem: prohibido en valores animados.
- `layer.enabled` (FBO offscreen) cuesta `width × height × 4` en GPU y no
  se puede batchear; debe activarse sólo con el efecto visible y durante
  su duración (documentación de `Item`).

Fuentes:
- https://doc.qt.io/qt-6/qml-qtquick-image.html
- https://doc.qt.io/qt-6/qml-qtquick-item.html
- https://doc.qt.io/qt-6/qml-qtquick-effects-multieffect.html
- https://doc.qt.io/qt-6/qtquick-visualcanvas-scenegraph-renderer.html
- https://doc.qt.io/qt-6/qtquick-performance.html
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
WALLPAPER_LAYER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml"
LINE_ICON = REPOSITORY_ROOT / "modules" / "icons" / "LineIcon.qml"
TEXTURE_MEDIA = REPOSITORY_ROOT / "components" / "TextureMedia.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_fixed_wallpaper_layers_bound_mipmaps_to_scaling_mode() -> None:
    """Fondo fijo: mipmaps sólo si el modo conserva y reduce el original.

    Recortar/ajustar decodifica al tamaño físico + margen Ken Burns y no
    necesita otra cadena (~+33 % VRAM por pantalla). Mosaico/centrado sí
    conserva el original para repetirlo o respetar su tamaño: allí mipmap
    sigue activo porque hay reducción real. `cache: false` evita que un
    fondo grande desaloje las imágenes pequeñas de UI de la caché común.
    """
    layer = contents(WALLPAPER_LAYER)
    fixed = re.findall(r"Image \{[^}]*id: image[AB][^}]*\}", layer, re.S)

    assert len(fixed) == 2
    for block in fixed:
        assert "sourceSize.width: root.imageDecodeWidth()" in block
        assert "sourceSize.height: root.imageDecodeHeight()" in block
        assert "asynchronous: true" in block
        assert "mipmap: !root.imageDecodeAllowed()" in block
        assert "cache: false" in block
    assert "1.12" in layer  # margen de decodificación documentado
    assert "function imageDecodeAllowed()" in layer
    assert "function imageDecodeWidth()" in layer
    assert "function imageDecodeHeight()" in layer
    # No queda una activación incondicional; AnimatedImage/vídeo no cambian.
    assert "mipmap: true" not in layer


def test_line_icon_linear_and_pixel_without_mipmaps_but_with_gated_layer() -> None:
    """Icono propio: `sourceSize` ya es el tamaño pintado.

    Sin mipmap en lineal ni en pixel, la textura puede entrar al atlas y
    batchearse con el resto de la barra/dock. Los escalados sobre
    `LineIcon` en estado actual amplían (≤·1.08) o igualan; el único
    encogido (colapso de bandeja a 0.7) funde a opacidad 0 a la vez.
    Se conservan `smooth`, rasterizado físico y el gateo de la capa
    offscreen a icono visible/opaco/con tinte.
    """
    icon = contents(LINE_ICON)

    assert "mipmap: false" in icon
    assert "mipmap: !root.usePixel" not in icon
    assert "smooth: !root.usePixel" in icon
    assert "sourceSize.width: root.usePixel ? 16 : root.linePixelSize" in icon
    assert "sourceSize.height: root.usePixel ? 16 : root.linePixelSize" in icon
    assert "layer.enabled: root.effectActive" in icon
    assert "layer.enabled: true" not in icon
    assert "autoPaddingEnabled: false" in icon


def test_texture_media_bounds_still_images_but_keeps_full_atlas_grid() -> None:
    """Textura: póster/imagen acotados; atlas completo y sin cota.

    Acotar por superficie el atlas recortaría celdas lejanas (la ventana
    de recorte se desplaza por toda la rejilla). Lo acotado paga sin
    cadena mipmap: ya está al tamaño pintado.
    """
    media = contents(TEXTURE_MEDIA)

    assert media.count("sourceSize.width: root.boundedWidth") == 2
    assert media.count("sourceSize.height: root.boundedHeight") == 2
    assert "ShellLayout.shellScale" in media
    assert media.count("mipmap: false") == 2
    assert "mipmap: true" not in media
    atlas = media.split("id: atlasImage", 1)[1].split("}", 1)[0]
    assert "sourceSize" not in atlas
    assert "cache: true" in atlas


def test_music_ambient_blur_stays_within_documented_budget() -> None:
    """Ambient de Música: `blurMax` ≤ 64 compensado con `blurMultiplier`.

    `blurMax: 110` estaba fuera del rango recomendado (2..64) y
    multiplicaba los lookups por píxel sobre toda la tarjeta. El radio
    efectivo se mantiene extendiendo con `blurMultiplier`, sin taps
    extra. `autoPaddingEnabled: false` es seguro aquí: el margen -80 ya
    sobra y `ClippingRectangle` recorta al radio de la tarjeta, así el
    layer no crece. El layer sólo vive con la categoría activa.
    """
    menu = contents(SECOND_MENU)
    ambient = menu.split("id: musicAmbient", 1)[1].split("id: rail", 1)[0]
    effects = re.findall(r"MultiEffect \{([^}]*)\}", ambient, re.S)

    assert len(effects) == 1
    effect = effects[0]
    blur_max = re.search(r"blurMax:\s*(\d+)", effect)
    assert blur_max is not None
    budget = int(blur_max.group(1))
    assert 2 <= budget <= 64
    assert budget == 48
    assert "blurMultiplier: 1.0" in effect
    assert "autoPaddingEnabled: false" in effect
    assert "blur: 1.0" in effect
    assert "blurEnabled: true" in effect
    assert "anchors.margins: -80" in ambient
    assert "decodeSize: 320" in ambient
    assert "layer.enabled: musicAmbient.opacity > 0" in ambient
    assert "radius: root.cardRadius" in ambient


def test_no_runtime_shader_churn_or_unconditional_layers_in_budget_files() -> None:
    """Sin recompilaciones de shader en caliente ni FBO incondicionales.

    Cambiar `blurMax`/`blurEnabled`/`maskEnabled`/`shadowEnabled` o el
    padding durante una animación recompila el shader o redimensiona el
    ítem (notas de rendimiento de MultiEffect). En estos archivos esos
    valores son constantes de presupuesto, fijos en el código.
    """
    for path in (WALLPAPER_LAYER, LINE_ICON, TEXTURE_MEDIA, SECOND_MENU):
        text = contents(path)
        for forbidden in (
            "blurMax: root.",
            "blurEnabled: root.",
            "maskEnabled: root.",
            "shadowEnabled: root.",
            "autoPaddingEnabled: root.",
        ):
            assert forbidden not in text, f"{path.name}: {forbidden}"

    second = contents(SECOND_MENU)
    assert "layer.enabled: true\n            layer.effect: MultiEffect" not in second.split(
        "id: musicAmbient", 1
    )[1].split("id: rail", 1)[0]
    assert "gc()" not in contents(WALLPAPER_LAYER)
    assert "gc()" not in contents(TEXTURE_MEDIA)
