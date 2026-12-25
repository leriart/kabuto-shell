"""El guardián relanza una shell caída, no una que se detuvo a propósito.

También recupera el arranque cuando systemd no llegó a levantar el servicio
al iniciar la sesión (por ejemplo tras un cambio de sesión o una unidad que
quedó inactiva sin haber corrido).
"""

from __future__ import annotations

import os
import shutil
import subprocess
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
