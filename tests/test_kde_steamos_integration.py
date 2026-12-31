"""Integración KDE/SteamOS del shell: Baloo, CLI nuevo y contratos de UI.

Los tests de Baloo extraen el script real de ``AppMenu.qml`` y lo ejecutan con
binarios falsos en un HOME temporal: nunca se invoca el Baloo del anfitrión.
Los contratos de backend comprueban que los comandos nuevos están en el usage
y que no usan sudo, shell arbitraria ni systemctl.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import stat
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
LAUNCHER_ACTIONS = REPOSITORY_ROOT / "modules" / "appmenu" / "LauncherActions.js"
QUICK_PANEL = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
)
CLI_SRC = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm"
MAIN_GO = CLI_SRC / "main.go"
NEW_GO_FILES = (CLI_SRC / "steamos.go", CLI_SRC / "activities.go", CLI_SRC / "krunner.go")


def _write_exec(path: Path, body: str) -> None:
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def appmenu_file_search_script() -> str:
    """Evalúa la expresión JS de ``fileSearchScript`` igual que QML."""
    source = APP_MENU.read_text(encoding="utf-8")
    marker = "readonly property string fileSearchScript:"
    start = source.index(marker) + len(marker)
    end = source.index("function selectCategory", start)
    expression = source[start:end].strip()
    expression = expression.rstrip(";").strip()
    script = (
        "const vm = require('node:vm');\n"
        "const value = " + expression + ";\n"
        "if (typeof value !== 'string') process.exit(3);\n"
        "process.stdout.write(value);\n"
    )
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return result.stdout


def _bash() -> str:
    bash = shutil.which("bash") or "/bin/bash"
    return bash


def run_file_search(
    tmp_path: Path,
    script: str,
    query: str,
    tools: dict[str, str],
    *,
    home: Path | None = None,
) -> tuple[list[str], str, Path]:
    home = home or (tmp_path / "home")
    home.mkdir(parents=True, exist_ok=True)
    fake_bin = tmp_path / "fake-bin"
    fake_bin.mkdir(parents=True, exist_ok=True)
    for name, body in tools.items():
        _write_exec(fake_bin / name, body)
    log = tmp_path / "tools.log"
    env = os.environ.copy()
    env.update(
        {
            "HOME": str(home),
            "PATH": f"{fake_bin}:/usr/bin:/bin",
            "FAKE_LOG": str(log),
        }
    )
    result = subprocess.run(
        [_bash(), "-c", script, "bash", query],
        capture_output=True,
        text=True,
        env=env,
        cwd=tmp_path,
        timeout=20,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return result.stdout.splitlines(), (
        log.read_text(encoding="utf-8") if log.exists() else ""
    ), log


FAKE_FIND = """#!/bin/sh
printf 'find %s\\n' "$*" >> "$FAKE_LOG"
printf '%s\\n' "$HOME/Documents/alpha.txt"
exit 0
"""


def _fake_baloo(outputs: list[str], *, exit_code: int = 0) -> str:
    lines = [
        "#!/bin/sh",
        'printf "%s\\n" "$*" >> "$FAKE_LOG"',
    ]
    lines.extend(f"printf '%s\\n' {json.dumps(line)}" for line in outputs)
    lines.append(f"exit {exit_code}")
    return "\n".join(lines) + "\n"


def test_file_search_prefers_baloo_filters_paths_and_limits_to_20(
    tmp_path: Path,
) -> None:
    script = appmenu_file_search_script()
    home = tmp_path / "home"
    (home / "Documents").mkdir(parents=True)
    (home / "Documents" / "alpha.txt").write_text("uno", encoding="utf-8")
    (home / "alpha note.txt").write_text("dos", encoding="utf-8")
    (home / "bulk").mkdir()
    for index in range(1, 31):
        (home / "bulk" / f"alpha-{index}.txt").write_text("x", encoding="utf-8")
    outside = tmp_path / "outside.txt"
    outside.write_text("fuera", encoding="utf-8")

    outputs = [
        "$HOME/Documents/alpha.txt",
        "$HOME/Documents/alpha.txt",
        "$HOME/alpha note.txt",
        "$HOME/missing.txt",
        str(outside),
        "relative/alpha.txt",
    ]
    outputs.extend(f"$HOME/bulk/alpha-{index}.txt" for index in range(1, 31))
    baloo_script = (
        "#!/bin/sh\n"
        'printf "%s\\n" "$*" >> "$FAKE_LOG"\n'
        + "\n".join(
            f"printf '%s\\n' \"{line}\"" if line.startswith("$HOME/")
            else f"printf '%s\\n' {json.dumps(line)}"
            for line in outputs
        )
        + "\nexit 0\n"
    )
    lines, log, _ = run_file_search(
        tmp_path,
        script,
        "alpha",
        {"baloosearch6": baloo_script, "find": FAKE_FIND},
        home=home,
    )

    assert len(lines) == 20
    assert len(set(lines)) == 20
    for line in lines:
        path = Path(line)
        assert path.is_absolute()
        assert path.exists()
        assert str(path).startswith(str(home) + os.sep)
    assert lines[0] == str(home / "Documents" / "alpha.txt")
    assert str(home / "alpha note.txt") in lines
    assert str(outside) not in lines
    assert "relative/alpha.txt" not in lines
    assert "-l 20" in log
    assert "-- alpha" in log
    assert "find " not in log


@pytest.mark.parametrize(
    "baloo",
    [
        _fake_baloo([], exit_code=1),
        _fake_baloo([]),
        _fake_baloo(["/etc/hosts", "relative/alpha.txt"]),
    ],
    ids=["falla", "vacio", "sin-rutas-validas"],
)
def test_file_search_falls_back_to_find_when_baloo_fails_or_is_empty(
    tmp_path: Path, baloo: str
) -> None:
    script = appmenu_file_search_script()
    home = tmp_path / "home"
    (home / "Documents").mkdir(parents=True)
    (home / "Documents" / "alpha.txt").write_text("uno", encoding="utf-8")
    lines, log, _ = run_file_search(
        tmp_path,
        script,
        "alpha",
        {"baloosearch6": baloo, "find": FAKE_FIND},
        home=home,
    )
    assert lines == [str(home / "Documents" / "alpha.txt")]
    assert "find " in log
    assert "baloosearch6" in log or "-l 20" in log


def test_file_search_uses_baloosearch_fallback_name(tmp_path: Path) -> None:
    script = appmenu_file_search_script()
    home = tmp_path / "home"
    (home / "Documents").mkdir(parents=True)
    (home / "Documents" / "alpha.txt").write_text("uno", encoding="utf-8")
    lines, log, _ = run_file_search(
        tmp_path,
        script,
        "alpha",
        {"baloosearch": _fake_baloo(["$HOME/Documents/alpha.txt"])},
        home=home,
    )
    assert lines == [str(home / "Documents" / "alpha.txt")]
    assert "-l 20" in log


def test_file_search_rejects_empty_and_weird_queries_safely(tmp_path: Path) -> None:
    script = appmenu_file_search_script()
    baloo = _fake_baloo(["$HOME/Documents/alpha.txt"])
    for query in ("", "   ", "a\nb", "a\rb"):
        lines, log, log_path = run_file_search(
            tmp_path, script, query, {"baloosearch6": baloo}
        )
        assert lines == [], query
        assert log == "", query
        assert not log_path.exists(), query

    weird = "$(touch pwned); echo x"
    lines, log, _ = run_file_search(
        tmp_path, script, weird, {"baloosearch6": baloo, "find": FAKE_FIND}
    )
    assert lines == []
    assert weird in log
    assert not (tmp_path / "pwned").exists()


def test_appmenu_file_search_keeps_debounce_and_closed_arguments() -> None:
    source = APP_MENU.read_text(encoding="utf-8")
    script = appmenu_file_search_script()

    assert "fileSearchDebounce" in source
    assert "scheduleFileSearch" in source
    assert re.search(
        r'fileSearchProcess\.command\s*=\s*\[\s*"bash",\s*"-c",\s*'
        r'root\.fileSearchScript,\s*"bash",\s*info\.query\s*\]',
        source,
        re.DOTALL,
    )
    assert "baloosearch6" in script
    assert "baloosearch" in script
    assert "timeout 2" in script
    assert "-l 20" in script
    assert "sudo" not in script


def test_quick_settings_exposes_steamos_game_mode_only_when_available() -> None:
    panel = QUICK_PANEL.read_text(encoding="utf-8")

    assert "property bool steamosAvailable: false" in panel
    # El estado llega por el batch único `kabuto-wm status --parts …`
    # (incluye la parte steamos), no por un Process propio de SteamOS.
    assert '"brightness,power,nightlight,record,steamos"' in panel
    assert 'command: ["kabuto-wm", "steamos", "status"]' not in panel
    assert "id: steamosQuery" not in panel
    assert "root.steamosAvailable = payload.available === true" in panel
    assert 'command: ["kabuto-wm", "steamos", "game-mode"]' in panel
    assert "function enterSteamGameMode()" in panel
    assert "refreshStatus" in panel
    assert 'title: "Modo juego"' in panel
    assert 'lineIconName: "games"' in panel
    assert "visible: root.steamosAvailable" in panel
    assert "onActivated: root.enterSteamGameMode()" in panel
    # El panel sigue sin hablar con D-Bus de KDE ni usar QtQuick.Controls.
    assert "qdbus6" not in panel
    assert "org.kde" not in panel
    assert "QtQuick.Controls" not in panel


def test_new_backend_commands_are_in_usage_and_dispatch() -> None:
    main = MAIN_GO.read_text(encoding="utf-8")

    assert "steamos|activities|krunner" in main
    assert "kabuto-wm steamos [status|game-mode|desktop-mode|toggle]" in main
    assert "kabuto-wm activities [status|next|prev|set <id>]" in main
    assert "kabuto-wm krunner [toggle|display|query <texto>]" in main
    for command, call in (
        ("steamos", "steamosCommand(rest)"),
        ("activities", "activitiesCommand(rest)"),
        ("krunner", "krunnerCommand(rest)"),
    ):
        assert f'case "{command}":' in main
        assert f"return {call}" in main


def test_new_backend_commands_never_use_sudo_shell_or_systemctl() -> None:
    for path in NEW_GO_FILES:
        assert path.is_file(), path
        source = path.read_text(encoding="utf-8")
        assert "sudo" not in source, path.name
        assert "systemctl" not in source, path.name
        assert '"bash"' not in source, path.name
        assert '"sh"' not in source, path.name
        assert "exec.Command(" not in source, path.name

    steamos = (CLI_SRC / "steamos.go").read_text(encoding="utf-8")
    assert 'kdeutil.Which("steamosctl")' in steamos
    assert "switch-to-game-mode" in steamos
    assert "steamos-session-select" in steamos
    assert "switch-to-desktop-mode" in steamos
    assert "get-default-login-mode" in steamos
    assert "get-default-desktop-session" in steamos
    assert "get-valid-desktop-sessions" in steamos
    assert "XDG_CURRENT_DESKTOP" in steamos and "DESKTOP_SESSION" in steamos
    assert "timeout" not in steamos.lower() or "RunTimeout" in steamos

    activities = (CLI_SRC / "activities.go").read_text(encoding="utf-8")
    assert 'kdeutil.FindAny("qdbus6", "qdbus")' in activities
    assert "org.kde.ActivityManager" in activities
    assert "/ActivityManager/Activities" in activities
    assert "org.kde.ActivityManager.Activities" in activities
    for method in (
        "CurrentActivity",
        "ListActivities",
        "ActivityName",
        "NextActivity",
        "PreviousActivity",
        "SetCurrentActivity",
    ):
        assert method in activities
    assert "safeActivityID" in activities and "regexp.MustCompile" in activities

    krunner = (CLI_SRC / "krunner.go").read_text(encoding="utf-8")
    assert 'kdeutil.FindAny("qdbus6", "qdbus")' in krunner
    assert "org.kde.krunner" in krunner
    assert '"/App"' in krunner
    assert "org.kde.krunner.App" in krunner
    assert "toggleDisplay" in krunner
    assert 'method = "display"' in krunner
    assert 'kdeutil.Which("krunner")' in krunner


def test_launcher_actions_avoid_sudo_and_arbitrary_shell() -> None:
    source = LAUNCHER_ACTIONS.read_text(encoding="utf-8")

    assert "sudo" not in source
    assert "eval(" not in source
    assert '"sh"' not in source
    assert "kabuto-wm" in source
    assert '["kabuto-wm", "krunner", "toggle"]' in source
    assert '["kabuto-wm", "activities", "next"]' in source
    assert '["kabuto-wm", "activities", "prev"]' in source
    assert re.search(r'id:\s*"krunner"[\s\S]*?icon:\s*"search"', source)
    assert source.count('icon: "workspaces"') >= 2
