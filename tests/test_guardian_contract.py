"""El guardián reinicia la shell si Quickshell pierde el contexto gráfico.

Tras un `Graphics device lost` el proceso sigue vivo pero el scene graph se
reconstruye a medias: la barra se queda sin su cristal y sólo quedan los
iconos flotando. systemd no reinicia nada porque el proceso no muere, así
que un vigilante lee el log de Quickshell y reinicia el servicio.
"""

from __future__ import annotations

import subprocess
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
GUARDIAN = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-guardian.sh"
GUARDIAN_UNIT = (
    REPOSITORY_ROOT / "integration" / "systemd" / "kabuto-guardian.service.in"
)
INSTALL = REPOSITORY_ROOT / "install.sh"


def test_the_guardian_watches_for_the_lost_context_message() -> None:
    contents = GUARDIAN.read_text(encoding="utf-8")

    assert "Graphics device lost" in contents
    assert "systemctl --user restart" in contents
    assert "gamescope" in contents
    assert contents.index("guardian_in_gamescope") < contents.index(
        "systemctl --user restart"
    )


def _guardian_fake_bin(tmp_path: Path) -> tuple[Path, Path, Path]:
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    calls = tmp_path / "calls.log"
    quickshell_marker = tmp_path / "quickshell-ran"

    def write(name: str, body: str) -> None:
        path = bin_dir / name
        path.write_text(body, encoding="utf-8")
        path.chmod(0o755)

    write(
        "systemctl",
        "#!/bin/sh\n"
        f'printf "%s\\n" "$*" >> "{calls}"\n'
        'if [ "${1:-}" = "--user" ] && [ "${2:-}" = "show-environment" ]; then\n'
        "  printf '%s\\n' 'XDG_CURRENT_DESKTOP=gamescope'\n"
        "  exit 0\n"
        "fi\n"
        "exit 0\n",
    )
    write(
        "pgrep",
        "#!/bin/sh\n"
        f'printf "pgrep %s\\n" "$*" >> "{calls}"\n'
        "exit 1\n",
    )
    write(
        "quickshell",
        "#!/bin/sh\n"
        f'printf "ran\\n" >> "{quickshell_marker}"\n'
        "exit 0\n",
    )
    write(
        "kabuto-shell-path",
        "#!/bin/sh\n"
        f'printf "helper\\n" >> "{calls}"\n'
        "exit 1\n",
    )
    return bin_dir, calls, quickshell_marker


def test_the_guardian_exits_cleanly_in_a_gamescope_session(tmp_path: Path) -> None:
    bin_dir, calls, quickshell_marker = _guardian_fake_bin(tmp_path)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(tmp_path),
        "XDG_CURRENT_DESKTOP": "GameScope",
    }

    result = subprocess.run(  # noqa: S603
        [str(GUARDIAN)],
        env=environment,
        capture_output=True,
        text=True,
        timeout=5,
        check=False,
    )

    assert result.returncode == 0, result.stderr
    assert not quickshell_marker.exists()
    assert not calls.exists() or "restart" not in calls.read_text(encoding="utf-8")


def test_the_guardian_detects_gamescope_from_the_session_environment(
    tmp_path: Path,
) -> None:
    bin_dir, calls, quickshell_marker = _guardian_fake_bin(tmp_path)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(tmp_path),
    }

    result = subprocess.run(  # noqa: S603
        [str(GUARDIAN)],
        env=environment,
        capture_output=True,
        text=True,
        timeout=5,
        check=False,
    )

    assert result.returncode == 0, result.stderr
    assert not quickshell_marker.exists()
    logged = calls.read_text(encoding="utf-8") if calls.exists() else ""
    assert "show-environment" in logged
    assert "restart" not in logged


def test_the_guardian_follows_the_live_quickshell_log() -> None:
    """Cada arranque crea un `by-id` nuevo: el log se resuelve por PID."""
    contents = GUARDIAN.read_text(encoding="utf-8")

    assert "quickshell/by-pid" in contents
    assert "pgrep" in contents
    assert "log.log" in contents
    assert "tail -F" in contents
    assert "while true" in contents


def test_the_guardian_is_executable() -> None:
    assert GUARDIAN.stat().st_mode & 0o111


def test_the_guardian_service_runs_the_script_in_the_session() -> None:
    contents = GUARDIAN_UNIT.read_text(encoding="utf-8")

    assert "ExecStart=@BIN_DIR@/kabuto-guardian.sh" in contents
    assert "Restart=on-failure" in contents
    assert "WantedBy=default.target graphical-session.target" in contents
    # El servicio systemd no depende de que Plasma active el target gráfico.
    assert "After=graphical-session.target" not in contents


def test_the_guardian_finds_its_helper_with_a_minimal_path() -> None:
    """Instalado como service, PATH incluye ~/.local/bin; también busca junto
    a sí mismo sin exigir la extensión .sh del repo."""
    contents = GUARDIAN.read_text(encoding="utf-8")

    assert '"$SELF/kabuto-shell-path"' in contents
    assert '"$SELF/kabuto-shell-path.sh"' in contents
    assert "KABUTO_GUARDIAN_LOCK" in contents


def test_the_installer_registers_and_removes_the_guardian() -> None:
    contents = INSTALL.read_text(encoding="utf-8")

    assert "integration/bin/kabuto-guardian.sh" in contents
    assert "integration/systemd/kabuto-guardian.service.in" in contents
    assert "install_guardian_service" in contents
    assert 'install_guardian_service' in contents
    assert "kabuto-guardian.service" in contents
    assert '"$BIN_DIR/kabuto-guardian.sh"' in contents
    # Retira el autostart XDG antiguo para no duplicar el guardián.
    assert 'rm -f "$AUTOSTART_DIR/kabuto-guardian.desktop"' in contents
