// Catálogo y operaciones puras de los módulos de la barra.
//
// La barra tiene cuatro carriles fijos: izquierda, centro, derecha y el grupo
// de iconos de estado. Cada módulo pertenece a un carril; el usuario puede
// ocultarlo (quitarlo de su carril) o reordenarlo dentro del carril. La
// configuración se guarda en ~/.config/caparazon/bar.json.
//
// Este archivo no toca QML ni archivos: recibe y devuelve objetos planos, así
// que se puede probar con node como el resto de ayudas de la shell.

"use strict";

var LANES = ["left", "center", "right", "status"];

var LANE_LABELS = {
    left: "Izquierda",
    center: "Centro",
    right: "Derecha",
    status: "Iconos de estado"
};

var MODULES = [
    { id: "launcher", lane: "left", label: "Lanzador" },
    { id: "workspaces", lane: "left", label: "Escritorios" },
    { id: "activeWindow", lane: "left", label: "Ventana activa" },
    { id: "updates", lane: "center", label: "Actualización" },
    { id: "clock", lane: "center", label: "Reloj" },
    { id: "media", lane: "center", label: "Música" },
    { id: "resources", lane: "right", label: "Anillos de recursos" },
    { id: "tray", lane: "right", label: "Bandeja del sistema" },
    { id: "network", lane: "status", label: "Red" },
    { id: "battery", lane: "status", label: "Batería" },
    { id: "powerProfile", lane: "status", label: "Perfil energético" },
    { id: "bluetooth", lane: "status", label: "Bluetooth" },
    { id: "mic", lane: "status", label: "Micrófono" },
    { id: "volume", lane: "status", label: "Volumen" },
    { id: "quickSettings", lane: "status", label: "Configs rápidas" },
    { id: "power", lane: "status", label: "Apagado" }
];

var DEFAULTS = {
    left: ["launcher", "workspaces", "activeWindow"],
    center: ["updates", "clock", "media"],
    right: ["resources", "tray"],
    status: [
        "network", "battery", "powerProfile", "bluetooth",
        "mic", "volume", "quickSettings", "power"
    ]
};

// Módulos cuyo orden se puede cambiar en la interfaz. Los del centro tienen
// un orden pensado (actualización, reloj, música) y los de la derecha mezclan
// anillos y bandeja con anclajes propios; se pueden ocultar pero no arrastrar.
var REORDERABLE = {
    left: true,
    status: true
};

function copyList(list) {
    return Array.isArray(list) ? list.slice() : [];
}

// JsonAdapter entrega las listas JSON como objetos tipo lista (QVariantList):
// pueden no pasar Array.isArray pero sí tienen length e índice.
function toList(value) {
    if (Array.isArray(value))
        return value.slice();
    if (!value || typeof value !== "object"
            || typeof value.length !== "number")
        return null;
    var out = [];
    for (var i = 0; i < value.length; ++i)
        out.push(value[i]);
    return out;
}

function findModule(id) {
    var key = String(id || "");
    for (var i = 0; i < MODULES.length; ++i) {
        if (MODULES[i].id === key)
            return MODULES[i];
    }
    return null;
}

function moduleIds() {
    var out = [];
    for (var i = 0; i < MODULES.length; ++i)
        out.push(MODULES[i].id);
    return out;
}

function moduleLabel(id) {
    var entry = findModule(id);
    return entry ? entry.label : String(id || "");
}

function defaultLane(id) {
    var entry = findModule(id);
    return entry ? entry.lane : "";
}

function laneLabel(lane) {
    return LANE_LABELS[String(lane || "")] || "";
}

function isReorderable(lane) {
    return REORDERABLE[String(lane || "")] === true;
}

function defaults() {
    return {
        left: copyList(DEFAULTS.left),
        center: copyList(DEFAULTS.center),
        right: copyList(DEFAULTS.right),
        status: copyList(DEFAULTS.status)
    };
}

