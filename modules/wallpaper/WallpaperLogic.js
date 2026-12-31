// Lógica pura del motor de fondos de Kabuto Shell.
//
// Clasifica rutas por tipo, valida las opciones del panel, construye los
// argumentos del backend kabuto-wallpaper, interpreta su salida JSON y
// calcula las transiciones entre la capa vieja y la nueva. No toca QML ni
// archivos: recibe y devuelve datos planos, y puede probarse con node.

"use strict";

var SCHEMES = [
    "scheme-tonal-spot",
    "scheme-vibrant",
    "scheme-expressive",
    "scheme-content",
    "scheme-fidelity",
    "scheme-neutral",
    "scheme-monochrome",
    "scheme-rainbow",
    "scheme-fruit-salad"
];

var TRANSITIONS = ["fade", "zoom", "slide"];

// Modos de encaje del fondo. Los nombres canónicos son los que se guardan en
// wallpaper.json; los códigos 0..4 son los de Qt/Plasma y el backend KDE.
var FILL_MODES = ["crop", "fit", "stretch", "tile", "pad"];
var FILL_MODE_ALIASES = {
    crop: "crop",
    cover: "crop",
    preserveaspectcrop: "crop",
    fit: "fit",
    contain: "fit",
    preserveaspectfit: "fit",
    stretch: "stretch",
    fill: "stretch",
    scale: "stretch",
    tile: "tile",
    repeat: "tile",
    pad: "pad",
    center: "pad"
};
var FILL_MODE_VALUES = {
    stretch: 0,
    fit: 1,
    crop: 2,
    tile: 3,
    pad: 4
};
var FILL_MODE_LABELS = {
    crop: "Rellenar (recortar)",
    fit: "Ajustar",
    stretch: "Estirar",
    tile: "Mosaico",
    pad: "Centrar"
};

var DEFAULT_SCHEME = "scheme-tonal-spot";
var DEFAULT_TRANSITION = "fade";
var DEFAULT_DURATION = 300;
var DEFAULT_FILL_MODE = "crop";
var MIN_DURATION = 200;
var MAX_DURATION = 1500;
// La nueva capa espera un instante a que el renderer pinte su primer
// fotograma antes de arrancar la transición; si nunca avisa (formatos que no
// emiten Ready), el temporizador de seguridad fuerza el cambio.
var SETTLE_MS = 120;
var READY_TIMEOUT_MS = 3000;
var PHASE_RATIO = 4 / 3;

var IMAGE_EXTENSIONS = {
    jpg: true,
    jpeg: true,
    png: true,
    webp: true,
    bmp: true,
    tif: true,
    tiff: true,
    svg: true,
    avif: true
};

var ANIMATED_EXTENSIONS = {
    gif: true
};

var VIDEO_EXTENSIONS = {
    mp4: true,
    webm: true,
    mov: true,
    avi: true,
    mkv: true,
    m4v: true
};

var HAS_OWN = Object.prototype.hasOwnProperty;

function own(map, key) {
    return HAS_OWN.call(map, key);
}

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

function baseName(path) {
    var value = String(path || "").trim();
    while (value.length > 1 && (value.endsWith("/") || value.endsWith("\\")))
        value = value.slice(0, -1);
    var slash = Math.max(value.lastIndexOf("/"), value.lastIndexOf("\\"));
    return slash >= 0 ? value.slice(slash + 1) : value;
}

function extensionOf(path) {
    var name = baseName(path);
    var dot = name.lastIndexOf(".");
    if (dot <= 0 || dot === name.length - 1)
        return "";
    return name.slice(dot + 1).toLowerCase();
}

// Convierte una ruta local en URL file:// válida para Image, AnimatedImage y
// MediaPlayer (con espacios, # o acentos codificados por segmento).
function fileUrl(path) {
    var value = String(path || "").trim();
    if (value.length === 0)
        return "";
    if (value.indexOf("file://") === 0)
        return value;
    var parts = value.split("/");
    for (var i = 0; i < parts.length; ++i)
        parts[i] = encodeURIComponent(parts[i]);
    return "file://" + parts.join("/");
}

// "image", "animated" (GIF) o "video" (mp4/webm/mov/avi/mkv). Una extensión
// desconocida cae a "image": el renderer de imagen fallará sin romper la capa
// y el usuario podrá cambiar de fondo.
function kindFor(path) {
    var ext = extensionOf(path);
    if (own(VIDEO_EXTENSIONS, ext))
        return "video";
    if (own(ANIMATED_EXTENSIONS, ext))
        return "animated";
    return "image";
}

