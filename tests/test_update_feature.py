"""Contrato y comportamiento del actualizador de la shell."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CHECK_SCRIPT = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-update-check.sh"
UPDATE_SCRIPT = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-update.sh"
QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
UPDATE_STATUS = REPOSITORY_ROOT / "theme" / "UpdateStatus.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
CHIP = REPOSITORY_ROOT / "modules" / "bar" / "UpdateChip.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "ShellConfigPanel.qml"
INSTALLER = REPOSITORY_ROOT / "install.sh"

GIT_ENV = os.environ | {
    "GIT_AUTHOR_NAME": "prueba",
    "GIT_AUTHOR_EMAIL": "prueba@example.com",
    "GIT_COMMITTER_NAME": "prueba",
    "GIT_COMMITTER_EMAIL": "prueba@example.com",
}


def run_git(cwd: Path, *args: str) -> None:
    subprocess.run(
        ["git", *args],
        cwd=cwd,
        check=True,
        capture_output=True,
        env=GIT_ENV,
    )


def build_clone(tmp_path: Path) -> tuple[Path, Path]:
    origin = tmp_path / "origin.git"
    subprocess.run(
        ["git", "init", "--bare", "--initial-branch=main", str(origin)],
        check=True,
        capture_output=True,
        env=GIT_ENV,
    )
    seed = tmp_path / "seed"
    run_git(tmp_path, "clone", str(origin), str(seed))
    (seed / "dato.txt").write_text("uno\n", encoding="utf-8")
    run_git(seed, "add", "dato.txt")
    run_git(seed, "commit", "-m", "inicial")
    run_git(seed, "push", "-u", "origin", "main")
    work = tmp_path / "work"
    run_git(tmp_path, "clone", str(origin), str(work))
    return seed, work


def push_new_commit(seed: Path) -> None:
    (seed / "dato.txt").write_text("dos\n", encoding="utf-8")
    run_git(seed, "commit", "-am", "segundo")
    run_git(seed, "push", "origin", "main")


def check(work: Path) -> str:
    result = subprocess.run(
        ["bash", str(CHECK_SCRIPT), str(work), "main"],
        capture_output=True,
        text=True,
        check=True,
    )
    return result.stdout.strip()


def test_check_reports_uptodate(tmp_path: Path) -> None:
    _, work = build_clone(tmp_path)

    assert check(work) == "uptodate"


def test_check_reports_available_clean(tmp_path: Path) -> None:
    seed, work = build_clone(tmp_path)
    push_new_commit(seed)

    assert check(work) == "available 1 clean"


def test_check_reports_available_dirty(tmp_path: Path) -> None:
    seed, work = build_clone(tmp_path)
    push_new_commit(seed)
    (work / "dato.txt").write_text("local\n", encoding="utf-8")

    # Primera línea: el estado; después, los archivos que bloquean.
    assert check(work) == "available 1 dirty\ndato.txt"


def test_check_ignores_untracked_files(tmp_path: Path) -> None:
    _, work = build_clone(tmp_path)
    (work / "basura.log").write_text("x\n", encoding="utf-8")

    assert check(work) == "uptodate"


def test_check_reports_norepo(tmp_path: Path) -> None:
    plain = tmp_path / "sincopia"
    plain.mkdir()

    assert check(plain) == "norepo"


def test_check_reports_offline(tmp_path: Path) -> None:
    _, work = build_clone(tmp_path)
    run_git(work, "remote", "set-url", "origin", str(tmp_path / "no-existe"))

    assert check(work) == "offline"


def test_update_refuses_dirty_repo(tmp_path: Path) -> None:
    seed, work = build_clone(tmp_path)
    push_new_commit(seed)
    (work / "dato.txt").write_text("local\n", encoding="utf-8")
    cache = tmp_path / "cache"
    env = os.environ | {"XDG_CACHE_HOME": str(cache)}

    result = subprocess.run(
        ["bash", str(UPDATE_SCRIPT), str(work), str(work), "main"],
        capture_output=True,
        text=True,
        env=env,
    )

    assert result.returncode == 2
    assert (work / "dato.txt").read_text(encoding="utf-8") == "local\n"
    log = (cache / "kabuto" / "update.log").read_text(encoding="utf-8")
    assert "cambios locales" in log


def test_update_status_keeps_the_dirty_files() -> None:
    """Los archivos que bloquean llegan a la shell para nombrarlos."""
    contents = UPDATE_STATUS.read_text(encoding="utf-8")

    assert "property var dirtyFiles" in contents
    assert "root.dirtyFiles = files" in contents
    # Un estado sin cambios locales los limpia (nada obsoleto que mostrar).
    assert contents.count("root.dirtyFiles = []") >= 4
    # El parseo usa la primera línea, no la última.
    assert "const parts = (lines[0] || \"\").trim().split(/\\s+/)" in contents


def test_panel_suggests_rewriting_the_local_changes() -> None:
    """El veto ya no es un callejón sin salida: la tarjeta explica qué
    archivos están, qué hacer (reescribirlos) y por qué (puede romper la
    shell). El botón sigue en pausa hasta resolverlos."""
    contents = PANEL.read_text(encoding="utf-8")

    assert "Reescríbelos antes de actualizar" in contents
    assert "puede romper la shell" in contents
    assert "actualiza a mano" not in contents
    assert "UpdateStatus.dirtyFiles" in contents
    assert "textFormat: Text.PlainText" in contents
    # El veto se mantiene: el actualizador no toca un repo dirty.
    assert "root.state !== \"available\" || root.dirty" in UPDATE_STATUS.read_text(
        encoding="utf-8"
    )


def test_the_updater_restarts_the_current_service() -> None:
    """El actualizador reinicia la unidad kabuto-shell.service actual."""
    contents = UPDATE_SCRIPT.read_text(encoding="utf-8")

    assert "systemctl --user restart kabuto-shell.service" in contents
    assert "app-caparazon@autostart.service" not in contents
    assert "app-kabuto@autostart.service" not in contents


def test_theme_registers_update_status() -> None:
    assert "singleton UpdateStatus 1.0 UpdateStatus.qml" in QMLDIR.read_text(
        encoding="utf-8"
    )


def test_update_status_checks_periodically_and_restarts_out_of_band() -> None:
    contents = UPDATE_STATUS.read_text(encoding="utf-8")

    assert "kabuto-update-check.sh" in contents
    assert "kabuto-update.sh" in contents
    assert "systemd-run" in contents
    assert "interval: 3600000" in contents


def test_update_status_check_watchdog_resets_a_hung_check() -> None:
    """Si el chequeo se cuelga en «checking», el watchdog lo resetea.

    Análogo al timeout de actualización: a los 120 s para el proceso y
    limpia behind/dirty/dirtyFiles para no quedar bloqueado en «buscando».
    """
    contents = UPDATE_STATUS.read_text(encoding="utf-8")

    assert "id: checkingTimeout" in contents
    assert "interval: 120000" in contents
    assert 'running: root.state === "checking"' in contents
    watchdog = contents.split("id: checkingTimeout", 1)[1].split("Process {", 1)[0]
    assert "checkProcess.running = false;" in watchdog
    assert 'root.state = "error";' in watchdog
    assert "root.behind = 0;" in watchdog
    assert "root.dirtyFiles = [];" in watchdog


def test_pending_text_uses_the_singular_for_one_commit() -> None:
    contents = UPDATE_STATUS.read_text(encoding="utf-8")

    assert "pendingText" in contents
    assert '"1 commit nuevo en "' in contents


def test_bar_shows_the_chip_and_opens_configs() -> None:
    bar = BAR.read_text(encoding="utf-8")
    chip = CHIP.read_text(encoding="utf-8")

    assert "UpdateChip" in bar
    assert 'openSecondMenu("configs")' in bar
    assert "UpdateStatus.pending" in chip


def test_chip_sits_left_of_the_clock() -> None:
    contents = BAR.read_text(encoding="utf-8")
    center = contents.index("id: centerCluster")
    chip = contents.index("UpdateChip {", center)
    clock = contents.index("Clock {", center)

    assert center < chip < clock


def test_chip_animates_in_like_the_notification() -> None:
    chip = CHIP.read_text(encoding="utf-8")

    assert "width: shown ? (root.vertical ? Theme.barHeight : 26) : 0" in chip
    assert "visible: root.wantsVisible" in chip
    assert "Behavior on width" in chip


def test_panel_offers_the_update_action() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert "UpdateStatus.pending" in contents
    assert "UpdateStatus.startUpdate()" in contents


def test_panel_offers_a_manual_check() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    # El botón es contextual: buscar, buscando, actualizando o aplicar.
    assert ': "Buscar"' in contents
    assert '"Actualizando…"' in contents
    assert '"Buscando…"' in contents
    assert '"Actualizar ahora"' in contents
    assert "UpdateStatus.refresh()" in contents
    assert "UpdateStatus.loaded" in contents


def test_update_status_reads_the_config_from_xdg_config_home() -> None:
    """install.sh escribe update.conf en XDG_CONFIG_HOME; el chip debe leerlo ahí."""
    contents = UPDATE_STATUS.read_text(encoding="utf-8")

    assert 'Quickshell.env("XDG_CONFIG_HOME")' in contents
    assert 'root.configHome + "/kabuto/update.conf"' in contents
    assert '"/.config/kabuto/update.conf"' not in contents


def test_installer_registers_the_updater() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "kabuto-update-check.sh" in contents
    assert "kabuto-update.sh" in contents
    assert "update.conf" in contents
    for key in ('"repo"', '"branch"', '"shell"'):
        assert key in contents


def _extract_onloaded(source: str) -> str:
    marker = "function onLoaded()"
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote = None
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
    raise AssertionError("función onLoaded sin cerrar en UpdateStatus.qml")


def test_update_status_clears_stale_pending_state_on_failed_checks() -> None:
    """Offline/norepo/error no pueden dejar behind/dirty de un chequeo viejo."""
    source = UPDATE_STATUS.read_text(encoding="utf-8")
    marker = "function applyCheck(text)"
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote = None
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
                apply_check = source[start:index + 1]
                break
    else:
        raise AssertionError("applyCheck sin cerrar")

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
"use strict";
const root = {{
    state: "idle", behind: 0, dirty: false, dirtyFiles: []
}};
const applyCheck = {apply_check};
function seed() {{
    root.state = "available";
    root.behind = 4;
    root.dirty = true;
    root.dirtyFiles = ["a.qml"];
}}
const out = {{}};
seed();
applyCheck("offline");
out.offline = [root.state, root.behind, root.dirty, root.dirtyFiles];
seed();
applyCheck("norepo");
out.norepo = [root.state, root.behind, root.dirty, root.dirtyFiles];
seed();
applyCheck("salida rota");
out.error = [root.state, root.behind, root.dirty, root.dirtyFiles];
seed();
applyCheck("available 2 dirty\\nuno.qml\\ndos.qml");
out.available = [root.state, root.behind, root.dirty, root.dirtyFiles];
applyCheck("uptodate");
out.uptodate = [root.state, root.behind, root.dirty, root.dirtyFiles];
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["offline"] == ["offline", 0, False, []]
    assert data["norepo"] == ["norepo", 0, False, []]
    assert data["error"] == ["error", 0, False, []]
    assert data["available"] == [
        "available", 2, True, ["uno.qml", "dos.qml"]
    ]
    assert data["uptodate"] == ["uptodate", 0, False, []]
    # Un update.conf que se queda sin clon también limpia el aviso pendiente.
    onloaded = _extract_onloaded(source)
    script = f"""
