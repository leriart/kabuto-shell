// Acciones del sistema para el buscador del menú de aplicaciones (prefijo ":").
//
// Catálogo cerrado: sólo comandos propios de Kabuto/KDE ya existentes en el
// backend, sin shell arbitraria ni acciones destructivas. Se prueba con node
// desde tests/test_launcher_actions.py.
//
// Idea adaptada del lanzador de Ambxst (AGPL-3.0), reimplementada desde cero
// para Kabuto Shell sin código compartido con ese proyecto.

var ACTIONS = [
    {
        id: "screenshot-full",
        label: "Captura de pantalla",
        subtitle: "Acción del sistema · Pantalla completa",
        keywords: "captura pantalla completa screenshot foto",
        icon: "screenshot",
        command: ["bash", "-c",
            "sleep 0.25; exec kabuto-wm screenshot full"],
        overlayClose: true
    },
    {
        id: "screenshot-window",
        label: "Captura de ventana activa",
        subtitle: "Acción del sistema · Ventana",
        keywords: "captura ventana activa screenshot window",
        icon: "screenshot",
        command: ["bash", "-c",
            "sleep 0.25; exec kabuto-wm screenshot window"],
        overlayClose: true
    },
    {
        id: "screenshot-region",
        label: "Captura de región",
        subtitle: "Acción del sistema · Región",
        keywords: "captura region recorte screenshot region",
        icon: "screenshot",
        command: ["bash", "-c",
            "sleep 0.25; exec kabuto-wm screenshot region"],
        overlayClose: true
    },
    {
        id: "nightlight-on",
        label: "Luz nocturna (media)",
        subtitle: "Acción del sistema · Encender luz cálida",
        keywords: "luz nocturna noche calida nightlight",
        icon: "nightlight",
        command: ["kabuto-wm", "nightlight", "--level", "medium"]
    },
    {
        id: "nightlight-off",
        label: "Apagar luz nocturna",
        subtitle: "Acción del sistema · Apagar luz cálida",
        keywords: "luz nocturna noche apagar off nightlight",
        icon: "nightlight",
        command: ["kabuto-wm", "nightlight", "--off"]
    },
    {
        id: "colorpicker",
        label: "Selector de color",
        subtitle: "Acción del sistema · Elige un color de pantalla",
        keywords: "color selector cuentagotas kcolorchooser",
        icon: "palette",
        command: ["kabuto", "colorpicker"]
    },
    {
        id: "krunner",
        label: "Abrir KRunner",
        subtitle: "Acción del sistema · Buscar en KDE",
        keywords: "krunner buscar buscador kde lanzador",
        icon: "search",
        command: ["kabuto-wm", "krunner", "toggle"],
        overlayClose: true
    },
    {
        id: "overview",
        label: "Vista general de KDE",
        subtitle: "Acción del sistema · Escritorios y ventanas",
        keywords: "vista general overview escritorios ventanas exposicion",
        icon: "grid",
        command: ["kabuto-wm", "overview"],
        overlayClose: true
    },
    {
        id: "activity-next",
        label: "Siguiente actividad",
        subtitle: "Acción del sistema · Escritorio KDE",
        keywords: "actividad siguiente next activity escritorio workspaces",
        icon: "workspaces",
        command: ["kabuto-wm", "activities", "next"]
    },
    {
        id: "activity-prev",
        label: "Actividad anterior",
        subtitle: "Acción del sistema · Escritorio KDE",
        keywords: "actividad anterior prev previous activity escritorio workspaces",
        icon: "workspaces",
        command: ["kabuto-wm", "activities", "prev"]
    },
    {
        id: "lock",
        label: "Bloquear sesión",
        subtitle: "Acción del sistema · Seguridad",
        keywords: "bloquear candado lock sesion pantalla",
        icon: "lock",
        command: ["kabuto-wm", "session", "lock"]
    }
];

function copyAction(action) {
    if (!action)
        return null;
    return {
        id: action.id,
        label: action.label,
        subtitle: action.subtitle,
        keywords: action.keywords,
        icon: action.icon,
        command: action.command ? action.command.slice() : [],
        overlayClose: action.overlayClose === true
    };
}

function all() {
    return ACTIONS.map(copyAction);
}

function byId(id) {
    var wanted = String(id || "").trim();
    if (!wanted)
        return null;
    for (var i = 0; i < ACTIONS.length; ++i) {
        if (ACTIONS[i].id === wanted)
            return copyAction(ACTIONS[i]);
    }
    return null;
}

function scoreAction(action, query) {
    if (!query)
        return 1;
    var label = String(action.label || "").toLowerCase();
    var id = String(action.id || "").toLowerCase();
    var haystack = (label + " " + id + " "
        + String(action.keywords || "").toLowerCase());
    if (label === query || id === query)
        return 0;
    if (label.indexOf(query) === 0 || id.indexOf(query) === 0)
        return 1;
    if (haystack.indexOf(query) !== -1)
        return 2;
    var tokens = query.split(/\s+/).filter(function(token) {
        return token.length > 0;
    });
    if (tokens.length > 1) {
        var allFound = true;
        for (var i = 0; i < tokens.length; ++i) {
            if (haystack.indexOf(tokens[i]) === -1) {
                allFound = false;
                break;
            }
        }
        if (allFound)
            return 3;
    }
    return -1;
}

function search(query, limit) {
    var q = String(query || "").trim().toLowerCase().replace(/\s+/g, " ");
    var max = typeof limit === "number" && limit > 0
        ? Math.floor(limit) : ACTIONS.length;
    var matches = [];
    for (var i = 0; i < ACTIONS.length; ++i) {
        var score = scoreAction(ACTIONS[i], q);
        if (score >= 0)
            matches.push({ action: ACTIONS[i], score: score, order: i });
    }
    matches.sort(function(left, right) {
        if (left.score !== right.score)
            return left.score - right.score;
        return left.order - right.order;
    });
    var result = [];
    for (var j = 0; j < matches.length && j < max; ++j)
        result.push(copyAction(matches[j].action));
    return result;
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        all: all,
        byId: byId,
        search: search
    };
}
