"""El reloj de la barra puede mostrar 12 o 24 horas desde Configs.

La opción vive en display.json con el resto de la disposición y el reloj la
respeta tanto en horizontal como en la columna vertical, donde en 24 h
desaparece el sufijo AM/PM.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LAYOUT = REPOSITORY_ROOT / "theme" / "ShellLayout.qml"
CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"
PANEL = REPOSITORY_ROOT / "modules" / "secondmenu" / "BarDockPanel.qml"
QUICK = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
CALENDAR = REPOSITORY_ROOT / "modules" / "secondmenu" / "CalendarPanel.qml"


def test_the_layout_persists_the_clock_format() -> None:
    contents = LAYOUT.read_text(encoding="utf-8")

    assert "property bool clock24h: false" in contents
    assert "function setClock24h(value)" in contents
    assert "onClock24hChanged: if (!root.syncing) root.save()" in contents
    assert '\\"clock24h\\":' in contents
    assert '\\"clock24h\\":false' in contents
    assert "root.clock24h = adapter.clock24h === true" in contents


def test_the_clock_uses_24h_in_both_orientations() -> None:
    contents = CLOCK.read_text(encoding="utf-8")

    assert "readonly property bool use24h: ShellLayout.clock24h" in contents
    assert 'root.clockLocale.toString(clock.date, "HH:mm")' in contents
    assert 'root.clockLocale.toString(clock.date, "HH")' in contents
    assert "visible: !root.use24h" in contents
    # El formato de 12 h sigue siendo el de siempre.
    assert '"h:mm AP"' in contents
    assert 'String(root.hour12).padStart(2, "0")' in contents


def test_the_panel_offers_the_switch() -> None:
    contents = PANEL.read_text(encoding="utf-8")

    assert 'label: "Reloj 24 h"' in contents
    assert "value: ShellLayout.clock24h" in contents
    assert "onToggled: ShellLayout.setClock24h(!ShellLayout.clock24h)" in contents


def test_quick_settings_uses_the_same_clock_format() -> None:
    contents = QUICK.read_text(encoding="utf-8")

    assert "readonly property bool use24h: ShellLayout.clock24h" in contents
    assert "if (root.use24h)" in contents
    assert "const hour24 = clock.date.getHours()" in contents
    assert "visible: !root.use24h" in contents
    # El formato de 12 h sigue disponible como alternativa.
    assert "clock.date.getHours() % 12" in contents


def test_calendar_uses_the_same_clock_format() -> None:
    contents = CALENDAR.read_text(encoding="utf-8")

    assert "readonly property bool use24h: ShellLayout.clock24h" in contents
    assert "if (root.use24h)" in contents
    assert "const hour24 = clock.date.getHours()" in contents
    assert 'return "";' in contents
    # El formato de 12 h sigue disponible como alternativa.
    assert "clock.date.getHours() % 12" in contents
