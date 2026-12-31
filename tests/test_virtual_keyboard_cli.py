"""Contrato del CLI `kabuto-wm keyboard` para el teclado virtual de KWin.

El QML no habla con org.kde.kwin.VirtualKeyboard ni escribe kwinrc: todo pasa
por el backend Go. Los tests usan herramientas D-Bus/KConfig falsas en PATH y
un XDG aislado en tmp_path, sin tocar el escritorio del anfitrión.
"""

from __future__ import annotations

import json
import os
import stat
import subprocess
from pathlib import Path

from tests.support.backend import backend_binary

CLI = backend_binary("kabuto-wm")

EXPECTED_STATUS_KEYS = {
    "backend",
    "available",
    "visible",
    "active",
    "mode",
    "activeClientSupportsTextInput",
    "inputMethod",
    "reason",
}


def _write_exec(path: Path, body: str) -> None:
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def _run_cli(
    tmp_path: Path,
    args: list[str],
    *,
    fake_bin: dict[str, str] | None = None,
    env_extra: dict[str, str] | None = None,
) -> tuple[subprocess.CompletedProcess[str], Path]:
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir(exist_ok=True)
    for name, body in (fake_bin or {}).items():
        _write_exec(bin_dir / name, body)
    for name in ("home", "config", "data"):
        (tmp_path / name).mkdir(exist_ok=True)
    log = tmp_path / "calls.log"
    env = os.environ.copy()
    env.update(
        {
            "HOME": str(tmp_path / "home"),
            "XDG_CONFIG_HOME": str(tmp_path / "config"),
            "XDG_CACHE_HOME": str(tmp_path / "cache"),
            "XDG_DATA_HOME": str(tmp_path / "data"),
            "PATH": str(bin_dir),
            "KEYBOARD_TEST_LOG": str(log),
            "KABUTO_KEYBOARD_BACKEND": "",
            "KABUTO_KEYBOARD_DISABLE": "",
        }
    )
    if env_extra:
        env.update(env_extra)
    result = subprocess.run(  # noqa: S603
        [str(CLI), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=20,
        check=False,
    )
    return result, log


def _log_text(path: Path) -> str:
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8")


GDBUS_STATUS = """#!/bin/sh
printf 'gdbus %s\\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *GetAll*)
    printf '%s\\n' "({'active': <false>, 'activeClientSupportsTextInput': <true>, 'available': <true>, 'mode': <uint32 2>, 'visible': <false>},)"
    exit 0 ;;
esac
exit 1
"""


def test_keyboard_status_returns_stable_json_without_writing(tmp_path: Path) -> None:
    kwinrc = tmp_path / "config" / "kwinrc"
    kwinrc.parent.mkdir(parents=True)
    kwinrc.write_text(
        "[Wayland]\nInputMethod=/usr/share/applications/org.kde.plasma.keyboard.desktop\n",
        encoding="utf-8",
    )

    result, log = _run_cli(
        tmp_path,
        ["keyboard", "status", "--json"],
        fake_bin={"gdbus": GDBUS_STATUS},
    )
    assert result.returncode == 0, result.stderr
    assert result.stderr == ""
    data = json.loads(result.stdout)
    assert set(data) == EXPECTED_STATUS_KEYS
    assert data == {
        "backend": "kwin",
        "available": True,
        "visible": False,
        "active": False,
        "mode": 2,
        "activeClientSupportsTextInput": True,
        "inputMethod": "/usr/share/applications/org.kde.plasma.keyboard.desktop",
        "reason": "",
    }
    assert kwinrc.read_text(encoding="utf-8").startswith("[Wayland]\nInputMethod=")
    calls = _log_text(log)
    assert "org.freedesktop.DBus.Properties.GetAll" in calls
    assert "kwriteconfig6" not in calls


def test_keyboard_show_provisions_input_method_and_force_activates(tmp_path: Path) -> None:
    apps = tmp_path / "data" / "applications"
    apps.mkdir(parents=True)
    preferred = apps / "org.kde.plasma.keyboard.desktop"
    preferred.write_text(
        "[Desktop Entry]\nName=Plasma Keyboard\nX-KDE-Wayland-VirtualKeyboard=true\n",
        encoding="utf-8",
    )
    (apps / "maliit-keyboard.desktop").write_text(
        "[Desktop Entry]\nName=Maliit\nX-KDE-Wayland-VirtualKeyboard=true\n",
        encoding="utf-8",
    )
    provisioned = tmp_path / "provisioned"
    forced = tmp_path / "forced"

    fake_bin = {
        "kreadconfig6": """#!/bin/sh
printf 'kreadconfig6 %s\\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
""",
        "kwriteconfig6": """#!/bin/sh
printf 'kwriteconfig6 %s\\n' "$*" >> "$KEYBOARD_TEST_LOG"
: > "$KEYBOARD_TEST_PROVISIONED"
exit 0
""",
        "gdbus": """#!/bin/sh
printf 'gdbus %s\\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *forceActivate*)
    : > "$KEYBOARD_TEST_FORCE"
    exit 0 ;;
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_FORCE" ]; then
      printf '%s\\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    elif [ -f "$KEYBOARD_TEST_PROVISIONED" ]; then
      printf '%s\\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    else
      printf '%s\\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <false>, 'mode': <uint32 1>, 'visible': <false>},)"
    fi
    exit 0 ;;
  *reconfigure*)
    exit 0 ;;
esac
exit 1
""",
    }
    result, log = _run_cli(
        tmp_path,
        ["keyboard", "show"],
        fake_bin=fake_bin,
        env_extra={
            "KEYBOARD_TEST_PROVISIONED": str(provisioned),
            "KEYBOARD_TEST_FORCE": str(forced),
        },
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["backend"] == "kwin"
    assert data["available"] is True
    assert data["visible"] is True
    assert data["active"] is True
    assert data["inputMethod"] == str(preferred)
    calls = _log_text(log)
    assert (
        f"kwriteconfig6 --file kwinrc --group Wayland --key InputMethod {preferred} --notify"
        in calls
    )
    assert "org.kde.KWin.reconfigure" in calls
    assert "org.kde.kwin.VirtualKeyboard.forceActivate" in calls


def test_keyboard_hide_sets_active_false(tmp_path: Path) -> None:
    hidden = tmp_path / "hidden"
    fake_bin = {
        "gdbus": """#!/bin/sh
printf 'gdbus %s\\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *Properties.Set*)
    case "$*" in
      *active*false*) ;;
      *) exit 9 ;;
    esac
    : > "$KEYBOARD_TEST_HIDDEN"
    exit 0 ;;
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_HIDDEN" ]; then
      printf '%s\\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    else
      printf '%s\\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    fi
    exit 0 ;;
esac
exit 1
""",
    }
    result, log = _run_cli(
        tmp_path,
        ["keyboard", "hide"],
        fake_bin=fake_bin,
        env_extra={"KEYBOARD_TEST_HIDDEN": str(hidden)},
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["active"] is False
    assert data["visible"] is False
    calls = _log_text(log)
    assert "org.freedesktop.DBus.Properties.Set org.kde.kwin.VirtualKeyboard active <false>" in calls


def test_keyboard_usage_and_disabled_backend(tmp_path: Path) -> None:
    result, log = _run_cli(tmp_path, ["keyboard", "mostrar"])
    assert result.returncode == 2
    assert _log_text(log) == ""

    result, log = _run_cli(
        tmp_path,
        ["keyboard", "status", "--json"],
        env_extra={"KABUTO_KEYBOARD_BACKEND": "none"},
    )
    assert result.returncode == 0
    data = json.loads(result.stdout)
    assert data["backend"] == "none"
    assert data["available"] is False
    assert data["reason"]
    assert _log_text(log) == ""

    result, _ = _run_cli(
        tmp_path,
        ["keyboard", "show"],
        env_extra={"KABUTO_KEYBOARD_BACKEND": "none"},
    )
    assert result.returncode == 1
    assert "desactivado" in result.stderr.lower()

    result, _ = _run_cli(
        tmp_path,
        ["keyboard", "show"],
        env_extra={"KABUTO_KEYBOARD_DISABLE": "1"},
    )
    assert result.returncode == 1
    assert result.stderr.strip()