// Tipos de Wallpaper Engine que no son un vídeo directo (escena/web): su
// ruta es el directorio del taller y se renderizan con el motor externo o su
// vista previa estática.
var WE_KINDS = { "we-scene": true, "we-web": true };

function normalizeKind(kind, path) {
    var value = String(kind || "").trim().toLowerCase();
    if (value === "image" || value === "animated" || value === "video"
            || own(WE_KINDS, value))
        return value;
    return kindFor(path);
}

function isWeKind(kind) {
    var value = normalizeKind(kind, "");
    return own(WE_KINDS, value) || value === "we-video";
}

function isWeExternalKind(kind) {
    var value = normalizeKind(kind, "");
    return value === "we-scene" || value === "we-web";
}

function isAnimatedKind(kind) {
    var value = normalizeKind(kind, "");
    return value === "animated" || value === "video";
}

function isVideoKind(kind) {
    return normalizeKind(kind, "") === "video";
}

function isStillKind(kind) {
    return normalizeKind(kind, "") === "image";
}

// Decide si una capa animada debe reproducirse. Todas las pantallas activas
// animan igual: no hay privilegio por pantalla principal ni congelación de
// secundarias. Sólo se pausa al ocultar la superficie, en capas inactivas o
// mientras la frontal se congela para cargar otro medio animado en la misma
// pantalla.
function shouldPlayLayer(options) {
    if (!options || typeof options !== "object")
        return false;
    if (options.playbackEnabled !== true)
        return false;
    var source = typeof options.source === "string"
        ? options.source.trim() : "";
    if (source.length === 0)
        return false;
    var kind = normalizeKind(options.kind, source);
    if (!isAnimatedKind(kind))
        return false;
    if (!(options.layerActive === true || options.preloading === true))
        return false;
    if (options.frontHeldForLoad === true && options.isFront === true)
        return false;
    return true;
}

// La capa frontal animada se congela sólo mientras la trasera animada carga
// en la misma pantalla, para no decodificar dos vídeos/GIF a la vez.
function shouldHoldFront(phase, frontKind, backKind) {
    if (phase !== "loading" && phase !== "settling")
        return false;
    return isAnimatedKind(frontKind) && isAnimatedKind(backKind);
}

// Vídeo compartido entre pantallas (runtime Kani): cada pantalla registra su
// interés por slot ({url, isFront}) en el hub único de shell.qml y el hub
// resuelve UNA fuente efectiva por slot. Manda la capa frontal de cualquier
// pantalla; sin frontal manda la primera trasera con fuente. Sin intereses
// con fuente no hay fuente efectiva. Así, que una pantalla termine su
// transición y vacíe su capa vieja no borra la fuente mientras otra pantalla
// la siga mostrando como frontal.
function sharedResolveSource(owners) {
    var list = toList(owners) || [];
    var i;
    var entry;
    var url;
    for (i = 0; i < list.length; ++i) {
        entry = list[i];
        if (entry && typeof entry === "object" && entry.isFront === true) {
            url = typeof entry.url === "string" ? entry.url.trim() : "";
            if (url.length > 0)
                return url;
        }
    }
    for (i = 0; i < list.length; ++i) {
        entry = list[i];
        if (entry && typeof entry === "object") {
            url = typeof entry.url === "string" ? entry.url.trim() : "";
            if (url.length > 0)
                return url;
        }
    }
    return "";
}

// El decodificador compartido sólo reproduce cuando alguna pantalla lo
// demanda, hay fuente efectiva y el reproductor puede reproducirla. La pausa
// por pantalla completa de una salida congela su relay, no este reproductor,
// mientras otra pantalla siga demandando.
function sharedShouldPlayPlayer(options) {
    if (!options || typeof options !== "object")
        return false;
    return options.anyDemand === true
        && options.hasSource === true
        && options.canPlay === true;
}

// Fondo por pantalla: mapa {"<nombre de pantalla>": "<ruta>"} guardado en
// wallpaper.json. Las claves y rutas se recortan; las entradas sin pantalla
// o sin ruta se descartan. Un mapa ausente o inválido (configuraciones
// antiguas sin el campo) se normaliza al mapa vacío, que conserva el
// comportamiento global histórico: cada pantalla usa el fondo global.
function cleanPerScreen(value) {
    var out = {};
    if (!value || typeof value !== "object")
        return out;
    var keys = Object.keys(value);
    for (var i = 0; i < keys.length; ++i) {
        var name = String(keys[i] || "").trim();
        if (name.length === 0)
            continue;
        var raw = value[keys[i]];
        var source = typeof raw === "string" ? raw.trim() : "";
        if (source.length > 0)
            out[name] = source;
    }
    var sorted = {};
    var names = Object.keys(out).sort();
    for (var j = 0; j < names.length; ++j)
        sorted[names[j]] = out[names[j]];
    return sorted;
}

