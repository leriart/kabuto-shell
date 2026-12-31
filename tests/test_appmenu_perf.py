"""Regresiones de coste de apertura del lanzador (carga perezosa)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
GALLERY = REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
PILL = REPOSITORY_ROOT / "modules" / "appmenu" / "PillButton.qml"
RAIL = REPOSITORY_ROOT / "modules" / "appmenu" / "RailButton.qml"


def _text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _block(source: str, start: str, end: str) -> str:
    begin = source.index(start)
    return source[begin:source.index(end, begin)]


def _function(contents: str, name: str) -> str:
    start = contents.index(f"function {name}(")
    open_brace = contents.index("{", start)
    depth = 0
    for index in range(open_brace, len(contents)):
        char = contents[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return contents[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def test_wallpaper_gallery_skips_catalog_and_grid_when_inactive() -> None:
    gallery = _text(GALLERY)
    menu = _text(APP_MENU)

    assert "property bool active: true" in gallery
    filtered = _block(
        gallery,
        "readonly property var filteredWallpapers:",
        "// La rejilla pinta",
    )
    assert "if (!root.active)\n            return [];" in filtered
    assert filtered.index("if (!root.active)") < filtered.index("const all =")

    grid = _block(
        gallery,
        "readonly property var gridItems:",
        "readonly property int safeIndex",
    )
    assert "root.active" in grid
    assert "? (root.onlineMode ? root.onlineItems" in grid
    assert ": []" in grid

    # El catálogo se vacía al desactivar y el Repeater sólo instancia el pool
    # fijo de filas visibles + overscan, nunca cientos de tarjetas ocultas.
    assert "model: root.poolSize" in gallery
    assert "model: root.active ? root.gridItems : []" not in gallery
    assert "model: root.active ? root.headerActions : []" in gallery
    assert "model: root.active ? root.filterOptions : []" in gallery
    assert "model: root.active && root.onlineMode" in gallery
    assert "visible: root.active && root.gridItems.length > 0" in gallery
    assert "visible: root.active && root.gridItems.length === 0" in gallery

    for marker in (
        "activeName:",
        "activeItem:",
        "activePreview:",
        "activeMeta:",
        "subtitleText:",
        "emptyMessage:",
        "footerText:",
        "headerActions:",
    ):
        begin = gallery.index(marker)
        ends = [
            pos for pos in (
                gallery.find("\n    readonly property", begin),
                gallery.find("\n    function", begin),
                gallery.find("\n    //", begin),
            ) if pos != -1
        ]
        block = gallery[begin:min(ends)]
        assert "if (!root.active)" in block, marker
    assert "if (!root.active || root.gridItems.length === 0)" in gallery

    menu_gallery = _block(menu, "WallpaperGallery {", "onSettingsRequested")
    assert "active: root.mode === \"wallpapers\"" in menu_gallery
    assert "visible: root.mode === \"wallpapers\"" in menu_gallery


def test_hidden_panes_do_not_build_delegates_or_compute_catalogs() -> None:
    menu = _text(APP_MENU)

    # Modelos de listas/rejillas: vacíos mientras su vista no está activa.
    assert (
        "model: root.mode === \"apps\" && !root.spotlightActive\n"
        "                            && root.appsView === \"grid\" "
        "? root.filteredApps : []"
    ) in menu
    assert (
        "model: root.mode === \"apps\" && !root.spotlightActive\n"
        "                            && root.appsView === \"list\" "
        "? root.filteredApps : []"
    ) in menu
    assert "model: root.mode === \"emoji\" ? root.filteredEmojis : []" in menu
    assert (
        "model: root.mode === \"clipboard\"\n"
        "                            ? root.filteredClipboard : []"
    ) in menu
    assert "model: root.spotlightActive ? root.spotlightItems : []" in menu
    assert "model: root.spotlightActive ? root.searchScopes : []" in menu
    assert "model: root.spotlightActive ? root.searchHints : []" in menu
    assert (
        "model: root.mode === \"emoji\"\n"
        "                                ? root.emojiCategories : []"
    ) in menu

    emojis = _block(
        menu, "readonly property var filteredEmojis:", "readonly property var clipboardItems"
    )
    assert "if (root.mode !== \"emoji\")" in emojis
    assert "return [];" in emojis
    categories = _block(
        menu, "readonly property var emojiCategories:", "readonly property var recentEmojis"
    )
    assert "if (root.mode !== \"emoji\")" in categories
    assert (
        "readonly property var filteredClipboard: root.mode === \"clipboard\""
    ) in menu
    assert "root.spotlightActive\n        ? root.buildSpotlight() : []" in menu
    recent = _block(menu, "readonly property var recentApps:", "\n    FileView")
    assert "if (root.mode !== \"apps\" || root.spotlightActive" in recent
    assert "root.appsView !== \"grid\"" in recent
    assert "root.category !== \"all\"" in recent
    letters = _block(
        menu, "readonly property var letterIndexes:", "readonly property string currentLetter"
    )
    assert "root.appsView === \"grid\"" in letters
    assert "? AppMenuLogic.letterIndexes(root.filteredApps) : []" in letters
    pinned = _block(menu, "readonly property bool clipboardHasPinned:", "// Categoría bajo el puntero")
    assert "if (root.mode !== \"clipboard\")" in pinned

    # El detalle de la lista sólo existe en modo lista; las acciones tampoco
    # se calculan en la cuadrícula.
    detail = _block(menu, "id: appDetail\n", "id: detailFlick")
    assert "appDetailLoader.active" in detail
    assert "active: root.mode === \"apps\" && !root.spotlightActive" in detail
    assert "&& root.appsView === \"list\"" in detail

    # La píldora de la letra activa se crea sólo cuando hace falta.
    alphabet = _block(menu, "id: alphabetColumn", "id: appsListPane")
    assert "Loader {" in alphabet
    assert "active: letterButton.activeLetter" in alphabet


def test_open_path_avoids_double_app_filter_and_unnecessary_bash() -> None:
    menu = _text(APP_MENU)
    filtered = _block(menu, "readonly property var filteredApps:", "// Categorías de emojis")
    assert "root.category === \"all\"" in filtered
    assert "String(searchInput.text || \"\").trim().length === 0" in filtered
    assert "return root.applyHidden(root.allApps);" in filtered

    completed = _block(menu, "Component.onCompleted: {\n        // El Loader monta", "Timer {\n        id: closeTimer")
    assert "appRevision += 1" not in completed
    assert "usageStamp += 1" not in completed

    opened = _block(menu, "onOpenedChanged:", "Component.onCompleted:")
    assert "if (root.armed) {" in opened
    guard = opened[opened.index("if (root.armed) {"):]
    assert "root.usageStamp += 1;" in guard
    assert "root.appRevision += 1;" in guard

    process = _block(menu, "id: ensureUsageFile", "function normalizeId")
    assert "running: false" in process
    assert "running: true" not in process
    assert "ensureUsageFile.running = true;" in menu
    assert "onLoadFailed: {" in menu
    assert "usageFileEnsureTried" in menu
    assert "distroIcon" not in menu
    assert "function findIcon(" not in menu


def test_line_icon_fallbacks_are_not_resolved_when_line_icon_exists() -> None:
    menu = _text(APP_MENU)
    assert 'source: searchLineIcon.available ? ""' in menu
    assert "layer.enabled: !searchLineIcon.available" in menu
    assert 'source: viewToggleLineIcon.available ? ""' in menu
    assert 'source: modeTabLineIcon.available ? ""' in menu
    assert 'source: recentLineIcon.available ? ""' in menu
    assert 'source: appsHeaderLineIcon.available ? ""' in menu
    assert 'source: tileMenuLineIcon.available ? ""' in menu
    assert 'source: quickActionLineIcon.available ? ""' in menu

    pill = _text(PILL)
    assert 'source: lineIcon.available ? ""' in pill
    assert "layer.enabled: !lineIcon.available" in pill
    rail = _text(RAIL)
    assert 'source: lineIcon.available && root.tint ? ""' in rail
    assert "layer.enabled: root.tint && !lineIcon.available" in rail

    gallery = _text(GALLERY)
    assert "source: cardFallbackIcon.available" in gallery
    assert "layer.enabled: !cardFallbackIcon.available" in gallery
    assert "layer.enabled: !actionLineIcon.available" in gallery
    assert "layer.enabled: !emptyLineIcon.available" in gallery


def test_emoji_catalog_is_cached_across_searches() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    emoji = REPOSITORY_ROOT / "modules" / "appmenu" / "EmojiData.js"
    script = f"""
