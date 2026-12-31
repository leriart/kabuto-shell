"""Regresiones de auditoría de install.sh y scripts de apoyo."""

from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import time
from pathlib import Path

import pytest

from tests.support.backend_helpers import shared_backend_dir

try:
    from test_theme_install_contract import FAKE_ENGINE_CLI
except ImportError:  # pragma: no cover
    from tests.test_theme_install_contract import FAKE_ENGINE_CLI

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
INSTALLER = REPOSITORY_ROOT / "install.sh"
REPAIR = REPOSITORY_ROOT / "scripts" / "kabuto-repair"
LAUNCHER = REPOSITORY_ROOT / "scripts" / "kabuto-shell"
GUARDIAN = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-guardian.sh"
SHELL_PATH = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-shell-path.sh"
UPDATE_SCRIPT = REPOSITORY_ROOT / "integration" / "bin" / "kabuto-update.sh"
BOOTSTRAP = (
    REPOSITORY_ROOT / "integration" / "bin" / "kabuto-desktops-bootstrap.sh"
)
USER_BOOTSTRAP = REPOSITORY_ROOT / "packaging" / "user-bootstrap.sh"
STEAMOS_RUNTIME = REPOSITORY_ROOT / "packaging" / "steamos-runtime.sh"
USER_CAVA = REPOSITORY_ROOT / "packaging" / "user-cava.sh"
UPDATE_STATUS = REPOSITORY_ROOT / "theme" / "UpdateStatus.qml"
SHELL_QML = REPOSITORY_ROOT / "shell.qml"


