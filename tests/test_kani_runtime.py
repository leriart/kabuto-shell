"""Contratos del runtime de Kabuto (quickshell por defecto, Kani opt-in).

Por ahora el lanzador y el IPC usan el quickshell C++ del sistema como motor
por defecto; Kani (https://github.com/leriart/kani) queda como opt-in con
KABUTO_RUNTIME=kani. Kani se consume por release publicado, se instala en su
prefijo propio (opt/kabuto-kani), nunca pisa el `qs`/`quickshell` del sistema
y desaparece del prefijo al desinstalar Kabuto. Estos tests fijan:

- que user-bootstrap descarga el bundle del release de Kani en GitHub
  (URL canónica), con orden TARBALL > dist/ > release > compilación desde
  checkout, sha256 verificado y sin pisar el symlink histórico
  qs -> quickshell,
- que scripts/build-kani.sh ya no referencia el árbol vendorizado y
  resuelve el checkout externo (KANI_REPO_DIR o rutas de checkout),
- que runtime/README no dice "vendorizado",
- que el lanzador y el IPC usan quickshell por defecto y Kani sólo con
  KABUTO_RUNTIME=kani desde su prefijo propio (stubs por PATH),
- que, con una instancia viva, el IPC habla con el runtime real de ese proceso
  (también si el lanzador cayó a Quickshell tras fallar Kani) para que Meta
  abra el menú,
- que install.sh desinstalar borra el prefijo de Kani junto con la shell.

Los contratos de fuente de Kani viven en su propio repo; aquí sólo se fija
el consumo externo (release, checkout opcional y prefijo propio).
"""

from __future__ import annotations

import os
import re
import signal
import subprocess
import time
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LAUNCHER = REPOSITORY_ROOT / "scripts" / "kabuto-shell"
IPC = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-shell-ipc.sh"
BOOTSTRAP = REPOSITORY_ROOT / "packaging" / "user-bootstrap.sh"
BUILD_KANI = REPOSITORY_ROOT / "scripts" / "build-kani.sh"
RUNTIME_README = REPOSITORY_ROOT / "runtime" / "README.md"


def test_the_launcher_defaults_to_quickshell_with_kani_opt_in() -> None:
    contents = LAUNCHER.read_text(encoding="utf-8")
    # El motor por defecto es quickshell C++; Kani sigue disponible como opt-in.
    assert 'runtime_name="${KABUTO_RUNTIME:-quickshell}"' in contents
    assert "opt/kabuto-kani/bin/qs" in contents
    assert '"$shell_dir" -d' in contents
    assert "KABUTO_RUNTIME" in contents
    assert "KABUTO_RUNTIME=kani" in contents or "kani)" in contents
    # El anti-duplicado acepta ambos binarios, sin relajar los bordes.
    patterns = re.findall(r'pgrep[^\n]*-f[^\n]*', contents)
    joined = "\n".join(patterns)
    assert "(quickshell|qs|kani)" in joined


def test_the_ipc_resolver_uses_quickshell_by_default_and_kani_from_its_prefix() -> None:
    contents = IPC.read_text(encoding="utf-8")
    assert "KABUTO_RUNTIME" in contents
    assert "KABUTO_RUNTIME_BIN" in contents
    assert 'runtime_name="${KABUTO_RUNTIME:-quickshell}"' in contents
    assert "kani|qs-rs|qsrs" in contents
    assert "opt/kabuto-kani/bin/qs" in contents
    # El fallback honesto a quickshell existe; jamas se resuelve un `kani`/`qs`
    # suelto del PATH.
    assert 'command -v quickshell' in contents
    assert "command -v kani" not in contents
    assert "command -v qs " not in contents


def test_the_bootstrap_installs_the_published_kani_bundle() -> None:
    contents = BOOTSTRAP.read_text(encoding="utf-8")
    assert "user_qs_rs()" in contents
    assert "USER_QSRS_PREFIX" in contents
    assert "opt/kabuto-kani" in contents
    assert "sha256" in contents
    assert "KABUTO_KANI_TARBALL" in contents
    assert "scripts/build-kani.sh" in contents
    assert "KABUTO_QSRS_VERSION" in contents
    # El bundle sale del release publicado de Kani (proyecto aparte en
    # github.com/leriart/kani), nunca del upstream snowarch sin parches.
    assert "github.com/snowarch/kani" not in contents
    # El symlink histórico qs -> quickshell C++ no se pisa: Kani jamas se
    # instala como `qs` en el PATH, solo en su prefijo propio.
    assert 'ln -sf quickshell "$USER_BIN/qs"' in contents
    # El bootstrap mantiene Kani como opcional; quickshell es el defecto.
    assert 'KABUTO_RUNTIME:-quickshell' in contents


