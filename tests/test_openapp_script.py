"""Contrato mínimo tras portar openapp.sh a `kabuto-wm open-app`.

El lanzador de aplicaciones vivía en `modules/secondmenu/openapp.sh`: buscaba
el .desktop por su id en las rutas XDG/Flatpak y lo lanzaba fuera del cgroup
de la shell. Ese comportamiento se portó a Go en
`backend/cmd/kabuto-wm/openapp.go` (`kabuto-wm open-app <id> [args…]`), donde
lo cubren los tests Go de `openapp_test.go`.

Este fichero ya no ejecuta ningún script shell: fija que el .sh no existe y
que el Go conserva los literales clave del contrato (validación del id,
resolución de rutas, `gapplication launch` para DBusActivatable, `gio launch`
con la ruta completa, respaldo `kstart --application` y scope systemd).
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
OPEN_APP_SH = REPOSITORY_ROOT / "modules" / "secondmenu" / "openapp.sh"
OPEN_APP_GO = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "openapp.go"


def test_openapp_sh_no_longer_exists() -> None:
    """El script shell fue portado a Go: el .sh ya no existe."""
    assert not OPEN_APP_SH.exists(), (
        "modules/secondmenu/openapp.sh debe borrarse: lo sustituye "
        "kabuto-wm open-app (openapp.go)"
    )


def test_go_open_app_preserves_the_launch_contract() -> None:
    """openapp.go existe y conserva los literales clave del antiguo script."""
    assert OPEN_APP_GO.exists(), "falta backend/cmd/kabuto-wm/openapp.go"
    contents = OPEN_APP_GO.read_text(encoding="utf-8")

    # Validación del id: ni rutas ni metacaracteres.
    assert re.search(r"A-Za-z0-9\._-", contents), (
        "el id debe validarse con la regex de entrada"
    )
    assert "openAppEntryPattern" in contents
    # Prefijo application: y reparación de sesión X11.
    assert "application:" in contents
    assert "XAUTHORITY" in contents and "DISPLAY" in contents
    # Resolución en las rutas de aplicaciones, incluidas Flatpak.
    assert "/usr/share/applications" in contents
    assert "flatpak" in contents, "las rutas de Flatpak deben buscarse"
    # DBusActivatable por gapplication launch; el resto por gio con ruta.
    assert "gapplication" in contents and '"launch"' in contents
    assert "DBusActivatable" in contents
    assert '"gio"' in contents
    # Respaldo kstart cuando el .desktop no está en disco.
    assert '"kstart"' in contents and '"--application"' in contents
    # Fuera del cgroup: scope systemd propio.
    assert "systemd-run" in contents and "--scope" in contents
