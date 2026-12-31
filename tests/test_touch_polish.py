"""Pulido del notch touch/handheld y de su singleton de estado.

Fija el contrato visual y de capas de ``modules/touch/WindowNotch.qml``
(fondo popup con borde, jerarquía de controles, hover/pulsado en dos capas,
fundido sólo de opacidad, overlay por encima de ventanas a pantalla completa
y máscara que se colapsa al ocultarse) y la robustez de
``theme/HandheldMode.qml`` (parser tolerante, helpers puros, cola de
escrituras sin redundancias y errores que conservan el estado optimista de
la UI).
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
NOTCH = REPOSITORY_ROOT / "modules" / "touch" / "WindowNotch.qml"
HANDHELD = REPOSITORY_ROOT / "theme" / "HandheldMode.qml"
QMLLDIR = REPOSITORY_ROOT / "theme" / "qmldir"
ICONS_DIR = REPOSITORY_ROOT / "assets" / "icons" / "line"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def extract_function(source: str, name: str) -> str:
    """Extrae una función QML/JS completa contando llaves."""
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


# ── WindowNotch: capas, máscara y geometría ────────────────────────────────


def test_notch_keeps_public_contract_and_layer_shell_safety() -> None:
    notch = contents(NOTCH)

    assert "PanelWindow {" in notch
    assert "required property var modelData" in notch
    assert 'property string side: "right"' in notch
    assert "property bool hasWindow: false" in notch
    assert 'property string activeOutput: ""' in notch
    assert "property var windows: []" in notch
    assert "property bool maximized: false" in notch
    assert "property bool fullScreen: false" in notch
    assert "property bool suppressed: false" in notch
    assert "property bool revealed: false" in notch
    assert "signal overviewRequested()" in notch
    assert "signal windowsRequested()" not in notch
    assert "signal appsRequested()" not in notch
    assert "signal quickSettingsRequested()" not in notch
    assert "signal controlRequested(string action)" in notch

    # Superficie overlay no interactiva fuera del notch.
    assert "WlrLayershell.layer: WlrLayer.Overlay" in notch
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in notch
    assert notch.count("WlrLayershell.namespace") == 1
    assert 'WlrLayershell.namespace: "utility"' in notch
    assert "exclusiveZone: -2" in notch
    assert "focusable: false" in notch
    assert "mask: Region { item: hitArea }" in notch

    # Anclado al borde elegido y a alto completo en cualquier escala.
    assert "top: true" in notch
    assert "bottom: true" in notch
    assert "left: !root.rightSide" in notch
    assert "right: root.rightSide" in notch
    assert "implicitWidth: root.windowWidth" in notch
    assert "implicitHeight: root.screen ? root.screen.height : 1080" in notch
    assert "readonly property bool rightSide: root.side !== \"left\"" in notch

    # La máscara es el asa plegada o el notch desplegado; nunca una franja
    # que tape la ventana cuando está oculto.
    assert "readonly property bool open: root.shown" in notch
    assert "width: hitArea.open ? (root.notchWidth + root.lift) : root.hotEdge" in notch
    assert "height: hitArea.open ? root.contentHeight : root.handleHitHeight" in notch
    assert "x: !hitArea.open" in notch
    assert "y: hitArea.open" in notch

    # Sólo aparece en la pantalla donde vive la ventana activa y se desmapea
    # cuando no hay ventana o hay un menú abierto. Como overlay no se oculta
    # por estar la ventana a pantalla completa: queda en WlrLayer.Overlay,
    # por encima de ActiveLayer de KWin.
    assert "readonly property bool onActiveScreen:" in notch
    assert "if (!root.hasWindow)" in notch
    assert "return output === root.screenName;" in notch
    assert "readonly property bool active: HandheldMode.enabled && HandheldMode.loaded" in notch
    assert "readonly property bool available: root.active && root.onActiveScreen" in notch
    assert "&& !root.suppressed" in notch
    assert "&& !root.fullScreen" not in notch
    assert "readonly property bool shown: root.available && root.revealed" in notch
    assert "visible: root.available" in notch

    # Asa deslizable tipo móvil y auto-recogido.
    assert "function reveal()" in notch
    assert "function hide()" in notch
    # El asa sólo existe recogida: tocar siempre despliega (idempotente); no
    # hay toggle() que pueda alternar abrir/cerrar por doble entrega.
    assert "function toggle()" not in notch
    assert "root.toggle()" not in notch
    assert "TouchGestures.direction(" in notch
    assert "handleMouse.gestureHandled = true;" in notch
    assert "root.reveal();" in notch
    assert "id: autoHide" in notch
    assert "interval: Theme.touchRevealHold" in notch
    assert "root.hide();" in notch
    assert "bodyDrag.swiped = true;" in notch


# ── WindowNotch: estética, tokens y feedback táctil ────────────────────────


def test_notch_uses_theme_tokens_and_material_dock_surface() -> None:
    notch = contents(NOTCH)

    assert "QtQuick.Controls" not in notch
    assert "BackgroundEffect" not in notch
    # La superficie del perfil se pinta con MultiEffect, igual que la barra
    # y el dock, para aplicar también su sombra y no quedar plana.
    assert "MultiEffect {" in notch
    assert "layer.enabled: true" in notch
    assert "layer.effect: MultiEffect" in notch
    assert "source: notchSurface" not in notch
    assert "shadowEnabled: Theme.shadowOpacity > 0" in notch
    assert "shadowColor: Theme.shadowColor" in notch
    assert "shadowOpacity: Theme.shadowOpacity" in notch
    assert "shadowBlur: Theme.shadowBlur" in notch
    # El aire de la sombra va en la ventana, sin recortar el lado interior.
    assert "readonly property int shadowRoom: Theme.shadowPad" in notch
    assert "root.notchWidth + root.lift + root.innerMargin + root.shadowRoom" in notch
    assert re.search(r"#[0-9a-fA-F]{3,8}\b", notch) is None
    assert "Qt.rgba(" not in notch
    assert 'color: "black"' not in notch
    assert 'color: "white"' not in notch

    # La superficie y las formas se comparten con barra/dock: labio,
    # contenida o píldora, con el perfil visual activo. El labio usa la
    # silueta cóncava real y el aire vertical derivado de su cuña mantiene
    # los botones dentro de la superficie.
    assert 'variant: "dock"' in notch
    assert "visible: false" not in notch
    assert "showBorder: true" in notch
    assert "radius: root.surfaceRadius" in notch
    assert 'lip: root.notchShape === "lip"' in notch
    assert "lipSide: root.side" in notch
    # La pestaña usa flushSide con el lado elegido (nunca con el nombre de la
    # forma); el resto de formas deja las cuatro esquinas iguales.
    assert 'flushSide: root.notchShape === "tab" ? root.side : ""' in notch
    assert "readonly property int lipInset: Math.min(Math.floor(root.notchWidth / 2)," in notch
    assert "root.lipInset + 6" in notch
    assert "readonly property int verticalPadding: {" in notch
    assert "notchColumn.implicitHeight + root.verticalPadding * 2" in notch
    assert "readonly property string notchShape: Theme.notchShape" in notch
    assert "HandheldMode.notchMetrics(" in notch
    assert "Theme.barHeight, Theme.dockHeight, HandheldMode.dockScale" in notch
    # Nuevas formas del notch: pestaña pegada al borde con lift 0 e isla
    # flotante más separada con radio y aire propios.
    assert 'if (root.notchShape === "island")' in notch
    assert "readonly property int surfaceRadius: {" in notch
    assert 'if (root.notchShape === "tab")' in notch
    assert "root.notchWidth * 0.38" in notch
    assert "root.notchWidth + root.lift + root.innerMargin + root.shadowRoom" in notch
    assert "width: hitArea.open ? (root.notchWidth + root.lift) : root.hotEdge" in notch

    surface = (REPOSITORY_ROOT / "components" / "StyledSurface.qml").read_text(
        encoding="utf-8"
    )
    assert 'property string flushSide: ""' in surface
    assert "function flushPath(ctx, x, y, w, h, radius, side)" in surface
    assert 'side === "left" ? 0 : rr' in surface
    assert 'side === "right" ? 0 : rr' in surface
    assert 'root.flushSide === "left" || root.flushSide === "right"' in surface
    # El notch repinta sus superficies al volver a mapearse/desplegarse para
    # que un cambio de estilo con los menús abiertos no quede con el Canvas
    # viejo (oculto mientras se elige el perfil).
    assert "property int repaintToken: 0" in surface
    assert "onRepaintTokenChanged: canvas.requestPaint()" in surface
    assert "property int surfaceRevision: 0" in notch
    assert "root.surfaceRevision++" in notch
    assert notch.count("repaintToken: root.surfaceRevision") >= 4

    # La vista previa de Apariencia dibuja el labio del notch con cuñas
    # cóncavas reales, no como un rectángulo redondeado.
    forma = (REPOSITORY_ROOT / "modules" / "secondmenu" / "FormaPanel.qml").read_text(
        encoding="utf-8"
    )
    assert "function shellLipPath(ctx, x, y, w, h, radius, side)" in forma
    assert 'shellLipPath(ctx, w - 18, 5, 14, h - 10, 4.5, "right")' in forma
    assert 'shellLipPath(ctx, 8, 4, w - 16, 24, 6, "top")' in forma
    assert 'shellLipPath(ctx, 8, h - 26, w - 16, 24, 6, "bottom")' in forma
    assert "labio cóncavo" in forma
    assert 'label: "Clásico"' not in forma

    # Botones táctiles escalados con barra/dock e iconos lineales centrados.
    assert "width: root.buttonSize" in notch
    assert "height: root.buttonSize" in notch
    assert "LineIcon {" in notch
    assert "anchors.centerIn: parent" in notch
    assert "size: root.iconSize" in notch
    assert "IconImage" not in notch
    assert 'icon: "grid"' in notch
    assert 'root.overviewRequested();' in notch
    assert 'icon: "window"' not in notch
    assert 'icon: "apps"' not in notch
    assert 'icon: "sliders"' not in notch
    assert 'icon: "minimize"' in notch
    assert 'icon: root.maximized ? "restore" : "maximize"' in notch
    assert 'icon: "close"' in notch

    # Botón dedicado para ocultar el panel (no una muesca/asa dibujada).
    assert "collapseGrip" not in notch
    assert 'icon: root.rightSide ? "chevron-right" : "chevron-left"' in notch
    assert "root.hide();" in notch

    # Separador tonal entre accesos y controles de ventana.
    assert "color: Theme.hairline" in notch
    assert "color: Theme.m3Primary" in notch

    # Hover/pulsado en dos capas opacas y con los tiempos del tema.
    assert notch.count("StyledSurface {") >= 4
    assert 'variant: "chip"' in notch
    assert 'variant: "focus"' in notch
    assert "opacity: buttonHover.hovered || button.pressed ? 1 : 0" in notch
    assert "duration: Theme.durFast" in notch
    assert notch.count("easing.type: Easing.OutQuart") >= 3
    assert "scale: button.pressed ? 0.94 : 1" in notch

    # Cerrar con tinte de error; iconos normales con tokens de tinta.
    assert "Theme.m3Error" in notch
    assert "Theme.iconTint" in notch
    assert "Theme.iconTintHover" in notch
    assert "Theme.text" not in notch
    assert "Theme.textDim" not in notch


def test_notch_fades_only_with_opacity() -> None:
    notch = contents(NOTCH)

    assert "duration: root.shown ? Theme.dur : Theme.durFast" in notch
    assert "Transition" not in notch
    assert "Translate" not in notch
    assert "NumberAnimation on x" not in notch
    assert "NumberAnimation on y" not in notch
    assert "NumberAnimation on scale" not in notch


# ── HandheldMode: helpers puros y tolerancia al payload ────────────────────


def test_handheld_mode_keeps_public_api_and_pure_helpers() -> None:
    mode = contents(HANDHELD)
    qmldir = contents(QMLLDIR)

    assert "singleton HandheldMode 1.0 HandheldMode.qml" in qmldir
    assert "pragma Singleton" in mode
    assert "property bool enabled: false" in mode
    assert 'property string side: "right"' in mode
    assert "property bool tiling: true" in mode
    assert "property bool loaded: false" in mode
    assert 'property string lastError: ""' in mode
    assert "readonly property bool notchLeft: root.side === \"left\"" in mode
    assert "readonly property bool notchRight: !root.notchLeft" in mode
    assert "readonly property int notchWidth: 52" in mode
    assert "readonly property int notchButtonSize: 42" in mode
    assert "property real dockScale: 1.0" in mode
    assert 'path: root.configDir + "/dock.json"' in mode
    assert "function normalizeDockScale(value)" in mode
    assert "function notchMetrics(barHeight, dockHeight, dockScale)" in mode
    assert "function setEnabled(value)" in mode
    assert "function setSide(value)" in mode
    assert "function setTiling(value)" in mode
    assert "function toggleEnabled()" in mode
    assert "function toggleTiling()" in mode
    assert "function normalizeSide(value)" in mode
    assert "function parsePayload(text)" in mode
    assert "QtQuick.Controls" not in mode


def test_handheld_mode_parses_payloads_tolerantly_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    source = contents(HANDHELD)
    functions = "\n".join(
        extract_function(source, name)
        for name in ("normalizeSide", "boolValue", "stateKey", "parsePayload")
    )
    harness = """
