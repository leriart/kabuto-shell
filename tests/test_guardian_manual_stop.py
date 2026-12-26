"""El guardián relanza una shell caída, no una que se detuvo a propósito.

También recupera el arranque cuando systemd no llegó a levantar el servicio
al iniciar la sesión (por ejemplo tras un cambio de sesión o una unidad que
quedó inactiva sin haber corrido).
"""

from __future__ import annotations

import os
import shutil
import signal
import subprocess
import time
from pathlib import Path

import pytest

GUARDIAN = (
    Path(__file__).resolve().parents[1] / "integration/bin/kabuto-guardian.sh"
)


def run_guardian(tmp_path: Path, state: str, active_polls: int = 0) -> bool:
    """Ejecuta el guardián sin esperas y mira si pidió reiniciar el servicio."""
    bash = shutil.which("bash")
    if bash is None:
        pytest.skip("bash no disponible")
    tools = tmp_path / "bin"
    tools.mkdir()
    log = tmp_path / "systemctl.log"
    polls = tmp_path / "polls"
    stubs = {
        "systemctl": f'echo "$*" >> "{log}"\n'
        f'case "$2" in\n'
        f'  show)\n'
        f'    if [ "{active_polls}" -gt 0 ]; then\n'
        f'      n="$(wc -l < "{polls}" 2>/dev/null || echo 0)"\n'
        f'      if [ "$n" -lt "{active_polls}" ]; then\n'
        f'        echo active\n'
        f'      else\n'
        f'        echo inactive\n'
        f'      fi\n'
        f'    else\n'
        f'      echo {state}\n'
        f'    fi\n'
        f'    ;;\n'
        f'  cat) exit 0 ;;\n'
        f'esac',
        "pgrep": f'echo x >> "{polls}"\n'
        f'n="$(wc -l < "{polls}")"\n'
        f'if [ "{active_polls}" -gt 0 ] && [ "$n" -le "{active_polls}" ]; then\n'
        f'  echo 12345; exit 0\n'
        f'fi\n'
        f'exit 1',
        "kabuto-shell-path": f'echo "{tmp_path}"',
        # 40 vueltas instantáneas equivalen a 80 s reales; después se corta.
        "sleep": f'echo x >> "{tmp_path}/n"\n'
        f'[ "$(wc -l < "{tmp_path}/n")" -lt 40 ] || kill "$PPID"',
    }
    for name, body in stubs.items():
        path = tools / name
        path.write_text(f"#!{bash}\n{body}\n", encoding="utf-8")
        path.chmod(0o755)
    script = tmp_path / "kabuto-guardian.sh"
    shutil.copy(GUARDIAN, script)
    subprocess.run(  # noqa: S603
        [bash, str(script)],
        env=os.environ | {"PATH": f"{tools}:{os.environ['PATH']}"},
        capture_output=True,
        timeout=20,
        check=False,
    )
    return "--user restart" in log.read_text(encoding="utf-8")


def test_a_failed_shell_is_started_again(tmp_path: Path) -> None:
    assert run_guardian(tmp_path, "failed")


def test_a_shell_that_never_started_at_login_is_started(tmp_path: Path) -> None:
    """Si systemd no levantó la unidad al entrar, el guardián la arranca."""
    assert run_guardian(tmp_path, "inactive")


def test_a_shell_stopped_by_the_user_stays_stopped(tmp_path: Path) -> None:
    """Tras verla activa, quedar inactiva por `systemctl --user stop` se respeta."""
    assert not run_guardian(tmp_path, "inactive", active_polls=2)


def _write_tool(tools: Path, bash: str, name: str, body: str) -> None:
    path = tools / name
    path.write_text(f"#!{bash}\n{body}\n", encoding="utf-8")
    path.chmod(0o755)


def _run_guardian_script(
    tmp_path: Path, tools: Path, extra_env: dict[str, str] | None = None
) -> subprocess.CompletedProcess[str]:
    bash = shutil.which("bash")
    assert bash is not None
    script = tmp_path / "kabuto-guardian.sh"
    shutil.copy(GUARDIAN, script)
    env = os.environ | {"PATH": f"{tools}:{os.environ['PATH']}"}
    if extra_env:
        env |= extra_env
    return subprocess.run(  # noqa: S603
        [bash, str(script)],
        env=env,
        capture_output=True,
        timeout=20,
        check=False,
    )