def test_the_bootstrap_downloads_the_kani_release_from_github() -> None:
    """Orden de origen: TARBALL > dist/ > release de GitHub > fuente.

    La URL canónica del release debe estar presente y ser sobreescribible
    con KABUTO_KANI_URL; la descarga va a un temporal con curl/wget y el
    sha256 se verifica (KABUTO_KANI_SHA256 o .sha256 hermano del release).
    Sin red, aviso claro y fallback a quickshell como hasta ahora.
    """
    contents = BOOTSTRAP.read_text(encoding="utf-8")
    # URL canónica presente (base + versión/arquitectura) y override.
    assert "https://github.com/leriart/kani/releases/download" in contents
    assert "KABUTO_KANI_URL" in contents
    assert "KABUTO_KANI_SHA256" in contents
    assert "curl" in contents and "wget" in contents
    # El orden queda fijado por el texto dentro de user_qs_rs(): primero el
    # tarball local, luego dist/, luego la descarga del release y por último
    # la compilación desde checkout.
    func = contents[contents.index("user_qs_rs()"):]
    tarball_at = func.index('tarball="${KABUTO_KANI_TARBALL:-}"')
    dist_at = func.index("/dist/kani-${QSRS_VERSION}-${arch}.tar.gz")
    release_at = func.index("KABUTO_KANI_URL")
    source_at = func.index("KANI_REPO_DIR")
    assert tarball_at < dist_at < release_at < source_at
    # La compilación ya no sale del árbol vendorizado de este repo.
    assert "runtime/kani" not in contents
    # Descarga a temporal propio, nunca sobre el prefijo del sistema.
    assert "mktemp -d" in contents


def test_the_bootstrap_updates_kani_when_the_pinned_version_differs() -> None:
    """Un prefijo con Kani viejo no puede quedarse como «presente».

    El pin de Kani sube con Kabuto (0.1.29 trae las máscaras táctiles
    reaplicadas a escala); si user_qs_rs salía al ver bin/qs sin mirar la
    versión, el runtime se quedaba atrás y el toque del notch y de los
    capturadores dejaba de funcionar. Debe leer la versión instalada y
    reinstalar el bundle cuando no coincide con QSRS_VERSION.
    """
    contents = BOOTSTRAP.read_text(encoding="utf-8")
    assert "kani_installed_version()" in contents
    func = contents[contents.index("user_qs_rs()"):]
    assert 'installed="$(kani_installed_version)"' in func
    assert '[ "$installed" = "$QSRS_VERSION" ]' in func
    assert "actualizando $USER_QSRS_PREFIX" in func
    # El reemplazo conserva el prefijo anterior y lo restaura si falla.
    assert 'prev="${USER_QSRS_PREFIX}-prev"' in func
    assert 'mv "$prev" "$USER_QSRS_PREFIX"' in func
    assert 'rm -rf "$prev"' in func
    # La lectura de versión entiende SOURCES y el binario (grep -a).
    helper = contents[
        contents.index("kani_installed_version()"):contents.index("user_qs_rs()")
    ]
    assert "SOURCES" in helper
    assert "sed -n 's/^kani " in helper
    assert "grep -a -o" in helper


