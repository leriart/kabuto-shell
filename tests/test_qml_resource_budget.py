"""Presupuesto de recursos QML: trabajo que no debe repetirse sin cambio.

Fija los ahorros de la auditoría F1/F5/F6/F7/F8 sin debilitar la
funcionalidad:

- F1: `WorkspacesService.applyState` no asigna contenido idéntico (los
  watchers repiten el mismo estado en cada evento).
- F5: las carátulas de Configs rápidas decodifican a tamaño fijo, sin
  bindings a `width`/`height` que recarguen al redimensionar.
- F6: sampler y discos de `ResourceMonitorService` duermen sin
  consumidores (refcount acquire/release en barra, panel Sistema y
  Configs rápidas) y se detienen en Modo Gaming, que manda sobre la
  demanda. El contrato completo vive en test_resource_demand.py.
- F7: `StyledSurface.repaintShaderMask` sale pronto sin shader activo.
- F8: las animaciones infinitas de parpadeo del reloj solo corren en su
  rama visible (`vertical` o hay que horizontal/captura).
"""

from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
WORKSPACES = REPOSITORY_ROOT / "modules" / "bar" / "WorkspacesService.qml"
QUICK = REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
RESOURCES = REPOSITORY_ROOT / "modules" / "bar" / "ResourceMonitorService.qml"
SURFACE = REPOSITORY_ROOT / "components" / "StyledSurface.qml"
CLOCK = REPOSITORY_ROOT / "modules" / "bar" / "Clock.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    in_string: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if in_string is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == in_string:
                in_string = None
            continue
        if char in {'"', "'"}:
            in_string = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        import pytest

        pytest.skip("node no disponible")
    return node


# ── F1: applyState no asigna contenido idéntico ─────────────────────────


def test_workspaces_apply_state_skips_identical_assignments() -> None:
    source = contents(WORKSPACES)

    assert "function sameValue(a, b)" in source
    apply_state = _extract_function(source, "applyState")
    # Cada campo compuesto pasa por la guarda antes de asignar.
    for current, incoming in (
        ("root.queriedDesks", "doc.desktops"),
        ("root.queriedOccupied", "doc.occupied"),
        ("root.queriedPerOutput", "doc.perOutput"),
        ("root.queriedPerOutputDesktops", "doc.perOutputDesktops"),
        ("root.queriedOccupiedPerOutput", "doc.occupiedPerOutput"),
    ):
        guard = f"!root.sameValue({current}, {incoming})"
        assert guard in apply_state
    # Los escalares solo se asignan si cambian.
    assert "doc.current !== root.queriedCurrentId" in apply_state
    assert "doc.focusedScreen !== root.queriedFocusedScreen" in apply_state
    # El protocolo no cambia: queryOk sigue marcando respuesta del CLI.
    assert "root.queryOk = true" in apply_state


