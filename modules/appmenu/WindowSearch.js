// Búsqueda de ventanas abiertas para el spotlight del lanzador.
//
// Lógica pura (sin Qt): recibe las filas que publica ActiveWindowService
// (uuid, title, appId, output, active, minimized…) y devuelve las que
// coinciden con la consulta, priorizando la ventana activa y las no
// minimizadas. El foco real lo hace kabuto-wm window-focus desde QML.

"use strict";

function normalizeSearch(value) {
    var text = String(value || "").toLowerCase();
    if (typeof text.normalize === "function")
        text = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    return text;
}

function appLabel(appId) {
    var raw = String(appId || "").trim();
    if (raw.length === 0)
        return "Aplicación";
    var base = raw.replace(/\.desktop$/i, "");
    var dot = base.lastIndexOf(".");
    if (dot >= 0 && dot < base.length - 1)
        base = base.slice(dot + 1);
    base = base.replace(/[-_]+/g, " ").trim();
    if (base.length === 0)
        return raw;
    return base.charAt(0).toUpperCase() + base.slice(1);
}

function windowTitle(row) {
    if (!row || typeof row !== "object")
        return "Ventana";
    var title = String(row.title || "").trim();
    if (title.length > 0)
        return title;
    return appLabel(row.appId);
}

function windowSubtitle(row) {
    if (!row || typeof row !== "object")
        return "";
    var parts = [];
    if (row.active === true)
        parts.push("Ventana activa");
    if (row.minimized === true)
        parts.push("Minimizada");
    var output = String(row.output || "").trim();
    if (output.length > 0)
        parts.push(output);
    if (parts.length === 0)
        parts.push(appLabel(row.appId));
    return parts.join(" · ");
}

function tokensOf(query) {
    var text = normalizeSearch(query).trim();
    return text.length > 0 ? text.split(/\s+/) : [];
}

function scoreWindow(row, query) {
    var tokens = tokensOf(query);
    if (tokens.length === 0)
        return 0;
    var title = normalizeSearch(windowTitle(row));
    var app = normalizeSearch(String(row && row.appId || ""));
    var haystack = title + " " + app;
    var q = tokens.join(" ");
    if (title === q)
        return 0;
    if (title.indexOf(q) === 0)
        return 1;
    if (app === q)
        return 2;
    if (app.indexOf(q) === 0)
        return 3;
    if (title.indexOf(q) !== -1)
        return 4;
    if (haystack.indexOf(q) !== -1)
        return 5;
    for (var i = 0; i < tokens.length; ++i) {
        if (haystack.indexOf(tokens[i]) === -1)
            return -1;
    }
    return 6;
}

function search(windows, query, limit) {
    var list = Array.isArray(windows) ? windows : [];
    var max = typeof limit === "number" && limit > 0
        ? Math.floor(limit) : 12;
    var matches = [];
    for (var i = 0; i < list.length; ++i) {
        var row = list[i];
        if (!row || typeof row !== "object")
            continue;
        var uuid = String(row.uuid || "").trim();
        if (uuid.length === 0)
            continue;
        if (row.hidden === true && row.minimized !== true
                && row.visible !== false)
            continue;
        var score = scoreWindow(row, query);
        if (score < 0)
            continue;
        matches.push({ row: row, score: score, order: i, uuid: uuid });
    }
    matches.sort(function(left, right) {
        if (left.score !== right.score)
            return left.score - right.score;
        var leftActive = left.row.active === true ? 0 : 1;
        var rightActive = right.row.active === true ? 0 : 1;
        if (leftActive !== rightActive)
            return leftActive - rightActive;
        var leftMin = left.row.minimized === true ? 1 : 0;
        var rightMin = right.row.minimized === true ? 1 : 0;
        if (leftMin !== rightMin)
            return leftMin - rightMin;
        return left.order - right.order;
    });
    var result = [];
    for (var j = 0; j < matches.length && j < max; ++j) {
        var match = matches[j];
        var source = match.row;
        result.push({
            uuid: match.uuid,
            appId: String(source.appId || ""),
            title: windowTitle(source),
            subtitle: windowSubtitle(source),
            output: String(source.output || ""),
            active: source.active === true,
            minimized: source.minimized === true
        });
    }
    return result;
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        normalizeSearch: normalizeSearch,
        appLabel: appLabel,
        windowTitle: windowTitle,
        windowSubtitle: windowSubtitle,
        scoreWindow: scoreWindow,
        search: search
    };
}
