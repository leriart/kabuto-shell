"""Rendimiento y regresiones de StyledSurface (Canvas/halftone) e iconos.

Fija que el Canvas de StyledSurface no pinte capas ocultas o con opacidad 0,
que no duplique peticiones de repintado, que los cambios de opacidad del Item
no ensucien la superficie ya pintada y que el halftone en ángulos rectos
agrupe los puntos en una sola ruta por fila sin trigonometría por punto,
manteniendo exactamente la misma geometría y colores que el algoritmo
genérico. También fija que LineIcon no cree dos capas offscreen por icono.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
STYLED_SURFACE = REPOSITORY_ROOT / "components" / "StyledSurface.qml"
LINE_ICON = REPOSITORY_ROOT / "modules" / "icons" / "LineIcon.qml"
HOVER_CHIP = REPOSITORY_ROOT / "components" / "HoverChip.qml"


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _extract_functions(source: str, names: list[str]) -> str:
    pieces: list[str] = []
    for name in names:
        start = source.index(f"function {name}(")
        opening = source.index("{", start)
        depth = 0
        in_string = False
        index = opening
        while index < len(source):
            char = source[index]
            if in_string:
                if char == "\\":
                    index += 2
                    continue
                if char == '"':
                    in_string = False
                index += 1
                continue
            if char == '"':
                in_string = True
            elif char == "/" and index + 1 < len(source) and source[index + 1] == "/":
                newline = source.find("\n", index)
                index = len(source) if newline == -1 else newline
                continue
            elif char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    pieces.append(source[start : index + 1])
                    break
            index += 1
        else:
            raise AssertionError(f"función sin cerrar: {name}")
    return "\n".join(pieces)


def test_canvas_skips_hidden_zero_opacity_and_zero_size_surfaces() -> None:
    surface = contents(STYLED_SURFACE)

    assert "property bool paintDirty: true" in surface
    assert "property bool paintScheduled: false" in surface
    assert "readonly property bool paintVisible: !root.fastSolid" in surface
    visible = surface[surface.index("readonly property bool paintVisible:"):
                      surface.index("function scheduleSurfacePaint()")]
    for condition in (
        "root.visible",
        "root.opacity > 0",
        "root.width > 0",
        "root.height > 0",
    ):
        assert condition in visible, condition

    schedule = _extract_functions(surface, ["scheduleSurfacePaint", "requestSurfacePaint"])
    assert "root.paintScheduled" in schedule
    assert "root.paintDirty" in schedule
    assert "root.paintVisible" in schedule
    assert "root.paintScheduled = true;" in schedule
    assert "canvas.requestPaint();" in schedule

    # Component.onCompleted ya no dispara un repintado incondicional; los
    # handlers de estado/geometría pasan por el filtro de visibilidad.
    assert "Component.onCompleted: if (!root.fastSolid) canvas.requestPaint()" not in surface
    assert "Component.onCompleted: root.requestSurfacePaint()" in surface
    assert "onSurfaceChanged: {" in surface
    surface_changed = surface[surface.index("onSurfaceChanged: {"):
                              surface.index("onBackgroundOpacityChanged:")]
    assert "if (!root.fastSolid)" in surface_changed
    assert "root.requestSurfacePaint();" in surface_changed
    assert "if (!root.fastSolid) canvas.requestPaint()" not in surface

    # Un cambio de opacidad del Item no ensucia ni repinta un Canvas ya
    # pintado: sólo despacha el primer pintado pendiente si lo había.
    assert "onOpacityChanged: root.scheduleSurfacePaint()" in surface
    assert "onOpacityChanged: root.requestSurfacePaint()" not in surface
    assert "onOpacityChanged: if" not in surface

    # paintSurface se protege también si un requestPaint directo (lip,
    # repaintToken) llega con la superficie oculta o a opacidad 0.
    paint = surface[surface.index("function paintSurface()"):surface.index("Canvas {")]
    assert "if (!root.paintVisible) {" in paint
    assert "root.paintDirty = true;" in paint
    assert "root.paintDirty = false;" in paint

    # El contrato de visibilidad/repintado al volverse visible sigue vivo.
    canvas = surface[surface.index("Canvas {"):]
    assert "visible: !root.fastSolid" in canvas
    assert "onVisibleChanged: if (visible) requestPaint()" in canvas
    assert "onPaint: root.paintSurface()" in canvas


def test_surface_paint_scheduler_defers_and_deduplicates_requests() -> None:
    surface = contents(STYLED_SURFACE)
    functions = _extract_functions(
        surface, ["scheduleSurfacePaint", "requestSurfacePaint"])
    script = r"""
