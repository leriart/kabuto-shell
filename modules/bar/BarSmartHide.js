//
// La barra puede ser dinámica como el dock: oculta hasta que el puntero toca
// el filo del borde donde vive y se aparta al dejarla. El modo anclado la
// deja siempre visible y reservando su franja, como hasta ahora. El modo se
// elige en Configs de Kabuto Shell.
//
// Aquí sólo vive el cálculo: qué estado corresponde a cada situación, dónde
// queda la zona clicable y cuánto espacio reserva la barra. Sin QML, para
// que se pueda comprobar con node.
//
// Las coordenadas son las de la ventana de la barra: a lo ancho ocupa toda
// la pantalla cuando está arriba/abajo, y a lo alto cuando está a un lado.

function stateFor(barAnchored, pointerOnBar) {
    if (barAnchored) {
        return "anchored";
    }
    return pointerOnBar ? "revealed" : "hidden";
}

// Modo inteligente: anclada sigue fija; si no, se revela al pasar el ratón,
// se oculta cuando una ventana se acerca a su zona y se queda visible en un
// escritorio sin ventanas cercanas (modo "dodge windows").
// En pantalla completa ni la barra anclada se queda fija: se comporta como
// dinámica (oculta en reposo, revelada al tocar el filo) para no tapar el
// juego o el vídeo y no reservar su franja sobre la ventana a plena pantalla.
function smartStateFor(barAnchored, pointerOnBar, nearWindow, fullscreen) {
    if (barAnchored && !fullscreen) {
        return "anchored";
    }
    if (pointerOnBar) {
        return "revealed";
    }
    if (fullscreen) {
        return "hidden";
    }
    return nearWindow ? "hidden" : "revealed";
}

// Rectángulo visible de la barra en coordenadas de la pantalla. La barra
// horizontal flota centrada con el ancho efectivo; la vertical cruza todo el
// alto del monitor.
function bodyRect(metrics) {
    var e = edges(metrics);
    var screenWidth = Number(metrics.screenWidth) || 0;
    var screenHeight = Number(metrics.screenHeight) || 0;
    var thickness = Number(metrics.barThickness) || 0;
    var inset = Number(metrics.edgeInset) || 0;
    if (!isFinite(inset) || inset < 0) {
        inset = 0;
    }

    if (e.vertical) {
        return {
            x: e.left ? inset : screenWidth - thickness - inset,
            y: 0,
            width: thickness,
            height: screenHeight,
        };
    }

    var fraction = typeof metrics.barWidthFrac === "number"
        ? metrics.barWidthFrac : 1;
    var width = Math.round(screenWidth * fraction);
    return {
        x: Math.round((screenWidth - width) / 2),
        y: e.top ? inset : screenHeight - thickness - inset,
        width: width,
        height: thickness,
    };
}

// Los nombres de salida pueden llegar de Qt (QScreen.name) o de KWin
// (Output.name), con espacios accidentales o distinto uso de mayúsculas en
// algunos conectores. Se comparan normalizados y nunca vacíos.
function normalizeOutputName(value) {
    if (value === undefined || value === null) {
        return "";
    }
    return String(value).trim().toLowerCase();
}

// Sin dimensiones de pantalla publicadas no hay rectángulo fiable que
// comparar: mejor dejar la barra visible que ocultarla a ciegas.
function hasScreenGeometry(metrics) {
    if (!metrics || typeof metrics !== "object") {
        return false;
    }
    var width = Number(metrics.screenWidth);
    var height = Number(metrics.screenHeight);
    return isFinite(width) && width > 0 && isFinite(height) && height > 0;
}

// ¿La ventana es normal, está visible en el escritorio actual y pertenece a
// esta pantalla? Sin salida publicada en ninguno de los dos lados no se puede
// asegurar que la geometría local corresponda a este monitor, así que no
// cuenta para ocultar (ni con screenName vacío ni con win.output vacío).
function windowMatches(metrics, win) {
    if (!win || typeof win !== "object") {
        return false;
    }
    if (win.minimized === true || win.visible === false || win.hidden === true) {
        return false;
    }
    if (win.normal === false || win.normalWindow === false
            || win.skipTaskbar === true || win.dock === true
            || win.desktopWindow === true || win.deleted === true
            || win.dialog === true || win.transient === true
            || win.onCurrentDesktop === false) {
        return false;
    }
    if (!hasScreenGeometry(metrics)) {
        return false;
    }
    var screenName = normalizeOutputName(metrics.screenName);
    if (!screenName) {
        return false;
    }
    var winOutput = normalizeOutputName(win.output);
    if (!winOutput) {
        return false;
    }
    return winOutput === screenName;
}

// El puente KWin publica la geometría en coordenadas del compositor, pero la
// barra vive en coordenadas QML divididas por QT_SCALE_FACTOR (QScreen::size).
// Se pasa la ventana a las mismas unidades antes de compararla con bodyRect.
function coordinateScale(metrics, win) {
    // Tamaño de la salida publicado por el puente / ancho lógico de QScreen:
    // escala real por monitor, sin depender de que KDE y QT_SCALE_FACTOR
    // coincidan.
    var outputWidth = Number(win && win.outputWidth);
    var screenWidth = Number(metrics && metrics.screenWidth);
    if (isFinite(outputWidth) && outputWidth > 0
            && isFinite(screenWidth) && screenWidth > 0) {
        var measured = outputWidth / screenWidth;
        if (isFinite(measured) && measured > 0) {
            return measured;
        }
    }
    var scale = Number(metrics && metrics.shellScale);
    if (!isFinite(scale) || scale <= 0) {
        return 1;
    }
    return scale;
}

