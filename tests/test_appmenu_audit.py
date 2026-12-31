"""Regresiones de auditoría del lanzador: búsquedas, vacíos y cierres."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"


def _source() -> str:
    return APP_MENU.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _function(contents: str, name: str) -> str:
    marker = f"function {name}("
    start = contents.index(marker)
    open_brace = contents.index("{", start)
    depth = 0
    index = open_brace
    while index < len(contents):
        char = contents[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return contents[start : index + 1]
        index += 1
    raise AssertionError(f"función sin cerrar: {name}")


def _block(contents: str, marker: str, end_marker: str) -> str:
    start = contents.index(marker)
    end = contents.index(end_marker, start)
    return contents[start:end]


def test_file_search_generation_discards_stale_stdout_and_waits_for_exit() -> None:
    menu = _source()

    assert "property int fileSearchGeneration: 0" in menu
    assert "property int fileSearchRunningGeneration: 0" in menu
    assert 'property string fileSearchRunningQuery: ""' in menu
    assert "property bool fileSearchBusy: false" in menu
    assert "property var fileSearchPending: null" in menu

    run = _function(menu, "runFileSearch")
    assert "root.fileSearchGeneration += 1;" in run
    assert "const generation = root.fileSearchGeneration;" in run
    assert "root.fileSearchPending = { info: info, generation: generation };" in run
    assert "if (root.fileSearchBusy)" in run
    # No reinicia el comando en el mismo tick: sólo arranca si no hay búsqueda.
    assert "fileSearchProcess.command" not in run
    assert "fileSearchProcess.running = true" not in run
    assert "if (fileSearchProcess.running)\n                fileSearchProcess.running = false;" in run
    assert "root.fileSearchPending = info.query;" not in menu

    start = _function(menu, "startFileSearch")
    assert "root.fileSearchRunningQuery = info.query;" in start
    assert "root.fileSearchRunningGeneration = generation;" in start
    assert 'fileSearchProcess.command = [\n            "bash", "-c", root.fileSearchScript, "bash", info.query\n        ];' in start

    resume = _function(menu, "resumeFileSearch")
    assert "pending.generation === root.fileSearchGeneration" in resume
    assert "root.startFileSearch(pending.info, pending.generation);" in resume
    assert "root.fileSearchBusy = false;" in resume

    process = _block(menu, "id: fileSearchProcess", "id: locationProcess")
    assert "if (generation !== root.fileSearchGeneration)" in process
    assert "const q = root.fileSearchRunningQuery;" in process
    assert "onExited: Qt.callLater(root.resumeFileSearch)" in process


def test_location_open_serializes_instead_of_restarting_same_tick() -> None:
    menu = _source()
    open_location = _function(menu, "openEntryLocation")

    assert "const command = [\"bash\", \"-c\", script, \"bash\", id];" in open_location
    assert "if (root.locationBusy)" in open_location
    busy = open_location.split("if (root.locationBusy) {", 1)[1].split(
        "}", 1
    )[0]
    assert "root.locationPending = command;" in busy
    assert "return;" in busy
    assert "locationProcess.command = command;" not in busy
    assert "locationProcess.running = true;" not in busy

    process = menu.split("id: locationProcess", 1)[1].split("component ", 1)[0]
    assert "root.locationPending" in process
    assert "locationProcess.command = pending;" in process
    assert "locationProcess.running = true;" in process


def test_spotlight_empty_text_uses_effective_scope_and_prefixless_query() -> None:
    menu = _source()
    function_source = _function(menu, "spotlightEmptyText")
    assert "const scope = root.effectiveScope;" in function_source
    assert 'const query = String(info.query || "").trim();' in function_source
    assert "info.scope" not in function_source
    assert "info.text" not in function_source

    script = f"""
