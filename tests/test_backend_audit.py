"""Pruebas acotadas de robustez de scripts de apoyo del backend."""

from __future__ import annotations

import os
import shutil
import stat
import subprocess
import time
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
REPAIR = REPOSITORY_ROOT / "scripts" / "kabuto-repair"


def _write_exec(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR)


def test_kabuto_repair_respects_kabuto_no_systemctl(tmp_path: Path) -> None:
    shell_dir = tmp_path / "shell"
    (shell_dir / "scripts").mkdir(parents=True)
    script = shell_dir / "scripts" / "kabuto-repair"
    shutil.copy2(REPAIR, script)
    script.chmod(script.stat().st_mode | stat.S_IXUSR)
    marker = tmp_path / "launcher.log"
    _write_exec(
        shell_dir / "scripts" / "kabuto-shell",
        f'#!/bin/sh\necho launched >> "{marker}"\n',
    )
    home = tmp_path / "home"
    home.mkdir()
    fakebin = tmp_path / "bin"
    fakebin.mkdir()
    systemctl_log = tmp_path / "systemctl.log"
    _write_exec(
        fakebin / "systemctl",
        f'#!/bin/sh\necho "$*" >> "{systemctl_log}"\nexit 1\n',
    )
    _write_exec(fakebin / "sleep", "#!/bin/sh\nexit 0\n")
    _write_exec(fakebin / "pgrep", "#!/bin/sh\nexit 0\n")

    env = {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / ".config"),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "KABUTO_NO_SYSTEMCTL": "1",
    }
    result = subprocess.run(
        ["bash", str(script)],
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )

    assert result.returncode == 0, result.stderr
    assert not systemctl_log.exists(), "kabuto-repair llamó a systemctl"
    deadline = time.monotonic() + 3.0
    while not marker.exists() and time.monotonic() < deadline:
        time.sleep(0.05)
    assert marker.is_file(), "no se lanzó el lanzador de respaldo"
    assert "LISTO" in result.stdout


def test_kabuto_repair_removes_the_legacy_kani_dropin(tmp_path: Path) -> None:
    shell_dir = tmp_path / "shell"
    (shell_dir / "scripts").mkdir(parents=True)
    script = shell_dir / "scripts" / "kabuto-repair"
    shutil.copy2(REPAIR, script)
    script.chmod(script.stat().st_mode | stat.S_IXUSR)
    _write_exec(
        shell_dir / "scripts" / "kabuto-shell",
        "#!/bin/sh\nexit 0\n",
    )
    home = tmp_path / "home"
    home.mkdir()
    fakebin = tmp_path / "bin"
    fakebin.mkdir()
    _write_exec(fakebin / "sleep", "#!/bin/sh\nexit 0\n")
    _write_exec(fakebin / "pgrep", "#!/bin/sh\nexit 0\n")

    dropin_dir = home / ".config" / "systemd" / "user" / "kabuto-shell.service.d"
    dropin_dir.mkdir(parents=True)
    dropin = dropin_dir / "10-runtime-escape.conf"
    dropin.write_text(
        "[Service]\nEnvironment=KABUTO_RUNTIME=kani\n", encoding="utf-8"
    )
    env = {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / ".config"),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "KABUTO_NO_SYSTEMCTL": "1",
    }
    result = subprocess.run(
        ["bash", str(script)],
        env=env,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )

    assert result.returncode == 0, result.stderr
    assert not dropin.exists()
    assert "Drop-in antiguo de runtime retirado" in result.stdout

    # Si la reparación pide Kani explícitamente, el drop-in se respeta.
    dropin.write_text(
        "[Service]\nEnvironment=KABUTO_RUNTIME=kani\n", encoding="utf-8"
    )
    keep_env = dict(env)
    keep_env["KABUTO_RUNTIME"] = "kani"
    kept = subprocess.run(
        ["bash", str(script)],
        env=keep_env,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert kept.returncode == 0, kept.stderr
    assert dropin.is_file()
