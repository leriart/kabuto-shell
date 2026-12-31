"""Compila y localiza los binarios Go de wallpapers para los tests.

Los tests nunca tocan el host: la compilación usa una caché temporal bajo
``$TMPDIR/kabuto-tmp`` (ver ``tests/support/tmpbase.py``) y directorios de
salida aislados por proceso de pytest. Antes la ruta estaba hardcodeada
en ``/tmp/kabuto-tmp`` ignorando ``TMPDIR``, lo que llenaba el tmpfs.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
from pathlib import Path

try:
    from tests.support.tmpbase import (
        kabuto_tmp_base,
        legacy_go_candidate,
        register_for_cleanup,
    )
except ImportError:  # importación como módulo suelto (sys.path=tests/support)
    from tmpbase import (  # type: ignore[no-redef]
        kabuto_tmp_base,
        legacy_go_candidate,
        register_for_cleanup,
    )

REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
BACKEND_DIR = REPOSITORY_ROOT / "backend"
BINARIES = ("kabuto-wallpaper", "kabuto-kde-wallpaper")

_BIN_DIR: Path | None = None


def _go_binary() -> str:
    explicit = os.environ.get("GO", "")
    if explicit:
        return explicit
    # Preferencia: Go bajo $TMPDIR/kabuto-tmp (nueva base). Fallback de
    # solo lectura: el Go histórico en /tmp/kabuto-tmp. Luego PATH.
    for candidate in (kabuto_tmp_base() / "go" / "bin" / "go", legacy_go_candidate()):
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return str(candidate)
    found = shutil.which("go")
    if found:
        return found
    raise RuntimeError("falta Go para compilar el backend de wallpapers")


def _build_dir() -> Path:
    global _BIN_DIR
    if _BIN_DIR is not None:
        return _BIN_DIR
    base = kabuto_tmp_base()
    out = Path(tempfile.mkdtemp(prefix="kabuto-wallpaper-go-", dir=str(base)))
    register_for_cleanup(out)
    env = os.environ.copy()
    env["GOCACHE"] = str(base / "go-build-cache")
    env["GOMODCACHE"] = str(base / "go-modcache")
    go = _go_binary()
    for name in BINARIES:
        target = out / name
        result = subprocess.run(
            [go, "build", "-trimpath", "-o", str(target), f"./cmd/{name}"],
            cwd=BACKEND_DIR,
            env=env,
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
        if result.returncode != 0:
            raise RuntimeError(
                f"no se pudo compilar {name}: {result.stderr or result.stdout}"
            )
    _BIN_DIR = out
    return out


def binary(name: str) -> Path:
    if name not in BINARIES:
        raise ValueError(f"binario desconocido: {name}")
    return _build_dir() / name
