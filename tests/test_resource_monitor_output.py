"""La línea del muestreo lleva los valores que la shell consume."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path

import pytest

from tests.support.backend_helpers import build_backend

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]


def test_the_sampler_emits_nine_fields() -> None:
    """La primera línea entrega uso, perfil, temperatura y tasas de red."""
    from tests.support.tmpbase import kabuto_tmp_base, legacy_go_candidate

    if shutil.which("go") is None and not (
        (kabuto_tmp_base() / "go" / "bin" / "go").is_file()
        or legacy_go_candidate().is_file()
    ):
        pytest.skip("Go no disponible para compilar el backend")
    # El binario intermedio vive bajo $TMPDIR/kabuto-tmp (con limpieza del
    # helper), nunca en la raíz del repo: el suite completo lo volvía
    # aparecer como directorio no trackeado tras cada corrida.
    import tempfile

    outdir = Path(
        tempfile.mkdtemp(prefix="resource-monitor-", dir=kabuto_tmp_base())
    )
    binary = build_backend("kabuto-wm", outdir)
    env = os.environ | {
        "KABUTO_PROC_ROOT": "/proc",
        "KABUTO_SYSFS_ROOT": "/sys",
        "KABUTO_SYSFS": "/sys",
    }
    with pytest.raises(subprocess.TimeoutExpired) as excinfo:
        _ = subprocess.run(  # noqa: S603
            [str(binary), "watch-resources", "--interval-ms", "10"],
            capture_output=True,
            text=True,
            timeout=3,
            check=False,
            env=env,
        )
    stdout = excinfo.value.stdout
    assert stdout is not None
    # Al agotarse el tiempo, TimeoutExpired guarda bytes aunque se pida texto.
    first = stdout.decode().strip().splitlines()[0]
    data = json.loads(first)
    assert set(data) == {
        "cpu",
        "ram",
        "gpu",
        "swap",
        "net",
        "powerProfile",
        "temperature",
        "rxRate",
        "txRate",
    }
    assert len(data) == 9
    assert data["powerProfile"] in {"performance", "balanced", "power-saver"}
    assert isinstance(data["temperature"], int) and data["temperature"] >= 0
    assert isinstance(data["rxRate"], int) and data["rxRate"] >= 0
    assert isinstance(data["txRate"], int) and data["txRate"] >= 0
