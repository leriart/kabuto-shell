"""Contrato del servicio de usuario que arranca la shell.

El arranque ya no es un ``.desktop`` de autostart: lo lleva un servicio de
systemd, así una actualización del repo no puede dejar la shell a medias.
"""

from __future__ import annotations

import subprocess
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
UNIT_TEMPLATE = (
    REPOSITORY_ROOT / "integration" / "systemd" / "kabuto-shell.service.in"
)
INSTALLER = REPOSITORY_ROOT / "install.sh"
LAUNCHER = REPOSITORY_ROOT / "scripts" / "kabuto-shell"


def test_the_unit_template_is_a_user_service() -> None:
    contents = UNIT_TEMPLATE.read_text(encoding="utf-8")

    assert "[Unit]" in contents
    assert "[Service]" in contents
    assert "[Install]" in contents
    assert "Type=exec" in contents
    assert "ExecStart=@SHELL_LAUNCHER@" in contents
    assert "Restart=on-failure" in contents
    install = contents[contents.index("[Install]"):]
    # default.target siempre se inicia con la sesión de systemd; en
    # SteamOS/Plasma graphical-session.target no siempre se activa.
    assert "WantedBy=default.target graphical-session.target" in install
    # El lanzador espera a Wayland: no debe quedar bloqueado por After= si el
    # target gráfico nunca arranca.
    assert "After=graphical-session.target" not in contents
    assert "PartOf=graphical-session.target" in contents
    assert "StartLimitBurst=5" in contents


def test_the_installer_has_a_default_target_fallback_link() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "default.target.wants" in contents
    assert 'ln -sfn "$unit_path"' in contents


def test_the_installer_respects_no_systemctl_and_escapes_update_conf() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "systemctl_user_enabled()" in contents
    assert "KABUTO_NO_SYSTEMCTL" in contents
    assert "if systemctl_user_enabled; then" in contents
    assert "json_escape()" in contents
    assert 'mktemp "${UPDATE_CONF}.XXXXXX"' in contents


def test_the_unit_carries_the_qt_platform_theme() -> None:
    contents = UNIT_TEMPLATE.read_text(encoding="utf-8")

    assert "QT_QPA_PLATFORMTHEME=kde" in contents


def test_the_installer_writes_the_unit_and_enables_it() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "kabuto-shell.service" in contents
    assert "systemctl --user enable --now kabuto-shell.service" in contents
    assert "systemctl --user daemon-reload" in contents
    assert 'install_shell_service "$ACTIVE_SHELL_DIR"' in contents


def test_the_installer_drops_the_autostart_desktop() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert 'rm -f "$AUTOSTART_DIR/kabuto.desktop"' in contents
    assert "app-kabuto@autostart.service" in contents


def test_the_installer_copies_the_systemd_templates_to_the_shell() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert 'cp -R "$REPO/integration/systemd" "$SHELL_DIR/integration/systemd"' in contents


def test_the_installer_stops_writing_the_autostart_desktop() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert '> "$AUTOSTART_DIR/kabuto.desktop"' not in contents


def test_the_installer_removes_the_legacy_runtime_escape_dropin() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "remove_legacy_runtime_dropin()" in contents
    assert "10-runtime-escape.conf" in contents
    install_fn = contents[contents.index("install_shell_service() {"):]
    assert "remove_legacy_runtime_dropin" in install_fn


def test_the_launcher_stays_in_the_foreground_under_systemd() -> None:
    contents = LAUNCHER.read_text(encoding="utf-8")

    assert "INVOCATION_ID" in contents
    # El lanzamiento pasa por la variable de runtime resuelta...
    assert '"$shell_dir" -d' in contents
    assert "$runtime_bin" in contents
    # ...y con Kani NO es exec directo: si muere al instante, el lanzador
    # relanza con Quickshell C++ (escape) en vez de dejar la sesión sin shell.
    assert "launch_shell" in contents
    assert "probando escape con Quickshell C++" in contents
    assert "KABUTO_NO_KANI_FALLBACK" in contents
    # ...cuyo motor por defecto es quickshell del sistema; Kani queda como
    # opt-in con KABUTO_RUNTIME=kani en su prefijo propio.
    assert 'runtime_name="${KABUTO_RUNTIME:-quickshell}"' in contents
    assert "opt/kabuto-kani/bin/qs" in contents


def test_the_launcher_does_not_start_quickshell_in_gamescope(
    tmp_path: Path,
) -> None:
    """En SteamOS Gaming Mode (gamescope) no hay que lanzar la shell."""
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    marker = tmp_path / "quickshell-ran"
    quickshell = bin_dir / "quickshell"
    quickshell.write_text(
        f'#!/bin/sh\nprintf "%s\\n" "$*" >> "{marker}"\n', encoding="utf-8"
    )
    quickshell.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_CURRENT_DESKTOP": "gamescope",
        "KABUTO_NO_SYSTEMCTL": "1",
    }

    result = subprocess.run(  # noqa: S603
        [str(LAUNCHER)],
        env=environment,
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )

    assert result.returncode == 0, result.stderr
    assert not marker.exists()
    assert "gamescope" in LAUNCHER.read_text(encoding="utf-8")