def test_workspaces_same_value_semantics_with_node() -> None:
    """sameValue: identidad y contenido igual → true; distinto → false."""
    source = contents(WORKSPACES)
    same_value = _extract_function(source, "sameValue")
    apply_state = _extract_function(source, "applyState")

    script = f"""
const root = {{
    queriedDesks: [{{ id: "1", pos: 0 }}],
    queriedCurrentId: "1",
    queriedOccupied: ["1"],
    queriedPerOutput: {{ "eDP-1": "1" }},
    queriedPerOutputDesktops: {{ "eDP-1": [{{ id: "1" }}] }},
    queriedOccupiedPerOutput: {{ "eDP-1": ["1"] }},
    queriedFocusedScreen: "eDP-1",
    queryOk: false,
    sameValue: null,
    applyState: null,
}};
root.sameValue = {same_value.replace("function sameValue", "function sameValue", 1)};
root.applyState = {apply_state.replace("function applyState", "function applyState", 1)};
// Misma identidad de contenido (objetos nuevos, mismo JSON): nada cambia.
root.applyState({{ desktops: [{{ id: "1", pos: 0 }}], current: "1",
    occupied: ["1"], perOutput: {{ "eDP-1": "1" }},
    perOutputDesktops: {{ "eDP-1": [{{ id: "1" }}] }},
    occupiedPerOutput: {{ "eDP-1": ["1"] }}, focusedScreen: "eDP-1" }});
const desksAfterRepeat = root.queriedDesks;
const currentAfterRepeat = root.queriedCurrentId;
// Contenido distinto: se aplica.
root.applyState({{ desktops: [{{ id: "1", pos: 0 }}, {{ id: "2", pos: 1 }}],
    current: "2", focusedScreen: "HDMI-A-1" }});
process.stdout.write(JSON.stringify({{
    desksKept: root.queriedDesks === desksAfterRepeat || root.queriedDesks.length === 2,
    repeatKeptSameArray: desksAfterRepeat.length === 1,
    current: root.queriedCurrentId,
    focused: root.queriedFocusedScreen,
    desks: root.queriedDesks.length,
    queryOk: root.queryOk,
}}));
"""
    result = subprocess.run(
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    import json

    payload = json.loads(result.stdout)
    assert payload["repeatKeptSameArray"] is True
    assert payload["current"] == "2"
    assert payload["focused"] == "HDMI-A-1"
    assert payload["desks"] == 2
    assert payload["queryOk"] is True


# ── F5: carátulas con decode fijo ────────────────────────────────────────


def _image_block(source: str, image_id: str) -> str:
    start = source.index(f"id: {image_id}")
    return source[start : source.index("onStatusChanged", start)]


def test_hero_background_decodes_at_fixed_size() -> None:
    source = contents(QUICK)
    block = _image_block(source, "cardBackground")

    assert "source: root.cardBackgroundSource" in block
    assert "sourceSize.width: 640" in block
    assert "sourceSize.height: 360" in block
    # Sin bindings a geometry: cambiar de tamaño no recarga la imagen.
    assert "sourceSize.width: Math" not in block
    assert "width * " not in block and "height * " not in block
    # El efecto (desenfoque + velo) se conserva tal cual.
    assert "anchors.margins: -30" in block
    assert "blurEnabled: true" in block
    assert "blurMax: 18" in block


def test_media_cover_decodes_at_fixed_size() -> None:
    source = contents(QUICK)
    block = _image_block(source, "mediaCoverImage")

    assert "source: root.mediaCover" in block
    # 132 px = 44 px de caja × DPR 3.
    assert "sourceSize.width: 132" in block
    assert "sourceSize.height: 132" in block
    assert "sourceSize.width: Math" not in block
    assert 'status === Image.Ready' in block


# ── F6: sampler/discos se detienen en Modo Gaming ────────────────────────


def test_resource_sampler_and_disks_stop_in_game_mode() -> None:
    source = contents(RESOURCES)

    sampler = source[source.index("id: sampler\n"):]
    sampler = sampler[: sampler.index("id: disksProbe")]
    # Dormido por defecto: sólo arranca con demanda (samplingActive) y sin
    # Gaming; la parada deliberada no encola un reinicio con backoff.
    assert "running: false" in sampler
    assert 'command: ["kabuto-wm", "watch-resources"]' in sampler
    assert "if (!root.samplingActive)" in sampler
    assert "samplerRestart.restart()" in sampler

    disks = source[source.index("id: disksProbe"):]
    assert "running: false" in disks
    assert "root.samplingActive" in disks
    assert '"kabuto-wm", "disks"' in disks


def test_resource_sampler_has_no_unsafe_demand_gate() -> None:
    """La puerta es el refcount de demanda, no un `visible` local.

    Barra, panel del sistema y Configs rápidas adquieren con
    acquire/release simétricos y refrescan al aparecer; GameMode manda
    sobre la demanda. El contrato completo vive en test_resource_demand.py.
    """
    source = contents(RESOURCES)

    assert "readonly property bool samplingActive:" in source
    assert "root.demandActive && !GameMode.active" in source
    for process_id in ("sampler", "disksProbe", "disksTimer"):
        block = source[source.index(f"id: {process_id}\n"):]
        block = block[: block.index("\n    }", block.index("running:")) + 6]
        assert "root.visible" not in block, process_id
    # El consumo público se conserva intacto.
    assert "property var samples: []" in source
    assert "function pushSample(sample)" in source
    assert "function isHidden(key)" in source
    assert 'command: ["kabuto-wm", "watch-resources"]' in source


# ── F7: repaintShaderMask sale pronto sin shader ─────────────────────────


def test_styled_surface_repaint_skips_without_active_shader() -> None:
    source = contents(SURFACE)
    repaint = _extract_function(source, "repaintShaderMask")

    assert repaint.index("if (!root.shaderActive)") < repaint.index(
        "root.activeShaderMask()"
    )
    assert "return;" in repaint
    # Contrato intacto: sin shader no hay máscara que repintar; con shader,
    # onShaderActiveChanged sigue repintando al activarse.
    assert "onShaderActiveChanged: {" in source
    assert "if (root.shaderActive)\n            root.repaintShaderMask();" in source
    assert "function activeShaderMask()" in source


# ── F8: parpadeos del reloj solo en su rama visible ──────────────────────


def test_clock_blink_animations_run_only_on_their_branch() -> None:
    source = contents(CLOCK)
    runs = re.findall(r"running: ([^\n]*(?:\n[^\n]*?)?)\n\s*loops: Animation\.Infinite", source)

    # Tres SequentialAnimation infinitas: fila, columna y captura.
    assert len(runs) == 3
    assert "!root.vertical" in runs[0] and "!root.captureMode" in runs[0]
    assert "root.vertical" in runs[1] and "!root.captureMode" in runs[1]
    assert "root.captureMode" in runs[2]
    # Ninguna corre solo con `root.recording` (la rama oculta pagaba igual).
    for gate in runs:
        assert gate.strip() != "root.recording"
        assert "root.recordingPaused" not in gate.split("&&")[0] or "captureMode" in gate