const E = require({json.dumps(str(emoji))});
const first = E.search("gato")[0];
const second = E.search("gato")[0];
process.stdout.write(JSON.stringify({{
  shared: first === second,
  independentLists: E.all() !== E.all(),
  total: E.all().length
}}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data == {"shared": True, "independentLists": True, "total": 180}


def test_app_menu_fileviews_do_not_block_ui_thread() -> None:
    menu = _text(APP_MENU)
    blocks = {
        "pins": _block(menu, "id: pinsFile", "id: usageFile"),
        "usage": _block(menu, "id: usageFile", "id: hiddenFile"),
        "hidden": menu[
            menu.index("id: hiddenFile"):menu.index("// Crea la carpeta")
        ],
    }
    for name, block in blocks.items():
        assert "blockAllReads" not in block, name
        assert "blockWrites" not in block, name
        assert "preload: false" not in block, name
        assert "Component.onCompleted: data()" not in block, name
        assert "watchChanges: true" in block, name
        assert "atomicWrites: true" in block, name
        assert "onFileChanged: reload()" in block, name

    pins = blocks["pins"]
    assert "onLoaded: root.adoptPinnedDefaults()" in pins
    assert "onLoadFailed: root.adoptPinnedDefaults()" in pins
    usage = blocks["usage"]
    assert "onLoadFailed: {" in usage
    assert "ensureUsageFile.running = true;" in usage
    assert "property var launches: []" in usage
    assert "property string appsView: \"grid\"" in usage
    assert "property var recentEmojis: []" in usage
    hidden = blocks["hidden"]
    assert "property var hidden: []" in hidden

    process = _block(menu, "id: ensureUsageFile", "function normalizeId")
    assert "running: false" in process
    assert "usageFile.reload();" in process


def test_filter_apps_haystack_cache_invalidates_with_app_revision() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    menu = _text(APP_MENU)
    haystack = _function(menu, "appHaystack")
    filter_apps = _function(menu, "filterApps")
    script = f"""
const vm = require("node:vm");
let normalizeCalls = 0;
const AppMenuLogic = {{
  normalizeSearch(value) {{
    normalizeCalls += 1;
    return String(value || "").toLowerCase();
  }}
}};
const ctx = vm.createContext({{ AppMenuLogic }});
vm.runInContext({json.dumps(haystack)}, ctx);
vm.runInContext({json.dumps(filter_apps)}, ctx);
const root = {{
  appRevision: 1,
  appSearchCache: {{ revision: -1, byId: {{}} }},
  sortKey(value) {{ return String(value || "").toLowerCase(); }},
  categoryMatches(entry, filter) {{ return filter === "all"; }},
  appHaystack: ctx.appHaystack,
  filterApps: ctx.filterApps
}};
ctx.root = root;
const entries = [
  {{ id: "a.desktop", name: "Arbol", genericName: "Editor", comment: "", keywords: "x" }},
  {{ id: "b.desktop", name: "Navegador", genericName: "", comment: "web", keywords: "internet" }}
];
normalizeCalls = 0;
const first = root.filterApps(entries, "all", "arbol").map(e => e.id);
const firstCalls = normalizeCalls;
normalizeCalls = 0;
const second = root.filterApps(entries, "all", "web").map(e => e.id);
const secondCalls = normalizeCalls;
normalizeCalls = 0;
root.appRevision = 2;
entries[1].name = "Nuevo";
const third = root.filterApps(entries, "all", "nuevo").map(e => e.id);
const thirdCalls = normalizeCalls;
const empty = root.filterApps(entries, "all", "zzz").map(e => e.id);
process.stdout.write(JSON.stringify({{
  first, second, third, empty,
  firstCalls, secondCalls, thirdCalls
}}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["first"] == ["a.desktop"]
    assert data["second"] == ["b.desktop"]
    assert data["third"] == ["b.desktop"]
    assert data["empty"] == []
    # Primera búsqueda: 1 normalización de consulta + 2 de entradas.
    # Segunda: consulta (1) y cero entradas porque el haystack está cacheado.
    # Tercera: appRevision cambia e invalida la caché (1 + 2 de nuevo).
    assert data["firstCalls"] == 3
    assert data["secondCalls"] == 1
    assert data["thirdCalls"] == 3
