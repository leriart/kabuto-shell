"""Contrato de la acción de ventana del dock.

Un clic en el icono de una app abierta la enfoca; el siguiente clic la
minimiza y el siguiente la restaura. La decisión la toma KWin, porque es el
único sitio donde se sabe si una ventana está minimizada: KWin 6.7.4 no
implementa ext-foreign-toplevel-management y Quickshell no ve ese estado.

La lógica vive en ``modules/bar/KWinWindowAction.js`` y se ejecuta con node
contra un ``workspace`` falso, sin levantar la shell.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path
from typing import TypedDict, cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
HARNESS = REPOSITORY_ROOT / "tests" / "support" / "kwin_window_action_harness.js"
DOCK = REPOSITORY_ROOT / "modules" / "dock" / "Dock.qml"
DOCK_MENU = REPOSITORY_ROOT / "modules" / "dock" / "DockMenu.qml"
INTEGRATED = REPOSITORY_ROOT / "modules" / "dock" / "IntegratedDock.qml"
OLD_SCRIPT = REPOSITORY_ROOT / "modules" / "bar" / "KWinFocusApp.js"


class ActionCase(TypedDict):
    """Resultado de un escenario de la acción de ventana."""

    ok: bool
    expected: object
    value: object
    detail: str


def run_cases() -> dict[str, ActionCase]:
    """Ejecuta los escenarios de la acción de ventana y devuelve sus resultados."""
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    runner = node or "node"
    result = subprocess.run(  # noqa: S603
        [runner, str(HARNESS)],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = cast("dict[str, object]", json.loads(result.stdout))
    return cast("dict[str, ActionCase]", payload)


CASES = run_cases()


@pytest.mark.parametrize("case_id", sorted(CASES))
def test_the_window_action_follows_the_expected_rules(case_id: str) -> None:
    """Cada escenario de la acción de ventana debe cumplirse."""
    case = CASES[case_id]

    assert case["ok"], (
        f"{case_id}: se esperaba {case['expected']!r} y se obtuvo {case['value']!r}"
        f" ({case['detail']})"
    )


def test_the_second_click_on_the_focused_app_minimizes_it() -> None:
    """Con la app enfocada, el clic la minimiza."""
    case = CASES["la-app-enfocada-se-minimiza"]

    assert case["value"] == {
        "action": "minimize",
        "minimized": ["kitty"],
        "activated": [],
    }


def test_clicking_a_minimized_window_restores_it() -> None:
    """Una ventana escondida vuelve y se enfoca."""
    case = CASES["la-ventana-minimizada-se-restaura"]

    assert case["value"] == {
        "action": "restore",
        "minimized": [],
        "activated": ["zen"],
    }


def test_clicking_an_app_in_the_background_only_focuses_it() -> None:
    """Una app que no está enfocada se enfoca, pero no se minimiza."""
    case = CASES["la-app-en-segundo-plano-se-enfoca"]

    assert case["value"] == {
        "action": "focus",
        "minimized": [],
        "activated": ["discord"],
    }


def test_the_dock_asks_kabuto_wm_for_the_window_action() -> None:
    """El dock invoca kabuto-wm window-action (sin gdbus inline)."""
    dock = DOCK.read_text(encoding="utf-8")

    assert '"kabuto-wm"' in dock
    assert '"window-action"' in dock
    assert "windowActionProcess.active = dock.activeAppId" in dock
    assert "gdbus" not in dock
    assert "org.kde.KWin" not in dock
    assert "KWinWindowAction.js" not in dock


def test_closing_an_app_from_the_dock_closes_every_window_of_that_app() -> None:
    """El modo close cierra las ventanas de la app sin tocar las demás."""
    case = CASES["cerrar-app-cierra-todas-sus-ventanas"]

    assert case["ok"], case["detail"]
    assert case["value"] == {
        "action": "close",
        "minimized": [],
        "activated": [],
        "closed": ["vesktop-1", "vesktop-2"],
    }


def test_both_docks_offer_closing_a_running_app() -> None:
    """DockMenu ofrece Cerrar app y ambos docks piden kabuto-wm close-app."""
    menu = DOCK_MENU.read_text(encoding="utf-8")

    assert "property bool running: false" in menu
    assert 'key: "close"' in menu
    assert '"Cerrar app"' in menu
    assert "signal closeRequested()" in menu
    assert "root.closeRequested();" in menu

    for path in (DOCK, INTEGRATED):
        contents = path.read_text(encoding="utf-8")
        assert '"kabuto-wm", "close-app"' in contents, path.name
        assert "function closeApp(app)" in contents, path.name
        assert "closeAppProcess.target = ids.join(\"|\");" in contents, path.name
        assert "onCloseRequested:" in contents, path.name
        assert "appMenu.running = " in contents, path.name
        assert "closeApp(appMenu.app)" in contents, path.name


def test_the_old_focus_script_is_gone() -> None:
    """El script que sólo enfocaba queda muerto y se elimina."""
    assert not OLD_SCRIPT.exists()
    assert "KWinFocusApp.js" not in DOCK.read_text(encoding="utf-8")
