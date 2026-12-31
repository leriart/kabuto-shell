"""El lanzador exporta XDG_SESSION_TYPE: sin él las apps Electron no abren.

El servicio de systemd arranca con un entorno mínimo: no hereda ni DISPLAY ni
XDG_SESSION_TYPE del compositor. Las apps que el menú lanza heredan ese
entorno, y Electron, sin XDG_SESSION_TYPE, cae a la plataforma X11 y muere con
"Missing X server or $DISPLAY". Lo mismo pasa con GTK, que avisa "cannot open
display". El lanzador ya resuelve a mano WAYLAND_DISPLAY por el mismo motivo;
aquí le toca el tipo de sesión.

Con XDG_SESSION_TYPE=wayland, Electron elige Wayland y arranca. Y si la
sesión es X11 (KDE), hace falta DISPLAY: sin las dos, tampoco funciona.
"""

from __future__ import annotations

import os
import socket
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LAUNCHER = REPOSITORY_ROOT / "scripts" / "kabuto-shell"


def real_xauthority() -> str | None:
    """La ruta del -auth del Xwayland real de la máquina, si hay."""
    for cl in sorted(Path("/proc").glob("[0-9]*/cmdline")):
        try:
            args = cl.read_bytes().decode("utf-8", "replace").split("\0")
        except OSError:
            continue
        if not any("Xwayland" in a for a in args):
            continue
        for i, a in enumerate(args):
            if a == "-auth" and i + 1 < len(args):
                candidate = Path(args[i + 1])
                if candidate.is_file() and os.access(candidate, os.R_OK):
                    return args[i + 1]
    return None


def stub_systemctl_without_env(bin_dir: Path) -> None:
    """Un systemctl falso que no aporta variables de sesión."""
    systemctl = bin_dir / "systemctl"
    systemctl.write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
    systemctl.chmod(0o755)


def bind_socket(path: Path) -> None:
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(str(path))
    server.close()


def stub_quickshell(tmp_path: Path, output: str) -> Path:
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir(exist_ok=True)
    stub = bin_dir / "quickshell"
    stub.write_text(output, encoding="utf-8")
    stub.chmod(0o755)
    return bin_dir


def launch(tmp_path: Path, runtime: Path, environment: dict[str, str]) -> str:
    result = subprocess.run(
        [str(LAUNCHER)], env=environment, capture_output=True, text=True, check=True
    )
    return result.stdout.strip()


def test_the_launcher_exports_a_wayland_session_type(tmp_path: Path) -> None:
    """Sin tipo de sesión, Electron busca un servidor X y no arranca."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XDG_SESSION_TYPE:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }

    assert launch(tmp_path, runtime, environment) == "wayland"


def test_the_launcher_exports_the_current_desktop(tmp_path: Path) -> None:
    """El escritorio actual también hace falta para detectar la sesión."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XDG_CURRENT_DESKTOP:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }

    assert launch(tmp_path, runtime, environment) == "KDE"


def test_the_launcher_keeps_the_session_type_from_the_environment(
    tmp_path: Path,
) -> None:
    """Si el entorno ya trae el tipo de sesión, no se toca."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XDG_SESSION_TYPE:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "XDG_SESSION_TYPE": "x11",
        "XDG_CURRENT_DESKTOP": "KDE",
    }

    assert launch(tmp_path, runtime, environment) == "x11"


def test_the_launcher_discovers_wayland_with_an_inherited_display(
    tmp_path: Path,
) -> None:
    """Un DISPLAY heredado no debe ocultar Wayland si el socket ya existe."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path,
        '#!/bin/sh\nprintf "%s|%s\\n" "${WAYLAND_DISPLAY:-}" "${QT_QPA_PLATFORM:-}"\n',
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "DISPLAY": ":0",
        "KABUTO_NO_SYSTEMCTL": "1",
    }

    assert launch(tmp_path, runtime, environment) == "wayland-1|wayland"


