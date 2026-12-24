"""Barra y dock configurables: catálogo, editor, auto-fit e iconos simbólicos."""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
BAR_CONFIG = REPOSITORY_ROOT / "modules" / "bar" / "BarConfig.js"
BAR_LAYOUT = REPOSITORY_ROOT / "theme" / "BarLayout.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"
MODULE_LIST = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarModuleList.qml"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu" / "SecondMenu.qml"
QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
ICON_RESOLVER = REPOSITORY_ROOT / "modules" / "icons" / "IconResolver.qml"


def _node_script(script: str) -> dict[str, object]:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_bar_config_normalizes_moves_hides_and_restores() -> None:
    payload = _node_script(
        f"""
const C = require({json.dumps(str(BAR_CONFIG))});
const defaults = C.defaults();
let layout = C.move(defaults, "status", "power", -1);
layout = C.remove(layout, "left", "activeWindow");
layout = C.add(layout, "left", "activeWindow");
const normalized = C.normalize({{
    left: ["activeWindow", "launcher", "launcher", "nope"],
    status: ["volume", "network", "volume"],
    right: []
}});
console.log(JSON.stringify({{
    defaults: defaults,
    moved: layout.status.slice(-2),
    restored: layout.left,
    hidden: C.hidden(layout),
    normalizedLeft: normalized.left,
    normalizedStatus: normalized.status,
    normalizedRight: normalized.right,
    arrayLike: C.normalize({{left: {{length: 2, 0: "workspaces", 1: "launcher"}}}}).left,
    reset: C.reset(),
    labels: [C.moduleLabel("network"), C.laneLabel("status")],
    reorderable: [C.isReorderable("status"), C.isReorderable("center")]
}}));
"""
    )
    assert payload["defaults"]["status"][-1] == "power"  # type: ignore[index]
    assert payload["moved"] == ["power", "quickSettings"]  # type: ignore[index]
    assert payload["restored"] == ["launcher", "workspaces", "activeWindow"]
    assert payload["hidden"] == []
    assert payload["normalizedLeft"] == ["activeWindow", "launcher"]
    assert payload["normalizedStatus"] == ["volume", "network"]
    assert payload["normalizedRight"] == []
    assert payload["arrayLike"] == ["workspaces", "launcher"]
    assert payload["labels"] == ["Red", "Iconos de estado"]
    assert payload["reorderable"] == [True, False]
    assert payload["reset"] == payload["defaults"]


def test_bar_layout_singleton_persists_bar_json() -> None:
    contents = BAR_LAYOUT.read_text(encoding="utf-8")
    qmldir = QMLDIR.read_text(encoding="utf-8")

    assert "singleton BarLayout 1.0 BarLayout.qml" in qmldir
    assert "bar.json" in contents
    assert "watchChanges: true" in contents
    assert "BarConfig.normalize(" in contents
    assert "BarConfig.defaults()" in contents
    assert "os.replace" not in contents  # la escritura atómica va en el script bash
    assert '$3.tmp' in contents
    assert "function moveModule(" in contents
    assert "function hideModule(" in contents
    assert "function showModule(" in contents
    assert "function reset()" in contents


def test_bar_renders_configurable_lanes_and_responsive_center() -> None:
    contents = BAR.read_text(encoding="utf-8")

    assert "model: BarLayout.leftModules" in contents
    assert "model: BarLayout.statusModules" in contents
    assert contents.count("model: BarLayout.statusModules") == 2
    assert "BarLayout.isVisible(\"updates\")" in contents
    assert "BarLayout.isVisible(\"clock\")" in contents
    assert "BarLayout.isVisible(\"media\")" in contents
    assert "BarLayout.isVisible(\"resources\")" in contents
    assert "BarLayout.isVisible(\"tray\")" in contents
    assert "centerRoom" in contents
    assert "mediaChipMaxWidth" in contents
    assert "maxWidth: horizontalBar.mediaChipMaxWidth" in contents
    assert "roomAvailable: horizontalBar.centerRoom >= 230" in contents
    assert "tight: bar.narrowBar" in contents


def test_bar_dock_panel_is_wired_in_second_menu() -> None:
    panel = PANEL.read_text(encoding="utf-8")
    module_list = MODULE_LIST.read_text(encoding="utf-8")
    menu = SECOND_MENU.read_text(encoding="utf-8")

    assert 'key: "barra-dock"' in menu
    assert 'root.category === "barra-dock"' in menu
    assert "BarDockPanel {" in menu
    assert "BarLayout.moveModule(" in panel
    assert "BarLayout.hideModule(" in panel
    assert "BarLayout.showModule(" in panel
    assert "BarLayout.reset()" in panel
    assert "dock.json" in panel
    assert "setDockScale(" in panel
    assert "movePinned(" in panel
    assert "removePinned(" in panel
    assert "os.replace(tmp, path)" in panel
    assert "BarModuleList {" in panel
    assert "BarConfig.moduleLabel(" in module_list
    assert "root.moveRequested(" in module_list
    assert "root.hideRequested(" in module_list
    assert "root.showRequested(" in module_list
    assert "QtQuick.Controls" not in panel
    assert "QtQuick.Controls" not in module_list


def test_dock_scale_and_auto_fit_are_applied() -> None:
    contents = DOCK.read_text(encoding="utf-8")

    assert "DockFit.visualScale(" in contents
    assert "DockFit.availableLength(" in contents
    assert "DockFit.normalizeScale(pinsAdapter.dockScale)" in contents
    assert "property real dockScale: 1.0" in contents
    assert "scale: dock.visualScale" in contents
    assert "Math.min(" in contents


def test_bar_icons_prefer_symbolic_variants() -> None:
    resolver = ICON_RESOLVER.read_text(encoding="utf-8")
    network = (REPOSITORY_ROOT / "modules" / "bar" / "Network.qml").read_text(
        encoding="utf-8"
    )
    bluetooth = (
        REPOSITORY_ROOT / "modules" / "bar" / "BluetoothIndicator.qml"
    ).read_text(encoding="utf-8")

    assert 'raw + "-symbolic"' in resolver
    assert "iconos de interfaz" in resolver
    assert '"network-wireless-symbolic"' in network
    assert '"network-wired-symbolic"' in network
    assert '"bluetooth-active-symbolic"' in bluetooth
    assert '"bluetooth-disabled-symbolic"' in bluetooth


def test_bar_uses_own_wifi_and_battery_glyphs() -> None:
    assets = REPOSITORY_ROOT / "assets" / "icons" / "bar"
    for name in ("network-wifi.svg", "battery.svg", "battery-charging.svg"):
        path = assets / name
        assert path.is_file(), name
        assert path.read_text(encoding="utf-8").lstrip().startswith("<svg")

    network = (REPOSITORY_ROOT / "modules" / "bar" / "Network.qml").read_text(
        encoding="utf-8"
    )
    battery = (
        REPOSITORY_ROOT / "modules" / "bar" / "BatteryIndicator.qml"
    ).read_text(encoding="utf-8")

    assert "assets/icons/bar/network-wifi.svg" in network
    assert "battery-charging.svg" in battery
    assert "battery.svg" in battery
    assert "root.batteryIconNames()" in battery
