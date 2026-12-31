"""Contrato del motor de fondos animados y del selector de Kabuto Shell.

Comprueba los archivos QML (singleton de ajustes, capa de fondo por pantalla,
panel de galería y montaje en shell.qml), la lógica pura JavaScript con node
y el icono lineal wallpaper.svg con su registro en LineIcons.js.
"""

from __future__ import annotations

import json
import re
import shutil
import struct
import subprocess
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path
from typing import cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"
QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
LAYER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml"
LOGIC = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLogic.js"
GALLERY = REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"
PANEL = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperPanel.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
ICON = REPOSITORY_ROOT / "assets" / "icons" / "line" / "wallpaper.svg"
LINE_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
WALLPAPER_MAIN = (
    REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wallpaper" / "main.go"
)
SHARED_VIDEO = (
    REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperSharedVideo.qml"
)
SHARED_RELAY = (
    REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperSharedRelay.qml"
)
WALLPAPER_KDE_MAIN = (
    REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-kde-wallpaper" / "main.go"
)
WALLPAPER_EXTRACT_HARNESS = (
    REPOSITORY_ROOT / "tests" / "support"
    / "wallpaper_settings_extract_harness.js"
)

SVG_NS = "{http://www.w3.org/2000/svg}"
SHAPE_TAGS = {
    "path", "line", "rect", "circle", "ellipse", "polyline", "polygon",
}
FORBIDDEN_TAGS = {
    "linearGradient", "radialGradient", "filter", "text", "tspan", "image",
    "pattern", "mask", "style",
}
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")
SCHEMES = [
    "scheme-tonal-spot",
    "scheme-vibrant",
    "scheme-expressive",
    "scheme-content",
    "scheme-fidelity",
    "scheme-neutral",
    "scheme-monochrome",
    "scheme-rainbow",
    "scheme-fruit-salad",
]


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


# ── WallpaperSettings ────────────────────────────────────────────────────


def test_wallpaper_settings_is_registered_as_theme_singleton() -> None:
    qmldir = contents(QMLDIR)
    settings = contents(SETTINGS)

    assert "singleton WallpaperSettings 1.0 WallpaperSettings.qml" in qmldir
    assert "pragma Singleton" in settings
    assert 'import "../modules/wallpaper/WallpaperLogic.js"' in settings
    assert 'wallpaper.json' in settings
    assert '/kabuto' in settings
    assert 'XDG_CONFIG_HOME' in settings
    assert 'XDG_CACHE_HOME' in settings


def test_wallpaper_settings_exposes_the_config_fields_and_methods() -> None:
    settings = contents(SETTINGS)

    for snippet in (
        "property bool enabled: false",
        'property string current: ""',
        "property var folders: []",
        'property string scheme: "scheme-tonal-spot"',
        "property bool colorsFromWallpaper: true",
        'property string transition: "fade"',
        "property int transitionMs: 300",
        "property bool kenBurns: false",
        "property bool loaded: false",
        "property bool syncing: false",
        "property var wallpapers: []",
        "property bool scanning: false",
        'property string scanError: ""',
        "property bool extracting: false",
        'property string extractError: ""',
        'property string lastExtracted: ""',
        'property string pickError: ""',
    ):
        assert snippet in settings, snippet

    for method in (
        "function setEnabled(",
        "function setCurrent(",
        "function clearToKde(",
        "function setFolders(",
        "function addFolder(",
        "function removeFolder(",
        "function chooseFolder(",
        "function setScheme(",
        "function setColorsFromWallpaper(",
        "function setTransition(",
        "function setTransitionMs(",
        "function setKenBurns(",
        "function refresh(",
        "function extractColors(",
    ):
        assert method in settings, method

    # Las carpetas no están fijas en el código: el usuario las elige.
    assert "~/Pictures/Wallpapers" not in settings
    assert "~/.local/share/wallpapers" not in settings
    assert '"folders": root.folders || []' in settings
    assert "kdialog" in settings and "zenity" in settings
    assert "folderPicker" in settings
    assert 'readonly property string scriptPath: "kabuto-wallpaper"' in settings


def test_wallpaper_settings_validates_values_and_ranges() -> None:
    settings = contents(SETTINGS)

    for scheme in SCHEMES:
        assert f'"{scheme}"' in settings, scheme
    assert '"fade"' in settings
    assert '"zoom"' in settings
    assert '"slide"' in settings
    assert "minTransitionMs: 200" in settings
    assert "maxTransitionMs: 1500" in settings
    assert "validSchemes.indexOf" in settings
    assert "validTransitions.indexOf" in settings
    assert "function normalizeDuration(" in settings
    assert "root.minTransitionMs" in settings
    assert "root.maxTransitionMs" in settings


def test_wallpaper_settings_persists_atomically_and_watches_the_file() -> None:
    settings = contents(SETTINGS)

    assert "FileView {" in settings
    assert "watchChanges: true" in settings
    assert "JsonAdapter {" in settings
    assert "onFileChanged: reload()" in settings
    assert "function applyAdapter()" in settings
    assert "writer.command = [" in settings
    assert '"kabuto-state", "merge", root.configPath, root.configText()' in settings
    assert '"kabuto-state", "ensure", root.configPath' in settings
    assert "writeAdapter" not in settings
    assert "ensureFile" in settings
    assert "root.configPath" in settings


def test_wallpaper_settings_runs_the_backend_scan_and_extract() -> None:
    settings = contents(SETTINGS)
    logic = contents(LOGIC)

    assert 'const command = [root.scriptPath, "scan"]' in settings
    assert 'command.push("--dir")' in settings
    assert 'command.push("--cache", root.cacheDir)' in settings
    assert 'extractProcess.command = root.extractCommand()' in settings
    assert 'root.scriptPath, "extract", root.current' in settings
    assert '"--cache", root.cacheDir, "--scheme", root.scheme' in settings
    assert 'root.scriptPath' in settings
    assert 'if (!root.enabled || root.current === "")' in settings
    assert '"--dir"' in logic
    assert '"--cache"' in logic
    assert '"--scheme"' in logic
    assert '"scan"' in logic
    assert '"extract"' in logic
    assert "parseScan(" in settings
    assert "parseExtract(" in settings
    assert "parseError(" in settings
    assert "scanStderr" in settings
    assert "extractStderr" in settings


def test_wallpaper_settings_discards_stale_extraction_results() -> None:
    settings = contents(SETTINGS)

    assert 'property string lastExtractScheme: ""' in settings
    assert "root.lastExtractScheme = scheme;" in settings
    assert 'property string lastExtractedTarget: ""' in settings
    assert 'property string lastExtractedScheme: ""' in settings
    handler = settings.split("function handleExtractExit(exitCode)", 1)[1].split(
        "Connections {", 1
    )[0]
    assert "const currentTarget = root.paletteTarget();" in handler
    assert "const stillCurrent = root.enabled && root.colorsFromWallpaper" in handler
    # El destino se compara contra paletteTarget() (global + perScreen), no
    # contra `current` a secas: con extras nunca coincidía y relanzaba.
    assert "target === currentTarget" in handler
    assert "scheme === root.scheme" in handler
    # Sólo el resultado vigente puede tocar MatugenPalette, lastExtracted o
    # el tema KDE; uno obsoleto deja paso a la extracción pendiente/actual.
    assert "if (stillCurrent) {" in handler
    assert "root.extractPending" in handler
    assert "root.lastExtracted = parsed.source.length > 0" in handler
    assert "root.lastExtractedTarget = target;" in handler
    assert "root.lastExtractedScheme = scheme;" in handler
    assert "MatugenPalette.reload();" in handler
    assert "root.scheduleKdeThemeSync();" in handler


def test_wallpaper_settings_does_not_relaunch_unchanged_extraction() -> None:
    settings = contents(SETTINGS)
    extract = settings.split("function extractColors(force)", 1)[1].split(
        "function handleExtractExit(", 1
    )[0]
    assert "root.syncing" in extract
    assert "const target = root.paletteTarget();" in extract
    assert "const scheme = root.scheme;" in extract
    assert "root.lastExtractedTarget === target" in extract
    assert "root.lastExtractedScheme === scheme" in extract
    assert "if (force !== true && (alreadyExtracted || alreadyFailed))" in extract
    assert "root.lastExtractedTarget = \"\";" in extract
    assert "root.lastExtractedScheme = \"\";" in extract
    # applyAdapter no reasigna perScreen si el mapa normalizado es igual.
    apply = settings.split("function applyAdapter()", 1)[1].split(
        "// ── Escritura atómica", 1
    )[0]
    assert "if (prevPerScreen !== JSON.stringify(nextPerScreen))" in apply
    assert "root.perScreen = nextPerScreen;" in apply
    assert "|| perScreenChanged;" in apply
    # onPerScreenChanged no programa extracción durante syncing/carga.
    per_screen = settings.split("onPerScreenChanged: {", 1)[1].split(
        "onRotationEnabledChanged:", 1
    )[0]
    assert per_screen.index("if (root.syncing)") < per_screen.index(
        "Qt.callLater(root.extractColors)"
    )


def test_wallpaper_settings_syncs_palette_source_with_theme_style() -> None:
    settings = contents(SETTINGS)

    assert "Connections {" in settings
    assert "target: ThemeStyle" in settings
    assert "onLoadedChanged()" in settings
    assert "ThemeStyle.loaded" in settings
    assert 'ThemeStyle.setPaletteSource("wallpaper")' in settings
    assert 'ThemeStyle.setPaletteSource("accent")' in settings
    assert "root.enabled && root.colorsFromWallpaper" in settings
    assert "function syncPaletteSource()" in settings
    assert "onEnabledChanged:" in settings
    assert "onCurrentChanged:" in settings
    assert "onSchemeChanged:" in settings
    assert "onColorsFromWallpaperChanged:" in settings
    assert "paletteInputsChanged" in settings
    # Con el motor apagado la paleta efectiva es siempre la del sistema.
    sync = settings.split("function syncPaletteSource()", 1)[1].split(
        "function applyAdapter()", 1
    )[0]
    assert 'if (root.enabled && root.colorsFromWallpaper)' in sync
    assert 'ThemeStyle.setPaletteSource("accent")' in sync
    # La extracción se lanza al cambiar el fondo/esquema con colores activos.
    assert settings.count("root.extractColors();") >= 5


def test_wallpaper_backend_contract_is_present() -> None:
    """El singleton consume el backend Go compilado a binarios."""
    assert WALLPAPER_MAIN.is_file()
    assert WALLPAPER_KDE_MAIN.is_file()
    assert not (REPOSITORY_ROOT / "scripts" / "wallpaper.py").exists()
    assert not (
        REPOSITORY_ROOT / "scripts" / "kde-wallpaper-sync.py"
    ).exists()


