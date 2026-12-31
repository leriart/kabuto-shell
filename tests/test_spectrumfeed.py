"""Contrato del sampler del espectro del modo compacto de Música.

``kabuto-spectrumfeed`` (backend Go) es una adaptación del ``wavefeed.py`` del
plugin de Noctalia: arranca cava con salida raw a un FIFO y publica 128
valores en ``waves.json``.
"""

from __future__ import annotations

import json
import os
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture(scope="module")
def sampler(tmp_path_factory: pytest.TempPathFactory) -> Path:
    return build_backend(
        "kabuto-spectrumfeed", tmp_path_factory.mktemp("spectrumfeed-bin")
    )


def _cli(
    sampler: Path, *args: str, input_bytes: bytes = b""
) -> subprocess.CompletedProcess[bytes]:
    # Sin XDG_RUNTIME_DIR el sampler usa el fallback del datadir; así el
    # test es determinista con y sin tmpfs de sesión (runtimeWavesPath).
    env = {key: value for key, value in os.environ.items()
           if key != "XDG_RUNTIME_DIR"}
    return subprocess.run(  # noqa: S603
        [str(sampler), *args],
        input=input_bytes,
        capture_output=True,
        check=False,
        timeout=10,
        env=env,
    )


def _normalize(
    sampler: Path, frame: list[int], reference: float
) -> tuple[list[int], float]:
    result = _cli(
        sampler,
        "--normalize",
        input_bytes=json.dumps(
            {"frame": frame, "reference": reference}
        ).encode(),
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)
    return payload["frame"], payload["reference"]


def test_the_cava_config_asks_for_128_bars(sampler: Path) -> None:
    """Cava publica 128 bandas: una por barra sólida independiente."""
    result = _cli(sampler, "--cava-config", "/tmp/prueba.fifo")
    config = result.stdout.decode()

    assert result.returncode == 0
    assert "bars = 128" in config


def test_the_cava_config_writes_raw_8_bit_to_the_fifo(
    sampler: Path, tmp_path: Path
) -> None:
    """La salida es raw, 8 bits, mono, al FIFO indicado."""
    fifo = tmp_path / "prueba.fifo"
    result = _cli(sampler, "--cava-config", str(fifo))
    config = result.stdout.decode()

    assert "method = raw" in config
    assert f"raw_target = {fifo}" in config
    assert "bit_format = 8bit" in config
    assert "channels = mono" in config
    assert "mono_option = average" in config


def test_the_state_files_live_in_the_datadir(
    sampler: Path, tmp_path: Path
) -> None:
    """Config, FIFO y waves viven juntos en el datadir pedido (fallback
    sin $XDG_RUNTIME_DIR; con runtime dir waves.json va al tmpfs)."""
    result = _cli(sampler, "--paths", str(tmp_path))
    payload = json.loads(result.stdout)

    assert payload["conf"] == str(tmp_path / "cava.conf")
    assert payload["fifo"] == str(tmp_path / "cava.fifo")
    assert payload["waves"] == str(tmp_path / "waves.json")
    assert payload["wave"] == str(tmp_path / "wave.json")


def test_normalize_lifts_a_quiet_frame_to_full_scale(sampler: Path) -> None:
    """Con el volumen bajo el pico tiene que llegar arriba."""
    frame, reference = _normalize(sampler, [10, 20, 5], 0.0)

    assert max(frame) == 255
    assert reference == 20


def test_normalize_keeps_the_shape_of_the_frame(sampler: Path) -> None:
    frame, _ = _normalize(sampler, [10, 20, 5], 0.0)

    assert frame == [128, 255, 64]


def test_normalize_treats_silence_as_zero(sampler: Path) -> None:
    """Sin música no se amplifica el ruido de fondo."""
    frame, reference = _normalize(sampler, [3, 1, 0], 200.0)

    assert frame == [0, 0, 0]
    assert reference == 0.0


def test_normalize_holds_the_reference_across_frames(sampler: Path) -> None:
    """Un golpe fuerte mantiene la escala un momento: evita el bombeo."""
    _, reference = _normalize(sampler, [200, 100], 0.0)
    quiet, reference = _normalize(sampler, [40, 20], reference)

    assert reference > 40
    assert max(quiet) < 255


def test_normalize_raises_the_reference_gradually(sampler: Path) -> None:
    """Un golpe fuerte no debe cambiar la escala de golpe: da tirones."""
    _, reference = _normalize(sampler, [200] * 32, 100.0)

    assert 100 < reference < 200


def test_publish_deduplicates_identical_frames_with_a_flat_heartbeat(
    sampler: Path, tmp_path: Path
) -> None:
    """El backend no reescribe waves.json si el frame no cambia.

    En silencio cava repite el mismo frame a 30 fps: sin deduplicación
    cada frame reescribía el archivo y despertaba a los FileView. Con el
    frame idéntico sólo se republica por heartbeat (1 s como máximo) para
    que `ts` no quede congelado; wave.json y el protocolo no cambian.
    """
    main_go = (
        REPOSITORY_ROOT
        / "backend"
        / "cmd"
        / "kabuto-spectrumfeed"
        / "main.go"
    ).read_text(encoding="utf-8")

    assert "wavesHeartbeatInterval = time.Second" in main_go
    assert "sameInts(lastPublishedSpec, spec)" in main_go
    assert "now.Sub(lastPublishedAt) < wavesHeartbeatInterval" in main_go
    assert "lastPublishedOk" in main_go
    assert "writeWavesFileAtomic" in main_go
    # La primera publicación es obligatoria: el estado arranca vacío.
    assert "lastPublishedSpec = nil" in main_go
    # La deduplicación vive bajo el mismo lock de publicación.
    publish = main_go.split("func publish(", 1)[1].split("\n}\n", 1)[0]
    assert "publishLock.Lock()" in publish
    assert "sameInts" in publish
    # wave.json no se toca desde el camino de waves.
    wave_go = (
        REPOSITORY_ROOT
        / "backend"
        / "cmd"
        / "kabuto-spectrumfeed"
        / "wave.go"
    ).read_text(encoding="utf-8")
    assert "wavesHeartbeatInterval" not in wave_go
    assert "sameInts" not in wave_go


def test_split_frames_takes_whole_frames_and_keeps_the_remainder(
    sampler: Path,
) -> None:
    """La lectura no bloqueante puede dejar medio frame: no se pierde."""
    result = _cli(
        sampler, "--split-frames", "128", input_bytes=bytes(range(140))
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    assert payload["frames"] == [list(range(128))]
    assert payload["rest"] == list(range(128, 140))
