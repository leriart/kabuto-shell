"""Contrato del visualizador de audio de fondo de Kabuto Shell.

El visualizador ocupa el monitor completo embebido en la misma superficie
layer-shell que ``WallpaperLayer`` (Bottom en Plasma, Background en el
resto): ya no es una ``PanelWindow`` propia, así que queda siempre por
encima del fondo y por debajo de ventanas, barra y dock, sin depender del
orden de apilado entre dos superficies de la misma capa y sin un contexto
GL extra. Es transparente, click-through (la superficie madre impide la
entrada) y sin zona exclusiva. Los 22 estilos del port de Ryoku más Rayos
y los cinco ambientales de Caparazón (``modules/music/visualizer``) no se
recortan en una franja artificial. Se elige y configura en Configs ->
Música, persiste todas sus perillas en ``~/.config/kabuto/music-panel.json``
(con migración desde la caché la primera vez) y comparte el sampler de
cava con el modo compacto y Marea.
"""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
MUSIC = REPOSITORY_ROOT / "modules" / "music"
VISUALIZER = MUSIC / "DesktopVisualizer.qml"
ENGINE = MUSIC / "visualizer"
SETTINGS = MUSIC / "MusicSettings.qml"
SPECTRUM = MUSIC / "Spectrum.qml"
FEED = REPOSITORY_ROOT / "theme" / "SpectrumFeed.qml"
THEME_QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
SHELL = REPOSITORY_ROOT / "shell.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
VIZ_CATALOG = ENGINE / "lib" / "viz.js"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_the_visualizer_engine_files_exist() -> None:
    for name in (
        "VisualizerView.qml",
        "VisualizerMotion.qml",
        "VisualizerAuraMotion.qml",
        "VisualizerFeed.qml",
        "SpectrumField.qml",
        "AuraField.qml",
        "LightningField.qml",
        "SwellField.qml",
        "LedField.qml",
        "AuroraField.qml",
        "EmbersField.qml",
        "SparklesField.qml",
        "VizItem.qml",
        "VizHexField.qml",
        "qmldir",
        "lib/spectrum.js",
        "lib/place.js",
        "lib/aura.js",
        "lib/color.js",
        "lib/viz.js",
        "shaders/spectrum.frag",
        "shaders/spectrum.frag.qsb",
        "shaders/aura.frag",
        "shaders/aura.frag.qsb",
    ):
        path = ENGINE / name
        assert path.is_file(), f"falta {path}"
        assert path.stat().st_size > 0, f"{path} está vacío"


def test_the_visualizer_covers_the_whole_screen_without_a_strip() -> None:
    visualizer = contents(VISUALIZER)
    shell = contents(SHELL)

    # DesktopVisualizer ya no es una PanelWindow: es un Item embebido en
    # WallpaperLayer (una sola superficie por pantalla, un solo contexto
    # GL). La geometría, la exclusión y el click-through los hereda de la
    # ventana madre, que ocupa todo el monitor y no recibe entrada.
    assert "Item {" in visualizer
    assert "PanelWindow {" not in visualizer
    assert "WlrLayershell." not in visualizer
    assert "heightFraction" not in visualizer
    assert "anchors.fill: parent" in visualizer
    assert "z: 10" in visualizer
    assert "property bool enabled: false" in visualizer
    assert "property bool paused: false" in visualizer
    assert "property var settings: null" in visualizer
    assert "property var screen: null" in visualizer
    assert "readonly property bool shown:" in visualizer
    assert "readonly property bool active:" in visualizer
    assert "readonly property alias visualizerView: visualizerView" in visualizer
    # La ventana se monta entera con el motor nuevo, no con la franja de
    # Spectrum.qml.
    assert "import \"visualizer\"" in visualizer
    assert "VisualizerView {" in visualizer
    assert "Spectrum {" not in visualizer
    assert "isPlaying" not in visualizer  # en silencio manda idleWave, no MPRIS

    assert 'import "modules/music"' in shell
    assert "MusicSettings {" in shell
    # shell.qml ya no monta DesktopVisualizer directo: le pasa el cableado
    # a cada WallpaperLayer por pantalla (una superficie por pantalla).
    assert "DesktopVisualizer {" not in shell
    assert "WallpaperLayer" in shell
    assert "visualizerEnabled:" in shell
    assert "visualizerPaused:" in shell
    assert "visualizerStyle: musicSettingsStore.desktopVisualizerStyle" in shell
    assert "visualizerSettings: musicSettingsStore" in shell
    # Una instancia por pantalla; cada WallpaperLayer monta su visualizador.
    assert "model: Quickshell.screens" in shell
    assert "screen: modelData" in shell
    assert "screen: ShellLayout.primaryScreen" not in shell
    assert "musicSettingsStore.loaded" in shell
    assert "musicSettingsStore.desktopVisualizer" in shell
    assert "Quickshell.screens.length > 0" in shell