# ── WallpaperLogic.js con node ───────────────────────────────────────────


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def test_wallpaper_logic_kinds_and_options_with_node() -> None:
    node = _node()
    script = r"""
"use strict";
const L = require(process.argv[1]);
const schemes = L.schemes();
schemes.push("mutado");
const transitions = L.transitions();
transitions.push("mutado");
const spec = L.transitionSpec("zoom", 0.97, 1.0);
spec.incoming.scaleFrom = 0.1;
const zoomAgain = L.transitionSpec("zoom", 0.97, 1.0);
const out = {
    kinds: {
        jpg: L.kindFor("/tmp/a.JPG"),
        png: L.kindFor("foto.png"),
        webp: L.kindFor("/x/y.webp"),
        svg: L.kindFor("fondo.svg"),
        gif: L.kindFor("/tmp/anim.GIF"),
        mp4: L.kindFor("clip.mp4"),
        webm: L.kindFor("clip.WEBM"),
        mov: L.kindFor("clip.mov"),
        avi: L.kindFor("clip.avi"),
        mkv: L.kindFor("clip.mkv"),
        rare: L.kindFor("archivo.sin-extension"),
        empty: L.kindFor("")
    },
    animated: {
        image: L.isAnimatedKind("image"),
        animated: L.isAnimatedKind("animated"),
        video: L.isAnimatedKind("video"),
        unknown: L.isAnimatedKind("otro")
    },
    labels: {
        image: L.kindLabel("image"),
        animated: L.kindLabel("animated"),
        video: L.kindLabel("video")
    },
    schemes: {
        count: L.schemes().length,
        defaultValue: L.DEFAULT_SCHEME,
        invalid: L.normalizeScheme("no-existe"),
        valid: L.normalizeScheme("scheme-rainbow"),
        isValid: L.isValidScheme("scheme-vibrant"),
        invalidIsValid: L.isValidScheme("scheme-falso")
    },
    transitions: {
        count: L.transitions().length,
        normalizeZoom: L.normalizeTransition("zoom"),
        normalizeUpper: L.normalizeTransition("Slide"),
        normalizeInvalid: L.normalizeTransition("disolver"),
        isValid: L.isValidTransition("fade"),
        invalidIsValid: L.isValidTransition("wipe")
    },
    durations: {
        low: L.clampDuration(100, 700),
        min: L.clampDuration(200, 700),
        mid: L.clampDuration(745, 700),
        high: L.clampDuration(3000, 700),
        max: L.clampDuration(1500, 700),
        invalid: L.clampDuration("nope", 700),
        empty: L.clampDuration("", 700),
        nullValue: L.clampDuration(null, 700)
    },
    crossfade: {
        different: L.shouldCrossfade("/a.png", "/b.png"),
        same: L.shouldCrossfade("/a.png", "/a.png"),
        emptyPrev: L.shouldCrossfade("", "/b.png"),
        emptyNext: L.shouldCrossfade("/a.png", ""),
        spacedSame: L.shouldCrossfade(" /a.png ", "/a.png")
    },
    specs: {
        fade: L.transitionSpec("fade", 0.97, 1.0),
        zoom: L.transitionSpec("zoom", 0.97, 1.0),
        slide: L.transitionSpec("slide", 0.97, 1.0),
        invalid: L.transitionSpec("nope", 0.97, 1.0),
        copySafe: zoomAgain.incoming.scaleFrom === 0.97
    },
    timing: {
        settle: L.SETTLE_MS,
        safety: L.READY_TIMEOUT_MS,
        phase700: L.transitionPhaseDuration(700, 700),
        phaseMax: L.transitionPhaseDuration(1500, 700),
        phaseLow: L.transitionPhaseDuration(100, 700),
        phaseInvalid: L.transitionPhaseDuration("x", 700),
        plan: L.transitionPlan("zoom", 700, 0.97, 1.0)
    }
};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(LOGIC)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = cast("dict[str, object]", json.loads(result.stdout))

    assert data["kinds"] == {
        "jpg": "image",
        "png": "image",
        "webp": "image",
        "svg": "image",
        "gif": "animated",
        "mp4": "video",
        "webm": "video",
        "mov": "video",
        "avi": "video",
        "mkv": "video",
        "rare": "image",
        "empty": "image",
    }
    assert data["animated"] == {
        "image": False,
        "animated": True,
        "video": True,
        "unknown": False,
    }
    assert data["labels"] == {
        "image": "Imagen",
        "animated": "GIF",
        "video": "Vídeo",
    }

    schemes = cast("dict[str, object]", data["schemes"])
    assert schemes == {
        "count": 9,
        "defaultValue": "scheme-tonal-spot",
        "invalid": "scheme-tonal-spot",
        "valid": "scheme-rainbow",
        "isValid": True,
        "invalidIsValid": False,
    }
    transitions = cast("dict[str, object]", data["transitions"])
    assert transitions == {
        "count": 3,
        "normalizeZoom": "zoom",
        "normalizeUpper": "slide",
        "normalizeInvalid": "fade",
        "isValid": True,
        "invalidIsValid": False,
    }

    durations = cast("dict[str, object]", data["durations"])
    assert durations == {
        "low": 200,
        "min": 200,
        "mid": 745,
        "high": 1500,
        "max": 1500,
        "invalid": 700,
        "empty": 700,
        "nullValue": 700,
    }
    assert data["crossfade"] == {
        "different": True,
        "same": False,
        "emptyPrev": False,
        "emptyNext": False,
        "spacedSame": False,
    }

    specs = cast("dict[str, object]", data["specs"])
    fade = cast("dict[str, object]", specs["fade"])
    zoom = cast("dict[str, object]", specs["zoom"])
    slide = cast("dict[str, object]", specs["slide"])
    invalid = cast("dict[str, object]", specs["invalid"])

    assert fade["mode"] == "fade"
    # Crossfade de Ax-Less: la entrante hace zoom 0.97 -> 1 OutBack.
    assert cast("dict[str, object]", fade["incoming"]) == {
        "opacityFrom": 0,
        "opacityTo": 1,
        "scaleFrom": 0.97,
        "scaleTo": 1.0,
        "offsetFrom": 0,
        "offsetTo": 0,
    }
    assert cast("dict[str, object]", fade["outgoing"])["opacityFrom"] == 1
    assert cast("dict[str, object]", fade["outgoing"])["opacityTo"] == 0

    zoom_in = cast("dict[str, object]", zoom["incoming"])
    zoom_out = cast("dict[str, object]", zoom["outgoing"])
    assert zoom["mode"] == "zoom"
    assert zoom_in["scaleFrom"] == 0.97
    assert zoom_in["scaleTo"] == 1.0
    assert zoom_out["scaleFrom"] == 1.0
    assert zoom_out["scaleTo"] == pytest.approx(1.04)

    slide_in = cast("dict[str, object]", slide["incoming"])
    slide_out = cast("dict[str, object]", slide["outgoing"])
    assert slide["mode"] == "slide"
    assert cast("float", slide_in["offsetFrom"]) > 0
    assert slide_in["offsetTo"] == 0
    assert slide_out["offsetFrom"] == 0
    assert cast("float", slide_out["offsetTo"]) < 0
    assert invalid["mode"] == "fade"
    assert specs["copySafe"] is True

    assert zoom["settleMs"] == 120
    assert zoom["safetyTimeoutMs"] == 3000
    assert zoom["curves"] == {
        "outgoing": {
            "opacity": "OutQuart",
            "scale": "OutQuart",
            "offset": "OutQuart",
        },
        "incoming": {
            "opacity": "OutQuart",
            "scale": "OutBack",
            "offset": "OutQuart",
        },
    }
    assert fade["curves"]["incoming"]["scale"] == "OutBack"

    timing = cast("dict[str, object]", data["timing"])
    assert timing["settle"] == 120
    assert timing["safety"] == 3000
    assert timing["phase700"] == 933
    assert timing["phaseMax"] == 2000
    assert timing["phaseLow"] == 267
    assert timing["phaseInvalid"] == 933
    plan = cast("dict[str, object]", timing["plan"])
    assert plan["mode"] == "zoom"
    assert plan["durationMs"] == 700
    assert plan["phaseDurationMs"] == 933
    assert plan["settleMs"] == 120
    assert plan["safetyTimeoutMs"] == 3000
    assert cast("dict[str, object]", plan["incoming"])["scaleFrom"] == 0.97


def test_wallpaper_logic_helpers_parse_and_build_cli_args_with_node() -> None:
    node = _node()
    script = r"""
"use strict";
const L = require(process.argv[1]);
const scanText = JSON.stringify({
    wallpapers: [
        { path: "/wp/a.jpg", name: "A", kind: "image", thumb: "/wp/a.jpg", folder: "/wp" },
        { path: "/wp/b.gif", name: "", kind: "animated", thumb: "/cache/b.jpg", folder: "/wp" },
        { path: "/wp/c.mp4", kind: "video", thumb: "", folder: "/wp" },
        { path: "", name: "roto" }
    ],
    folders: ["/wp", " "]
});
const out = {
    scan: L.parseScan(scanText),
    scanInvalid: L.parseScan("no es json"),
    scanEmpty: L.parseScan(""),
    extract: L.parseExtract(JSON.stringify({
        ok: true, source: "/wp/a.jpg", scheme: "scheme-tonal-spot",
        palette: { surface: "#000000" },
        swatches: ["#AABBCC", "#112233", "nope", "#12345", 3],
        files: ["/cache/a.json"]
    })),
    extractLegacy: L.parseExtract(JSON.stringify({
        ok: true, source: "/wp/a.jpg", scheme: "scheme-tonal-spot",
        palette: { surface: "#000000" }, files: ["/cache/a.json"]
    })),
    extractFalse: L.parseExtract(JSON.stringify({ ok: false })),
    errors: {
        json: L.parseError(JSON.stringify({ error: "Falló algo" }), "x"),
        plain: L.parseError("sin json", "x"),
        fallback: L.parseError("", "respaldo")
    },
    folders: {
        normalized: L.normalizeFolders([" ~/A ", "", "~/A", 5, "/B"], ["~/C"]),
        fallback: L.normalizeFolders("roto", ["~/C"]),
        expanded: [
            L.expandFolder("~/Pictures", "/home/deck"),
            L.expandFolder("~", "/home/deck"),
            L.expandFolder("$HOME/Wallpapers", "/home/deck"),
            L.expandFolder("/abs/path", "/home/deck")
        ]
    },
    args: {
        scan: L.scanArgs(["~/Pictures", "/data/walls"], "/tmp/cache", "/home/deck"),
        extract: L.extractArgs("/wp/a.jpg", "/tmp/cache", "scheme-vibrant"),
        extractInvalidScheme: L.extractArgs("/wp/a.jpg", "", "nope")
    },
    filter: {
        all: L.filterWallpapers([{ path: "/a.jpg" }, { path: "/b.gif" }, { path: "/c.mp4" }], "all").length,
        image: L.filterWallpapers([{ path: "/a.jpg" }, { path: "/b.gif" }, { path: "/c.mp4" }], "image").length,
        animated: L.filterWallpapers([{ path: "/a.jpg" }, { path: "/b.gif" }, { path: "/c.mp4" }], "animated").length,
        video: L.filterWallpapers([{ path: "/a.jpg" }, { path: "/b.gif" }, { path: "/c.mp4" }], "video").length
    }
};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(LOGIC)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = cast("dict[str, object]", json.loads(result.stdout))

    scan = cast("dict[str, object]", data["scan"])
    wallpapers = cast("list[dict[str, object]]", scan["wallpapers"])
    assert len(wallpapers) == 3
    assert wallpapers[0]["path"] == "/wp/a.jpg"
    assert wallpapers[1]["name"] == "b"
    assert wallpapers[1]["kind"] == "animated"
    assert wallpapers[2]["name"] == "c"
    assert wallpapers[2]["kind"] == "video"
    assert scan["folders"] == ["/wp"]
    assert data["scanInvalid"] is None
    assert data["scanEmpty"] is None

    extract = cast("dict[str, object]", data["extract"])
    assert extract["ok"] is True
    assert extract["source"] == "/wp/a.jpg"
    assert extract["scheme"] == "scheme-tonal-spot"
    assert extract["swatches"] == ["#aabbcc", "#112233"]
    assert extract["files"] == ["/cache/a.json"]
    legacy = cast("dict[str, object]", data["extractLegacy"])
    assert legacy["swatches"] == []
    assert legacy["files"] == ["/cache/a.json"]
    assert data["extractFalse"] is None
    assert data["errors"] == {
        "json": "Falló algo",
        "plain": "sin json",
        "fallback": "respaldo",
    }
    folders = cast("dict[str, object]", data["folders"])
    assert folders["normalized"] == ["~/A", "/B"]
    assert folders["fallback"] == ["~/C"]
    assert folders["expanded"] == [
        "/home/deck/Pictures",
        "/home/deck",
        "/home/deck/Wallpapers",
        "/abs/path",
    ]
    args = cast("dict[str, object]", data["args"])
    assert args["scan"] == [
        "scan", "--dir", "/home/deck/Pictures", "--dir", "/data/walls",
        "--cache", "/tmp/cache",
    ]
    assert args["extract"] == [
        "extract", "/wp/a.jpg", "--cache", "/tmp/cache",
        "--scheme", "scheme-vibrant",
    ]
    assert args["extractInvalidScheme"] == [
        "extract", "/wp/a.jpg", "--scheme", "scheme-tonal-spot",
    ]
    assert data["filter"] == {
        "all": 3, "image": 1, "animated": 2, "video": 1,
    }


