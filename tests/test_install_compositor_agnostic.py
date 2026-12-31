"""Contrato: install.sh instala Kabuto Shell sólo sobre KDE Plasma 6 Wayland.

Comprueba el preflight de sesión, el backend Go instalado (sin Python), el
servicio de usuario, los atajos de KDE y que no se copian restos de niri.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import shared_backend_dir

try:  # El motor falso del contrato del tema vive en otro test del mismo dir.
    from test_theme_install_contract import make_fake_engine
except ImportError:  # pragma: no cover - si pytest no inserta tests/ en sys.path
    make_fake_engine = None

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
INSTALLER = REPOSITORY_ROOT / "install.sh"
AUTOSTART_TEMPLATE = (
    REPOSITORY_ROOT / "integration" / "autostart" / "kabuto.desktop.in"
)


def isolated_environment(
    tmp_path: Path, *, desktop: str, compositor: str = "kde"
) -> dict[str, str]:
    home = tmp_path / "home"
    home.mkdir(exist_ok=True)
    # Igual que en test_theme_install_contract: stubs deterministas para las
    # dependencias de tema ausentes en el sandbox (kreadconfig6), para que
    # require_*_dependencies no aborte la instalación aislada.
    fake_bin = tmp_path / "fake-host-deps"
    fake_bin.mkdir(parents=True, exist_ok=True)
    for name in ("kreadconfig6", "matugen", "inotifywait", "flock"):
        if shutil.which(name) is None:
            stub = fake_bin / name
            stub.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
            stub.chmod(0o755)
    return {
        "HOME": str(home),
        "PATH": f"{fake_bin}{os.pathsep}{os.environ.get('PATH', '/usr/bin:/bin')}",
        "XDG_CONFIG_HOME": str(home / ".config"),
        "XDG_DATA_HOME": str(home / ".local" / "share"),
        "XDG_CACHE_HOME": str(home / ".cache"),
        "XDG_RUNTIME_DIR": str(tmp_path / "runtime"),
        "XDG_CURRENT_DESKTOP": desktop,
        "KABUTO_COMPOSITOR": compositor,
        "GIT_TERMINAL_PROMPT": "0",
        # El instalador no debe tocar el gestor de paquetes en las pruebas:
        # ensure_dependencies solo avisa de lo que falta.
        "KABUTO_SKIP_DEPS": "1",
        # Si el instalador intentase clonar el motor, fallaría aquí de forma
        # local en vez de tocar la red.
        "ACCENT_THEME_REPO": str(tmp_path / "engine-fake"),
        "KABUTO_BACKEND_BIN": str(shared_backend_dir()),
    }


def run_installer(
    environ: dict[str, str],
    *,
    action: str = "instalar",
    answers: str = "",
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [str(INSTALLER), action],
        input=answers,
        capture_output=True,
        text=True,
        env=environ,
        timeout=300,
        check=False,
    )


def test_the_autostart_entry_is_not_restricted_to_kde() -> None:
    contents = AUTOSTART_TEMPLATE.read_text(encoding="utf-8")
    assert "OnlyShowIn=KDE" not in contents


def test_the_installer_refuses_a_non_plasma_session(tmp_path: Path) -> None:
    if shutil.which("bash") is None:
        pytest.skip("bash no disponible")
    environ = isolated_environment(tmp_path, desktop="niri", compositor="niri")

    result = run_installer(environ)

    assert result.returncode != 0
    assert "KDE Plasma 6" in result.stderr
    assert not (
        tmp_path / "home" / ".config" / "quickshell" / "kabuto" / "shell.qml"
    ).exists()


def test_the_installer_installs_the_go_backend_on_plasma(tmp_path: Path) -> None:
    if shutil.which("bash") is None:
        pytest.skip("bash no disponible")
    engine_factory = make_fake_engine
    assert engine_factory is not None, "falta el motor falso del contrato del tema"
    engine = engine_factory(tmp_path)
    environ = isolated_environment(tmp_path, desktop="KDE")
    environ["ACCENT_THEME_REPO"] = str(engine)

    result = run_installer(environ)

    assert result.returncode == 0, result.stderr
    home = tmp_path / "home"
    shell_dir = home / ".config" / "quickshell" / "kabuto"
    bin_dir = home / ".local" / "bin"
    assert (shell_dir / "shell.qml").is_file()
    # El backend mínimo en Go queda en ~/.local/bin.
    for name in (
        "kabuto-wm",
        "kabuto-desktops-daemon",
        "kabuto",
        "kabuto-kde-theme",
        "kabuto-state",
        "kabuto-wallpaper",
        "kabuto-kde-wallpaper",
        "kabuto-deps",
    ):
        assert (bin_dir / name).is_file(), name
        assert os.access(bin_dir / name, os.X_OK), name
    # No quedan scripts Python del backend anterior.
    assert not (bin_dir / "kabuto-wm.py").exists()
    assert not (bin_dir / "kabuto-desktops-daemon.py").exists()
    assert not (shell_dir / "scripts" / "wallpaper.py").exists()
    assert (bin_dir / "kabuto-shell-ipc").is_file()
    # En Plasma el atajo global sigue siendo el de KDE y no se copia niri.
    shortcuts = (home / ".config" / "kglobalshortcutsrc").read_text(encoding="utf-8")
    assert "[services][net.local.kabuto-menu.desktop]" in shortcuts
    assert "_launch=Meta" in shortcuts
    desktop = (
        home
        / ".local"
        / "share"
        / "applications"
        / "net.local.kabuto-menu.desktop"
    )
    assert desktop.is_file()
    assert (
        f"Exec={bin_dir / 'kabuto-shell-ipc'} menu toggle"
        in desktop.read_text(encoding="utf-8")
    )
    assert not (home / ".config" / "niri").exists()
    unit = (
        home / ".config" / "systemd" / "user" / "kabuto-shell.service"
    ).read_text(encoding="utf-8")
    assert "OnlyShowIn=KDE" not in unit
    assert "Type=exec" in unit
    # Plantillas propias del tema de apps (sincronizadas por kabuto-kde-theme).
    target = home / ".config" / "kabuto" / "app-theme"
    assert (target / "templates" / "gtk3-colors.css.tmpl").is_file()
    assert (target / "templates.d" / "kabuto-app-gtk3.toml").is_file()
    # accent-theme sólo registra las paletas de la shell, no Kvantum/GTK.
    descriptors = home / ".config" / "accent-theme" / "templates.d"
    assert (descriptors / "kabuto-shell.toml").is_file()
    assert not (descriptors / "kabuto-kvantum-config.toml").exists()
    assert not (descriptors / "kabuto-kvantum-svg.toml").exists()


def test_the_installed_service_points_to_an_executable_launcher(tmp_path: Path) -> None:
    """El ExecStart debe existir y ser ejecutable.

    Si el lanzador no está, systemd responde 203/EXEC, el servicio entra en
    bucle de reinicios y acaba bloqueado ("attempted too often").
    """
    if shutil.which("bash") is None:
        pytest.skip("bash no disponible")
    engine_factory = make_fake_engine
    assert engine_factory is not None
    engine = engine_factory(tmp_path)
    environ = isolated_environment(tmp_path, desktop="KDE")
    environ["ACCENT_THEME_REPO"] = str(engine)

    result = run_installer(environ, action="instalar")

    assert result.returncode == 0, result.stderr
    home = tmp_path / "home"
    unit = home / ".config" / "systemd" / "user" / "kabuto-shell.service"
    text = unit.read_text(encoding="utf-8")
    match = re.search(r"^ExecStart=(.+)$", text, re.MULTILINE)
    assert match is not None, "la unidad no tiene ExecStart"
    launcher = Path(match.group(1).strip())
    assert launcher.is_file(), f"el lanzador no existe: {launcher}"
    assert os.access(launcher, os.X_OK), f"el lanzador no es ejecutable: {launcher}"


def test_the_installer_warns_about_missing_ddcutil_without_blocking() -> None:
    """ddcutil es opcional: avisa del brillo DDC/CI y sugiere el paquete."""
    contents = INSTALLER.read_text(encoding="utf-8")
    start = contents.index("require_brightness_dependencies() {")
    function = contents[start:contents.index("\n}\n", start) + 3]

    assert "command -v ddcutil" in function
    assert "warn " in function
    assert "_pkg_for ddcutil" in function
    assert "install_hint" in function
    assert "PikaOS" not in function
    assert "exit 1" not in function
    branch = contents[contents.index("    instalar)"):]
    assert "require_runtime" in branch
    assert "require_brightness_dependencies" in branch
    assert branch.index("require_runtime") < branch.index(
        "require_brightness_dependencies"
    )


def test_the_installer_clears_the_blocked_service_state() -> None:
    """Un servicio que fallo en bucle queda bloqueado: el instalador lo limpia."""
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "reset-failed kabuto-shell.service" in contents


def test_install_binary_replaces_atomically() -> None:
    """Un binario en uso no debe desaparecer entre rm e install."""
    contents = INSTALLER.read_text(encoding="utf-8")
    function = contents[
        contents.index("install_binary() {"):contents.index("install_bridge() {")
    ]

    assert 'rm -f "$dest"' not in function
    assert "mktemp" in function
    assert "mv -f" in function
    assert "install -m755" in function
