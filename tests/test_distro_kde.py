"""Contrato: la detección de distro cubre todo KDE (incl. inmutables).

Cada fixture es un /etc/os-release mínimo. Se ejecuta distro-detect.sh con
CAPARAZON_OS_RELEASE apuntando a la fixture y se comprueba DISTRO_FAMILY,
DISTRO_MANAGER e DISTRO_IMMUTABLE. También se verifica que packaging/deps.py
y packaging/install-deps.sh no diverjan en el mapa de paquetes.
"""

from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DETECT = REPOSITORY_ROOT / "distro-detect.sh"
sys.path.insert(0, str(REPOSITORY_ROOT / "packaging"))
import deps  # noqa: E402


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
    env["CAPARAZON_OS_RELEASE"] = str(fixture)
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


def test_deps_detect_family_matches_shell() -> None:
    """deps.py y distro-detect.sh deben coincidir en la familia."""
    assert deps.detect_family({"ID": "steamos", "ID_LIKE": "arch"}) == "steamos"
    assert deps.detect_family({"ID": "bazzite", "ID_LIKE": "fedora"}) == "bazzite"
    assert deps.detect_family({"ID": "nixos"}) == "nixos"
    assert deps.detect_family({"ID": "cachyos", "ID_LIKE": "arch"}) == "arch"
    assert deps.detect_family({"ID": "opensuse-tumbleweed"}) == "opensuse"
    assert deps.detect_family({"ID": "void"}) == "void"
    assert deps.detect_family({"ID": "alpine"}) == "alpine"
    assert deps.detect_family({"ID": "gentoo"}) == "gentoo"
    assert deps.detect_family({"ID": "fedora"}) == "fedora"
    assert deps.detect_family({"ID": "ubuntu", "ID_LIKE": "debian"}) == "debian"
    assert deps.detect_family({"ID": "desconocida"}) == "unknown"


def test_shell_and_python_maps_do_not_diverge() -> None:
    """install-deps.sh y deps.py nombran los mismos paquetes por familia."""
    shell = (REPOSITORY_ROOT / "packaging" / "install-deps.sh").read_text(
        encoding="utf-8"
    )
    for command, by_family in deps.PACKAGE_MAP.items():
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
    for family in ("steamos", "bazzite", "nixos"):
        assert deps.package_for("quickshell", family) is None
        assert deps.package_for("matugen", family) is None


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


def test_installed_copy_includes_every_script() -> None:
    """La copia instalada debe traer scripts/ entero (playsound incluido)."""
    contents = (REPOSITORY_ROOT / "install.sh").read_text(encoding="utf-8")
    assert '"$REPO/scripts"' in contents
    assert "playsound.sh" in contents
