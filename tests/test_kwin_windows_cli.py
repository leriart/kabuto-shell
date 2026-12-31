"""Contrato del backend KWin de ventanas de kabuto-wm (binario Go)."""

from __future__ import annotations

import json
import os
import subprocess
from pathlib import Path

import pytest

from tests.support.backend import backend_binary

CLI = backend_binary("kabuto-wm")


def _boot_id() -> str:
    try:
        return Path("/proc/sys/kernel/random/boot_id").read_text(
            encoding="utf-8"
        ).strip()
    except OSError:
        return ""


def _write_cache(
    home: Path, windows: object, *, boot_id: str | None = None
) -> Path:
    cache = home / ".cache" / "kabuto" / "desktops.json"
    cache.parent.mkdir(parents=True, exist_ok=True)
    cache.write_text(
        json.dumps(
            {
                "bootId": _boot_id() if boot_id is None else boot_id,
                "active": {"class": "kitty", "caption": "Terminal"},
                "windows": windows,
            }
        ),
        encoding="utf-8",
    )
    return cache


def _windows(home: Path) -> dict[str, object]:
    env = os.environ.copy()
    env["HOME"] = str(home)
    # El backend respeta XDG_CACHE_HOME (CacheHome): sin fijarlo, un entorno
    # con otra caché configurada lee otro desktops.json vacío.
    env["XDG_CACHE_HOME"] = str(home / ".cache")
    result = subprocess.run(
        [str(CLI), "windows"],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_windows_accepts_bridge_string_ids(tmp_path: Path) -> None:
    """El bridge KWin publica IDs como strings, no como objetos."""
    _write_cache(tmp_path, ["kitty", "limusic-app"])

    assert _windows(tmp_path) == {
        "appId": "kitty",
        "title": "Terminal",
        "appIds": ["kitty", "limusic-app"],
    }


def test_windows_keeps_bridge_dict_support(tmp_path: Path) -> None:
    """El formato dict histórico debe seguir funcionando."""
    _write_cache(tmp_path, [{"class": "kitty"}, {"appId": "dolphin"}])

    assert _windows(tmp_path)["appIds"] == ["kitty", "dolphin"]


def test_windows_publishes_on_all_desktops_state(tmp_path: Path) -> None:
    """El puente reenvía si la ventana está fijada en todos los escritorios."""
    _write_cache(
        tmp_path,
        [
            {
                "class": "kitty",
                "title": "Terminal",
                "x": 10,
                "y": 20,
                "width": 800,
                "height": 600,
                "output": "eDP-1",
                "minimized": False,
                "visible": True,
                "active": True,
                "onAllDesktops": True,
            },
            {
                "class": "dolphin",
                "title": "Archivos",
                "x": 0,
                "y": 0,
                "width": 640,
                "height": 480,
                "output": "eDP-1",
                "minimized": False,
                "visible": True,
                "active": False,
                "onAllDesktops": False,
            },
        ],
    )

    rows = _windows(tmp_path)["windows"]
    pinned = [row for row in rows if row["appId"] == "kitty"][0]
    normal = [row for row in rows if row["appId"] == "dolphin"][0]
    assert pinned["onAllDesktops"] is True
    assert normal["onAllDesktops"] is False


def test_windows_ignores_cache_from_previous_boot(tmp_path: Path) -> None:
    """Tras reiniciar, el caché viejo no debe pintar apps fantasma en el dock."""
    if not _boot_id():
        pytest.skip("sin /proc/sys/kernel/random/boot_id")
    _write_cache(tmp_path, ["kitty"], boot_id="arranque-anterior")

    assert _windows(tmp_path) == {"appId": "", "title": "", "appIds": []}


def test_windows_accepts_legacy_cache_from_this_boot(tmp_path: Path) -> None:
    """Un demonio anterior (sin bootId) sigue sirviendo si escribió ahora."""
    _write_cache(tmp_path, ["kitty"], boot_id="")

    assert _windows(tmp_path)["appIds"] == ["kitty"]


def test_windows_ignores_legacy_cache_from_previous_boot(tmp_path: Path) -> None:
    """Sin bootId, la fecha del archivo delata un caché de antes de arrancar."""
    cache = _write_cache(tmp_path, ["kitty"], boot_id="")
    started = 0.0
    try:
        for line in Path("/proc/stat").read_text(encoding="utf-8").splitlines():
            if line.startswith("btime "):
                started = float(line.split()[1])
                break
    except OSError:
        started = 0.0
    if started <= 0:
        pytest.skip("sin btime en /proc/stat")
    old = started - 120
    os.utime(cache, (old, old))

    assert _windows(tmp_path) == {"appId": "", "title": "", "appIds": []}


def test_watch_windows_emits_when_cache_changes(tmp_path: Path) -> None:
    """El watcher detecta cambios de contenido del caché y emite JSON."""
    cache = _write_cache(tmp_path, ["kitty"])
    env = os.environ.copy()
    env["HOME"] = str(tmp_path)
    env["XDG_CACHE_HOME"] = str(tmp_path / ".cache")
    proc = subprocess.Popen(
        [str(CLI), "watch-windows"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        env=env,
    )
    try:
        assert proc.stdout is not None
        first = json.loads(proc.stdout.readline())
        assert first["appIds"] == ["kitty"]
        _write_cache(tmp_path, ["kitty", "dolphin"])
        second = json.loads(proc.stdout.readline())
        assert second["appIds"] == ["kitty", "dolphin"]
    finally:
        proc.terminate()
        proc.wait(timeout=5)
        if proc.stdout is not None:
            proc.stdout.close()
        cache.unlink(missing_ok=True)


def test_window_action_transports_appids_with_spaces_symbols_and_unicode(
    tmp_path: Path,
) -> None:
    """AppIds fuera del allowlist ASCII llegan al script KWin escapados, no se descartan."""
    repo = tmp_path / "repo"
    modules = repo / "modules" / "bar"
    modules.mkdir(parents=True)
    template = (
        'const target = "__TARGET__";\n'
        'const activeHint = "__ACTIVE__";\n'
        'const mode = "__MODE__";\n'
    )
    (modules / "KWinWindowAction.js").write_text(template, encoding="utf-8")

    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    log = tmp_path / "gdbus.log"
    script_copy = tmp_path / "script.js"
    fake_gdbus = bin_dir / "gdbus"
    fake_gdbus.write_text(
        "#!/bin/sh\n"
        'printf "%s\\n" "$*" >> "$FAKE_GDBUS_LOG"\n'
        'case "$*" in\n'
        "  *loadScript*)\n"
        '    for arg in "$@"; do\n'
        "      case \"$arg\" in\n"
        "        *kabuto-window-action-*.js) /bin/cp \"$arg\" \"$FAKE_SCRIPT_COPY\" ;;\n"
        "      esac\n"
        "    done ;;\n"
        "esac\n"
        "exit 0\n",
        encoding="utf-8",
    )
    fake_gdbus.chmod(0o755)

    active = "App Act îva + @"
    candidate = 'Steam Grande (x86)|app+@ño|evil"; stop(); //'
    env = os.environ.copy()
    env.update(
        {
            "HOME": str(tmp_path),
            "PATH": f"{bin_dir}:/usr/bin:/bin",
            "XDG_RUNTIME_DIR": str(tmp_path),
            "KABUTO_REPO": str(repo),
            "KABUTO_SHELL_DIR": "",
            "FAKE_GDBUS_LOG": str(log),
            "FAKE_SCRIPT_COPY": str(script_copy),
        }
    )
    result = subprocess.run(
        [str(CLI), "window-action", active, candidate],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert script_copy.is_file(), log.read_text(encoding="utf-8")
    expected = (
        f"const target = {json.dumps(candidate, ensure_ascii=False)};\n"
        f"const activeHint = {json.dumps(active, ensure_ascii=False)};\n"
        'const mode = "activate";\n'
    )
    assert script_copy.read_text(encoding="utf-8") == expected


def test_watch_windows_emits_empty_state_when_cache_is_missing(tmp_path: Path) -> None:
    env = os.environ.copy()
    env["HOME"] = str(tmp_path)
    env["XDG_CACHE_HOME"] = str(tmp_path / ".cache")
    proc = subprocess.Popen(
        [str(CLI), "watch-windows"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        env=env,
    )
    try:
        assert proc.stdout is not None
        import select

        ready, _, _ = select.select([proc.stdout], [], [], 5)
        assert ready, "watch-windows no emitió estado inicial"
        first = json.loads(proc.stdout.readline())
        assert first == {"appId": "", "title": "", "appIds": []}
    finally:
        proc.terminate()
        proc.wait(timeout=5)
        if proc.stdout is not None:
            proc.stdout.close()
