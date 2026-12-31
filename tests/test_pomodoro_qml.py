"""Contrato QML del Pomodoro de enfoque en Configs rápidas."""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
THEME = REPOSITORY_ROOT / "theme"
SECOND_MENU = REPOSITORY_ROOT / "modules" / "secondmenu"
TIMER = THEME / "PomodoroTimer.qml"
CARD = SECOND_MENU / "PomodoroCard.qml"
PANEL = SECOND_MENU / "QuickSettingsPanel.qml"
QMLLDIR = THEME / "qmldir"
SHELL = REPOSITORY_ROOT / "shell.qml"
LINE_ICONS_JS = REPOSITORY_ROOT / "modules" / "icons" / "LineIcons.js"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_the_timer_is_a_persistent_singleton() -> None:
    qmldir = contents(QMLLDIR)
    timer = contents(TIMER)

    assert "singleton PomodoroTimer 1.0 PomodoroTimer.qml" in qmldir
    assert "pragma Singleton" in timer
    assert 'Quickshell.env("XDG_CONFIG_HOME")' in timer
    # La UI muestra segundos y la matemática es por marca de tiempo: un
    # tick por segundo basta (antes eran cuatro).
    assert "interval: 1000" in timer
    assert 'root.configDir + "/pomodoro.json"' in timer
    assert '"kabuto-state", "merge", root.statePath, root.payload()' in timer
    assert "signal phaseFinished(string phase)" in timer
    assert "function toggle()" in timer
    assert "function reset()" in timer
    assert "function skip()" in timer
    assert "function setWorkMinutes(value)" in timer
    assert "function setBreakMinutes(value)" in timer
    assert "watchChanges: true" in timer
    assert "QtQuick.Controls" not in timer
    assert "python3" not in timer


def test_the_shell_sounds_when_a_phase_finishes() -> None:
    shell = contents(SHELL)

    assert "target: PomodoroTimer" in shell
    assert "function onPhaseFinished(phase)" in shell
    assert "shellRoot.playEventSound(" in shell
    assert '"completion-success"' in shell
    assert '"dialog-information"' in shell


def test_the_card_uses_theme_components_and_line_icons() -> None:
    card = contents(CARD)
    icons = contents(LINE_ICONS_JS)

    assert 'import "../../theme"' in card
    assert 'import "../../components"' in card
    assert 'import "../icons"' in card
    # PillButton vive en modules/appmenu: el import explícito es necesario
    # para que Quickshell resuelva el tipo al cargar la tarjeta.
    assert 'import "../appmenu"' in card
    assert (REPOSITORY_ROOT / "modules" / "appmenu" / "PillButton.qml").is_file()
    assert "PomodoroTimer.timeText" in card
    assert "PomodoroTimer.toggle()" in card
    assert "PomodoroTimer.reset()" in card
    assert "PomodoroTimer.skip()" in card
    assert "PomodoroTimer.setWorkMinutes(value)" in card
    assert "PomodoroTimer.setBreakMinutes(value)" in card
    assert "PillButton {" in card
    assert "StepperInput {" in card
    assert "StyledSurface {" in card
    assert 'name: "timer"' in card
    assert 'icon: PomodoroTimer.running ? "pause" : "play"' in card
    assert "height: 36" in card
    assert "QtQuick.Controls" not in card
    assert "Canvas" not in card
    assert "python3" not in card
    # Sin colores fijos: todo sale de los tokens del tema.
    assert not re.search(r"#[0-9a-fA-F]{3,8}\b", card)
    assert not re.search(r'["\']rgba?\(', card)
    assert "Qt.rgba(" not in card
    assert '"timer": "timer.svg"' in icons
    assert '"pause": "pause.svg"' in icons
    for name in ("timer", "pause"):
        assert (REPOSITORY_ROOT / "assets" / "icons" / "line" / f"{name}.svg").is_file()


def test_quick_settings_embeds_and_coordinates_the_pomodoro_menu() -> None:
    panel = contents(PANEL)

    assert "PomodoroCard {" in panel
    assert "menuOpen: root.pomodoroMenuOpen" in panel
    assert 'onMenuRequested: root.toggleMenu("pomodoro")' in panel
    assert "property bool pomodoroMenuOpen: false" in panel
    assert "|| root.pomodoroMenuOpen" in panel
    assert "root.pomodoroMenuOpen = false;" in panel
    assert 'name === "pomodoro" ? root.pomodoroMenuOpen' in panel
    assert "root.pomodoroMenuOpen = true;" in panel
    assert "QtQuick.Controls" not in panel
