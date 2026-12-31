// Datos de la chuleta «Atajos y gestos» del menú secundario.
//
// Es un módulo puro (sin QML ni archivos): describe las secciones Kabuto,
// Táctil y KDE Plasma y ofrece filterSections(query) para buscar sin
// distinguir mayúsculas ni acentos, por texto o por teclas. Se puede probar
// con node como BarConfig.js.

"use strict";

var SECTIONS = [
    {
        key: "kabuto",
        title: "Kabuto",
        icon: "keyboard",
        themeIcon: "preferences-desktop-keyboard",
        items: [
            {
                id: "menu-apps",
                keys: ["Meta"],
                label: "Abrir o cerrar el menú de apps",
                keywords: ["super", "lanzador", "menu", "aplicaciones"]
            },
            {
                id: "cerrar-menu",
                keys: ["Esc"],
                label: "Cerrar el menú abierto",
                keywords: ["escape", "salir"]
            },
            {
                id: "navegar",
                keys: ["↑", "↓", "←", "→"],
                label: "Navegar por los resultados con las flechas",
                keywords: ["flechas", "direcciones", "seleccion"]
            },
            {
                id: "lanzar",
                keys: ["Enter"],
                label: "Lanzar la app o acción seleccionada",
                keywords: ["intro", "return", "abrir"]
            },
            {
                id: "apps-ocultas",
                keys: ["Ctrl", "H"],
                label: "Mostrar u ocultar las apps ocultas",
                keywords: ["esconder", "ocultas"]
            },
            {
                id: "acciones-app",
                keys: ["Clic derecho", "Pulsación larga"],
                label: "Abrir las acciones de una app (anclar, ubicación, ocultar)",
                keywords: ["contextual", "menu", "app"]
            },
            {
                id: "prefijo-emoji",
                keys: ["<"],
                label: "Buscar emojis en el buscador",
                keywords: ["prefijo", "emojis"]
            },
            {
                id: "prefijo-calcular",
                keys: ["="],
                label: "Calcular una operación en el buscador",
                keywords: ["prefijo", "calculadora", "operacion"]
            },
            {
                id: "prefijo-archivos",
                keys: ["/"],
                label: "Buscar archivos desde el buscador",
                keywords: ["prefijo", "archivos", "ficheros"]
            },
            {
                id: "prefijo-portapapeles",
                keys: [">"],
                label: "Buscar en el portapapeles",
                keywords: ["prefijo", "clipboard", "copiar"]
            }
        ]
    },
    {
        key: "tactil",
        title: "Táctil",
        icon: "behavior",
        themeIcon: "input-touchpad",
        items: [
            {
                id: "swipe-apps",
                keys: ["Deslizar arriba"],
                label: "Abrir el menú de apps desde la barra o el dock",
                keywords: ["deslizar", "swipe", "arriba", "barra", "dock", "aplicaciones"]
            },
            {
                id: "swipe-quick",
                keys: ["Deslizar abajo"],
                label: "Abrir Configs rápidas",
                keywords: ["deslizar", "swipe", "abajo", "ajustes"]
            },
            {
                id: "swipe-workspace",
                keys: ["Deslizar ←", "Deslizar →"],
                label: "Cambiar de escritorio",
                keywords: ["izquierda", "derecha", "deslizar", "swipe", "escritorios", "workspace"]
            },
            {
                id: "touch-filo",
                keys: ["Tocar el filo"],
                label: "Revelar la barra o el dock cuando están ocultos",
                keywords: ["borde", "barra", "dock", "ocultos", "dinamicos"]
            },
            {
                id: "touch-app-menu",
                keys: ["Pulsación larga"],
                label: "Abrir el menú contextual de una app",
                keywords: ["pulsacion", "larga", "mantener", "app", "contextual", "dock"]
            },
            {
                id: "touch-volumen",
                keys: ["Pulsación larga"],
                label: "Abrir Configs rápidas desde el volumen o el micrófono",
                keywords: ["pulsacion", "larga", "mantener", "volumen", "microfono", "altavoz"]
            },
            {
                id: "touch-handheld",
                keys: ["Notch"],
                label: "Controlar la ventana activa desde el borde en modo handheld",
                keywords: ["handheld", "touch", "notch", "minimizar", "maximizar", "cerrar", "borde"]
            }
        ]
    },
    {
        key: "kde",
        title: "KDE Plasma",
        icon: "window",
        themeIcon: "preferences-system-windows",
        items: [
            {
                id: "kde-launcher",
                keys: ["Alt", "F1"],
                label: "Abrir el lanzador de Plasma (respaldo de Meta)",
                keywords: ["lanzador", "plasma", "aplicaciones", "respaldo"]
            },
            {
                id: "kde-alt-tab",
                keys: ["Alt", "Tab"],
                label: "Cambiar de ventana",
                keywords: ["ventana", "alternar"]
            },
            {
                id: "kde-alt-f4",
                keys: ["Alt", "F4"],
                label: "Cerrar la ventana activa",
                keywords: ["cerrar", "ventana"]
            },
            {
                id: "kde-lock",
                keys: ["Meta", "L"],
                label: "Bloquear la sesión",
                keywords: ["bloquear", "sesion", "lock"]
            },
            {
                id: "kde-capture",
                keys: ["Impr Pant"],
                label: "Hacer una captura de pantalla con Spectacle",
                keywords: ["captura", "pantalla", "screenshot", "spectacle", "imprimir"]
            }
        ]
    }
];

