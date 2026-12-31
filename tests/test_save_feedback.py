"""Guardado fiable y aviso de errores de ThemeStyle/ShellLayout/editor.

La escritura real de style.json/rices.json/display.json pasa por
``kabuto-state``; los writers deben mirar el exitCode y el stderr para que la
UI no confirme «Guardado» antes de que el disco haya contestado.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
THEME_STYLE = ROOT / "theme" / "ThemeStyle.qml"
SHELL_LAYOUT = ROOT / "theme" / "ShellLayout.qml"
EDITOR = ROOT / "modules" / "secondmenu" / "ThemeEditorPanel.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _extract_function(source: str, name: str) -> str:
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
                return source[start:index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def test_theme_style_and_shell_layout_propagate_writer_errors() -> None:
    theme_style = contents(THEME_STYLE)
    shell_layout = contents(SHELL_LAYOUT)

    for token in (
        "property bool lastSaveOk: true",
        "property string lastSaveError: \"\"",
        "property string lastSaveTarget: \"\"",
        "property int saveRevision: 0",
        "property bool lastRicesSaveOk: true",
        "property string lastRicesSaveError: \"\"",
        "property bool lastStyleSaveOk: true",
        "property string lastStyleSaveError: \"\"",
        "readonly property bool ricesSaving:",
        "function reportSaveResult(target, exitCode, detail)",
        "root.reportSaveResult(\"style\", exitCode, detail);",
        "root.reportSaveResult(\"rices\", exitCode, detail);",
        "stderr: StdioCollector",
        "onExited: (exitCode) => {",
    ):
        assert token in theme_style, token

    # El writer de display.json también deja el último resultado real.
    for token in (
        "property bool lastSaveOk: true",
        "property string lastSaveError: \"\"",
        "property int saveRevision: 0",
        "stderr: StdioCollector",
        "root.lastSaveOk = exitCode === 0;",
        "root.lastSaveError = exitCode === 0 ? \"\" : (detail.length > 0",
        "root.saveRevision += 1;",
    ):
        assert token in shell_layout, token


def test_editor_waits_for_confirmed_write_before_saying_guardado() -> None:
    editor = contents(EDITOR)

    assert 'property bool awaitingSave: false' in editor
    assert 'property string pendingSaveSuccess: "Guardado"' in editor
    assert "function saveErrorLabel(detail)" in editor
    assert '"Guardando…"' in editor
    assert '"Error al guardar: " + clean' in editor
    assert "function beginPendingSave(successText)" in editor
    assert "function settleImmediateSave(successText)" in editor
    assert "function handleRicesSaveResult(ok, error)" in editor
    assert "if (ThemeStyle.ricesSaving)" in editor
    assert "function onSaveRevisionChanged()" in editor
    assert "ThemeStyle.lastSaveTarget === \"rices\"" in editor
    assert "ThemeStyle.lastRicesSaveOk" in editor
    assert "ThemeStyle.lastRicesSaveError" in editor
    assert "ThemeStyle.ricesSaving" in editor

    persist_body = editor[
        editor.index("function persistDraft()"):editor.index("function previewField(")
    ]
    assert 'themeEditorPanel.saveState = "Guardado"' not in persist_body
    assert 'themeEditorPanel.beginPendingSave("Guardado")' in persist_body
    assert 'themeEditorPanel.settleImmediateSave("Guardado")' in persist_body
    assert "themeEditorPanel.saveErrorLabel(" in persist_body


def test_save_result_state_machine_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    theme_style = contents(THEME_STYLE)
    editor = contents(EDITOR)
    theme_report = _extract_function(theme_style, "reportSaveResult")
    editor_functions = "\n".join(
        _extract_function(editor, name)
        for name in (
            "saveErrorLabel",
            "beginPendingSave",
            "settleImmediateSave",
            "handleRicesSaveResult",
            "persistDraft",
        )
    )
    script = r"""
"use strict";
const themeStyleReport = (function () {
__THEME_REPORT__
return reportSaveResult;
})();
const root = {
    loaded: true, ricesLoaded: true,
    lastSaveOk: true, lastSaveError: "", lastSaveTarget: "",
    saveRevision: 0,
    lastRicesSaveOk: true, lastRicesSaveError: "",
    lastStyleSaveOk: true, lastStyleSaveError: "",
};
const report = (target, code, detail) => themeStyleReport.call(root, target, code, detail);
report("style", 0, "");
const styleOk = {
    ok: root.lastSaveOk, error: root.lastSaveError,
    target: root.lastSaveTarget, revision: root.saveRevision
};
report("style", 2, "  permission denied\n");
const styleFail = {
    ok: root.lastSaveOk, error: root.lastSaveError,
    target: root.lastSaveTarget, revision: root.saveRevision
};
report("rices", 1, "");
const ricesFallback = {
    ok: root.lastSaveOk, error: root.lastSaveError,
    target: root.lastSaveTarget, okField: root.lastRicesSaveOk
};

