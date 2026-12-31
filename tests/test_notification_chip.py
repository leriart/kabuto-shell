"""Chip de la notificación activa: icono de la app y centrado en la barra.

En vertical no hay sitio para el texto: el chip queda como un círculo con el
icono de la app que lanzó el aviso. Como el chip vive en un ColumnLayout, su
ancho tiene que ser preferido por el layout o éste lo deja en 0 y el aviso se
dibuja fuera de la barra.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
CHIP = REPOSITORY_ROOT / "modules" / "bar" / "NotificationChip.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"


def _extract_function(source: str, name: str) -> str:
    start = source.index(f"function {name}(")
    brace = source.index("{", start)
    depth = 0
    for index in range(brace, len(source)):
        char = source[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función {name} sin cerrar")


def test_the_icon_falls_back_to_the_notification_icon() -> None:
    """Sin appIcon se usa el icono genérico de notificación, no se deja vacío."""
    contents = CHIP.read_text(encoding="utf-8")

    assert "notification.appIcon" in contents
    assert "notifications-symbolic" in contents
    assert "IconResolver.firstOf(" in contents


def test_the_vertical_pill_is_a_centered_circle() -> None:
    contents = CHIP.read_text(encoding="utf-8")

    assert "width: root.vertical ? 26 : root.width" in contents
    assert "height: root.vertical ? 26 : 28" in contents
    assert "radius: root.vertical ? width / 2 : 9" in contents
    assert "anchors.horizontalCenter: parent.horizontalCenter" in contents


def test_the_vertical_chip_declares_its_preferred_size() -> None:
    """Sin preferidos el ColumnLayout lo deja en 0 y se sale de la barra.

    El alto sale de `slot`, que se anima: sin aviso es 0 para no reservar un
    hueco fijo entre el reloj y el chip de música.
    """
    contents = CHIP.read_text(encoding="utf-8")

    assert "Layout.preferredWidth: root.vertical" in contents
    assert "(root.active ? Theme.barHeight : 0)" in contents
    assert "Layout.preferredHeight: root.vertical ? root.slot : root.height" in contents
    assert "property real slot: root.vertical && root.active ? 26 : 0" in contents


def test_the_chip_enters_with_fade_only() -> None:
    """El chip aparece en su posición: fundido, sin escala ni deslizamiento."""
    contents = CHIP.read_text(encoding="utf-8")

    assert "property real presence: active ? 1 : 0" in contents
    assert "opacity: presence" in contents
    assert "duration: root.active ? 280 : 150" in contents
    assert "easing.type: Easing.OutQuart" in contents
    assert "easing.type: root.active ? Easing.OutBack : Easing.OutQuart" not in contents
    assert "easing.overshoot" not in contents
    assert "scale:" not in contents
    assert "transform: Translate" not in contents
    assert "Behavior on y" not in contents


def test_the_clock_slides_when_the_hole_is_animated() -> None:
    """`slot` animado: el ColumnLayout recoloca el reloj en cada frame."""
    contents = CHIP.read_text(encoding="utf-8")

    assert "Behavior on slot {" in contents


def test_html_entities_decode_in_chip_and_history() -> None:
    """Entidades numéricas y comunes se decodifican igual en chip e historial."""
    chip = CHIP.read_text(encoding="utf-8")
    shell = SHELL.read_text(encoding="utf-8")
    for source in (chip, shell):
        assert "&#x([0-9a-f]+);" in source
        assert "&#([0-9]+);" in source
        for entity in (
            "&nbsp;", "&hellip;", "&mdash;", "&ndash;", "&apos;",
            "&ldquo;", "&rdquo;", "&lsquo;", "&rsquo;",
        ):
            assert entity in source

    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = r"""
"use strict";
const fs = require("fs");
function extract(source, name) {
    const start = source.indexOf("function " + name + "(");
    const brace = source.indexOf("{", start);
    let depth = 0;
    for (let i = brace; i < source.length; ++i) {
        if (source[i] === "{") depth += 1;
        else if (source[i] === "}") {
            depth -= 1;
            if (depth === 0) return source.slice(start, i + 1);
        }
    }
    throw new Error("unclosed " + name);
}
const chip = fs.readFileSync(process.argv[1], "utf8");
const shell = fs.readFileSync(process.argv[2], "utf8");
const chipClean = new Function(
    extract(chip, "cleanText") + "; return cleanText;")();
const shellClean = new Function(
    extract(shell, "cleanNotificationText") +
    "; return cleanNotificationText;")();
const input = "<b>Hola</b> &amp; &#8217;fin&#x2026; &mdash; "
    + "&ldquo;cita&rdquo; &lsquo;x&rsquo; &ndash; a&nbsp;b &apos;ok&apos;";
const expected = "Hola & ’fin… — “cita” ‘x’ – a b 'ok'";
process.stdout.write(JSON.stringify({
    chip: chipClean(input),
    shell: shellClean(input),
    expected: expected
}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(CHIP), str(SHELL)],
        capture_output=True, text=True, timeout=30, check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["chip"] == data["expected"]
    assert data["shell"] == data["expected"]
