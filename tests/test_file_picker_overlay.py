"""Los selectores nativos (textura y carpeta) cierran antes los overlays.

La barra/dock/notch viven en superficies layer-shell Overlay y los menús en
Top: si kdialog/zenity se abre mientras Configs o el lanzador siguen mapeados,
el diálogo nativo queda detrás o pierde el foco. Ambos selectores invocan
``kabuto-shell-ipc overlays close`` de forma secuencial y best-effort dentro
del mismo comando bash, esperan a que KWin desmapee y sólo entonces lanzan el
diálogo.
"""

from __future__ import annotations

import ast
import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
WALLPAPER_SETTINGS = REPOSITORY_ROOT / "theme" / "WallpaperSettings.qml"

PICKERS = (
    (THEME_STYLE, "chooseTextureFile", "texturePicker", "Elegir textura"),
    (
        WALLPAPER_SETTINGS,
        "chooseFolder",
        "folderPicker",
        "Elegir carpeta de fondos",
    ),
)

OVERLAY_CLOSE = "kabuto-shell-ipc overlays close"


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


def _strip_js_comments(text: str) -> str:
    out: list[str] = []
    quote: str | None = None
    escaped = False
    index = 0
    while index < len(text):
        char = text[index]
        if quote is not None:
            out.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            index += 1
            continue
        if char in {'"', "'", "`"}:
            quote = char
            out.append(char)
            index += 1
            continue
        if text.startswith("//", index):
            newline = text.find("\n", index)
            index = len(text) if newline < 0 else newline
            continue
        if text.startswith("/*", index):
            end = text.find("*/", index + 2)
            index = len(text) if end < 0 else end + 2
            continue
        out.append(char)
        index += 1
    return "".join(out)


def _split_array_elements(array: str) -> list[str]:
    elements: list[str] = []
    buffer: list[str] = []
    quote: str | None = None
    escaped = False
    depth = 0
    for char in array:
        if quote is not None:
            buffer.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'", "`"}:
            quote = char
            buffer.append(char)
        elif char in "([{":
            depth += 1
            buffer.append(char)
        elif char in ")]}":
            depth -= 1
            buffer.append(char)
        elif char == "," and depth == 0:
            elements.append("".join(buffer).strip())
            buffer = []
        else:
            buffer.append(char)
    tail = "".join(buffer).strip()
    if tail:
        elements.append(tail)
    return elements


