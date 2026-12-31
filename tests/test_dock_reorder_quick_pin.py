"""Reordenar apps ancladas y anclar/desanclar desde el menú de apps.

El menú contextual del dock ofrece mover la app una posición a izquierda/
derecha (o arriba/abajo en columna), y la cuadrícula del menú de apps añade
un botón rápido de anclaje en la esquina de cada tarjeta.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_TILE = REPOSITORY_ROOT / "modules" / "appmenu" / "AppTile.qml"
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
DOCK_MENU = REPOSITORY_ROOT / "modules" / "dock" / "DockMenu.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
INTEGRATED = REPOSITORY_ROOT / "modules" / "dock" / "IntegratedDock.qml"


def test_the_tile_has_a_quick_pin_badge() -> None:
    contents = APP_TILE.read_text(encoding="utf-8")

    assert "property bool pinned: false" in contents
    assert "signal pinToggled()" in contents
    assert "id: pinBadge" in contents
    assert 'name: "star"' in contents
    assert "root.pinToggled();" in contents
    # El signo + son dos trazos, no un glifo de texto.
    assert "★" not in contents
    assert 'text: "+"' not in contents


def test_app_menu_wires_pin_state_and_labels() -> None:
    contents = APP_MENU.read_text(encoding="utf-8")

    assert contents.count("pinned: root.isPinned(modelData)") == 2
    assert contents.count("onPinToggled: root.togglePin(modelData)") == 2
    assert "Quitar del dock" in contents
    assert "Anclar al dock" in contents
    assert '? "Desanclar" : "Anclar"' not in contents


def test_dock_menu_offers_move_actions() -> None:
    contents = DOCK_MENU.read_text(encoding="utf-8")

    assert "property bool canMovePrev: false" in contents
    assert "property bool canMoveNext: false" in contents
    assert 'key: "move-prev"' in contents
    assert 'key: "move-next"' in contents
    assert '"Mover arriba"' in contents
    assert '"Mover abajo"' in contents
    assert '"Mover a la izquierda"' in contents
    assert '"Mover a la derecha"' in contents
    assert "signal movePrevRequested()" in contents
    assert "signal moveNextRequested()" in contents
    assert "root.movePrevRequested();" in contents
    assert "root.moveNextRequested();" in contents


def test_both_docks_reorder_and_expose_menu_state() -> None:
    for path in (DOCK, INTEGRATED):
        contents = path.read_text(encoding="utf-8")
        assert "function pinnedIndexOf(app)" in contents, path.name
        assert "function movePinnedApp(fromIndex, toIndex)" in contents, path.name
        assert "function movePinnedBy(app, delta)" in contents, path.name
        assert "function finishAppDrag(app, sceneX, sceneY, canceled)" in contents, path.name
        assert "movePinnedBy(appMenu.app, -1)" in contents, path.name
        assert "movePinnedBy(appMenu.app, 1)" in contents, path.name
        assert "appMenu.canMovePrev = idx > 0;" in contents, path.name
        assert "appMenu.canMoveNext = idx >= 0 && idx < " in contents, path.name


def test_the_integrated_dock_reorders_pinned_apps_by_drag() -> None:
    contents = INTEGRATED.read_text(encoding="utf-8")
    dock_app = (REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml").read_text(
        encoding="utf-8"
    )

    assert "dragEnabled: compactSlot.modelData.pinned === true" in contents
    assert "dragEnabled: compactVerticalSlot.modelData.pinned === true" in contents
    assert "root.finishAppDrag(compactSlot.modelData, sceneX," in contents
    assert "root.finishAppDrag(compactVerticalSlot.modelData," in contents
    # El arrastre no le roba el gesto táctil al swipe del dock.
    assert "(!root.swipeEnabled || hover.hovered)" in dock_app
    # El icono arrastrado tampoco se recorta contra el Flickable de la barra.
    assert "property bool draggingApp: false" in contents
    assert "clip: !root.draggingApp" in contents
    assert "onDragStarted: root.draggingApp = true" in contents
    assert "root.draggingApp = false;" in contents