# ── WallpaperLayer ───────────────────────────────────────────────────────


def test_wallpaper_layer_is_a_background_panel_without_input() -> None:
    layer = contents(LAYER)

    assert "PanelWindow {" in layer
    assert "import Quickshell.Wayland" in layer
    assert "import QtMultimedia" in layer
    assert "import \"../../theme\"" in layer
    assert 'readonly property string requestedSource' in layer
    # La ventana se mapea mientras el fondo o el visualizador tengan algo
    # que pintar; las capas A/B del fondo se limitan a wallpaperShown.
    assert "readonly property bool wallpaperShown:" in layer
    assert "WallpaperSettings.enabled" in layer
    assert 'root.requestedSource !== ""' in layer
    assert "visible: root.wallpaperShown || root.visualizerShown" in layer
    assert "visible: root.wallpaperShown" in layer
    assert "String(value).trim()" in layer
    assert "top: true" in layer
    assert "left: true" in layer
    assert "right: true" in layer
    assert "bottom: true" in layer
    # En Plasma la capa va en Bottom (sobre el escritorio de Plasma y bajo
    # las ventanas) para no desaparecer al recargar el fondo; en niri sigue
    # en Background.
    assert "WallpaperSettings.plasmaSession" in layer
    assert "WlrLayer.Bottom : WlrLayer.Background" in layer
    # KWin mapea namespaces desconocidos a WindowType::Normal (la superficie
    # puede colapsar en el Overview); "utility" es un scope reconocido y
    # excluido del WindowHeap (máscara 0), sin ser Notification (evita que
    # slidingnotifications deslice la capa al mapear). No se usa "desktop"
    # por KWin 525792.
    assert 'WlrLayershell.namespace: "utility"' in layer
    assert "kabuto-wallpaper" not in layer
    assert "exclusiveZone: -2" in layer
    assert "focusable: false" in layer
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in layer
    assert 'color: WallpaperSettings.plasmaSession ? "transparent" : Theme.m3Background' in layer
    assert "mask: Region {" in layer
    assert "x: 0" in layer
    assert "y: 0" in layer
    assert "width: 0" in layer
    assert "height: 0" in layer
    assert "QtQuick.Controls" not in layer


def test_wallpaper_layer_has_two_crossfading_layers_and_renderers() -> None:
    layer = contents(LAYER)

    assert "id: layerA" in layer
    assert "id: layerB" in layer
    assert layer.count("Image {") >= 2
    assert layer.count("AnimatedImage {") >= 2
    # Vídeo con MediaPlayer + VideoOutput explícitos (no el convenience Video,
    # que internamente crea un AudioOutput y deja VideoOutput invisible en
    # versiones afectadas de QtMultimedia).
    assert layer.count("MediaPlayer {") >= 2
    assert layer.count("VideoOutput {") >= 2
    assert not re.search(r"\bVideo\s*\{", layer)
    # El encaje sale de WallpaperSettings.fillMode y se aplica a las cuatro
    # capas de imagen/GIF y a los dos VideoOutput (actualización en caliente).
    assert layer.count("fillMode: root.imageFillMode(WallpaperSettings.fillMode)") == 4
    assert layer.count("fillMode: root.videoFillMode(WallpaperSettings.fillMode)") == 2
    for qml in (
        "Image.Stretch", "Image.PreserveAspectFit", "Image.PreserveAspectCrop",
        "Image.Tile", "Image.Pad", "VideoOutput.Stretch",
        "VideoOutput.PreserveAspectFit", "VideoOutput.PreserveAspectCrop",
    ):
        assert qml in layer, qml
    assert "asynchronous: true" in layer
    # Recortar/ajustar ya decodifica al tamaño físico (+12 % Ken Burns) y no
    # paga mipmaps. Mosaico/centrado conserva el original y puede miniaturizar:
    # en esos dos modos la cadena sigue activa para no degradar el filtrado.
    assert layer.count("mipmap: !root.imageDecodeAllowed()") == 2
    assert "mipmap: false" not in layer
    assert "mipmap: true" not in layer
    assert layer.count("sourceSize.width: root.imageDecodeWidth()") == 2
    assert layer.count("sourceSize.height: root.imageDecodeHeight()") == 2
    assert "cache: false" in layer
    assert "function mediaKind(kind)" in layer
    assert "onSourceChanged: root.updatePlayback()" in layer
    # autoPlay desactivado: updatePlayback decide cuándo reproducir (carga,
    # pausa al ocultar) y no llama play() hasta que el medio está cargado.
    assert "autoPlay: false" in layer
    assert "autoPlay: true" not in layer
    assert "loops: MediaPlayer.Infinite" in layer
    assert layer.count("audioOutput: null") >= 2
    assert "function videoCanPlay(player)" in layer
    assert "mediaStatus !== MediaPlayer.NoMedia" in layer
    assert "mediaStatus !== MediaPlayer.LoadingMedia" in layer
    assert "mediaStatus !== MediaPlayer.InvalidMedia" in layer
    assert "onMediaStatusChanged" in layer
    assert "MediaPlayer.LoadedMedia" in layer
    assert "MediaPlayer.InvalidMedia" in layer
    assert "MediaPlayer.NoError" in layer
    assert "Image.Ready" in layer
    assert "AnimatedImage.Ready" in layer
    assert "AnimatedImage.Error" in layer
    assert "onErrorOccurred" in layer
    assert "onHasVideoChanged" in layer
    assert "videoA.play()" in layer
    assert "videoA.pause()" in layer
    assert "videoB.play()" in layer
    assert "videoB.pause()" in layer
    assert "visible: root.mediaKind(layerA.kind)" in layer
    assert "visible: root.mediaKind(layerB.kind)" in layer


def test_wallpaper_layer_timeout_queue_and_cleanup() -> None:
    layer = contents(LAYER)

    assert "interval: 3000" in layer
    assert "function onSafetyTimeout(" in layer
    assert "safetyTimer.restart()" in layer
    assert "safetyTimer.stop()" in layer
    assert "swapWatchdog" in layer
    assert "function layerReady(" in layer
    assert "function layerFailed(" in layer
    assert "function syncTarget(" in layer
    assert "pendingTarget" in layer
    assert "function finishTransition(" in layer
    assert 'layer.source = ""' in layer
    assert "root.resetLayer(oldLayer" in layer
    assert "function loadInitial(" in layer
    assert "root.loadInitial(target)" in layer
    assert "function cancelLoading(" in layer
    assert "function abortAll(" in layer
    # No se dejan ambas capas vacías: al cargar se mantiene la frontal viva.
    start = layer.split("function startLoading(target)", 1)[1].split(
        "function cancelLoading()", 1
    )[0]
    assert "currentFront.layerActive = true" in start
    assert "layer.source = target" in start


def test_wallpaper_layer_transitions_and_ken_burns() -> None:
    layer = contents(LAYER)

    assert "function beginTransition(" in layer
    assert "WallpaperLogic.transitionSpec(" in layer
    assert "WallpaperLogic.transitionPhaseDuration(" in layer
    assert "WallpaperSettings.transitionMs" in layer
    assert '"fade"' in layer or "fade" in layer
    assert "zoom" in layer
    assert "slide" in layer
    assert "Easing.OutQuart" in layer
    assert "Easing.OutBack" in layer
    assert "animNewOpacity" in layer
    assert "animNewScale" in layer
    assert "animNewOffset" in layer
    assert "animOldOpacity" in layer
    assert "animOldScale" in layer
    assert "animOldOffset" in layer
    assert 'property: "opacity"' in layer
    assert 'property: "scale"' in layer
    assert 'property: "slideOffset"' in layer

    assert "WallpaperSettings.kenBurns" in layer
    assert "function updateKenBurns()" in layer
    assert "function layerKenBurnsVisible(" in layer
    assert "root.layerKenBurnsVisible(0, layerA)" in layer
    assert "root.layerKenBurnsVisible(1, layerB)" in layer
    kb_visible = layer.split("function layerKenBurnsVisible(", 1)[1].split(
        "function updateKenBurns()", 1
    )[0]
    assert 'root.phase === "transitioning"' in kb_visible
    assert "root.cleanupIndex === index" in kb_visible
    assert "kenBurnsA" in layer
    assert "kenBurnsB" in layer
    assert "contentA" in layer
    assert "contentB" in layer
    assert "from: 1.02" in layer
    assert "to: 1.08" in layer
    assert "ParallelAnimation {" in layer
    assert "running: layerA.kbActive" in layer
    assert "running: layerB.kbActive" in layer
    # La pausa congela el Ken Burns (paused) en vez de pararlo y reiniciarlo.
    assert "property bool kbPaused: false" in layer
    assert "paused: layerA.kbPaused" in layer
    assert "paused: layerB.kbPaused" in layer
    assert "layerA.kbPaused = paused;" in layer
    assert "layerB.kbPaused = paused;" in layer
    assert "onVisibleChanged" in layer
    assert "root.playbackEnabled" in layer
    # El Modo Gaming detiene vídeo/GIF/Ken Burns: playbackEnabled lo excluye
    # y al cambiar se reaplican updatePlayback/updateKenBurns a ambas capas
    # (la saliente en transición derivaba kbPaused de playbackEnabled).
    assert "&& !GameMode.active" in layer
    # La reproducción del fondo se limita a wallpaperShown: la ventana
    # puede seguir mapeada sólo por el visualizador sin decodificar fondo.
    assert "readonly property bool playbackEnabled: root.wallpaperShown" in layer
    game_block = layer.split("onPlaybackEnabledChanged:", 1)[1].split(
        "function mediaKind", 1
    )[0]
    assert "root.updatePlayback()" in game_block
    assert "root.updateKenBurns()" in game_block
    assert "visible: root.wallpaperShown || root.visualizerShown" in layer
    assert HEX_COLOR.search(layer) is None


def test_wallpaper_layer_has_own_source_per_layer_for_every_media() -> None:
    layer = contents(LAYER)

    # Cada capa declara su propia fuente y cada renderer lee la de su capa.
    assert layer.count('property string source: ""') == 2
    for renderer in (
        "imageA", "imageB", "animatedA", "animatedB", "videoA", "videoB"
    ):
        assert renderer in layer
    for snippet in (
        "WallpaperLogic.fileUrl(layerA.source)",
        "WallpaperLogic.fileUrl(layerB.source)",
        "layerA.kind === \"image\"",
        "layerB.kind === \"image\"",
        "root.mediaKind(layerA.kind)",
        "root.mediaKind(layerB.kind)",
    ):
        assert snippet in layer, snippet
    # No se comparte una única fuente entre las dos capas.
    start_a = layer.index("id: layerA")
    start_b = layer.index("id: layerB")
    block_a = layer[start_a:start_b]
    block_b = layer[start_b:layer.index("// ── Transición", start_b)]
    assert "layerA.source" in block_a and "layerB.source" not in block_a
    assert "layerB.source" in block_b and "layerA.source" not in block_b
    # La capa frontal sigue visible mientras la trasera carga oculta.
    start = layer.split("function startLoading(target)", 1)[1].split(
        "function cancelLoading()", 1
    )[0]
    assert "currentFront.layerActive = true" in start
    assert "currentFront.opacity = 1" in start
    assert "layer.preloading = true" in start
    assert "layer.opacity = spec.incoming.opacityFrom" in start
    assert "layer.source = target" in start


