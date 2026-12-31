"""Identidad propia de Kabuto Shell y sello radial de sesión.

Kabuto nació como fork GPL de Caparazón Shell, pero su identidad, lenguaje
visual y rumbo son propios: el manifiesto PHILOSOPHY.md lo declara, los README
lo enlazan y el menú de sesión deja de ser una fila genérica para convertirse
en un sello radial con el mon 兜. La atribución legal se conserva en FORK.md
y NOTICE.
"""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]


def text(relative: str) -> str:
    return (REPOSITORY_ROOT / relative).read_text(encoding="utf-8")


def test_philosophy_manifest_and_readmes_present_kabuto_as_its_own_shell() -> None:
    philosophy = text("PHILOSOPHY.md")
    for phrase in (
        "own desktop shell",
        "KDE Plasma 6",
        "does not depend",
        "Lacquer, ink and seal",
        "Calm operation",
        "radial seal",
        "GPL-3.0",
    ):
        assert phrase in philosophy, phrase

    spanish_philosophy = text("PHILOSOPHY.es.md")
    for phrase in (
        "shell de escritorio propio",
        "KDE Plasma 6",
        "no depende",
        "Laca, tinta y sello",
        "Calma operativa",
        "sello radial",
        "GPL-3.0",
    ):
        assert phrase in spanish_philosophy, phrase

    readme = text("README.md")
    spanish = text("README.es.md")
    assert "## Philosophy" in readme
    assert "## Filosofía Kabuto" in spanish
    assert "PHILOSOPHY.md" in readme and "PHILOSOPHY.es.md" in spanish


def test_legal_provenance_remains_credited() -> None:
    fork = text("FORK.md")
    notice = text("NOTICE")
    assert "Caparazón Shell" in fork and "GPL-3.0" in fork
    assert "Caparazón Shell" in notice and "GNU General Public License" in notice
    assert "PHILOSOPHY.md" in fork


def test_power_menu_is_kabuto_radial_session_seal() -> None:
    power = text("modules/bar/PowerMenu.qml")
    seal = text("components/KabutoSeal.qml")

    # Ya no es un sello radial orbital: tarjetas grandes con el mon en la
    # cabecera (sin órbita ni aro orbital).
    assert "Sello radial de sesión" not in power
    assert "tarjetas grandes" in power
    assert "tipo Android" not in power
    assert 'property string glyph: "兜"' in seal
    assert 'property string legend: "KABUTO"' in seal
    assert "Theme.m3Primary" in seal
    assert "KabutoSeal {" in power
    assert "sealSize: root.sealSize" in power
    assert "discInsetRatio: 0" in power
    assert "id: orbitRing" not in power
    assert "id: crestSeal" not in power
    assert "root.ringRadius" not in power
    assert "action.angle" not in power
    # Las acciones siguen siendo navegables y accesibles.
    for token in (
        "property int actionIndex: 0",
        "function moveAction(delta)",
        "Keys.onLeftPressed",
        "Keys.onRightPressed",
        "Keys.onUpPressed",
        "Keys.onDownPressed",
        'Accessible.role: Accessible.Button',
        "root.activateKey(String(action.modelData.key))",
    ):
        assert token in power, token
