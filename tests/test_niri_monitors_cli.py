"""Contrato del subcomando `monitors` de kabuto-wm sobre kscreen-doctor."""

from __future__ import annotations

import json
import os
import stat
import subprocess
import tempfile
from pathlib import Path

from tests.support.backend import backend_binary

CLI = backend_binary("kabuto-wm")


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
        bindir = Path(tempfile.mkdtemp(prefix="cwm-monitors-"))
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


FAKE_KSCREEN_LIST = """#!/bin/sh
if [ "$*" = "--json -o" ]; then
cat <<'EOF'
{"outputs":[
  {"name":"eDP-1","enabled":true,"connected":true,"priority":2,
   "mode":"2880x1800@120.000","x":0,"y":0,"rotation":"normal",
   "modes":[{"label":"2880x1800@120.000"},{"label":"1920x1080@60.000"}]},
  {"name":"DP-1","enabled":true,"connected":true,"priority":1,
   "mode":"1920x1080@60.000","x":2880,"y":0,"rotation":"left",
   "modes":[{"label":"1920x1080@60.000"}]},
  {"name":"HDMI-A-1","enabled":false,"connected":true,"priority":0}
]}
EOF
exit 0
fi
printf '%s\\n' "$*" >> "${FAKE_KSCREEN_LOG:-/tmp/kscreen.log}"
exit 0
"""

FAKE_KSCREEN_FAIL = """#!/bin/sh
if [ "$*" = "--json -o" ]; then
cat <<'EOF'
{"outputs":[{"name":"DP-1","enabled":true,"connected":true,"priority":1}]}
EOF
exit 0
fi
echo "fallo simulado" >&2
exit 1
"""