// Normaliza lo leído de disco: ignora ids desconocidos, módulos en un carril
// que no es el suyo y duplicados; si un carril no viene (archivo antiguo o
// incompleto), usa su disposición por defecto. Un carril vacío explícito se
// respeta: significa que el usuario ocultó todos sus módulos.
function normalize(raw) {
    var source = raw && typeof raw === "object" ? raw : {};
    var out = {};
    for (var l = 0; l < LANES.length; ++l) {
        var lane = LANES[l];
        var parsed = toList(source[lane]);
        var input = parsed !== null ? parsed : DEFAULTS[lane];
        var seen = {};
        var list = [];
        for (var i = 0; i < input.length; ++i) {
            var id = String(input[i] || "");
            var entry = findModule(id);
            if (!entry || entry.lane !== lane || seen[id])
                continue;
            seen[id] = true;
            list.push(id);
        }
        out[lane] = list;
    }
    return out;
}

function copy(layout) {
    return normalize(layout || defaults());
}

function laneOf(layout, id) {
    var key = String(id || "");
    for (var l = 0; l < LANES.length; ++l) {
        var lane = LANES[l];
        if (Array.isArray(layout && layout[lane])
                && layout[lane].indexOf(key) >= 0)
            return lane;
    }
    return "";
}

function isVisible(layout, id) {
    return laneOf(layout, id) !== "";
}

function modules(layout, lane) {
    var key = String(lane || "");
    if (Array.isArray(layout && layout[key]))
        return layout[key].slice();
    return [];
}

function hidden(layout) {
    var out = [];
    for (var i = 0; i < MODULES.length; ++i) {
        if (!isVisible(layout, MODULES[i].id))
            out.push(MODULES[i].id);
    }
    return out;
}

function move(layout, lane, id, delta) {
    var next = copy(layout);
    var key = String(lane || "");
    if (!REORDERABLE[key] || !Array.isArray(next[key]))
        return next;
    var list = next[key];
    var index = list.indexOf(String(id || ""));
    if (index < 0)
        return next;
    var destination = Math.max(0, Math.min(list.length - 1, index + delta));
    if (destination === index)
        return next;
    list.splice(index, 1);
    list.splice(destination, 0, String(id || ""));
    return next;
}

function remove(layout, lane, id) {
    var next = copy(layout);
    var key = String(lane || "");
    if (!Array.isArray(next[key]))
        return next;
    var target = String(id || "");
    var index = next[key].indexOf(target);
    if (index >= 0)
        next[key].splice(index, 1);
    return next;
}

function add(layout, lane, id) {
    var next = copy(layout);
    var key = String(lane || "");
    var entry = findModule(id);
    if (!entry)
        return next;
    // Un módulo sólo puede vivir en su carril natural.
    if (entry.lane !== key)
        key = entry.lane;
    var target = entry.id;
    for (var l = 0; l < LANES.length; ++l) {
        var other = LANES[l];
        var at = next[other].indexOf(target);
        if (at >= 0)
            next[other].splice(at, 1);
    }
    next[key].push(target);
    return next;
}

function toggle(layout, id) {
    var lane = laneOf(layout, id);
    if (lane.length > 0)
        return remove(layout, lane, id);
    return add(layout, defaultLane(id), id);
}

function reset() {
    return defaults();
}

function serialize(layout) {
    return JSON.stringify(copy(layout));
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        LANES: LANES,
        LANE_LABELS: LANE_LABELS,
        MODULES: MODULES,
        DEFAULTS: DEFAULTS,
        REORDERABLE: REORDERABLE,
        copyList: copyList,
        toList: toList,
        findModule: findModule,
        moduleIds: moduleIds,
        moduleLabel: moduleLabel,
        defaultLane: defaultLane,
        laneLabel: laneLabel,
        isReorderable: isReorderable,
        defaults: defaults,
        normalize: normalize,
        copy: copy,
        laneOf: laneOf,
        isVisible: isVisible,
        modules: modules,
        hidden: hidden,
        move: move,
        remove: remove,
        add: add,
        toggle: toggle,
        reset: reset,
        serialize: serialize
    };
}
