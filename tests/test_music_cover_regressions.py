"""Regresiones de la carátula del cassette y del fundido de carátulas.

- El Canvas que muestrea el color dominante no puede estar con ``visible:
  false``: Qt Quick no pinta los items invisibles, ``onPaint`` nunca corría y
  el color caía siempre al de reserva.
- ``CrossfadeImage`` debe cancelar siempre la salida al mostrar arte y limpiar
  sólo la capa que capturó, sin vaciar el frontal nuevo tras un swap rápido.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CASSETTE = REPOSITORY_ROOT / "modules" / "music" / "CassetteCover.qml"
CROSSFADE = REPOSITORY_ROOT / "modules" / "music" / "CrossfadeImage.qml"


def contents(path: Path) -> str:
    """Devuelve el contenido de un archivo del repositorio."""
    return path.read_text(encoding="utf-8")


def sampler_block() -> str:
    """Aísla el bloque del Canvas que saca el color de la carátula."""
    cover = contents(CASSETTE)
    start = cover.index("id: sampler")
    end = cover.index("// Carrete:", start)
    return cover[start:end]


def test_the_sampler_canvas_stays_rendered_but_invisible() -> None:
    """El Canvas debe seguir en el grafo con opacidad casi nula.

    Con ``visible: false`` Qt no lo renderiza, no corre ``onPaint`` y
    ``getImageData`` nunca se llama.
    """
    block = sampler_block()

    assert re.search(r"^\s*visible:\s*true\s*$", block, re.M)
    assert not re.search(r"^\s*visible:\s*false\s*$", block, re.M)
    match = re.search(r"^\s*opacity:\s*([0-9.]+)\s*$", block, re.M)
    assert match, "el Canvas debe ocultarse con opacidad, no con visible:false"
    opacity = float(match.group(1))
    assert 0 < opacity <= 0.01
    assert "renderTarget: Canvas.Image" in block


def test_the_sampler_reads_pixels_after_the_image_loads() -> None:
    """El muestreo pide pintar cuando la imagen está lista y lee sus píxeles."""
    block = sampler_block()

    assert "function syncPoll()" in block
    assert "if (!isImageLoaded(src))" in block
    assert "loadImage(src);" in block
    assert "onImageLoaded:" in block
    assert "requestPaint()" in block
    assert 'var ctx = getContext("2d")' in block
    assert "ctx.drawImage(src, 0, 0, width, height)" in block
    assert "ctx.getImageData(0, 0, width, height).data" in block


def test_show_always_cancels_fade_out_before_returning_early() -> None:
    """Volver a la misma URL durante fadeOut no deja que la salida la vacíe."""
    fade = contents(CROSSFADE)
    show = fade.split("function show(url)", 1)[1].split(
        "function finishFadeOut()", 1
    )[0]
    cancel = fade.split("function cancelFadeOut()", 1)[1].split(
        "// Carga un arte nuevo", 1
    )[0]

    assert show.index("cancelFadeOut();") < show.index("if (url === front.source)")
    assert "fadeOut.stop();" in cancel
    assert "target.enter = 1" in cancel
    same_url_branch = show.split("if (url === front.source)", 1)[1].split(
        "// Si entraba un arte", 1
    )[0]
    assert "front.enter = 1" in same_url_branch
    assert "return;" in same_url_branch


def test_fade_out_cleans_only_the_layer_it_captured() -> None:
    """La salida no usa ``cf.front`` dinámico al terminar."""
    fade = contents(CROSSFADE)
    fadeout = fade.split("id: fadeOut", 1)[1].split("Image {", 1)[0]
    finish = fade.split("function finishFadeOut()", 1)[1].split(
        "// El arte de atrás", 1
    )[0]

    assert "cf.front.source = \"\"" not in fadeout
    assert "cf.fadeOutLayer = cf.front;" in fadeout
    assert "fadeOutAnim.target = cf.fadeOutLayer;" in fadeout
    assert "script: cf.finishFadeOut()" in fadeout
    assert "target === front" in finish
    assert "target.source.toString() === source" in finish
    assert 'target.source = ""' in finish


def test_crossfade_keeps_its_transitions_and_curves() -> None:
    """Las curvas y duraciones del fundido se conservan."""
    fade = contents(CROSSFADE)
    fadeout = fade.split("id: fadeOut", 1)[1].split("Image {", 1)[0]

    assert "property int duration: 480" in fade
    assert "script: cf.swap()" in fade
    assert "duration: cf.duration" in fadeout
    assert "easing.type: Easing.OutQuart" in fadeout
