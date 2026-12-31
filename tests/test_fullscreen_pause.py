"""Pausa automática de fondos animados y visualizador en pantalla completa.

Cuando una ventana a pantalla completa visible cubre un monitor, se detienen
su vídeo/GIF/Ken Burns y el visualizador de audio de esa salida sin destruir
la superficie ni tocar las demás pantallas. La detección vive en
``modules/bar/FullscreenPause.js`` y se apoya en ``kabuto-wm windows``
(``fullScreen`` + ``output``) a través de ActiveWindowService.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
HELPER = REPOSITORY_ROOT / "modules" / "bar" / "FullscreenPause.js"
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "ActiveWindowService.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
WALLPAPER_LAYER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml"
WALLPAPER_SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"
WALLPAPER_PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
SHARED_VIDEO = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperSharedVideo.qml"
VISUALIZER = REPOSITORY_ROOT / "modules" / "music" / "DesktopVisualizer.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_fullscreen_pause_helper_rules_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = r"""
"use strict";
const P = require(process.argv[1]);
const windows = [
    { output: "DP-2", fullScreen: false, minimized: false, visible: true },
    { output: "DP-2", fullScreen: true, minimized: true, visible: true },
    { output: "DP-2", fullScreen: true, minimized: false, visible: false },
    { output: "", fullScreen: true, minimized: false, visible: true },
    { output: "eDP-1", fullScreen: true, minimized: false, visible: true }
];
process.stdout.write(JSON.stringify({
    dp2Before: P.isFullscreenOn(windows, "DP-2"),
    edp1: P.isFullscreenOn(windows, " eDP-1 "),
    edp2: P.isFullscreenOn(windows, "EDP-2"),
    empty: P.isFullscreenOn([{ output: "", fullScreen: true }], ""),
    invalid: P.isFullscreenOn(null, "DP-2"),
    active: P.isFullscreenOn(
        windows.concat([{ output: "DP-2", fullScreen: true,
                          minimized: false, visible: true }]),
        "dp-2"),
    normalized: P.normalizeOutputName("  DP-2  ")
}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(HELPER)],
        capture_output=True, text=True, timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["dp2Before"] is False
    assert data["edp1"] is True
    assert data["edp2"] is False
    assert data["empty"] is False
    assert data["invalid"] is False
    assert data["active"] is True
    assert data["normalized"] == "dp-2"


def test_active_window_service_exposes_fullscreen_per_output() -> None:
    service = contents(SERVICE)
    assert 'import "FullscreenPause.js" as FullscreenPause' in service
    assert "function isFullscreenOn(screenName)" in service
    assert "FullscreenPause.isFullscreenOn(root.windows, screenName)" in service


def test_shell_wires_per_screen_fullscreen_pause_to_wallpaper_and_visualizer() -> None:
    shell = contents(SHELL)
    assert re.search(
        r"delegate:\s*WallpaperLayer\s*\{[^}]*"
        r"playbackPaused:\s*WallpaperSettings\.pauseFullscreen\s*"
        r"&&\s*activeWindowService\.isFullscreenOn\(modelData\.name\)",
        shell,
        re.S,
    )
    # El visualizador ya no tiene delegate propio: su pausa viaja como
    # visualizerPaused hasta la WallpaperLayer de esa pantalla, que lo
    # reenvía al DesktopVisualizer embebido vía su Loader.
    assert "DesktopVisualizer {" not in shell
    assert re.search(
        r"delegate:\s*WallpaperLayer\s*\{[^}]*"
        r"visualizerPaused:\s*WallpaperSettings\.pauseFullscreen\s*"
        r"&&\s*activeWindowService\.isFullscreenOn\(modelData\.name\)",
        shell,
        re.S,
    )
    layer = contents(WALLPAPER_LAYER)
    assert "property bool visualizerPaused: false" in layer
    assert re.search(
        r"Loader\s*\{[^}]*id:\s*visualizerLoader[^}]*"
        r"DesktopVisualizer\s*\{[^}]*paused:\s*root\.visualizerPaused",
        layer,
        re.S,
    ) or ("paused: root.visualizerPaused" in layer
          and "DesktopVisualizer {" in layer)


def test_wallpaper_layer_pauses_playback_without_hiding_or_reloading() -> None:
    layer = contents(WALLPAPER_LAYER)
    assert "property bool playbackPaused: false" in layer
    # La ventana puede seguir mapeada sólo por el visualizador: la capa de
    # fondo (capas A/B) se limita a wallpaperShown.
    assert "readonly property bool playbackEnabled: root.wallpaperShown" in layer
    assert "&& !root.playbackPaused" in layer
    # La visibilidad de la ventana no cambia por la pausa: sólo se pausa la
    # reproducción del fondo.
    assert "visible: root.wallpaperShown || root.visualizerShown" in layer
    assert "readonly property bool wallpaperShown:" in layer
    assert "WallpaperSettings.enabled" in layer
    assert 'root.requestedSource !== ""' in layer
    assert "onPlaybackPausedChanged:" in layer
    paused = layer.split("onPlaybackPausedChanged:", 1)[1].split(
        "function mediaKind", 1
    )[0]
    assert "root.updatePlayback()" in paused
    assert "root.updateKenBurns()" in paused


def test_shared_video_freezes_one_output_without_pausing_shared_decoder() -> None:
    """Kani: fullscreen en una salida congela su relay; el hub sigue si otra demanda.

    Con fondos distintos por pantalla la demanda se agrega por (slot, url):
    pausar una salida ya no detiene el decodificador de la otra URL.
    """
    layer = contents(WALLPAPER_LAYER)
    hub = contents(SHARED_VIDEO)
    assert "function sharedRelayPaused(" in layer
    assert "relayA.paused = root.sharedRelayPaused(0)" in layer
    assert "relayB.paused = root.sharedRelayPaused(1)" in layer
    assert "function sharedSlotDemand(" in layer
    assert "root.sharedVideo.setDemand(root.screenId, 0" in layer
    # El relay de cada capa se enlaza al sink de SU url (hub por (slot,url)).
    assert "sinkForSlotUrl(0, root.sharedSlotUrl(0))" in layer
    assert "sinkForSlotUrl(1, root.sharedSlotUrl(1))" in layer
    # La pausa del decodificador sólo ocurre sin demanda de su propia URL.
    assert "sharedShouldPlayPlayer(" in hub
    assert "sharedAnyDemandForUrl(" in hub
    assert "anyDemand: root.hostActive" in hub
    # GameMode elimina la demanda de todas las pantallas (playbackEnabled).
    assert "&& !GameMode.active" in layer


def test_visualizer_stops_rendering_while_paused() -> None:
    visualizer = contents(VISUALIZER)
    assert "property bool paused: false" in visualizer
    assert "active: root.enabled && !root.paused" in visualizer
    # DesktopVisualizer ya no es PanelWindow: no hay superficie que
    # desmapear. Pausado o en silencio, `shown` pasa a false y la ventana
    # madre (WallpaperLayer) se desmapea sólo si el fondo tampoco está
    # visible; el árbol QML sigue vivo para reanudar sin recargar.
    assert "readonly property bool shown: root.enabled && !root.paused" in visualizer
    assert "!visualizerView.silenceHidden" in visualizer
    assert "readonly property bool active: root.enabled && !root.paused" in visualizer
    assert "id: visualizerView" in visualizer
    assert "PanelWindow {" not in visualizer


def test_wallpaper_settings_persist_pause_fullscreen_and_panel_toggles_it() -> None:
    settings = contents(WALLPAPER_SETTINGS)
    assert "property bool pauseFullscreen: true" in settings
    assert "function setPauseFullscreen(" in settings
    assert '"pauseFullscreen": root.pauseFullscreen' in settings
    assert "adapter.pauseFullscreen !== false" in settings
    assert "root.pauseFullscreen = nextPauseFullscreen" in settings
    assert "onPauseFullscreenChanged:" in settings
    adapter = settings.split("JsonAdapter {", 1)[1]
    assert "property bool pauseFullscreen: true" in adapter
    assert '"pauseFullscreen":true' in settings

    panel = contents(WALLPAPER_PANEL)
    assert 'label: "Pausar en pantalla completa"' in panel
    assert "value: WallpaperSettings.pauseFullscreen" in panel
    assert "WallpaperSettings.setPauseFullscreen(" in panel
