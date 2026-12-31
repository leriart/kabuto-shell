"""El adaptador de dock.json del lanzador conserva todas las claves del dock.

AppMenu escribe dock.json con ``writeAdapter()`` al anclar o desanclar una app.
Si su JsonAdapter no declara una clave que sí usan Dock.qml/IntegratedDock.qml,
la reescritura la borra. Además, cuando el archivo no existe o no trae
``pinned``, debe partir de las ancladas de fábrica de DockEntries.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
INTEGRATED = REPOSITORY_ROOT / "modules" / "dock" / "IntegratedDock.qml"


def _source(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _matching_brace(contents: str, open_index: int) -> int:
    depth = 0
    index = open_index
    while index < len(contents):
        char = contents[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index
        index += 1
    raise AssertionError("llave sin cerrar")


def _pins_adapter(contents: str) -> str:
    marker = "id: pinsAdapter"
    at = contents.index(marker)
    start = contents.rfind("JsonAdapter {", 0, at)
    assert start >= 0, "no se encuentra el JsonAdapter pinsAdapter"
    end = _matching_brace(contents, contents.index("{", start))
    return contents[start : end + 1]


def _properties(adapter: str) -> dict[str, tuple[str, str]]:
    found: dict[str, tuple[str, str]] = {}
    for match in re.finditer(
        r"^\s*property\s+(\w+)\s+(\w+)\s*:\s*(.+?)\s*$", adapter, re.MULTILINE
    ):
        kind, name, default = match.groups()
        found[name] = (kind, default)
    return found


def test_app_menu_adapter_declares_every_dock_json_key() -> None:
    app_menu = _properties(_pins_adapter(_source(APP_MENU)))
    dock = _properties(_pins_adapter(_source(DOCK)))
    integrated = _properties(_pins_adapter(_source(INTEGRATED)))

    assert set(dock) == set(integrated)
    missing = sorted(set(dock) - set(app_menu))
    assert not missing, f"AppMenu borraría de dock.json: {missing}"

    for key in (
        "dockPinned",
        "dockScale",
        "dockRecolor",
        "dockRecolorStrength",
        "dockIconStyle",
    ):
        assert app_menu[key] == dock[key], f"default distinto para {key}"


def test_app_menu_uses_factory_pinned_apps_when_file_has_no_list() -> None:
    menu = _source(APP_MENU)
    adapter = _pins_adapter(menu)

    # test_dock_recolor_settings fija el literal del adaptador; el valor de
    # fábrica se adopta al cargar si dock.json no trae una lista "pinned".
    assert "property var pinned: []" in adapter
    assert 'import "../dock/DockEntries.js" as DockEntries' in menu
    assert "DockEntries.defaultPinnedApps()" in menu
    assert "onLoaded: root.adoptPinnedDefaults()" in menu
    assert "onLoadFailed: root.adoptPinnedDefaults()" in menu
    adopt = menu.split("function adoptPinnedDefaults()", 1)[1].split(
        "\n    }", 1
    )[0]
    assert "pinsAdapter.pinned = DockEntries.defaultPinnedApps();" in adopt
    assert "Array.isArray(parsed.pinned)" in adopt
