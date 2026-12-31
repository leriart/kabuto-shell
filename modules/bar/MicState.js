.pragma library

// Estado del micrófono en PipeWire: qué fuente de audio está capturando
// realmente un stream de entrada y qué nodo conviene controlar.
//
// La lógica es pura (sin QML ni objetos Pipewire reales) para poder probarla
// con node. Quickshell expone `Pipewire.nodes`, `links` y `linkGroups`; los
// estados `PwLink.state` / `PwLinkGroup.state` sólo son válidos cuando el
// objeto está bindeado con `PwObjectTracker`, así que el QML que use esto
// debe trackear también los enlaces/grupos, no sólo los nodos.
//
// Un enlace de captura activo va de un nodo fuente de audio (micrófono o
// fuente virtual, nunca un monitor ni un altavoz) a un stream de entrada
// (Stream/Input/Audio: audio + stream + source, sin sink). PwLinkState.Active
// vale 6 según el enum de Quickshell; se acepta como parámetro por si cambia.

var ACTIVE_STATE = 6;

// Bits de PwNodeType tal como los expone Quickshell (node.hpp). QML pasa los
// valores reales, pero se dejan como respaldo para los tests puros.
var DEFAULT_FLAGS = {
    audio: 1,
    stream: 4,
    source: 8,
    sink: 16
};

function flagValue(flags, name) {
    if (flags && typeof flags === "object") {
        if (typeof flags[name] === "number")
            return flags[name];
        var capitalized = name.charAt(0).toUpperCase() + name.slice(1);
        if (typeof flags[capitalized] === "number")
            return flags[capitalized];
    }
    return DEFAULT_FLAGS[name];
}

function forEach(list, callback) {
    if (!list)
        return;
    if (Array.isArray(list)) {
        for (var i = 0; i < list.length; ++i)
            callback(list[i]);
        return;
    }
    if (typeof list === "object" && typeof list.length === "number") {
        for (var j = 0; j < list.length; ++j) {
            try {
                callback(list[j]);
            } catch (error) {
                break;
            }
        }
    }
}

function nodeName(node) {
    return node && typeof node.name === "string" ? node.name : "";
}

function isMonitorNode(node) {
    if (!node || typeof node !== "object")
        return false;
    if (node.isMonitor === true)
        return true;
    if (/\.monitor$/i.test(nodeName(node)))
        return true;
    var properties = node.properties;
    if (properties && typeof properties === "object") {
        var category = properties["media.category"];
        if (category === "Monitor" || category === "Manager")
            return true;
    }
    return false;
}

// ¿Es un micrófono/fuente de audio de verdad? Se excluyen streams de
// aplicación, monitores y nodos que no producen audio. Un dispositivo dúplex
// (auriculares con micro) tiene también el bit Sink y debe contar como fuente.
function isAudioSourceNode(node, flags) {
    if (!node || typeof node !== "object")
        return false;
    if (nodeName(node).length === 0)
        return false;
    if (isMonitorNode(node))
        return false;
    if (node.audio === null)
        return false;

    var audio = flagValue(flags, "audio");
    var stream = flagValue(flags, "stream");
    var source = flagValue(flags, "source");
    if (typeof node.type === "number") {
        if ((node.type & audio) === 0)
            return false;
        if ((node.type & source) === 0)
            return false;
        if ((node.type & stream) !== 0)
            return false;
        return true;
    }

    return node.isStream !== true && node.isSink !== true;
}

// Stream de entrada de una app capturando audio (Stream/Input/Audio). Se
// rechazan los streams de salida (reproducir) y cualquier sink.
function isCaptureStreamNode(node, flags) {
    if (!node || typeof node !== "object")
        return false;
    if (isMonitorNode(node))
        return false;

    var audio = flagValue(flags, "audio");
    var stream = flagValue(flags, "stream");
    var source = flagValue(flags, "source");
    var sink = flagValue(flags, "sink");
    if (typeof node.type === "number") {
        if ((node.type & audio) === 0)
            return false;
        if ((node.type & stream) === 0)
            return false;
        if ((node.type & source) === 0)
            return false;
        if ((node.type & sink) !== 0)
            return false;
        return true;
    }

    return node.isStream === true && node.isSink === false;
}

function isActiveState(state, activeState) {
    var expected = typeof activeState === "number"
        ? activeState : ACTIVE_STATE;
    if (state === expected)
        return true;
    if (typeof state === "string")
        return state.toLowerCase() === "active" || state === String(expected);
    return false;
}

function sameNode(a, b) {
    if (a === b)
        return true;
    if (!a || !b || typeof a !== "object" || typeof b !== "object")
        return false;
    if (a.id !== undefined && a.id !== null
            && b.id !== undefined && b.id !== null
            && String(a.id) === String(b.id))
        return true;
    var nameA = nodeName(a);
    var nameB = nodeName(b);
    return nameA.length > 0 && nameA === nameB;
}

function containsNode(nodes, node) {
    for (var i = 0; i < nodes.length; ++i) {
        if (sameNode(nodes[i], node))
            return true;
    }
    return false;
}

function findMatching(nodes, node) {
    if (!node)
        return null;
    for (var i = 0; i < nodes.length; ++i) {
        if (sameNode(nodes[i], node))
            return nodes[i];
    }
    return null;
}

// Fuentes únicas que están siendo capturadas por enlaces activos. Se aceptan
// tanto PwLinkGroup como PwLink (ambos tienen source/target/state).
function activeCaptureSources(groups, links, flags, activeState) {
    var sources = [];

    function inspect(connection) {
        if (!connection || typeof connection !== "object")
            return;
        if (!isActiveState(connection.state, activeState))
            return;
        var source = connection.source;
        var target = connection.target;
        if (!isAudioSourceNode(source, flags))
            return;
        if (!isCaptureStreamNode(target, flags))
            return;
        if (!containsNode(sources, source))
            sources.push(source);
    }

    forEach(groups, inspect);
    forEach(links, inspect);
    return sources;
}

// Devuelve el estado resuelto para la barra y Configs rápidas.
//
// - captureActive: hay al menos una captura activa desde una fuente de audio.
// - captureSource: fuente real que se está capturando (prioriza la fuente
//   por defecto si es la capturada, luego la preferida, luego la primera).
// - source: nodo que deben usar los controles; si hay captura manda la fuente
//   capturada, si no se cae al micro por defecto/preferido o al primer micro
//   disponible (para que Configs rápidas pueda mostrar el deslizador).
function evaluate(input) {
    var data = input && typeof input === "object" ? input : {};
    var flags = data.flags || null;
    var activeState = data.activeState;

    var defaultSource = isAudioSourceNode(data.defaultSource, flags)
        ? data.defaultSource : null;
    var preferredSource = isAudioSourceNode(data.preferredSource, flags)
        ? data.preferredSource : null;

    var activeSources = activeCaptureSources(
        data.groups || data.linkGroups, data.links, flags, activeState);

    var captureSource = null;
    if (activeSources.length > 0) {
        captureSource = findMatching(activeSources, defaultSource)
            || findMatching(activeSources, preferredSource)
            || activeSources[0];
    }

    var fallbackSource = null;
    forEach(data.nodes, function(node) {
        if (!fallbackSource && isAudioSourceNode(node, flags))
            fallbackSource = node;
    });

    var source = captureSource || defaultSource || preferredSource
        || fallbackSource;

    return {
        captureActive: activeSources.length > 0,
        captureSource: captureSource,
        defaultSource: defaultSource,
        source: source,
        hasSource: source !== null && source !== undefined,
        activeSources: activeSources
    };
}
