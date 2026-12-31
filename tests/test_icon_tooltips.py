"""Los iconos de barra y dock muestran su nombre tras un segundo de hover."""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
TOOLTIP = REPOSITORY_ROOT / "components" / "IconTooltip.qml"


BAR_WIDGETS = (
    "BluetoothIndicator.qml",
    "LauncherButton.qml",
    "Network.qml",
    "PowerButton.qml",
    "PowerProfile.qml",
    "QuickSettingsButton.qml",
    "VolumeChip.qml",
)


def test_the_tooltip_is_theme_driven_and_follows_the_glass_recipe() -> None:
    contents = TOOLTIP.read_text(encoding="utf-8")

    assert "PopupWindow {" in contents
    assert "anchor.item: root.targetItem" in contents
    assert "PopupAdjustment.SlideY" in contents
    assert "PopupAdjustment.SlideX" in contents
    assert "ShellLayout.popupShiftX(root.targetItem)" in contents
    assert "ShellLayout.popupShiftY(root.targetItem)" in contents
    assert "color: Theme.surface" in contents
    assert "color: Theme.m3OnSurface" in contents
    assert "shadowColor: Theme.shadowColor" in contents
    assert "shadowOpacity: 0.20" in contents
    assert "shadowBlur: 0.32" in contents
    assert "property int delay: 1000" in contents
    assert "textFormat: Text.PlainText" in contents
    assert "QtQuick.Controls" not in contents
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", contents)


def test_the_bar_icons_have_tooltips() -> None:
    for name in BAR_WIDGETS:
        contents = (REPOSITORY_ROOT / "modules" / "bar" / name).read_text(
            encoding="utf-8"
        )
        assert 'import "../../components"' in contents, name
        assert "IconTooltip {" in contents, name
        assert "placement: ShellLayout.effectiveBarPosition" in contents, name


def test_the_dock_apps_have_tooltips_suppressed_while_a_menu_is_open() -> None:
    dock_app = (REPOSITORY_ROOT / "modules" / "dock" / "DockApp.qml").read_text(
        encoding="utf-8"
    )
    assert "property bool suppressTooltip: false" in dock_app
    assert "IconTooltip {" in dock_app
    assert "suppressed: root.suppressTooltip || root.dragging" in dock_app
    assert "placement: root.placement" in dock_app

    for relative in ("modules/dock/Dock.qml", "modules/dock/IntegratedDock.qml"):
        contents = (REPOSITORY_ROOT / relative).read_text(encoding="utf-8")
        assert contents.count("suppressTooltip: appMenu.opened") == 2, relative


def test_the_tooltip_shows_when_async_data_arrives_while_hovered() -> None:
    contents = TOOLTIP.read_text(encoding="utf-8")

    assert "} else if (root.hovered && !root.suppressed && !root.tipVisible) {" in contents
    assert "delayTimer.restart();" in contents
    assert "root.targetItem !== null" in contents
    assert "root.targetItem.visible !== false" in contents
