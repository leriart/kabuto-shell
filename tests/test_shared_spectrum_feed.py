"""Feed de espectro compartido: una sola lectura en el singleton, dos vías.

``theme/SpectrumFeed.qml`` expone las bandas como ``list<int> spec`` (nunca
``property var``: en Quickshell 0.3.2 la ``QVariantList`` revienta al
convertirla a JavaScript en cada recarga). ``Spectrum.qml`` y cada
``VisualizerFeed.qml`` consumen ``SpectrumFeed.spec`` sin ``FileView``
propio, conservando sus timers (33 ms y 250/33 ms), el suavizado, el
refcount del feed, el backoff y la limpieza al destruirse.

La fuente es mutuamente exclusiva según el runtime: con la capacidad
``raw-levels-stream`` de Kani, ``RawLevelSource`` lanza ``cava`` en memoria
(sin FIFO, sin proceso Go, sin ``waves.json``); sin la capacidad
(Quickshell C++), el sampler Go publica ``waves.json`` y el único
``FileView``/``JsonAdapter`` del singleton lo lee. El watcher de la vía
C++ sólo lee: no arranca procesos. La ola lineal (``wave.json``) conserva
su propio ``FileView`` y su proceso ``--wave`` sólo mientras el estilo
``line`` la pide. El contrato público (``spec`` 0..255 + ``specTs``) no
cambia en ninguna vía.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SINGLETON = REPOSITORY_ROOT / "theme" / "SpectrumFeed.qml"
SPECTRUM = REPOSITORY_ROOT / "modules" / "music" / "Spectrum.qml"
ENGINE_FEED = (
    REPOSITORY_ROOT / "modules" / "music" / "visualizer" / "VisualizerFeed.qml"
)
MAIN_GO = (
    REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-spectrumfeed" / "main.go"
)
WAVE_GO = (
    REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-spectrumfeed" / "wave.go"
)


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_the_singleton_is_the_only_waves_reader() -> None:
    # Vía C++: un único FileView sobre waves.json, desactivado sin lector.
    singleton = contents(SINGLETON)
    spectrum = contents(SPECTRUM)
    engine_feed = contents(ENGINE_FEED)

    # Exactamente un FileView sobre waves.json en todo el frente de música.
    assert singleton.count("FileView {") == 1
    assert "FileView {" not in spectrum
    # En VisualizerFeed el único FileView restante es el de wave.json.
    assert engine_feed.count("FileView {") == 1
    assert 'root.dataDir + "/wave.json"' in engine_feed
    assert '"/waves.json"' not in spectrum
    assert '"/waves.json"' not in spectrum
    assert '"/waves.json"' not in engine_feed
    assert "images/waves.json" not in engine_feed
    assert "wavesAdapter" not in spectrum
    assert "wavesAdapter" not in engine_feed

    # El watcher del singleton conserva la receta de lectura; la ruta
    # resuelve $XDG_RUNTIME_DIR/kabuto (tmpfs) con fallback al datadir, la
    # misma resolución que runtimeWavesPath() del backend.
    assert "readonly property string wavesPath" in singleton
    assert 'path: root.wavesPath' in singleton
    assert 'Quickshell.env("XDG_RUNTIME_DIR")' in singleton
    assert 'root.dataDir + "/waves.json"' in singleton
    assert "watchChanges: true" in singleton
    assert "blockAllReads: true" in singleton
    assert "blockWrites: true" in singleton
    assert "onFileChanged: reload()" in singleton
    assert "Component.onCompleted: data()" in singleton
    assert "printErrors: false" in singleton


def test_the_singleton_exposes_bands_as_list_int() -> None:
    singleton = contents(SINGLETON)

    # Contrato público idéntico en ambas vías (nunca `property var`, que
    # revienta en Quickshell 0.3.2 al convertir la QVariantList a JS).
    assert "property list<int> spec: []" in singleton
    assert "property var spec" not in singleton
    assert "property alias spec" not in singleton
    assert "property real specTs: 0" in singleton
    # El payload sigue siendo ts + spec: el protocolo no cambia.
    assert "property real ts: 0" in singleton
    # El comentario documenta el porqué de list<int> en Quickshell 0.3.2.
    assert "0.3.2" in singleton
    assert "QJSEngine" not in singleton or "Quickshell 0.3.2" in singleton

    spectrum = contents(SPECTRUM)
    engine_feed = contents(ENGINE_FEED)
    assert "SpectrumFeed.spec" in spectrum
    assert "SpectrumFeed.spec" in engine_feed
    assert "SpectrumMath.nextLevels(" in spectrum
    assert "SpectrumMath.levelsFromBytes(SpectrumFeed.spec)" in engine_feed


def test_the_single_watcher_starts_no_processes() -> None:
    singleton = contents(SINGLETON)
    # El watcher (FileView + JsonAdapter) no arranca nada: los Process que
    # existen en el singleton son el feed Go y su parada por pidfile, fuera
    # del watcher y sólo activos en la vía C++.
    watcher = singleton.split("FileView {")[1].split("JsonAdapter {", 1)[0]
    assert "Process" not in watcher
    assert "running" not in watcher
    assert "kabuto-spectrumfeed" not in watcher
    adapter = singleton.split("JsonAdapter {")[1].split("\n        }", 1)[0]
    assert "Process" not in adapter
    assert "kabuto-spectrumfeed" not in adapter


def test_consumers_keep_their_timers_smoothing_and_refcount() -> None:
    spectrum = contents(SPECTRUM)
    engine_feed = contents(ENGINE_FEED)

    # Spectrum: timer a 33 ms, suavizado ATTACK/RELEASE y Marea intactos.
    assert "interval: 33" in spectrum
    assert "SpectrumMath.ATTACK" in spectrum
    assert "SpectrumMath.RELEASE" in spectrum
    assert "function tickMarea()" in spectrum
    assert "id: mareaShape" in spectrum
    assert "SpectrumFeed.acquire()" in spectrum
    assert "SpectrumFeed.release()" in spectrum
    assert "Component.onDestruction" in spectrum

    # VisualizerFeed: backoff 250/33 ms, ola lineal y refcount intactos.
    assert "property bool quiet: false" in engine_feed
    assert "interval: root.quiet ? 250 : 33" in engine_feed
    assert "SpectrumFeed.acquire()" in engine_feed
    assert "SpectrumFeed.release()" in engine_feed
    assert "Component.onDestruction" in engine_feed
    assert "property bool wantWaveform: false" in engine_feed
    assert '"kabuto-spectrumfeed", "--wave"' in engine_feed
    assert "running: root.active && root.wantWaveform" in engine_feed
    assert "property list<real> samples: []" in engine_feed
    assert "root.clearWave()" in engine_feed


def test_the_singleton_keeps_refcount_backoff_and_cleanup() -> None:
    singleton = contents(SINGLETON)

    assert "property int clients: 0" in singleton
    assert "function acquire()" in singleton
    assert "function release()" in singleton
    assert "function startFeed()" in singleton
    assert "property int retryDelay: 1000" in singleton
    assert "Math.min(root.retryDelay * 2, 30000)" in singleton
    assert 'command: ["kabuto-spectrumfeed", "stop", root.dataDir]' in singleton
    assert "Component.onDestruction" in singleton
    # Dos Process Go (feed + stop) para la vía C++; la vía Kani usa el
    # RawLevelSource del Loader, nunca un Process Go.
    assert singleton.count("Process {") == 2
    assert "RawLevelSource" in singleton
    assert "raw-levels-stream" in singleton
    assert "python3" not in singleton


def test_the_backend_skips_identical_frames_with_a_flat_heartbeat() -> None:
    main_go = contents(MAIN_GO)

    assert "wavesHeartbeatInterval = time.Second" in main_go
    assert "sameInts(lastPublishedSpec, spec)" in main_go
    assert "now.Sub(lastPublishedAt) < wavesHeartbeatInterval" in main_go
    assert "lastPublishedOk" in main_go
    # Primera publicación obligatoria y estado reseteable para tests.
    assert "lastPublishedSpec = nil" in main_go
    assert "func resetWavePublishState()" in main_go
    # Reloj y escritor inyectables (sin tocar wave.json ni el protocolo).
    assert "nowWaves" in main_go
    assert "writeWavesFile" in main_go
    assert "func writeWavesFileAtomic" in main_go
    publish = main_go.split("func publish(", 1)[1].split("\n}\n", 1)[0]
    assert "publishLock.Lock()" in publish
    assert "sameInts" in publish

    wave_go = contents(WAVE_GO)
    assert "wavesHeartbeatInterval" not in wave_go
    assert "sameInts" not in wave_go
    assert "waveFramePayload" in wave_go
