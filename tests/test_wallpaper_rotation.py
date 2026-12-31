"""Favoritos y rotación automática de fondos (idea de Noctalia)."""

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
SHELL = REPOSITORY_ROOT / "shell.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_next_in_rotation_is_pure_and_predictable() -> None:
    script = f"""
const L = require({json.dumps(str(LOGIC))});
const list = [
  {{ path: "/wp/a.png", name: "A" }},
  {{ path: "/wp/b.png", name: "B" }},
  {{ path: "/wp/c.png", name: "C" }},
  {{ path: "/wp/b.png", name: "B repetido" }},
  {{ path: "" }}
];
process.stdout.write(JSON.stringify({{
  sequentialNext: L.nextInRotation(list, "/wp/b.png", "sequential"),
  sequentialWrap: L.nextInRotation(list, "/wp/c.png", "sequential"),
  sequentialMissing: L.nextInRotation(list, "/wp/x.png", "sequential"),
  sequentialSingle: L.nextInRotation([{{ path: "/wp/a.png" }}], "/wp/a.png", "sequential"),
  sequentialSingleOther: L.nextInRotation([{{ path: "/wp/a.png" }}], "", "sequential"),
  randomFirst: L.nextInRotation(list, "/wp/a.png", "random", () => 0),
  randomLast: L.nextInRotation(list, "/wp/a.png", "random", () => 0.999),
  randomEdge: L.nextInRotation(list, "/wp/a.png", "random", () => 1),
  randomSingle: L.nextInRotation([{{ path: "/wp/a.png" }}], "/wp/a.png", "random"),
  empty: L.nextInRotation([], "/wp/a.png", "random"),
  invalidOrder: L.rotationOrder("nope"),
  sequentialOrder: L.rotationOrder(" Sequential ")
}}));
"""
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True, timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["sequentialNext"] == "/wp/c.png"
    assert data["sequentialWrap"] == "/wp/a.png"
    assert data["sequentialMissing"] == "/wp/a.png"
    assert data["sequentialSingle"] == ""
    assert data["sequentialSingleOther"] == "/wp/a.png"
    assert data["randomFirst"] == "/wp/b.png"
    assert data["randomLast"] == "/wp/c.png"
    assert data["randomEdge"] == "/wp/c.png"
    assert data["randomSingle"] == ""
    assert data["empty"] == ""
    assert data["invalidOrder"] == "random"
    assert data["sequentialOrder"] == "sequential"


def test_settings_persist_favorites_and_rotation() -> None:
    settings = contents(SETTINGS)

    for snippet in (
        "property var favorites: []",
        "property bool rotationEnabled: false",
        "property bool rotationFavoritesOnly: false",
        "property int rotationMinutes: 30",
        'property string rotationOrder: "random"',
        "property bool fullscreenPaused: false",
        "function normalizeRotationMinutes(value)",
        "function setFavorites(list)",
        "function isFavorite(path)",
        "function toggleFavorite(path)",
        "function setRotationEnabled(value)",
        "function setRotationFavoritesOnly(value)",
        "function setRotationMinutes(value)",
        "function setRotationOrder(value)",
        "function rotationPool()",
        "function rotateNext()",
        "root.rotationPool(), root.current, root.rotationOrder",
        "WallpaperLogic.nextInRotation(",
        '"favorites": root.favorites || []',
        '"rotationEnabled": root.rotationEnabled',
        '"rotationFavoritesOnly": root.rotationFavoritesOnly',
        '"rotationMinutes": root.rotationMinutes',
        '"rotationOrder": root.rotationOrder',
        'property var favorites: []',
        "property bool rotationEnabled: false",
        "property bool rotationFavoritesOnly: false",
        "property int rotationMinutes: 30",
        'property string rotationOrder: "random"',
        "onFavoritesChanged:",
        "onRotationEnabledChanged:",
        "onRotationFavoritesOnlyChanged:",
        "onRotationMinutesChanged:",
        "onRotationOrderChanged:",
        "id: rotationTimer",
        "running: root.loaded && root.rotationEnabled && root.enabled",
        "&& !root.fullscreenPaused",
        "onTriggered: root.rotateNext()",
        "root.favorites = nextFavorites",
        "root.rotationFavoritesOnly = nextRotationFavoritesOnly",
        "root.rotationMinutes = nextRotationMinutes",
        "root.rotationOrder = nextRotationOrder",
    ):
        assert snippet in settings, snippet
    # Valores por defecto también en el archivo inicial.
    assert '"rotationEnabled":false' in settings
    assert '"rotationFavoritesOnly":false' in settings
    assert '"rotationMinutes":30' in settings
    assert '"rotationOrder":"random"' in settings
    # Guardia contra recargas obsoletas del watcher mientras se escribe:
    # si no se ignora el contenido anterior, el favorito recién marcado se
    # desmarca al instante y se pierde la persistencia.
    assert "if (writer.running || root.savePending || saveTimer.running)" in settings
    assert "file.reload();" in settings
    # JsonAdapter entrega listas array-like que pueden no pasar Array.isArray.
    # No usar Array.isArray(adapter.*): provocaría un bucle de guardado que
    # descarta los favoritos al recargar.
    assert "Array.isArray(adapter." not in settings
    assert "WallpaperLogic.plainList(adapter.favorites)" in settings
    assert "WallpaperLogic.plainList(adapter.folders)" in settings


def test_plain_list_normalizes_qvariantlist_like_arrays() -> None:
    script = f"""
const L = require({json.dumps(str(LOGIC))});
const adapterLike = {{ length: 2, 0: " /wp/a.png ", 1: "/wp/b.png" }};
const full = L.plainList(adapterLike);
const empty = L.plainList(undefined);
const cleaned = L.cleanFolderList(adapterLike);
process.stdout.write(JSON.stringify({{
  isArray: Array.isArray(full),
  full: full,
  empty: empty,
  cleaned: cleaned,
  same: JSON.stringify(L.plainList(cleaned)) === JSON.stringify(cleaned)
}}));
"""
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True, timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["isArray"] is True
    assert data["full"] == [" /wp/a.png ", "/wp/b.png"]
    assert data["empty"] == []
    assert data["cleaned"] == ["/wp/a.png", "/wp/b.png"]
    assert data["same"] is True


def test_shell_pauses_rotation_on_fullscreen_and_panel_exposes_controls() -> None:
    shell = contents(SHELL)
    panel = contents(PANEL)

    assert "readonly property bool anyScreenFullscreen:" in shell
    assert "activeWindowService.isFullscreenOn(name)" in shell
    assert 'property: "fullscreenPaused"' in shell
    assert "value: shellRoot.anyScreenFullscreen" in shell

    assert 'label: "Rotación automática"' in panel
    assert "WallpaperSettings.setRotationEnabled(" in panel
    assert "WallpaperSettings.setRotationMinutes(" in panel
    assert "WallpaperSettings.setRotationOrder(" in panel
    assert "from: WallpaperSettings.minRotationMinutes" in panel
    assert "to: WallpaperSettings.maxRotationMinutes" in panel
    assert "root.rotationOrderOptions" in panel
    assert '{ key: "random", label: "Aleatorio" }' in panel
    assert '{ key: "sequential", label: "En orden" }' in panel
    # Favoritos también en la galería del panel.
    assert '{ key: "favorites", label: "Favoritos" }' in panel
    assert "readonly property var favorites: WallpaperSettings.favorites || []" in panel
    assert "WallpaperSettings.toggleFavorite(" in panel
    assert 'id: cardFavoriteButton' in panel
    assert 'name: "star"' in panel
    assert "QtQuick.Controls" not in panel