def test_the_visualizer_lives_above_wallpaper_and_behind_panels() -> None:
    visualizer = contents(VISUALIZER)
    layer = contents(REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml")

    # El visualizador no tiene superficie propia: vive dentro de la ventana
    # del fondo (Bottom en Plasma / Background en el resto), por encima de
    # la imagen/vídeo y por debajo de ventanas, barra y paneles.
    assert "PanelWindow {" not in visualizer
    assert "z: 10" in visualizer
    assert "import \"../music\"" in layer
    assert "WlrLayer.Bottom : WlrLayer.Background" in layer
    assert "WlrLayershell.layer: WallpaperSettings.plasmaSession" in layer
    assert "id: visualizerLoader" in layer
    assert "DesktopVisualizer {" in layer
    # Sólo hay una superficie por pantalla: el Loader y la capa comparten
    # ventana, así que el visualizador siempre pinta sobre el fondo.
    assert "visible: root.wallpaperShown || root.visualizerShown" in layer
    assert "readonly property bool visualizerShown:" in layer


def test_the_settings_persist_the_background_visualizer_and_legacy_styles() -> None:
    settings = contents(SETTINGS)

    assert "property bool desktopVisualizer: false" in settings
    assert 'property string desktopVisualizerStyle: "bars"' in settings
    assert "function setDesktopVisualizer(" in settings
    assert "function setDesktopVisualizerStyle(" in settings
    assert "function setDesktopVisualizerMode(" in settings
    assert "function canonicalStyle(" in settings
    assert 'if (value === "waves")' in settings
    assert 'return "wave"' in settings
    assert 'if (value === "solid")' in settings
    assert 'return "bars"' in settings
    assert 'if (value === "circle")' in settings
    assert 'return "orb"' in settings
    assert "adapter.desktopVisualizer = root.desktopVisualizer" in settings
    assert "adapter.desktopVisualizerStyle = root.desktopVisualizerStyle" in settings
    adapter = settings.split("JsonAdapter {", 1)[1]
    assert "property bool desktopVisualizer: false" in adapter
    assert 'property string desktopVisualizerStyle: "bars"' in adapter
    assert "adapter.desktopVisualizer === true" in settings
    assert "adapter.desktopVisualizerStyle" in settings
    assert "root.setDesktopVisualizerStyle(style)" in settings
    assert "function save(" in settings
    assert "file.writeAdapter()" in settings
    assert "objectName" not in adapter
    # El ensure de oleada 1 pasa el JSON por defecto como literal Go, sin
    # comillas escapadas para bash.
    assert '"desktopVisualizer":false' in settings
    assert '"kabuto-state", "ensure", root.settingsPath' in settings


def test_configs_offer_the_22_styles_and_all_visualizer_controls() -> None:
    panel = contents(PANEL)
    catalog = contents(VIZ_CATALOG)

    # Los 22 estilos canónicos están en el catálogo y la UI los pinta desde él.
    for key in ("bars", "split", "dots", "segments", "wave", "ribbon",
                "curtain", "line", "helix", "sparks", "frame", "radial",
                "orb", "spiral", "petals", "aura", "lightning",
                "swell", "led", "aurora", "embers", "sparkles",
                "glassSwell", "glassSolid", "glassSegments", "rain",
                "scope", "lava", "retrowave"):
        assert f'key: "{key}"' in catalog
    assert catalog.count("{ key:") == 29
    assert "readonly property var desktopVisualizerRows: Viz.styles" in panel
    assert "model: root.desktopVisualizerRows" in panel
    assert "29 estilos" in panel
    # Tarjeta propia a ancho completo, fácil de encontrar en Configs.
    assert "ConfigCard {" in panel
    assert "id: visualizerCard" in panel
    assert 'title: "Visualizador de audio"' in panel
    assert 'text: "Estilo y ajustes"' in panel
    assert 'label: "Visualizador de fondo"' in panel
    assert "root.musicSettings.setDesktopVisualizer(" in panel
    assert "!root.musicSettings.desktopVisualizer" in panel
    assert "setDesktopVisualizerStyle(" in panel
    # Secciones y controles clave del bloque de música.
    for text in (
        'text: "Estilo"',
        'text: "Colocación"',
        'text: "Color"',
        'text: "Reproducción"',
        'text: "Forma"',
        'text: "Campo"',
        'label: "Ancho"',
        'label: "Alto"',
        'label: "Giro"',
        'label: "Bandas"',
        'label: "Esquinas"',
        'label: "Segmentos"',
        'label: "Grosor"',
        'text: "Crecimiento"',
        'label: "Rotación"',
        'label: "Reflejo"',
        'label: "Brillo"',
        'label: "Ganancia"',
        'label: "Suavizado"',
        'label: "Inclinación X"',
        'label: "Inclinación Y"',
        'text: "Nivelar inclinación"',
        'label: "Onda en silencio"',
        'text: "Fotogramas"',
        'label: "Adaptativo"',
        'label: "Degradado"',
        'label: "Color base"',
        'label: "Segundo color"',
        'label: "Campo 2"',
        'label: "Campo 3"',
        'text: "Seguir la paleta del tema"',
        'text: "Espejo"',
        'text: "Picos"',
        'text: "Voltear"',
        'label: "Movimiento"',
        'label: "Material"',
        'label: "Efecto"',
        'label: "Modo de color"',
        'label: "Flujo"',
        'label: "Perfil"',
        'label: "Alcance"',
        'label: "Tramo"',
        'label: "Desvanecido"',
        'label: "Radio de esquina"',
        'label: "Mezcla de esquina"',
        'label: "Fuerza del efecto"',
        'label: "Deriva de color"',
        'label: "Opacidad del campo"',
        'label: "Opacidad del cuerpo"',
        'label: "Cresta"',
        'label: "Difusión del brillo"',
        'label: "Rango de audio"',
        'label: "Ancho del cuerpo"',
        'label: "Detalle"',
        'label: "Impulso de graves"',
        'label: "Impulso de agudos"',
        'label: "Golpe transitorio"',
        'label: "Brillo de golpe"',
        'label: "Compresión"',
        'label: "Sensibilidad"',
        'label: "Velocidad de movimiento"',
        'label: "Deriva en reposo"',
        'label: "Ataque"',
        'label: "Caída"',
        'label: "Acento del perfil"',
    ):
        assert text in panel, f"falta el control {text!r} en Configs > Visualizador de audio"
    # Botones de colocación de Ryoku.
    for label in ("Centro", "Cuadrado", "Ancho completo", "Arriba", "Medio", "Abajo"):
        assert f'label: "{label}"' in panel
    # Las filas que no aplican se ocultan como en Ryoku.
    assert "visible: !root.vizAura" in panel
    assert "visible: root.vizAura" in panel
    assert "visible: root.vizShapeSet" in panel
    assert "visible: root.vizGrowSet" in panel
    assert "visible: root.vizPolarSet" in panel
    assert "visible: root.vizSegSet" in panel
    assert "visible: root.vizReflSet" in panel
    assert "visible: root.vizBloomSet" in panel
    assert "Viz.isAmbient(root.vizStyle)" in panel
    assert "!root.vizAmbient" in panel
    # La tarjeta crece con su contenido y el Flickable del panel no recorta.
    assert "height: implicitHeight" in panel
    assert "contentHeight: body.implicitHeight" in panel
    # El modo compacto (Vinilo/Cassette) sigue en la misma tarjeta.
    assert "root.musicSettings.setVisualizer(musicOption.modelData.key)" in panel
    assert "model: root.visualizerRows" in panel


def test_the_sampler_is_shared_by_active_spectra() -> None:
    feed = contents(FEED)
    spectrum = contents(SPECTRUM)
    engine_feed = contents(ENGINE / "VisualizerFeed.qml")
    qmldir = contents(THEME_QMLDIR)

    assert "singleton SpectrumFeed 1.0 SpectrumFeed.qml" in qmldir
    assert "property int clients: 0" in feed
    assert "function acquire()" in feed
    assert "function release()" in feed
    assert "kabuto-spectrumfeed" in feed
    assert "python3" not in feed
    assert "root.clients === 1" in feed
    assert "root.clients === 0" in feed
    assert "SpectrumFeed.acquire()" in spectrum
    assert "SpectrumFeed.release()" in spectrum
    assert "SpectrumFeed.acquire()" in engine_feed
    assert "SpectrumFeed.release()" in engine_feed
    # El frame ya no se lee por consumidor: lo lee el singleton una vez y
    # cada VisualizerFeed consume SpectrumFeed.spec sin FileView propio.
    assert "waves.json" in feed
    assert "property list<int> spec: []" in feed
    assert "SpectrumFeed.spec" in spectrum
    assert "SpectrumFeed.spec" in engine_feed
    assert '"/waves.json"' not in spectrum
    assert '"/waves.json"' not in engine_feed
    assert "wavesAdapter" not in spectrum
    assert "wavesAdapter" not in engine_feed
    assert 'import "../../../theme"' in engine_feed
    # H2: backoff en silencio a 250 ms, alimentado por la vista. El reload
    # de waves.json vive en el watcher único del singleton; en
    # VisualizerFeed sólo queda el de wave.json (ola lineal).
    assert "property bool quiet: false" in engine_feed
    assert "interval: root.quiet ? 250 : 33" in engine_feed
    assert "onFileChanged: reload()" in feed
    assert 'root.dataDir + "/wave.json"' in engine_feed
    assert "quiet: root.silenceHidden" in contents(ENGINE / "VisualizerView.qml")


def test_the_compact_and_marea_visualizers_stay_intact() -> None:
    """El port no toca Spectrum.qml: compacto y Marea conservan su contrato."""
    spectrum = contents(SPECTRUM)
    assert "property bool symmetric: false" in spectrum
    assert "property bool mareaStyle: false" in spectrum
    assert "property bool solidStyle: false" in spectrum
    assert "SpectrumMath.nextLevels(" in spectrum
    assert "interval: 33" in spectrum
    assert "id: mareaShape" in spectrum


def test_the_resampling_does_not_scale_levels_as_bytes() -> None:
    """Los niveles ya vienen en 0..1: no se dividen otra vez entre 255."""
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = """
const fs = require("node:fs");
const vm = require("node:vm");
const path = process.argv[1];
const source = fs.readFileSync(path, "utf8")
    .replace(/^\\s*\\.pragma\\s+library\\s*$/m, "");
const context = vm.createContext({});
vm.runInContext(source, context);
const out = context.resampleLevels([0, 1], 3);
console.log(out.map((value) => Number(value.toFixed(6))).join(":"));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(MUSIC / "SpectrumMath.js")],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "0:0.5:1"
