"""El guardián sondea cada 2 s al arrancar/cambiar y cada 10 s en reposo.

La detección de `Graphics device lost` va por el tail del log (inmediata),
no por este sondeo: bajar a 10 s con la misma shell estable sólo reduce
forks (pgrep/sleep) y no empeora la recuperación. El conteo de ausencias
sigue siendo por sondeos (missing_limit=3), no por segundos.
"""

from __future__ import annotations

import os
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
GUARDIAN = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-guardian.sh"


def _write_tool(tools: Path, bash: str, name: str, body: str) -> None:
    path = tools / name
    path.write_text(f"#!{bash}\n{body}\n", encoding="utf-8")
    path.chmod(0o755)


def test_guardian_uses_adaptive_polling_without_changing_recovery() -> None:
    contents = GUARDIAN.read_text(encoding="utf-8")

    # Intervalos: 2 s al inicio/cambio y 10 s con shell estable.
    assert "sleep 2" in contents
    assert "sleep 10" in contents
    # La rama lenta exige mismo pid, mismo log y shell ya vista activa.
    assert '"$pid" = "$prev_pid"' in contents
    assert '"$log" = "$current_log"' in contents
    assert '"$seen_active" = "1"' in contents
    # Sin cambios de recuperación: mismo límite por sondeos y mismo tail.
    assert "missing_limit=3" in contents
    assert "tail -F -n 0" in contents
    assert "Graphics device lost" in contents
    assert "systemctl --user restart" in contents
    # Sin tail/subshell huérfanos: la parada sigue esperándolos.
    assert "wait \"$tail_pid\"" in contents
    assert "wait \"$reader_pid\"" in contents


def test_guardian_polls_slowly_only_when_the_shell_is_stable(
    tmp_path: Path,
) -> None:
    """Con el mismo PID y log, los sondeos estables duermen 10 s."""
    bash = shutil.which("bash")
    if bash is None:
        pytest.skip("bash no disponible")
    tools = tmp_path / "bin"
    tools.mkdir()
    runtime = tmp_path / "runtime"
    log_dir = runtime / "quickshell" / "by-pid" / "4242"
    log_dir.mkdir(parents=True)
    (log_dir / "log.log").write_text("", encoding="utf-8")

    sleeps = tmp_path / "sleeps.log"
    _write_tool(
        tools,
        bash,
        "systemctl",
        'case "$2" in show) echo active ;; cat) exit 0 ;; esac\nexit 0',
    )
    _write_tool(tools, bash, "pgrep", 'printf "4242\\n"\nexit 0')
    _write_tool(
        tools, bash, "kabuto-shell-path", f'printf "%s\\n" "{tmp_path}"'
    )
    _write_tool(
        tools,
        bash,
        "sleep",
        f'printf "%s\\n" "$1" >> "{sleeps}"\n'
        f'n="$(wc -l < "{sleeps}")"\n'
        f'[ "$n" -lt 6 ] || kill "$PPID"',
    )

    script = tmp_path / "kabuto-guardian.sh"
    shutil.copy(GUARDIAN, script)
    subprocess.run(  # noqa: S603
        [bash, str(script)],
        env=os.environ
        | {
            "PATH": f"{tools}:{os.environ['PATH']}",
            "XDG_RUNTIME_DIR": str(runtime),
        },
        capture_output=True,
        timeout=20,
        check=False,
    )

    args = sleeps.read_text(encoding="utf-8").splitlines()
    assert args, "el guardián no llegó a dormir"
    # Primer sondeo rápido (arranque) y después reposo de 10 s.
    assert args[0] == "2", args
    assert args[1:] and all(arg == "10" for arg in args[1:]), args
