"""Pool virtual fijo de la galería de fondos del lanzador.

La galería mantiene un único ``Flickable`` pero el ``Repeater`` instancia un
pool de slots fijo (filas visibles más overscan arriba y abajo). Al subir o
bajar, cada slot conserva su índice absoluto mientras siga dentro de la
ventana; sólo los slots del borde que quedan fuera de vista se reciclan. Así
las tarjetas visibles no se destruyen ni recargan sus miniaturas (sin
parpadeo), y a la vez nunca se crean delegados para el catálogo completo.

Estos tests fijan:

* que el modelo del Repeater es el pool fijo y nunca el catálogo ni un slice
  que se reasigne al cruzar de fila;
* que la altura total del contenido se calcula desde ``gridItems``;
* que cada delegado recibe su índice absoluto desde ``slotIndexes`` y se
  posiciona en coordenadas absolutas dentro del contenido;
* que ``visibleFirstRow`` es un entero que sólo cambia al cruzar de fila y
  que el reciclado conserva los slots solapados;
* que las miniaturas conservan ``sourceSize`` acotado y no llenan la caché
  global de pixmaps (el pool fijo retiene sólo las visibles);
* la aritmética pura (primera fila, límites del pool y reciclado) ejecutada
  con ``node`` sobre las funciones reales extraídas del QML.
"""

from __future__ import annotations

import json
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
GALLERY = REPOSITORY_ROOT / "modules" / "appmenu" / "WallpaperGallery.qml"


def contents() -> str:
    return GALLERY.read_text(encoding="utf-8")


def _function(source: str, name: str) -> str:
    start = source.index(f"function {name}(")
    open_brace = source.index("{", start)
    depth = 0
    for index in range(open_brace, len(source)):
        char = source[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start : index + 1]
    raise AssertionError(f"función sin cerrar: {name}")


def _property_block(source: str, marker: str, end_markers: tuple[str, ...]) -> str:
    begin = source.index(marker)
    ends = [
        pos
        for pos in (source.find(m, begin + len(marker)) for m in end_markers)
        if pos != -1
    ]
    return source[begin : min(ends) if ends else len(source)]


