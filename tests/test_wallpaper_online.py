"""Fondos online: Wallhaven y MotionBGs desde el backend y el panel."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPOSITORY_ROOT / "tests" / "support"))
import wallpaper_go  # noqa: E402

SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"
PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
LOGIC = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLogic.js"
ONLINE_GO = REPOSITORY_ROOT / "backend" / "internal" / "wallpaper" / "online.go"
ONLINE_TEST_GO = REPOSITORY_ROOT / "backend" / "internal" / "wallpaper" / "online_test.go"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_logic_builds_online_commands_and_parses_responses() -> None:
    node = _node()
    harness = f"""
const logic = require({json.dumps(str(LOGIC))});
const search = logic.onlineSearchArgs("wallhaven", "cyberpunk", 2, "/tmp/fondos");
const download = logic.onlineDownloadArgs(
    {{ id: "abc123", source: "wallhaven", fullUrl: "https://w.wallhaven.cc/full/ab/wallhaven-abc123.jpg", title: "Neón" }},
    "/tmp/fondos", "best", "wallhaven");
const motion = logic.onlineDownloadArgs(
    {{ id: "42", source: "motionbgs", fullUrl: "https://motionbgs.com/media/42/demo.960x540.mp4", title: "Demo" }},
    "/tmp/fondos", "light", "motionbgs");
const parsedSearch = logic.parseOnlineSearch(JSON.stringify({{
    ok: true, source: "wallhaven", query: "neon", page: 2, lastPage: 5,
    results: [
        {{ id: "a1", source: "wallhaven", title: "", thumbUrl: "t", fullUrl: "f", resolution: "1920x1080", downloaded: true }},
        {{ id: "", fullUrl: "f" }}
    ]
}}));
const parsedDownload = logic.parseOnlineDownload(JSON.stringify({{
    ok: true, source: "motionbgs", id: "42", title: "Demo", path: "/tmp/fondos/motionbgs-42.mp4", kind: "video", existed: false
}}));
process.stdout.write(JSON.stringify({{
    search, download, motion, parsedSearch, parsedDownload,
    sourceAlias: logic.normalizeOnlineSource("motionsbg"),
    label: logic.onlineSourceLabel("motionbgs"),
    badSearch: logic.parseOnlineSearch("{{}}"),
    badDownload: logic.parseOnlineDownload("{{}}")
}}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", harness],
        capture_output=True,
        text=True,
        check=True,
    )
    data = json.loads(result.stdout)

    assert data["search"] == [
        "online-search", "--source", "wallhaven", "--page", "2",
        "--query", "cyberpunk", "--dir", "/tmp/fondos",
    ]
    assert data["download"][:8] == [
        "online-download", "--source", "wallhaven", "--id", "abc123",
        "--dir", "/tmp/fondos", "--url",
    ]
    assert "--quality" not in data["download"]
    assert data["motion"][-2:] == ["--quality", "light"]
    assert data["sourceAlias"] == "motionbgs"
    assert data["label"] == "MotionBGs"
    search = data["parsedSearch"]
    assert search["page"] == 2 and search["lastPage"] == 5
    assert len(search["results"]) == 1
    first = search["results"][0]
    assert first["title"] == "a1" and first["downloaded"] is True
    assert data["parsedDownload"]["path"].endswith("motionbgs-42.mp4")
    assert data["parsedDownload"]["kind"] == "video"
    assert data["badSearch"] is None and data["badDownload"] is None


def test_settings_and_panel_wire_online_search_and_download() -> None:
    settings = contents(SETTINGS)
    panel = contents(PANEL)

    for snippet in (
        'property string onlineSource: "wallhaven"',
        'property var onlineResults: []',
        "property bool onlineSearching: false",
        "property bool onlineDownloading: false",
        "readonly property string onlineDownloadDir:",
        "function searchOnline(",
        "function downloadOnline(",
        "function handleOnlineSearchExit(",
        "function handleOnlineDownloadExit(",
        "WallpaperLogic.onlineSearchArgs(",
        "WallpaperLogic.onlineDownloadArgs(",
        "WallpaperLogic.parseOnlineSearch(",
        "WallpaperLogic.parseOnlineDownload(",
        'onlineSearchProcess.command = [root.scriptPath].concat(',
        "onlineDownloadProcess.command = [root.scriptPath].concat(",
        "root.addFolder(root.onlineDownloadDir)",
        "/Pictures/Wallpapers",
    ):
        assert snippet in settings, snippet

    for snippet in (
        'title: "Fondos online"',
        'label: "Wallhaven"',
        'label: "MotionBGs"',
        "WallpaperSettings.searchOnline(",
        "WallpaperSettings.downloadOnline(",
        "WallpaperSettings.onlineResults",
        "WallpaperSettings.onlineSource",
        "WallpaperSettings.onlineQuality",
        "onlineResultCard.modelData",
        "modelData.thumbUrl",
        "text: onlineResultCard.downloading",
        "Página ",
        "Buscar en Wallhaven",
        "Buscar en MotionBGs",
    ):
        assert snippet in panel, snippet
    assert "QtQuick.Controls" not in panel
    assert "QtQuick.Controls" not in settings
    # Los resultados no llevan URL hardcodeadas en QML: vienen del backend.
    assert "wallhaven.cc/api" not in panel
    assert "motionbgs.com" not in panel


def test_backend_online_cli_validation() -> None:
    binary = wallpaper_go.binary("kabuto-wallpaper")

    def run(*args: str) -> subprocess.CompletedProcess[str]:
        env = {
            "PATH": "/usr/bin:/bin",
            "HOME": "/tmp/kabuto-online-test",
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
        }
        return subprocess.run(  # noqa: S603
            [str(binary), *args],
            capture_output=True,
            text=True,
            env=env,
            timeout=20,
            check=False,
        )

    bad_source = run("online-search", "--source", "unsplash")
    assert bad_source.returncode == 2
    assert json.loads(bad_source.stderr)["error"]

    missing_id = run("online-download", "--source", "wallhaven")
    assert missing_id.returncode == 2

    missing_url = run("online-download", "--source", "wallhaven", "--id", "abc")
    assert missing_url.returncode == 2

    bad_quality = run(
        "online-download", "--source", "motionbgs", "--id", "42",
        "--quality", "max",
    )
    assert bad_quality.returncode == 2

    bad_page = run("online-search", "--source", "wallhaven", "--page", "0")
    assert bad_page.returncode == 2


def test_backend_online_source_keeps_allowlist_and_attribution() -> None:
    source = contents(ONLINE_GO)
    backend = contents(REPOSITORY_ROOT / "backend" / "internal" / "wallpaper" / "backend.go")
    tests = contents(ONLINE_TEST_GO)
    assert "Ryoku (GPL-3.0)" in source
    assert "wallhaven.cc" in source and "motionbgs.com" in source
    assert "online-download" in backend and "online-search" in backend
    assert "func TestWallhavenSearchBuildsQueryAndMarksDownloaded" in tests
    assert "TestOnlineDownloadMotionbgsFallsBackToHDAndReusesExisting" in tests