def test_the_launcher_exports_the_display_of_an_x11_session(tmp_path: Path) -> None:
    """En una sesión X11 hace falta DISPLAY: sin él tampoco hay pantalla."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${DISPLAY:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "XDG_SESSION_TYPE": "x11",
        "XDG_CURRENT_DESKTOP": "KDE",
        "DISPLAY": ":0",
    }

    assert launch(tmp_path, runtime, environment) == ":0"


def test_the_launcher_exports_display_for_wayland_with_xwayland(tmp_path: Path) -> None:
    """En Wayland con Xwayland activo, se exporta DISPLAY=:0 para apps X11."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    # El Xwayland real ya tiene socket en /tmp/.X11-unix/X0; el test corre en
    # la misma máquina así que -S lo detecta. En sandboxes sin X11 (CI, Flatpak
    # runtime) el socket no existe y no hay DISPLAY que exportar: se salta.
    x0 = Path("/tmp/.X11-unix/X0")
    if not x0.exists():
        pytest.skip("sin socket Xwayland real en esta máquina (sandbox/CI)")
    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${DISPLAY:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        # Sin XDG_SESSION_TYPE: el lanzador lo infiere como wayland
        # Sin DISPLAY: debe exportarlo al detectar Xwayland
    }

    assert launch(tmp_path, runtime, environment) == ":0"


def test_the_launcher_exports_xauthority_from_runtime_dir(tmp_path: Path) -> None:
    """Sin XAUTHORITY, exporta el -auth de Xwayland o la cookie más reciente."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    old_auth = runtime / "xauth_old"
    old_auth.write_bytes(b"old-cookie")
    new_auth = runtime / "xauth_new"
    new_auth.write_bytes(b"new-cookie")
    # Asegura orden determinista entre ambas cookies.
    os.utime(old_auth, (1000, 1000))
    os.utime(new_auth, (2000, 2000))

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XAUTHORITY:-}"\n'
    )
    # Sin una respuesta de systemd que ya traiga la variable.
    stub_systemctl_without_env(bin_dir)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "DISPLAY": ":0",
    }

    expected = real_xauthority() or str(new_auth)
    assert launch(tmp_path, runtime, environment) == expected


def test_the_launcher_keeps_existing_xauthority(tmp_path: Path) -> None:
    """Si el entorno ya trae una XAUTHORITY legible, no se sobrescribe."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")
    (runtime / "xauth_other").write_bytes(b"other-cookie")
    held = tmp_path / "custom-xauth"
    held.write_bytes(b"held-cookie")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XAUTHORITY:-}"\n'
    )
    stub_systemctl_without_env(bin_dir)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "DISPLAY": ":0",
        "XAUTHORITY": str(held),
    }

    assert launch(tmp_path, runtime, environment) == str(held)


def test_the_launcher_exports_xauthority_for_x11_apps(tmp_path: Path) -> None:
    """Sin XAUTHORITY, reconstruye la del Xwayland real o el runtime dir.

    Es el escenario de systemd sin herencia de la variable: sin autoridad las
    apps X11 mueren con "Authorization required".
    """
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")
    fake_auth = runtime / "xauth_FAKE"
    fake_auth.write_text("cookie", encoding="utf-8")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XAUTHORITY:-}"\n'
    )
    stub_systemctl_without_env(bin_dir)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "DISPLAY": ":0",
        # Sin XAUTHORITY: debe reconstruirla.
    }

    value = launch(tmp_path, runtime, environment)
    expected = real_xauthority() or str(fake_auth)
    assert value == expected
    assert value and os.access(value, os.R_OK)


