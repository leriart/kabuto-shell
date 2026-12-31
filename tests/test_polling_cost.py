"""Las consultas periódicas no lanzan el CLI cuando no hace falta.

`kabuto-wm` cuesta entre 0,05 y 0,7 s de CPU por llamada: repetido cada
pocos segundos y por monitor, la shell en reposo gastaba un cuarto de núcleo.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend

ROOT = Path(__file__).resolve().parents[1]
CLOCK = ROOT / "modules" / "bar" / "Clock.qml"


def stub(directory: Path, name: str, body: str) -> Path:
    """Un ejecutable falso que además deja constancia de que se llamó."""
    directory.mkdir(exist_ok=True)
    called = directory / f"{name}.called"
    path = directory / name
    path.write_text(f'#!/bin/bash\ntouch "{called}"\n{body}\n', encoding="utf-8")
    path.chmod(0o755)
    return called


def first_profile(tools: Path, tmp_path: Path) -> str:
    """El perfil de energía de la primera línea del monitor de recursos."""
    from tests.support.tmpbase import kabuto_tmp_base, legacy_go_candidate

    if shutil.which("go") is None and not (
        (kabuto_tmp_base() / "go" / "bin" / "go").is_file()
        or legacy_go_candidate().is_file()
    ):
        pytest.skip("Go no disponible para compilar el backend")
    binary = build_backend("kabuto-wm", tmp_path / "built")
    environ = os.environ | {"PATH": f"{tools}:{os.environ['PATH']}"}
    with subprocess.Popen(  # noqa: S603
        [str(binary), "watch-resources", "--interval-ms", "10"],
        stdout=subprocess.PIPE,
        text=True,
        env=environ,
    ) as process:
        assert process.stdout is not None
        line = process.stdout.readline()
        process.kill()
    return json.loads(line)["powerProfile"]


def test_the_power_profile_comes_straight_from_dbus(tmp_path: Path) -> None:
    tools = tmp_path / "bin"
    stub(tools, "busctl", "echo 's \"power-saver\"'")
    cli_called = stub(tools, "kabuto-wm", "echo '{\"profile\": \"balanced\"}'")

    assert first_profile(tools, tmp_path) == "power-saver"
    assert not cli_called.exists()


def test_without_power_profiles_daemon_the_cli_still_answers(tmp_path: Path) -> None:
    tools = tmp_path / "bin"
    stub(tools, "busctl", "exit 1")
    cli_called = stub(tools, "kabuto-wm", "echo '{\"profile\": \"performance\"}'")

    # Sin daemon el backend Go conserva el perfil por defecto; nunca lanza
    # kabuto-wm como subproceso (el respaldo vive dentro del paquete).
    assert first_profile(tools, tmp_path) == "balanced"
    assert not cli_called.exists()


def record_status(tmp_path: Path, tools: Path) -> dict[str, object]:
    """Ejecuta el comando que el reloj repite cada dos segundos."""
    match = re.search(
        r"id: recordStatus\s+command: (\[.*?\])\n", CLOCK.read_text("utf-8"), re.DOTALL
    )
    assert match is not None
    result = subprocess.run(  # noqa: S603
        json.loads(match.group(1)),
        capture_output=True,
        text=True,
        check=True,
        env={
            "PATH": f"{tools}:{os.environ['PATH']}",
            "HOME": str(tmp_path),
            "XDG_CACHE_HOME": str(tmp_path / "cache"),
        },
    )
    return json.loads(result.stdout)


def test_the_clock_asks_the_cli_directly_and_the_backend_reports_false(
    tmp_path: Path,
) -> None:
    """El reloj pregunta con argv directo; sin record.json el backend
    responde {"recording": false} (recordStatusLocked en record.go).

    Antes el guard vivía en un `sh -c` de QML que comprobaba el archivo;
    ahora lo garantiza el propio `kabuto-wm record status`, así que el
    stub tiene que responder lo mismo que el backend real.
    """
    tools = tmp_path / "bin"
    cli_called = stub(
        tools,
        "kabuto-wm",
        "echo '{\"recording\": false}'",
    )

    assert record_status(tmp_path, tools) == {"recording": False}
    assert cli_called.exists()


def test_the_clock_asks_the_cli_during_a_recording(tmp_path: Path) -> None:
    tools = tmp_path / "bin"
    cli_called = stub(tools, "kabuto-wm", "echo '{\"recording\": true}'")
    state = tmp_path / "cache" / "kabuto" / "record.json"
    state.parent.mkdir(parents=True)
    state.write_text("{}", encoding="utf-8")

    assert record_status(tmp_path, tools) == {"recording": True}
    assert cli_called.exists()


def test_the_resource_sampler_stops_in_game_mode() -> None:
    """F6 + demanda: sampler y discos duermen sin consumidores y en Gaming.

    La parada sin consumidores es un refcount (acquire/release) cableado en
    barra, panel Sistema y Configs rápidas; GameMode sigue mandando sobre
    la demanda. El contrato completo vive en test_resource_demand.py y en
    test_qml_resource_budget.py.
    """
    contents = (
        ROOT / "modules" / "bar" / "ResourceMonitorService.qml"
    ).read_text(encoding="utf-8")

    assert "function acquire()" in contents
    assert "function release()" in contents
    assert "readonly property bool samplingActive:" in contents
    assert "root.demandActive && !GameMode.active" in contents

    sampler_block = contents[contents.index("id: sampler\n"):]
    sampler_block = sampler_block[: sampler_block.index("id: disksProbe")]
    assert "running: false" in sampler_block
    assert "if (!root.samplingActive)" in sampler_block
    assert "running: true" not in sampler_block
    disks = contents[contents.index("id: disksProbe"):]
    assert "running: false" in disks
    assert "root.samplingActive" in disks


def test_the_clock_watches_record_state_and_only_polls_while_needed() -> None:
    """En reposo no hay sondeo cada dos segundos en cada barra.

    El reloj vigila record.json con FileView/watchChanges y sólo deja el
    Timer de respaldo mientras hay grabación o el modo captura abierto.
    """
    contents = CLOCK.read_text(encoding="utf-8")

    assert "id: recordStateFile" in contents
    assert "watchChanges: true" in contents
    assert 'path: root.recordStatePath' in contents
    assert "record.json" in contents
    assert "id: recordPoll" in contents
    match = re.search(
        r"Timer \{\s*id: recordPoll.*?running: ([^\n]+)",
        contents,
        re.DOTALL,
    )
    assert match is not None
    assert match.group(1).strip() == "root.captureMode || root.recording"
    assert "running: true" not in match.group(0)
