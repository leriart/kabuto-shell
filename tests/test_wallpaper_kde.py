"""Plugin de fondos de Kabuto para Plasma 6 y sincronizador shell→KDE.

Las pruebas no arrancan Plasma ni hablan con el bus real: los ``qdbus6``,
``gdbus`` y ``dbus-send`` falsos viven en un ``tmp_path`` y registran sus
argumentos. Todo el XDG es temporal; nunca se escribe en el host.
"""

from __future__ import annotations

import importlib.util
import json
import os
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PLUGIN = (
    REPOSITORY_ROOT
    / "integration"
    / "kde"
    / "plasma"
    / "wallpapers"
    / "org.kabuto.shell.wallpaper"
)
MAIN_QML = PLUGIN / "contents" / "ui" / "main.qml"
MEDIA_QML = PLUGIN / "contents" / "ui" / "MediaLayer.qml"
CORE_JS = PLUGIN / "contents" / "ui" / "WallpaperCore.js"
CONFIG_XML = PLUGIN / "contents" / "config" / "main.xml"
METADATA = PLUGIN / "metadata.json"
SYNC_SCRIPT = REPOSITORY_ROOT / "scripts" / "kde-wallpaper-sync.py"
KCFG_NS = "{http://www.kde.org/standards/kcfg/1.0}"


def _load_sync() -> Any:
    spec = importlib.util.spec_from_file_location(
        "kabuto_kde_wallpaper_sync_test", SYNC_SCRIPT
    )
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


SYNC = _load_sync()


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


# ── Plugin KDE ───────────────────────────────────────────────────────────


def test_plugin_metadata_and_config_entries() -> None:
    metadata = json.loads(contents(METADATA))
    assert metadata["KPackageStructure"] == "Plasma/Wallpaper"
    plugin = metadata["KPlugin"]
    assert plugin["Id"] == "org.kabuto.shell.wallpaper"
    assert plugin["Name"] == "Kabuto Shell"
    assert plugin["License"] == "GPL-3.0-or-later"
    assert plugin["EnabledByDefault"] is True
    assert metadata["X-KDE-ParentApp"] == "org.kde.plasmashell"

    root = ET.fromstring(contents(CONFIG_XML))  # noqa: S314
    assert root.tag == f"{KCFG_NS}kcfg"
    entries = {
        entry.attrib["name"]: entry
        for entry in root.findall(f".//{KCFG_NS}entry")
    }
    assert set(entries) == {
        "Path", "Transition", "DurationMs", "KenBurns", "FillMode",
        "Transparent",
    }
    assert entries["Path"].attrib["type"] == "String"
    assert entries["Transition"].attrib["type"] == "String"
    assert entries["DurationMs"].attrib["type"] == "int"
    assert entries["KenBurns"].attrib["type"] == "bool"
    assert entries["FillMode"].attrib["type"] == "int"
    assert entries["Transparent"].attrib["type"] == "bool"
    defaults = {
        name: (entry.find(f"{KCFG_NS}default").text or "")
        for name, entry in entries.items()
    }
    assert defaults == {
        "Path": "",
        "Transition": "fade",
        "DurationMs": "300",
        "KenBurns": "false",
        "FillMode": "2",
        "Transparent": "false",
    }