"use strict";
const functions = __FUNCTIONS__;
let requests = 0;
const canvas = { requestPaint() { requests++; } };
const root = {
    paintVisible: false,
    paintDirty: true,
    paintScheduled: false,
    fastSolid: false
};
const api = new Function("root", "canvas", functions + `
    root.scheduleSurfacePaint = scheduleSurfacePaint;
    root.requestSurfacePaint = requestSurfacePaint;
    return { schedule: scheduleSurfacePaint, request: requestSurfacePaint };
`)(root, canvas);

// Oculta, a opacity 0 o sin tamaño: queda sucia pero no pide pintura.
api.request();
const hidden = { requests, dirty: root.paintDirty, scheduled: root.paintScheduled };

// Al volverse pintable se solicita una sola vez y se marca programada.
root.paintVisible = true;
api.schedule();
api.schedule();
api.request();
const first = { requests, dirty: root.paintDirty, scheduled: root.paintScheduled };

// Fin del pintado: una nueva petición de opacidad no debe repintar; un
// cambio real de superficie sí.
root.paintScheduled = false;
root.paintDirty = false;
api.schedule();
const afterOpacity = { requests, dirty: root.paintDirty, scheduled: root.paintScheduled };
api.request();
const afterChange = { requests, dirty: root.paintDirty, scheduled: root.paintScheduled };

// Vuelve a ocultarse: no se pide pintura hasta que sea pintable.
root.paintScheduled = false;
root.paintDirty = false;
root.paintVisible = false;
api.request();
const hiddenAgain = { requests, dirty: root.paintDirty, scheduled: root.paintScheduled };

process.stdout.write(JSON.stringify({ hidden, first, afterOpacity, afterChange, hiddenAgain }));
"""
    script = script.replace("__FUNCTIONS__", json.dumps(functions))
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True,
        timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    assert out["hidden"] == {"requests": 0, "dirty": True, "scheduled": False}
    assert out["first"] == {"requests": 1, "dirty": True, "scheduled": True}
    assert out["afterOpacity"] == {"requests": 1, "dirty": False, "scheduled": False}
    assert out["afterChange"] == {"requests": 2, "dirty": True, "scheduled": True}
    assert out["hiddenAgain"] == {"requests": 2, "dirty": True, "scheduled": False}


HALFTONE_HARNESS = r"""
"use strict";
const functions = __FUNCTIONS__;

function makeContext(alpha) {
    const ops = {
        arcs: [], fills: 0, begins: 0, moves: 0,
        rects: [], styles: []
    };
    const ctx = {
        globalAlpha: alpha,
        _fillStyle: "",
        get fillStyle() { return this._fillStyle; },
        set fillStyle(value) {
            this._fillStyle = value;
            ops.styles.push(String(value));
        },
        fillRect(x, y, w, h) {
            ops.rects.push({ x, y, w, h, style: this._fillStyle,
                alpha: this.globalAlpha });
        },
        beginPath() { ops.begins++; },
        moveTo(x, y) { ops.moves++; },
        arc(x, y, r) { ops.arcs.push([x, y, r]); },
        fill() { ops.fills++; }
    };
    return { ctx, ops };
}

function makeRoot(stopFallback) {
    const root = {
        stopColor(stop) {
            if (!stop) return stopFallback;
            if (typeof stop === "string") return stop;
            if (Array.isArray(stop)) return stop[0] || stopFallback;
            return stop.color || stopFallback;
        }
    };
    return root;
}