var ACCENT_FROM = "áàäâãéèëêíìïîóòöôõúùüûñç";
var ACCENT_TO = "aaaaaeeeeiiiiooooouuuunc";

function normalize(value) {
    var text = String(value === undefined || value === null ? "" : value)
        .toLowerCase();
    if (typeof text.normalize === "function") {
        text = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    }
    var out = "";
    for (var i = 0; i < text.length; ++i) {
        var ch = text.charAt(i);
        var at = ACCENT_FROM.indexOf(ch);
        out += at >= 0 ? ACCENT_TO.charAt(at) : ch;
    }
    return out.replace(/\s+/g, " ").trim();
}

function compact(value) {
    return String(value || "").replace(/[\s+-]+/g, "");
}

function copyItem(item) {
    return {
        id: item.id,
        keys: (item.keys || []).slice(),
        label: item.label,
        keywords: (item.keywords || []).slice()
    };
}

function copySection(section) {
    var items = [];
    for (var i = 0; i < section.items.length; ++i)
        items.push(copyItem(section.items[i]));
    return {
        key: section.key,
        title: section.title,
        icon: section.icon,
        themeIcon: section.themeIcon,
        items: items
    };
}

function itemHaystack(item) {
    var parts = [];
    var keys = item.keys || [];
    for (var i = 0; i < keys.length; ++i)
        parts.push(keys[i]);
    var keywords = item.keywords || [];
    for (var j = 0; j < keywords.length; ++j)
        parts.push(keywords[j]);
    parts.push(item.label || "");
    return normalize(parts.join(" "));
}

function matchesText(hay, keys, needle) {
    if (needle.length === 0)
        return true;
    if (hay.indexOf(needle) >= 0)
        return true;
    var compactNeedle = compact(needle);
    if (compactNeedle.length > 0 && keys.indexOf(compactNeedle) >= 0)
        return true;
    var tokens = needle.split(" ");
    if (tokens.length < 2)
        return false;
    for (var i = 0; i < tokens.length; ++i) {
        var token = tokens[i];
        if (token.length === 0)
            continue;
        if (hay.indexOf(token) >= 0)
            continue;
        if (keys.indexOf(compact(token)) >= 0)
            continue;
        return false;
    }
    return true;
}

function itemMatches(item, needle) {
    if (needle.length === 0)
        return true;
    var hay = itemHaystack(item);
    var keys = compact(normalize((item.keys || []).join("+")));
    return matchesText(hay, keys, needle);
}

function filterSections(query) {
    var needle = normalize(query);
    if (needle.length === 0) {
        var all = [];
        for (var i = 0; i < SECTIONS.length; ++i)
            all.push(copySection(SECTIONS[i]));
        return all;
    }
    var result = [];
    for (var s = 0; s < SECTIONS.length; ++s) {
        var section = SECTIONS[s];
        var titleMatches = normalize(section.title).indexOf(needle) >= 0;
        var items = [];
        for (var k = 0; k < section.items.length; ++k) {
            if (titleMatches || itemMatches(section.items[k], needle))
                items.push(copyItem(section.items[k]));
        }
        if (items.length === 0)
            continue;
        result.push({
            key: section.key,
            title: section.title,
            icon: section.icon,
            themeIcon: section.themeIcon,
            items: items
        });
    }
    return result;
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        SECTIONS: SECTIONS,
        normalize: normalize,
        filterSections: filterSections
    };
}
