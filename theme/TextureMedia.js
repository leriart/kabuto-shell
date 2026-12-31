.pragma library
// Utilidades puras de la textura multimedia de la apariencia «Textura».
//
// Normaliza rutas locales (incluido ~) a URL file://, conserva enlaces
// http(s)/data/qrc y clasifica el medio por extensión para que StyledSurface
// elija Image, AnimatedImage o MediaPlayer. No toca QML ni archivos: recibe y
// devuelve texto plano y puede probarse con node.

var HAS_OWN = Object.prototype.hasOwnProperty;

var VIDEO_EXTENSIONS = {
    mp4: true,
    webm: true,
    mov: true,
    avi: true,
    mkv: true,
    m4v: true,
    ogv: true,
    mpg: true,
    mpeg: true,
    "3gp": true
};

var ANIMATED_EXTENSIONS = {
    gif: true
};

var SCHEME_PATTERN = /^[a-zA-Z][a-zA-Z0-9+.-]*:/;

function own(map, key) {
    return HAS_OWN.call(map, key);
}

// Quita saltos de línea y espacios de borde; acota entradas desmedidas.
function cleanText(value) {
    if (value === undefined || value === null)
        return "";
    var text = String(value).replace(/[\r\n\t]+/g, " ").trim();
    if (text.length > 4096)
        text = text.slice(0, 4096);
    return text;
}

function stripQueryAndHash(value) {
    var text = String(value || "");
    var cut = text.length;
    var query = text.indexOf("?");
    if (query >= 0 && query < cut)
        cut = query;
    var hash = text.indexOf("#");
    if (hash >= 0 && hash < cut)
        cut = hash;
    return text.slice(0, cut);
}

function baseName(path) {
    var value = stripQueryAndHash(path).replace(/\/+$/, "");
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

// "video", "animated" (GIF) o "image". Una URL sin extensión conocida cae a
// imagen para que Qt intente cargarla sin romper la superficie.
function kindFor(source) {
    var ext = extensionOf(source);
    if (own(VIDEO_EXTENSIONS, ext))
        return "video";
    if (own(ANIMATED_EXTENSIONS, ext))
        return "animated";
    return "image";
}

function kindLabel(kindOrSource) {
    var key = String(kindOrSource || "").trim().toLowerCase();
    if (key !== "image" && key !== "animated" && key !== "video")
        key = kindFor(kindOrSource);
    if (key === "video")
        return "Vídeo";
    if (key === "animated")
        return "GIF animado";
    return "Imagen";
}

function encodeLocalPath(path) {
    var parts = String(path || "").split("/");
    for (var i = 0; i < parts.length; ++i)
        parts[i] = encodeURIComponent(parts[i]);
    return parts.join("/");
}

function expandHome(value, homeDir) {
    var raw = String(value || "");
    var home = String(homeDir || "").replace(/\/+$/, "");
    if (raw === "~")
        return home;
    if (raw.indexOf("~/") === 0)
        return home.length > 0 ? home + raw.slice(1) : raw.slice(2);
    return raw;
}

function isRemote(source) {
    return /^https?:\/\//i.test(cleanText(source));
}

// Ruta local absoluta -> URL file:// codificada para QML (Image.source).
function fileUrl(path) {
    var raw = cleanText(path);
    if (raw.length === 0)
        return "";
    if (raw.toLowerCase().indexOf("file://") === 0)
        return raw;
    if (raw.indexOf("/") !== 0)
        return "";
    return "file://" + encodeLocalPath(raw);
}

// Inversa de normalizeSource para rutas locales: file:// (con %20, %C3%A9…)
// o ruta absoluta/tilde ya expandida a ruta local. Devuelve "" para enlaces
// http(s), data:, qrc:, image:// y cualquier esquema no local.
function localPath(source, homeDir) {
    var raw = cleanText(source);
    if (raw.length === 0)
        return "";
    raw = expandHome(raw, homeDir);
    var lower = raw.toLowerCase();
    if (lower.indexOf("file://") === 0) {
        var rest = stripQueryAndHash(raw.slice(7));
        if (rest.indexOf("localhost/") === 0)
            rest = rest.slice(9);
        if (rest.indexOf("/") !== 0)
            return "";
        try {
            rest = decodeURIComponent(rest);
        } catch (error) {
            return "";
        }
        return rest;
    }
    if (lower.indexOf("http://") === 0 || lower.indexOf("https://") === 0
            || lower.indexOf("data:") === 0 || lower.indexOf("qrc:") === 0
            || lower.indexOf("image://") === 0)
        return "";
    if (SCHEME_PATTERN.test(raw))
        return "";
    if (raw.indexOf("/") === 0)
        return raw;
    return "";
}

function normalizeSource(value, homeDir) {
    var raw = cleanText(value);
    if (raw.length === 0)
        return "";
    raw = expandHome(raw, homeDir);
    var lower = raw.toLowerCase();
    if (lower.indexOf("file://") === 0 || lower.indexOf("http://") === 0
            || lower.indexOf("https://") === 0 || lower.indexOf("data:") === 0
            || lower.indexOf("qrc:") === 0 || lower.indexOf("image://") === 0)
        return raw;
    if (raw.indexOf("/") === 0)
        return "file://" + encodeLocalPath(raw);
    if (SCHEME_PATTERN.test(raw))
        return raw;
    // Ruta relativa: se interpreta desde el home del usuario, no desde la
    // carpeta del componente QML que pinta la textura.
    var home = String(homeDir || "").replace(/\/+$/, "");
    if (home.length > 0) {
        var relative = raw.indexOf("./") === 0 ? raw.slice(2) : raw;
        return "file://" + encodeLocalPath(home + "/" + relative);
    }
    return raw;
}

function displayName(source) {
    var raw = stripQueryAndHash(cleanText(source));
    var name = baseName(raw);
    if (name.length === 0)
        return cleanText(source);
    try {
        return decodeURIComponent(name);
    } catch (error) {
        return name;
    }
}

// Texto breve para la tarjeta de ajustes de la apariencia.
function sourceSummary(source, homeDir) {
    var raw = cleanText(source);
    if (raw.length === 0)
        return "Sin textura: se usa el degradado del tema.";
    var kind = kindFor(raw);
    var label = kindLabel(kind);
    var name = displayName(raw);
    if (isRemote(raw))
        return label + " remoto · " + name;
    return label + " local · " + name;
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        cleanText: cleanText,
        stripQueryAndHash: stripQueryAndHash,
        baseName: baseName,
        extensionOf: extensionOf,
        kindFor: kindFor,
        kindLabel: kindLabel,
        encodeLocalPath: encodeLocalPath,
        normalizeSource: normalizeSource,
        fileUrl: fileUrl,
        localPath: localPath,
        isRemote: isRemote,
        displayName: displayName,
        sourceSummary: sourceSummary
    };
}
