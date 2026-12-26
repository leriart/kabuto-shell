"""Matemática pura del temporizador Pomodoro (theme/PomodoroMath.js)."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
MATH = REPOSITORY_ROOT / "theme" / "PomodoroMath.js"


def run_math() -> dict:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = f"""
const M = require({json.dumps(str(MATH))});
const now = 1700000000000;
const base = M.normalizeState({{}}, now);
const clamped = M.normalizeState({{
    workMinutes: 0, breakMinutes: 999, phase: "otra",
    running: false, remaining: 0, endsAt: 12
}}, now);
const started = M.startState(base, now);
const early = M.tickState(started, now + 60000);
const paused = M.pauseState(started, now + 60000);
const resumed = M.startState(paused, now + 120000);
const expired = M.tickState(started, now + 25 * 60 * 1000);
const afterEnd = M.normalizeState(started, now + 26 * 60 * 1000);
const reset = M.resetState(started, now + 60000);
const skipped = M.skipState(started, now + 60000);
const grown = M.setMinutesState(started, "work", 30, now + 60000);
const shrunk = M.setMinutesState(started, "work", 10, now + 60000);
const breakChange = M.setMinutesState(base, "break", 10, now);
const invalid = M.normalizeState({{
    workMinutes: "malo", breakMinutes: null, running: true,
    remaining: 0, endsAt: 0, phase: "work"
}}, now);
process.stdout.write(JSON.stringify({{
    now, base, clamped, started, early, paused, resumed, expired,
    afterEnd, reset, skipped, grown, shrunk, breakChange, invalid,
    formatted: [0, 65, 3661, -5].map(M.formatTime),
    progress: M.progress(started, now + 300000)
}}));
"""
    result = subprocess.run(
        [node, "-e", script], capture_output=True, text=True, timeout=30, check=False
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_defaults_and_clamping() -> None:
    payload = run_math()
    base = payload["base"]
    assert base == {
        "workMinutes": 25,
        "breakMinutes": 5,
        "phase": "work",
        "running": False,
        "remaining": 1500,
        "endsAt": 0,
    }
    clamped = payload["clamped"]
    assert clamped["workMinutes"] == 1
    assert clamped["breakMinutes"] == 60
    assert clamped["phase"] == "work"
    assert clamped["running"] is False
    assert clamped["remaining"] == 60
    assert clamped["endsAt"] == 0


def test_start_pause_resume_and_wall_clock() -> None:
    payload = run_math()
    now = payload["now"]
    started = payload["started"]
    assert started["running"] is True
    assert started["remaining"] == 1500
    assert started["endsAt"] == now + 1500 * 1000

    early = payload["early"]
    assert early["completed"] == ""
    assert early["state"]["phase"] == "work"
    assert early["state"]["remaining"] == 1440

    paused = payload["paused"]
    assert paused["running"] is False
    assert paused["remaining"] == 1440
    assert paused["endsAt"] == 0

    resumed = payload["resumed"]
    assert resumed["running"] is True
    assert resumed["remaining"] == 1440
    assert resumed["endsAt"] == now + 120000 + 1440 * 1000


def test_phase_transition_and_persistence_after_suspend() -> None:
    payload = run_math()
    now = payload["now"]
    expired = payload["expired"]
    assert expired["completed"] == "work"
    state = expired["state"]
    assert state["phase"] == "break"
    assert state["running"] is True
    assert state["remaining"] == 300
    assert state["endsAt"] == now + 1800 * 1000

    after_end = payload["afterEnd"]
    assert after_end["phase"] == "break"
    assert after_end["remaining"] == 240

    invalid = payload["invalid"]
    assert invalid["workMinutes"] == 25
    assert invalid["breakMinutes"] == 5
    assert invalid["running"] is True
    assert invalid["endsAt"] == now + 1500 * 1000
    assert invalid["remaining"] == 1500


def test_reset_skip_and_duration_changes() -> None:
    payload = run_math()
    now = payload["now"]
    reset = payload["reset"]
    assert reset["running"] is False
    assert reset["phase"] == "work"
    assert reset["remaining"] == 1500
    assert reset["endsAt"] == 0

    skipped = payload["skipped"]
    assert skipped["phase"] == "break"
    assert skipped["running"] is True
    assert skipped["remaining"] == 300
    assert skipped["endsAt"] == now + 60000 + 300 * 1000

    grown = payload["grown"]
    assert grown["workMinutes"] == 30
    assert grown["remaining"] == 1740
    assert grown["endsAt"] == now + 60000 + 1740 * 1000

    shrunk = payload["shrunk"]
    assert shrunk["workMinutes"] == 10
    assert shrunk["remaining"] == 540
    assert shrunk["endsAt"] == now + 60000 + 540 * 1000

    break_change = payload["breakChange"]
    assert break_change["breakMinutes"] == 10
    assert break_change["phase"] == "work"
    assert break_change["remaining"] == 1500


def test_format_and_progress_are_bounded() -> None:
    payload = run_math()
    assert payload["formatted"] == ["00:00", "01:05", "61:01", "00:00"]
    assert abs(payload["progress"] - 0.2) < 1e-9
