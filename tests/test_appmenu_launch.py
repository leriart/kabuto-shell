"""Las apps se lanzan con `kabuto-wm open-app`, que resuelve el .desktop por su id.

`gio launch` trata su argumento como una RUTA, no como un id de .desktop:
`gio launch nuvio.desktop` busca `./nuvio.desktop` en el directorio actual y
falla con "No se pudo cargar «...»: No existe el archivo". Añadir la extensión
no arregla nada: el problema no es el nombre, es que gio no busca en las rutas
XDG de aplicaciones (ni en las de Flatpak, que viven fuera de ellas).

Por eso el dock y el menú central delegan en `kabuto-wm open-app`
(backend/cmd/kabuto-wm/openapp.go), que busca el archivo en todas las rutas de
aplicaciones y le pasa a gio la ruta completa. El antiguo `openapp.sh` fue
portado a Go y ya no existe.

El menú central usa siempre `kabuto-wm open-app` cuando la entrada tiene id,
aunque traiga `execute()`: ese método lanza la app dentro del cgroup del
servicio y systemd se la lleva al reiniciar la shell. open-app la abre en su
propio scope para que sobreviva.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
INTEGRATED_DOCK = REPOSITORY_ROOT / "modules" / "dock" / "IntegratedDock.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
OPEN_APP_SH = REPOSITORY_ROOT / "modules" / "secondmenu" / "openapp.sh"
OPEN_APP_GO = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-wm" / "openapp.go"

# argv Go que deben usar los cuatro llamantes.
GO_ARGV = ('["kabuto-wm", "open-app"')


def _function_body(source: str, name: str) -> str:
    pattern = (
        "function " + name + r"\([^)]*\)[^{]*\{(.*?)\n    \}"
    )
    match = re.search(pattern, source, re.DOTALL)
    assert match is not None, f"no se encuentra {name}"
    return match.group(1)


def launch_function() -> str:
    return _function_body(APP_MENU.read_text(encoding="utf-8"), "launchEntry")


def dock_launch_function() -> str:
    return _function_body(DOCK.read_text(encoding="utf-8"), "launch")


def integrated_dock_launch_function() -> str:
    return _function_body(INTEGRATED_DOCK.read_text(encoding="utf-8"), "launch")


def _strip_comments(source: str) -> str:
    """Deja el código sin comentarios: los tests miran lo que se ejecuta."""
    without_block = re.sub(r"/\*.*?\*/", "", source, flags=re.DOTALL)
    return re.sub(r"//.*", "", without_block)


def test_the_app_menu_delegates_in_kabuto_wm_open_app() -> None:
    """El menú central lanza con kabuto-wm open-app, no con gio y un id pelado."""
    body = _strip_comments(launch_function())

    assert GO_ARGV in body, (
        "el menú debe lanzar con kabuto-wm open-app: gio launch trata el id "
        "como ruta"
    )
    assert "openAppScript" not in body, (
        "el menú ya no debe resolver openapp.sh: la vía es kabuto-wm open-app"
    )
    assert '"gio"' not in body, (
        "gio launch no busca en las rutas XDG: deja de usarse en el respaldo"
    )


def test_the_app_menu_launches_ids_before_execute() -> None:
    """Con id se va siempre por kabuto-wm open-app, no por execute().

    execute() lanza el proceso dentro del cgroup de kabuto-shell.service:
    al reiniciar la shell, systemd mata el cgroup entero y la app se cierra.
    """
    body = _strip_comments(launch_function())

    assert re.search(r"if\s*\(\s*entry\.id\s*\)", body), (
        "la rama de entry.id debe ir primero: es la que saca la app del cgroup"
    )
    assert body.index("entry.id") < body.index("entry.execute"), (
        "entry.execute sólo puede quedar como respaldo sin id"
    )
    assert GO_ARGV in body.split("entry.execute", 1)[0], (
        "la rama de entry.id debe lanzar kabuto-wm open-app"
    )


def test_the_app_menu_keeps_execute_without_id() -> None:
    """Sin id no hay .desktop que resolver: queda el método directo."""
    body = _strip_comments(launch_function())

    assert re.search(
        r"else if\s*\(\s*typeof entry\.execute === \"function\"\s*\)", body
    ), "la rama sin id debe conservar entry.execute()"
    assert "entry.execute();" in body


def test_the_dock_menu_actions_are_scoped_out_of_the_shell_cgroup() -> None:
    """Las acciones del .desktop (nueva ventana, etc.) también van en scope.

    DockMenu las lanzaba con action.execute(), dentro del cgroup del
    servicio: al reiniciar la shell se cerraban igual que las apps.
    """
    dock_menu = (
        REPOSITORY_ROOT / "modules" / "dock" / "DockMenu.qml"
    ).read_text(encoding="utf-8")
    launch = _strip_comments(_function_body(dock_menu, "launchAction"))
    activate = _strip_comments(_function_body(dock_menu, "activate"))

    assert '"systemd-run"' in launch
    assert '"--scope"' in launch
    assert "action.execute" not in launch
    assert "action.execute" not in activate
    assert "launchAction(entry.action)" in activate


def test_the_app_menu_still_adds_the_desktop_extension() -> None:
    """kabuto-wm open-app recibe el id con extensión."""
    body = launch_function()

    assert re.search(r'"\.desktop"', body), (
        "el id debe llegar con la extensión .desktop"
    )


def test_the_dock_delegates_in_kabuto_wm_open_app() -> None:
    """El dock lanza las apps ancladas con kabuto-wm open-app."""
    body = _strip_comments(dock_launch_function())

    assert GO_ARGV in body, (
        "el dock debe lanzar con kabuto-wm open-app: gio launch trata el id "
        "como ruta"
    )
    assert "openAppScript" not in body
    assert not re.search(r'"gio",\s*"launch"', body), (
        "el dock no debe llamar a gio launch con el id pelado"
    )


def test_the_integrated_dock_delegates_in_kabuto_wm_open_app() -> None:
    """El dock integrado usa el mismo respaldo Go que el dock clásico."""
    body = _strip_comments(integrated_dock_launch_function())

    assert GO_ARGV in body, (
        "el dock integrado debe lanzar con kabuto-wm open-app"
    )
    assert "openAppScript" not in body
    assert not re.search(r'"gio",\s*"launch"', body)


def test_all_callers_use_the_same_go_open_app() -> None:
    """AppMenu, ambos docks y SecondMenu comparten el argv Go, sin script."""
    sources = {
        APP_MENU: APP_MENU.read_text(encoding="utf-8"),
        DOCK: DOCK.read_text(encoding="utf-8"),
        INTEGRATED_DOCK: INTEGRATED_DOCK.read_text(encoding="utf-8"),
        SECOND_MENU: SECOND_MENU.read_text(encoding="utf-8"),
    }
    for path, source in sources.items():
        assert GO_ARGV in source, f"{path.name}: falta el argv kabuto-wm open-app"
        assert "openAppScript" not in source, (
            f"{path.name}: no debe quedar la propiedad openAppScript"
        )
        assert "openapp.sh" not in source, (
            f"{path.name}: no debe quedar referencia a openapp.sh"
        )


def test_second_menu_opens_notifications_with_go_open_app() -> None:
    """SecondMenu lanza la app de la notificación con kabuto-wm open-app."""
    body = _strip_comments(
        _function_body(SECOND_MENU.read_text(encoding="utf-8"), "openNotificationApp")
    )

    assert 'openAppProc.command = ["kabuto-wm", "open-app", entry]' in body, (
        "openNotificationApp debe usar kabuto-wm open-app sin bash"
    )
    assert '"bash"' not in body


def test_openapp_script_no_longer_exists() -> None:
    """openapp.sh fue portado a kabuto-wm open-app: el .sh ya no existe."""
    assert not OPEN_APP_SH.exists(), (
        "modules/secondmenu/openapp.sh debe borrarse: lo sustituye openapp.go"
    )
    assert OPEN_APP_GO.exists(), "falta backend/cmd/kabuto-wm/openapp.go"
    go_source = OPEN_APP_GO.read_text(encoding="utf-8")
    # Literales clave del contrato portado (cubiertos en detalle en Go):
    # validación del id, resolución de rutas, gapplication para
    # DBusActivatable, gio con ruta completa y scope systemd.
    assert "openAppEntryPattern" in go_source
    assert "gapplication" in go_source and '"launch"' in go_source
    assert '"gio"' in go_source
    assert '"kstart"' in go_source and '"--application"' in go_source
    assert "--scope" in go_source and "systemd-run" in go_source
