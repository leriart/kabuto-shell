"""Copia ligera de fondos animados (caché H.264 de vídeo y GIF).

El motor de Kabuto no usa mpvpaper: mantiene QtMultimedia y reduce el coste
con una única transcodificación cacheada por fondo (ancho y fps máximos, sin
ampliar), reutilizando el ffmpeg que ya necesita el backend para miniaturas y
paletas. El cambio de fondo es siempre inmediato: si la copia aún no existe se
reproduce el original con la transición normal mientras se prepara en segundo
plano, y si falla se mantiene el original sin romper la capa.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPOSITORY_ROOT / "tests" / "support"))
import wallpaper_go  # noqa: E402

SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"
LAYER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml"
LOGIC = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLogic.js"
PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
DOCS = REPOSITORY_ROOT / "CONTRIBUTING.md"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_wallpaper_logic_parses_optimize_response_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        # En el entorno de tests node está en el PATH preparado; si falta no
        # se convierte en un falso positivo silencioso.
        raise AssertionError("node no disponible")
    script = r"""
"use strict";
const L = require(process.argv[1]);
const ok = L.parseOptimize(JSON.stringify({
    ok: true, source: "/a.gif", path: "/cache/a-1920x30.mp4",
    kind: "animated", cached: false, optimized: true,
    width: 1920, fps: 30
}));
const invalid = L.parseOptimize(JSON.stringify({ ok: false }));
const broken = L.parseOptimize("no-json");
process.stdout.write(JSON.stringify({ ok, invalid, broken }));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(LOGIC)],
        capture_output=True, text=True, timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["ok"]["path"] == "/cache/a-1920x30.mp4"
    assert data["ok"]["optimized"] is True
    assert data["ok"]["width"] == 1920 and data["ok"]["fps"] == 30
    assert data["invalid"] is None
    assert data["broken"] is None


def test_wallpaper_settings_contract_for_light_cache() -> None:
    settings = contents(SETTINGS)

    for snippet in (
        "property bool optimizeMedia: true",
        "property int optimizeWidth: 1920",
        "property int optimizeFps: 30",
        "readonly property string playbackSource:",
        "readonly property bool optimizeApplies:",
        "function setOptimizeMedia(",
        "function setOptimizeWidth(",
        "function setOptimizeFps(",
        "function isSameWallpaperCacheSwap(",
        "function optimizeCommand(",
        "function scheduleOptimize(",
        "function syncPlaybackChoice(",
        "function runOptimize(",
        "function handleOptimizeExit(",
        "property var optimizedPaths: ({})",
        '"optimizeMedia": root.optimizeMedia',
        '"optimizeWidth": root.optimizeWidth',
        '"optimizeFps": root.optimizeFps',
        'root.scriptPath,\n            "optimize",',
        "id: optimizeProcess",
        "id: optimizeTimer",
        "WallpaperLogic.parseOptimize(root.optimizeStdout)",
    ):
        assert snippet in settings, snippet
    # El adaptador persiste y valida los campos nuevos.
    assert "property bool optimizeMedia: true" in settings.split(
        "JsonAdapter {", 1)[1]
    assert "adapter.optimizeMedia !== false" in settings
    assert "root.normalizeOptimizeWidth(adapter.optimizeWidth)" in settings
    assert "root.normalizeOptimizeFps(adapter.optimizeFps)" in settings
    assert '"optimizeMedia":true' in settings
    assert '"optimizeWidth":1920' in settings
    assert '"optimizeFps":30' in settings
    # El cambio nunca deja la capa vacía: si la copia no está lista se usa el
    # original al instante y no se cambia a mitad de reproducción cuando la
    # transcodificación termina (fallbackKey); las copias listas se guardan
    # por clave para reutilizarlas en cambios posteriores.
    playback = settings.split("readonly property string playbackSource:", 1)[1]
    playback = playback.split("\n    property", 1)[0]
    # El bloque llega hasta sourceFor (que sí puede devolver "" vía la
    # global vacía); lo que aquí se garantiza es que playbackSource nunca
    # devuelve "" teniendo un fondo global, y que sourceFor cae a playback.
    defined = playback.split("function sourceFor", 1)[0]
    assert 'return "";' not in defined
    assert "return root.current;" in defined
    assert "return assigned.length > 0 ? assigned : root.playbackSource;" in playback
    assert "if (root.fallbackKey === root.optimizeCacheKey)" in playback
    assert "root.optimizedSource" in playback
    assert "function syncPlaybackChoice()" in settings
    assert "root.fallbackKey = root.optimizeApplies ? key : \"\";" in settings
    assert "const cached = root.optimizeApplies" in settings
    assert "nextPaths[key] = parsed.path;" in settings
    assert "root.optimizedPaths = nextPaths;" in settings
    # En cuanto la copia está lista se usa también para el fondo actual:
    # WallpaperLayer hereda la posición y libera el decodificador original.
    exit_handler = settings.split("function handleOptimizeExit(", 1)[1].split(
        "Connections {", 1)[0]
    assert "root.fallbackKey = \"\";" in exit_handler
    assert "root.fallbackKey !== key" not in exit_handler
    assert "function isSameWallpaperCacheSwap(shown, target)" in settings
    assert "target === root.playbackSource" in settings
    # Al cambiar de fondo se elige la fuente antes de guardar/programar la
    # copia; jamás se devuelve una ruta vacía que oculte la capa.
    set_current = settings.split("function setCurrent(path)", 1)[1].split(
        "// Suelta el fondo propio", 1)[0]
    assert "root.syncPlaybackChoice();" in set_current
    assert set_current.index("root.syncPlaybackChoice();") < set_current.index(
        "root.scheduleOptimize();")