def _picker_script(source: str, name: str) -> str:
    body = _extract_function(source, name)
    match = re.search(r"command\s*=\s*\[", body)
    assert match is not None, name
    start = match.end()
    quote: str | None = None
    escaped = False
    depth = 1
    index = start
    while index < len(body):
        char = body[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
        elif char in {'"', "'", "`"}:
            quote = char
        elif char == "[":
            depth += 1
        elif char == "]":
            depth -= 1
            if depth == 0:
                break
        index += 1
    assert depth == 0, name
    elements = _split_array_elements(_strip_js_comments(body[start:index]))
    assert elements[:2] == ['"bash"', '"-c"'], elements
    assert len(elements) >= 3
    parts: list[str] = []
    for token in re.findall(
        r"'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\"|.", elements[2], re.S
    ):
        if token[:1] in {'"', "'"}:
            parts.append(ast.literal_eval(token))
        else:
            assert token.strip() in {"", "+"}, token
    script = "".join(parts)
    assert "kdialog" in script and "zenity" in script
    return script


@pytest.mark.parametrize(
    "path,name,process_id,title", PICKERS, ids=("texture", "folder")
)
def test_picker_source_closes_overlays_before_native_dialog(
    path: Path, name: str, process_id: str, title: str
) -> None:
    source = path.read_text(encoding="utf-8")
    function = _extract_function(source, name)
    script = _picker_script(source, name)

    assert OVERLAY_CLOSE in function
    assert script.index(OVERLAY_CLOSE) < script.index(
        f'exec kdialog --title "{title}"'
    )
    assert script.index(OVERLAY_CLOSE) < script.index("exec zenity --file-selection")
    wait = re.search(r"overlays close.*?\bsleep\s+([0-9.]+)", script, re.S)
    assert wait is not None
    assert 0.1 <= float(wait.group(1)) <= 0.3
    # Best-effort: el selector sigue disponible si falla o falta el IPC.
    assert f"if command -v kabuto-shell-ipc" in script
    assert "|| true" in script

    assert f"if ({process_id}.running)" in function
    assert f"{process_id}.command = [" in function
    assert f"{process_id}.running = true;" in function
    assert f"id: {process_id}" in source
    assert "stdout: StdioCollector {" in source
    handler = (
        "root.handleTexturePicked(exitCode, texturePicker.output);"
        if process_id == "texturePicker"
        else "root.handleFolderPicked(exitCode, folderPicker.output);"
    )
    assert handler in source


def _make_fake_bin(
    tmp_path: Path,
    *,
    include_kdialog: bool = True,
    include_ipc: bool = True,
    ipc_exit: int = 0,
) -> tuple[Path, Path]:
    fakebin = tmp_path / "bin"
    fakebin.mkdir()
    log = tmp_path / "picker.log"
    scripts = {
        "kabuto-shell-ipc": (
            "#!/bin/bash\n"
            'printf "ipc:%s\\n" "$*" >> "$KABUTO_PICKER_LOG"\n'
            f"exit {ipc_exit}\n"
        ),
        "kdialog": (
            "#!/bin/bash\n"
            'printf "kdialog:%s\\n" "$*" >> "$KABUTO_PICKER_LOG"\n'
            'printf "/tmp/elegida\\n"\n'
            "exit 0\n"
        ),
        "zenity": (
            "#!/bin/bash\n"
            'printf "zenity:%s\\n" "$*" >> "$KABUTO_PICKER_LOG"\n'
            'printf "/tmp/elegida\\n"\n'
            "exit 0\n"
        ),
        "sleep": (
            "#!/bin/bash\n"
            'printf "sleep:%s\\n" "$*" >> "$KABUTO_PICKER_LOG"\n'
            "exit 0\n"
        ),
    }
    if not include_kdialog:
        scripts.pop("kdialog")
    if not include_ipc:
        scripts.pop("kabuto-shell-ipc")
    for name, content in scripts.items():
        target = fakebin / name
        target.write_text(content, encoding="utf-8")
        target.chmod(0o755)
    return fakebin, log


def _run_picker_script(
    tmp_path: Path,
    script: str,
    *,
    include_kdialog: bool = True,
    include_ipc: bool = True,
    ipc_exit: int = 0,
) -> tuple[subprocess.CompletedProcess[str], list[str]]:
    fakebin, log = _make_fake_bin(
        tmp_path,
        include_kdialog=include_kdialog,
        include_ipc=include_ipc,
        ipc_exit=ipc_exit,
    )
    bash = shutil.which("bash")
    assert bash is not None
    env = {
        "PATH": str(fakebin),
        "HOME": str(tmp_path),
        "KABUTO_PICKER_LOG": str(log),
    }
    result = subprocess.run(  # noqa: S603
        [bash, "-c", script, "bash", "/home/deck"],
        capture_output=True,
        text=True,
        timeout=10,
        env=env,
        check=False,
    )
    lines = log.read_text(encoding="utf-8").splitlines() if log.exists() else []
    return result, lines


@pytest.mark.parametrize(
    "path,name,process_id,title", PICKERS, ids=("texture", "folder")
)
def test_picker_command_orders_overlay_close_before_dialog(
    tmp_path: Path, path: Path, name: str, process_id: str, title: str
) -> None:
    script = _picker_script(path.read_text(encoding="utf-8"), name)
    result, lines = _run_picker_script(tmp_path, script)

    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "/tmp/elegida"
    assert len(lines) == 3, lines
    assert lines[0] == f"ipc:overlays close"
    assert lines[1].startswith("sleep:")
    assert 0.1 <= float(lines[1].split(":", 1)[1]) <= 0.3
    assert lines[2].startswith("kdialog:")
    assert title in lines[2]
    assert OVERLAY_CLOSE not in result.stderr


@pytest.mark.parametrize(
    "path,name,process_id,title", PICKERS, ids=("texture", "folder")
)
def test_picker_falls_back_to_zenity_after_closing_overlays(
    tmp_path: Path, path: Path, name: str, process_id: str, title: str
) -> None:
    script = _picker_script(path.read_text(encoding="utf-8"), name)
    result, lines = _run_picker_script(
        tmp_path, script, include_kdialog=False, include_ipc=False
    )

    # Sin kabuto-shell-ipc ni kdialog el selector sigue funcionando.
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "/tmp/elegida"
    assert len(lines) == 1, lines
    assert lines[0].startswith("zenity:")
    assert title in lines[0]


@pytest.mark.parametrize(
    "path,name,process_id,title", PICKERS, ids=("texture", "folder")
)
def test_picker_survives_a_failing_overlay_ipc(
    tmp_path: Path, path: Path, name: str, process_id: str, title: str
) -> None:
    script = _picker_script(path.read_text(encoding="utf-8"), name)
    result, lines = _run_picker_script(tmp_path, script, ipc_exit=1)

    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "/tmp/elegida"
    assert [line.split(":", 1)[0] for line in lines] == [
        "ipc",
        "sleep",
        "kdialog",
    ]
    assert lines[0] == "ipc:overlays close"
    assert title in lines[2]