def test_plugin_uses_wallpaper_item_and_config_without_controls() -> None:
    main = contents(MAIN_QML)
    assert "import QtQuick" in main
    assert "import org.kde.plasma.plasmoid" in main
    assert "WallpaperItem {" in main
    assert "QtQuick.Controls" not in main
    assert 'import "WallpaperCore.js" as Core' in main
    assert "root.configuration.Path" in main
    assert "root.configuration.Transition" in main
    assert "root.configuration.DurationMs" in main
    assert "root.configuration.KenBurns" in main
    assert "root.configuration.FillMode" in main
    assert "root.configuration.Transparent" in main
    assert "transparentMode" in main
    assert "onTransparentModeChanged" in main
    # Dos capas propias con su propia fuente.
    assert main.count("MediaLayer {") == 2
    assert "id: layerA" in main and "id: layerB" in main
    assert "root.resetLayer(oldLayer)" in main
    assert "function loadInitial(target)" in main
    assert "function startLoading(target)" in main
    assert "function cancelLoading()" in main
    assert "function syncTarget()" in main
    assert "function abortAll()" in main
    assert "pendingTarget" in main
    assert "root.loadInitial(target)" in main
    # Espera ready + 120 ms de asentamiento + timeout de 3 s.
    assert "interval: 120" in main
    assert "interval: 3000" in main
    assert 'root.phase = "settling"' in main
    assert "settleTimer.restart()" in main
    assert "safetyTimer.restart()" in main
    assert "function onSafetyTimeout(" in main
    assert "function layerReady(" in main
    assert "function layerFailed(" in main
    # Transición solapada tipo Ax-Less: la nueva entra encima sobre la vieja
    # opaca, sin hueco oscuro entre fondos.
    assert "ParallelAnimation {" in main
    assert "id: swapAnimation" in main
    assert "SequentialAnimation {" not in main
    assert "id: leavePhase" not in main
    assert "id: enterPhase" not in main
    assert "ParallelAnimation {\n        id: swapAnimation" in main
    swap = main.split("id: swapAnimation", 1)[1].split("id: safetyTimer", 1)[0]
    assert "Easing.OutCubic" in swap
    assert "easing.type: root.incomingScaleEasing" in swap
    assert "animNewOpacity" in swap
    assert "animNewScale" in swap
    assert "animNewOffset" in swap
    assert "animOld" not in main
    assert "Easing.OutBack" in main
    assert "layer.z = 1" in main
    assert "currentFront.z = 0" in main
    assert "oldLayer.z = 0" in main
    assert "newLayer.z = 1" in main
    assert "oldLayer.opacity = 1" in main
    assert "newLayer.z = 0" in main
    assert "Qt.callLater(root.syncTarget)" in main
    assert "Core.transitionSpec(" in main
    assert "Core.transitionPhaseDuration(" in main
    assert "kenBurns" in main
    assert "onContentFailed" in main
    assert "fillMode" in main


def test_plugin_media_layer_renders_image_gif_and_muted_video() -> None:
    media = contents(MEDIA_QML)
    assert "import QtQuick" in media
    assert "import QtMultimedia" in media
    assert 'import "WallpaperCore.js" as Core' in media
    assert "QtQuick.Controls" not in media
    assert "Image {" in media
    assert "MediaPlayer {" in media
    assert "VideoOutput {" in media
    assert "AudioOutput {" in media
    # GIF y vídeo usan el mismo reproductor (como Ax-Less), no AnimatedImage.
    assert "AnimatedImage {" not in media
    assert "readonly property bool mediaKind" in media
    assert "muted: true" in media
    assert "volume: 0" in media
    assert "loops: MediaPlayer.Infinite" in media
    assert "Image.PreserveAspectCrop" in media
    assert "VideoOutput.PreserveAspectCrop" in media
    assert "asynchronous: true" in media
    assert "cache: false" in media
    assert "Core.fileUrl(layer.sourcePath)" in media
    assert "Image.Ready" in media
    assert "MediaPlayer.LoadedMedia" in media
    assert "AnimatedImage.Ready" not in media
    assert "onSourceChanged: layer.updatePlayback()" in media
    assert "MediaPlayer.BufferedMedia" in media
    assert "MediaPlayer.InvalidMedia" in media
    assert "onErrorOccurred" in media
    assert "contentReady" in media
    assert "contentFailed" in media
    assert "function reset()" in media
    assert "videoPlayer.stop()" in media
    assert "Image.Error" in media
    assert "AnimatedImage.Error" not in media
    assert "Easing.InOutSine" in media


