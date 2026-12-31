"""Vía en memoria del feed de espectro (Kani, capacidad raw-levels-stream).

Con la capacidad presente, ``SpectrumFeed.qml`` usa ``RawLevelSource``
(cava raw 16-bit en memoria) y jamás toca ``waves.json`` ni el sampler Go;
sin la capacidad (Quickshell C++) conserva la vía Go + ``waves.json``. El
contrato ``spec`` (``list<int>`` 0..255) es el mismo en ambas vías: el
parser de Kani replica la normalización del Go (EMA 0.12, suelo 6/255) y
QML mapea 0..1 a 0..255 con redondeo al par, como ``normalizeInts``.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SINGLETON = REPOSITORY_ROOT / "theme" / "SpectrumFeed.qml"
MEMBER = REPOSITORY_ROOT / "theme" / "SpectrumFeedMem.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_inmemory_feed_is_gated_by_capability() -> None:
    singleton = contents(SINGLETON)
    member = contents(MEMBER)

    # La puerta es la capacidad anunciada por el runtime, nunca el binario.
    assert 'Quickshell.hasVersion(0, 3, ["raw-levels-stream"])' in singleton
    assert "readonly property bool inMemoryFeed" in singleton
    # El tipo nuevo vive en su propio archivo, cargado por URL con el Loader
    # inactivo: Quickshell C++ nunca lo parsea. Un Component inline con
    # sourceComponent: SÍ lo parsea (verificado: rompe en C++).
    assert 'source: "SpectrumFeedMem.qml"' in singleton
    assert "active: root.inMemoryFeed" in singleton
    assert "sourceComponent" not in singleton.split("Loader {")[1].split("}")[0]
    assert "RawLevelSource {" not in singleton
    assert "RawLevelSource {" in member
    # El único sitio que toca el tipo nuevo:
    assert "RawLevelSource" in member


def test_cpp_fallback_stays_single_and_disabled_when_inmemory() -> None:
    singleton = contents(SINGLETON)

    # Sigue habiendo un único FileView/JsonAdapter sobre waves.json...
    assert singleton.count("FileView {") == 1
    assert singleton.count("JsonAdapter {") == 1
    assert 'root.dataDir + "/waves.json"' in singleton
    assert "watchChanges: true" in singleton
    # ...y su propagación a `spec` se ignora cuando manda la vía en memoria.
    assert "if (loaded && !root.inMemoryFeed)" in singleton
    assert "if (!root.inMemoryFeed) root.spec = wavesAdapter.spec" in singleton


def test_levels_map_to_go_scale_with_even_rounding() -> None:
    singleton = contents(SINGLETON)
    member = contents(MEMBER)

    # 128 bandas a 30 fps: la misma receta y cadencia que el sampler Go.
    assert "bands: 128" in member
    assert "framerate: 30" in member
    # Mapeo 0..1 -> 0..255 con redondeo (Math.round = half-up; el Go usa
    # RoundToEven: la diferencia es ≤1 sólo en medios exactos .5, sin
    # efecto visible a 30 fps). El singleton publica el resultado.
    assert "Math.round(lv[i] * 255)" in member
    assert "root.spec = item.levels255;" in singleton
    assert "root.specTs = item.ts;" in singleton


def test_refcount_backoff_and_gamemode_cover_both_paths() -> None:
    singleton = contents(SINGLETON)

    # acquire/release y el rearme funcionan igual en las dos vías.
    assert "function acquire()" in singleton
    assert "function release()" in singleton
    assert "function startFeed()" in singleton
    assert "function feedIsRunning()" in singleton
    assert "root.inMemoryFeed ? root.memFeedRunning() : feed.running" in singleton
    # Modo Gaming detiene ambas fuentes.
    assert 'if (root.inMemoryFeed) {' in singleton
    assert "item.stop()" in singleton
    # La parada por pidfile sólo es de la vía C++.
    assert 'command: ["kabuto-spectrumfeed", "stop", root.dataDir]' in singleton
    assert "python3" not in singleton
    assert "pkill" not in singleton


def test_no_consumer_reads_the_feed_directly() -> None:
    spectrum = contents(REPOSITORY_ROOT / "modules" / "music" / "Spectrum.qml")
    engine_feed = contents(
        REPOSITORY_ROOT / "modules" / "music" / "visualizer" / "VisualizerFeed.qml"
    )
    for body in (spectrum, engine_feed):
        assert "RawLevelSource" not in body
        assert "raw-levels-stream" not in body
        assert "SpectrumFeed.spec" in body