const cases = {
    sides: [
        normalizeSide("LEFT"),
        normalizeSide(" left "),
        normalizeSide("arriba"),
        normalizeSide(null),
        normalizeSide(undefined)
    ],
    bools: [
        boolValue(true, false),
        boolValue("true", false),
        boolValue("TRUE", false),
        boolValue(" false ", true),
        boolValue(0, true),
        boolValue(1, false),
        boolValue(undefined, true)
    ],
    keys: [
        stateKey(true, "left", false),
        stateKey(false, "right", true)
    ],
    full: parsePayload('{"enabled":true,"side":"left","tiling":false}'),
    alias: parsePayload('{"enabled":"true","notchSide":"LEFT"}'),
    defaults: parsePayload(""),
    malformed: parsePayload("{no es json"),
    array: parsePayload("[1,2,3]"),
    badSide: parsePayload('{"enabled":true,"side":42}')
};
process.stdout.write(JSON.stringify(cases));
"""
    result = subprocess.run(
        [node, "-e", functions + harness],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    assert payload["sides"] == ["left", "left", "right", "right", "right"]
    assert payload["bools"] == [True, True, True, False, False, True, True]
    assert payload["keys"] == ["1|left|0", "0|right|1"]
    assert payload["full"] == {
        "enabled": True,
        "side": "left",
        "tiling": False,
    }
    assert payload["alias"] == {"enabled": True, "side": "left", "tiling": True}
    defaults = {"enabled": False, "side": "right", "tiling": True}
    assert payload["defaults"] == defaults
    assert payload["malformed"] == defaults
    assert payload["array"] == defaults
    assert payload["badSide"] == {"enabled": True, "side": "right", "tiling": True}


# ── HandheldMode: cola de escrituras y tolerancia a fallos ─────────────────


def test_notch_metrics_follow_bar_dock_and_dock_scale_with_node() -> None:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")

    source = contents(HANDHELD)
    functions = "\n".join(
        extract_function(source, name)
        for name in ("normalizeDockScale", "notchMetrics")
    )
    harness = """
