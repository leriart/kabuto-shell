"""Base temporal compartida de los tests que compilan Go.

Antes cada helper hardcodeaba ``/tmp/kabuto-tmp`` ignorando ``TMPDIR``:
en máquinas donde ``/tmp`` es un tmpfs pequeño (1,2 G en Steam Deck) la
caché de Go llenaba el tmpfs y la suite completa fallaba con
``no space left on device`` al copiar el binario recién compilado, aunque
el run se lanzara con ``TMPDIR=...`` en disco.

Este módulo centraliza la ruta: siempre ``$TMPDIR/kabuto-tmp`` (con
fallback a ``/tmp/kabuto-tmp`` si ``TMPDIR`` no está definido). La
escritura (``mkdtemp``, ``GOCACHE``, ``GOMODCACHE``) debe ir siempre bajo
esta base. La *lectura* de un Go preinstalado en el directorio antiguo
sigue siendo válida como fallback de búsqueda (ver
:func:`legacy_go_candidate`), pero nunca se escribe ahí si ``TMPDIR``
apunta a otro sitio.

El directorio por proceso de cada helper se registra con ``atexit`` para
borrarlo al terminar pytest y no acumular basura entre runs.
"""

from __future__ import annotations

import atexit
import os
import shutil
from pathlib import Path

# Ruta histórica hardcodeada. Solo se usa para *buscar* un Go ya
# instalado ahí (fallback); la escritura nunca va a esta ruta cuando
# TMPDIR apunta a otro directorio.
LEGACY_TMP_BASE = Path("/tmp/kabuto-tmp")

_REGISTERED: set[Path] = set()


def kabuto_tmp_base() -> Path:
    """Devuelve ``$TMPDIR/kabuto-tmp`` creando el directorio si falta."""
    base = Path(os.environ.get("TMPDIR", "/tmp")) / "kabuto-tmp"
    base.mkdir(parents=True, exist_ok=True)
    return base


def legacy_go_candidate() -> Path:
    """Ruta del Go preinstalado en el directorio histórico (solo lectura)."""
    return LEGACY_TMP_BASE / "go" / "bin" / "go"


def register_for_cleanup(path: Path) -> Path:
    """Registra *path* para borrarlo con ``atexit`` (idempotente)."""
    resolved = path
    if resolved not in _REGISTERED:
        _REGISTERED.add(resolved)

        def _cleanup(target: Path = resolved) -> None:
            shutil.rmtree(target, ignore_errors=True)

        atexit.register(_cleanup)
    return path