def test_guardian_skips_systemd_show_while_quickshell_pid_is_alive(
    tmp_path: Path,
) -> None:
    """Con el PID vivo no se consulta `systemctl --user show` cada 2 s."""
    bash = shutil.which("bash")
    if bash is None:
        pytest.skip("bash no disponible")
    tools = tmp_path / "bin"
    tools.mkdir()
    systemctl_log = tmp_path / "systemctl.log"
    loops = tmp_path / "loops"
    _write_tool(
        tools,
        bash,
        "systemctl",
        f'printf "%s\\n" "$*" >> "{systemctl_log}"\n'
        'case "$2" in show) echo active ;; cat) exit 0 ;; esac\nexit 0',
    )
    _write_tool(tools, bash, "pgrep", 'printf "12345\\n"\nexit 0')
    _write_tool(
        tools, bash, "kabuto-shell-path", f'printf "%s\\n" "{tmp_path}"'
    )
    _write_tool(
        tools,
        bash,
        "sleep",
        f'echo x >> "{loops}"\n'
        f'n="$(wc -l < "{loops}")"\n'
        f'[ "$n" -lt 10 ] || kill "$PPID"',
    )

    _run_guardian_script(
        tmp_path, tools, {"XDG_RUNTIME_DIR": str(tmp_path / "runtime")}
    )

    assert loops.exists() and len(loops.read_text(encoding="utf-8").splitlines()) >= 10
    calls = (
        systemctl_log.read_text(encoding="utf-8").splitlines()
        if systemctl_log.exists()
        else []
    )
    assert not [line for line in calls if " show " in f" {line} "]


def _pid_alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def _wait_pid_gone(pid: int, timeout: float = 2.0) -> bool:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if not _pid_alive(pid):
            return True
        time.sleep(0.02)
    return not _pid_alive(pid)


def test_guardian_kills_previous_tail_when_the_log_changes(tmp_path: Path) -> None:
    """Al cambiar de log muere el tail anterior y no quedan huérfanos."""
    bash = shutil.which("bash")
    real_sleep = shutil.which("sleep")
    if bash is None or real_sleep is None:
        pytest.skip("bash/sleep no disponibles")
    tools = tmp_path / "bin"
    tools.mkdir()
    runtime = tmp_path / "runtime"
    for pid in (111, 222):
        log_dir = runtime / "quickshell" / "by-pid" / str(pid)
        log_dir.mkdir(parents=True)
        (log_dir / "log.log").write_text("", encoding="utf-8")

    pgrep_count = tmp_path / "pgrep-count"
    tail_log = tmp_path / "tail.log"
    loops = tmp_path / "loops"
    _write_tool(
        tools,
        bash,
        "pgrep",
        f'echo x >> "{pgrep_count}"\n'
        f'n="$(wc -l < "{pgrep_count}")"\n'
        'if [ "$n" -le 2 ]; then echo 111; else echo 222; fi\nexit 0',
    )
    _write_tool(
        tools, bash, "kabuto-shell-path", f'printf "%s\\n" "{tmp_path}"'
    )
    _write_tool(
        tools,
        bash,
        "tail",
        f'printf "%s %s\\n" "$$" "$*" >> "{tail_log}"\n'
        f'exec "{real_sleep}" 300',
    )
    _write_tool(
        tools,
        bash,
        "sleep",
        f'echo x >> "{loops}"\n'
        f'n="$(wc -l < "{loops}")"\n'
        f'[ "$n" -lt 6 ] || kill "$PPID"',
    )
    _write_tool(
        tools,
        bash,
        "systemctl",
        'case "$2" in show) echo active ;; cat) exit 0 ;; esac\nexit 0',
    )

    pids: list[int] = []
    try:
        _run_guardian_script(
            tmp_path, tools, {"XDG_RUNTIME_DIR": str(runtime)}
        )
        records = tail_log.read_text(encoding="utf-8").splitlines()
        assert len(records) == 2, records
        pids = [int(record.split()[0]) for record in records]
        assert "111/log.log" in records[0]
        assert "222/log.log" in records[1]
        assert _wait_pid_gone(pids[0]), f"tail antiguo huérfano: {pids[0]}"
        assert _wait_pid_gone(pids[1]), f"tail final huérfano: {pids[1]}"
    finally:
        if tail_log.exists():
            for record in tail_log.read_text(encoding="utf-8").splitlines():
                try:
                    pids.append(int(record.split()[0]))
                except (ValueError, IndexError):
                    continue
        for pid in set(pids):
            if _pid_alive(pid):
                try:
                    os.kill(pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