def _run_node(script: str) -> dict:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    result = subprocess.run(  # noqa: S603
        [node, "-e", script],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


# ── Contrato estático: un solo scroll, pool fijo ──────────────────────────


def test_gallery_keeps_exactly_one_flickable_and_no_nested_lists() -> None:
    source = contents()

    assert source.count("Flickable {") == 1
    assert "Flickable.VerticalFlick" in source
    assert "boundsBehavior: Flickable.StopAtBounds" in source
    assert "interactive: contentHeight > height" in source
    for forbidden in ("ListView {", "GridView {", "ScrollView {", "QtQuick.Controls"):
        assert forbidden not in source
    # Sin scroll anidado: el único desplazamiento es el del Flickable raíz
    # de la galería; la capa del pool no tiene Flickable propio.
    assert source.count("contentY") >= 3  # onContentYChanged + usos existentes


def test_repeater_uses_fixed_slot_pool_not_moving_slice() -> None:
    source = contents()

    assert "model: root.poolSize" in source
    assert source.count("model: root.poolSize") == 1
    assert "model: root.active ? root.windowItems : []" not in source
    assert "model: root.active ? root.gridItems : []" not in source
    assert "windowItems" not in source

    pool = _property_block(
        source,
        "readonly property int overscanRows: 2",
        ("\n    function computePoolBounds",),
    )
    assert "property var slotIndexes: []" in source
    assert "readonly property int overscanRows: 2" in source
    assert "windowVisibleRows + root.overscanRows * 2" in pool
    assert "windowPoolRows" in pool
    assert "root.active && root.gridItemCount > 0" in pool
    assert "root.windowPoolRows * Math.max(1, root.gridColumns)" in pool
    # El reciclado tiene funciones puras propias y conserva asignaciones.
    assert "function computePoolBounds(" in source
    assert "function recycleSlotAssignments(" in source
    assert "function syncGallerySlots(" in source
    assert "function slotIndexAt(slot)" in source
    assert "function itemAtSlot(slot)" in source
    recycle = _function(source, "recycleSlotAssignments")
    assert "idx >= first && idx <= last" in recycle
    assert "used[idx] = true" in recycle
    assert "next[i] = idx" in recycle


def test_grid_items_remains_the_full_catalog_for_navigation() -> None:
    source = contents()

    begin = source.index("readonly property var gridItems:")
    block = source[begin : source.index("readonly property int safeIndex", begin)]
    assert "root.onlineMode ? root.onlineItems" in block
    assert "root.filteredWallpapers" in block
    assert ": []" in block

    # Selección, activación y desplazamiento de teclado operan sobre el
    # catálogo completo, no sobre el pool.
    for name in ("select", "moveSelection", "activateCurrent", "scrollToSelection"):
        fn = _function(source, name)
        assert "root.gridItems" in fn or "root.safeIndex" in fn, name
    assert "list[root.safeIndex]" in _function(source, "activateCurrent")
    assert "galleryFlick.contentHeight" in _function(source, "scrollToSelection")


def test_total_height_comes_from_all_items_not_partial_grid() -> None:
    source = contents()

    assert "contentHeight: Math.max(galleryFlick.height," in source
    assert "root.gridContentHeight + 4" in source
    assert "galleryGrid.implicitHeight" not in source
    assert "height: Math.max(0, root.gridContentHeight + 4)" in source

    height = _property_block(
        source,
        "readonly property int gridContentHeight:",
        ("\n    readonly property int windowVisibleRows",),
    )
    assert "gridRowCount * cardHeight" in height
    assert "(gridRowCount - 1) * cardSpacing" in height

    rows = _property_block(
        source,
        "readonly property int gridRowCount:",
        ("\n    readonly property int gridContentHeight",),
    )
    assert "Math.ceil(gridItemCount /" in rows
    assert "Math.max(1, gridColumns)" in rows


def test_delegate_uses_recycled_slot_absolute_index_and_shows_items() -> None:
    source = contents()
    delegate = source.split("id: wallpaperCard", 1)[1].split(
        "\n                    }\n                }\n            }\n        }", 1
    )[0]

    assert "id: galleryGrid" in source
    assert "required property int index" in delegate
    assert "required property var modelData" not in delegate
    assert "readonly property var itemData:" in delegate
    assert "root.itemAtSlot(wallpaperCard.index) || ({})" in delegate
    assert "readonly property int absoluteIndex:" in delegate
    assert "root.slotIndexAt(wallpaperCard.index)" in delegate
    assert "readonly property bool populated:" in delegate
    assert "visible: wallpaperCard.populated" in delegate
    assert "root.safeIndex === wallpaperCard.absoluteIndex" in delegate
    # Posición absoluta dentro del contenido, no rejilla que se traslade.
    assert "readonly property int slotColumn:" in delegate
    assert "readonly property int slotRow:" in delegate
    assert "x: wallpaperCard.slotColumn" in delegate
    assert "y: 2 + wallpaperCard.slotRow" in delegate
    assert "* (root.cardWidth + root.cardSpacing)" in delegate
    assert "* (root.cardHeight + root.cardSpacing)" in delegate

    # Ratón, Enter y Espacio seleccionan/activan por el índice absoluto.
    assert delegate.count("wallpaperCard.absoluteIndex") >= 4
    assert "root.select(index" not in delegate
    assert "root.select(wallpaperCard.absoluteIndex, false)" in delegate
    # El favorito sigue actuando sobre la ruta de la tarjeta visible.
    assert "root.toggleFavorite(wallpaperCard.path)" in delegate


def test_thumbnails_avoid_global_cache_with_bounded_source_size() -> None:
    source = contents()
    preview = source.split("id: previewImage", 1)[1].split("}", 1)[0]

    assert "sourceSize.width: 320" in preview
    assert "sourceSize.height: 180" in preview
    assert "asynchronous: true" in preview
    assert "cache: false" in preview
    assert "cache: true" not in preview


def test_first_row_is_an_integer_changed_only_on_row_crossings() -> None:
    source = contents()

    assert "property int visibleFirstRow: 0" in source
    assert "readonly property int overscanRows: 2" in source
    assert "onContentYChanged" in source
    assert "galleryFlick.contentY" in source
    assert "onHeightChanged" in source
    # Cambiar a touch o redimensionar altera el paso aunque contentY quede
    # igual: esos cambios también recalculan la fila entera.
    assert "onCardHeightChanged: root.syncVisibleFirstRow(" in source
    assert "onCardSpacingChanged: root.syncVisibleFirstRow(" in source
    # El pool se resincroniza con la fila, el catálogo, las columnas y el
    # tamaño de la ventana; nunca desde onContentYChanged píxel a píxel.
    assert "onVisibleFirstRowChanged: root.syncGallerySlots()" in source
    assert "onActiveChanged: root.syncGallerySlots()" in source
    assert "onGridItemsChanged: root.syncGallerySlots()" in source
    assert "onGridColumnsChanged: root.syncGallerySlots()" in source
    assert "onGridItemCountChanged: root.syncGallerySlots()" in source
    assert "onWindowPoolRowsChanged: root.syncGallerySlots()" in source
    assert "onPoolSizeChanged: root.syncGallerySlots()" in source
    assert "Component.onCompleted: root.syncGallerySlots()" in source
    assert "onContentYChanged: root.syncGallerySlots()" not in source

    sync = _function(source, "syncVisibleFirstRow")
    assert "root.computeFirstRow(contentY, height," in sync
    assert "if (root.visibleFirstRow !== row)" in sync
    assert "root.visibleFirstRow = row" in sync

    compute = _function(source, "computeFirstRow")
    assert "cardHeight + cardSpacing" in compute
    assert "Math.floor" in compute

    # La rueda y los resets de filtro/búsqueda pasan por el mismo punto.
    wheel = _function(source, "scrollGalleryByWheel")
    assert "root.syncVisibleFirstRow(galleryFlick.contentY" in wheel
    assert source.count("root.syncVisibleFirstRow(0,") >= 3


def test_inactive_gallery_builds_no_slots() -> None:
    source = contents()

    filtered = _property_block(
        source,
        "readonly property var filteredWallpapers:",
        ("// La rejilla pinta",),
    )
    assert "if (!root.active)" in filtered
    assert "model: root.poolSize" in source
    assert "visible: root.active && root.gridItems.length > 0" in source

    pool_size = _property_block(
        source,
        "readonly property int poolSize:",
        ("\n    function computePoolBounds",),
    )
    assert "root.active && root.gridItemCount > 0" in pool_size
    assert ": 0" in pool_size

    sync = _function(source, "syncGallerySlots")
    assert "if (!root.active || root.poolSize <= 0)" in sync
    assert "root.slotIndexes = []" in sync


# ── Aritmética pura con node ───────────────────────────────────────────────


def test_compute_first_row_matches_row_boundaries() -> None:
    source = contents()
    compute = _function(source, "computeFirstRow")
    script = f"""
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext({json.dumps(compute)}, ctx);
const cases = [
  [0, 400, 100, 10], [109, 400, 100, 10], [110, 400, 100, 10],
  [219, 400, 100, 10], [220, 400, 100, 10], [330, 400, 100, 10],
  [-50, 400, 100, 10], [500, 400, 0, 0], [500, 400, 133, 12],
  [144, 400, 133, 12], [145, 400, 133, 12]
];
process.stdout.write(JSON.stringify(
  cases.map(c => ctx.computeFirstRow(c[0], c[1], c[2], c[3]))));
"""
    assert _run_node(script) == [0, 0, 1, 1, 2, 3, 0, 0, 3, 0, 1]


def test_sync_visible_first_row_only_assigns_on_row_crossings() -> None:
    source = contents()
    compute = _function(source, "computeFirstRow")
    sync = _function(source, "syncVisibleFirstRow")
    script = f"""
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext({json.dumps(compute)}, ctx);
vm.runInContext({json.dumps(sync)}, ctx);
let stored = 0;
let assignments = 0;
const root = {{ cardHeight: 100, cardSpacing: 10, computeFirstRow: ctx.computeFirstRow }};
Object.defineProperty(root, "visibleFirstRow", {{
  get() {{ return stored; }},
  set(value) {{ assignments += 1; stored = value; }}
}});
ctx.root = root;
const seen = [];
for (let y = 0; y <= 1000; y += 10) {{
  const before = assignments;
  ctx.syncVisibleFirstRow(y, 400);
  if (assignments !== before) seen.push([y, stored]);
}}
process.stdout.write(JSON.stringify({{ assignments, final: stored, seen }}));
"""
    payload = _run_node(script)

    # 1000/110 -> filas 0..9: sólo 9 asignaciones (al cruzar a 1..9).
    assert payload["final"] == 9
    assert payload["assignments"] == 9
    assert payload["seen"] == [
        [110, 1],
        [220, 2],
        [330, 3],
        [440, 4],
        [550, 5],
        [660, 6],
        [770, 7],
        [880, 8],
        [990, 9],
    ]


def test_pool_recycling_preserves_overlapping_slots_without_flicker() -> None:
    """Subir/bajar fila a fila conserva el slot de cada tarjeta solapada.

    Si un índice absoluto sigue en el pool, su slot no cambia: el delegado y
    su ``Image`` no se recrean ni reciben otra fuente. Sólo se reciclan los
    slots cuyo índice sale del rango visible+overscan.
    """
    source = contents()
    compute = _function(source, "computePoolBounds")
    recycle = _function(source, "recycleSlotAssignments")
    script = f"""
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext({json.dumps(compute)}, ctx);
vm.runInContext({json.dumps(recycle)}, ctx);

function check(count, cols, rows, itemCount, poolRows, overscan, seq) {{
  const size = poolRows * cols;
  let slots = [];
  let changes = 0;
  let stable = true;
  let complete = true;
  const steps = [];
  for (const visibleFirst of seq) {{
    const b = ctx.computePoolBounds(visibleFirst, rows, cols, itemCount,
                                    poolRows, overscan);
    const before = slots;
    const next = ctx.recycleSlotAssignments(before, size, b.firstIndex,
                                            b.lastIndex, itemCount);
    const stored = new Map();
    for (let i = 0; i < next.length; ++i) {{
      if (next[i] < 0) continue;
      if (stored.has(next[i])) complete = false;
      stored.set(next[i], i);
    }}
    for (let idx = Math.max(0, b.firstIndex);
         idx <= b.lastIndex && idx < itemCount; ++idx) {{
      if (!stored.has(idx)) complete = false;
      const previousSlot = before.indexOf(idx);
      if (previousSlot !== -1 && stored.get(idx) !== previousSlot)
        stable = false;
    }}
    if (next.length !== size) complete = false;
    if (JSON.stringify(next) !== JSON.stringify(before)) changes += 1;
    slots = next;
    steps.push({{ visibleFirst, bounds: b, slots: next.slice() }});
  }}
  return {{ size, changes, stable, complete, slots, steps }};
}}

const forward = check(0, 3, 34, 100, 8, 2,
  Array.from({{length: 40}}, (_, i) => i));
const backward = check(0, 4, 15, 57, 7, 2,
  [0, 1, 2, 3, 4, 5, 4, 3, 2, 1, 0, 1, 2]);
const tiny = check(0, 3, 1, 3, 8, 2, [0, 1, 2, 3]);
const empty = check(0, 3, 0, 0, 8, 2, [0, 1]);
const top = ctx.computePoolBounds(0, 34, 3, 100, 8, 2);
const upperMid = ctx.computePoolBounds(3, 34, 3, 100, 8, 2);
const bottom = ctx.computePoolBounds(33, 34, 3, 100, 8, 2);
process.stdout.write(JSON.stringify({{
  forward: {{ size: forward.size, changes: forward.changes,
             stable: forward.stable, complete: forward.complete }},
  backward: {{ size: backward.size, changes: backward.changes,
              stable: backward.stable, complete: backward.complete }},
  tiny: {{ size: tiny.size, changes: tiny.changes,
           stable: tiny.stable, complete: tiny.complete }},
  empty: {{ size: empty.size, complete: empty.complete,
            nonEmpty: empty.slots.filter(v => v >= 0).length }},
  top, upperMid, bottom
}}));
"""
    payload = _run_node(script)

    # Catálogo de 100 en 3 columnas: subir/bajar conserva slots solapados.
    assert payload["forward"]["size"] == 24
    assert payload["forward"]["stable"] is True
    assert payload["forward"]["complete"] is True
    assert payload["forward"]["changes"] > 0
    assert payload["backward"]["size"] == 28
    assert payload["backward"]["stable"] is True
    assert payload["backward"]["complete"] is True
    assert payload["backward"]["changes"] > 0
    # Con menos ítems que el pool, sólo se llenan los reales.
    assert payload["tiny"]["size"] == 24
    assert payload["tiny"]["stable"] is True
    assert payload["tiny"]["complete"] is True
    assert payload["empty"]["nonEmpty"] == 0
    assert payload["empty"]["complete"] is True

    # Overscan arriba y abajo: cerca del inicio el rango arranca en 0 y
    # cubre 8 filas; al bajar se desplaza una fila; al final se sujeta.
    assert payload["top"] == {"firstIndex": 0, "lastIndex": 23}
    assert payload["upperMid"] == {"firstIndex": 3, "lastIndex": 26}
    assert payload["bottom"] == {"firstIndex": 78, "lastIndex": 99}


def test_sync_gallery_slots_only_assigns_when_assignments_change() -> None:
    source = contents()
    compute = _function(source, "computePoolBounds")
    recycle = _function(source, "recycleSlotAssignments")
    sync = _function(source, "syncGallerySlots")
    script = f"""
const vm = require("node:vm");
const ctx = vm.createContext({{}});
vm.runInContext({json.dumps(compute)}, ctx);
vm.runInContext({json.dumps(recycle)}, ctx);
vm.runInContext({json.dumps(sync)}, ctx);
let stored = [];
let assignments = 0;
const root = {{
  active: true, poolSize: 24, visibleFirstRow: 0, gridRowCount: 34,
  gridColumns: 3, gridItemCount: 100, windowPoolRows: 8, overscanRows: 2,
  computePoolBounds: ctx.computePoolBounds,
  recycleSlotAssignments: ctx.recycleSlotAssignments
}};
Object.defineProperty(root, "slotIndexes", {{
  get() {{ return stored; }},
  set(value) {{ assignments += 1; stored = value; }}
}});
ctx.root = root;
const counts = [];
ctx.syncGallerySlots();
counts.push(assignments);
// Misma fila visible: no reasigna.
ctx.syncGallerySlots();
counts.push(assignments);
// Cruza fila pero sigue dentro del overscan superior: mismo rango.
root.visibleFirstRow = 1;
ctx.syncGallerySlots();
root.visibleFirstRow = 2;
ctx.syncGallerySlots();
counts.push(assignments);
// Sale del overscan: desplaza el pool y recicla el borde.
root.visibleFirstRow = 3;
ctx.syncGallerySlots();
counts.push(assignments);
ctx.syncGallerySlots();
counts.push(assignments);
// Vuelve arriba: recicla de nuevo sin recrear el pool.
root.visibleFirstRow = 0;
ctx.syncGallerySlots();
counts.push(assignments);
// Desactivar vacía las asignaciones.
root.active = false;
root.poolSize = 0;
root.gridItemCount = 0;
ctx.syncGallerySlots();
counts.push(assignments);
const emptyLength = stored.length;
ctx.syncGallerySlots();
counts.push(assignments);
process.stdout.write(JSON.stringify({{ counts, emptyLength }}));
"""
    payload = _run_node(script)

    # 0: inicial, 1: sin cambios, 2: fila dentro de overscan, 3: desplaza,
    # 4: sin cambios, 5: vuelve, 6: limpia al desactivar, 7: ya vacío.
    assert payload["counts"] == [1, 1, 1, 2, 2, 3, 4, 4]
    assert payload["emptyLength"] == 0
