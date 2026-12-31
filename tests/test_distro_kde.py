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
import tarfile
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
    (
        "ubuntu-26-10",
        'NAME="Ubuntu"\nID=ubuntu\nID_LIKE=debian\nVERSION_ID="26.10"\n'
        'VERSION_CODENAME=stonking\nUBUNTU_CODENAME=stonking\n',
        "debian",
        "apt",
        "0",
    ),
    (
        "linux-mint-23",
        'NAME="Linux Mint"\nID=linuxmint\nID_LIKE="ubuntu debian"\n'
        'VERSION_ID="23"\nVERSION_CODENAME=wilma\nUBUNTU_CODENAME=resolute\n',
        "debian",
        "apt",
        "0",
    ),
    (
        "lmde",
        'NAME="LMDE"\nID=lmde\nID_LIKE=debian\nVERSION_ID="7"\n',
        "debian",
        "apt",
        "0",
    ),
    (
        "fedora-kinoite",
        'NAME="Fedora Linux 44 (Kinoite)"\nID=kinoite\nID_LIKE="fedora"\n',
        "fedora",
        "rpm-ostree",
        "1",
    ),
    (
        "bazzite-deck",
        'NAME="Bazzite"\nID=bazzite\nID_LIKE="fedora"\nVERSION_ID=44\n',
        "bazzite",
        "brew",
        "1",
    ),
    (
        "chimeraos",
        'NAME="ChimeraOS"\nID=chimeraos\nID_LIKE=arch\n',
        "arch",
        "pacman",
        "1",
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


def test_distro_detection_reads_codenames_for_mint_and_ubuntu(tmp_path: Path) -> None:
    fixture = tmp_path / "os-release"
    fixture.write_text(
        'NAME="Linux Mint"\nID=linuxmint\nID_LIKE="ubuntu debian"\n'
        'VERSION_CODENAME=wilma\nUBUNTU_CODENAME=Resolute\n',
        encoding="utf-8",
    )
    env = dict(os.environ)
    env["KABUTO_OS_RELEASE"] = str(fixture)
    env["PATH"] = "/usr/bin:/bin"
    script = (
        f'source "{DETECT}"\n'
        "detect_distro\n"
        'printf "CODENAME=%s\\nUBUNTU=%s\\n" '
        '"$DISTRO_CODENAME" "$DISTRO_UBUNTU_CODENAME"\n'
    )
    result = subprocess.run(
        ["bash", "-c", script], capture_output=True, text=True, env=env,
        timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    values = dict(
        line.split("=", 1) for line in result.stdout.splitlines() if "=" in line
    )
    assert values == {"CODENAME": "wilma", "UBUNTU": "resolute"}


def test_ensure_repo_uses_ubuntu_codename_and_skips_trixie_obs(
    tmp_path: Path,
) -> None:
    log = tmp_path / "repo.log"
    script = (
        f'source "{REPOSITORY_ROOT / "packaging" / "install-deps.sh"}"\n'
        "_have_priv() { return 0; }\n"
        "_ensure_apt_repo_tools() { return 0; }\n"
        "_repo_url_ok() { printf 'URL:%s\\n' \"$1\" >> \"$KABUTO_TEST_LOG\"; return 0; }\n"
        "_priv() { printf 'PRIV:%s\\n' \"$*\" >> \"$KABUTO_TEST_LOG\"; "
        "if [ \"${1:-}\" = \"tee\" ]; then cat >/dev/null; fi; return 0; }\n"
        "curl() { printf 'KEY\\n'; }\n"
        "gpg() { cat; }\n"
        "DISTRO_FAMILY=debian\n"
        "DISTRO_ID=linuxmint\n"
        "DISTRO_ID_LIKE='ubuntu debian'\n"
        "DISTRO_CODENAME=wilma\n"
        "DISTRO_UBUNTU_CODENAME=resolute\n"
        "DISTRO_VERSION_ID=23\n"
        "ensure_repo\n"
        'printf "mint=%s\\n" "$?"\n'
        "DISTRO_ID=debian\n"
        "DISTRO_ID_LIKE=debian\n"
        "DISTRO_CODENAME=trixie\n"
        "DISTRO_UBUNTU_CODENAME=''\n"
        "DISTRO_VERSION_ID=13\n"
        "ensure_repo || printf 'trixie=%s\\n' \"$?\"\n"
    )
    env = dict(os.environ)
    env["KABUTO_TEST_LOG"] = str(log)
    # ensure_repo() corta antes si quickshell y matugen están en el PATH;
    # el sandbox los trae de ~/.local/bin del host y enmascararía la rama
    # PPA/trixie que este test ejercita. Se filtra ese directorio.
    path_dirs = [
        entry
        for entry in env.get("PATH", "").split(os.pathsep)
        if entry != str(Path.home() / ".local" / "bin")
    ]
    env["PATH"] = os.pathsep.join(path_dirs) or "/usr/bin:/bin"
    result = subprocess.run(
        ["bash", "-c", script], capture_output=True, text=True, env=env,
        timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    assert "mint=0" in result.stdout
    assert "trixie=1" in result.stdout
    contents = log.read_text(encoding="utf-8")
    assert "URL:https://ppa.launchpadcontent.net/duxlabs/dux-repo/ubuntu/dists/resolute/Release" in contents
    assert "PRIV:tee /etc/apt/sources.list.d/duxlabs-dux-repo.list" in contents
    # No se añadió nada del OBS incompatible de Debian Testing en trixie.
    assert "Debian_Testing" not in contents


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


def test_distro_detect_exposes_id_like_for_ubuntu_derivatives(
    tmp_path: Path,
) -> None:
    fixture = tmp_path / "os-release"
    fixture.write_text(
        'NAME="Linux Mint"\nID=linuxmint\nID_LIKE="ubuntu debian"\n',
        encoding="utf-8",
    )
    script = (
        f'source "{DETECT}"\n'
        "detect_distro\n"
        'printf "%s\\n" "$DISTRO_ID_LIKE"\n'
    )
    env = dict(os.environ)
    env["KABUTO_OS_RELEASE"] = str(fixture)
    env["PATH"] = "/usr/bin:/bin"
    result = subprocess.run(
        ["bash", "-c", script],
        capture_output=True,
        text=True,
        env=env,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "ubuntu debian"


def test_install_deps_restricts_ubuntu_ppa_to_ubuntu_like() -> None:
    contents = (
        REPOSITORY_ROOT / "packaging" / "install-deps.sh"
    ).read_text(encoding="utf-8")
    assert "duxlabs/dux-repo" in contents
    assert "UBUNTU_CODENAME" in contents
    assert "_install_duxlabs_ppa" in contents
    assert '_install_duxlabs_ppa "$suite"' in contents
    assert 'if [ "${DISTRO_ID:-}" = "ubuntu" ] || [ "${DISTRO_ID:-}" = "neon" ]; then' in contents
    assert '*" ubuntu "*) is_ubuntu=1 ;;' in contents
    # La suite se comprueba contra Launchpad antes de añadir el PPA; evita
    # romper apt en Mint 22/noble o Ubuntu sin paquetes publicados.
    assert "dists/$suite/Release" in contents
    assert "keyserver.ubuntu.com" in contents
    assert "6354D7C7146C2DD8F98892895ABFA2A5F21E824E" in contents


def test_install_deps_gates_debian_obs_by_qt_compatible_suite() -> None:
    contents = (
        REPOSITORY_ROOT / "packaging" / "install-deps.sh"
    ).read_text(encoding="utf-8")
    assert "Debian_Testing" in contents
    assert "Debian_Unstable" in contents
    assert 'trixie|13|bookworm|12' in contents
    assert "OBS de Dux Labs necesita Qt 6.11" in contents
    # En Debian 13 no se publica un OBS incompatible con Qt 6.8.
    trixie = contents.split("trixie|13|bookworm|12", 1)[1].split(";;", 1)[0]
    assert "Debian_Testing" not in trixie
    assert "return 1" in trixie


def test_user_bootstrap_installs_build_deps_and_qml_modules() -> None:
    contents = (
        REPOSITORY_ROOT / "packaging" / "user-bootstrap.sh"
    ).read_text(encoding="utf-8")
    assert "user_install_quickshell_build_deps" in contents
    assert "user_system_mutable" in contents
    assert "instalo cabeceras de compilación en el sistema" in contents
    assert "-DINSTALL_QMLDIR=\"$USER_QML_DIR\"" in contents
    assert "-DCRASH_HANDLER=OFF" in contents
    assert "-DSERVICE_PAM=OFF" in contents
    assert "-DSERVICE_POLKIT=OFF" in contents
    assert "QML_IMPORT_PATH" in contents
    assert "USER_QS_PREFIX" in contents
    assert "qt6-declarative-private-dev" in contents
    assert "libpipewire-0.3-dev" in contents
    # Ubuntu 24.04/Mint 22 tienen Qt 6.4 y Quickshell exige >= 6.6.
    assert "Quickshell 0.3.2 necesita Qt >= 6.6" in contents
    assert "Ubuntu 24.04/Mint 22" in contents
    # NixOS usa perfil de usuario en lugar de intentar compilar en /.nix-store.
    assert "user_nixos_install" in contents
    assert "nix profile add nixpkgs#quickshell" in contents
    # matugen conserva fallback de cargo para musl/arquitecturas sin tarball.
    assert "user_matugen_cargo" in contents
    assert "cargo install matugen" in contents


def test_ddcutil_is_optional_and_mapped_on_arch() -> None:
    """ddcutil es opcional (brillo DDC/CI) y tiene paquete en Arch."""
    payload = deps_json()
    optional = payload["optional"]
    assert isinstance(optional, list)
    assert "ddcutil" in optional
    package_map = payload["package_map"]
    assert isinstance(package_map, dict)
    ddcutil = package_map["ddcutil"]
    assert isinstance(ddcutil, dict)
    assert ddcutil["arch"] == "ddcutil"


def test_package_map_uses_qml_imports_on_opensuse_and_nil_when_unpackaged() -> None:
    package_map = deps_json()["package_map"]
    for command in (
        "qml6-module-qtquick-effects",
        "qml6-module-qtquick-layouts",
        "qml6-module-qtquick-shapes",
    ):
        assert package_map[command]["opensuse"] == "qt6-declarative-imports"
    assert package_map["qml6-module-qtmultimedia"]["opensuse"] == (
        "qt6-multimedia-imports"
    )
    for family in ("opensuse", "alpine", "steamos", "bazzite", "nixos"):
        assert package_map["quickshell"][family] is None
        assert package_map["matugen"][family] is None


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


def _make_git_checkout(dest: Path) -> None:
    (dest / ".git").mkdir(parents=True)
    (dest / "shell.qml").write_text("// vieja\n", encoding="utf-8")
    install = dest / "install.sh"
    install.write_text(
        '#!/bin/sh\nprintf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\nexit 0\n',
        encoding="utf-8",
    )
    install.chmod(0o755)


def _write_fake_git(tmp_path: Path, body: str) -> None:
    git = tmp_path / "bin" / "git"
    git.write_text("#!/bin/sh\n" + body, encoding="utf-8")
    git.chmod(0o755)


def test_curl_installer_refuses_a_dirty_checkout_instead_of_using_stale_code(
    tmp_path: Path,
) -> None:
    """Con cambios locales sin commit no se sigue con la copia vieja en silencio.

    La clase de fallo que esto evita: el pull fallaba, el instalador avisaba y
    seguía ejecutando el install.sh viejo, dejando el runtime desactualizado.
    """
    dest = tmp_path / "kabuto"
    _make_git_checkout(dest)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    _write_fake_git(
        tmp_path,
        f'printf "%s\\n" "$*" >> "{git_log}"\n'
        'case "$*" in *"status --porcelain"*) printf " M shell.qml\\n" ;; esac\n'
        "exit 0\n",
    )

    result = _run_install_curl(env)

    assert result.returncode != 0
    assert "cambios locales" in result.stderr
    assert not install_log.exists()
    assert (dest / "shell.qml").read_text(encoding="utf-8") == "// vieja\n"
    calls = git_log.read_text(encoding="utf-8").splitlines()
    assert not any(" pull " in f" {call} " for call in calls), calls


def test_curl_installer_aligns_a_diverged_checkout_to_the_requested_branch(
    tmp_path: Path,
) -> None:
    """Si pull --ff-only falla con árbol limpio, fetch + reset a la rama pedida."""
    dest = tmp_path / "kabuto"
    _make_git_checkout(dest)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    env["KABUTO_BRANCH"] = "dev"
    _write_fake_git(
        tmp_path,
        f'printf "%s\\n" "$*" >> "{git_log}"\n'
        'case "$*" in\n'
        '  *"status --porcelain"*) exit 0 ;;\n'
        '  *"rev-parse --abbrev-ref HEAD"*) printf "main\\n"; exit 0 ;;\n'
        '  *"pull --ff-only"*) exit 1 ;;\n'
        '  *"fetch "*) exit 0 ;;\n'
        '  *"checkout "*) exit 0 ;;\n'
        '  *"reset --hard"*) exit 0 ;;\n'
        "esac\n"
        "exit 0\n",
    )

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    calls = git_log.read_text(encoding="utf-8")
    assert " fetch " in f" {calls} " or " fetch " in calls
    assert "reset --hard" in calls
    assert "install" in install_log.read_text(encoding="utf-8")


def test_curl_installer_refuses_to_discard_local_commits_in_a_foreign_copy(
    tmp_path: Path,
) -> None:
    """Una copia git ajena con commits locales divergidos no se resetea sola."""
    dest = tmp_path / "kabuto"
    _make_git_checkout(dest)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    _write_fake_git(
        tmp_path,
        f'printf "%s\\n" "$*" >> "{git_log}"\n'
        'case "$*" in\n'
        '  *"status --porcelain"*) exit 0 ;;\n'
        '  *"rev-parse --abbrev-ref HEAD"*) printf "main\\n"; exit 0 ;;\n'
        '  *"pull --ff-only"*) exit 1 ;;\n'
        '  *"fetch "*) exit 0 ;;\n'
        '  *"merge-base --is-ancestor"*) exit 1 ;;\n'
        '  *"reset --hard"*) exit 0 ;;\n'
        "esac\n"
        "exit 0\n",
    )

    result = _run_install_curl(env)

    assert result.returncode != 0
    assert "commits locales" in result.stderr
    assert not install_log.exists()
    calls = git_log.read_text(encoding="utf-8")
    assert "reset --hard" not in calls


def _make_tarball(tmp_path: Path) -> Path:
    src = tmp_path / "tarball-src" / "kabuto-shell-main"
    src.mkdir(parents=True)
    (src / "shell.qml").write_text("// nueva\n", encoding="utf-8")
    install = src / "install.sh"
    install.write_text(
        '#!/bin/sh\nprintf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\nexit 0\n',
        encoding="utf-8",
    )
    install.chmod(0o755)
    tarball = tmp_path / "repo.tar.gz"
    with tarfile.open(tarball, "w:gz") as archive:
        archive.add(src, arcname="kabuto-shell-main")
    return tarball


def _write_fake_curl(tmp_path: Path, fail: bool, tarball: Path | None = None) -> None:
    curl = tmp_path / "bin" / "curl"
    if fail:
        curl.write_text("#!/bin/sh\nexit 1\n", encoding="utf-8")
    else:
        assert tarball is not None
        curl.write_text(
            "#!/bin/sh\n"
            'out=""\n'
            'while [ "$#" -gt 0 ]; do\n'
            '  if [ "$1" = "-o" ]; then shift; out="$1"; fi\n'
            "  shift\n"
            "done\n"
            '[ -n "$out" ] || exit 1\n'
            f'cp "{tarball}" "$out"\n',
            encoding="utf-8",
        )
    curl.chmod(0o755)


def _make_marked_tarball_copy(dest: Path) -> None:
    dest.mkdir(parents=True)
    (dest / "shell.qml").write_text("// vieja\n", encoding="utf-8")
    install = dest / "install.sh"
    install.write_text(
        '#!/bin/sh\nprintf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\nexit 0\n',
        encoding="utf-8",
    )
    install.chmod(0o755)
    (dest / ".kabuto-curl-install").write_text("tarball\n", encoding="utf-8")


def test_curl_installer_refreshes_a_tarball_copy_marked_by_the_installer(
    tmp_path: Path,
) -> None:
    """Una copia tarball (sin git) ya instalada se actualiza en la siguiente pasada."""
    dest = tmp_path / "kabuto"
    _make_marked_tarball_copy(dest)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    tarball = _make_tarball(tmp_path)
    _write_fake_curl(tmp_path, fail=False, tarball=tarball)
    env["KABUTO_TARBALL_URL"] = "https://example.invalid/repo.tar.gz"

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    assert (dest / "shell.qml").read_text(encoding="utf-8") == "// nueva\n"
    assert (dest / ".kabuto-curl-install").is_file()
    assert "install" in install_log.read_text(encoding="utf-8")
    assert not git_log.exists()


def test_curl_installer_keeps_the_local_copy_when_tarball_refresh_fails(
    tmp_path: Path,
) -> None:
    """Sin red, una copia tarball marcada sigue siendo utilizable y se avisa."""
    dest = tmp_path / "kabuto"
    _make_marked_tarball_copy(dest)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    _write_fake_curl(tmp_path, fail=True)
    env["KABUTO_TARBALL_URL"] = "https://example.invalid/repo.tar.gz"

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    assert "copia local" in result.stderr
    assert (dest / "shell.qml").read_text(encoding="utf-8") == "// vieja\n"
    assert "install" in install_log.read_text(encoding="utf-8")


def test_curl_installer_force_clone_refreshes_a_non_git_copy(tmp_path: Path) -> None:
    """KABUTO_FORCE_CLONE=1 reemplaza una copia sin git por una instalación nueva."""
    dest = tmp_path / "kabuto"
    dest.mkdir()
    (dest / "shell.qml").write_text("// vieja\n", encoding="utf-8")
    install = dest / "install.sh"
    install.write_text(
        '#!/bin/sh\nprintf "install\\n" >> "$KABUTO_TEST_INSTALL_LOG"\nexit 0\n',
        encoding="utf-8",
    )
    install.chmod(0o755)
    env, home, git_log, install_log = _curl_installer_env(tmp_path, dest)
    env["KABUTO_FORCE_CLONE"] = "1"

    result = _run_install_curl(env)

    assert result.returncode == 0, result.stderr
    assert "clone" in git_log.read_text(encoding="utf-8")
    assert (dest / "shell.qml").read_text(encoding="utf-8") == "// shell\n"
    assert "install" in install_log.read_text(encoding="utf-8")


def test_curl_installer_ensure_bash_covers_system_package_managers() -> None:
    contents = CURL_INSTALLER.read_text(encoding="utf-8")
    block = contents[contents.index("ensure_bash()"):contents.index(
        "# --- Delegar en el instalador normal")]
    for manager in ("apk", "apt-get", "pacman", "dnf", "zypper",
                    "emerge", "xbps-install"):
        assert manager in block, manager
    assert "no hay sudo/doas" in block
    # En sistemas inmutables (SteamOS, Bazzite, NixOS) no se toca el gestor.
    for immutable in ("steamos)", "bazzite)", "nixos)"):
        assert immutable not in block, immutable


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


def test_shell_and_go_package_map_match_per_family() -> None:
    """Cada familia (salvo NixOS, sin gestor imperativo) resuelve el mismo paquete."""
    package_map = deps_json()["package_map"]
    commands = list(package_map)
    families = (
        "debian", "arch", "fedora", "opensuse", "gentoo", "void",
        "alpine", "steamos", "bazzite", "nixos",
    )
    script = f'''
source "{REPOSITORY_ROOT / "packaging" / "install-deps.sh"}"
for cmd in "$@"; do
  for fam in {' '.join(families)}; do
    DISTRO_FAMILY="$fam"
    printf '%s\\t%s\\t%s\\n' "$cmd" "$fam" "$(_pkg_for "$cmd")"
  done
done
'''
    result = subprocess.run(
        ["bash", "-c", script, "bash", *commands],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    shell_map: dict[tuple[str, str], str] = {}
    for line in result.stdout.splitlines():
        if not line:
            continue
        cmd, family, package = line.split("\t")
        shell_map[(cmd, family)] = package
    for cmd in commands:
        for family in families:
            if family == "nixos":
                continue
            expected = package_map[cmd].get(family) or ""
            assert shell_map[(cmd, family)] == expected, (cmd, family)
    assert package_map["qdbus6"]["opensuse"] == "qt6-tools-qdbus"
    for command in (
        "qml6-module-qtquick-effects",
        "qml6-module-qtquick-layouts",
        "qml6-module-qtquick-shapes",
    ):
        assert package_map[command]["fedora"] == "qt6-qtdeclarative"