def test_monitors_reports_outputs_and_kde_primary() -> None:
    result = _run_cli(
        ["monitors"],
        fake_bin={"kscreen-doctor": FAKE_KSCREEN_LIST},
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["configured"] is True
    by_name = {out["name"]: out for out in payload["outputs"]}
    assert by_name["DP-1"]["primary"] is True
    assert by_name["eDP-1"]["primary"] is False
    assert by_name["eDP-1"]["mode"] == "2880x1800@120.000"
    assert len(by_name["eDP-1"]["modes"]) == 2
    assert by_name["DP-1"]["transform"] == "90"
    assert by_name["DP-1"]["x"] == 2880


def test_monitors_without_kscreen_reports_error() -> None:
    result = _run_cli(["monitors"], env_extra={"PATH": "/nonexistent"})
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    assert payload["configured"] is False
    assert payload["outputs"] == []
    assert "kscreen-doctor" in payload["error"]


def test_primary_output_uses_kscreen_priority() -> None:
    result = _run_cli(
        ["primary-output"],
        fake_bin={"kscreen-doctor": FAKE_KSCREEN_LIST},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "DP-1"


def test_monitors_apply_delegates_to_kscreen_doctor(tmp_path: Path) -> None:
    log = tmp_path / "kscreen.log"
    payload = json.dumps(
        {
            "primary": "DP-1",
            "outputs": [
                {
                    "name": "eDP-1",
                    "mode": "1920x1080@60.000",
                    "transform": "normal",
                    "x": 0,
                    "y": 0,
                },
                {
                    "name": "DP-1",
                    "mode": "1920x1080@60.000",
                    "transform": "90",
                    "x": 1920,
                    "y": 0,
                },
            ],
        }
    )
    result = _run_cli(
        ["monitors", "--apply", payload],
        env_extra={"FAKE_KSCREEN_LOG": str(log)},
        fake_bin={"kscreen-doctor": FAKE_KSCREEN_LIST},
    )
    assert result.returncode == 0, result.stderr
    calls = log.read_text(encoding="utf-8")
    assert "output.eDP-1.mode.1920x1080@60.000" in calls
    assert "output.eDP-1.position.0,0" in calls
    assert "output.DP-1.rotation.left" in calls
    assert "output.DP-1.position.1920,0" in calls
    assert "output.DP-1.priority.1" in calls
    assert "output.eDP-1.priority.2" in calls


def test_monitors_apply_rejects_unknown_output_without_calling(tmp_path: Path) -> None:
    log = tmp_path / "kscreen.log"
    payload = json.dumps(
        {"primary": "NOPE", "outputs": [{"name": "NOPE", "mode": "", "transform": "normal", "x": 0, "y": 0}]}
    )
    result = _run_cli(
        ["monitors", "--apply", payload],
        env_extra={"FAKE_KSCREEN_LOG": str(log)},
        fake_bin={"kscreen-doctor": FAKE_KSCREEN_LIST},
    )
    assert result.returncode == 2
    assert "desconocida" in result.stderr
    assert not log.exists()


def test_monitors_apply_reports_kscreen_failure(tmp_path: Path) -> None:
    payload = json.dumps(
        {"primary": "DP-1", "outputs": [{"name": "DP-1", "mode": "", "transform": "normal", "x": 0, "y": 0}]}
    )
    result = _run_cli(
        ["monitors", "--apply", payload],
        fake_bin={"kscreen-doctor": FAKE_KSCREEN_FAIL},
    )
    assert result.returncode == 1
    assert "kscreen-doctor" in result.stderr


FAKE_KSCREEN_REAL = """#!/bin/sh
if [ "$*" = "--json -o" ]; then
cat <<'EOF'
{"outputs":[
  {"id":1,"name":"DP-1","enabled":true,"connected":true,"priority":1,
   "pos":{"x":0,"y":0},"rotation":2,"currentModeId":"2",
   "modes":[
     {"id":"1","name":"1920x1080@60","size":{"width":1920,"height":1080},"refreshRate":60.0},
     {"id":"2","name":"2560x1440@144","size":{"width":2560,"height":1440},"refreshRate":144.0},
     {"id":"3","size":{"width":1280,"height":720},"refreshRate":59.94}
   ]},
  {"id":2,"name":"eDP-1","enabled":true,"connected":true,"priority":2,
   "pos":{"x":2560,"y":0},"rotation":8,"currentModeId":"4",
   "modes":[{"id":"4","size":{"width":1280,"height":720},"refreshRate":59.94}]}
]}
EOF
exit 0
fi
printf '%s\\n' "$*" >> "${FAKE_KSCREEN_LOG:-/tmp/kscreen.log}"
exit 0
"""


def test_monitors_parses_real_kscreen_schema_and_applies_mode_ids(tmp_path: Path) -> None:
    state = _run_cli(["monitors"], fake_bin={"kscreen-doctor": FAKE_KSCREEN_REAL})
    assert state.returncode == 0, state.stderr
    payload = json.loads(state.stdout)
    by_name = {out["name"]: out for out in payload["outputs"]}
    dp = by_name["DP-1"]
    assert dp["mode"] == "2560x1440@144"
    assert dp["transform"] == "90"
    assert dp["primary"] is True
    assert [mode["label"] for mode in dp["modes"]] == [
        "1920x1080@60",
        "2560x1440@144",
        "1280x720@59.940",
    ]
    edp = by_name["eDP-1"]
    assert edp["mode"] == "1280x720@59.940"
    assert edp["transform"] == "270"
    assert edp["x"] == 2560

    log = tmp_path / "kscreen.log"
    apply_payload = json.dumps(
        {
            "primary": "DP-1",
            "outputs": [
                {
                    "name": "DP-1",
                    "mode": "1920x1080@60",
                    "transform": "90",
                    "x": 0,
                    "y": 0,
                },
                {
                    "name": "eDP-1",
                    "mode": "1280x720@59.940",
                    "transform": "normal",
                    "x": 1920,
                    "y": 0,
                },
            ],
        }
    )
    applied = _run_cli(
        ["monitors", "--apply", apply_payload],
        env_extra={"FAKE_KSCREEN_LOG": str(log)},
        fake_bin={"kscreen-doctor": FAKE_KSCREEN_REAL},
    )
    assert applied.returncode == 0, applied.stderr
    calls = log.read_text(encoding="utf-8")
    # kscreen-doctor sólo acepta .enable/.disable y setMode acepta id o
    # WxH@redondeado, no el nombre con decimales.
    assert "output.DP-1.enable" in calls
    assert "output.DP-1.enabled" not in calls
    assert "output.DP-1.mode.1" in calls
    assert "output.DP-1.rotation.left" in calls
    assert "output.DP-1.position.0,0" in calls
    assert "output.DP-1.priority.1" in calls
    assert "output.eDP-1.enable" in calls
    assert "output.eDP-1.mode.4" in calls
    assert "output.eDP-1.rotation.normal" in calls
    assert "output.eDP-1.position.1920,0" in calls
    assert "output.eDP-1.priority.2" in calls
