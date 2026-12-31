"""Wallpaper Engine: catálogo, vídeo nativo y respaldo de escenas/web."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LOGIC = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLogic.js"
SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"
PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
WE_GO = REPOSITORY_ROOT / "backend" / "internal" / "wallpaper" / "we.go"
BACKEND = REPOSITORY_ROOT / "backend" / "internal" / "wallpaper" / "backend.go"


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_wallpaper_engine_catalog_helpers_keep_we_fields() -> None:
    script = r"""
"use strict";
const L = require(__LOGIC__);
const parsed = L.parseWeScan(JSON.stringify({
    wallpapers: [
        { path: "/w/1001/video.mp4", name: "Clip", kind: "video",
          thumb: "/w/1001/preview.jpg", folder: "/w",
          weType: "video", workshopId: "1001",
          itemPath: "/w/1001", preview: "/w/1001/preview.jpg",
          video: "/w/1001/video.mp4", schemeColor: "#8040ff" },
        { path: "/w/1002", name: "Escena", kind: "we-scene",
          thumb: "/w/1002/preview.png", folder: "/w",
          weType: "scene", workshopId: "1002",
          itemPath: "/w/1002", preview: "/w/1002/preview.png" },
        { path: "/w/1003", name: "Web", kind: "we-web",
          thumb: "/w/1003/preview.jpg", folder: "/w",
          weType: "web", workshopId: "1003",
          itemPath: "/w/1003", preview: "/w/1003/preview.jpg",
          file: "/w/1003/index.html" }
    ],
    workshops: ["/w"],
    engine: "/opt/lwe/linux-wallpaperengine",
    engineAvailable: true
}));
const plain = L.normalizeWallpaper({
    path: "/tmp/a.png", name: "A", kind: "image", thumb: "/tmp/a.png",
    folder: "/tmp"
});
process.stdout.write(JSON.stringify({
    parsed,
    kinds: [L.normalizeKind("we-scene", "/w/1"),
             L.normalizeKind("we-web", "/w/2"),
             L.isWeKind("we-scene"), L.isWeKind("video"),
             L.isWeExternalKind("we-web"), L.isWeExternalKind("video")],
    labels: [L.kindLabel("we-scene"), L.kindLabel("we-web")],
    plainKeys: Object.keys(plain).sort()
}));
"""
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script.replace("__LOGIC__", json.dumps(str(LOGIC)))],
        capture_output=True, text=True, timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    parsed = data["parsed"]
    assert parsed["engineAvailable"] is True
    assert parsed["engine"].endswith("linux-wallpaperengine")
    assert parsed["workshops"] == ["/w"]
    assert len(parsed["wallpapers"]) == 3
    video, scene, web = parsed["wallpapers"]
    assert video["kind"] == "video" and video["weType"] == "video"
    assert video["itemPath"] == "/w/1001"
    assert video["schemeColor"] == "#8040ff"
    assert scene["kind"] == "we-scene" and scene["weType"] == "scene"
    assert web["kind"] == "we-web" and web["weType"] == "web"
    assert web["file"] == "/w/1003/index.html"
    assert data["kinds"] == ["we-scene", "we-web", True, False, True, False]
    assert data["labels"] == ["Escena WE", "Web WE"]
    assert data["plainKeys"] == ["folder", "kind", "name", "path", "thumb"]


def test_wallpaper_settings_wires_we_scan_and_native_playback() -> None:
    settings = SETTINGS.read_text(encoding="utf-8")
    for token in (
        "property var weWallpapers: []",
        "property bool weEngineAvailable: false",
        'we-scan',
        'we-render',
        'id: weScanProcess',
        'id: weRenderProcess',
        'function refreshWorkshop()',
        'function syncWeRender()',
        'function handleWeScanExit(',
        'function handleWeRenderExit(',
        "currentIsWeExternal",
        "externalWeActive",
        "WallpaperLogic.parseWeScan(root.weScanStdout)",
        'root.scriptPath, "we-render"',
        '"--screen"',
        '"--no-fullscreen-pause"',
    ):
        assert token in settings, token
    # Los vídeos WE son archivos reales de vídeo: el motor/caché/extracción
    # existentes siguen funcionando sin proceso externo.
    assert "if (root.currentIsWeExternal)" in settings
    assert "externalWeActive" in settings
    layer = (REPOSITORY_ROOT / "modules" / "wallpaper"
             / "WallpaperLayer.qml").read_text(encoding="utf-8")
    assert "&& !WallpaperSettings.externalWeActive" in layer


def test_wallpaper_panel_keeps_we_kind_labels() -> None:
    panel = PANEL.read_text(encoding="utf-8")
    assert "WallpaperLogic.normalizeKind(" in panel
    assert "WallpaperLogic.kindFor(path)" in panel


def test_wallpaper_engine_backend_contract() -> None:
    we = WE_GO.read_text(encoding="utf-8")
    backend = BACKEND.read_text(encoding="utf-8")
    for token in (
        "weAppID",
        '"431960"',
        "libraryfolders.vdf",
        "project.json",
        "we-scene",
        "we-web",
        "WeEnginePath",
        "WeRender",
        "ResolveWeMediaSource",
        "linux-wallpaperengine-kde",
        '"--no-fullscreen-pause"',
        '"--screen-root"',
        "Setpgid",
    ):
        assert token in we, token
    assert 'case "we-scan", "we-render":' in backend
    assert 'case "we-scan":' in backend
    assert 'case "we-render":' in backend
    assert "raw = ResolveWeMediaSource(raw)" in backend
    assert "sourceArg = ResolveWeMediaSource(sourceArg)" in backend
