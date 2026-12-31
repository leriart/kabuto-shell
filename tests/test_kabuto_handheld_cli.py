"""Pruebas del subcomando `kabuto handheld` del CLI unificado.

Usa un `kabuto-wm` falso en el PATH y directorios XDG temporales para no tocar
la sesión ni la configuración real.
"""

from __future__ import annotations

import json
import os
import stat
import subprocess
import sys
from pathlib import Path
from typing import Any

import pytest

from tests.support.backend import backend_binary

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CLI = backend_binary("kabuto")

FAKE_WM_BODY = """
import json
import os
import sys
from pathlib import Path

args = sys.argv[1:]
log = os.environ.get("WM_LOG")
if log:
    with open(log, "a", encoding="utf-8") as handle:
        handle.write(" ".join(args) + "\\n")
if os.environ.get("WM_FAIL") == "1":
    sys.stderr.write("fallo simulado de kabuto-wm\\n")
    sys.exit(1)
if not args or args[0] != "handheld":
    sys.stderr.write("uso: kabuto-wm handheld\\n")
    sys.exit(2)
state_path = Path(os.environ["XDG_CONFIG_HOME"]) / "kabuto" / "handheld.json"
state = {"enabled": False, "side": "right", "tiling": True}
if state_path.is_file():
    state.update(json.loads(state_path.read_text(encoding="utf-8")))
rest = args[1:]
if not rest:
    print(json.dumps(state))
    sys.exit(0)
if rest[0] == "--apply":
    sys.exit(0)
if rest[0] == "--set":
    for item in rest[1:]:
        key, _, value = item.partition("=")
        if key in ("enabled", "tiling"):
            if value not in ("true", "false"):
                sys.stderr.write(f"handheld: valor inválido para {key}: {value}\\n")
                sys.exit(2)
            state[key] = value == "true"
        elif key == "side":
            if value not in ("left", "right"):
                sys.stderr.write(f"handheld: valor inválido para side: {value}\\n")
                sys.exit(2)
            state[key] = value
        else:
            sys.stderr.write(f"handheld: clave desconocida: {key}\\n")
            sys.exit(2)
    state_path.parent.mkdir(parents=True, exist_ok=True)
    state_path.write_text(json.dumps(state) + "\\n", encoding="utf-8")
    print(json.dumps(state))
    sys.exit(0)
sys.stderr.write("uso: kabuto-wm handheld\\n")
sys.exit(2)
"""