def test_wallpaper_layer_uses_the_cached_source() -> None:
    layer = contents(LAYER)

    # La fuente de cada pantalla sale de sourceFor(screenName): su fondo
    # propio en perScreen si lo tiene, o la global (playbackSource, con la
    # copia ligera cuando aplica) en caso contrario. Nunca `current` directo.
    # (En comentarios puede nombrarse playbackSource; en código, no.)
    assert "const value = WallpaperSettings.sourceFor(root.screenName);" in layer
    assert "WallpaperSettings.playbackSource;" not in layer
    assert "WallpaperSettings.current" not in layer
    # El fondo se limita a wallpaperShown (enabled + fuente + sin WE activo);
    # la ventana puede seguir mapeada sólo por el visualizador embebido.
    assert "readonly property bool wallpaperShown:" in layer
    assert "WallpaperSettings.enabled" in layer
    assert 'root.requestedSource !== ""' in layer
    assert "visible: root.wallpaperShown || root.visualizerShown" in layer
    assert "function onPlaybackSourceChanged()" in layer
    assert "function onCurrentChanged()" in layer
    assert "property int pendingSeekMs: -1" in layer
    assert "function captureCacheSwapSeek(" in layer
    assert "function applyPendingSeek(player, index)" in layer
    assert "WallpaperSettings.isSameWallpaperCacheSwap(" in layer
    assert "onSeekableChanged: root.applyPendingSeek(videoA, 0)" in layer
    assert "onSeekableChanged: root.applyPendingSeek(videoB, 1)" in layer
    assert "root.pendingSeekMs = root.captureCacheSwapSeek(target);" in layer
    assert "player.position = clamped;" in layer
    # Las imágenes fijas se decodifican al tamaño físico de la pantalla (con
    # margen para Ken Burns) y no al tamaño completo del archivo en cada
    # monitor; mosaico/centrado conservan el tamaño original.
    assert "function imageDecodeAllowed()" in layer
    assert "function imageDecodeWidth()" in layer
    assert "function imageDecodeHeight()" in layer
    assert layer.count("sourceSize.width: root.imageDecodeWidth()") == 2
    assert layer.count("sourceSize.height: root.imageDecodeHeight()") == 2
    assert "mode !== 3 && mode !== 4" in layer
    assert "ShellLayout.shellScale" in layer
    assert "QtQuick.Controls" not in layer


def test_wallpaper_panel_exposes_light_cache_controls() -> None:
    panel = contents(PANEL)

    assert 'label: "Copia ligera de vídeo y GIF"' in panel
    assert "value: WallpaperSettings.optimizeMedia" in panel
    assert "WallpaperSettings.setOptimizeMedia(" in panel
    assert 'label: "Ancho máximo"' in panel
    assert "value: WallpaperSettings.optimizeWidth" in panel
    assert "WallpaperSettings.setOptimizeWidth(" in panel
    assert 'label: "Fotogramas por segundo"' in panel
    assert "value: WallpaperSettings.optimizeFps" in panel
    assert "WallpaperSettings.setOptimizeFps(" in panel
    assert "WallpaperSettings.optimizing" in panel
    assert "WallpaperSettings.optimizeError" in panel
    assert HEX_COLOR.search(panel) is None


