"""Contrato KDE de window-style y window-behavior de caparazon-wm."""

from __future__ import annotations

import json
import os
import stat
import subprocess
import tempfile
from pathlib import Path

from tests.support.backend import backend_binary

CLI = backend_binary("caparazon-wm")


def _write_exec(path: Path, body: str) -> None:
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def _run_cli(
    args: list[str],
    *,
    env_extra: dict[str, str] | None = None,
    fake_bin: dict[str, str] | None = None,
) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    env.pop("NIRI_SOCKET", None)
    if env_extra:
        env.update(env_extra)
    if fake_bin:
        bindir = Path(tempfile.mkdtemp(prefix="cwm-window-"))
        for name, body in fake_bin.items():
            _write_exec(bindir / name, body)
        env["PATH"] = str(bindir) + os.pathsep + env.get("PATH", "")
    return subprocess.run(
        [str(CLI), *args],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )


def _env(tmp_path: Path) -> dict[str, str]:
    home = tmp_path / "home"
    home.mkdir(exist_ok=True)
    return {"HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config")}


def test_window_style_defaults_and_set_persists(tmp_path: Path) -> None:
    env = _env(tmp_path)
    result = _run_cli(["window-style"], env_extra=env)
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["cornerRadius"] == 12
    assert payload["gaps"] == 16
    assert payload["borderWidth"] == 2
    assert payload["borderAuto"] is True

    applied = _run_cli(
        [
            "window-style", "--set", "cornerRadius=8", "gaps=10",
            "borderWidth=3", "borderColor=#AABBCC",
        ],
        env_extra=env,
    )
    assert applied.returncode == 0, applied.stderr
    written = (Path(env["XDG_CONFIG_HOME"]) / "caparazonwmrc").read_text(
        encoding="utf-8"
    )
    assert "CornerRadius=8" in written
    assert "Gaps=10" in written
    assert "BorderWidth=3" in written
    assert "BorderAuto=false" in written
    assert "BorderColor=#aabbcc" in written

    auto = _run_cli(["window-style", "--set", "borderAuto=true"], env_extra=env)
    assert auto.returncode == 0, auto.stderr
    payload = json.loads(_run_cli(["window-style"], env_extra=env).stdout)
    assert payload["borderAuto"] is True
    assert payload["borderColor"] == ""


def test_window_style_rejects_invalid_values_without_writing(tmp_path: Path) -> None:
    env = _env(tmp_path)
    for args in (
        ["window-style", "--set", "cornerRadius=-1"],
        ["window-style", "--set", "borderColor=rojo"],
        ["window-style", "--set", "inventada=1"],
        ["window-style", "--set", "sin-igual"],
    ):
        result = _run_cli(args, env_extra=env)
        assert result.returncode == 2, args
    assert not (Path(env["XDG_CONFIG_HOME"]) / "caparazonwmrc").exists()


def test_window_style_uses_kwriteconfig6_when_available(tmp_path: Path) -> None:
    env = _env(tmp_path)
    log = tmp_path / "kwrite.log"
    result = _run_cli(
        ["window-style", "--set", "gaps=24"],
        env_extra=env,
        fake_bin={
            "kwriteconfig6": (
                "#!/bin/sh\n"
                f"printf '%s\\n' \"$*\" >> '{log}'\n"
                "exit 0\n"
            )
        },
    )
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "--file caparazonwmrc" in calls
    assert "--group Windows" in calls
    assert "--key Gaps 24" in calls


def test_window_behavior_reads_and_writes_kwinrc(tmp_path: Path) -> None:
    env = _env(tmp_path)
    result = _run_cli(["window-behavior"], env_extra=env)
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["focusFollowsMouse"] is False
    assert payload["centerWindows"] is False

    applied = _run_cli(
        ["window-behavior", "--set", "focusFollowsMouse=true", "centerWindows=true"],
        env_extra=env,
    )
    assert applied.returncode == 0, applied.stderr
    kwinrc = Path(env["XDG_CONFIG_HOME"]) / "kwinrc"
    written = kwinrc.read_text(encoding="utf-8")
    assert "FocusPolicy=FocusFollowsMouse" in written
    assert "Placement=Centered" in written
    payload = json.loads(_run_cli(["window-behavior"], env_extra=env).stdout)
    assert payload["focusFollowsMouse"] is True
    assert payload["centerWindows"] is True

    off = _run_cli(
        ["window-behavior", "--set", "focusFollowsMouse=false", "centerWindows=false"],
        env_extra=env,
    )
    assert off.returncode == 0, off.stderr
    payload = json.loads(_run_cli(["window-behavior"], env_extra=env).stdout)
    assert payload["focusFollowsMouse"] is False
    assert payload["centerWindows"] is False


def test_window_behavior_rejects_invalid_values(tmp_path: Path) -> None:
    env = _env(tmp_path)
    for args in (
        ["window-behavior", "--set", "focusFollowsMouse=quizas"],
        ["window-behavior", "--set", "otra=true"],
        ["window-behavior", "--set", "sin-igual"],
    ):
        result = _run_cli(args, env_extra=env)
        assert result.returncode == 2, args
    assert not (Path(env["XDG_CONFIG_HOME"]) / "kwinrc").exists()