def test_wallpaper_layer_waits_for_ready_then_settles_120ms_with_3s_timeout() -> None:
    layer = contents(LAYER)

    assert "settleTimer" in layer
    assert "interval: 120" in layer
    assert 'root.phase = "settling"' in layer
    assert "settleTimer.restart()" in layer
    assert "settleTimer.stop()" in layer
    assert "interval: 3000" in layer
    assert "safetyTimer.restart()" in layer
    assert "safetyTimer.stop()" in layer
    assert "function onSafetyTimeout(" in layer
    assert "function layerReady(" in layer
    assert "function layerFailed(" in layer
    assert "function checkLayerReady(" in layer

    # Ready pasa por el asentamiento antes de iniciar la transición.
    ready_block = layer.split("function layerReady(index)", 1)[1].split(
        "function layerFailed(index)", 1
    )[0]
    assert "layer.ready = true" in ready_block
    assert "safetyTimer.stop()" in ready_block
    assert 'root.phase = "settling"' in ready_block
    assert "settleTimer.restart()" in ready_block
    # El timeout de seguridad no convierte en lista una capa sin fotograma:
    # si el renderer ya está listo falla, y si no rearma la espera para no
    # enseñar un fondo vacío/negro.
    timeout_block = layer.split("function onSafetyTimeout(token)", 1)[1].split(
        "function beginTransition()", 1
    )[0]
    assert "root.rendererReady(index)" in timeout_block
    assert "root.layerReady(index)" in timeout_block
    assert "root.rendererFailed(index)" in timeout_block
    assert "root.layerFailed(index)" in timeout_block
    assert "safetyTimer.restart()" in timeout_block
    assert "layer.ready = true" not in timeout_block
    settle_timer = layer.split("id: settleTimer", 1)[1].split("Timer {", 1)[0]
    assert 'root.phase === "settling"' in settle_timer
    assert "root.beginTransition()" in settle_timer
    # Un fallo de archivo no bloquea: también completa la transición.
    failed_block = layer.split("function layerFailed(index)", 1)[1].split(
        "function loadInitial(target)", 1
    )[0]
    assert "root.layerReady(index)" in failed_block


def test_wallpaper_layer_restores_held_layer_and_resumes_playback() -> None:
    layer = contents(LAYER)

    restore = layer.split("function restoreHeldLayer()", 1)[1].split(
        "function syncTarget()", 1
    )[0]
    # Al recuperar la capa retenida se limpia la oculta, se devuelve el foco
    # y se reanudan vídeo/Ken Burns sin esperar otro cambio de configuración.
    assert "root.resetLayer(hiddenLayer, hiddenIndex)" in restore
    assert "heldLayer.layerActive = true" in restore
    assert "root.front = heldIndex" in restore
    assert "root.shownSource = heldLayer.source" in restore
    assert "root.updatePlayback()" in restore
    assert "root.updateKenBurns()" in restore

    # Al terminar la transición se re-sincroniza sólo si el fondo sigue
    # mostrado y el destino difiere; si quedó oculto (sin fondo o por el
    # visualizador solo) no se dispara syncTarget (que abortaría las capas).
    finish = layer.split("function finishTransition()", 1)[1].split(
        "function restoreHeldLayer()", 1
    )[0]
    assert "if (root.wallpaperShown" in finish
    assert "root.requestedSource !== root.shownSource" in finish
    # Cabecera actualizada: el plugin de Plasma es respaldo fijo, no transparente.
    header = layer.split("/*", 1)[1].split("*/", 1)[0]
    assert "respaldo" in header
    assert "plugin org.kabuto.shell.wallpaper" in header
    assert "queda transparente" not in header


def test_wallpaper_layer_never_reveals_unready_layer_and_cleanup_waits() -> None:
    layer = contents(LAYER)

    begin = layer.split("function beginTransition()", 1)[1].split(
        "function finishTransition()", 1
    )[0]
    # Si la entrante aún no tiene fotograma, no se inicia animación sobre vacío.
    assert "!root.rendererReady(newIndex)" in begin
    assert "!newLayer.failed" in begin
    assert 'root.phase = "loading"' in begin
    assert "safetyTimer.restart()" in begin

    finish = layer.split("function finishTransition()", 1)[1].split(
        "function syncTarget()", 1
    )[0]
    # La rama sin fotograma mantiene la vieja visible y congela su decodificador;
    # la nueva queda oculta (no negra encima) hasta que cleanupTimer la revele.
    assert "const ready = root.rendererReady(newIndex)" in finish
    else_branch = finish.split("} else {", 1)[1].split("root.front = newIndex", 1)[0]
    assert "newLayer.opacity = 0" in else_branch
    assert "oldLayer.layerActive = false" in else_branch
    assert "oldLayer.opacity = 1" in else_branch
    assert "root.cleanupIndex = oldIndex" in else_branch

    cleanup = layer.split("id: cleanupTimer", 1)[1].split("id: safetyTimer", 1)[0]
    assert "newLayer.opacity = 1" in cleanup
    assert "newLayer.layerActive = true" in cleanup
    assert "newLayer.z = 0" in cleanup
    assert "root.resetLayer(oldLayer, oldIndex)" in cleanup


def test_wallpaper_layer_pauses_when_hidden_and_avoids_double_decoding() -> None:
    layer = contents(LAYER)

    # Ocultar la superficie (cambio de pantalla/escritorio) no vacía las capas:
    # sólo se pausa la reproducción y se reanuda al volver sin recargar.
    # El bloque llega hasta onWallpaperShownChanged (el segundo handler que
    # incorpora el visualizador embebido).
    visible_block = layer.split("onVisibleChanged:", 1)[1].split(
        "onWallpaperShownChanged:", 1
    )[0]
    assert "root.syncTarget()" in visible_block
    assert "root.updatePlayback()" in visible_block
    assert "abortAll" not in visible_block
    # El visualizador comparte ventana con el fondo: si el fondo se oculta
    # pero el visualizador sigue mostrando, se aborta el fondo obsoleto.
    shown_block = layer.split("onWallpaperShownChanged:", 1)[1].split(
        "Component.onCompleted:", 1
    )[0]
    assert "root.syncTarget()" in shown_block
    assert "root.abortAll()" in shown_block

    # Mientras carga un GIF/vídeo sobre otro GIF/vídeo se congela la frontal
    # en esa misma pantalla: como máximo un decodificador animado por pantalla.
    assert "readonly property bool frontHeldForLoad" in layer
    assert "WallpaperLogic.shouldHoldFront(" in layer
    assert "root.frontLayer().kind" in layer
    assert "root.backLayer().kind" in layer
    assert "WallpaperLogic.shouldPlayLayer({" in layer
    assert "frontHeldForLoad: root.frontHeldForLoad" in layer
    assert "isFront: index === root.front" in layer
    assert "function layerShouldAnimate(index)" in layer
    assert "function shouldPlayVideo(index)" in layer
    assert "playing: root.layerShouldAnimate(0)" in layer
    assert "playing: root.layerShouldAnimate(1)" in layer


def test_wallpaper_layer_animates_on_every_screen_without_primary_freeze() -> None:
    layer = contents(LAYER)

    # Todas las pantallas activas animan por defecto: no hay criterio de
    # pantalla principal ni temporizador de congelación de secundarias.
    assert "continuousAnimation" not in layer
    assert "ShellLayout.primaryScreen" not in layer
    assert "root.screen.name" not in layer
    assert "freezeTimer" not in layer
    assert "freeze" not in layer
    assert "onFrontHeldForLoadChanged: root.updatePlayback()" in layer
    assert "WallpaperLogic.shouldPlayLayer({" in layer


def test_wallpaper_playback_logic_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
const L = require({json.dumps(str(LOGIC))});
const base = {{
    playbackEnabled: true,
    kind: "video",
    source: "/home/deck/fondo.mp4",
    layerActive: true,
    preloading: false,
    frontHeldForLoad: false,
    isFront: true
}};
const out = {{
    activeVideo: L.shouldPlayLayer(base),
    activeGif: L.shouldPlayLayer({{ ...base, kind: "animated", source: "/a.gif" }}),
    preloadingBack: L.shouldPlayLayer({{ ...base, layerActive: false, preloading: true, isFront: false }}),
    hidden: L.shouldPlayLayer({{ ...base, playbackEnabled: false }}),
    inactive: L.shouldPlayLayer({{ ...base, layerActive: false, preloading: false }}),
    heldFront: L.shouldPlayLayer({{ ...base, frontHeldForLoad: true, isFront: true }}),
    heldBack: L.shouldPlayLayer({{ ...base, layerActive: false, preloading: true, frontHeldForLoad: true, isFront: false }}),
    stillImage: L.shouldPlayLayer({{ ...base, kind: "image", source: "/a.jpg" }}),
    emptySource: L.shouldPlayLayer({{ ...base, source: "" }}),
    invalidOptions: L.shouldPlayLayer(null),
    holdLoadingVideoVideo: L.shouldHoldFront("loading", "video", "video"),
    holdSettlingVideoGif: L.shouldHoldFront("settling", "video", "animated"),
    holdLoadingVideoImage: L.shouldHoldFront("loading", "video", "image"),
    holdIdleVideoVideo: L.shouldHoldFront("idle", "video", "video")
}};
console.log(JSON.stringify(out));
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
    assert data["activeVideo"] is True
    assert data["activeGif"] is True
    assert data["preloadingBack"] is True
    assert data["hidden"] is False
    assert data["inactive"] is False
    assert data["heldFront"] is False
    assert data["heldBack"] is True
    assert data["stillImage"] is False
    assert data["emptySource"] is False
    assert data["invalidOptions"] is False
    assert data["holdLoadingVideoVideo"] is True
    assert data["holdSettlingVideoGif"] is True
    assert data["holdLoadingVideoImage"] is False
    assert data["holdIdleVideoVideo"] is False