def test_docs_describe_the_light_cache() -> None:
    doc = contents(DOCS)
    assert "light cache" in doc.lower() or "cached" in doc.lower()
    assert "optimizeMedia" in doc
    assert "optimizeWidth" in doc and "optimizeFps" in doc


def test_backend_cli_optimizes_with_ffmpeg_and_reuses_cache(tmp_path: Path) -> None:
    home = tmp_path / "home"
    cache = tmp_path / "cache"
    bin_dir = tmp_path / "bin"
    for folder in (home, cache, bin_dir):
        folder.mkdir(parents=True, exist_ok=True)
    source = tmp_path / "clip.mp4"
    source.write_bytes(b"video-original")
    log = tmp_path / "ffmpeg.log"
    fake = bin_dir / "ffmpeg"
    fake.write_text(
        f"""#!{sys.executable}
import os, sys
args = sys.argv[1:]
with open(os.environ["FAKE_FFMPEG_LOG"], "a", encoding="utf-8") as handle:
    handle.write("\\t".join(args) + "\\n")
output = args[-1]
with open(output, "wb") as handle:
    handle.write(b"fake-mp4")
""",
        encoding="utf-8",
    )
    fake.chmod(0o755)
    env = {
        "PATH": str(bin_dir) + ":/usr/bin:/bin",
        "HOME": str(home),
        "XDG_CACHE_HOME": str(cache),
        "XDG_CONFIG_HOME": str(tmp_path / "config"),
        "FAKE_FFMPEG_LOG": str(log),
        "LC_ALL": "C.UTF-8",
        "PYTHONIOENCODING": "utf-8",
    }
    command = [
        str(wallpaper_go.binary("kabuto-wallpaper")),
        "optimize", str(source),
        "--cache", str(cache / "kabuto"),
        "--width", "1280",
        "--fps", "24",
        "--ffmpeg", str(fake),
    ]
    first = subprocess.run(  # noqa: S603
        command, env=env, capture_output=True, text=True, timeout=60, check=False,
    )
    assert first.returncode == 0, first.stderr
    payload = json.loads(first.stdout)
    assert payload["ok"] is True and payload["optimized"] is True
    assert payload["cached"] is False
    assert payload["kind"] == "video"
    assert payload["width"] == 1280 and payload["fps"] == 24
    target = Path(payload["path"])
    assert target.is_file()
    assert target.parent == cache / "kabuto" / "wallpapers" / "live"
    assert target.name.endswith("-1280x24.mp4")
    args = log.read_text(encoding="utf-8").splitlines()[0].split("\t")
    joined = " ".join(args)
    assert "-an" in args
    assert "scale='min(1280,iw)':-2:flags=lanczos" in joined
    assert "fps='min(source_fps,24)'" in joined
    assert "-c:v" in args and "libx264" in args
    assert args[-1] != str(target)  # se escribe en temporal y se renombra

    second = subprocess.run(  # noqa: S603
        command, env=env, capture_output=True, text=True, timeout=60, check=False,
    )
    assert second.returncode == 0, second.stderr
    payload2 = json.loads(second.stdout)
    assert payload2["cached"] is True
    assert payload2["path"] == payload["path"]
    assert len(log.read_text(encoding="utf-8").splitlines()) == 1

    # Un GIF también se convierte a MP4; una imagen fija devuelve su ruta.
    gif = tmp_path / "loop.gif"
    gif.write_bytes(b"gif-falso")
    gif_result = subprocess.run(  # noqa: S603
        command[:2] + [str(gif)] + command[3:],
        env=env, capture_output=True, text=True, timeout=60, check=False,
    )
    assert gif_result.returncode == 0, gif_result.stderr
    assert json.loads(gif_result.stdout)["kind"] == "animated"
    image = tmp_path / "still.png"
    image.write_bytes(b"png")
    image_result = subprocess.run(  # noqa: S603
        [str(wallpaper_go.binary("kabuto-wallpaper")), "optimize", str(image),
         "--cache", str(cache / "kabuto"), "--ffmpeg", str(fake)],
        env=env, capture_output=True, text=True, timeout=60, check=False,
    )
    assert image_result.returncode == 0, image_result.stderr
    image_payload = json.loads(image_result.stdout)
    assert image_payload["optimized"] is False
    assert image_payload["path"] == str(image)