// Fuente efectiva de una pantalla: su asignación propia si la tiene, o el
// fondo global (ya resuelto por WallpaperSettings a su copia de
// reproducción) en caso contrario.
function perScreenSource(map, screenName, fallback) {
    var name = String(screenName || "").trim();
    if (name.length > 0 && map && typeof map === "object"
            && own(map, name)) {
        var assigned = typeof map[name] === "string"
            ? map[name].trim() : "";
        if (assigned.length > 0)
            return assigned;
    }
    return typeof fallback === "string" ? fallback.trim() : "";
}

// Clave estable de un reproductor del hub: un decodificador por (slot, url).
function sharedPlayerKey(slot, url) {
    var value = String(url || "").trim();
    if (value.length === 0 || (slot !== 0 && slot !== 1))
        return "";
    return String(slot) + "|" + value;
}

// URLs distintas registradas por slot en el hub: una entrada por pareja
// (slot, url) con fuente, sin duplicados cuando dos pantallas comparten el
// mismo vídeo (un solo decodificador) y con entradas separadas cuando cada
// pantalla tiene el suyo (un decodificador por URL). La lista va ordenada
// por (slot, url) para que la rejilla del hub no recicle reproductores al
// reordenarse los registros.
function sharedDistinctUrls(slotOwners) {
    var out = [];
    var seen = {};
    for (var slot = 0; slot <= 1; ++slot) {
        var owners = slotOwners && typeof slotOwners === "object"
            ? slotOwners[slot] : null;
        if (!owners || typeof owners !== "object")
            continue;
        var keys = Object.keys(owners).sort();
        for (var i = 0; i < keys.length; ++i) {
            var entry = owners[keys[i]];
            var url = entry && typeof entry === "object"
                    && typeof entry.url === "string"
                ? entry.url.trim() : "";
            if (url.length === 0)
                continue;
            var key = String(slot) + "|" + url;
            if (own(seen, key))
                continue;
            seen[key] = true;
            out.push({ slot: slot, url: url });
        }
    }
    out.sort(function (a, b) {
        if (a.slot !== b.slot)
            return a.slot - b.slot;
        return a.url < b.url ? -1 : (a.url > b.url ? 1 : 0);
    });
    return out;
}

// Demanda agregada para la URL de un slot: alguna pantalla que demanda
// reproducción y que tiene registrada exactamente esa URL en el slot. Así,
// con dos vídeos distintos, la pausa de una salida no detiene el
// decodificador de la otra URL.
function sharedAnyDemandForUrl(ownersForSlot, demandForSlot, url) {
    var target = String(url || "").trim();
    if (target.length === 0)
        return false;
    if (!ownersForSlot || typeof ownersForSlot !== "object"
            || !demandForSlot || typeof demandForSlot !== "object")
        return false;
    var keys = Object.keys(demandForSlot);
    for (var i = 0; i < keys.length; ++i) {
        if (demandForSlot[keys[i]] !== true)
            continue;
        var entry = ownersForSlot[keys[i]];
        var registered = entry && typeof entry === "object"
                && typeof entry.url === "string"
            ? entry.url.trim() : "";
        if (registered === target)
            return true;
    }
    return false;
}

function kindLabel(kind) {
    var value = normalizeKind(kind, "");
    if (value === "video")
        return "Vídeo";
    if (value === "animated")
        return "GIF";
    if (value === "we-scene")
        return "Escena WE";
    if (value === "we-web")
        return "Web WE";
    return "Imagen";
}

function schemes() {
    return SCHEMES.slice();
}

function transitions() {
    return TRANSITIONS.slice();
}

function fillModes() {
    return FILL_MODES.slice();
}

function normalizeFillMode(value) {
    var raw = String(value === undefined || value === null ? "" : value)
        .trim().toLowerCase().replace(/[\s_-]+/g, "");
    if (own(FILL_MODE_ALIASES, raw))
        return FILL_MODE_ALIASES[raw];
    return DEFAULT_FILL_MODE;
}

function fillModeValue(value) {
    var mode = normalizeFillMode(value);
    return own(FILL_MODE_VALUES, mode)
        ? FILL_MODE_VALUES[mode] : FILL_MODE_VALUES[DEFAULT_FILL_MODE];
}