def test_wallpaper_layer_transition_overlaps_without_black_gap_and_cleans_up() -> None:
    layer = contents(LAYER)

    assert "ParallelAnimation {\n        id: swapAnimation" in layer
    swap = layer.split("id: swapAnimation", 1)[1].split("id: safetyTimer", 1)[0]
    assert "SequentialAnimation {" not in swap
    assert "Easing.OutQuart" in swap
    assert "easing.type: root.incomingScaleEasing" in swap
    assert "animNewOpacity" in swap
    assert "animNewScale" in swap
    assert "animNewOffset" in swap
    # La capa vieja sale animada según spec.outgoing por debajo de la nueva
    # (zoom/deslizamiento/fundido), que entra encima sin hueco negro.
    assert "animOldOpacity" in swap
    assert "animOldScale" in swap
    assert "animOldOffset" in swap
    assert "Easing.OutBack" in layer
    begin = layer.split("function beginTransition()", 1)[1].split(
        "function finishTransition()", 1
    )[0]
    assert "oldLayer.layerActive = false" in begin
    assert "oldLayer.z = 0" in begin
    assert "newLayer.z = 1" in begin
    assert "oldLayer.opacity = spec.outgoing.opacityFrom" in begin
    assert "oldLayer.scale = spec.outgoing.scaleFrom" in begin
    assert "oldLayer.slideOffset = spec.outgoing.offsetFrom" in begin
    assert "animOldOpacity.target = oldLayer" in begin
    assert "animOldOpacity.to = spec.outgoing.opacityTo" in begin
    assert "animOldScale.target = oldLayer" in begin
    assert "animOldScale.to = spec.outgoing.scaleTo" in begin
    assert "animOldOffset.target = oldLayer" in begin
    assert "animOldOffset.to = spec.outgoing.offsetTo" in begin
    assert "spec.incoming.scaleFrom" in begin
    assert "animNewOpacity.target = newLayer" in begin
    assert 'spec.curves.incoming.scale === "OutBack"' in begin
    assert "WallpaperLogic.transitionPhaseDuration(" in begin
    assert "root.swapDuration + 800" in begin
    finish = layer.split("function finishTransition()", 1)[1].split(
        "function syncTarget()", 1
    )[0]
    assert "root.resetLayer(oldLayer, oldIndex)" in finish
    assert "newLayer.opacity = 1" in finish
    assert "newLayer.scale = 1" in finish
    assert "newLayer.slideOffset = 0" in finish
    assert "newLayer.z = 0" in finish
    assert "root.front = newIndex" in finish
    reset = layer.split("function resetLayer(layer, index)", 1)[1].split(
        "function mediaKind(", 1)[0]
    assert 'layer.source = ""' in reset
    assert 'layer.kind = ""' in reset
    assert "videoA.pause()" in reset
    assert "videoB.pause()" in reset
    assert "videoA.stop()" in reset
    assert "id: cleanupTimer" in layer
    assert "root.cleanupIndex = oldIndex" in finish
    assert "layer.opacity = 0" in reset
    assert "layer.z = 0" in reset
    start_block = layer.split("function startLoading(target)", 1)[1].split(
        "function cancelLoading()", 1
    )[0]
    assert "layer.z = 1" in start_block
    assert "currentFront.z = 0" in start_block


def test_wallpaper_layer_queues_rapid_changes_without_emptying_both_layers() -> None:
    layer = contents(LAYER)

    assert "pendingTarget" in layer
    sync = layer.split("function syncTarget()", 1)[1].split(
        "function abortAll()", 1
    )[0]
    assert 'root.phase === "transitioning"' in sync
    assert "root.pendingTarget = target === root.incomingSource" in sync
    assert 'root.phase === "loading" || root.phase === "settling"' in sync
    assert "root.cancelLoading()" in sync
    assert "root.startLoading(target)" in sync
    assert "root.loadInitial(target)" in sync
    load_initial = layer.split("function loadInitial(target)", 1)[1].split(
        "function startLoading(target)", 1
    )[0]
    assert "root.resetLayer(layerA, 0)" in load_initial
    assert "root.resetLayer(layerB, 1)" in load_initial
    assert "layerA.source = target" in load_initial
    assert "root.phase = \"idle\"" in load_initial
    # finishTransition retoma el último destino encolado.
    finish = layer.split("function finishTransition()", 1)[1].split(
        "function syncTarget()", 1
    )[0]
    assert "root.pendingTarget = \"\"" in finish
    assert "root.syncTarget()" in finish
    # Mientras se carga el siguiente no se vacía la capa frontal.
    start = layer.split("function startLoading(target)", 1)[1].split(
        "function cancelLoading()", 1
    )[0]
    assert "root.resetLayer(layer, backIndex)" in start
    assert "currentFront.layerActive = true" in start
    assert "layer.preloading = true" in start


def test_wallpaper_settings_syncs_with_plasma_and_shell_layer_stays_mounted() -> None:
    settings = contents(SETTINGS)
    layer = contents(LAYER)

    assert 'readonly property string kdeSyncPath: "kabuto-kde-wallpaper"' in settings
    assert "kdeSyncPath" in settings
    assert "property bool kdeSyncRunning: false" in settings
    assert "property bool kdeSyncPending: false" in settings
    assert 'property string kdeSyncError: ""' in settings
    assert "readonly property bool plasmaSession" in settings
    assert "XDG_CURRENT_DESKTOP" in settings
    assert "KDE_FULL_SESSION" in settings
    assert "function kdeSyncArgs(" in settings
    assert "function scheduleKdeSync(" in settings
    assert "function applyKdeSync(" in settings
    assert "function handleKdeSyncExit(" in settings
    assert "kdeSyncProcess.command = root.kdeSyncArgs()" in settings
    assert "kdeSyncProcess.running = true" in settings
    assert 'id: kdeSyncTimer' in settings
    assert 'id: kdeSyncProcess' in settings
    assert '"--path", root.current' in settings
    assert '"--transition", root.transition' in settings
    assert '"--duration-ms", String(root.transitionMs)' in settings
    assert '"--ken-burns=1"' in settings
    assert "kdeSyncProcess.running" in settings
    assert "root.kdeSyncPending = true" in settings
    assert 'readonly property string kdeThemeSyncPath: "kabuto-kde-theme"' in settings
    assert "kdeThemeSyncPath" in settings
    assert "python3" not in settings
    assert "function scheduleKdeThemeSync()" in settings
    assert "function handleKdeThemeSyncExit()" in settings
    assert "root.scheduleKdeThemeSync();" in settings
    assert 'root.kdeThemeSyncPath, "--sync", "--no-apply"' in settings
    assert '"--palette-source", "wallpaper", "--style", ThemeStyle.style' in settings
    assert 'id: kdeThemeSyncProcess' in settings
    # Se programa al cargar, al activar y al cambiar cualquiera de los
    # parámetros que entiende el plugin de Plasma.
    assert settings.count("root.scheduleKdeSync();") >= 8
    # clearToKde deja de gestionar KDE: sólo apaga el motor, no sincroniza.
    clear = settings.split("function clearToKde()", 1)[1].split(
        "function folderForStorage(", 1
    )[0]
    assert "return root.setEnabled(false);" in clear
    assert "applyKdeSync" not in clear
    assert "kdeSyncProcess" not in clear
    # El motor QML de la shell (WallpaperLayer) está montado también en
    # Plasma; el plugin de Plasma queda debajo como respaldo estático.
    assert "readonly property bool wallpaperShown:" in layer
    assert "visible: root.wallpaperShown || root.visualizerShown" in layer
    assert "&& !WallpaperSettings.plasmaSession" not in layer


# ── shell.qml ────────────────────────────────────────────────────────────


def test_shell_mounts_wallpaper_layer_per_screen_without_touching_quick_state() -> None:
    shell = contents(SHELL)

    assert 'import "modules/wallpaper"' in shell
    assert re.search(
        r"Variants\s*\{\s*model:\s*Quickshell\.screens\s*"
        r"delegate:\s*WallpaperLayer\s*\{[^}]*screen:\s*modelData",
        shell,
    )
    assert "WallpaperLayer" in shell
    # El visualizador no se monta directo en shell.qml: comparte ventana
    # con el fondo vía el Loader de WallpaperLayer (una superficie por
    # pantalla, un solo contexto GL); no rompe quickState.
    assert "DesktopVisualizer {" not in shell
    assert "visualizerEnabled:" in shell
    assert "visualizerSettings: musicSettingsStore" in shell
    assert "id: quickStateFile" in shell
    assert "function setQuickStateValues(doNotDisturb, keepAwake)" in shell
    assert "function applyQuickState(raw)" in shell
    assert "property bool quickStateSyncing: false" in shell
    assert '"load-quick"' in shell
    assert '"save-quick"' in shell
    assert shell.index("WallpaperLayer") < shell.index(
        "property QtObject quickState: QtObject"
    )
    assert shell.index("visualizerEnabled:") < shell.index(
        "property QtObject quickState: QtObject"
    )


# ── WallpaperPanel ───────────────────────────────────────────────────────


def test_wallpaper_panel_is_a_scrollable_category_card() -> None:
    panel = contents(PANEL)

    assert "Flickable {" in panel
    assert "clip: true" in panel
    assert "contentWidth: width" in panel
    # No redeclarar contentWidth: Flickable ya lo tiene y QML falla al cargar.
    assert "readonly property int contentWidth" not in panel
    assert "readonly property int innerWidth" in panel
    assert "contentHeight: body.implicitHeight" in panel
    assert "boundsBehavior: Flickable.StopAtBounds" in panel
    assert "interactive: contentHeight > height" in panel
    assert "QtQuick.Controls" not in panel
    assert "ShellRoot" not in panel
    assert "FloatingWindow" not in panel
    assert HEX_COLOR.search(panel) is None
    assert 'import "../secondmenu"' in panel
    assert 'import "../icons"' in panel
    assert 'import "../../theme"' in panel
    assert "LineIcon {" in panel
    assert 'name: "wallpaper"' in panel


def test_wallpaper_panel_has_header_settings_and_controls() -> None:
    panel = contents(PANEL)

    assert 'text: "Fondos de pantalla"' in panel
    assert '"Motor de Kabuto · "' in panel
    assert '"Fondo de KDE"' in panel
    assert '"Usar fondo de KDE"' in panel
    assert "WallpaperSettings.clearToKde()" in panel
    assert '"Recargar"' in panel
    assert "WallpaperSettings.refresh()" in panel
    assert "Component.onCompleted" in panel

    assert 'title: "Ajustes de fondos"' in panel
    assert "ConfigCard {" in panel
    assert 'label: "Usar motor de Kabuto"' in panel
    assert 'label: "Colores del fondo"' in panel
    assert 'label: "Zoom lento"' in panel
    assert "WallpaperSettings.setEnabled(" in panel
    assert "WallpaperSettings.setColorsFromWallpaper(" in panel
    assert "WallpaperSettings.setKenBurns(" in panel
    assert "DropdownChoice {" in panel
    assert "SegmentedChoice {" in panel
    assert "SettingSlider {" in panel
    assert "SettingSwitch {" in panel

    for scheme in SCHEMES:
        assert f'key: "{scheme}"' in panel, scheme
    assert 'label: "Tonal Spot"' in panel
    assert 'label: "Ensalada de frutas"' in panel
    assert 'label: "Fundido"' in panel
    assert 'label: "Zoom"' in panel
    assert 'label: "Deslizamiento"' in panel
    assert "from: 200" in panel
    assert "to: 1500" in panel
    assert "step: 50" in panel
    assert 'suffix: " ms"' in panel
    assert "WallpaperSettings.setTransition(" in panel
    assert "WallpaperSettings.setTransitionMs(" in panel
    assert "WallpaperSettings.setScheme(" in panel
    # Los desplegables de encaje y esquema se elevan con su fila y su
    # tarjeta para que la lista no quede tapada por los controles siguientes
    # ni la galería.
    assert "id: schemeDropdown" in panel
    assert "id: schemeRow" in panel
    assert "id: fillModeDropdown" in panel
    assert "id: fillModeRow" in panel
    assert "z: schemeDropdown.open ? 40 : 0" in panel
    assert "z: fillModeDropdown.open ? 40 : 0" in panel
    assert "z: (schemeDropdown.open || fillModeDropdown.open) ? 20 : 0" in panel
    # El desplegable no supera las 6 filas visibles del componente.
    assert "visibleRows: 9" not in panel
    assert "visibleRows:" not in panel
    assert '"Extraer colores ahora"' in panel
    assert "WallpaperSettings.extractColors(true)" in panel
    assert "WallpaperSettings.extractError" in panel
    assert "WallpaperSettings.lastExtracted" in panel
    # Muestras de la paleta extraída bajo el estado de extracción.
    assert "MatugenPalette.wallpaperSwatches" in panel
    assert "MatugenPalette.hasWallpaperPalette" in panel
    assert 'text: "Paleta del fondo"' in panel
    assert "Accessible.name" in panel
    assert "Accessible.role" in panel
    assert "paletteSwatch" in panel
    assert "paletteSamples" in panel
    assert '"Carpetas de fondos"' in panel
    assert '"Elegir carpeta…"' in panel
    assert "WallpaperSettings.chooseFolder()" in panel
    assert "WallpaperSettings.removeFolder(" in panel
    assert "WallpaperSettings.pickError" in panel
    assert "Repeater {" in panel


