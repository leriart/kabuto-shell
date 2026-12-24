"""Contrato de la ocultación inteligente de barra y dock por ventanas."""

from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path
from typing import TYPE_CHECKING

if TYPE_CHECKING:
    from types import ModuleType

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
SERVICE = REPOSITORY_ROOT / "modules" / "bar" / "ActiveWindowService.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
BRIDGE = (
    REPOSITORY_ROOT
    / "integration"
    / "kwin"
    / "ezkudesktops"
    / "contents"
    / "code"
    / "main.js"
)
CLI = REPOSITORY_ROOT / "integration" / "bin" / "caparazon-wm.py"


def _load_cli() -> ModuleType:
    spec = importlib.util.spec_from_file_location("caparazon_wm_smart_hide", CLI)
    assert spec is not None
    assert spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def _boot_id() -> str:
    try:
        return Path("/proc/sys/kernel/random/boot_id").read_text(
            encoding="utf-8"
        ).strip()
    except OSError:
        return ""


def test_theme_declares_the_smart_hide_margin() -> None:
    contents = THEME.read_text(encoding="utf-8")
    assert "smartHideMargin: 24" in contents


def test_active_window_service_publishes_window_geometry() -> None:
    contents = SERVICE.read_text(encoding="utf-8")
    assert "property var windows" in contents
    assert "root.windows = Array.isArray(doc.windows) ? doc.windows : []" in contents


def test_shell_passes_windows_to_bar_and_dock() -> None:
    contents = SHELL.read_text(encoding="utf-8")
    # Barra, dock y capa de esquinas de pantalla (que las usa para ocultarse
    # en fullscreen) reciben la misma lista de ventanas.
    assert contents.count("windows: activeWindowService.windows") == 3
    assert "ScreenCorners {" in contents


def test_bar_and_dock_use_the_proximity_calculation() -> None:
    bar = BAR.read_text(encoding="utf-8")
    assert (
        "BarSmartHide.anyWindowNear(bar.proximityMetrics, bar.windows, "
        "Theme.smartHideMargin)"
    ) in bar
    assert (
        "BarSmartHide.smartStateFor(bar.anchored, bar.pointerOnBar, bar.windowNear)"
    ) in bar
    assert "barWidthFrac: ShellLayout.effectiveBarWidth" in bar

    dock = DOCK.read_text(encoding="utf-8")
    assert (
        "DockSmartHide.anyWindowNear(dock.proximityMetrics, dock.windows, "
        "Theme.smartHideMargin)"
    ) in dock
    assert (
        "DockSmartHide.smartStateFor(dock.dockPinned, dock.pointerOnDock, "
        "dock.windowNear)"
    ) in dock


def test_kwin_bridge_publishes_window_records_while_moving() -> None:
    contents = BRIDGE.read_text(encoding="utf-8")
    assert "frameGeometry" in contents
    assert "function windowRecords" in contents
    assert "windows: windowRecords()" in contents
    assert '"frameGeometryChanged"' in contents
    assert '"moveResizedChanged"' in contents
    assert "scheduleGeometryPush" in contents
    assert "covering" not in contents


def test_cli_exposes_the_window_records_for_smart_hide(
    tmp_path: Path, monkeypatch
) -> None:
    monkeypatch.setenv("HOME", str(tmp_path))
    cache = tmp_path / ".cache" / "ezku-desktops.json"
    cache.parent.mkdir(parents=True)
    cache.write_text(
        json.dumps(
            {
                "bootId": _boot_id(),
                "active": {"class": "kitty", "caption": "Terminal"},
                "windows": [
                    {
                        "class": "kitty",
                        "title": "Terminal",
                        "x": 100,
                        "y": 20,
                        "width": 800,
                        "height": 500,
                        "output": "DP-2",
                        "minimized": False,
                        "visible": True,
                        "active": True,
                    },
                    {"class": "legacy", "title": "Sin geometría"},
                ],
            }
        ),
        encoding="utf-8",
    )
    cli = _load_cli()

    state = cli.windows_state_kwin()

    assert state["appIds"] == ["kitty", "legacy"]
    assert state["windows"] == [
        {
            "appId": "kitty",
            "title": "Terminal",
            "x": 100,
            "y": 20,
            "width": 800,
            "height": 500,
            "output": "DP-2",
            "minimized": False,
            "visible": True,
            "active": True,
        }
    ]
