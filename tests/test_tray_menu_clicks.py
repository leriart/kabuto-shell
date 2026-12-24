"""Contrato de clics en los menús de la bandeja (Steam/Vesktop/etc.).

El popup de bandeja es un xdg_popup hijo de la barra: KWin lo cierra solo al
pulsar fuera. Una capa modal a pantalla completa en la barra quedaba por
encima del popup y bloqueaba tanto el hover como los clics de sus entradas.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
TRAY = REPOSITORY_ROOT / "modules" / "bar" / "Tray.qml"
TRAY_MENU = REPOSITORY_ROOT / "modules" / "bar" / "TrayMenu.qml"


def test_the_bar_does_not_cover_the_tray_popup_with_a_click_catcher() -> None:
    contents = BAR.read_text(encoding="utf-8")

    assert "menuClickCatcher" not in contents
    assert "active: bar.activeTrayMenu !== null" not in contents
    # Las barreras laterales de la propia barra se quedan para cerrar al
    # pulsar otro icono de la barra.
    assert contents.count("onClicked: bar.closeTrayMenu()") >= 2


def test_the_tray_menu_rows_handle_pointer_clicks() -> None:
    contents = TRAY_MENU.read_text(encoding="utf-8")

    assert "acceptedButtons: Qt.LeftButton" in contents
    assert "root.activateEntry(entry.modelData)" in contents
    assert "root.submenuRequested(entry.modelData, entry)" in contents
    assert "onHoveredChanged" in contents


def test_the_tray_opens_and_keeps_the_menu_alive_while_hovered() -> None:
    contents = TRAY.read_text(encoding="utf-8")

    assert "menuState: root.trayMenuState" in contents
    assert "hoverCloseTimer.stop()" in contents
    assert "if (trayHover.hovered || trayMenu.menuHovered" in contents
    assert "onPressAndHold:" in contents