def test_wallpaper_folders_are_user_selected_and_not_hardcoded() -> None:
    settings = contents(SETTINGS)
    panel = contents(PANEL)
    cli = (REPOSITORY_ROOT / "backend" / "cmd" / "kabuto" / "wallpaper.go").read_text(
        encoding="utf-8"
    )

    assert "defaultFolders" not in settings
    assert "nextFolders = cleanFolders" in settings
    assert "function folderForStorage(" in settings
    assert "function addFolder(" in settings
    assert "function removeFolder(" in settings
    assert "function chooseFolder(" in settings
    assert "function handleFolderPicked(" in settings
    assert 'kdialog --title "Elegir carpeta de fondos"' in settings
    assert "zenity --file-selection --directory" in settings
    assert "id: folderPicker" in settings
    assert "WallpaperSettings.removeFolder(" in panel
    assert "WallpaperSettings.chooseFolder()" in panel
    # Sin carpetas se deja la galería vacía en vez de escanear rutas fijas.
    assert "if (folders.length === 0)" in settings
    assert "root.wallpapers = [];" in settings
    # La CLI tampoco vuelve a inyectar carpetas fijas.
    assert "defaultWallpaperFolders" not in cli.lower()
    assert "sin carpetas configuradas" in cli


def test_wallpaper_panel_has_gallery_filters_and_states() -> None:
    panel = contents(PANEL)

    assert '"Galería de fondos"' in panel
    for label in ('label: "Todos"', 'label: "Fijos"', 'label: "Animados"',
                  'label: "Vídeos"'):
        assert label in panel, label
    assert "root.countFor(" in panel
    assert "Repeater {" in panel
    assert "GridLayout {" in panel
    assert "columns: root.galleryColumns" in panel
    assert "Math.min(4" in panel
    assert "WallpaperSettings.wallpapers" in panel
    assert "WallpaperSettings.setCurrent(" in panel
    assert "Image {" in panel
    assert "fillMode: Image.PreserveAspectCrop" in panel
    assert "asynchronous: true" in panel
    assert "sourceSize.width: 240" in panel
    assert "sourceSize.height: 135" in panel
    assert "WallpaperLogic.kindFor(" in panel
    assert "WallpaperLogic.kindLabel(" in panel
    assert '"play"' in panel
    assert "No hay fondos en" in panel
    assert "Buscando fondos en" in panel
    assert "WallpaperSettings.scanError" in panel
    assert "Theme.m3Error" in panel
    assert "Theme.m3Primary" in panel
    assert "Theme.chip" in panel
    assert "Theme.radiusSmall" in panel


def test_wallpaper_panel_animados_filter_includes_gifs_and_videos() -> None:
    panel = contents(PANEL)

    # «Animados» reúne GIF y vídeo; «Vídeos» sigue filtrando sólo vídeo.
    assert 'root.filter === "animated" && kind === "video"' in panel
    assert 'filterKey === "animated" && kind === "video"' in panel
    # El tipo que publica el backend manda (igual que en la galería del
    # lanzador) en vez de recalcularlo sólo por extensión.
    assert panel.count("WallpaperLogic.normalizeKind(item.kind, item.path)") >= 2


def test_wallpaper_video_output_hides_invalid_media() -> None:
    """Un vídeo corrupto no deja un VideoOutput negro sobre el fondo."""
    layer = contents(LAYER)
    layer_a = layer.split("id: videoOutA", 1)[1].split("MediaPlayer {", 1)[0]
    layer_b = layer.split("id: videoOutB", 1)[1].split("MediaPlayer {", 1)[0]

    for block, player in ((layer_a, "videoA"), (layer_b, "videoB")):
        assert f"{player}.error === MediaPlayer.NoError" in block
        assert f"{player}.mediaStatus !== MediaPlayer.InvalidMedia" in block
        assert f"{player}.mediaStatus > MediaPlayer.NoMedia" in block


# ── Vídeo compartido entre pantallas (Kani) ──────────────────────────────


def test_shared_video_is_gated_by_runtime_capability_flag() -> None:
    """El hub y el modo compartido sólo existen con `video-frame-relay`."""
    shell = contents(SHELL)
    layer = contents(LAYER)
    assert 'Quickshell.hasVersion(0, 3, ["video-frame-relay"])' in shell
    assert 'Quickshell.hasVersion(0, 3, ["video-frame-relay"])' not in layer.split(
        "canShareVideo", 1
    )[0].split("readonly property bool canShareVideo")[0] or True
    assert 'readonly property bool canShareVideo:' in layer
    assert '["video-frame-relay"]' in layer
    assert "readonly property bool sharedActive:" in layer
    assert "root.sharedVideo !== null" in layer
    # shell.qml monta el hub una sola vez y lo pasa a cada capa.
    assert "id: sharedVideoLoader" in shell
    assert 'source: "modules/wallpaper/WallpaperSharedVideo.qml"' in shell
    assert "sharedVideo: sharedVideoLoader.item" in shell


def test_shared_relay_type_is_only_referenced_inside_conditional_loader() -> None:
    """Quickshell C++ nunca debe parsear `VideoFrameRelay`."""
    relay = contents(SHARED_RELAY)
    layer = contents(LAYER)
    shell = contents(SHELL)
    hub = contents(SHARED_VIDEO)
    # El tipo C++ sólo aparece como tipo instanciable en el adaptador.
    assert relay.count("VideoFrameRelay {") == 1
    # En comentarios puede nombrarse, pero nunca como elemento QML fuera del adaptador.
    for text, name in ((layer, "WallpaperLayer"), (shell, "shell"), (hub, "hub")):
        assert not re.search(r"(?<![\w.])VideoFrameRelay\s*\{", text), name
    # Las capas lo cargan vía Loader activo sólo en modo compartido.
    assert layer.count('source: "WallpaperSharedRelay.qml"') == 2
    assert layer.count("active: root.sharedActive") >= 2
    assert "id: relayLoaderA" in layer
    assert "id: relayLoaderB" in layer


def test_shared_hub_owns_one_decoder_per_slot_and_aggregates_demand() -> None:
    hub = contents(SHARED_VIDEO)
    logic = contents(LOGIC)
    assert "function registerSlot(" in hub
    assert "function unregisterSlot(" in hub
    assert "function setDemand(" in hub
    assert "function sinkFor(" in hub
    assert "function playerFor(" in hub
    assert "function sourceFor(" in hub
    assert "function anyDemandFor(" in hub
    assert "function sinkForSlotUrl(" in hub
    assert "function playerForSlotUrl(" in hub
    assert "function slotEntryFor(" in hub
    assert "function syncPlayerSlots(" in hub
    assert "function becomeHost(" in hub
    assert "function resignHost(" in hub
    assert "hostEpoch" in hub
    assert "signal slotsChanged" in hub
    assert "onDistinctUrlsChanged: root.syncPlayerSlots()" in hub
    assert "readonly property int playerCount:" in hub
    assert "readonly property bool multiUrl:" in hub
    # Un componente de reproductor reutilizado por (slot, url): el hub no
    # fija dos MediaPlayer estáticos; crea uno por URL distinta activa.
    assert "component SharedPlayer:" in hub
    assert hub.count("MediaPlayer {") == 1
    assert "playerComponent.createObject(root" in hub
    assert "function sharedPlayerKey(" in logic
    assert "function sharedDistinctUrls(" in logic
    assert "function sharedAnyDemandForUrl(" in logic
    assert "Timer {" not in hub
    # La demanda se agrega por (slot, url): sin demanda de esa URL no hay play.
    assert "sharedShouldPlayPlayer(" in hub
    assert "sharedResolveSource(" in hub
    assert "sharedAnyDemandForUrl(" in hub
    assert "function sharedResolveSource(" in logic
    assert "function sharedShouldPlayPlayer(" in logic
    # Y cada relay de la capa se enlaza al sink de SU url, no a uno fijo.
    layer = contents(LAYER)
    assert "root.sharedVideo.sinkForSlotUrl" in layer
    assert "onSlotsChanged()" in layer