// Proximidad estricta: con margen 0 la ventana tiene que tocar o invadir el
// rectángulo visible de la barra. El borde exacto cuenta como contacto.
function windowNear(metrics, win, margin) {
    if (!windowMatches(metrics, win)) {
        return false;
    }
    var scale = coordinateScale(metrics, win);
    var x = Number(win.x) / scale;
    var y = Number(win.y) / scale;
    var width = Number(win.width) / scale;
    var height = Number(win.height) / scale;
    if (!isFinite(x) || !isFinite(y) || !isFinite(width) || !isFinite(height)) {
        return false;
    }
    if (width <= 0 || height <= 0) {
        return false;
    }

    var pad = margin === undefined ? 0 : Number(margin);
    if (!isFinite(pad) || pad < 0) {
        pad = 0;
    }
    var rect = bodyRect(metrics);
    return x <= rect.x + rect.width + pad
        && x + width >= rect.x - pad
        && y <= rect.y + rect.height + pad
        && y + height >= rect.y - pad;
}

function anyWindowNear(metrics, windows, margin) {
    if (!Array.isArray(windows) || windows.length === 0) {
        return false;
    }
    for (var i = 0; i < windows.length; ++i) {
        if (windowNear(metrics, windows[i], margin)) {
            return true;
        }
    }
    return false;
}

// Qué borde ocupa y sobre qué eje se extiende.
function edges(metrics) {
    var position = metrics.position || "top";
    return {
        position: position,
        vertical: position === "left" || position === "right",
        left: position === "left",
        right: position === "right",
        top: position === "top",
        bottom: position === "bottom",
    };
}

// Rectángulo de la parte visible que acepta el puntero, relativo a la
// ventana. Oculta deja sólo una franja fina en el filo, limitada al tramo
// horizontal que ocupa la barra (no a todo el monitor): así los clics en la
// ventana al lado de la barra no se pierden. Revelada o anclada cubre
// exactamente la superficie visible, con su inset de forma y el ancho
// fraccional, sin el aire de la sombra ni los márgenes laterales.
function maskRect(state, metrics) {
    var e = edges(metrics);
    var hot = Number(metrics.hotEdge) || 0;
    var thickness = Number(metrics.barThickness) || 0;
    var edgeInset = Number(metrics.edgeInset) || 0;
    if (!isFinite(edgeInset) || edgeInset < 0)
        edgeInset = 0;

    if (e.vertical) {
        // La barra vertical cruza todo el alto: el tramo visible es todo el
        // eje largo y el grosor queda en el borde izquierdo o derecho.
        if (state === "hidden") {
            return {
                x: e.left ? 0 : metrics.surfaceWidth - hot,
                y: 0,
                width: hot,
                height: metrics.surfaceHeight,
            };
        }
        return {
            x: e.left ? edgeInset : metrics.surfaceWidth - thickness - edgeInset,
            y: 0,
            width: thickness,
            height: metrics.surfaceHeight,
        };
    }

    var fraction = typeof metrics.barWidthFrac === "number"
        && isFinite(metrics.barWidthFrac)
        ? Math.max(0, Math.min(1, metrics.barWidthFrac)) : 1;
    var visibleWidth = Math.max(0,
        Math.round(metrics.surfaceWidth * fraction));
    var visibleX = Math.round((metrics.surfaceWidth - visibleWidth) / 2);

    if (state === "hidden") {
        return {
            x: visibleX,
            y: e.top ? 0 : metrics.surfaceHeight - hot,
            width: visibleWidth,
            height: hot,
        };
    }
    return {
        x: visibleX,
        y: e.top ? edgeInset
            : metrics.surfaceHeight - thickness - edgeInset,
        width: visibleWidth,
        height: thickness,
    };
}

// Distancia que recorre la barra para salirse de la pantalla cuando está
// oculta: el mismo deslizamiento que usa el dock (grosor + aire de sombra).
function barOffset(state, metrics) {
    var thickness = Number(metrics && metrics.barThickness) || 0;
    var pad = Number(metrics && metrics.shadowPad) || 0;
    return state === "hidden" ? thickness + pad : 0;
}

// Franja que el compositor le reserva: sólo en modo anclado. Revelada al
// pasar el ratón no debe empujar las ventanas. Incluye el inset de forma
// (contenida/píldora) para que las ventanas no invadan la superficie.
// El compositor mide en píxeles nativos y la QML en unidades divididas por
// QT_SCALE_FACTOR (ShellLayout.shellScale): con escala 1.25 una reserva de
// 40 QML ocupa 50 px y las ventanas se colaban 10 px bajo la barra.
function exclusiveZone(barAnchored, barThickness, edgeInset, scale) {
    if (!barAnchored)
        return 0;
    var inset = Number(edgeInset);
    if (!isFinite(inset) || inset < 0)
        inset = 0;
    var thickness = Number(barThickness);
    if (!isFinite(thickness) || thickness <= 0)
        thickness = 0;
    var factor = Number(scale);
    if (!isFinite(factor) || factor <= 0)
        factor = 1;
    return Math.round((thickness + inset) * factor);
}
