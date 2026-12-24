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
    # El índice de apps es un segundo find en streaming, no bloquea el arranque.
    assert "id: appIconScan" in contents
    assert "maxdepth 4" in contents
    assert "SplitParser" in contents
    assert "appIconScan.running = true" in contents


def test_resolver_exposes_app_icon_with_system_fallback() -> None:
    contents = RESOLVER.read_text(encoding="utf-8")

    assert "function appIndexedByName(name)" in contents
    assert "function appIcon(name)" in contents
    assert "IconNames.iconRank(indexed, root.appIconThemeOrder)" in contents
    assert "root.appIndexedByName(raw)" in contents
    assert "return root.resolved(raw);" in contents
    assert 'if (kind === "url")' in contents
    assert 'if (kind === "path")' in contents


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