function run(surface, width, height, alpha, stopFallback) {
    const { ctx, ops } = makeContext(alpha);
    const root = makeRoot(stopFallback || "#111111");
    const fn = new Function("root", "ctx", "Theme", "surface", "stops",
        "w", "h", "fullW", "fullH", "offX", "offY",
        functions + `
        root.halftoneDotRadius = halftoneDotRadius;
        root.paintAlignedHalftone = paintAlignedHalftone;
        paintHalftone(ctx, surface, stops, w, h, fullW, fullH, offX, offY);
    `);
    fn(root, ctx, { m3Primary: "#ff0000" }, surface, ["#111111"],
        width, height, width, height, 0, 0);
    return { ops, root, stopFallback };
}

// Algoritmo original de referencia (un fill() por punto).
function reference(surface, w, h, alpha) {
    const ht = surface.halftone || {};
    const dotMin = Number(ht.dotMin) || 0;
    const dotMax = Number(ht.dotMax) || 0;
    const start = ht.start === undefined ? 0 : Number(ht.start);
    const end = ht.end === undefined ? 1 : Number(ht.end);
    const angle = (Number(surface.angle) || 0) * Math.PI / 180;
    const cos = Math.cos(angle);
    const sin = Math.sin(angle);
    const centerX = w / 2;
    const centerY = h / 2;
    const corners = [
        [-centerX, -centerY], [w - centerX, -centerY],
        [-centerX, h - centerY], [w - centerX, h - centerY]
    ];
    let minGx = Infinity, maxGx = -Infinity;
    let minGy = Infinity, maxGy = -Infinity;
    let minProj = Infinity, maxProj = -Infinity;
    for (const [rx, ry] of corners) {
        const gx = cos * rx + sin * ry;
        const gy = -sin * rx + cos * ry;
        minGx = Math.min(minGx, gx); maxGx = Math.max(maxGx, gx);
        minGy = Math.min(minGy, gy); maxGy = Math.max(maxGy, gy);
        const projection = rx * sin + ry * cos;
        minProj = Math.min(minProj, projection);
        maxProj = Math.max(maxProj, projection);
    }
    const cellSize = Math.max(1, dotMax * 2);
    const range = Math.max(maxProj - minProj, 0.001);
    const activeStart = minProj + start * range;
    const activeEnd = minProj + end * range;
    const activeRange = Math.max(activeEnd - activeStart, 0.001);
    const ixMin = Math.floor(minGx / cellSize) - 1;
    const ixMax = Math.ceil(maxGx / cellSize) + 1;
    const iyMin = Math.floor(minGy / cellSize) - 1;
    const iyMax = Math.ceil(maxGy / cellSize) + 1;
    const dots = [];
    let fills = 0;
    for (let iy = iyMin; iy <= iyMax; ++iy) {
        for (let ix = ixMin; ix <= ixMax; ++ix) {
            const gx = ix * cellSize;
            const gy = iy * cellSize;
            const relX = cos * gx - sin * gy;
            const relY = sin * gx + cos * gy;
            const px = centerX + relX - 0;
            const py = centerY + relY - 0;
            const projection = relX * sin + relY * cos;
            let dotRadius;
            if (projection < activeStart) {
                const growth = (activeStart - projection) / activeRange;
                dotRadius = dotMax * (1 + growth);
            } else if (projection > activeEnd) {
                continue;
            } else {
                const t = (projection - activeStart) / activeRange;
                dotRadius = dotMax + (dotMin - dotMax) * t;
            }
            if (dotRadius <= 0.01)
                continue;
            if (px + dotRadius < 0 || px - dotRadius > w
                    || py + dotRadius < 0 || py - dotRadius > h)
                continue;
            dots.push([px, py, dotRadius]);
            fills++;
        }
    }
    return { dots, fills };
}

function dotKey(dot) {
    return dot[0].toFixed(3) + "," + dot[1].toFixed(3) + "," + dot[2].toFixed(3);
}