function fillModeLabel(value) {
    var mode = normalizeFillMode(value);
    return own(FILL_MODE_LABELS, mode)
        ? FILL_MODE_LABELS[mode] : FILL_MODE_LABELS[DEFAULT_FILL_MODE];
}

function isValidScheme(value) {
    return SCHEMES.indexOf(String(value || "")) !== -1;
}

function normalizeScheme(value) {
    return isValidScheme(value) ? String(value) : DEFAULT_SCHEME;
}

function isValidTransition(value) {
    return TRANSITIONS.indexOf(String(value || "")) !== -1;
}

function normalizeTransition(value) {
    var raw = String(value || "").trim().toLowerCase();
    return TRANSITIONS.indexOf(raw) !== -1 ? raw : DEFAULT_TRANSITION;
}

function finiteNumber(value, fallback) {
    var number = typeof value === "number" ? value : Number(value);
    if (!isFinite(number))
        return fallback;
    return number;
}

function clampDuration(value, fallback) {
    var base = finiteNumber(fallback, DEFAULT_DURATION);
    base = Math.round(Math.max(MIN_DURATION, Math.min(MAX_DURATION, base)));
    var number = typeof value === "number" ? value : Number(value);
    if (value === null || value === undefined || value === ""
            || !isFinite(number))
        number = base;
    number = Math.round(number);
    if (number < MIN_DURATION)
        return MIN_DURATION;
    if (number > MAX_DURATION)
        return MAX_DURATION;
    return number;
}

function clampScale(value, fallback) {
    var number = finiteNumber(value, fallback);
    if (number < 0.5)
        return 0.5;
    if (number > 1.5)
        return 1.5;
    return number;
}

function shouldCrossfade(previous, next) {
    var from = String(previous || "").trim();
    var to = String(next || "").trim();
    return from.length > 0 && to.length > 0 && from !== to;
}

// Copia del spec de transición. `incoming` es la capa nueva y `outgoing` la
// vieja; los offsets son fracciones del ancho de pantalla. La transición es
// solapada: la capa nueva entra encima (OutQuart) con zoom 0.97→1.0 OutBack
// mientras la vieja sigue opaca debajo, para no dejar ver un fondo negro.
// `curves`
// nombra las curvas para que cada renderer (shell o plugin de Plasma) las
// aplique con su propio easing nativo.
function transitionSpec(mode, fromScale, toScale) {
    var normalized = normalizeTransition(mode);
    var from = clampScale(fromScale, 0.97);
    var to = clampScale(toScale, 1.0);
    var incoming = {
        opacityFrom: 0,
        opacityTo: 1,
        scaleFrom: 1,
        scaleTo: 1,
        offsetFrom: 0,
        offsetTo: 0
    };
    var outgoing = {
        opacityFrom: 1,
        opacityTo: 0,
        scaleFrom: 1,
        scaleTo: 1,
        offsetFrom: 0,
        offsetTo: 0
    };

    if (normalized === "fade") {
        // Crossfade de Ax-Less: la capa nueva entra encima con zoom
        // 0.97 -> 1.0 (OutBack) mientras la vieja sigue opaca debajo.
        incoming.scaleFrom = from;
        incoming.scaleTo = to;
    } else if (normalized === "zoom") {
        incoming.scaleFrom = from;
        incoming.scaleTo = to;
        outgoing.scaleFrom = to;
        outgoing.scaleTo = clampScale(to + 0.04, 1.04);
    } else if (normalized === "slide") {
        incoming.offsetFrom = 0.08;
        incoming.offsetTo = 0;
        outgoing.offsetFrom = 0;
        outgoing.offsetTo = -0.04;
    }

    return {
        mode: normalized,
        incoming: incoming,
        outgoing: outgoing,
        slideFraction: 0.08,
        settleMs: SETTLE_MS,
        safetyTimeoutMs: READY_TIMEOUT_MS,
        durationFactor: PHASE_RATIO,
        curves: {
            outgoing: {
                opacity: "OutQuart",
                scale: "OutQuart",
                offset: "OutQuart"
            },
            incoming: {
                opacity: "OutQuart",
                scale: normalized === "slide" ? "OutQuart" : "OutBack",
                offset: "OutQuart"
            }
        }
    };
}

// Duración de cada fase de la transición secuencial: en Ax-Less cada tramo
// dura 4/3 de la duración base. Kabuto toma transitionMs como base y aplica
// el mismo factor, siempre dentro del rango válido del panel.
function transitionPhaseDuration(durationMs, fallback) {
    var base = clampDuration(durationMs, fallback);
    return Math.max(MIN_DURATION, Math.round(base * PHASE_RATIO));
}