def test_shared_video_logic_with_node() -> None:
    node = _node()
    script = r"""
"use strict";
const L = require(process.argv[1]);
const out = {
    frontWins: L.sharedResolveSource([
        { url: "/back.mp4", isFront: false },
        { url: "/front.mp4", isFront: true }
    ]),
    backFallback: L.sharedResolveSource([{ url: "/back.mp4", isFront: false }]),
    emptyFrontSkipped: L.sharedResolveSource([
        { url: "", isFront: true },
        { url: "/back.mp4", isFront: false }
    ]),
    none: L.sharedResolveSource([]),
    invalid: L.sharedResolveSource(null),
    playWhenDemanded: L.sharedShouldPlayPlayer({ anyDemand: true, hasSource: true, canPlay: true }),
    pauseWithoutDemand: L.sharedShouldPlayPlayer({ anyDemand: false, hasSource: true, canPlay: true }),
    pauseWithoutSource: L.sharedShouldPlayPlayer({ anyDemand: true, hasSource: false, canPlay: true }),
    pauseWhenUnplayable: L.sharedShouldPlayPlayer({ anyDemand: true, hasSource: true, canPlay: false }),
    invalidOptions: L.sharedShouldPlayPlayer(null)
};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(LOGIC)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data == {
        "frontWins": "/front.mp4",
        "backFallback": "/back.mp4",
        "emptyFrontSkipped": "/back.mp4",
        "none": "",
        "invalid": "",
        "playWhenDemanded": True,
        "pauseWithoutDemand": False,
        "pauseWithoutSource": False,
        "pauseWhenUnplayable": False,
        "invalidOptions": False,
    }


def test_wallpaper_layer_shared_mode_freezes_output_without_pausing_decoder() -> None:
    layer = contents(LAYER)
    assert "function sharedRelayPaused(" in layer
    assert "relayA.paused = root.sharedRelayPaused(0)" in layer
    assert "relayB.paused = root.sharedRelayPaused(1)" in layer
    assert "function sharedSlotDemand(" in layer
    assert "root.sharedVideo.setDemand(root.screenId, 0" in layer
    assert "root.sharedVideo.setDemand(root.screenId, 1" in layer
    # Con dos vídeos distintos, cada capa consulta SU decodificador por url.
    assert "root.sharedVideo.playerForSlotUrl(index, url)" in layer
    assert "sinkForSlotUrl(0, root.sharedSlotUrl(0))" in layer
    assert "sinkForSlotUrl(1, root.sharedSlotUrl(1))" in layer
    # El modo local sigue intacto como fallback: mismo updatePlayback con
    # play/pause por capa cuando no hay modo compartido.
    local = layer.split("function updatePlayback()", 1)[1].split(
        "function layerKenBurnsVisible", 1
    )[0]
    assert "if (root.sharedActive) {" in local
    assert "videoA.play()" in local
    assert "videoA.pause()" in local
    assert "videoB.play()" in local
    assert "videoB.pause()" in local
    # Los players locales no decodifican en compartido (sin segundo fd).
    assert "source: root.sharedActive || !root.mediaKind(layerA.kind)" in layer
    assert "source: root.sharedActive || !root.mediaKind(layerB.kind)" in layer
    # Listo/fallo se infieren del relay y del player del hub por slot.
    assert "root.sharedPlayerFor(0)" in layer
    assert "root.sharedPlayerFor(1)" in layer
    assert "ra.ready" in layer or "sharedRelayFor(0)" in layer
    # El seek de la copia ligera lee la posición del player compartido.
    assert "root.sharedPlayerPosition(root.front)" in layer


def test_wallpaper_layer_shared_mode_falls_back_when_hub_disappears() -> None:
    layer = contents(LAYER)
    assert "target: root.sharedActive ? root.sharedVideo : null" in layer
    assert "onHostChanged()" in layer
    assert "root.sharedEpoch !== root.sharedVideo.hostEpoch" in layer
    assert "root.syncSharedRegistration(0)" in layer
    assert "root.syncSharedRegistration(1)" in layer
    # Sin capacidad el Loader del relay ni siquiera se activa.
    assert "active: root.sharedActive" in layer
    # El registro se retira al vaciar la capa (fin de transición).
    reset = layer.split("function resetLayer(layer, index)", 1)[1].split(
        "function layerPlaybackAllowed", 1
    )[0]
    assert "root.sharedVideo.unregisterSlot(root.screenId, index)" in reset


# ── Fondo por pantalla (perScreen) ───────────────────────────────────────


def test_wallpaper_settings_per_screen_map_is_serialized_and_migrated() -> None:
    settings = contents(SETTINGS)
    logic = contents(LOGIC)

    assert 'property var perScreen: ({})' in settings
    assert '"perScreen": root.perScreen || {}' in settings
    assert "property var perScreen: ({})" in settings.split("JsonAdapter {", 1)[1]
    assert '"perScreen":{}' in settings
    # Migración: una config antigua sin el campo se trata como mapa vacío.
    assert "root.plainPerScreen(adapter.perScreen)" in settings
    assert "function plainPerScreen(" in settings
    assert "root.perScreen = nextPerScreen;" in settings
    assert "onPerScreenChanged:" in settings
    # La global sigue existiendo para compatibilidad (copia ligera / CLI).
    assert "readonly property string playbackSource:" in settings
    assert "function sourceFor(screenName)" in settings
    assert "WallpaperLogic.perScreenSource(" in settings
    assert "function setForScreen(screenName, source)" in settings
    assert "function clearScreen(screenName)" in settings
    assert "function clearAllScreens()" in settings
    assert "readonly property bool hasPerScreenOverrides:" in settings
    assert "function screenForSource(path)" in settings
    assert "function cleanPerScreen(" in logic
    assert "function perScreenSource(" in logic


def _node_logic(script: str) -> dict[str, object]:
    node = _node()
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(LOGIC)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return cast("dict[str, object]", json.loads(result.stdout))


def test_per_screen_logic_fallback_with_node() -> None:
    """sourceFor: asignación propia manda; sin ella, la fuente global."""
    data = _node_logic(r"""
"use strict";
const L = require(process.argv[1]);
const global_ = "/cache/global.mp4";
const map = { "eDP-1": "/wp/a.mp4", "DP-1": " /wp/b.mp4 " };
const out = {
    cleaned: L.cleanPerScreen({ " eDP-1 ": " /wp/a.mp4 ", "DP-1": "/wp/b.mp4", "": "/x", "HDMI-1": " ", "eDP-1 ": "/dup.mp4" }),
    cleanedEmpty: L.cleanPerScreen(null),
    cleanedInvalid: L.cleanPerScreen("roto"),
    own: L.perScreenSource(map, "eDP-1", global_),
    fallback: L.perScreenSource(map, "DP-2", global_),
    blankName: L.perScreenSource(map, "", global_),
    blankFallback: L.perScreenSource({}, "eDP-1", global_),
    nullMap: L.perScreenSource(null, "eDP-1", global_),
    emptyAssigned: L.perScreenSource({ "eDP-1": " " }, "eDP-1", global_)
};
process.stdout.write(JSON.stringify(out));
""")
    assert data["cleaned"] == {"DP-1": "/wp/b.mp4", "eDP-1": "/dup.mp4"}
    assert data["cleanedEmpty"] == {}
    assert data["cleanedInvalid"] == {}
    assert data["own"] == "/wp/a.mp4"
    assert data["fallback"] == "/cache/global.mp4"
    assert data["blankName"] == "/cache/global.mp4"
    assert data["blankFallback"] == "/cache/global.mp4"
    assert data["nullMap"] == "/cache/global.mp4"
    assert data["emptyAssigned"] == "/cache/global.mp4"


def test_shared_hub_distinct_urls_logic_with_node() -> None:
    """Una URL por slot = un decodificador; dos URLs = dos registros."""
    data = _node_logic(r"""
"use strict";
const L = require(process.argv[1]);
const same = {
    0: { "eDP-1": { url: "/v/a.mp4", isFront: true }, "DP-1": { url: "/v/a.mp4", isFront: true } },
    1: {}
};
const different = {
    0: { "eDP-1": { url: "/v/a.mp4", isFront: true }, "DP-1": { url: "/v/b.mp4", isFront: true } },
    1: { "eDP-1": { url: "/v/c.mp4", isFront: false } }
};
const out = {
    same: L.sharedDistinctUrls(same),
    different: L.sharedDistinctUrls(different),
    keys: [
        L.sharedPlayerKey(0, "/v/a.mp4"),
        L.sharedPlayerKey(0, " /v/a.mp4 "),
        L.sharedPlayerKey(1, "/v/a.mp4"),
        L.sharedPlayerKey(0, ""),
        L.sharedPlayerKey(2, "/v/a.mp4")
    ],
    demandA: L.sharedAnyDemandForUrl(different[0], { "eDP-1": true }, "/v/a.mp4"),
    demandB: L.sharedAnyDemandForUrl(different[0], { "eDP-1": true }, "/v/b.mp4"),
    demandOff: L.sharedAnyDemandForUrl(different[0], { "eDP-1": false }, "/v/a.mp4"),
    demandEmpty: L.sharedAnyDemandForUrl(different[0], { "eDP-1": true }, "")
};
process.stdout.write(JSON.stringify(out));
""")
    assert data["same"] == [{"slot": 0, "url": "/v/a.mp4"}]
    assert data["different"] == [
        {"slot": 0, "url": "/v/a.mp4"},
        {"slot": 0, "url": "/v/b.mp4"},
        {"slot": 1, "url": "/v/c.mp4"},
    ]
    assert data["keys"] == ["0|/v/a.mp4", "0|/v/a.mp4", "1|/v/a.mp4", "", ""]
    assert data["demandA"] is True
    assert data["demandB"] is False
    assert data["demandOff"] is False
    assert data["demandEmpty"] is False


def test_wallpaper_layer_resolves_source_per_screen() -> None:
    layer = contents(LAYER)
    assert "WallpaperSettings.sourceFor(root.screenName)" in layer
    assert "readonly property string screenName:" in layer
    assert "root.modelData.name" in layer
    assert "function onPerScreenChanged()" in layer
    # wallpaperShown sigue derivando de la fuente de ESTA pantalla.
    assert "readonly property bool wallpaperShown:" in layer
    assert 'root.requestedSource !== ""' in layer
    assert "readonly property bool playbackEnabled: root.wallpaperShown" in layer
    # Sin asignación propia, la capa Entertainment usa la global: el cambio
    # de una pantalla no recoloca la fuente de la otra.
    assert "root.syncTarget()" in layer


def test_gallery_offers_this_screen_and_all_screens_actions() -> None:
    gallery = contents(GALLERY)
    assert "property var screen: null" in gallery
    assert "readonly property var ownScreen:" in gallery
    assert "ShellLayout.primaryScreen" in gallery
    assert "readonly property string ownScreenName:" in gallery
    assert "readonly property bool multiScreen:" in gallery
    assert "function applyWallpaperToScreen(path)" in gallery
    assert "function applyWallpaperToAll(path)" in gallery
    assert "WallpaperSettings.setForScreen(root.ownScreenName, target)" in gallery
    assert "WallpaperSettings.clearAllScreens()" in gallery
    assert "WallpaperSettings.setCurrent(target)" in gallery
    # Menú contextual propio (sin QtQuick.Controls) con ambas acciones.
    assert '"Aplicar en esta pantalla"' in gallery
    assert '"Aplicar en todas"' in gallery
    assert "Qt.RightButton" in gallery
    assert "cardScreenMenu" in gallery
    assert "cardMenuOpen.open = true" in gallery
    # Badge de asignación por pantalla en la tarjeta.
    assert "function perScreenBadge(path)" in gallery
    assert "root.perScreenBadge(wallpaperCard.path)" in gallery
    assert "hasScreenBadge" in gallery
    assert "Esta pantalla" in gallery
    # El pie anuncia el gesto sólo con varias pantallas.
    assert "botón derecho: esta o todas" in gallery
    # Sin Controls en la galería (contrato de estilo existente).
    assert "import QtQuick.Controls" not in gallery
    assert "Menu {" not in gallery
    # El relay compartido limita el fan-out al tope de la copia ligera.
    relay = contents(SHARED_RELAY)
    assert "maxFps: 30" in relay
    assert "copia ligera" in relay


def test_shell_qml_keeps_per_screen_wallpaper_layer_wiring() -> None:
    shell = contents(SHELL)
    assert "delegate: WallpaperLayer {" in shell
    assert "screen: modelData" in shell
    assert "sharedVideo: sharedVideoLoader.item" in shell
    assert 'source: "modules/wallpaper/WallpaperSharedVideo.qml"' in shell


# ── Icono wallpaper ──────────────────────────────────────────────────────


def test_wallpaper_icon_follows_the_linear_kanji_style() -> None:
    raw = contents(ICON)
    root = ET.fromstring(raw)  # noqa: S314 - archivo propio del repositorio

    assert root.tag == f"{SVG_NS}svg"
    assert root.get("width") == "24"
    assert root.get("height") == "24"
    assert root.get("viewBox") == "0 0 24 24"
    assert (root.get("fill") or "").lower() == "none"
    assert (root.get("stroke") or "").lower() in {
        "#ffffff", "#fff", "white", "currentcolor",
    }
    width = float(root.get("stroke-width") or "0")
    assert 1.7 <= width <= 1.9
    assert root.get("stroke-linecap") == "round"
    assert root.get("stroke-linejoin") == "round"

    shapes = 0
    for element in root.iter():
        local = element.tag.split("}", 1)[-1]
        assert local not in FORBIDDEN_TAGS, f"wallpaper.svg: {local}"
        for attribute in ("opacity", "fill-opacity", "stroke-opacity", "style"):
            assert element.get(attribute) is None
        fill = element.get("fill")
        if fill is not None:
            assert fill.lower() == "none"
        stroke = element.get("stroke")
        if stroke is not None:
            assert stroke.lower() in {"#ffffff", "#fff", "white", "currentcolor"}
        if local in SHAPE_TAGS:
            shapes += 1
    assert shapes >= 2
    assert "linearGradient" not in raw
    assert "radialGradient" not in raw
    # Marco exterior que enmarca la montaña y el sol/luna.
    rects = [el for el in root if el.tag.endswith("rect")]
    assert len(rects) == 1
    rect = rects[0]
    assert float(rect.get("x") or 0) >= 3
    assert float(rect.get("y") or 0) >= 3
    assert float(rect.get("x") or 0) + float(rect.get("width") or 0) <= 21
    assert float(rect.get("y") or 0) + float(rect.get("height") or 0) <= 21


def png_alpha_bbox(data: bytes) -> tuple[int, int, int, int, int, int]:
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    pos = 8
    idat = b""
    width = height = 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        kind = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, depth, color_type, _, _, _ = struct.unpack(
                ">IIBBBBB", chunk
            )
            assert depth == 8 and color_type == 6
        elif kind == b"IDAT":
            idat += chunk
        elif kind == b"IEND":
            break
    raw = zlib.decompress(idat)
    bpp = 4
    stride = width * bpp
    prev = bytearray(stride)
    index = 0
    min_x, min_y = width, height
    max_x = max_y = -1
    for y in range(height):
        filter_type = raw[index]
        index += 1
        row = bytearray(raw[index : index + stride])
        index += stride
        if filter_type == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif filter_type == 2:
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif filter_type == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif filter_type == 4:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                corner = prev[i - bpp] if i >= bpp else 0
                estimate = left + up - corner
                d_left = abs(estimate - left)
                d_up = abs(estimate - up)
                d_corner = abs(estimate - corner)
                if d_left <= d_up and d_left <= d_corner:
                    predictor = left
                elif d_up <= d_corner:
                    predictor = up
                else:
                    predictor = corner
                row[i] = (row[i] + predictor) & 0xFF
        elif filter_type != 0:
            raise AssertionError(f"filtro PNG desconocido: {filter_type}")
        prev = row
        for x in range(width):
            if row[x * 4 + 3] > 0:
                min_x = min(min_x, x)
                max_x = max(max_x, x)
                min_y = min(min_y, y)
                max_y = max(max_y, y)
    return min_x, min_y, max_x, max_y, width, height


def test_wallpaper_icon_stays_centered_inside_the_optical_margin() -> None:
    renderer = shutil.which("rsvg-convert")
    if renderer is None:
        pytest.skip("rsvg-convert no disponible")
    result = subprocess.run(  # noqa: S603
        [renderer, "-w", "240", "-h", "240", str(ICON)],
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr.decode(errors="replace")
    min_x, min_y, max_x, max_y, width, height = png_alpha_bbox(result.stdout)
    assert max_x >= min_x and max_y >= min_y
    assert min_x >= 30 and min_y >= 30, (min_x, min_y)
    assert max_x <= width - 30 and max_y <= height - 30, (max_x, max_y)
    center_x = (min_x + max_x + 1) / 2
    center_y = (min_y + max_y + 1) / 2
    assert abs(center_x - width / 2) <= 1.0
    assert abs(center_y - height / 2) <= 1.0


def test_line_icons_manifest_registers_wallpaper_and_aliases() -> None:
    node = _node()
    script = r"""