function sortedKeys(dots) {
    return dots.map(dotKey).sort();
}

const cases = [
    { name: "nothing-card", w: 160, h: 100, angle: 0, dotMin: 0.9, dotMax: 2,
      start: 0, end: 1, alpha: 1 },
    { name: "nothing-bar", w: 160, h: 40, angle: 0, dotMin: 1, dotMax: 2,
      start: 0, end: 1, alpha: 1 },
    { name: "angle-90", w: 140, h: 90, angle: 90, dotMin: 0.9, dotMax: 1.8,
      start: 0, end: 1, alpha: 1 },
    { name: "angle-180", w: 140, h: 90, angle: 180, dotMin: 0.9, dotMax: 2,
      start: 0, end: 1, alpha: 1 },
    { name: "angle-270", w: 140, h: 90, angle: 270, dotMin: 1, dotMax: 2,
      start: 0, end: 1, alpha: 1 },
    { name: "angle-33", w: 120, h: 80, angle: 33, dotMin: 0.9, dotMax: 2,
      start: 0, end: 1, alpha: 1 },
    { name: "translucent-growth", w: 120, h: 80, angle: 0,
      dotMin: 2, dotMax: 1.5, start: 0.2, end: 0.8, alpha: 0.6 }
];

const results = [];
for (const c of cases) {
    const surface = {
        kind: "halftone",
        angle: c.angle,
        stops: [["#111111", 0]],
        halftone: {
            dotMin: c.dotMin, dotMax: c.dotMax,
            start: c.start, end: c.end,
            dotColor: "#123456", backgroundColor: "#010203"
        }
    };
    const ref = reference(surface, c.w, c.h, c.alpha);
    const { ops } = run(surface, c.w, c.h, c.alpha);
    const alignedRows = c.angle === 90 || c.angle === 270
        ? new Set(ref.dots.map(d => d[0].toFixed(4))).size
        : new Set(ref.dots.map(d => d[1].toFixed(4))).size;
    const distinctY = new Set(ref.dots.map(d => d[1].toFixed(4))).size;
    const cellSize = Math.max(1, c.dotMax * 2);
    const radiusByRow = new Map();
    for (const dot of ref.dots) {
        const rowKey = (c.angle === 90 || c.angle === 270)
            ? dot[0].toFixed(4) : dot[1].toFixed(4);
        const entry = radiusByRow.get(rowKey) || { radius: dot[2], count: 0 };
        entry.count++;
        radiusByRow.set(rowKey, entry);
    }
    let expectedSafeFills = 0;
    for (const entry of radiusByRow.values())
        expectedSafeFills += entry.radius <= cellSize * 0.5 ? 1 : entry.count;
    results.push({
        name: c.name,
        arcs: ops.arcs.length,
        refDots: ref.dots.length,
        refFills: ref.fills,
        fills: ops.fills,
        begins: ops.begins,
        moves: ops.moves,
        distinctY,
        alignedRows,
        expectedSafeFills,
        expectedBg: {
            x: 0, y: 0, w: c.w, h: c.h,
            style: "#010203", alpha: c.alpha
        },
        bg: ops.rects[0],
        styles: ops.styles,
        expectedKeys: sortedKeys(ref.dots),
        gotKeys: sortedKeys(ops.arcs),
        maxDistance: (() => {
            let max = 0;
            for (const dot of ops.arcs) {
                let best = Infinity;
                for (const other of ref.dots) {
                    const distance = Math.hypot(
                        dot[0] - other[0], dot[1] - other[1]);
                    if (distance < best)
                        best = distance;
                }
                if (best > max)
                    max = best;
            }
            return max;
        })()
    });
}