const fs = require("node:fs");
const vm = require("node:vm");
const ctx = {{
  root: {{
    queryInfo: {{ scope: "files", query: "", text: "/" }},
    effectiveScope: "files",
    clipboardItems: [],
    windows: [],
    fileSearchPending: null,
    fileSearchBusy: false
  }},
  fileSearchDebounce: {{ running: false }},
  fileSearchProcess: {{ running: false }}
}};
vm.runInNewContext({json.dumps(function_source)}, ctx);
function result(queryInfo, effectiveScope, extra) {{
  ctx.root.queryInfo = queryInfo;
  ctx.root.effectiveScope = effectiveScope;
  ctx.root.clipboardItems = (extra && extra.clipboardItems) || [];
  ctx.root.windows = (extra && extra.windows) || [];
  ctx.root.fileSearchPending = extra && extra.fileSearchPending !== undefined
    ? extra.fileSearchPending : null;
  ctx.root.fileSearchBusy = !!(extra && extra.fileSearchBusy);
  ctx.fileSearchDebounce.running = !!(extra && extra.fileSearchDebounce);
  ctx.fileSearchProcess.running = !!(extra && extra.fileSearchProcess);
  return ctx.spotlightEmptyText();
}}
process.stdout.write(JSON.stringify({{
  filesPrefixOnly: result({{ scope: "files", query: "", text: "/" }}, "files"),
  filesChip: result({{ scope: "", query: "alpha", text: "alpha" }}, "files"),
  filesSearching: result({{ scope: "", query: "alpha", text: "alpha" }}, "files", {{ fileSearchDebounce: true }}),
  filesQueued: result({{ scope: "", query: "alpha", text: "alpha" }}, "files", {{ fileSearchPending: {{ query: "alpha", generation: 1 }} }}),
  emojiChipEmpty: result({{ scope: "", query: "", text: "" }}, "emoji"),
  emojiChipQuery: result({{ scope: "", query: "gato", text: "gato" }}, "emoji"),
  clipboardEmpty: result({{ scope: "clipboard", query: "", text: ">" }}, "clipboard"),
  clipboardNoQuery: result({{ scope: "clipboard", query: "", text: ">" }}, "clipboard", {{ clipboardItems: [{{ text: "x" }}] }}),
  clipboardQuery: result({{ scope: "", query: "x", text: "x" }}, "clipboard", {{ clipboardItems: [{{ text: "x" }}] }}),
  windowsEmpty: result({{ scope: "windows", query: "", text: "@" }}, "windows"),
  windowsNoMatch: result({{ scope: "", query: "x", text: "x" }}, "windows", {{ windows: [{{ uuid: "a" }}] }}),
  actions: result({{ scope: "actions", query: "x", text: ":x" }}, "actions"),
  calculatorChip: result({{ scope: "", query: "", text: "" }}, "calculator"),
  all: result({{ scope: "", query: "zzz", text: "zzz" }}, "all")
}}));
"""
    run = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert run.returncode == 0, run.stderr
    data = json.loads(run.stdout)

    assert data["filesPrefixOnly"] == "Escribe un nombre de archivo para buscar…"
    assert data["filesChip"] == "No hay archivos que coincidan"
    assert data["filesSearching"] == "Buscando archivos…"
    assert data["filesQueued"] == "Buscando archivos…"
    assert data["emojiChipEmpty"] == "Escribe para buscar emojis…"
    assert data["emojiChipQuery"] == "Ningún emoji coincide con la búsqueda"
    assert data["clipboardEmpty"] == "El historial está vacío"
    assert data["clipboardNoQuery"] == "Escribe para buscar en el portapapeles…"
    assert data["clipboardQuery"] == "No hay coincidencias en el portapapeles"
    assert data["windowsEmpty"] == "No hay ventanas abiertas"
    assert data["windowsNoMatch"] == "No hay ventanas que coincidan"
    assert data["actions"] == "No hay acciones que coincidan"
    assert data["calculatorChip"] == "Escribe una operación para calcularla"
    assert data["all"] == "Sin resultados"


def test_clipboard_clear_confirmation_resets_when_context_closes_or_changes() -> None:
    menu = _source()

    mode = _block(menu, "onModeChanged:", "onCategoryChanged:")
    active = _block(menu, "onActiveChanged:", "readonly property var queryInfo")
    close = _function(menu, "close")
    opened = _block(menu, "onOpenedChanged:", "Component.onCompleted:")

    for name, block in (
        ("onModeChanged", mode),
        ("onActiveChanged", active),
        ("close()", close),
        ("onOpenedChanged", opened),
    ):
        assert "root.clipboardConfirmClear = false;" in block, name


def test_app_menu_handles_being_mounted_while_menu_state_is_closing() -> None:
    menu = _source()
    completed = _block(
        menu,
        "Component.onCompleted: {\n        // El Loader monta la ventana al abrir",
        "Timer {\n        id: closeTimer",
    )

    assert "root.menuState && root.menuState.closing" in completed
    closing_branch = completed.split(
        "} else if (root.menuState && root.menuState.closing) {", 1
    )[1]
    assert "root.closing = true;" in closing_branch
    assert "closeTimer.restart();" in closing_branch

    opened = _block(menu, "onOpenedChanged:", "Component.onCompleted:")
    assert "root.closing = true;" in opened
    assert "closeTimer.restart();" in opened
    close_timer = menu.split("id: closeTimer", 1)[1].split(
        "id: tileMenuHideTimer", 1
    )[0]
    assert "root.menuState.finishClose();" in close_timer
