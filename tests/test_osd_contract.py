"""OSD breve de acciones propias de Kabuto.

No sustituye al OSD de volumen/brillo de Plasma ni usa el servidor de
notificaciones: es una superficie perezosa, sin foco ni entrada, que se monta
sólo en la pantalla destino mientras se muestra.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
QMLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
STATE = REPOSITORY_ROOT / "theme" / "OsdState.qml"
WINDOW = REPOSITORY_ROOT / "modules" / "osd" / "OsdWindow.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_osd_state_is_a_singleton_with_show_and_fade_close() -> None:
    qmldir = contents(QMLDIR)
    state = contents(STATE)

    assert "singleton OsdState 1.0 OsdState.qml" in qmldir
    assert "pragma Singleton" in state
    assert "property bool active: false" in state
    assert "property bool closing: false" in state
    assert "property string icon:" in state
    assert "property string label:" in state
    assert "property real value: -1" in state
    assert "function show(iconName, text, value, showDuration, screen)" in state
    assert "function beginHide()" in state
    assert "function dismiss()" in state
    assert "id: hideTimer" in state
    assert "id: closeTimer" in state
    assert "interval: Theme.dur + 20" in state
    assert "QtQuick.Controls" not in state
    assert HEX_COLOR.search(state) is None


def test_osd_window_is_click_through_top_utility_overlay() -> None:
    window = contents(WINDOW)

    assert "PanelWindow {" in window
    assert "WlrLayershell.layer: WlrLayer.Top" in window
    assert 'WlrLayershell.namespace: "utility"' in window
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in window
    assert "focusable: false" in window
    assert "exclusiveZone: -2" in window
    assert "mask: Region {" in window
    assert "width: 0" in window and "height: 0" in window
    assert "BackgroundEffect" not in window
    assert "StyledSurface {" in window
    assert 'variant: "popup"' in window
    assert "borderColor: Theme.m3Outline" in window
    assert "LineIcon {" in window
    assert "OsdState.hasValue" in window
    assert "OsdState.active ? 1 : 0" in window
    assert "Behavior on opacity" in window
    assert "QtQuick.Controls" not in window
    assert HEX_COLOR.search(window) is None


def test_shell_mounts_osd_lazily_and_hooks_own_actions() -> None:
    shell = contents(SHELL)

    assert 'import "modules/osd"' in shell
    assert "target: OsdState" in shell
    start = shell.index("id: osdLoader")
    loader = shell[start:shell.index("// Capa CRT opcional", start)]
    assert "active: osdHere && OsdState.targets(osdLoader.modelData)" in loader
    assert "OsdState.active || OsdState.closing" in loader
    assert "sourceComponent: OsdWindow {" in loader
    assert "function targets(screen)" in contents(STATE)
    assert "OsdState.show(" in shell
    assert "No molestar activado" in shell
    assert "Mantener despierto activado" in shell
    assert "Enfoque terminado" in shell
    # No se toca el servidor de notificaciones ni se añade otro NotificationToast.
    assert "OsdWindow" in shell
    assert "NotificationToast" not in shell


def test_quick_settings_emit_osd_for_own_state_changes() -> None:
    panel = (
        REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
    ).read_text(encoding="utf-8")

    for expected in (
        "OsdState.show(next ? \"wifi\" : \"wifi-off\"",
        "OsdState.show(next ? \"bluetooth\" : \"bluetooth-off\"",
        "OsdState.show(\"airplane\"",
        "function nightLightOsdLabel(level)",
        "OsdState.show(\"nightlight\"",
        "OsdState.show(root.recording ? \"record\" : \"stop\"",
        "OsdState.show(\"games\", \"Modo juego activado\")",
    ):
        assert expected in panel, expected
    assert "QtQuick.Controls" not in panel
    assert HEX_COLOR.search(panel) is None