const editor = {
    draft: { id: "kabuto" },
    draftRevision: 0,
    applyingOwnSave: false,
    ignoreOwnRevision: false,
    loadedProfile: "kabuto",
    notice: "",
    saveState: "",
    awaitingSave: false,
    pendingSaveSuccess: "Guardado",
    beginOwnChange() { this.applyingOwnSave = true; return 0; },
    finishOwnChange() { this.applyingOwnSave = false; },
};
const themeEditorPanel = editor;
const ThemeStyle = {
    profile: "kabuto",
    ricesSaving: true,
    isCustomProfile() { return false; },
    saveProfileOverride() {
        ThemeStyle.ricesSaving = ThemeStyle.nextSaving;
        return ThemeStyle.nextOk;
    },
    saveRice() { return false; },
    nextSaving: true,
    nextOk: true,
};
__EDITOR_FUNCTIONS__
for (const name of ["saveErrorLabel", "beginPendingSave", "settleImmediateSave",
                    "handleRicesSaveResult", "persistDraft"]) {
    editor[name] = eval(name);
}
// 1) Guardado en cola: persiste optimista pero muestra Guardando….
ThemeStyle.nextSaving = true;
ThemeStyle.ricesSaving = true;
const queued = editor.persistDraft();
const afterQueue = {
    queued, state: editor.saveState, awaiting: editor.awaitingSave,
    pending: editor.pendingSaveSuccess
};
// Un éxito con otra escritura aún en cola no confirma todavía.
editor.handleRicesSaveResult(true, "");
const stillQueued = { state: editor.saveState, awaiting: editor.awaitingSave };
// Al vaciarse la cola y confirmar kabuto-state, sí aparece Guardado.
ThemeStyle.ricesSaving = false;
editor.handleRicesSaveResult(true, "");
const confirmed = { state: editor.saveState, awaiting: editor.awaitingSave };
// 2) Error de disco con detalle; el reintento posterior lo limpia.
ThemeStyle.nextSaving = true;
ThemeStyle.ricesSaving = true;
editor.persistDraft();
ThemeStyle.ricesSaving = true;
editor.handleRicesSaveResult(false, "disk full");
const failed = { state: editor.saveState, awaiting: editor.awaitingSave };
ThemeStyle.ricesSaving = false;
editor.handleRicesSaveResult(true, "");
const recovered = { state: editor.saveState, awaiting: editor.awaitingSave };
// 3) Sin escritura pendiente (mismo contenido), Guardado inmediato.
ThemeStyle.nextSaving = false;
ThemeStyle.ricesSaving = false;
const immediate = editor.persistDraft();
const immediateState = { result: immediate, state: editor.saveState,
                          awaiting: editor.awaitingSave };
// 4) saveRice/saveProfileOverride falso no confunde con Guardado.
ThemeStyle.nextOk = false;
const invalid = editor.persistDraft();
const invalidState = { result: invalid, state: editor.saveState };
process.stdout.write(JSON.stringify({
    themeReportIsFn: typeof themeStyleReport === "function",
    styleOk, styleFail, ricesFallback,
    afterQueue, stillQueued, confirmed, failed, recovered,
    immediateState, invalidState
}));
""".replace("__THEME_REPORT__", theme_report) \
   .replace("__EDITOR_FUNCTIONS__", editor_functions)
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["styleOk"] == {
        "ok": True, "error": "", "target": "style", "revision": 1,
    }
    assert data["styleFail"] == {
        "ok": False, "error": "permission denied", "target": "style",
        "revision": 2,
    }
    assert data["ricesFallback"] == {
        "ok": False, "error": "kabuto-state terminó con código 1",
        "target": "rices", "okField": False,
    }
    assert data["afterQueue"] == {
        "queued": True, "state": "Guardando…", "awaiting": True,
        "pending": "Guardado",
    }
    assert data["stillQueued"] == {
        "state": "Guardando…", "awaiting": True,
    }
    assert data["confirmed"] == {
        "state": "Guardado", "awaiting": False,
    }
    assert data["failed"] == {
        "state": "Error al guardar: disk full", "awaiting": True,
    }
    assert data["recovered"] == {
        "state": "Guardado", "awaiting": False,
    }
    assert data["immediateState"] == {
        "result": True, "state": "Guardado", "awaiting": False,
    }
    assert data["invalidState"] == {
        "result": False, "state": "Error al guardar: el perfil no es válido",
    }
