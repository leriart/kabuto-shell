"""Búsqueda de ventanas abiertas en el spotlight del lanzador (@)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SEARCH_JS = REPOSITORY_ROOT / "modules" / "appmenu" / "WindowSearch.js"
LOGIC_JS = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenuLogic.js"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _run_js(script: str) -> dict:
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_window_search_scores_titles_apps_and_prioritizes_active() -> None:
    script = f"""
const W = require({json.dumps(str(SEARCH_JS))});
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext(fs.readFileSync({json.dumps(str(LOGIC_JS))}, "utf8"), ctx);
const windows = [
  {{ uuid: "u1", appId: "org.kde.dolphin", title: "Descargas", output: "DP-1", minimized: true }},
  {{ uuid: "u2", appId: "kitty", title: "Terminal — npm test", output: "DP-2", minimized: false }},
  {{ uuid: "u3", appId: "firefox.desktop", title: "Documentación de Firefox", output: "DP-1", active: true, minimized: false }},
  {{ uuid: "", appId: "sin-uuid", title: "No enfocable" }},
  {{ appId: "legacy", title: "Sin uuid tampoco" }}
];
const results = W.search(windows, "firefox", 10);
process.stdout.write(JSON.stringify({{
  results,
  accent: W.search([{{ uuid: "a", appId: "x", title: "Canción de árbol" }}], "cancion arbol"),
  all: W.search(windows, "", 10),
  empty: W.search([], "x"),
  missingUuid: W.search(windows, "enfocable", 10),
  subtitle: W.windowSubtitle(windows[0]),
  titleFallback: W.windowTitle({{ appId: "org.kde.konsole" }}),
  prefix: ctx.parseQuery("@terminal").scope,
  prefixEmpty: ctx.parseQuery("@").query,
  noPrefix: ctx.parseQuery("terminal").scope
}}));
"""
    data = _run_js(script)

    results = data["results"]
    assert [row["uuid"] for row in results] == ["u3"]
    assert results[0]["title"] == "Documentación de Firefox"
    assert results[0]["subtitle"].startswith("Ventana activa")
    assert results[0]["active"] is True

    assert len(data["accent"]) == 1
    assert data["accent"][0]["uuid"] == "a"

    # @ sin texto lista todas las ventanas enfocables, activas primero.
    all_uuids = [row["uuid"] for row in data["all"]]
    assert all_uuids == ["u3", "u2", "u1"]
    assert data["empty"] == []
    # Una ventana sin uuid no se puede enfocar con kabuto-wm window-focus.
    assert data["missingUuid"] == []
    assert "Minimizada" in data["subtitle"] and "DP-1" in data["subtitle"]
    assert data["titleFallback"] == "Konsole"
    assert data["prefix"] == "windows"
    assert data["prefixEmpty"] == ""
    assert data["noPrefix"] == ""


def test_app_menu_wires_window_search_and_focus() -> None:
    menu = APP_MENU.read_text(encoding="utf-8")
    bar = BAR.read_text(encoding="utf-8")

    assert 'import "WindowSearch.js" as WindowSearch' in menu
    assert "property var windows: []" in menu
    assert '{ key: "windows",   label: "Ventanas" }' in menu
    assert '{ key: "@", label: "ventanas" }' in menu
    assert "WindowSearch.search(root.windows || [], q," in menu
    assert 'kind: "window"' in menu
    assert 'section: "VENTANAS"' in menu
    assert "function focusWindow(item)" in menu
    assert 'Quickshell.execDetached(["kabuto-wm", "window-focus", String(item.uuid)])' in menu
    assert 'if (item.kind === "window")' in menu
    assert "root.focusWindow(item);" in menu
    assert 'if (item.kind === "window")\n            return "Enfocar";' in menu
    assert "function windowIconSource(appId)" in menu
    assert "IconResolver.appIcon(raw)" in menu
    # El icono de la app en una ventana no se tiñe como los pictogramas
    # lineales cuando el resultado es el mejor.
    assert '&& modelData.kind !== "window"' in menu
    assert 'text: "Faltan ventanas"' not in menu
    assert '"No hay ventanas abiertas"' in menu
    assert "windows: bar.windows" in bar
    assert "QtQuick.Controls" not in menu