@pytest.mark.parametrize("stale_kind", ["missing", "unreadable"])
def test_the_launcher_rebuilds_a_stale_xauthority(
    tmp_path: Path, stale_kind: str
) -> None:
    """Una ruta obsoleta o ilegible se reconstruye en vez de heredarse."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")
    fake_auth = runtime / "xauth_FAKE"
    fake_auth.write_text("cookie", encoding="utf-8")
    stale = tmp_path / "xauth_VIEJO"
    if stale_kind == "unreadable":
        stale.write_text("old-cookie", encoding="utf-8")
        stale.chmod(0)
        if os.access(stale, os.R_OK):
            pytest.skip("como root no se puede simular un archivo ilegible")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XAUTHORITY:-}"\n'
    )
    stub_systemctl_without_env(bin_dir)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "DISPLAY": ":0",
        "XAUTHORITY": str(stale),
    }

    value = launch(tmp_path, runtime, environment)
    expected = real_xauthority() or str(fake_auth)
    assert value == expected
    assert value != str(stale)
    assert os.access(value, os.R_OK)


def test_the_launcher_exports_the_session_bus_address(tmp_path: Path) -> None:
    """Al arrancar en default.target el bus puede no venir en el entorno."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")
    bind_socket(runtime / "bus")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${DBUS_SESSION_BUS_ADDRESS:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }

    assert launch(tmp_path, runtime, environment) == (
        f"unix:path={runtime}/bus"
    )


def test_the_launcher_uses_the_basic_render_loop(tmp_path: Path) -> None:
    """El bucle básico evita el hilo de render por ventana sin perder OpenGL."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${QSG_RENDER_LOOP:-}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }

    assert launch(tmp_path, runtime, environment) == "basic"


def test_the_launcher_allows_opt_in_threaded_render_loop(
    tmp_path: Path,
) -> None:
    """KABUTO_RENDER_LOOP permite probar threaded; lo inválido cae a basic."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${QSG_RENDER_LOOP:-}"\n'
    )
    base = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }
    assert launch(tmp_path, runtime, {**base, "KABUTO_RENDER_LOOP": "threaded"}) == "threaded"
    assert launch(tmp_path, runtime, {**base, "KABUTO_RENDER_LOOP": "inventado"}) == "basic"


def test_the_launcher_caps_the_distance_field_glyph_cache(
    tmp_path: Path,
) -> None:
    """Qt Quick no debe crear una textura de glifos gigante por ventana."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path,
        '#!/bin/sh\nprintf "%s\\n" "${QSG_DISTANCEFIELD_MAX_TEXTURE_SIZE:-}"\n',
    )
    base = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }
    assert launch(tmp_path, runtime, base) == "2048"
    assert launch(
        tmp_path,
        runtime,
        {**base, "QSG_DISTANCEFIELD_MAX_TEXTURE_SIZE": "4096"},
    ) == "4096"
    assert launch(
        tmp_path,
        runtime,
        {**base, "QSG_DISTANCEFIELD_MAX_TEXTURE_SIZE": "inventado"},
    ) == "2048"
    assert launch(
        tmp_path,
        runtime,
        {**base, "QSG_DISTANCEFIELD_MAX_TEXTURE_SIZE": "128"},
    ) == "2048"


def test_the_launcher_caps_the_texture_atlas_per_window(
    tmp_path: Path,
) -> None:
    """La atlas de cada ventana no debe ser 2048×2048 por defecto."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")

    bin_dir = stub_quickshell(
        tmp_path,
        '#!/bin/sh\nprintf "%s|%s|%s|%s\\n" '
        '"${QSG_ATLAS_WIDTH:-}" "${QSG_ATLAS_HEIGHT:-}" '
        '"${QSG_ATLAS_SIZE_LIMIT:-}" '
        '"${QSG_PREFER_FULLSIZE_GLYPHCACHE_TEXTURES:-}"\n',
    )
    base = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
    }
    assert launch(tmp_path, runtime, base) == "1024|1024|512|0"
    assert launch(
        tmp_path,
        runtime,
        {
            **base,
            "QSG_ATLAS_WIDTH": "2048",
            "QSG_ATLAS_HEIGHT": "2048",
            "QSG_ATLAS_SIZE_LIMIT": "1024",
        },
    ) == "2048|2048|1024|0"
    assert launch(
        tmp_path,
        runtime,
        {**base, "QSG_ATLAS_WIDTH": "inventado"},
    ) == "1024|1024|512|0"