def test_kani_installed_version_reads_sources_and_binary(tmp_path: Path) -> None:
    """Prueba real del helper sh con SOURCES y con binario sin SOURCES."""
    contents = BOOTSTRAP.read_text(encoding="utf-8")
    helper = contents[
        contents.index("kani_installed_version()"):
        contents.index("user_qs_rs()")
    ]
    prefix = tmp_path / "kani"
    (prefix / "bin").mkdir(parents=True)
    (prefix / "SOURCES").write_text(
        "kani 0.1.29 for x86_64 with its own Qt: unpack it anywhere.\n",
        encoding="utf-8",
    )
    (prefix / "bin" / "qs").write_bytes(b"\0ELF...kani 0.1.29\0...")
    (prefix / "bin" / "qs").chmod(0o755)
    script = (
        "set -eu\n"
        "USER_QSRS_PREFIX=\"$1\"\n"
        f"{helper}\n"
        'kani_installed_version "$USER_QSRS_PREFIX"\n'
    )
    result = subprocess.run(
        ["sh", "-c", script, "sh", str(prefix)],
        capture_output=True, text=True, timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "0.1.29"

    # Sin SOURCES cae al binario.
    (prefix / "SOURCES").unlink()
    (prefix / "bin" / "qs").write_bytes(b"\0ELF...kani 0.1.25\0...")
    result = subprocess.run(
        ["sh", "-c", script, "sh", str(prefix)],
        capture_output=True, text=True, timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "0.1.25"


def test_build_kani_resolves_an_external_checkout() -> None:
    """build-kani.sh es un wrapper fino sobre el checkout externo de Kani."""
    contents = BUILD_KANI.read_text(encoding="utf-8")
    # Ya no referencia el bundle vendorizado dentro de este repo.
    assert "runtime/kani/scripts/bundle.sh" not in contents
    assert '"$repo/runtime/kani' not in contents
    # Resuelve el árbol por KANI_REPO_DIR o por rutas habituales de checkout.
    assert "KANI_REPO_DIR" in contents
    assert ".local/src/kani" in contents
    assert "../kani" in contents
    # Y delega en el bundle.sh del checkout resuelto, con la misma interfaz.
    assert 'sh "$kani_dir/scripts/bundle.sh" "$qt_dir" "$out"' in contents
    assert "qsb" in contents


def test_runtime_readme_no_longer_claims_vendoring() -> None:
    """runtime/README describe el consumo externo, no el vendorizado."""
    contents = RUNTIME_README.read_text(encoding="utf-8")
    assert "vendorizado" not in contents.lower()
    assert "github.com/leriart/kani" in contents
    assert "KABUTO_KANI_URL" in contents
    assert "KABUTO_KANI_SHA256" in contents


def test_the_bootstrap_installs_kani_on_immutable_families() -> None:
    contents = BOOTSTRAP.read_text(encoding="utf-8")
    # Rama por defecto, SteamOS y NixOS mantienen Kani sólo como opt-in; esos
    # dos últimos salían antes de llegar a la llamada del flujo genérico.
    assert contents.count("user_qs_rs || true") >= 3
    assert contents.count('case "${KABUTO_RUNTIME:-quickshell}" in') >= 3


def test_launcher_ipc_and_bootstrap_share_the_user_prefix_rule() -> None:
    launcher = LAUNCHER.read_text(encoding="utf-8")
    ipc = IPC.read_text(encoding="utf-8")
    bootstrap = BOOTSTRAP.read_text(encoding="utf-8")
    # XDG_BIN_HOME manda en los tres; sin él, ~/.local.
    assert 'dirname "${kani_bin_home%/}"' in launcher
    assert 'dirname "${BIN_DIR%/}"' in ipc
    assert 'USER_PREFIX="$(dirname "$USER_BIN")"' in bootstrap
    install = (REPOSITORY_ROOT / "install.sh").read_text(encoding="utf-8")
    assert 'dirname "${BIN_DIR%/}")/opt/kabuto-kani' in install


def test_uninstall_removes_the_kani_prefix_with_kabuto() -> None:
    install = (REPOSITORY_ROOT / "install.sh").read_text(encoding="utf-8")
    # Al desinstalar Kabuto tambien se va Kani (sin Kabuto, Kani no queda).
    assert "opt/kabuto-kani" in install
    assert "exclusivo de Kabuto" in install
    # El backup de la prueba en vivo y el drop-in opcional de Vulkan tampoco
    # deben sobrevivir a la desinstalación.
    assert "kabuto-kani-prev" in install
    assert "kani-vulkan.conf" in install


def test_the_launcher_detects_the_gpu_once_and_exports_it(tmp_path: Path) -> None:
    """El lanzador detecta el vendor GPU (sysfs DRM) y lo exporta una vez.

    La detección informa la política de render; el defecto de render lo
    pone Kani (Vulkan con fallback a OpenGL; KANI_RHI=gl lo fuerza) y este
    lanzador no fija KANI_RHI. El censo y el log deben ser fiables.
    """
    contents = LAUNCHER.read_text(encoding="utf-8")
    assert "/sys/class/drm/card" in contents
    assert "KABUTO_GPU_VENDOR" in contents
    assert "KABUTO_GPU_CARD" in contents
    # Tabla de vendors conocida: NVIDIA/AMD/Intel como mínimo.
    assert "0x10de" in contents
    assert "0x1002" in contents
    assert "0x8086" in contents
    # Una sola pasada y un solo log por arranque.
    assert contents.count("kabuto-shell: gpu") == 1
    # Punto de extensión documentado; sin políticas que alteren el render aún.
    assert "Políticas seguras por vendor" in contents
    # El defecto lo pone Kani (Vulkan); el lanzador no fija KANI_RHI.
    assert "KANI_RHI=gl" in contents


def _write_script(path: Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("#!/bin/sh\n" + body, encoding="utf-8")
    path.chmod(0o755)


def _ipc_fixture(tmp_path: Path) -> tuple[Path, dict[str, str], Path]:
    shell_dir = tmp_path / "live-shell"
    shell_dir.mkdir()
    wrapper_dir = tmp_path / "wrapper-bin"
    wrapper_dir.mkdir()
    wrapper = wrapper_dir / "kabuto-shell-ipc"
    wrapper.write_text(IPC.read_text(encoding="utf-8"), encoding="utf-8")
    wrapper.chmod(0o755)
    _write_script(
        wrapper_dir / "kabuto-shell-path",
        f'printf "%s\\n" "{shell_dir}"\n',
    )
    home = tmp_path / "home"
    local_bin = home / ".local" / "bin"
    local_bin.mkdir(parents=True)
    env = {
        "HOME": str(home),
        "XDG_BIN_HOME": str(local_bin),
        "XDG_CONFIG_HOME": str(tmp_path / "config"),
        "PATH": "/usr/bin:/bin",
    }
    return wrapper, env, shell_dir


def _stop_process(process: subprocess.Popen[str]) -> None:
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=5)
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait(timeout=5)


def test_ipc_follows_the_live_quickshell_when_a_kani_prefix_exists(
    tmp_path: Path,
) -> None:
    """Si Kani no arranca y el lanzador cae a Quickshell, Meta debe seguir vivo.

    El lanzador puede caer al Quickshell C++ aunque el prefijo de Kani exista.
    El IPC no puede elegir Kani sólo por ver el binario: debe hablar con la
    instancia viva (si no, ejecuta un binario roto/no registrado y Meta no
    abre el menú).
    """
    wrapper, env, shell_dir = _ipc_fixture(tmp_path)
    home = Path(env["HOME"])
    kani_log = tmp_path / "kani.log"
    quickshell_log = tmp_path / "quickshell.log"
    _write_script(
        home / ".local" / "opt" / "kabuto-kani" / "bin" / "qs",
        f'printf "%s\\n" "$*" >> "{kani_log}"\n',
    )
    quickshell = home / ".local" / "bin" / "quickshell"
    _write_script(
        quickshell,
        f'printf "%s\\n" "$*" >> "{quickshell_log}"\n'
        'case "$*" in *" ipc "*) exit 0 ;; esac\nsleep 30\n',
    )
    env["KABUTO_RUNTIME"] = "kani"
    process = subprocess.Popen(  # noqa: S603
        [str(quickshell), "-p", str(shell_dir)],
        env=env,
        start_new_session=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    try:
        time.sleep(0.15)
        result = subprocess.run(  # noqa: S603
            [str(wrapper), "menu", "toggle"],
            env=env,
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
    finally:
        _stop_process(process)

    assert result.returncode == 0, result.stderr
    lines = quickshell_log.read_text(encoding="utf-8").splitlines()
    assert lines[-1] == f"-p {shell_dir} ipc call menu toggle"
    assert not kani_log.exists()


def test_ipc_follows_the_live_kani_even_with_quickshell_in_the_environment(
    tmp_path: Path,
) -> None:
    wrapper, env, shell_dir = _ipc_fixture(tmp_path)
    home = Path(env["HOME"])
    kani_log = tmp_path / "kani.log"
    quickshell_log = tmp_path / "quickshell.log"
    kani = home / ".local" / "opt" / "kabuto-kani" / "bin" / "qs"
    _write_script(
        kani,
        f'printf "%s\\n" "$*" >> "{kani_log}"\n'
        'case "$*" in *" ipc "*) exit 0 ;; esac\nsleep 30\n',
    )
    _write_script(
        home / ".local" / "bin" / "quickshell",
        f'printf "%s\\n" "$*" >> "{quickshell_log}"\n',
    )
    env["KABUTO_RUNTIME"] = "quickshell"
    process = subprocess.Popen(  # noqa: S603
        [str(kani), "-p", str(shell_dir)],
        env=env,
        start_new_session=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    try:
        time.sleep(0.15)
        result = subprocess.run(  # noqa: S603
            [str(wrapper), "menu", "toggle"],
            env=env,
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
    finally:
        _stop_process(process)

    assert result.returncode == 0, result.stderr
    lines = kani_log.read_text(encoding="utf-8").splitlines()
    assert lines[-1] == f"-p {shell_dir} ipc call menu toggle"
    assert not quickshell_log.exists()


def test_the_launcher_honours_kani_bin_end_to_end(tmp_path: Path) -> None:
    """KABUTO_RUNTIME_BIN=kani... ejecuta ese binario con -p/-d como quickshell."""
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    marker = tmp_path / "kani-ran"
    fake = bin_dir / "kani-bin"
    fake.write_text(
        f'#!/bin/sh\nprintf "%s\\n" "$*" >> "{marker}"\n', encoding="utf-8"
    )
    fake.chmod(0o755)
    quickshell_marker = tmp_path / "quickshell-ran"
    quickshell = bin_dir / "quickshell"
    quickshell.write_text(
        f'#!/bin/sh\nprintf "%s\\n" "$*" >> "{quickshell_marker}"\n',
        encoding="utf-8",
    )
    quickshell.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_CURRENT_DESKTOP": "KDE",
        "KABUTO_NO_SYSTEMCTL": "1",
        "KABUTO_RUNTIME": "kani",
        "KABUTO_RUNTIME_BIN": str(fake),
        "KABUTO_WAYLAND_TIMEOUT": "1",
    }
    result = subprocess.run(  # noqa: S603
        [str(LAUNCHER)],
        env=environment,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    ran = marker.read_text(encoding="utf-8") if marker.exists() else ""
    assert "-p" in ran
    assert "-d" in ran
    assert not quickshell_marker.exists()
    assert result.returncode == 0, result.stderr


def test_the_launcher_finds_kani_under_the_xdg_bin_home_prefix(
    tmp_path: Path,
) -> None:
    """Sin KABUTO_RUNTIME_BIN resuelve <prefijo>/opt/kabuto-kani/bin/qs."""
    prefix = tmp_path / "custom"
    bin_dir = prefix / "bin"
    bin_dir.mkdir(parents=True)
    marker = tmp_path / "kani-ran"
    fake_kani = prefix / "opt" / "kabuto-kani" / "bin" / "qs"
    fake_kani.parent.mkdir(parents=True)
    fake_kani.write_text(
        f'#!/bin/sh\nprintf "%s\\n" "$*" >> "{marker}"\n', encoding="utf-8"
    )
    fake_kani.chmod(0o755)
    quickshell_marker = tmp_path / "quickshell-ran"
    quickshell = bin_dir / "quickshell"
    quickshell.write_text(
        f'#!/bin/sh\nprintf "%s\\n" "$*" >> "{quickshell_marker}"\n',
        encoding="utf-8",
    )
    quickshell.chmod(0o755)
    environment = {
        "PATH": f"{bin_dir}:/usr/bin:/bin",
        "HOME": str(tmp_path),
        "XDG_BIN_HOME": str(bin_dir),
        "XDG_CURRENT_DESKTOP": "KDE",
        "KABUTO_NO_SYSTEMCTL": "1",
        "KABUTO_RUNTIME": "kani",
        "KABUTO_WAYLAND_TIMEOUT": "1",
    }
    result = subprocess.run(  # noqa: S603
        [str(LAUNCHER)],
        env=environment,
        capture_output=True,
        text=True,
        timeout=15,
        check=False,
    )
    ran = marker.read_text(encoding="utf-8") if marker.exists() else ""
    assert "-p" in ran
    assert "-d" in ran
    assert not quickshell_marker.exists(), result.stderr
    assert result.returncode == 0, result.stderr
