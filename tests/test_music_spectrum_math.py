"""Contrato de la lógica del espectro del modo compacto de Música.

El mapeo de bytes a niveles, el suavizado y el degradado viven en
``modules/music/SpectrumMath.js``; aquí se ejecuta con node y se comprueba
también el cableado del panel.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
HARNESS = REPOSITORY_ROOT / "tests" / "support" / "spectrum_math_harness.js"
SPECTRUM_MATH = REPOSITORY_ROOT / "modules" / "music" / "SpectrumMath.js"


SPECTRUM = REPOSITORY_ROOT / "modules" / "music" / "Spectrum.qml"


@dataclass(frozen=True, slots=True)
class SpectrumCase:
    """Resultado de un escenario del espectro."""

    ok: bool
    detail: str


def run_cases() -> dict[str, SpectrumCase]:
    """Ejecuta los escenarios del espectro y devuelve sus resultados."""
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

    cases: dict[str, SpectrumCase] = {}
    for line in result.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) != 3:
            continue
        case_id, verdict, detail = parts
        cases[case_id] = SpectrumCase(ok=verdict == "PASS", detail=detail)
    return cases


CASES = run_cases()


def contents(path: Path) -> str:
    """Devuelve el contenido de un archivo del repositorio."""
    return path.read_text(encoding="utf-8")


@pytest.mark.parametrize("case_id", sorted(CASES))
def test_the_spectrum_math_contract(case_id: str) -> None:
    """Cada escenario del espectro debe cumplirse."""
    case = CASES[case_id]

    assert case.ok, case.detail


def test_the_spectrum_math_module_exists() -> None:
    """La lógica del espectro vive en un módulo propio."""
    assert SPECTRUM_MATH.is_file()


def test_mix_color_three_stops_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    script = r"""
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync(process.argv[1], "utf8")
    .replace(/^\s*\.pragma\s+library\s*$/m, "");
const context = vm.createContext({});
vm.runInContext(source, context);
const red = { r: 1, g: 0, b: 0, a: 1 };
const green = { r: 0, g: 1, b: 0, a: 1 };
const blue = { r: 0, g: 0, b: 1, a: 1 };
const round = (c) => ({
    r: Number(c.r.toFixed(6)),
    g: Number(c.g.toFixed(6)),
    b: Number(c.b.toFixed(6))
});
console.log(JSON.stringify({
    start: round(context.mixColor3(red, green, blue, 0, 9)),
    mid: round(context.mixColor3(red, green, blue, 4, 9)),
    end: round(context.mixColor3(red, green, blue, 8, 9)),
    single: round(context.mixColor3(red, green, blue, 0, 1)),
    clampHigh: round(context.mixColor3(red, green, blue, 99, 9)),
    clampLow: round(context.mixColor3(red, green, blue, -2, 9))
}));
"""
    result = subprocess.run(  # noqa: S603
        [node, "-e", script, str(SPECTRUM_MATH)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = json.loads(result.stdout)
    assert data["start"] == {"r": 1, "g": 0, "b": 0}
    assert data["mid"] == {"r": 0, "g": 1, "b": 0}
    assert data["end"] == {"r": 0, "g": 0, "b": 1}
    assert data["single"] == {"r": 1, "g": 0, "b": 0}
    assert data["clampHigh"] == {"r": 0, "g": 0, "b": 1}
    assert data["clampLow"] == {"r": 1, "g": 0, "b": 0}


def test_spectrum_declares_wallpaper_palette_gradient() -> None:
    spectrum = SPECTRUM.read_text(encoding="utf-8")

    assert "property bool useWallpaperPalette: false" in spectrum
    assert "property color gradientStart: Theme.m3Primary" in spectrum
    assert "property color gradientMid: Theme.m3Tertiary" in spectrum
    assert "property color gradientEnd: Theme.m3Secondary" in spectrum
    assert "SpectrumMath.mixColor3(" in spectrum
    assert "id: wavePaletteFillShape" in spectrum
    assert "id: wavePalette" in spectrum


def test_the_spectrum_can_draw_waves_instead_of_bars() -> None:
    """El modo onda dibuja una curva suave y esconde las barras."""
    spectrum = SPECTRUM.read_text(encoding="utf-8")

    assert "property bool waveStyle: false" in spectrum
    assert "readonly property list<point> waveStroke" in spectrum
    assert "PathPolyline" in spectrum
    # Las barras se esconden en el modo onda.
    assert "visible: !root.waveStyle" in spectrum
    # La onda va a todo el ancho y se oculta si no hay actividad.
    assert "anchors.leftMargin: 14" not in spectrum
    assert "root.waveStyle && root.hasActivity" in spectrum
    assert "readonly property bool hasActivity" in spectrum
    # El relleno cuelga debajo del trazo y no lleva borde.
    assert "readonly property list<point> waveStroke" in spectrum
    assert "readonly property list<point> waveFill" in spectrum
    assert "path: root.waveFill" in spectrum
    # Relleno y trazo en Shapes separados: en el mismo Shape el relleno se
    # ponía encima de la onda y la tapaba.
    assert "id: waveFillShape" in spectrum
    assert "id: wave" in spectrum
    assert "path: root.waveFill" in spectrum
    assert "path: root.waveStroke" in spectrum
    # Cada uno anula lo que no debe pintar: por defecto el ShapePath
    # rellena y traza a la vez.
    assert 'fillColor: "transparent"' in spectrum
    assert 'strokeColor: "transparent"' in spectrum
    # Y los dos usan el color de acento del tema.
    assert "Qt.alpha(Theme.m3Primary, 0.34)" in spectrum
    assert "strokeColor: Theme.m3Primary" in spectrum
    # La curva se suaviza con Catmull-Rom: con el renderer de geometría los
    # puntos se unían en línea recta y la onda no salía redondeada.
    assert "SpectrumMath.smoothCurve(levels, 6)" in spectrum