def test_the_launcher_recovers_xauthority_from_the_session(tmp_path: Path) -> None:
    """Las apps X11 necesitan XAUTHORITY aunque el servicio no lo herede."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    bind_socket(runtime / "wayland-1")
    session_auth = tmp_path / "xauth sesion"
    session_auth.write_text("cookie", encoding="utf-8")

    bin_dir = stub_quickshell(
        tmp_path, '#!/bin/sh\nprintf "%s\\n" "${XAUTHORITY:-}"\n'
    )
    systemctl = bin_dir / "systemctl"
    systemctl.write_text(
        f'#!/bin/sh\nprintf "%s\\n" "XAUTHORITY={session_auth}"\n',
        encoding="utf-8",
    )
    systemctl.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "WAYLAND_DISPLAY": "wayland-1",
        "DISPLAY": ":0",
    }

    assert launch(tmp_path, runtime, environment) == str(session_auth)


def test_the_launcher_reads_the_session_env_once_while_waiting(
    tmp_path: Path,
) -> None:
    """`wait_for_wayland` consulta systemd una vez y parsea sin `eval`."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    # Socket fuera del patrón wayland-*: obliga a esperar a systemd.
    socket_path = runtime / "sess-socket"
    bind_socket(socket_path)

    session_auth = tmp_path / "xauth con espacio"
    session_auth.write_text("cookie", encoding="utf-8")

    bin_dir = stub_quickshell(
        tmp_path,
        '#!/bin/sh\nprintf "%s|%s\\n" "${WAYLAND_DISPLAY:-}" "${XAUTHORITY:-}"\n',
    )
    calls = tmp_path / "systemctl-calls"
    systemctl = bin_dir / "systemctl"
    systemctl.write_text(
        "#!/bin/sh\n"
        f'printf "x\\n" >> "{calls}"\n'
        'if [ "${1:-}" = "--user" ] && [ "${2:-}" = "show-environment" ]; then\n'
        f"  printf '%s\\n' 'WAYLAND_DISPLAY={socket_path}'\n"
        "  printf '%s\\n' 'DISPLAY=:0'\n"
        f"  printf '%s\\n' 'XAUTHORITY={session_auth}'\n"
        "  printf '%s\\n' 'XDG_SESSION_TYPE=wayland'\n"
        "  printf '%s\\n' 'XDG_CURRENT_DESKTOP=KDE'\n"
        "  printf '%s\\n' 'KDE_SESSION_VERSION=6'\n"
        "  exit 0\n"
        "fi\n"
        "exit 1\n",
        encoding="utf-8",
    )
    systemctl.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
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
    assert result.stdout.strip() == f"{socket_path}|{session_auth}"
    assert calls.read_text(encoding="utf-8").splitlines() == ["x"]