// En ángulos rectos no se llama a Math.cos/Math.sin (ni por punto ni por fila).
const originalCos = Math.cos;
const originalSin = Math.sin;
let trigCalls = 0;
Math.cos = () => { trigCalls++; return originalCos(0); };
Math.sin = () => { trigCalls++; return originalSin(0); };
const alignedTrigBefore = trigCalls;
for (const angle of [0, 90, 180, 270]) {
    const surface = {
        kind: "halftone", angle,
        stops: [["#111111", 0]],
        halftone: {
            dotMin: 0.9, dotMax: 2, start: 0, end: 1,
            dotColor: "#123456", backgroundColor: "#010203"
        }
    };
    run(surface, 100, 70, 1);
}
const alignedTrigCalls = trigCalls - alignedTrigBefore;
Math.cos = originalCos;
Math.sin = originalSin;

process.stdout.write(JSON.stringify({ results, alignedTrigCalls }));
"""


def _halftone_results() -> dict:
    surface = contents(STYLED_SURFACE)
    functions = _extract_functions(
        surface, ["halftoneDotRadius", "paintAlignedHalftone", "paintHalftone"])
    script = HALFTONE_HARNESS.replace("__FUNCTIONS__", json.dumps(functions))
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True,
        timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_halftone_aligned_batches_paths_and_matches_generic_math() -> None:
    out = _halftone_results()
    by_name = {entry["name"]: entry for entry in out["results"]}

    for name, entry in by_name.items():
        assert entry["arcs"] == entry["refDots"], name
        assert entry["gotKeys"] == entry["expectedKeys"], name
        assert entry["maxDistance"] < 1e-6, name
        assert entry["bg"] == entry["expectedBg"], name
        assert entry["styles"] == ["#010203", "#123456"], name

    # Ángulo 0: un fill() por fila (y nunca uno por punto), con moveTo+arc
    # agrupados en una sola ruta por fila.
    for name in ("nothing-card", "nothing-bar"):
        entry = by_name[name]
        assert entry["refFills"] == entry["refDots"]
        assert entry["fills"] == entry["distinctY"], name
        assert entry["fills"] < entry["arcs"] // 10, name
        assert entry["begins"] == entry["fills"], name
        assert entry["moves"] == entry["arcs"], name

    # Los otros ángulos rectos también agrupan por fila de la rejilla girada.
    for name in ("angle-90", "angle-180", "angle-270"):
        entry = by_name[name]
        assert entry["fills"] == entry["alignedRows"], name
        assert entry["fills"] <= entry["arcs"] // 10, name
        assert entry["begins"] == entry["fills"], name

    # Ángulo general: la geometría sigue siendo exacta y también reduce fill().
    general = by_name["angle-33"]
    assert general["fills"] <= general["distinctY"]
    assert general["fills"] < general["arcs"] // 10

    # Con alfa translúcido y solapamiento en la zona de crecimiento se vuelve
    # al relleno individual (sólo las filas con puntos solapados) para
    # conservar la mezcla de alfa exacta; las filas disjuntas siguen agrupadas.
    translucent = by_name["translucent-growth"]
    assert translucent["fills"] == translucent["expectedSafeFills"]
    assert translucent["fills"] > translucent["alignedRows"]
    assert translucent["fills"] < translucent["refFills"]

    # Sin trigonometría en los cuatro ángulos rectos.
    assert out["alignedTrigCalls"] == 0


def test_halftone_fallback_background_uses_surface_stop() -> None:
    surface = contents(STYLED_SURFACE)
    functions = _extract_functions(
        surface, ["halftoneDotRadius", "paintAlignedHalftone", "paintHalftone"])
    script = r"""
"use strict";
const functions = __FUNCTIONS__;
const surface = {
    kind: "halftone", angle: 0, stops: [["#abcdef", 0]],
    halftone: { dotMin: 0, dotMax: 2, start: 0, end: 1, dotColor: "#112233" }
};
const fills = [];
const arcs = [];
const ctx = {
    globalAlpha: 1, fillStyle: "",
    fillRect(x, y, w, h) { fills.push([x, y, w, h, this.fillStyle]); },
    beginPath() {}, moveTo() {},
    arc(x, y, r) { arcs.push([x, y, r]); },
    fill() {}
};
const root = {
    stopColor(stop) { return Array.isArray(stop) ? stop[0] : String(stop); }
};
new Function("root", "ctx", "Theme", "surface", "stops",
    "w", "h", "fullW", "fullH", "offX", "offY",
    functions + `
    root.halftoneDotRadius = halftoneDotRadius;
    root.paintAlignedHalftone = paintAlignedHalftone;
    paintHalftone(ctx, surface, stops, w, h, fullW, fullH, offX, offY);
`)(root, ctx, { m3Primary: "#ff0000" }, surface, [["#abcdef", 0]],
    40, 30, 40, 30, 0, 0);