function transitionPlan(mode, durationMs, fromScale, toScale) {
    var spec = transitionSpec(mode, fromScale, toScale);
    var duration = clampDuration(durationMs, DEFAULT_DURATION);
    return {
        mode: spec.mode,
        durationMs: duration,
        phaseDurationMs: transitionPhaseDuration(duration, DEFAULT_DURATION),
        settleMs: spec.settleMs,
        safetyTimeoutMs: spec.safetyTimeoutMs,
        curves: spec.curves,
        outgoing: spec.outgoing,
        incoming: spec.incoming
    };
}

// Lista plana JS a partir de un array normal o de un valor array-like que
// entrega JsonAdapter (QVariantList: tiene length e índices pero puede no
// pasar Array.isArray). Sin esto, comparar el archivo con el estado
// normalizado daba siempre distinto y provocaba un bucle de guardado que
// además descartaba los favoritos.
function plainList(value) {
    var list = toList(value);
    return list === null ? [] : list;
}

function cleanFolderList(value) {
    var list = toList(value);
    if (list === null)
        return [];
    var out = [];
    var seen = {};
    for (var i = 0; i < list.length; ++i) {
        var item = list[i];
        if (typeof item !== "string")
            continue;
        var trimmed = item.trim();
        if (trimmed.length === 0)
            continue;
        if (own(seen, trimmed))
            continue;
        seen[trimmed] = true;
        out.push(trimmed);
    }
    return out;
}

function normalizeFolders(value, fallback) {
    var out = cleanFolderList(value);
    if (out.length === 0) {
        var base = cleanFolderList(fallback);
        if (base.length > 0)
            return base;
    }
    return out;
}

function expandFolder(folder, home) {
    var value = String(folder || "").trim();
    var base = typeof home === "string" ? home.replace(/\/+$/, "") : "";
    if (value.length === 0)
        return "";
    if (base.length > 0) {
        if (value === "~")
            return base;
        if (value.indexOf("~/") === 0)
            return base + value.slice(1);
        if (value === "$HOME")
            return base;
        if (value.indexOf("$HOME/") === 0)
            return base + value.slice(5);
    }
    return value;
}

function scanArgs(folders, cacheDir, home) {
    var args = ["scan"];
    var list = toList(folders) || [];
    for (var i = 0; i < list.length; ++i) {
        var expanded = expandFolder(list[i], home);
        if (expanded.length === 0)
            continue;
        args.push("--dir");
        args.push(expanded);
    }
    if (typeof cacheDir === "string" && cacheDir.length > 0) {
        args.push("--cache");
        args.push(cacheDir);
    }
    return args;
}

function extractArgs(path, cacheDir, scheme) {
    var args = ["extract", String(path || "").trim()];
    if (typeof cacheDir === "string" && cacheDir.length > 0) {
        args.push("--cache");
        args.push(cacheDir);
    }
    args.push("--scheme");
    args.push(normalizeScheme(scheme));
    return args;
}

function parseJson(text) {
    var raw = String(text || "").trim();
    if (raw.length === 0)
        return null;
    try {
        return JSON.parse(raw);
    } catch (error) {
        return null;
    }
}

function normalizeWallpaper(raw) {
    if (!raw || typeof raw !== "object")
        return null;
    var path = typeof raw.path === "string" ? raw.path.trim() : "";
    if (path.length === 0)
        return null;
    var kind = normalizeKind(raw.kind, path);
    var name = typeof raw.name === "string" ? raw.name.trim() : "";
    if (name.length === 0) {
        var file = baseName(path);
        var dot = file.lastIndexOf(".");
        name = dot > 0 ? file.slice(0, dot) : file;
    }
    var item = {
        path: path,
        name: name,
        kind: kind,
        thumb: typeof raw.thumb === "string" ? raw.thumb : "",
        folder: typeof raw.folder === "string" ? raw.folder : ""
    };
    var extras = ["weType", "workshopId", "itemPath", "preview", "video",
        "file", "schemeColor"];
    for (var e = 0; e < extras.length; ++e) {
        var key = extras[e];
        if (typeof raw[key] === "string" && raw[key].trim().length > 0)
            item[key] = raw[key].trim();
    }
    return item;
}

