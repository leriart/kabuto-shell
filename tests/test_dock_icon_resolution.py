"""Iconos del dock sin recortes ni círculos del tema activo.

El tema de KDE puede ser Tela-circle (glifos redondos): el dock debe resolver
la identidad de cada app contra un índice de temas rectangulares (Papirus,
Breeze, Adwaita, hicolor y exports de Flatpak) antes de caer al tema del
sistema. Así los iconos se ven completos y su forma no la impone el tema
circular de la sesión.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
RESOLVER = REPOSITORY_ROOT / "modules" / "icons" / "IconResolver.qml"
DOCK_APP = REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml"


def test_resolver_declares_non_circular_app_theme_order() -> None:
    contents = RESOLVER.read_text(encoding="utf-8")
    match = re.search(
        r"readonly property var appIconThemeOrder:\s*\[(.*?)\]",
        contents,
        re.S,
    )
    assert match is not None
    order = re.findall(r'"([^"]+)"', match.group(1))

    assert order.index("Papirus-Dark") < order.index("hicolor")
    assert "Papirus" in order
    assert "breeze-dark" in order
    assert "breeze" in order
    assert "Adwaita" in order
    assert all("circle" not in theme.lower() for theme in order)


def test_resolver_indexes_user_system_and_flatpak_icon_exports() -> None:
    contents = RESOLVER.read_text(encoding="utf-8")

    assert "readonly property var appIconRoots:" in contents
    assert 'data + "/icons"' in contents
    assert 'home + "/.icons"' in contents
    assert 'XDG_DATA_DIRS' in contents
    assert 'flatpak/exports/share/icons/hicolor' in contents
    assert '/var/lib/flatpak/exports/share/icons/hicolor' in contents
    # Los iconos de apps ya no esperan a un proceso de indexado asíncrono:
    # se resuelven por candidatos directos en el primer fotograma.
    assert "id: appIconScan" not in contents
    assert "appIconsScanned" not in contents
    assert "appScanMap" not in contents
    assert "function appThemeIconPath(name)" in contents
    assert "function appIndexedByName(name)" in contents
    assert "readonly property var appIconThemeRoots:" in contents
    assert "readonly property var appIconProbeSuffixes:" in contents


def test_resolver_exposes_app_icon_with_system_fallback() -> None:
    contents = RESOLVER.read_text(encoding="utf-8")

    assert "function appIcon(name)" in contents
    assert "function appThemeIconPath(name)" in contents
    assert "function appIndexedByName(name)" in contents
    assert "IconNames.candidates(name)" in contents
    assert "Quickshell.iconPath(path, true)" in contents
    assert "Qt.resolvedUrl(path)" in contents
    assert "root.appIndexedByName(raw)" in contents
    assert "return root.resolved(raw);" in contents
    assert 'if (kind === "url")' in contents
    assert 'if (kind === "path")' in contents
    # El probe directo replica el ranking de IconNames.iconRank y prefiere
    # los temas rectangulares antes que el tema circular de la sesión.
    assert "IconNames.iconRank(" in contents
    assert "root.appIconThemeRoots" in contents
    assert "appIconThemeOrder" in contents
    # El primer candidato que exista gana: no se elige un alias con mejor
    # rank que el icono exacto de la entrada .desktop.
    function_start = contents.index("function appIndexedByName(name)")
    function_end = contents.index("function appIcon(name)", function_start)
    function_block = contents[function_start:function_end]
    assert "root.appThemeIconPath(names[i])" in function_block
    assert "return found;" in function_block
    assert "iconRank" not in function_block


def test_dock_uses_app_icon_resolution_and_never_returns_empty() -> None:
    contents = DOCK_APP.read_text(encoding="utf-8")
    match = re.search(
        r"function iconSourceFromCandidates\(\)\s*\{(.*?)\n\}",
        contents,
        re.S,
    )
    assert match is not None
    body = match.group(1)

    assert "IconResolver.appIcon(" in body
    assert "IconResolver.resolved(" not in body
    assert "IconResolver.source(" not in body
    assert 'IconResolver.appIcon("application-x-executable")' in body
    # Sin puerta de espera: el icono correcto se resuelve de una vez.
    assert "IconResolver.appIconsScanned" not in contents
    assert "readonly property string iconSource: iconSourceFromCandidates()" in contents
    assert "asynchronous: false" in contents