def test_plugin_core_logic_with_node() -> None:
    node = _node()
    script = r"""
"use strict";
const C = require(process.argv[1]);
const spec = C.transitionSpec("zoom", 0.97, 1.0);
const plan = C.transitionPlan("slide", 900, 0.97, 1.0);
const out = {
    kinds: {
        image: C.kindFor("/tmp/foto.JPG"),
        png: C.kindFor("fondo.png"),
        gif: C.kindFor("/tmp/anim.GIF"),
        video: C.kindFor("clip.webm"),
        unknown: C.kindFor("sin_extension")
    },
    url: C.fileUrl("/home/deck/Mis Fondos/fondo #1.png"),
    sameUrl: C.fileUrl("file:///tmp/a.png"),
    clamp: {
        low: C.clampDuration(100, 700),
        high: C.clampDuration(3000, 700),
        invalid: C.clampDuration("nope", 700),
        phase700: C.transitionPhaseDuration(700, 700),
        phaseMax: C.transitionPhaseDuration(1500, 700)
    },
    transition: {
        normalize: C.normalizeTransition("Zoom"),
        invalid: C.normalizeTransition("nope"),
        settle: C.SETTLE_MS,
        safety: C.READY_TIMEOUT_MS,
        spec: spec,
        plan: plan
    }
};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(CORE_JS)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["kinds"] == {
        "image": "image",
        "png": "image",
        "gif": "animated",
        "video": "video",
        "unknown": "image",
    }
    assert data["url"] == (
        "file:///home/deck/Mis%20Fondos/fondo%20%231.png"
    )
    assert data["sameUrl"] == "file:///tmp/a.png"
    assert data["clamp"] == {
        "low": 200,
        "high": 1500,
        "invalid": 700,
        "phase700": 933,
        "phaseMax": 2000,
    }
    transition = data["transition"]
    assert transition["normalize"] == "zoom"
    assert transition["invalid"] == "fade"
    assert transition["settle"] == 120
    assert transition["safety"] == 3000
    spec = transition["spec"]
    assert spec["incoming"]["scaleFrom"] == 0.97
    assert spec["incoming"]["scaleTo"] == 1.0
    assert spec["outgoing"]["scaleTo"] == pytest.approx(1.04)
    assert spec["curves"]["outgoing"]["opacity"] == "InOutCubic"
    assert spec["curves"]["incoming"]["opacity"] == "OutCubic"
    assert spec["curves"]["incoming"]["scale"] == "OutBack"
    plan = transition["plan"]
    assert plan["mode"] == "slide"
    assert plan["durationMs"] == 900
    assert plan["phaseDurationMs"] == 1200
    assert plan["settleMs"] == 120
    assert plan["safetyTimeoutMs"] == 3000
    assert plan["incoming"]["offsetFrom"] > 0


# ── Sincronizador shell → KDE ────────────────────────────────────────────


def _write_fake_tool(
    bin_dir: Path,
    name: str,
    log_path: Path,
    *,
    fail: bool = False,
) -> Path:
    script = bin_dir / name
    script.write_text(
        f"""#!{sys.executable}
import json, os, sys
log = os.environ.get("FAKE_DBUS_LOG", {str(log_path)!r})
if log:
    with open(log, "a", encoding="utf-8") as handle:
        handle.write(json.dumps({{
            "tool": {name!r},
            "args": sys.argv[1:],
        }}) + "\\n")
if os.environ.get("FAKE_DBUS_FAIL_" + {name!r}.upper().replace("-", "_")) == "1":
    raise SystemExit(1)
if {fail!r}:
    raise SystemExit(2)
raise SystemExit(0)
""",
        encoding="utf-8",
    )
    script.chmod(0o755)
    return script


def _make_env(
    tmp_path: Path,
    *,
    plasma: bool = True,
    plugin: bool = True,
    qdbus: bool = True,
    plugin_id: str = "org.kabuto.shell.wallpaper",
) -> tuple[dict[str, str], dict[str, Path]]:
    home = tmp_path / "home"
    config = tmp_path / "config"
    cache = tmp_path / "cache"
    data = tmp_path / "data"
    dirs = tmp_path / "sys-share"
    bin_dir = tmp_path / "bin"
    logs = tmp_path / "logs"
    for folder in (home, config, cache, data, dirs, bin_dir, logs):
        folder.mkdir(parents=True, exist_ok=True)
    if plugin:
        target = data / "plasma" / "wallpapers" / plugin_id
        shutil.copytree(PLUGIN, target)
    log = logs / "dbus.jsonl"
    ffmpeg_log = logs / "ffmpeg.jsonl"
    if qdbus:
        _write_fake_tool(bin_dir, "qdbus6", log)
    ffmpeg = bin_dir / "ffmpeg"
    ffmpeg.write_text(
        f"""#!{sys.executable}