function parseScan(text) {
    var parsed = parseJson(text);
    if (!parsed || typeof parsed !== "object"
            || !Array.isArray(parsed.wallpapers))
        return null;
    var wallpapers = [];
    for (var i = 0; i < parsed.wallpapers.length; ++i) {
        var item = normalizeWallpaper(parsed.wallpapers[i]);
        if (item)
            wallpapers.push(item);
    }
    var folders = [];
    if (Array.isArray(parsed.folders)) {
        for (var j = 0; j < parsed.folders.length; ++j) {
            var folder = parsed.folders[j];
            if (typeof folder === "string" && folder.trim().length > 0)
                folders.push(folder.trim());
        }
    }
    return {
        wallpapers: wallpapers,
        folders: folders
    };
}

function normalizeSwatches(value) {
    var list = toList(value);
    if (!list)
        return [];
    var out = [];
    for (var i = 0; i < list.length; ++i) {
        var item = list[i];
        if (typeof item !== "string")
            continue;
        var hex = item.trim().toLowerCase();
        if (!/^#[0-9a-f]{6}$/.test(hex))
            continue;
        out.push(hex);
    }
    return out;
}

function parseExtract(text) {
    var parsed = parseJson(text);
    if (!parsed || typeof parsed !== "object" || parsed.ok !== true)
        return null;
    return {
        ok: true,
        palette: parsed.palette && typeof parsed.palette === "object"
            ? parsed.palette : {},
        source: typeof parsed.source === "string" ? parsed.source : "",
        scheme: typeof parsed.scheme === "string" ? parsed.scheme : "",
        swatches: normalizeSwatches(parsed.swatches),
        files: Array.isArray(parsed.files) ? parsed.files.slice() : []
    };
}

// Respuesta de `kabuto-wallpaper optimize`: ruta de la copia H.264 cacheada
// que el motor usa en lugar del original para gastar menos RAM/CPU.
function parseOptimize(text) {
    var parsed = parseJson(text);
    if (!parsed || typeof parsed !== "object" || parsed.ok !== true)
        return null;
    return {
        ok: true,
        source: typeof parsed.source === "string" ? parsed.source : "",
        path: typeof parsed.path === "string" ? parsed.path : "",
        kind: typeof parsed.kind === "string" ? parsed.kind : "",
        cached: parsed.cached === true,
        optimized: parsed.optimized === true,
        width: finiteNumber(parsed.width, 0),
        fps: finiteNumber(parsed.fps, 0)
    };
}

// Parsea la salida de `kabuto-wallpaper we-scan`.
function parseWeScan(text) {
    var parsed = parseJson(text);
    if (!parsed || typeof parsed !== "object"
            || !Array.isArray(parsed.wallpapers))
        return null;
    var wallpapers = [];
    for (var i = 0; i < parsed.wallpapers.length; ++i) {
        var item = normalizeWallpaper(parsed.wallpapers[i]);
        if (item)
            wallpapers.push(item);
    }
    var workshops = [];
    if (Array.isArray(parsed.workshops)) {
        for (var j = 0; j < parsed.workshops.length; ++j) {
            if (typeof parsed.workshops[j] === "string"
                    && parsed.workshops[j].trim().length > 0)
                workshops.push(parsed.workshops[j].trim());
        }
    }
    return {
        wallpapers: wallpapers,
        workshops: workshops,
        engine: typeof parsed.engine === "string" ? parsed.engine : "",
        engineAvailable: parsed.engineAvailable === true
    };
}

function parseError(text, fallback) {
    var raw = String(text || "").trim();
    if (raw.length === 0)
        return String(fallback || "Error desconocido");
    var parsed = parseJson(raw);
    if (parsed && typeof parsed === "object"
            && typeof parsed.error === "string"
            && parsed.error.trim().length > 0)
        return parsed.error.trim();
    return raw;
}

// «Animados» agrupa GIF y vídeo; «Vídeos» sigue siendo sólo vídeo y «Fijos»
// sólo imágenes. Se usa desde el panel y desde las pruebas con node.
function matchesFilter(kind, filter) {
    var wanted = String(filter || "all");
    var normalized = normalizeKind(kind, "");
    if (wanted === "all")
        return true;
    if (wanted === "animated")
        return normalized === "animated" || normalized === "video";
    return normalized === wanted;
}

function filterWallpapers(wallpapers, filter) {
    var list = toList(wallpapers) || [];
    var wanted = String(filter || "all");
    var out = [];
    for (var i = 0; i < list.length; ++i) {
        var item = list[i];
        if (!item || typeof item !== "object")
            continue;
        var kind = normalizeKind(item.kind, item.path);
        if (matchesFilter(kind, wanted))
            out.push(item);
    }
    return out;
}

// ── Rotación automática de fondos ─────────────────────────────────────

function rotationOrder(value) {
    var raw = String(value || "").trim().toLowerCase();
    return raw === "sequential" ? "sequential" : "random";
}

// Devuelve la siguiente ruta del catálogo para rotar. "sequential" recorre el
// orden del catálogo con vuelta; "random" elige al azar entre las demás (con
// randomFn inyectable para pruebas). Devuelve "" si no hay catálogo o si sólo
// está el fondo actual (no se reaplica el mismo fondo).
function nextInRotation(wallpapers, current, order, randomFn) {
    var list = toList(wallpapers) || [];
    var paths = [];
    var seen = {};
    for (var i = 0; i < list.length; ++i) {
        var item = list[i];
        if (!item || typeof item !== "object")
            continue;
        var path = typeof item.path === "string" ? item.path.trim() : "";
        if (path.length === 0 || own(seen, path))
            continue;
        seen[path] = true;
        paths.push(path);
    }
    if (paths.length === 0)
        return "";
    var active = String(current || "").trim();
    var index = paths.indexOf(active);
    if (rotationOrder(order) === "sequential") {
        if (paths.length === 1)
            return paths[0] === active ? "" : paths[0];
        return paths[(index + 1 + paths.length) % paths.length];
    }
    if (paths.length === 1)
        return paths[0] === active ? "" : paths[0];
    var pool = [];
    for (var j = 0; j < paths.length; ++j) {
        if (paths[j] !== active)
            pool.push(paths[j]);
    }
    if (pool.length === 0)
        return "";
    var value = typeof randomFn === "function" ? Number(randomFn()) : Math.random();
    if (!isFinite(value) || value < 0)
        value = 0;
    if (value >= 1)
        value = 0.999999;
    return pool[Math.floor(value * pool.length)];
}

// ── Fondos online (Wallhaven y MotionBGs) ─────────────────────────────

function normalizeOnlineSource(value) {
    var raw = String(value || "").trim().toLowerCase();
    if (raw === "motionbgs" || raw === "motionsbg"
            || raw === "motionbg")
        return "motionbgs";
    return "wallhaven";
}

function onlineSourceLabel(value) {
    return normalizeOnlineSource(value) === "motionbgs"
        ? "MotionBGs" : "Wallhaven";
}

function onlineSearchArgs(source, query, page, dir) {
    var args = [
        "online-search",
        "--source", normalizeOnlineSource(source),
        "--page", String(Math.max(1, Math.floor(Number(page) || 1)))
    ];
    var text = String(query === undefined || query === null
        ? "" : query).trim();
    if (text.length > 0) {
        args.push("--query");
        args.push(text);
    }
    if (typeof dir === "string" && dir.trim().length > 0) {
        args.push("--dir");
        args.push(dir.trim());
    }
    return args;
}

function onlineDownloadArgs(item, dir, quality, fallbackSource) {
    if (!item || typeof item !== "object")
        return [];
    var id = String(item.id || "").trim();
    if (id.length === 0)
        return [];
    var source = normalizeOnlineSource(
        item.source || fallbackSource || "wallhaven");
    var args = [
        "online-download",
        "--source", source,
        "--id", id,
        "--dir", String(dir || "").trim()
    ];
    var url = String(item.fullUrl || "").trim();
    if (url.length > 0) {
        args.push("--url");
        args.push(url);
    }
    var title = String(item.title || "").trim();
    if (title.length > 0) {
        args.push("--title");
        args.push(title);
    }
    if (source === "motionbgs") {
        var mode = String(quality || "").trim().toLowerCase();
        args.push("--quality", mode === "light" ? "light" : "best");
    }
    return args;
}

function parseOnlineSearch(text) {
    var parsed = parseJson(text);
    if (!parsed || typeof parsed !== "object" || parsed.ok !== true
            || !Array.isArray(parsed.results))
        return null;
    var results = [];
    for (var i = 0; i < parsed.results.length; ++i) {
        var raw = parsed.results[i];
        if (!raw || typeof raw !== "object")
            continue;
        var id = String(raw.id || "").trim();
        var fullUrl = String(raw.fullUrl || "").trim();
        if (id.length === 0 || fullUrl.length === 0)
            continue;
        var source = normalizeOnlineSource(
            raw.source || parsed.source || "wallhaven");
        var title = String(raw.title || "").trim();
        results.push({
            id: id,
            source: source,
            title: title.length > 0 ? title : id,
            thumbUrl: String(raw.thumbUrl || "").trim(),
            fullUrl: fullUrl,
            resolution: String(raw.resolution || "").trim(),
            category: String(raw.category || "").trim(),
            purity: String(raw.purity || "").trim(),
            fileSize: Math.max(0, Number(raw.fileSize) || 0),
            downloaded: raw.downloaded === true
        });
    }
    var page = Math.max(1, Math.floor(Number(parsed.page) || 1));
    var lastPage = Math.max(page, Math.floor(Number(parsed.lastPage) || page));
    return {
        source: normalizeOnlineSource(parsed.source || "wallhaven"),
        query: String(parsed.query || ""),
        page: page,
        lastPage: lastPage,
        results: results
    };
}

function parseOnlineDownload(text) {
    var parsed = parseJson(text);
    if (!parsed || typeof parsed !== "object" || parsed.ok !== true)
        return null;
    var path = String(parsed.path || "").trim();
    if (path.length === 0)
        return null;
    return {
        source: normalizeOnlineSource(parsed.source || "wallhaven"),
        id: String(parsed.id || "").trim(),
        title: String(parsed.title || "").trim(),
        path: path,
        kind: normalizeKind(parsed.kind, path),
        existed: parsed.existed === true
    };
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        SCHEMES: SCHEMES,
        TRANSITIONS: TRANSITIONS,
        FILL_MODES: FILL_MODES,
        DEFAULT_SCHEME: DEFAULT_SCHEME,
        DEFAULT_TRANSITION: DEFAULT_TRANSITION,
        DEFAULT_FILL_MODE: DEFAULT_FILL_MODE,
        DEFAULT_DURATION: DEFAULT_DURATION,
        MIN_DURATION: MIN_DURATION,
        MAX_DURATION: MAX_DURATION,
        SETTLE_MS: SETTLE_MS,
        READY_TIMEOUT_MS: READY_TIMEOUT_MS,
        PHASE_RATIO: PHASE_RATIO,
        baseName: baseName,
        extensionOf: extensionOf,
        fileUrl: fileUrl,
        kindFor: kindFor,
        normalizeKind: normalizeKind,
        isWeKind: isWeKind,
        isWeExternalKind: isWeExternalKind,
        parseWeScan: parseWeScan,
        isAnimatedKind: isAnimatedKind,
        isVideoKind: isVideoKind,
        isStillKind: isStillKind,
        shouldPlayLayer: shouldPlayLayer,
        shouldHoldFront: shouldHoldFront,
        sharedResolveSource: sharedResolveSource,
        sharedShouldPlayPlayer: sharedShouldPlayPlayer,
        cleanPerScreen: cleanPerScreen,
        perScreenSource: perScreenSource,
        sharedPlayerKey: sharedPlayerKey,
        sharedDistinctUrls: sharedDistinctUrls,
        sharedAnyDemandForUrl: sharedAnyDemandForUrl,
        kindLabel: kindLabel,
        schemes: schemes,
        transitions: transitions,
        fillModes: fillModes,
        normalizeFillMode: normalizeFillMode,
        fillModeValue: fillModeValue,
        fillModeLabel: fillModeLabel,
        isValidScheme: isValidScheme,
        normalizeScheme: normalizeScheme,
        isValidTransition: isValidTransition,
        normalizeTransition: normalizeTransition,
        clampDuration: clampDuration,
        shouldCrossfade: shouldCrossfade,
        transitionSpec: transitionSpec,
        transitionPhaseDuration: transitionPhaseDuration,
        transitionPlan: transitionPlan,
        plainList: plainList,
        cleanFolderList: cleanFolderList,
        normalizeFolders: normalizeFolders,
        expandFolder: expandFolder,
        scanArgs: scanArgs,
        extractArgs: extractArgs,
        normalizeWallpaper: normalizeWallpaper,
        normalizeSwatches: normalizeSwatches,
        parseScan: parseScan,
        parseExtract: parseExtract,
        parseOptimize: parseOptimize,
        parseError: parseError,
        matchesFilter: matchesFilter,
        filterWallpapers: filterWallpapers,
        rotationOrder: rotationOrder,
        nextInRotation: nextInRotation,
        normalizeOnlineSource: normalizeOnlineSource,
        onlineSourceLabel: onlineSourceLabel,
        onlineSearchArgs: onlineSearchArgs,
        onlineDownloadArgs: onlineDownloadArgs,
        parseOnlineSearch: parseOnlineSearch,
        parseOnlineDownload: parseOnlineDownload
    };
}