process.stdout.write(JSON.stringify({ fills, arcs: arcs.length }));
"""
    script = script.replace("__FUNCTIONS__", json.dumps(functions))
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script], capture_output=True, text=True,
        timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout)
    assert out["fills"] == [[0, 0, 40, 30, "#abcdef"]]
    assert out["arcs"] > 0


def test_line_icon_uses_one_variant_and_gates_layers() -> None:
    icon = contents(LINE_ICON)

    # Una sola Image + un solo MultiEffect por LineIcon (antes había dos
    # ramas lineal/pixel con dos capas offscreen aunque una estuviera oculta).
    assert icon.count("Image {") == 1
    assert icon.count("MultiEffect {") == 1
    assert "Loader {" not in icon
    assert "Component {" not in icon
    assert "source: root.color.a > 0 ? root.effectiveSource : \"\"" in icon

    # La capa offscreen (y MultiEffect) sólo se activa si el icono es visible,
    # tiene tamaño, opacidad y tinta; y se evita por completo con blanco puro.
    assert "readonly property bool tintNeeded:" in icon
    assert "readonly property bool effectActive: root.visible && root.opacity > 0" in icon
    assert "&& root.width > 0 && root.height > 0 && root.color.a > 0" in icon
    assert "&& root.tintNeeded" in icon
    assert "layer.enabled: root.effectActive" in icon
    assert "layer.enabled: true" not in icon
    assert "autoPaddingEnabled: false" in icon
    assert "layer.smooth: !root.usePixel" in icon

    # Se conservan los contratos de rasterizado pixel/lineal y los tokens.
    assert "colorization: 1.0" in icon
    assert "colorizationColor: root.color" in icon
    assert "sourceSize.width: root.usePixel ? 16 : root.linePixelSize" in icon
    assert "sourceSize.height: root.usePixel ? 16 : root.linePixelSize" in icon
    assert "smooth: !root.usePixel" in icon
    # Sin mipmap ni en lineal ni en pixel: el sourceSize ya es el tamaño
    # pintado (no hay reducción que filtrar) y mipmap excluiría la textura
    # del atlas global, rompiendo el batching del scene graph en barra/dock.
    assert "mipmap: false" in icon
    assert "mipmap: !root.usePixel" not in icon
    assert "ShellLayout.shellScale" in icon
    assert "QtQuick.Controls" not in icon


def test_shader_mask_loader_instantiates_only_the_active_kind() -> None:
    """Una sola máscara viva: el Loader, no 13 Canvas dormidos.

    En kabuto/fastSolid (``shaderKind === ""``) y con la superficie oculta,
    a opacidad 0, sin tamaño o en Modo Gaming (``shaderActive`` falso) el
    Loader está inactivo y no instancia ningún Canvas/ShaderEffect; con
    shader activo instancia exactamente el Component del kind vigente.
    Sustituye la protección burda del crash de Qt 6.7 (f255494: sin Loader
    dinámico) por un contrato preciso: el árbol cargado no contiene ningún
    ``Connections``, el Loader es asíncrono y ``activeShaderMask``/
    ``repaintShaderMask`` usan ``shaderLoader.item`` con guardas.
    """
    surface = contents(STYLED_SURFACE)

    loader_start = surface.index("    Loader {\n        id: shaderLoader")
    loader_end = surface.index("\n    }\n", loader_start)
    loader = surface[loader_start:loader_end + 6]
    assert "asynchronous: true" in loader
    assert 'shaderKind !== ""' in loader
    assert "root.shaderActive" in loader
    assert "visible: active" in loader
    assert "if (!item)" in loader
    assert "item.host = root;" in loader
    assert "item.requestPaint();" in loader
    masks = {
        "comic": "StyledComicMask.qml",
        "pixel": "StyledPixelMask.qml",
        "acuarela": "StyledAcuarelaMask.qml",
        "crt": "StyledCrtMask.qml",
        "neon-glass": "StyledNeonMask.qml",
        "anime-glass": "StyledNeonMask.qml",
        "ukiyo": "StyledUkiyoMask.qml",
        "musgo": "StyledMusgoMask.qml",
        "yume": "StyledYumeMask.qml",
        "tetsu": "StyledTetsuMask.qml",
        "duelo": "StyledDueloMask.qml",
        "orbital": "StyledOrbitalMask.qml",
        "nacar": "StyledNacarMask.qml",
        "cauce": "StyledCauceMask.qml",
    }
    for kind, mask_file in masks.items():
        assert f'case "{kind}":' in loader, kind
        assert f'return "{mask_file}";' in loader, mask_file
    assert 'default: return "";' in loader

    # Ninguna máscara vive dentro de StyledSurface: las 13 están en sus
    # propios QML, de modo que cada instancia ya no crea 13 Component
    # dormidos. El Loader sólo carga el archivo del kind activo.
    components = REPOSITORY_ROOT / "components"
    assert "id: maskCanvas" not in surface
    assert "layer.enabled: true" not in surface
    assert "layer.effect:" not in surface
    for comp_id in ("comicShader", "pixelShader", "acuarelaShader",
                    "crtShader", "neonShader", "ukiyoShader", "musgoShader",
                    "yumeShader", "tetsuShader", "dueloShader",
                    "orbitalShader", "nacarShader", "cauceShader"):
        assert f"id: {comp_id}" not in surface, comp_id
    mask_files = sorted(set(masks.values()))
    assert len(mask_files) == 13
    for mask_file in mask_files:
        mask = contents(components / mask_file)
        assert mask.count("Canvas {") == 1
        assert "id: maskCanvas" in mask
        assert "property Item host: null" in mask
        assert "layer.enabled: true" in mask
        assert "layer.effect:" in mask
        assert "maskCanvas.host.paintShaderMask(maskCanvas)" in mask
        assert "Connections {" not in mask

    # La única Connections del archivo sigue en la raíz, fuera del Loader.
    assert surface.count("Connections {") == 1

    # activeShaderMask/repaintShaderMask: guardas sobre loader.item.
    active = _extract_functions(surface, ["activeShaderMask"])
    assert "shaderLoader.item" in active
    assert 'root.shaderKind === ""' in active
    assert "return null;" in active
    repaint = _extract_functions(surface, ["repaintShaderMask"])
    assert repaint.index("if (!root.shaderActive)") < repaint.index(
        "root.activeShaderMask()")
    assert 'typeof mask.requestPaint === "function"' in repaint
    # Ciclo de vida: perfil, tamaño, opacidad, visibilidad y GameMode
    # (vía shaderRenderActive/shaderActive) repintan al activarse.
    for handler in (
        "onProfileIdChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onWidthChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onHeightChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }",
        "onShaderActiveChanged: {",
        "if (root.shaderActive)",
    ):
        assert handler in surface, handler
    assert "readonly property bool shaderRenderActive: root.shaderSurface" in surface
    assert "&& !GameMode.active" in surface
    assert "onOpacityChanged: root.scheduleSurfacePaint()" in surface
    assert "onVisibleChanged: {" in surface


def test_hover_chip_hover_layer_is_not_rendered_when_transparent() -> None:
    chip = contents(HOVER_CHIP)

    assert "opacity: chip.hoverBackground && hover.hovered ? 1 : 0" in chip
    assert "visible: opacity > 0" in chip
    assert "Behavior on opacity" in chip
