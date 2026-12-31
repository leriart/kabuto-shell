"""Contrato de la detección de captura del micrófono.

La lógica pura vive en ``modules/bar/MicState.js`` y se prueba con node
(estado de enlaces/grupos, fuente activa distinta de la por defecto o
ausente, monitores/salidas descartados). Además se fija el cableado QML de
la barra y de Configs rápidas: los enlaces deben estar bindeados con
``PwObjectTracker`` para que su estado sea válido, y el chip debe usar el
nodo resuelto y ocultarse cuando no hay captura activa.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path
from typing import TypedDict, cast

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
HARNESS = REPOSITORY_ROOT / "tests" / "support" / "mic_state_harness.js"
MIC_STATE = REPOSITORY_ROOT / "modules" / "bar" / "MicState.js"
MIC_VOLUME = REPOSITORY_ROOT / "modules" / "bar" / "MicVolume.qml"
QUICK_SETTINGS = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "QuickSettingsPanel.qml"
)
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"
BAR_SLOT = REPOSITORY_ROOT / "modules" / "bar" / "BarModuleSlot.qml"
VOLUME_CHIP = REPOSITORY_ROOT / "modules" / "bar" / "VolumeChip.qml"
PIXEL_ICONS = REPOSITORY_ROOT / "modules" / "icons" / "PixelIcons.js"
PIXEL_DIR = REPOSITORY_ROOT / "assets" / "icons" / "pixel"
LINE_DIR = REPOSITORY_ROOT / "assets" / "icons" / "line"


class MicCase(TypedDict):
    """Resultado de un escenario de ``MicState.js``."""

    id: str
    name: str
    ok: bool
    detail: str


def run_cases() -> dict[str, MicCase]:
    """Ejecuta el harness JS y devuelve los casos por id."""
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
    raw = cast("list[MicCase]", payload["cases"])
    return {case["id"]: case for case in raw}


@pytest.fixture(scope="module")
def mic_cases() -> dict[str, MicCase]:
    """Casos del harness JS, cargados una sola vez por el módulo de tests."""
    return run_cases()


def test_mic_state_has_scenarios(mic_cases: dict[str, MicCase]) -> None:
    """El módulo de detección tiene que tener casos comprobables."""
    assert mic_cases, "el harness no devolvió ningún escenario"


def test_mic_state_contract(mic_cases: dict[str, MicCase]) -> None:
    """Cada escenario del grafo de PipeWire debe cumplirse."""
    failures = [
        f"{case_id} ({case['name']}): {case['detail']}"
        for case_id, case in sorted(mic_cases.items())
        if not case["ok"]
    ]

    assert not failures, "\n".join(failures)


def test_mic_state_is_pure_and_exposes_evaluate() -> None:
    """La lógica de detección vive en un módulo JS sin dependencias de QML."""
    contents = MIC_STATE.read_text(encoding="utf-8")
    code = re.sub(r"//[^\n]*", "", contents)

    assert ".pragma library" in contents
    assert "function evaluate(" in contents
    assert "Pipewire." not in code
    assert re.search(r"^\s*import\s", code, re.MULTILINE) is None


def test_mic_volume_tracks_links_and_uses_resolved_source() -> None:
    """El chip trackea nodos, enlaces y grupos y pinta el nodo resuelto."""
    contents = MIC_VOLUME.read_text(encoding="utf-8")

    assert 'import "./MicState.js" as MicState' in contents
    assert "Pipewire.nodes ? Pipewire.nodes.values : []" in contents
    assert "Pipewire.linkGroups ? Pipewire.linkGroups.values : []" in contents
    assert "Pipewire.links ? Pipewire.links.values : []" in contents
    assert "PwLinkState.Active" in contents
    assert "MicState.evaluate({" in contents
    assert "PwObjectTracker { objects: root.pipewireNodes }" in contents
    assert "PwObjectTracker { objects: root.pipewireLinkGroups }" in contents
    assert "PwObjectTracker { objects: root.pipewireLinks }" in contents
    assert "readonly property var source: root.micState.source" in contents
    assert "readonly property bool micActive: root.micState.captureActive" in contents
    assert "audioNode: root.source" in contents
    assert "microphone: true" in contents
    # La intención de visibilidad va en `wantsVisible` (el slot no lee
    # `item.visible`, que ciclaría al ocultar el slot).
    assert "property bool wantsVisible: root.micActive" in contents
    assert "visible: root.wantsVisible" in contents
    # La causa anterior: enlaces sin estado y comparación por nombre con el
    # fuente por defecto.
    assert "links.some(" not in contents
    assert "link.source.name === root.sourceName" not in contents


def test_quick_settings_uses_the_same_robust_mic_resolution() -> None:
    """Configs rápidas muestra el micro si hay fuente o captura activa."""
    contents = QUICK_SETTINGS.read_text(encoding="utf-8")

    assert 'import "../bar/MicState.js" as MicState' in contents
    assert "Pipewire.defaultAudioSource" in contents
    assert "Pipewire.preferredDefaultAudioSource" in contents
    assert "Pipewire.linkGroups ? Pipewire.linkGroups.values : []" in contents
    assert "Pipewire.links ? Pipewire.links.values : []" in contents
    assert "PwLinkState.Active" in contents
    assert "MicState.evaluate({" in contents
    assert "objects: root.pipewireLinkGroups" in contents
    assert "objects: root.pipewireLinks" in contents
    assert "readonly property var source: root.micState.source" in contents
    assert "readonly property bool hasMicrophone: root.micState.hasSource" in contents
    assert "visible: root.hasMicrophone" in contents
    assert "Pipewire.preferredDefaultAudioSource = node" in contents
    # El deslizador y el mute siguen usando root.source (ya resuelto).
    mic = contents[contents.index("// Micrófono"):contents.index("// Brillo")]
    assert "id: micSlider" in mic
    assert "root.source && root.source.audio" in mic
    assert "onMoved:" in mic
    assert "root.source.audio.volume = value" in mic
    assert "onIconActivated:" in mic
    assert "root.source.audio.muted = !root.source.audio.muted" in mic


def test_bar_keeps_mic_popup_contract_and_slot_visibility() -> None:
    """La barra conserva sus dos instancias de mic y el arreglo de ancho."""
    contents = BAR.read_text(encoding="utf-8")
    slot = BAR_SLOT.read_text(encoding="utf-8")
    chip = VOLUME_CHIP.read_text(encoding="utf-8")

    assert len(re.findall(r'bar\.noteLocalPopup\(\s*"mic",\s*popupOpen\)', contents)) >= 2
    assert "MicVolume {" in contents
    assert 'case "mic": return hMic;' in contents
    # El slot decide por `wantsVisible` del módulo, no por `item.visible`
    # (ciclo: al ocultar el slot, Qt marca visible=false en el hijo).
    assert "readonly property bool moduleHidden:" in slot
    assert "loader.item.wantsVisible === false" in slot
    assert "visible: root.editing || !root.moduleHidden" in slot
    assert "loader.item.visible" not in slot
    assert "onModuleHiddenChanged: root.syncWidth()" in slot
    assert "onVisibleChanged: {" in chip


def test_mic_pixel_icons_exist_and_are_mapped() -> None:
    """El icono pixel de micrófono y silenciado existe y no viene de LineIcon."""
    pixel_js = PIXEL_ICONS.read_text(encoding="utf-8")

    assert '"mic": "kabuto-mic"' in pixel_js
    assert '"mic": "mic.svg"' in pixel_js
    assert '"mic-muted": "kabuto-mic-off"' in pixel_js
    assert '"microphone-sensitivity-muted": "mic-muted"' in pixel_js
    for filename in ("kabuto-mic.svg", "kabuto-mic-off.svg"):
        asset = PIXEL_DIR / filename
        assert asset.is_file(), f"falta el icono pixel {filename}"
        svg = asset.read_text(encoding="utf-8")
        assert 'viewBox="0 0 16 16"' in svg
        assert 'shape-rendering="crispEdges"' in svg
    for filename in ("mic.svg", "mic-muted.svg"):
        assert (LINE_DIR / filename).is_file()