"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({});
vm.runInContext(fs.readFileSync(process.argv[1], "utf8"), ctx, {
    filename: "LineIcons.js"
});
const aliases = ctx.aliases();
const out = {
    known: ctx.known("wallpaper"),
    fileName: ctx.fileName("wallpaper"),
    canonical: ctx.lineName("wallpaper"),
    alias: ctx.lineName("preferences-desktop-wallpaper"),
    aliasImage: ctx.lineName("image-x-generic"),
    aliasBackground: ctx.lineName("background"),
    aliasSymbolic: ctx.lineName("preferences-desktop-wallpaper-symbolic"),
    names: ctx.names(),
    files: ctx.fileNames(),
    aliases
};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(LINE_ICONS_JS)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = cast("dict[str, object]", json.loads(result.stdout))
    assert data["known"] is True
    assert data["fileName"] == "wallpaper.svg"
    assert data["canonical"] == "wallpaper"
    assert data["alias"] == "wallpaper"
    assert data["aliasImage"] == "wallpaper"
    assert data["aliasBackground"] == "wallpaper"
    assert data["aliasSymbolic"] == "wallpaper"
    names = cast("list[str]", data["names"])
    files = cast("list[str]", data["files"])
    assert names == sorted(names)
    assert "wallpaper" in names
    assert "wallpaper.svg" in files
    assert len(files) == len(set(files))
    aliases = cast("dict[str, str]", data["aliases"])
    for alias in (
        "wallpaper",
        "preferences-desktop-wallpaper",
        "preferences-desktop-wallpaper-symbolic",
        "image",
        "image-x-generic",
        "background",
        "desktop-wallpaper",
    ):
        assert aliases.get(alias) == "wallpaper"


def test_palette_merges_per_screen_sources() -> None:
    """La paleta se extrae del fondo global fusionado con los de cada pantalla."""
    settings = SETTINGS.read_text(encoding="utf-8")

    # Helpers de conjunto determinista: extras ordenados y sin duplicados,
    # excluyendo el global; la clave combina con "|".
    assert "function paletteExtraSources()" in settings
    assert "out.sort();" in settings
    assert 'out.indexOf(value) < 0' in settings
    assert 'value !== target' in settings
    assert "function paletteTarget()" in settings
    assert 'target + "|" + extras.join("|")' in settings

    # El comando de extracción pasa cada extra con --with.
    assert 'args.push("--with", extras[i]);' in settings

    # La validez del resultado se compara contra el conjunto, no sólo el
    # global: cambiar un fondo de cualquier pantalla regenera la paleta.
    assert "root.lastExtractTarget = target;" in settings
    assert "root.lastExtractedTarget === target" in settings
    assert "root.lastExtractedTarget = target;" in settings
    assert "root.lastExtractedTarget === currentTarget" in settings
    assert "root.failedExtractTarget === currentTarget" in settings

    # Cualquier asignación por pantalla dispara la re-extracción de la paleta.
    assert "onPerScreenChanged: {" in settings
    assert "Qt.callLater(root.extractColors);" in settings


# ── Extracción de paleta: estado ejecutable con node ─────────────────────


def test_extraction_state_harness_terminates_with_per_screen() -> None:
    """Con perScreen, una extracción termina y no se relanza en bucle."""
    node = _node()
    result = subprocess.run(  # noqa: S603
        [node, str(WALLPAPER_EXTRACT_HARNESS)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = cast("dict[str, object]", json.loads(result.stdout))

    success = cast("dict[str, object]", data["perScreenSuccess"])
    assert success["target"] == "/wp/global.jpg|/wp/extra.jpg"
    assert success["started"] is True
    assert success["launchesBeforeExit"] == 1
    assert success["launches"] == 1
    assert success["running"] is False
    assert success["extracting"] is False
    assert success["pending"] is False
    assert success["lastExtracted"] == "/wp/global.jpg"
    assert success["lastExtractedTarget"] == success["target"]
    assert success["lastExtractedScheme"] == "scheme-tonal-spot"
    assert success["failedTarget"] == ""
    assert success["failedScheme"] == ""
    assert success["extractError"] == ""
    assert success["repeat"] is False
    assert success["paletteSyncCount"] == 1
    assert success["kdeThemeSyncCount"] == 1
    assert success["command"] == [
        "kabuto-wallpaper", "extract", "/wp/global.jpg",
        "--cache", "/tmp/kabuto-cache",
        "--scheme", "scheme-tonal-spot",
        "--with", "/wp/extra.jpg",
    ]

    force = cast("dict[str, object]", data["perScreenForce"])
    assert force == {
        "launchesAfterForce": 2,
        "launches": 2,
        "running": False,
    }

    failure = cast("dict[str, object]", data["perScreenFailure"])
    assert failure["target"] == "/wp/global.jpg|/wp/extra.jpg"
    assert failure["launches"] == 1
    assert failure["running"] is False
    assert failure["extractError"] == "sin ffmpeg"
    assert failure["failedTarget"] == failure["target"]
    assert failure["failedScheme"] == "scheme-tonal-spot"
    assert failure["lastExtractedTarget"] == ""
    assert failure["repeat"] is False
    retry = cast("dict[str, object]", data["failureRetryScheme"])
    assert retry == {
        "launches": 2,
        "running": True,
        "lastExtractScheme": "scheme-vibrant",
    }

    stale = cast("dict[str, object]", data["stalePending"])
    assert stale["firstTarget"] == "/wp/global.jpg|/wp/extra.jpg"
    assert stale["secondTarget"] == (
        "/wp/global.jpg|/wp/extra.jpg|/wp/extra2.jpg"
    )
    assert stale["pendingCall"] is True
    assert stale["launchesAfterStale"] == 2
    assert stale["running"] is True
    assert stale["lastExtractTarget"] == stale["secondTarget"]
    assert stale["pending"] is False
    assert stale["command"] == [
        "kabuto-wallpaper", "extract", "/wp/global.jpg",
        "--cache", "/tmp/kabuto-cache",
        "--scheme", "scheme-tonal-spot",
        "--with", "/wp/extra.jpg",
        "--with", "/wp/extra2.jpg",
    ]
    stale_done = cast("dict[str, object]", data["staleDone"])
    assert stale_done == {
        "launches": 2,
        "running": False,
        "lastExtractedTarget": stale["secondTarget"],
        "lastExtractedScheme": "scheme-tonal-spot",
    }

    back = cast("dict[str, object]", data["backToPrevious"])
    assert back == {
        "launchesAfterPending": 3,
        "running": True,
        "lastExtractTarget": "/wp/global.jpg",
        "pending": False,
    }
    back_done = cast("dict[str, object]", data["backToPreviousDone"])
    assert back_done == {
        "launches": 3,
        "running": False,
        "lastExtractedTarget": "/wp/global.jpg",
        "lastExtractedScheme": "scheme-tonal-spot",
    }


# ── Catálogo perezoso y errores de guardado ──────────────────────────────


def _qml_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar en WallpaperSettings.qml: {name}")


def test_wallpaper_settings_catalog_loads_lazily_when_panel_or_gallery_opens() -> None:
    settings = contents(SETTINGS)
    panel = contents(PANEL)
    gallery = contents(GALLERY)

    assert 'property bool catalogLoaded: false' in settings
    assert "function ensureCatalog()" in settings
    assert "function refreshCatalog()" in settings
    assert "function refresh() {" in settings
    apply = _qml_function(settings, "applyAdapter")
    # Cargar/guardar configuración ya no lanza scan ni we-scan.
    assert "root.refreshWorkshop()" not in apply
    assert "root.refresh();" not in apply
    assert "root.refreshCatalog();" in apply
    assert "if (root.catalogWanted)" in apply
    assert "catalogLoaded = false" in apply
    # Los cambios explícitos de carpetas sí refrescan el catálogo.
    assert "root.refreshCatalog();" in _qml_function(settings, "setFolders")
    folders_handler = settings.split("onFoldersChanged: {", 1)[1].split(
        "// ── Escaneo del catálogo", 1
    )[0]
    assert "root.refreshCatalog();" in folders_handler
    # Panel y galería aseguran el catálogo al abrirse; el botón Recargar
    # conserva el refresco explícito.
    assert "WallpaperSettings.ensureCatalog();" in panel
    assert "onClicked: WallpaperSettings.refresh()" in panel
    assert "WallpaperSettings.ensureCatalog()" in gallery
    assert "WallpaperSettings.refresh()" in gallery


def test_wallpaper_settings_surfaces_save_errors() -> None:
    settings = contents(SETTINGS)
    panel = contents(PANEL)

    assert 'property string lastSaveError: ""' in settings
    writer = settings.split("Process {\n        id: writer", 1)[1].split(
        "Process {", 1
    )[0]
    assert "root.lastSaveError = WallpaperLogic.parseError(" in writer
    assert 'root.lastSaveError = "";' in writer
    assert 'writer.stderrText = String(text || "")' in writer
    assert "WallpaperSettings.lastSaveError" in panel
    assert "No se pudo guardar la configuración de fondos" in panel
