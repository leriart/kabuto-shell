"""Compila y localiza los binarios Go del backend para las pruebas."""

from __future__ import annotations

import atexit
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from tests.support.tmpbase import (
    kabuto_tmp_base,
    legacy_go_candidate,
    register_for_cleanup,
)

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
_BUILD_DIR: Path | None = None
_BINARIES: dict[str, Path] = {}


def _cleanup_build_dir() -> None:
    if _BUILD_DIR is not None:
        shutil.rmtree(_BUILD_DIR, ignore_errors=True)


atexit.register(_cleanup_build_dir)


def _go_executable() -> str:
    override = os.environ.get("GO", "").strip()
    if override:
        return override
    # Preferencia: Go bajo $TMPDIR/kabuto-tmp (nueva base). Fallback de
    # solo lectura: el Go histórico en /tmp/kabuto-tmp. Luego PATH.
    for candidate in (kabuto_tmp_base() / "go" / "bin" / "go", legacy_go_candidate()):
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)
    found = shutil.which("go")
    if found:
        return found
    raise RuntimeError("falta Go para compilar el backend")


def backend_binary(name: str) -> Path:
    """Compila ``backend/cmd/<name>`` una vez por proceso y devuelve su ruta."""
    cached = _BINARIES.get(name)
    if cached is not None and cached.is_file():
        return cached
    global _BUILD_DIR
    if _BUILD_DIR is None:
        base = kabuto_tmp_base()
        _BUILD_DIR = Path(
            tempfile.mkdtemp(prefix="kabuto-backend-", dir=str(base))
        )
        register_for_cleanup(_BUILD_DIR)
    output = _BUILD_DIR / name
    env = os.environ.copy()
    env.setdefault("GOCACHE", str(kabuto_tmp_base() / "go-build-cache"))
    env.setdefault("GOMODCACHE", str(kabuto_tmp_base() / "go-modcache"))
    result = subprocess.run(
        [
            _go_executable(),
            "build",
            "-trimpath",
            "-o",
            str(output),
            f"./cmd/{name}",
        ],
        cwd=str(REPOSITORY_ROOT / "backend"),
        env=env,
        capture_output=True,
        text=True,
        timeout=180,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(
            f"no se pudo compilar {name}: {result.stderr or result.stdout}"
        )
    _BINARIES[name] = output
    return output