import json, os, sys
args = sys.argv[1:]
log = os.environ.get("FAKE_FFMPEG_LOG", {str(ffmpeg_log)!r})
if log:
    with open(log, "a", encoding="utf-8") as handle:
        handle.write(json.dumps(args) + "\\n")
if os.environ.get("FAKE_FFMPEG_FAIL") == "1":
    raise SystemExit(1)
with open(args[-1], "wb") as handle:
    handle.write(b"\\x89PNG\\r\\n\\x1a\\nfotograma-fijo")
raise SystemExit(0)
""",
        encoding="utf-8",
    )
    ffmpeg.chmod(0o755)
    env = {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(config),
        "XDG_CACHE_HOME": str(cache),
        "XDG_DATA_HOME": str(data),
        "XDG_DATA_DIRS": str(dirs),
        "XDG_CURRENT_DESKTOP": "KDE" if plasma else "niri",
        "PATH": str(bin_dir),
        "LANG": "C.UTF-8",
        "LC_ALL": "C.UTF-8",
        "PYTHONIOENCODING": "utf-8",
        "FAKE_DBUS_LOG": str(log),
        "FAKE_FFMPEG_LOG": str(ffmpeg_log),
    }
    return env, {
        "home": home,
        "config": config,
        "cache": cache,
        "data": data,
        "dirs": dirs,
        "bin": bin_dir,
        "log": log,
    }


def _run(
    env: dict[str, str],
    *args: str,
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [sys.executable, str(SYNC_SCRIPT), *args],
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )


def _calls(log: Path) -> list[dict[str, Any]]:
    if not log.exists():
        return []
    return [
        json.loads(line)
        for line in log.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


def test_sync_pure_detection_and_plan() -> None:
    assert SYNC.is_plasma_session({"XDG_CURRENT_DESKTOP": "KDE"}) is True
    assert SYNC.is_plasma_session({"XDG_CURRENT_DESKTOP": "KDE:plasma"}) is True
    assert SYNC.is_plasma_session({"XDG_SESSION_DESKTOP": "plasma"}) is True
    assert SYNC.is_plasma_session({"KDE_FULL_SESSION": "true"}) is True
    assert SYNC.is_plasma_session({"XDG_CURRENT_DESKTOP": "niri"}) is False
    assert SYNC.is_plasma_session({
        "XDG_CURRENT_DESKTOP": "niri", "KDE_FULL_SESSION": "true"
    }) is False
    assert SYNC.is_plasma_session({}) is False
    assert SYNC.disabled({"KABUTO_NO_KDE_WALLPAPER": "1"}) is True
    assert SYNC.disabled({"KABUTO_NO_KDE_WALLPAPER": "0"}) is False
    assert SYNC.normalize_transition("Zoom") == "zoom"
    assert SYNC.normalize_transition("raro") == "fade"
    assert SYNC.clamp_duration(100, 700) == 200
    assert SYNC.clamp_duration(9000, 700) == 1500
    assert SYNC.clamp_duration("nope", 700) == 700
    assert SYNC.kind_for("/a/foto.jpg") == "image"
    assert SYNC.kind_for("/a/anim.GIF") == "animated"
    assert SYNC.kind_for("/a/clip.mkv") == "video"

    plugin_plan = SYNC.build_plan(
        "/tmp/fondo uno.png",
        transition="zoom",
        duration_ms=900,
        ken_burns=True,
        plugin_available=True,
    )
    assert plugin_plan["plugin"] == "org.kabuto.shell.wallpaper"
    assert plugin_plan["values"] == {
        "Path": "/tmp/fondo uno.png",
        "Transition": "zoom",
        "DurationMs": 900,
        "KenBurns": True,
        "FillMode": 2,
        "Transparent": True,
    }
    script = plugin_plan["script"]
    assert "desktops()" in script
    assert "activities()" in script
    assert "desktopsForActivity" in script
    assert "wallpaperPlugin" in script
    assert "currentConfigGroup" in script
    assert "writeConfig" in script
    assert "org.kabuto.shell.wallpaper" in script
    assert '\\"Path\\"' not in script
    assert '"Path": "/tmp/fondo uno.png"' in script
    assert '"Transition": "zoom"' in script
    assert '"DurationMs": 900' in script
    assert '"KenBurns": true' in script

    image_plan = SYNC.build_plan(
        "/tmp/a.png", plugin_available=False, fill_mode=2
    )
    assert image_plan["plugin"] == "org.kde.image"
    assert image_plan["values"] == {
        "Image": "/tmp/a.png",
        "FillMode": 2,
        "PreviewImage": "null",
        "ForceImageAnimation": False,
    }
    gif_plan = SYNC.build_plan("/tmp/a.gif", plugin_available=False)
    assert gif_plan["values"]["ForceImageAnimation"] is True
    assert SYNC.build_plan("/tmp/a.mp4", plugin_available=False) is None


def test_generated_plasma_script_is_valid_js(tmp_path: Path) -> None:
    node = _node()
    plan = SYNC.build_plan(
        '/tmp/fondo "raro" \\ nombre.png',
        transition="slide",
        duration_ms=700,
        ken_burns=False,
        plugin_available=True,
    )
    path = tmp_path / "script.js"
    path.write_text(plan["script"], encoding="utf-8")
    result = subprocess.run(  # noqa: S603
        [node, "--check", str(path)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr


def test_sync_applies_plugin_with_real_path_and_options(tmp_path: Path) -> None:
    env, paths = _make_env(tmp_path)
    image = tmp_path / "fondo #1.png"
    image.write_bytes(b"\x89PNG\r\n\x1a\nfalso")
    watched = [paths["home"], paths["config"], paths["cache"]]
    before = {
        str(path): path.read_bytes()
        for root in watched
        for path in root.rglob("*")
        if path.is_file()
    }

    result = _run(
        env,
        "--path", str(image),
        "--transition", "zoom",
        "--duration-ms", "900",
        "--ken-burns=1",
    )
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 1
    call = calls[0]
    assert call["tool"] == "qdbus6"
    args = call["args"]
    assert args[0] == "org.kde.plasmashell"
    assert args[1] == "/PlasmaShell"
    assert args[2] == "org.kde.PlasmaShell.evaluateScript"
    script = args[3]
    assert 'var kabutoPlugin = "org.kabuto.shell.wallpaper";' in script
    assert f'"Path": {json.dumps(str(image))}' in script
    assert '"Transition": "zoom"' in script
    assert '"DurationMs": 900' in script
    assert '"KenBurns": true' in script
    assert '"FillMode": 2' in script
    assert "desktops()" in script
    assert "writeConfig" in script

    after = {
        str(path): path.read_bytes()
        for root in watched
        for path in root.rglob("*")
        if path.is_file()
    }
    assert after == before

    # Idempotente: repetir produce el mismo script y no toca archivos.
    result_again = _run(
        env,
        "--path", str(image),
        "--transition", "zoom",
        "--duration-ms", "900",
        "--ken-burns=1",
    )
    assert result_again.returncode == 0, result_again.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 2
    assert calls[0]["args"][3] == calls[1]["args"][3]


def test_sync_reads_wallpaper_json_and_requires_enabled(tmp_path: Path) -> None:
    env, paths = _make_env(tmp_path)
    image = tmp_path / "fondo.jpg"
    image.write_bytes(b"jpg")
    config_dir = paths["config"] / "caparazon"
    config_dir.mkdir(parents=True)
    config_file = config_dir / "wallpaper.json"
    config_file.write_text(
        json.dumps(
            {
                "enabled": True,
                "current": str(image),
                "transition": "slide",
                "transitionMs": 500,
                "kenBurns": True,
                "folders": [str(tmp_path)],
            }
        ),
        encoding="utf-8",
    )
    original = config_file.read_bytes()

    result = _run(env)
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 1
    script = calls[0]["args"][3]
    assert f'"Path": {json.dumps(str(image))}' in script
    assert '"Transition": "slide"' in script
    assert '"DurationMs": 500' in script
    assert '"KenBurns": true' in script

    config_file.write_text(
        json.dumps(
            {
                "enabled": False,
                "current": str(image),
                "transition": "zoom",
                "transitionMs": 900,
                "kenBurns": False,
            }
        ),
        encoding="utf-8",
    )
    disabled_result = _run(env)
    assert disabled_result.returncode == 0
    assert len(_calls(paths["log"])) == 1
    assert config_file.read_bytes() != original

    config_file.write_text("no es json", encoding="utf-8")
    broken = _run(env)
    assert broken.returncode == 0
    assert len(_calls(paths["log"])) == 1

    config_file.unlink()
    missing = _run(env)
    assert missing.returncode == 0
    assert len(_calls(paths["log"])) == 1


def test_sync_falls_back_to_org_kde_image_without_plugin(tmp_path: Path) -> None:
    env, paths = _make_env(tmp_path, plugin=False)
    image = tmp_path / "fondo.png"
    image.write_bytes(b"png")
    gif = tmp_path / "anim.gif"
    gif.write_bytes(b"gif")
    video = tmp_path / "clip.mp4"
    video.write_bytes(b"mp4")

    result = _run(env, "--path", str(image))
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 1
    script = calls[0]["args"][3]
    assert 'var kabutoPlugin = "org.kde.image";' in script
    assert f'"Image": {json.dumps(str(image))}' in script
    assert '"ForceImageAnimation": false' in script
    assert '"PreviewImage": "null"' in script
    assert '"Path"' not in script

    result = _run(env, "--path", str(gif))
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 2
    script = calls[1]["args"][3]
    assert 'var kabutoPlugin = "org.kde.image";' in script
    assert '"ForceImageAnimation": false' in script
    assert str(gif) not in script
    assert "wallpapers/frames/" in script
    assert '"Image":' in script

    # Sin plugin, un vídeo también se reduce a su primer fotograma fijo.
    result = _run(env, "--path", str(video))
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 3
    script = calls[2]["args"][3]
    assert 'var kabutoPlugin = "org.kde.image";' in script
    assert str(video) not in script
    assert "wallpapers/frames/" in script


def test_sync_skips_outside_plasma_disabled_or_bad_file(tmp_path: Path) -> None:
    image = tmp_path / "fondo.png"
    image.write_bytes(b"png")

    niri_env, niri_paths = _make_env(tmp_path / "niri", plasma=False)
    assert _run(niri_env, "--path", str(image)).returncode == 0
    assert _calls(niri_paths["log"]) == []

    disabled_env, disabled_paths = _make_env(tmp_path / "disabled")
    disabled_env["KABUTO_NO_KDE_WALLPAPER"] = "1"
    assert _run(disabled_env, "--path", str(image)).returncode == 0
    assert _calls(disabled_paths["log"]) == []

    kde_env, kde_paths = _make_env(tmp_path / "missing")
    missing_result = _run(kde_env, "--path", str(tmp_path / "no-existe.png"))
    assert missing_result.returncode == 1
    assert _calls(kde_paths["log"]) == []

    # --print-script no llama a D-Bus.
    printed = _run(kde_env, "--path", str(image), "--print-script")
    assert printed.returncode == 0
    assert "// Kabuto Shell" in printed.stdout
    assert _calls(kde_paths["log"]) == []


def test_sync_falls_back_across_dbus_tools_and_reports_failures(
    tmp_path: Path,
) -> None:
    env, paths = _make_env(tmp_path, qdbus=False)
    image = tmp_path / "fondo.jpg"
    image.write_bytes(b"jpg")
    _write_fake_tool(paths["bin"], "qdbus6", paths["log"], fail=True)
    _write_fake_tool(paths["bin"], "gdbus", paths["log"])
    _write_fake_tool(paths["bin"], "dbus-send", paths["log"], fail=True)

    result = _run(env, "--path", str(image))
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert [call["tool"] for call in calls] == ["qdbus6", "gdbus"]
    gdbus_args = calls[1]["args"]
    assert "--method" in gdbus_args
    assert "org.kde.PlasmaShell.evaluateScript" in gdbus_args
    assert gdbus_args[-1].startswith('"')

    # Si todas las herramientas fallan, devuelve error sin tocar archivos.
    fail_env, fail_paths = _make_env(tmp_path / "all-fail", qdbus=False)
    for tool in ("qdbus6", "gdbus", "dbus-send"):
        _write_fake_tool(fail_paths["bin"], tool, fail_paths["log"], fail=True)
    failed = _run(fail_env, "--path", str(image))
    assert failed.returncode == 1
    assert "no se pudo aplicar" in failed.stderr.lower()
    assert [call["tool"] for call in _calls(fail_paths["log"])] == [
        "qdbus6", "gdbus", "dbus-send"
    ]


def test_sync_animated_wallpaper_goes_to_plugin_or_static_fallback(
    tmp_path: Path,
) -> None:
    env, paths = _make_env(tmp_path)
    gif = tmp_path / "anim.gif"
    gif.write_bytes(b"GIF89a")
    video = tmp_path / "clip.mp4"
    video.write_bytes(b"mp4")

    # Con el plugin propio, Plasma es el único motor: recibe el GIF original
    # (no hay dos GIFs porque la capa de Quickshell no se monta en Plasma).
    result = _run(env, "--path", str(gif), "--transition", "zoom")
    assert result.returncode == 0, result.stderr
    calls = _calls(paths["log"])
    assert len(calls) == 1
    script = calls[0]["args"][3]
    assert 'var kabutoPlugin = "org.kabuto.shell.wallpaper";' in script
    assert f'"Path": {json.dumps(str(gif))}' in script
    assert '"Transition": "zoom"' in script
    assert "ForceImageAnimation" not in script

    # El vídeo también va al plugin (MediaPlayer + VideoOutput).
    result_video = _run(env, "--path", str(video))
    assert result_video.returncode == 0, result_video.stderr
    calls = _calls(paths["log"])
    script_video = calls[-1]["args"][3]
    assert f'"Path": {json.dumps(str(video))}' in script_video

    # Sin plugin, org.kde.image recibe un primer fotograma fijo cacheado: ni
    # GIF animado ni vídeo original llegan a KDE.
    env, paths = _make_env(tmp_path / "fallback", plugin=False)
    result_fallback = _run(env, "--path", str(gif))
    assert result_fallback.returncode == 0, result_fallback.stderr
    calls = _calls(paths["log"])
    script_fallback = calls[-1]["args"][3]
    assert 'var kabutoPlugin = "org.kde.image";' in script_fallback
    assert str(gif) not in script_fallback
    assert '"ForceImageAnimation": false' in script_fallback
    frames = list(
        (paths["cache"] / "caparazon" / "wallpapers" / "frames").glob("*.png")
    )
    assert len(frames) == 1
    assert f'"Image": {json.dumps(str(frames[0]))}' in script_fallback


def test_sync_fallback_reports_first_frame_failures(tmp_path: Path) -> None:
    env, paths = _make_env(tmp_path, plugin=False)
    gif = tmp_path / "roto.gif"
    gif.write_bytes(b"GIF")
    env["FAKE_FFMPEG_FAIL"] = "1"
    result = _run(env, "--path", str(gif))
    assert result.returncode == 1
    assert "fotograma" in result.stderr.lower()
    assert _calls(paths["log"]) == []