def write_exec(path: Path, body: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(body, encoding="utf-8")
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def make_env(
    tmp_path: Path,
    *,
    with_fake_wm: bool = True,
    extra: dict[str, str] | None = None,
) -> tuple[dict[str, str], Path, Path]:
    home = tmp_path / "home"
    config_home = tmp_path / "xdg-config"
    cache_home = tmp_path / "xdg-cache"
    data_home = tmp_path / "xdg-data"
    state_home = tmp_path / "xdg-state"
    for folder in (home, config_home, cache_home, data_home, state_home):
        folder.mkdir(parents=True, exist_ok=True)
    fake_bin = tmp_path / "fake-bin"
    fake_bin.mkdir(parents=True, exist_ok=True)
    log = tmp_path / "wm.log"
    if with_fake_wm:
        write_exec(
            fake_bin / "kabuto-wm",
            f"#!{sys.executable}\n" + FAKE_WM_BODY,
        )
    env = os.environ.copy()
    for key in (
        "KABUTO_REPO",
        "KABUTO_NO_SYSTEMCTL",
        "WM_LOG",
        "WM_FAIL",
    ):
        env.pop(key, None)
    env.update(
        {
            "HOME": str(home),
            "XDG_CONFIG_HOME": str(config_home),
            "XDG_CACHE_HOME": str(cache_home),
            "XDG_DATA_HOME": str(data_home),
            "XDG_STATE_HOME": str(state_home),
            "LANG": "C.UTF-8",
            "LC_ALL": "C.UTF-8",
            "PYTHONIOENCODING": "utf-8",
            "KABUTO_NO_SYSTEMCTL": "1",
            "WM_LOG": str(log),
        }
    )
    if with_fake_wm:
        env["PATH"] = f"{fake_bin}{os.pathsep}/usr/bin{os.pathsep}/bin"
    else:
        env["PATH"] = str(fake_bin)
    if extra:
        env.update(extra)
    return env, config_home / "kabuto", log


def run_cli(
    env: dict[str, str],
    *args: str,
    timeout: int = 20,
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [str(CLI), *args],
        env=env,
        cwd=env["HOME"],
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )


def read_state(config: Path) -> dict[str, Any]:
    return json.loads((config / "handheld.json").read_text(encoding="utf-8"))


def log_lines(log: Path) -> list[str]:
    if not log.exists():
        return []
    return log.read_text(encoding="utf-8").splitlines()


def test_help_documents_handheld_and_shows_usage(tmp_path: Path) -> None:
    env, _config, _log = make_env(tmp_path)

    help_result = run_cli(env, "help")
    assert help_result.returncode == 0, help_result.stderr
    assert "handheld" in help_result.stdout
    assert "modo touch/handheld" in help_result.stdout.lower()
    assert "tiling" in help_result.stdout

    for args in (("handheld", "-h"), ("handheld", "--help")):
        result = run_cli(env, *args)
        assert result.returncode == 0, result.stderr
        assert "Uso: kabuto handheld" in result.stdout
        assert "status" in result.stdout
        assert "side" in result.stdout
        assert "tiling" in result.stdout
        assert "apply" in result.stdout


def test_status_human_and_json_use_backend(tmp_path: Path) -> None:
    env, config, log = make_env(tmp_path)

    for args in (("handheld",), ("handheld", "status"), ("handheld", "estado")):
        result = run_cli(env, *args)
        assert result.returncode == 0, result.stderr
        assert "Modo touch/handheld: apagado" in result.stdout
        assert "Lado del notch: derecho (right)" in result.stdout
        assert "Mosaico: activado" in result.stdout

    for args in (
        ("handheld", "--json"),
        ("handheld", "status", "--json"),
        ("handheld", "--json", "status"),
    ):
        result = run_cli(env, *args)
        assert result.returncode == 0, result.stderr
        assert json.loads(result.stdout) == {
            "enabled": False,
            "side": "right",
            "tiling": True,
        }

    assert log_lines(log) == ["handheld"] * 6
    assert not (config / "handheld.json").exists()

    # El estado guardado se refleja en la salida legible.
    config.mkdir(parents=True, exist_ok=True)
    (config / "handheld.json").write_text(
        json.dumps({"enabled": True, "side": "left", "tiling": False}) + "\n",
        encoding="utf-8",
    )
    result = run_cli(env, "handheld")
    assert result.returncode == 0, result.stderr
    assert "Modo touch/handheld: activado" in result.stdout
    assert "Lado del notch: izquierdo (left)" in result.stdout
    assert "Mosaico: apagado" in result.stdout


def test_on_off_and_aliases_update_enabled(tmp_path: Path) -> None:
    env, config, log = make_env(tmp_path)

    cases = (
        ("on", "enabled=true", True),
        ("off", "enabled=false", False),
        ("activar", "enabled=true", True),
        ("desactivar", "enabled=false", False),
        ("enable", "enabled=true", True),
        ("disable", "enabled=false", False),
        ("true", "enabled=true", True),
        ("false", "enabled=false", False),
    )
    expected_log: list[str] = []
    for word, assignment, enabled in cases:
        result = run_cli(env, "handheld", word)
        assert result.returncode == 0, (word, result.stderr)
        assert read_state(config)["enabled"] is enabled
        expected = f"handheld --set {assignment}"
        expected_log.append(expected)
        assert log_lines(log) == expected_log
        label = "activado" if enabled else "apagado"
        assert f"Modo touch/handheld: {label}" in result.stdout

    # --json en una mutación devuelve el estado resultante.
    result = run_cli(env, "handheld", "on", "--json")
    assert result.returncode == 0, result.stderr
    assert json.loads(result.stdout)["enabled"] is True


def test_toggle_reads_and_alternates_enabled(tmp_path: Path) -> None:
    env, config, log = make_env(tmp_path)

    first = run_cli(env, "handheld", "toggle")
    assert first.returncode == 0, first.stderr
    assert read_state(config)["enabled"] is True
    assert log_lines(log) == ["handheld", "handheld --set enabled=true"]

    second = run_cli(env, "handheld", "alternar")
    assert second.returncode == 0, second.stderr
    assert read_state(config)["enabled"] is False
    assert log_lines(log) == [
        "handheld",
        "handheld --set enabled=true",
        "handheld",
        "handheld --set enabled=false",
    ]


def test_side_and_tiling_accept_spanish_aliases(tmp_path: Path) -> None:
    env, config, log = make_env(tmp_path)

    side_cases = (
        ("left", "left", "izquierdo (left)"),
        ("right", "right", "derecho (right)"),
        ("izquierda", "left", "izquierdo (left)"),
        ("derecha", "right", "derecho (right)"),
    )
    expected_log: list[str] = []
    for raw, side, label in side_cases:
        result = run_cli(env, "handheld", "side", raw)
        assert result.returncode == 0, (raw, result.stderr)
        assert read_state(config)["side"] == side
        assert f"Lado del notch: {label}" in result.stdout
        expected_log.append(f"handheld --set side={side}")
        assert log_lines(log) == expected_log

    tiling_cases = (
        ("off", "false", "apagado"),
        ("on", "true", "activado"),
        ("true", "true", "activado"),
        ("false", "false", "apagado"),
        ("activar", "true", "activado"),
        ("desactivar", "false", "apagado"),
    )
    for raw, value, label in tiling_cases:
        result = run_cli(env, "handheld", "tiling", raw)
        assert result.returncode == 0, (raw, result.stderr)
        assert read_state(config)["tiling"] is (value == "true")
        assert f"Mosaico: {label}" in result.stdout
        expected_log.append(f"handheld --set tiling={value}")
        assert log_lines(log) == expected_log

    json_result = run_cli(env, "handheld", "side", "izquierda", "--json")
    assert json_result.returncode == 0, json_result.stderr
    payload = json.loads(json_result.stdout)
    assert payload["side"] == "left"


def test_apply_delegates_to_backend(tmp_path: Path) -> None:
    env, _config, log = make_env(tmp_path)

    result = run_cli(env, "handheld", "apply")
    assert result.returncode == 0, result.stderr
    assert "aplicado" in result.stdout.lower()
    assert log_lines(log) == ["handheld --apply"]

    json_result = run_cli(env, "handheld", "aplicar", "--json")
    assert json_result.returncode == 0, json_result.stderr
    assert json.loads(json_result.stdout) == {
        "enabled": False,
        "side": "right",
        "tiling": True,
    }
    assert log_lines(log) == ["handheld --apply", "handheld --apply", "handheld"]

    failed_env = dict(env)
    failed_env["WM_FAIL"] = "1"
    failed = run_cli(failed_env, "handheld", "apply")
    assert failed.returncode == 1
    assert "fallo simulado de kabuto-wm" in failed.stderr


@pytest.mark.parametrize(
    ("args", "expected_code", "needle"),
    (
        (("handheld", "side", "arriba"), 2, "inválido"),
        (("handheld", "tiling", "quizas"), 2, "inválido"),
        (("handheld", "side"), 2, "Uso:"),
        (("handheld", "tiling"), 2, "Uso:"),
        (("handheld", "on", "extra"), 2, "Uso:"),
        (("handheld", "toggle", "extra"), 2, "Uso:"),
        (("handheld", "status", "extra"), 2, "Uso:"),
        (("handheld", "apply", "extra"), 2, "Uso:"),
        (("handheld", "inventado"), 2, "desconocido"),
    ),
)
def test_invalid_handheld_arguments_fail_without_touching_state(
    tmp_path: Path,
    args: tuple[str, ...],
    expected_code: int,
    needle: str,
) -> None:
    env, config, log = make_env(tmp_path)
    result = run_cli(env, *args)
    assert result.returncode == expected_code
    assert needle.lower() in result.stderr.lower()
    assert not (config / "handheld.json").exists()
    assert log_lines(log) == []


def test_backend_errors_and_missing_kabuto_wm(tmp_path: Path) -> None:
    env, _config, _log = make_env(tmp_path)
    failed_env = dict(env)
    failed_env["WM_FAIL"] = "1"
    failed = run_cli(failed_env, "handheld", "status")
    assert failed.returncode == 1
    assert "fallo simulado de kabuto-wm" in failed.stderr

    no_wm_env, _config2, _log2 = make_env(tmp_path / "no-wm", with_fake_wm=False)
    missing = run_cli(no_wm_env, "handheld")
    assert missing.returncode == 1
    assert "No se encontró kabuto-wm" in missing.stderr