def _write_exec(path: Path, content: str) -> None:
    path.write_text(content, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def _run(
    args: list[str],
    env: dict[str, str],
    *,
    cwd: Path | None = None,
    timeout: int = 30,
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        args,
        cwd=cwd,
        env=env,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )


def _line_value(contents: str, prefix: str) -> str:
    for line in contents.splitlines():
        if line.startswith(prefix):
            return line[len(prefix) :]
    raise AssertionError(f"no se encontró {prefix!r} en:\n{contents}")


def _make_xdg_engine(root: Path) -> Path:
    engine = root / "engine"
    engine.mkdir()
    install_script = engine / "install.sh"
    install_script.write_text(
        """#!/bin/bash
set -euo pipefail
SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ACTION="${1:-instalar}"
BIN="${XDG_BIN_HOME:-$HOME/.local/bin}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
MARKER="$DATA/accent-theme/fake-engine-marker"
case "$ACTION" in
    instalar)
        mkdir -p "$BIN" "$DATA/accent-theme"
        cp "$SOURCE/accent-theme" "$BIN/accent-theme"
        chmod 0755 "$BIN/accent-theme"
        printf 'instalado\\n' > "$MARKER"
        ;;
    desinstalar)
        rm -f "$BIN/accent-theme"
        printf 'desinstalado\\n' > "$MARKER"
        ;;
    *)
        exit 2
        ;;
esac
""",
        encoding="utf-8",
    )
    install_script.chmod(0o755)
    cli = engine / "accent-theme"
    cli.write_text(FAKE_ENGINE_CLI, encoding="utf-8")
    cli.chmod(0o755)
    git_env = os.environ | {
        "GIT_AUTHOR_NAME": "prueba",
        "GIT_AUTHOR_EMAIL": "prueba@example.com",
        "GIT_COMMITTER_NAME": "prueba",
        "GIT_COMMITTER_EMAIL": "prueba@example.com",
    }
    subprocess.run(["git", "init", "--quiet", str(engine)], check=True)
    subprocess.run(
        ["git", "-C", str(engine), "add", "-A"],
        check=True,
        env=git_env,
    )
    subprocess.run(
        ["git", "-C", str(engine), "commit", "--quiet", "-m", "motor"],
        check=True,
        env=git_env,
    )
    return engine


def test_installer_runs_with_bare_bash_install_sh(tmp_path: Path) -> None:
    home = tmp_path / "home"
    home.mkdir()
    os_release = tmp_path / "os-release"
    os_release.write_text('NAME="Test"\nID=debian\n', encoding="utf-8")
    env = {
        "HOME": str(home),
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
        "KABUTO_OS_RELEASE": str(os_release),
    }

    result = _run(["bash", "install.sh", "--help"], env, cwd=REPOSITORY_ROOT)

    assert result.returncode == 0, result.stderr
    assert "Uso:" in result.stdout
    assert "install.sh" in result.stdout


def test_installer_quotes_units_and_desktops_with_spaces_and_special_paths(
    tmp_path: Path,
) -> None:
    engine = _make_xdg_engine(tmp_path)
    home = tmp_path / "home con espacio & pipe"
    config_home = tmp_path / "config & espacios | ya"
    data_home = tmp_path / "data & espacios | ya"
    cache_home = tmp_path / "cache & espacios | ya"
    bin_dir = tmp_path / "bin & espacios | ya"
    runtime = tmp_path / "runtime"
    for path in (home, config_home, runtime):
        path.mkdir(parents=True)
    stubs = tmp_path / "stubs"
    stubs.mkdir()
    for name in ("matugen", "inotifywait", "kreadconfig6"):
        _write_exec(stubs / name, "#!/bin/sh\nexit 0\n")
    env = {
        "HOME": str(home),
        "PATH": f"{stubs}:{os.environ.get('PATH', '/usr/bin:/bin')}",
        "XDG_CONFIG_HOME": str(config_home),
        "XDG_DATA_HOME": str(data_home),
        "XDG_CACHE_HOME": str(cache_home),
        "XDG_BIN_HOME": str(bin_dir),
        "XDG_RUNTIME_DIR": str(runtime),
        "KABUTO_COMPOSITOR": "kde",
        "KABUTO_SKIP_DEPS": "1",
        "KABUTO_NO_SYSTEMCTL": "1",
        "KABUTO_BACKEND_BIN": str(shared_backend_dir()),
        "ACCENT_THEME_REPO": str(engine),
        "GIT_TERMINAL_PROMPT": "0",
    }

    result = _run(["bash", "install.sh", "instalar"], env, cwd=REPOSITORY_ROOT, timeout=300)

    assert result.returncode == 0, result.stderr
    shell_dir = config_home / "quickshell" / "kabuto"
    launcher = shell_dir / "scripts" / "kabuto-shell"
    assert (shell_dir / "shell.qml").is_file()
    assert (bin_dir / "kabuto-wm").is_file()
    assert (bin_dir / "kabuto-guardian.sh").is_file()
    assert (bin_dir / "kabuto-desktops-bootstrap.sh").is_file()
    assert (bin_dir / "accent-theme").is_file()
    assert not (home / ".local" / "bin").exists()

    shell_unit = (
        config_home / "systemd" / "user" / "kabuto-shell.service"
    ).read_text(encoding="utf-8")
    exec_value = _line_value(shell_unit, "ExecStart=")
    assert shlex.split(exec_value) == [str(launcher)]
    env_value = _line_value(shell_unit, "Environment=")
    assert env_value.startswith('"PATH=')
    assert str(bin_dir) in env_value

    guardian_unit = (
        config_home / "systemd" / "user" / "kabuto-guardian.service"
    ).read_text(encoding="utf-8")
    assert shlex.split(_line_value(guardian_unit, "ExecStart=")) == [
        str(bin_dir / "kabuto-guardian.sh")
    ]
    assert str(bin_dir) in _line_value(guardian_unit, "Environment=")

    bridge = (
        config_home / "autostart" / "kabuto-desktops-bridge.desktop"
    ).read_text(encoding="utf-8")
    assert shlex.split(_line_value(bridge, "Exec=")) == [
        str(bin_dir / "kabuto-desktops-bootstrap.sh")
    ]

    shortcut = (
        data_home / "applications" / "net.local.kabuto-menu.desktop"
    ).read_text(encoding="utf-8")
    assert shlex.split(_line_value(shortcut, "Exec=")) == [
        str(bin_dir / "kabuto-shell-ipc"),
        "menu",
        "toggle",
    ]

    accent_dropin = (
        config_home
        / "systemd"
        / "user"
        / "accent-theme.service.d"
        / "10-generate-on-start.conf"
    ).read_text(encoding="utf-8")
    assert f'ExecStartPre=-"{bin_dir / "accent-theme"}"' in accent_dropin

    scale_dropin = (
        config_home
        / "systemd"
        / "user"
        / "kabuto-shell.service.d"
        / "scale-xdg.conf"
    ).read_text(encoding="utf-8")
    assert f'EnvironmentFile=-"{config_home / "kabuto" / "scale.env"}"' in scale_dropin

    update_conf = json.loads(
        (config_home / "kabuto" / "update.conf").read_text(encoding="utf-8")
    )
    assert update_conf["shell"] == str(shell_dir)


def test_repair_quotes_service_paths_and_parses_existing_quoted_unit(
    tmp_path: Path,
) -> None:
    root = tmp_path / "shell con espacio & pipe"
    (root / "scripts").mkdir(parents=True)
    (root / "shell.qml").write_text("// shell\n", encoding="utf-8")
    script = root / "scripts" / "kabuto-repair"
    shutil.copy2(REPAIR, script)
    script.chmod(0o755)
    launched = tmp_path / "launcher.log"
    _write_exec(
        root / "scripts" / "kabuto-shell",
        f'#!/bin/sh\nprintf "x\\n" >> "{launched}"\n',
    )
    shutil.copytree(
        REPOSITORY_ROOT / "integration" / "systemd",
        root / "integration" / "systemd",
    )
    home = tmp_path / "home"
    config = tmp_path / "config & x"
    bin_dir = tmp_path / "bin & x"
    for path in (home, config):
        path.mkdir(parents=True)
    fakebin = tmp_path / "fakebin"
    fakebin.mkdir()
    systemctl_log = tmp_path / "systemctl.log"
    _write_exec(
        fakebin / "systemctl",
        f'#!/bin/sh\necho "$*" >> "{systemctl_log}"\nexit 1\n',
    )
    _write_exec(fakebin / "sleep", "#!/bin/sh\nexit 0\n")
    _write_exec(fakebin / "pgrep", "#!/bin/sh\nexit 0\n")
    env = {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(config),
        "XDG_BIN_HOME": str(bin_dir),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "KABUTO_NO_SYSTEMCTL": "sí",
    }
    unit = config / "systemd" / "user" / "kabuto-shell.service"

    first = _run(["bash", str(script)], env, timeout=30)
    assert first.returncode == 0, first.stderr
    assert not systemctl_log.exists()
    unit_text = unit.read_text(encoding="utf-8")
    assert shlex.split(_line_value(unit_text, "ExecStart=")) == [
        str(root / "scripts" / "kabuto-shell")
    ]
    env_value = _line_value(unit_text, "Environment=")
    assert env_value.startswith('"PATH=')
    assert str(bin_dir) in env_value

    second = _run(["bash", str(script)], env, timeout=30)
    assert second.returncode == 0, second.stderr
    assert "Servicio: correcto." in second.stdout
    assert unit.read_text(encoding="utf-8") == unit_text

    # Sin plantilla instalada también se genera la unit embebida bien citada.
    shutil.rmtree(root / "integration")
    unit.unlink()
    third = _run(["bash", str(script)], env, timeout=30)
    assert third.returncode == 0, third.stderr
    fallback = unit.read_text(encoding="utf-8")
    assert shlex.split(_line_value(fallback, "ExecStart=")) == [
        str(root / "scripts" / "kabuto-shell")
    ]
    assert str(bin_dir) in _line_value(fallback, "Environment=")


def _make_discoverable_shell(root: Path) -> tuple[Path, Path]:
    shell_dir = root / "shell con espacio & pipe [x]"
    (shell_dir / "scripts").mkdir(parents=True)
    (shell_dir / "shell.qml").write_text("// shell\n", encoding="utf-8")
    launcher = shell_dir / "scripts" / "kabuto-shell"
    _write_exec(launcher, "#!/bin/sh\nexit 0\n")
    return shell_dir.resolve(), launcher.resolve()


def test_shell_path_parses_quoted_unit_autostart_and_systemctl_show(
    tmp_path: Path,
) -> None:
    config = tmp_path / "config"
    config.mkdir()
    shell_dir, launcher = _make_discoverable_shell(tmp_path)
    fakebin = tmp_path / "fakebin"
    fakebin.mkdir()
    calls = tmp_path / "systemctl.log"
    _write_exec(
        fakebin / "systemctl",
        "#!/bin/sh\n"
        f'printf "%s\\n" "$*" >> "{calls}"\n'
        'if [ "${1:-}" = "--user" ] && [ "${2:-}" = "show" ]; then\n'
        f'  printf "ExecStart={{ path=%s ; argv[]=%s ; ignore_errors=no }}\\n" '
        f'"{launcher}" "{launcher}"\n'
        "  exit 0\n"
        "fi\n"
        "exit 1\n",
    )
    base_env = {
        "HOME": str(tmp_path),
        "XDG_CONFIG_HOME": str(config),
        "PATH": f"{fakebin}:/usr/bin:/bin",
    }
    unit = config / "systemd" / "user" / "kabuto-shell.service"
    unit.parent.mkdir(parents=True)
    unit.write_text(f'[Service]\nExecStart="{launcher}"\n', encoding="utf-8")

    result = _run(
        ["bash", str(SHELL_PATH)],
        base_env | {"KABUTO_NO_SYSTEMCTL": "on"},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == str(shell_dir)
    assert not calls.exists()

    unit.unlink()
    autostart = config / "autostart" / "kabuto.desktop"
    autostart.parent.mkdir(parents=True)
    autostart.write_text(
        f'[Desktop Entry]\nExec="{launcher}"\n',
        encoding="utf-8",
    )
    result = _run(
        ["bash", str(SHELL_PATH)],
        base_env | {"KABUTO_NO_SYSTEMCTL": "1"},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == str(shell_dir)

    autostart.write_text(
        f'[Desktop Entry]\nExec=quickshell -p "{shell_dir}"\n',
        encoding="utf-8",
    )
    result = _run(
        ["bash", str(SHELL_PATH)],
        base_env | {"KABUTO_NO_SYSTEMCTL": "1"},
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == str(shell_dir)

    autostart.unlink()
    result = _run(["bash", str(SHELL_PATH)], base_env)
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == str(shell_dir)
    assert " show " in f" {calls.read_text(encoding='utf-8')} "

    # Sin systemd permitido no se consulta aunque hubiera unit viva.
    calls.unlink()
    result = _run(
        ["bash", str(SHELL_PATH)],
        base_env | {"KABUTO_NO_SYSTEMCTL": "sí"},
    )
    assert result.returncode == 1
    assert not calls.exists()


@pytest.mark.parametrize("value", ["1", "true", "Yes", "on", "sí"])
def test_guardian_has_a_safe_exit_with_kabuto_no_systemctl(
    tmp_path: Path, value: str
) -> None:
    fakebin = tmp_path / "fakebin"
    fakebin.mkdir()
    systemctl_log = tmp_path / "systemctl.log"
    quickshell_marker = tmp_path / "quickshell-ran"
    _write_exec(
        fakebin / "systemctl",
        f'#!/bin/sh\necho "$*" >> "{systemctl_log}"\nexit 0\n',
    )
    _write_exec(
        fakebin / "quickshell",
        f'#!/bin/sh\necho ran >> "{quickshell_marker}"\n',
    )
    _write_exec(fakebin / "pgrep", "#!/bin/sh\nexit 1\n")
    _write_exec(
        fakebin / "kabuto-shell-path",
        f'#!/bin/sh\nprintf "%s\\n" "{tmp_path}"\n',
    )
    env = {
        "HOME": str(tmp_path),
        "XDG_RUNTIME_DIR": str(tmp_path),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "KABUTO_NO_SYSTEMCTL": value,
    }

    result = _run(["bash", str(GUARDIAN)], env, timeout=10)

    assert result.returncode == 0, result.stderr
    assert not systemctl_log.exists()
    assert not quickshell_marker.exists()
    assert "KABUTO_NO_SYSTEMCTL" in result.stderr


def test_update_script_respects_kabuto_no_systemctl(tmp_path: Path) -> None:
    repo = tmp_path / "repo"
    (repo / ".git").mkdir(parents=True)
    shell = tmp_path / "shell"
    (shell / "scripts").mkdir(parents=True)
    shell_marker = tmp_path / "shell-ran"
    _write_exec(
        shell / "scripts" / "kabuto-shell",
        f'#!/bin/sh\necho ran >> "{shell_marker}"\n',
    )
    fakebin = tmp_path / "fakebin"
    fakebin.mkdir()
    systemctl_log = tmp_path / "systemctl.log"
    quickshell_marker = tmp_path / "quickshell-ran"
    _write_exec(
        fakebin / "systemctl",
        f'#!/bin/sh\necho "$*" >> "{systemctl_log}"\nexit 0\n',
    )
    _write_exec(
        fakebin / "quickshell",
        f'#!/bin/sh\necho ran >> "{quickshell_marker}"\n',
    )
    _write_exec(fakebin / "git", "#!/bin/sh\nexit 0\n")
    cache = tmp_path / "cache"
    env = {
        "HOME": str(tmp_path),
        "XDG_CACHE_HOME": str(cache),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "KABUTO_NO_SYSTEMCTL": "Sí",
    }

    result = _run(
        ["bash", str(UPDATE_SCRIPT), str(repo), str(shell), "main"],
        env,
    )

    assert result.returncode == 0, result.stderr
    log = (cache / "kabuto" / "update.log").read_text(encoding="utf-8")
    assert "KABUTO_NO_SYSTEMCTL activo" in log
    assert not systemctl_log.exists()
    assert not quickshell_marker.exists()
    assert not shell_marker.exists()


def test_launcher_pgrep_pattern_escapes_the_path_and_anchors(
    tmp_path: Path,
) -> None:
    root = tmp_path / "shell [x] & y"
    (root / "scripts").mkdir(parents=True)
    launcher = root / "scripts" / "kabuto-shell"
    shutil.copy2(LAUNCHER, launcher)
    launcher.chmod(0o755)
    shell_dir = root.resolve()
    fakebin = tmp_path / "fakebin"
    fakebin.mkdir()
    pgrep_log = tmp_path / "pgrep.log"
    _write_exec(
        fakebin / "pgrep",
        "#!/bin/sh\n"
        f'for arg in "$@"; do printf "ARG=%s\\n" "$arg" >> "{pgrep_log}"; done\n'
        "exit 1\n",
    )
    _write_exec(fakebin / "quickshell", "#!/bin/sh\nexit 0\n")
    auth = tmp_path / "xauth"
    auth.write_text("cookie", encoding="utf-8")
    env = {
        "HOME": str(tmp_path),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "DISPLAY": ":0",
        "XAUTHORITY": str(auth),
        "KABUTO_NO_SYSTEMCTL": "1",
    }

    result = _run([str(launcher)], env, timeout=10)

    assert result.returncode == 0, result.stderr
    calls = pgrep_log.read_text(encoding="utf-8").splitlines()
    pattern_index = next(
        index for index, line in enumerate(calls) if line == "ARG=-f"
    )
    pattern = calls[pattern_index + 1].removeprefix("ARG=")
    regex = re.compile(pattern)
    assert regex.search(f"/usr/bin/quickshell -p {shell_dir}")
    assert regex.search(f"quickshell -p {shell_dir} -d")
    assert not regex.search(f"quickshell -p {shell_dir}2")
    assert not regex.search(f"notquickshell -p {shell_dir}")
    # Runtime Kani: el mismo patrón acepta el binario kani, con los
    # mismos bordes (nada de `notqs`, nada de sufijos pegados).
    assert regex.search(f"/usr/bin/qs -p {shell_dir}")
    assert regex.search(f"kani -p {shell_dir} -d")
    assert not regex.search(f"qs -p {shell_dir}2")
    assert not regex.search(f"notqs -p {shell_dir}")


def _minimal_bin(
    tmp_path: Path,
    *,
    tools: dict[str, str] | None = None,
    symlinks: tuple[str, ...] = ("sed", "tr", "grep", "basename", "bash"),
) -> Path:
    bin_dir = tmp_path / "min-bin"
    bin_dir.mkdir()
    for name in symlinks:
        source = shutil.which(name)
        assert source is not None, name
        (bin_dir / name).symlink_to(source)
    for name, body in (tools or {}).items():
        _write_exec(bin_dir / name, body)
    return bin_dir


def _bootstrap_env(tmp_path: Path, bin_dir: Path, **extra: str) -> dict[str, str]:
    env = {
        "HOME": str(tmp_path / "home"),
        "PATH": str(bin_dir),
        "XDG_BIN_HOME": str(tmp_path / "xdg-bin"),
        "XDG_DATA_HOME": str(tmp_path / "xdg-data"),
        "XDG_CACHE_HOME": str(tmp_path / "xdg-cache"),
        "TMPDIR": str(tmp_path),
    }
    env.update(extra)
    return env


def _bootstrap_base_tools(tmp_path: Path) -> dict[str, str]:
    return {
        "kabuto-wm": "#!/bin/sh\nif [ \"${1:-}\" = detect ]; then echo kwin; fi\n",
        "pgrep": "#!/bin/sh\nexit 1\n",
        "sleep": f'#!/bin/sh\necho x >> "{tmp_path / "sleep.log"}"\n',
    }


def test_desktops_bootstrap_skips_wait_when_no_dbus_tool_is_available(
    tmp_path: Path,
) -> None:
    tools = _bootstrap_base_tools(tmp_path)
    bin_dir = _minimal_bin(tmp_path, tools=tools)
    env = _bootstrap_env(tmp_path, bin_dir)

    started = time.monotonic()
    result = _run(["bash", str(BOOTSTRAP)], env, timeout=10)
    elapsed = time.monotonic() - started

    assert result.returncode == 0, result.stderr
    assert elapsed < 3
    assert not (tmp_path / "sleep.log").exists()


@pytest.mark.parametrize("tool", ["gdbus", "busctl", "qdbus", "dbus-send"])
def test_desktops_bootstrap_uses_dbus_fallback_tool(
    tmp_path: Path, tool: str
) -> None:
    call_log = tmp_path / f"{tool}.log"
    tools = _bootstrap_base_tools(tmp_path)
    tools[tool] = (
        "#!/bin/sh\n"
        f'printf "%s\\n" "$*" >> "{call_log}"\n'
        "exit 0\n"
    )
    tools["timeout"] = (
        "#!/bin/sh\n"
        f'printf "%s\\n" "$*" >> "{tmp_path / "timeout.log"}"\n'
        "exit 0\n"
    )
    bin_dir = _minimal_bin(tmp_path, tools=tools)
    env = _bootstrap_env(tmp_path, bin_dir)
    data_home = Path(env["XDG_DATA_HOME"])
    script = data_home / "kwin" / "scripts" / "kabutodesktops" / "contents" / "code" / "main.js"

    result = _run(["bash", str(BOOTSTRAP)], env, timeout=10)

    assert result.returncode == 0, result.stderr
    log = call_log.read_text(encoding="utf-8")
    assert "loadScript" in log
    assert "start" in log
    assert str(script) in log
    timeout_log = (tmp_path / "timeout.log").read_text(encoding="utf-8")
    assert f"3 {tool}" in timeout_log


def test_desktops_bootstrap_uses_xdg_bin_home_for_daemon(tmp_path: Path) -> None:
    marker = tmp_path / "daemon-ran"
    bindir = tmp_path / "xdg bin"
    bindir.mkdir()
    _write_exec(
        bindir / "kabuto-desktops-daemon",
        f'#!/bin/sh\necho ran >> "{marker}"\n',
    )
    tools = _bootstrap_base_tools(tmp_path)
    pgrep_log = tmp_path / "pgrep.log"
    tools["pgrep"] = (
        "#!/bin/sh\n"
        f'for arg in "$@"; do printf "ARG=%s\\n" "$arg" >> "{pgrep_log}"; done\n'
        "exit 1\n"
    )
    tools["kabuto-wm"] = "#!/bin/sh\necho niri\n"
    tools["nohup"] = "#!/bin/sh\nshift 0\nexec \"$@\"\n"
    bin_dir = _minimal_bin(tmp_path, tools=tools)
    env = _bootstrap_env(tmp_path, bin_dir, XDG_BIN_HOME=str(bindir))

    result = _run(["bash", str(BOOTSTRAP)], env, timeout=10)

    assert result.returncode == 0, result.stderr
    deadline = time.monotonic() + 2
    while not marker.exists() and time.monotonic() < deadline:
        time.sleep(0.02)
    assert marker.exists()
    calls = pgrep_log.read_text(encoding="utf-8").splitlines()
    pattern_index = next(
        index for index, line in enumerate(calls) if line == "ARG=-f"
    )
    pattern = calls[pattern_index + 1].removeprefix("ARG=")
    regex = re.compile(pattern)
    assert regex.search("/usr/lib/kabuto-desktops-daemon")
    assert regex.search(str(bindir / "kabuto-desktops-daemon"))
    assert not regex.search("/usr/lib/kabuto-desktops-daemon2")


def test_packaging_scripts_respect_xdg_homes(tmp_path: Path) -> None:
    home = tmp_path / "home"
    home.mkdir()
    xdg_bin = tmp_path / "xdg bin"
    xdg_data = tmp_path / "xdg data"
    env = {
        "HOME": str(home),
        "XDG_BIN_HOME": str(xdg_bin),
        "XDG_DATA_HOME": str(xdg_data),
        "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
    }
    result = _run(
        [
            "bash",
            "-c",
            f'source "{USER_BOOTSTRAP}"; '
            'printf "%s\\n%s\\n%s\\n%s\\n%s\\n" '
            '"$USER_BIN" "$USER_SRC_DIR" "$STEAMOS_RUNTIME_BIN" '
            '"$STEAMOS_RUNTIME_DATA" "$CAVA_USER_BIN"',
        ],
        env,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.splitlines() == [
        str(xdg_bin),
        str(xdg_data / "kabuto-build"),
        str(xdg_bin),
        str(xdg_data),
        str(xdg_bin),
    ]


def test_update_status_and_bridge_prefer_xdg_bin_home() -> None:
    update = UPDATE_STATUS.read_text(encoding="utf-8")
    assert 'Quickshell.env("XDG_BIN_HOME")' in update
    assert 'Quickshell.env("HOME") + "/.local/bin"' in update
    shell = SHELL_QML.read_text(encoding="utf-8")
    bridge_line = next(
        line for line in shell.splitlines() if "kabuto-desktops-bootstrap.sh" in line
    )
    assert 'Quickshell.env("XDG_BIN_HOME")' in bridge_line
    assert 'Quickshell.env("HOME") + "/.local/bin"' in bridge_line


def test_user_qml_has_dir_checks_the_relative_module_path(tmp_path: Path) -> None:
    qml_dir = tmp_path / "qml"
    module = qml_dir / "QtQuick" / "KabutoPrueba"
    module.mkdir(parents=True)
    (module / "qmldir").write_text("module KabutoPrueba\n", encoding="utf-8")
    env = {
        "HOME": str(tmp_path / "home"),
        "PATH": "/usr/bin:/bin",
        "XDG_BIN_HOME": str(tmp_path / "bin"),
        "XDG_DATA_HOME": str(tmp_path / "data"),
        "XDG_CACHE_HOME": str(tmp_path / "cache"),
    }
    result = _run(
        [
            "bash",
            "-c",
            f'source "{USER_BOOTSTRAP}"; USER_QML_DIR="{qml_dir}"; '
            "user_qml_has_dir QtQuick/KabutoPrueba && echo OK",
        ],
        env,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.strip() == "OK"


PLAY_SOUND = REPOSITORY_ROOT / "scripts" / "playsound.sh"


def _wait_for_log(path: Path, timeout: float = 5.0) -> list[str]:
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if path.exists():
            lines = path.read_text(encoding="utf-8").splitlines()
            if lines:
                return lines
        time.sleep(0.05)
    return []


def _extract_js_function(source: str, marker: str) -> str:
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función JS sin cerrar: {marker}")


def test_repair_and_playsound_have_valid_shell_syntax() -> None:
    for script in (REPAIR, PLAY_SOUND):
        for shell in ("sh", "bash"):
            result = _run([shell, "-n", str(script)], dict(os.environ))
            assert result.returncode == 0, (
                f"{shell} -n {script} falló:\n{result.stderr}"
            )


def test_repair_uses_the_real_runtime_and_scopes_pgrep_to_the_user() -> None:
    contents = REPAIR.read_text(encoding="utf-8")
    code = "\n".join(
        line for line in contents.splitlines()
        if not line.lstrip().startswith("#")
    )

    # Runtime real: mismo criterio que el lanzador, sin quickshell directo.
    assert "KABUTO_RUNTIME" in contents
    assert "KABUTO_KANI_BIN" in contents
    assert "opt/kabuto-kani/bin/qs" in contents
    assert 'sh "$launcher"' in contents
    assert "INVOCATION_ID=" in contents
    assert "KABUTO_REPAIR_NO_DIAGNOSTIC" in contents
    assert "quickshell -p" not in code
    assert re.search(r"\btimeout\b[^\n]*\bquickshell\b", code) is None
    # pgrep acotado al usuario actual, como scripts/kabuto-shell.
    assert 'pgrep -u "$(id -u)" -f' in code


def test_repair_diagnostic_runs_launcher_foreground_and_can_be_skipped(
    tmp_path: Path,
) -> None:
    root = tmp_path / "shell"
    (root / "scripts").mkdir(parents=True)
    (root / "shell.qml").write_text("// shell\n", encoding="utf-8")
    script = root / "scripts" / "kabuto-repair"
    shutil.copy2(REPAIR, script)
    script.chmod(0o755)
    launch_log = tmp_path / "launch.log"
    _write_exec(
        root / "scripts" / "kabuto-shell",
        "#!/bin/sh\n"
        f"printf 'invocation=%s args=%s\\n' \"${{INVOCATION_ID:-none}}\" \"$*\" "
        f">> {shlex.quote(str(launch_log))}\n"
        "exit 0\n",
    )
    home = tmp_path / "home"
    config = tmp_path / "config"
    home.mkdir()
    config.mkdir()
    fakebin = tmp_path / "fakebin"
    fakebin.mkdir()
    systemctl_log = tmp_path / "systemctl.log"
    pgrep_log = tmp_path / "pgrep.log"
    quickshell_marker = tmp_path / "quickshell-ran"
    _write_exec(
        fakebin / "systemctl",
        f'#!/bin/sh\necho "$*" >> {shlex.quote(str(systemctl_log))}\nexit 1\n',
    )
    _write_exec(fakebin / "sleep", "#!/bin/sh\nexit 0\n")
    _write_exec(fakebin / "journalctl", "#!/bin/sh\nexit 0\n")
    _write_exec(
        fakebin / "pgrep",
        "#!/bin/sh\n"
        f'for arg in "$@"; do printf "ARG=%s\\n" "$arg" >> {shlex.quote(str(pgrep_log))}; done\n'
        "exit 1\n",
    )
    _write_exec(
        fakebin / "quickshell",
        f'#!/bin/sh\necho ran >> {shlex.quote(str(quickshell_marker))}\n',
    )
    env = {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(config),
        "XDG_BIN_HOME": str(tmp_path / "bin"),
        "PATH": f"{fakebin}:/usr/bin:/bin",
        "KABUTO_NO_SYSTEMCTL": "1",
        "KABUTO_REPAIR_DIAG_TIMEOUT": "1",
    }

    first = _run(["bash", str(script)], env, timeout=30)
    assert first.returncode == 0, first.stderr
    assert not systemctl_log.exists()
    assert not quickshell_marker.exists()
    deadline = time.monotonic() + 3.0
    while time.monotonic() < deadline:
        lines = launch_log.read_text(encoding="utf-8").splitlines() if launch_log.exists() else []
        if any("invocation=kabuto-repair-diagnostico" in line for line in lines) and any(
            "invocation=none" in line for line in lines
        ):
            break
        time.sleep(0.05)
    launches = launch_log.read_text(encoding="utf-8").splitlines()
    assert any("invocation=kabuto-repair-diagnostico" in line for line in launches)
    assert any("invocation=none" in line for line in launches)
    assert not quickshell_marker.exists()

    pgrep_calls = pgrep_log.read_text(encoding="utf-8").splitlines()
    uid_at = pgrep_calls.index("ARG=-u")
    assert pgrep_calls[uid_at + 1] == f"ARG={os.getuid()}"
    assert pgrep_calls[uid_at + 2] == "ARG=-f"

    # El diagnóstico se puede omitir por entorno sin lanzar el lanzador en
    # primer plano (sí sigue el arranque de respaldo normal).
    launch_log.unlink()
    skipped = _run(
        ["bash", str(script)],
        env | {"KABUTO_REPAIR_NO_DIAGNOSTIC": "1"},
        timeout=30,
    )
    assert skipped.returncode == 0, skipped.stderr
    assert "KABUTO_REPAIR_NO_DIAGNOSTIC" in skipped.stdout
    deadline = time.monotonic() + 3.0
    while time.monotonic() < deadline and not launch_log.exists():
        time.sleep(0.05)
    lines = launch_log.read_text(encoding="utf-8").splitlines() if launch_log.exists() else []
    assert not any("invocation=kabuto-repair-diagnostico" in line for line in lines)
    assert not quickshell_marker.exists()


def test_playsound_falls_back_and_handles_missing_players(tmp_path: Path) -> None:
    contents = PLAY_SOUND.read_text(encoding="utf-8")
    code = "\n".join(
        line for line in contents.splitlines()
        if not line.lstrip().startswith("#")
    )
    assert "mpv pw-play paplay ffplay" in code
    assert "KABUTO_PLAYSOUND_WARN" in code
    assert "exit 127" in code
    assert "setsid" in code
    assert "sudo" not in code

    bash_abs = shutil.which("bash") or "/bin/bash"
    config = tmp_path / "config"
    data = tmp_path / "data"
    sound = data / "sounds" / "mitema" / "stereo" / "bell.oga"
    sound.parent.mkdir(parents=True)
    sound.write_bytes(b"OggS")
    config.mkdir()
    (config / "kdeglobals").write_text(
        "[Sounds]\nTheme=mitema\n", encoding="utf-8"
    )

    toolbin = tmp_path / "toolbin"
    toolbin.mkdir()
    awk = shutil.which("awk")
    assert awk is not None
    (toolbin / "awk").symlink_to(awk)
    setsid = shutil.which("setsid")
    if setsid is not None:
        (toolbin / "setsid").symlink_to(setsid)
    pw_log = tmp_path / "pw-play.log"
    _write_exec(
        toolbin / "pw-play",
        "#!/bin/sh\n"
        f'printf "%s\\n" "$@" > {shlex.quote(str(pw_log))}\n',
    )
    env = {
        "HOME": str(tmp_path / "home"),
        "XDG_CONFIG_HOME": str(config),
        "XDG_DATA_HOME": str(data),
        "XDG_DATA_DIRS": "/ruta/que/no/existe",
        "PATH": str(toolbin),
    }

    result = _run([bash_abs, str(PLAY_SOUND), "bell", "35"], env)
    assert result.returncode == 0, result.stderr
    logged = _wait_for_log(pw_log)
    assert logged, "playsound.sh no cayó a pw-play sin mpv"
    assert "--volume=0.35" in logged
    assert str(sound) in logged

    # Sin ningún reproductor: código claro y aviso sólo si se pide.
    no_player_bin = tmp_path / "no-player"
    no_player_bin.mkdir()
    (no_player_bin / "awk").symlink_to(awk)
    base_env = env | {"PATH": str(no_player_bin)}
    silent = _run([bash_abs, str(PLAY_SOUND), "bell"], base_env)
    assert silent.returncode == 127
    assert silent.stderr == ""
    warned = _run(
        [bash_abs, str(PLAY_SOUND), "bell"],
        base_env | {"KABUTO_PLAYSOUND_WARN": "1"},
    )
    assert warned.returncode == 127
    assert "reproductor" in warned.stderr
    missing = _run(
        [bash_abs, str(PLAY_SOUND), "este-evento-no-existe"], base_env
    )
    assert missing.returncode == 0, missing.stderr


def test_update_status_respects_no_systemctl_and_says_hourly() -> None:
    contents = UPDATE_STATUS.read_text(encoding="utf-8")

    assert 'Quickshell.env("KABUTO_NO_SYSTEMCTL")' in contents
    assert "function systemctlDisabled()" in contents
    assert "root.systemctlDisabled()" in contents
    assert "interval: 3600000" in contents
    header = contents.split("*/", 1)[0]
    assert "cada hora" in header
    assert "diez minutos" not in header

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    systemctl_fn = _extract_js_function(
        contents, "function systemctlDisabled()"
    )
    start_fn = _extract_js_function(contents, "function startUpdate()")
    script = f"""
"use strict";
const Quickshell = {{
    env(name) {{ return process.env[name]; }}
}};
const root = {{
    state: "available",
    dirty: false,
    repo: "/repo",
    shellDir: "/shell",
    branch: "main",
    updateScript: "/bin/kabuto-update.sh",
    fallbackCalls: 0,
    startFallback() {{ this.fallbackCalls += 1; }}
}};
const updateProcess = {{ command: [], running: false }};
{systemctl_fn}
{start_fn}
root.systemctlDisabled = systemctlDisabled;
const disabled = {{}};
for (const value of ["1", "TRUE", " yes ", "on", "Sí", "si"]) {{
    process.env.KABUTO_NO_SYSTEMCTL = value;
    disabled[value] = systemctlDisabled();
}}
const enabled = {{}};
for (const value of ["", "0", "false", "no", "off"]) {{
    if (value === "") delete process.env.KABUTO_NO_SYSTEMCTL;
    else process.env.KABUTO_NO_SYSTEMCTL = value;
    enabled[value] = systemctlDisabled();
}}
function reset() {{
    root.state = "available";
    root.dirty = false;
    root.fallbackCalls = 0;
    updateProcess.command = [];
    updateProcess.running = false;
}}
delete process.env.KABUTO_NO_SYSTEMCTL;
reset();
startUpdate();
const enabledUpdate = {{
    state: root.state,
    fallback: root.fallbackCalls,
    running: updateProcess.running,
    command: updateProcess.command
}};
process.env.KABUTO_NO_SYSTEMCTL = "1";
reset();
startUpdate();
const disabledUpdate = {{
    state: root.state,
    fallback: root.fallbackCalls,
    running: updateProcess.running,
    command: updateProcess.command
}};
process.stdout.write(JSON.stringify({{
    disabled, enabled, enabledUpdate, disabledUpdate
}}));
"""
    result = _run([node, "-e", script], dict(os.environ))
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert all(data["disabled"].values())
    assert not any(data["enabled"].values())
    assert data["enabledUpdate"]["state"] == "updating"
    assert data["enabledUpdate"]["fallback"] == 0
    assert data["enabledUpdate"]["running"] is True
    assert data["enabledUpdate"]["command"][0] == "systemd-run"
    assert data["disabledUpdate"] == {
        "state": "updating",
        "fallback": 1,
        "running": False,
        "command": [],
    }