@pytest.mark.parametrize(
    ("key", "value"),
    [
        ("XDG_CURRENT_DESKTOP", "gamescope"),
        ("DESKTOP_SESSION", "GameScope"),
        ("XDG_SESSION_DESKTOP", "SteamOS-GAMESCOPE"),
    ],
)
def test_the_launcher_exits_cleanly_in_gamescope(
    tmp_path: Path, key: str, value: str
) -> None:
    """SteamOS Gaming Mode (gamescope): salir 0 sin lanzar quickshell."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    marker = tmp_path / "quickshell-ran"
    bin_dir = stub_quickshell(
        tmp_path, f'#!/bin/sh\nprintf "ran\\n" >> "{marker}"\n'
    )
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "KABUTO_NO_SYSTEMCTL": "1",
        key: value,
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
    assert "gamescope" in result.stderr


def test_the_launcher_detects_gamescope_from_the_session_environment(
    tmp_path: Path,
) -> None:
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    marker = tmp_path / "quickshell-ran"
    bin_dir = stub_quickshell(
        tmp_path, f'#!/bin/sh\nprintf "ran\\n" >> "{marker}"\n'
    )
    calls = tmp_path / "systemctl-calls"
    systemctl = bin_dir / "systemctl"
    systemctl.write_text(
        "#!/bin/sh\n"
        f'printf "%s\\n" "$*" >> "{calls}"\n'
        'if [ "${1:-}" = "--user" ] && [ "${2:-}" = "show-environment" ]; then\n'
        "  printf '%s\\n' 'XDG_CURRENT_DESKTOP=GameScope'\n"
        "  exit 0\n"
        "fi\n"
        "exit 1\n",
        encoding="utf-8",
    )
    systemctl.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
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
    assert "show-environment" in calls.read_text(encoding="utf-8")


def test_the_launcher_respects_kabuto_no_systemctl(tmp_path: Path) -> None:
    """Con KABUTO_NO_SYSTEMCTL=1 no se consulta el gestor de usuario."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()

    bin_dir = stub_quickshell(tmp_path, "#!/bin/sh\nexit 0\n")
    calls = tmp_path / "systemctl-calls"
    systemctl = bin_dir / "systemctl"
    systemctl.write_text(
        f"#!/bin/sh\nprintf 'x\\n' >> \"{calls}\"\n"
        "printf '%s\\n' 'WAYLAND_DISPLAY=wayland-1'\n",
        encoding="utf-8",
    )
    systemctl.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "KABUTO_NO_SYSTEMCTL": "1",
        "KABUTO_WAYLAND_TIMEOUT": "1",
    }

    result = subprocess.run(  # noqa: S603
        [str(LAUNCHER)],
        env=environment,
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )

    assert result.returncode == 1
    assert not calls.exists()
    assert "no se encontro el socket de Wayland" in result.stderr


def test_the_launcher_retries_session_env_until_systemd_returns_data(
    tmp_path: Path,
) -> None:
    """Un fallo temprano de systemd no debe cachearse como entorno vacío."""
    runtime = tmp_path / "runtime"
    runtime.mkdir()
    socket_path = runtime / "sess-socket"
    bind_socket(socket_path)
    session_auth = tmp_path / "xauth con espacio"
    session_auth.write_text("cookie", encoding="utf-8")

    bin_dir = stub_quickshell(
        tmp_path,
        '#!/bin/sh\nprintf "%s|%s\\n" "${WAYLAND_DISPLAY:-}" "${XAUTHORITY:-}"\n',
    )
    calls = tmp_path / "systemctl-calls"
    systemctl = bin_dir / "systemctl"
    systemctl.write_text(
        "#!/bin/sh\n"
        f'printf "x\\n" >> "{calls}"\n'
        'if [ "${1:-}" = "--user" ] && [ "${2:-}" = "show-environment" ]; then\n'
        f'  if [ "$(wc -l < "{calls}")" -lt 2 ]; then exit 1; fi\n'
        f"  printf '%s\\n' 'WAYLAND_DISPLAY={socket_path}'\n"
        "  printf '%s\\n' 'DISPLAY=:0'\n"
        f"  printf '%s\\n' 'XAUTHORITY={session_auth}'\n"
        "  printf '%s\\n' 'XDG_SESSION_TYPE=wayland'\n"
        "  printf '%s\\n' 'XDG_CURRENT_DESKTOP=KDE'\n"
        "  printf '%s\\n' 'KDE_SESSION_VERSION=6'\n"
        "  exit 0\n"
        "fi\n"
        "exit 1\n",
        encoding="utf-8",
    )
    systemctl.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(runtime),
        "KABUTO_WAYLAND_TIMEOUT": "5",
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
    assert result.stdout.strip() == f"{socket_path}|{session_auth}"
    assert len(calls.read_text(encoding="utf-8").splitlines()) >= 2
