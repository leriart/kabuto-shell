"""Contrato: la detección de distro cubre todo KDE (incl. inmutables).

Cada fixture es un /etc/os-release mínimo. Se ejecuta distro-detect.sh con
KABUTO_OS_RELEASE apuntando a la fixture y se comprueba DISTRO_FAMILY,
DISTRO_MANAGER e DISTRO_IMMUTABLE. También se verifica que el binario Go
kabuto-deps y packaging/install-deps.sh no diverjan en el mapa de paquetes.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend import backend_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DETECT = REPOSITORY_ROOT / "distro-detect.sh"
CURL_INSTALLER = REPOSITORY_ROOT / "install-curl.sh"
DEPS_BIN = backend_binary("kabuto-deps")


def deps_json() -> dict[str, object]:
    result = subprocess.run(
        [str(DEPS_BIN), "json"],
        capture_output=True,
        text=True,
        timeout=30,
        check=True,
    )
    return json.loads(result.stdout)


def deps_detect_family(tmp_path: Path, os_release: dict[str, str]) -> str:
    fixture = tmp_path / "deps-os-release"
    lines = []
    for key, value in os_release.items():
        if " " in value:
            lines.append(f'{key}="{value}"')
        else:
            lines.append(f"{key}={value}")
    fixture.write_text("\n".join(lines) + "\n", encoding="utf-8")
    result = subprocess.run(
        [str(DEPS_BIN), "detect-family", "--os-release", str(fixture)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return result.stdout.strip()


def run_detect(tmp_path: Path, os_release: str) -> dict[str, str]:
    fixture = tmp_path / "os-release"
    fixture.write_text(os_release, encoding="utf-8")
    script = (
        f'source "{DETECT}"\n'
        "detect_distro\n"
        'printf "FAMILY=%s\\nMANAGER=%s\\nIMMUTABLE=%s\\nID=%s\\n" '
        '"$DISTRO_FAMILY" "$DISTRO_MANAGER" "$DISTRO_IMMUTABLE" "$DISTRO_ID"\n'
    )
    env = dict(os.environ)
    env["KABUTO_OS_RELEASE"] = str(fixture)
    # Sin rpm-ostree en el PATH del test: la inmutabilidad debe salir del
    # propio os-release (ID exacto), no del entorno de la máquina de CI.
    env["PATH"] = "/usr/bin:/bin"
    result = subprocess.run(  # noqa: S603
        ["bash", "-c", script],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    values: dict[str, str] = {}
    for line in result.stdout.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            values[key.strip()] = value.strip()
    return values


CASES = [
    # (nombre, os-release, familia, manager, inmutable)
    (
        "kubuntu",
        'NAME="Kubuntu"\nID=ubuntu\nID_LIKE=debian\nVERSION_ID="26.10"\n',
        "debian",
        "apt",
        "0",
    ),
    (
        "debian-testing",
        'NAME="Debian GNU/Linux"\nID=debian\nVERSION_ID="13"\n',
        "debian",
        "apt",
        "0",
    ),
    (
        "arch",
        'NAME="Arch Linux"\nID=arch\nVERSION_ID=rolling\n',
        "arch",
        "pacman",
        "0",
    ),
    (
        "cachyos",
        'NAME="CachyOS"\nID=cachyos\nID_LIKE=arch\n',
        "arch",
        "pacman",
        "0",
    ),
    (
        "endeavouros",
        'NAME="EndeavourOS"\nID=endeavouros\nID_LIKE=arch\n',
        "arch",
        "pacman",
        "0",
    ),
    (
        "fedora-kde",
        'NAME="Fedora Linux"\nID=fedora\nVERSION_ID=44\n',
        "fedora",
        "dnf",
        "0",
    ),
    (
        "nobara",
        'NAME="Nobara Linux"\nID=nobara\nID_LIKE=fedora\n',
        "fedora",
        "dnf",
        "0",
    ),
    (
        "opensuse-tumbleweed",
        'NAME="openSUSE Tumbleweed"\nID=opensuse-tumbleweed\nID_LIKE="opensuse suse"\n',
        "opensuse",
        "zypper",
        "0",
    ),
    (
        "gentoo",
        'NAME="Gentoo"\nID=gentoo\n',
        "gentoo",
        "emerge",
        "0",
    ),
    (
        "void",
        'NAME="Void Linux"\nID=void\n',
        "void",
        "xbps",
        "0",
    ),
    (
        "alpine",
        'NAME="Alpine Linux"\nID=alpine\nVERSION_ID=3.21.0\n',
        "alpine",
        "apk",
        "0",
    ),
    (
        "steamos",
        'NAME="SteamOS"\nID=steamos\nID_LIKE=arch\n',
        "steamos",
        "pacman",
        "1",
    ),
    (
        "bazzite",
        'NAME="Bazzite"\nID=bazzite\nID_LIKE=fedora\n',
        "bazzite",
        "brew",
        "1",
    ),
    (
        "nixos",
        'NAME="NixOS"\nID=nixos\n',
        "nixos",
        "none",
        "1",
    ),
    (
        "kubuntu-mayus",
        'NAME="Kubuntu"\nID=Ubuntu\nID_LIKE=Debian\n',
        "debian",
        "apt",
        "0",
    ),
]


@pytest.mark.parametrize(
    ("name", "os_release", "family", "manager", "immutable"),
    CASES,
    ids=[c[0] for c in CASES],
)
def test_distro_detection(
    tmp_path: Path,
    name: str,
    os_release: str,
    family: str,
    manager: str,
    immutable: str,
) -> None:
    values = run_detect(tmp_path, os_release)
    assert values["FAMILY"] == family, name
    assert values["MANAGER"] == manager, name
    assert values["IMMUTABLE"] == immutable, name


def test_deps_detect_family_matches_shell(tmp_path: Path) -> None:
    """kabuto-deps y distro-detect.sh deben coincidir en la familia."""
    cases = [
        ({"ID": "steamos", "ID_LIKE": "arch"}, "steamos"),
        ({"ID": "bazzite", "ID_LIKE": "fedora"}, "bazzite"),
        ({"ID": "nixos"}, "nixos"),
        ({"ID": "cachyos", "ID_LIKE": "arch"}, "arch"),
        ({"ID": "opensuse-tumbleweed"}, "opensuse"),
        ({"ID": "void"}, "void"),
        ({"ID": "alpine"}, "alpine"),
        ({"ID": "gentoo"}, "gentoo"),
        ({"ID": "fedora"}, "fedora"),
        ({"ID": "ubuntu", "ID_LIKE": "debian"}, "debian"),
        ({"ID": "desconocida"}, "unknown"),
    ]
    for index, (release, expected) in enumerate(cases):
        expected_dir = tmp_path / str(index)
        expected_dir.mkdir()
        assert deps_detect_family(expected_dir, release) == expected, release


def test_shell_and_go_maps_do_not_diverge() -> None:
    """install-deps.sh y kabuto-deps nombran los mismos paquetes por familia."""
    shell = (REPOSITORY_ROOT / "packaging" / "install-deps.sh").read_text(
        encoding="utf-8"
    )
    package_map = deps_json()["package_map"]
    assert isinstance(package_map, dict)
    for command, by_family in package_map.items():
        assert isinstance(by_family, dict)
        # La clave del comando aparece en el shell (en _pkg_for o DEPS_*).
        assert command in shell, command
        for family, package in by_family.items():
            if package is None:
                continue
            # Cada nombre de paquete del mapa debe estar en el shell, salvo
            # variantes de ruta (gentoo category/name) que el shell escribe
            # igual. Si falta, es divergencia real.
            assert package in shell, f"{command}@{family}={package} no está en install-deps.sh"


def test_immutable_families_have_no_system_packages() -> None:
    """En inmutables, quickshell/matugen no deben mapearse a paquete del sistema."""
    package_map = deps_json()["package_map"]
    assert isinstance(package_map, dict)
    for family in ("steamos", "bazzite", "nixos"):
        for command in ("quickshell", "matugen"):
            by_family = package_map[command]
            assert isinstance(by_family, dict)
            assert by_family[family] is None
            result = subprocess.run(
                [str(DEPS_BIN), "package", command, family],
                capture_output=True,
                text=True,
                timeout=30,
                check=False,
            )
            assert result.returncode == 0
            assert result.stdout.strip() == ""


def test_installer_uses_user_bootstrap_for_immutable() -> None:
    contents = (REPOSITORY_ROOT / "packaging" / "install-deps.sh").read_text(
        encoding="utf-8"
    )
    assert "user-bootstrap.sh" in contents
    assert "user_bootstrap" in contents
    assert "steamos-bootstrap" not in contents


def test_curl_installer_handles_no_git_and_immutable() -> None:
    contents = (REPOSITORY_ROOT / "install-curl.sh").read_text(encoding="utf-8")
    assert "tarball" in contents.lower()
    assert "bazzite" in contents.lower()
    assert "/dev/tty" in contents
    assert "GIT_TERMINAL_PROMPT" in contents

    # stdin sólo se redirige a la terminal al lanzar install.sh; hacerlo
    # antes corta el script que bash está leyendo desde la tubería de curl.
    assert "exec 0</dev/tty" not in contents
    assert 'exec bash ./install.sh "$@" </dev/tty' in contents
    assert "exec bash ./install.sh \"$@\"" in contents


def test_installed_copy_includes_every_script() -> None:
    """La copia instalada debe traer scripts/ entero (playsound incluido)."""
    contents = (REPOSITORY_ROOT / "install.sh").read_text(encoding="utf-8")
    assert '"$REPO/scripts"' in contents
    assert "playsound.sh" in contents

@pytest.mark.parametrize(
    ("name", "os_release", "family"),
    [
        (case[0], case[1], case[2])
        for case in CASES
    ],
    ids=[case[0] for case in CASES],
)
def test_curl_installer_detects_each_distro(
    tmp_path: Path, name: str, os_release: str, family: str
) -> None:
    fixture = tmp_path / "os-release"
    fixture.write_text(os_release, encoding="utf-8")
    env = dict(os.environ)
    env["KABUTO_OS_RELEASE"] = str(fixture)
    env["KABUTO_DETECT_ONLY"] = "1"
    result = subprocess.run(
        ["sh", str(CURL_INSTALLER)],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == family, name


def _curl_installer_env(
    tmp_path: Path, dest: str | Path
) -> tuple[dict[str, str], Path, Path, Path]:
    """Entorno aislado con HOME falso y un git que simula clon/pull."""
    home = tmp_path / "home"
    home.mkdir()
    (home / "no-tocar.txt").write_text("home", encoding="utf-8")
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    git_log = tmp_path / "git.log"
    install_log = tmp_path / "install.log"
    git = bin_dir / "git"
    git.write_text(
        "#!/bin/sh\n"
        f'printf "%s\\n" "$*" >> "{git_log}"\n'
        'if [ "${1:-}" = "clone" ]; then\n'
        '  dest=""\n'
        '  for arg in "$@"; do dest="$arg"; done\n'
        '  mkdir -p "$dest/.git"\n'
        '  printf "%s\\n" "// shell" > "$dest/shell.qml"\n'
        '  cat > "$dest/install.sh" <<\'INSTALL_EOF\'\n'
        "#!/bin/sh\n"
        'printf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\n'
        "exit 0\n"
        "INSTALL_EOF\n"
        '  chmod 755 "$dest/install.sh"\n'
        "fi\n"
        "exit 0\n",
        encoding="utf-8",
    )
    git.chmod(0o755)
    os_release = tmp_path / "os-release"
    os_release.write_text(
        'NAME="Test"\nID=debian\nVERSION_ID="12"\n', encoding="utf-8"
    )
    env = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(home),
        "KABUTO_HOME": str(dest),
        "KABUTO_OS_RELEASE": str(os_release),
        "KABUTO_REPO_URL": "https://example.invalid/kabuto-shell.git",
        "KABUTO_TEST_INSTALL_LOG": str(install_log),
        "GIT_LOG": str(git_log),
    }
    return env, home, git_log, install_log


def _run_install_curl(env: dict[str, str]) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        ["sh", str(CURL_INSTALLER)],
        env=env,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )


def test_curl_installer_refuses_to_overwrite_an_unrelated_directory(
    tmp_path: Path,
) -> None:
    """Un KABUTO_HOME mal puesto no debe borrar una carpeta ajena."""
    dest = tmp_path / "mis-cosas"
    dest.mkdir()
    (dest / "importante.txt").write_text("no borrar", encoding="utf-8")
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)

    result = _run_install_curl(env)

    assert result.returncode != 0
    assert "KABUTO_FORCE_CLONE=1" in result.stderr
    assert (dest / "importante.txt").read_text(encoding="utf-8") == "no borrar"
    assert (home / "no-tocar.txt").is_file()
    assert not git_log.exists()
    assert not install_log.exists()


def test_curl_installer_force_clone_replaces_an_unrelated_directory(
    tmp_path: Path,
) -> None:
    dest = tmp_path / "mis-cosas"
    dest.mkdir()
    (dest / "importante.txt").write_text("no borrar", encoding="utf-8")
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    env["KABUTO_FORCE_CLONE"] = "1"

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    assert not (dest / "importante.txt").exists()
    assert (dest / "shell.qml").is_file()
    assert "clone" in git_log.read_text(encoding="utf-8")
    assert install_log.is_file()
    assert (home / "no-tocar.txt").is_file()


@pytest.mark.parametrize("force", [None, "1"])
def test_curl_installer_never_overwrites_root_or_home(
    tmp_path: Path, force: str | None
) -> None:
    """Ni KABUTO_FORCE_CLONE autoriza borrar / o el directorio personal."""
    env, home, git_log, install_log = _curl_installer_env(tmp_path, "/")
    if force is not None:
        env["KABUTO_FORCE_CLONE"] = force

    for candidate in ("/", str(home), f"{home}/"):
        env["KABUTO_HOME"] = candidate
        result = _run_install_curl(env)
        assert result.returncode != 0, candidate
        assert "KABUTO_HOME no puede ser" in result.stderr
        assert (home / "no-tocar.txt").read_text(encoding="utf-8") == "home"
        assert not git_log.exists()
        assert not install_log.exists()


@pytest.mark.parametrize("empty_dir", [False, True])
def test_curl_installer_clones_into_missing_or_empty_destination(
    tmp_path: Path, empty_dir: bool
) -> None:
    dest = tmp_path / "kabuto-dest"
    if empty_dir:
        dest.mkdir()
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    assert (dest / "shell.qml").is_file()
    assert "clone" in git_log.read_text(encoding="utf-8")
    assert "install" in install_log.read_text(encoding="utf-8")
    assert (home / "no-tocar.txt").is_file()


def test_curl_installer_updates_an_existing_kabuto_checkout(tmp_path: Path) -> None:
    dest = tmp_path / "kabuto"
    (dest / ".git").mkdir(parents=True)
    (dest / "shell.qml").write_text("// shell\n", encoding="utf-8")
    install = dest / "install.sh"
    install.write_text(
        '#!/bin/sh\nprintf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\nexit 0\n',
        encoding="utf-8",
    )
    install.chmod(0o755)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    calls = git_log.read_text(encoding="utf-8").splitlines()
    assert any(" pull " in f" {call} " for call in calls), calls
    assert not any(call.startswith("clone") for call in calls), calls
    assert "install" in install_log.read_text(encoding="utf-8")
    assert (home / "no-tocar.txt").is_file()


def test_curl_installer_reuses_an_existing_non_git_copy(tmp_path: Path) -> None:
    dest = tmp_path / "kabuto"
    dest.mkdir()
    (dest / "shell.qml").write_text("// shell\n", encoding="utf-8")
    install = dest / "install.sh"
    install.write_text(
        '#!/bin/sh\nprintf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\nexit 0\n',
        encoding="utf-8",
    )
    install.chmod(0o755)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    assert not git_log.exists()
    assert "install" in install_log.read_text(encoding="utf-8")
    assert (home / "no-tocar.txt").is_file()


def test_curl_installer_tarball_path_refuses_unrelated_directory(
    tmp_path: Path,
) -> None:
    """Sin git, el tarball tampoco borra una carpeta que no es Kabuto."""
    dest = tmp_path / "carpeta-ajena"
    dest.mkdir()
    (dest / "importante.txt").write_text("no borrar", encoding="utf-8")
    home = tmp_path / "home"
    home.mkdir()
    tools = tmp_path / "tools"
    tools.mkdir()
    # PATH mínimo sin git, con las utilidades que usa la detección y el guard.
    for name in ("sed", "head", "tr", "readlink", "ls"):
        source = shutil.which(name)
        assert source is not None
        (tools / name).symlink_to(source)
    curl_called = tmp_path / "curl-called"
    curl = tools / "curl"
    curl.write_text(f"#!/bin/sh\ntouch '{curl_called}'\nexit 1\n", encoding="utf-8")
    curl.chmod(0o755)
    os_release = tmp_path / "os-release"
    os_release.write_text('NAME="Test"\nID=debian\nVERSION_ID="12"\n', encoding="utf-8")
    env = {
        "PATH": str(tools),
        "HOME": str(home),
        "KABUTO_HOME": str(dest),
        "KABUTO_OS_RELEASE": str(os_release),
    }

    result = subprocess.run(  # noqa: S603
        ["/bin/sh", str(CURL_INSTALLER)],
        env=env,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )

    assert result.returncode != 0
    assert "KABUTO_FORCE_CLONE=1" in result.stderr
    assert (dest / "importante.txt").read_text(encoding="utf-8") == "no borrar"
    assert not curl_called.exists()