const cases = {
    defaults: notchMetrics(40, 52, 1),
    compact: notchMetrics(40, 52, 0.8),
    large: notchMetrics(48, 64, 1.2),
    invalid: notchMetrics(-1, "x", 9),
    lowClamp: notchMetrics(20, 20, 0.75)
};
process.stdout.write(JSON.stringify(cases));
"""
    result = subprocess.run(
        [node, "-e", functions + harness],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    payload = json.loads(result.stdout)

    assert payload["defaults"] == {
        "buttonSize": 42,
        "width": 52,
        "gap": 6,
        "iconSize": 19,
        "hotEdge": 17,
        "handleLength": 65,
    }
    # El grosor coincide con el dock (52) y el botón deja aire lateral.
    assert payload["defaults"]["width"] == 52
    assert payload["compact"]["buttonSize"] == 36
    assert payload["compact"]["width"] == 44
    assert payload["compact"]["iconSize"] == 17
    assert payload["compact"]["hotEdge"] == 16
    assert payload["compact"]["handleLength"] == 55
    assert payload["large"]["buttonSize"] == 52
    assert payload["large"]["width"] == 64
    assert payload["large"]["iconSize"] == 24
    assert payload["large"]["hotEdge"] == 20
    assert payload["large"]["handleLength"] == 72
    assert payload["invalid"] == payload["defaults"]
    assert payload["lowClamp"]["buttonSize"] == 36
    assert payload["lowClamp"]["width"] == 44


def test_handheld_mode_serializes_writes_and_avoids_redundancy() -> None:
    mode = contents(HANDHELD)

    # Cola con estado {writing, writeQueued} y última clave confirmada.
    assert "property bool writing: false" in mode
    assert "property bool writeQueued: false" in mode
    assert "property string savedKey: \"\"" in mode
    assert "function flushWrite()" in mode
    assert "if (!root.loaded || root.writing || !root.writeQueued)" in mode
    assert "if (key === root.savedKey)" in mode
    assert "root.savedKey = root.inflightKey" in mode
    assert "root.savedKey = root.stateKey(state.enabled, state.side, state.tiling)" in mode
    assert '"kabuto-wm", "handheld", "--set"' in mode
    assert "writer.running = true" in mode

    # Al terminar una escritura se encola la siguiente con el estado más
    # reciente en lugar de perderla.
    assert "if (root.writeQueued)" in mode
    assert mode.count("root.flushWrite();") >= 2

    # Errores del backend: se guarda el mensaje y no se revierte el estado
    # optimista de la UI; los reintentos están acotados.
    assert "No se pudo aplicar el modo handheld" in mode
    assert "No se pudo leer la configuración handheld" in mode
    assert "property string attemptError: \"\"" in mode
    assert "property string loadError: \"\"" in mode
    assert "retryTimer" in mode
    assert "root.retryAttempts < 2" in mode
    assert "root.pending" in mode
    assert "function nudgeRetry()" in mode

    writer_block = mode.split("id: writer", 1)[1].split("id: retryTimer", 1)[0]
    assert "root.enabled =" not in writer_block
    assert "root.side =" not in writer_block
    assert "root.tiling =" not in writer_block

    # Loader tolerante: si falla no inventa estado; conserva lastError y
    # reintenta con backoff acotado hasta recibir una respuesta válida.
    loader_block = mode.split("id: loader", 1)[1].split("id: writer", 1)[0]
    assert "root.loaderStdout" in loader_block
    assert "root.applyPayload(payload)" in loader_block
    assert "loaderRetryTimer" in mode
    assert "root.loaderRetryAttempts < 3" in mode
    assert "command: [\"kabuto-wm\", \"handheld\"]" in loader_block
    assert "command: [\"kabuto-wm\", \"handheld\", \"--apply\"]" in mode


def test_touch_icons_are_present_for_the_notch() -> None:
    for name in ("window", "minimize", "maximize", "restore", "close",
            "handheld", "chevron-left", "chevron-right"):
        svg = ICONS_DIR / f"{name}.svg"
        assert svg.is_file(), name
        text = contents(svg)
        assert 'viewBox="0 0 24 24"' in text
        assert 'stroke-width="1.8"' in text
        assert 'stroke-linecap="round"' in text
        assert 'stroke-linejoin="round"' in text