"use strict";
const calls = {{ startup: 0 }};
const startup = {{ start() {{ calls.startup += 1; }} }};
const conf = {{ repo: "", branch: "", shell: "" }};
const root = {{
    loaded: true, configApplied: true, state: "available",
    repo: "/repo/viejo", branch: "main", shellDir: "/shell/viejo",
    behind: 3, dirty: true, dirtyFiles: ["x.qml"]
}};
{onloaded}
onLoaded();
process.stdout.write(JSON.stringify({{
    repo: root.repo, branch: root.branch, shellDir: root.shellDir,
    state: root.state, behind: root.behind, dirty: root.dirty,
    dirtyFiles: root.dirtyFiles, startup: calls.startup
}}));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout) == {
        "repo": "", "branch": "main", "shellDir": "",
        "state": "norepo", "behind": 0, "dirty": False,
        "dirtyFiles": [], "startup": 0,
    }


def test_update_status_rereads_config_after_failure_and_on_change(
    tmp_path: Path,
) -> None:
    source = UPDATE_STATUS.read_text(encoding="utf-8")
    onloaded = _extract_onloaded(source)
    # No debe salir por root.loaded antes de leer los campos.
    assert "if (root.loaded)" not in onloaded
    assert "root.repo = conf.repo" in onloaded
    assert "root.branch = conf.branch" in onloaded
    assert "root.shellDir = conf.shell" in onloaded
    assert "property bool configApplied: false" in source
    assert "onLoadFailed:" in source

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
"use strict";
const calls = {{ startup: 0 }};
const startup = {{ start() {{ calls.startup += 1; }} }};
const conf = {{ repo: "", branch: "", shell: "" }};
const root = {{
    loaded: false, configApplied: false, state: "idle",
    repo: "", branch: "main", shellDir: ""
}};
{onloaded}
const out = {{}};
// onLoadFailed ya marcó loaded=true y state=norepo; llega el archivo.
root.loaded = true;
root.state = "norepo";
conf.repo = "/repo/uno";
conf.branch = "main";
conf.shell = "/shell/uno";
onLoaded();
out.afterAppear = {{
    repo: root.repo, branch: root.branch, shellDir: root.shellDir,
    state: root.state, loaded: root.loaded, startup: calls.startup
}};
// Recarga con update.conf modificado por install.sh.
root.state = "available";
conf.repo = "/repo/dos";
conf.branch = "dev";
conf.shell = "/shell/dos";
onLoaded();
out.afterReload = {{
    repo: root.repo, branch: root.branch, shellDir: root.shellDir,
    state: root.state, loaded: root.loaded, startup: calls.startup
}};
// El archivo desaparece y vuelve a crearse.
root.repo = "";
root.state = "norepo";
conf.repo = "/repo/tres";
conf.branch = "";
conf.shell = "/shell/tres";
onLoaded();
out.afterRecreate = {{
    repo: root.repo, branch: root.branch, shellDir: root.shellDir,
    state: root.state, startup: calls.startup
}};
process.stdout.write(JSON.stringify(out));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["afterAppear"] == {
        "repo": "/repo/uno", "branch": "main", "shellDir": "/shell/uno",
        "state": "idle", "loaded": True, "startup": 1,
    }
    assert data["afterReload"] == {
        "repo": "/repo/dos", "branch": "dev", "shellDir": "/shell/dos",
        "state": "available", "loaded": True, "startup": 1,
    }
    assert data["afterRecreate"] == {
        "repo": "/repo/tres", "branch": "main", "shellDir": "/shell/tres",
        "state": "idle", "startup": 1,
    }
