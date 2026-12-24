//
// La barra puede ser dinámica como el dock: oculta hasta que el puntero toca
// el filo del borde donde vive y se aparta al dejarla. El modo anclado la
// deja siempre visible y reservando su franja, como hasta ahora. El modo se
// elige en Configs de Caparazón Shell.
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
function smartStateFor(barAnchored, pointerOnBar, nearWindow) {
    if (barAnchored) {
        return "anchored";
    }
    if (pointerOnBar) {
        return "revealed";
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

    if (e.vertical) {
        return {
            x: e.left ? 0 : screenWidth - thickness,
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
        y: e.top ? 0 : screenHeight - thickness,
        width: width,
        height: thickness,
    };
}

// ¿La ventana pertenece a esta pantalla y está visible (no minimizada ni en
// otro escritorio)?
function windowMatches(metrics, win) {
    if (!win || typeof win !== "object") {
        return false;
    }
    if (win.minimized === true || win.visible === false) {
        return false;
    }
    var screenName = String(metrics.screenName || "");
    var winOutput = String(win.output || "");
    return !screenName || !winOutput || winOutput === screenName;
}

function windowNear(metrics, win, margin) {
    if (!windowMatches(metrics, win)) {
        return false;
    }
    var x = Number(win.x);
    var y = Number(win.y);
    var width = Number(win.width);
    var height = Number(win.height);
    if (!isFinite(x) || !isFinite(y) || !isFinite(width) || !isFinite(height)) {
        return false;
    }
    if (width <= 0 || height <= 0) {
        return false;
    }

    var pad = margin === undefined ? 24 : Number(margin);
    if (!isFinite(pad)) {
        pad = 0;
    }
    var rect = bodyRect(metrics);
    return x < rect.x + rect.width + pad
        && x + width > rect.x - pad
        && y < rect.y + rect.height + pad
        && y + height > rect.y - pad;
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
// ventana. Oculta deja sólo una franja fina en el filo: es lo que permite
// volver a llamarla sin que la barra tape nada. El cuerpo va pegado al filo
// y el aire de la sombra queda del lado de dentro.
function maskRect(state, metrics) {
    var e = edges(metrics);
    var hot = metrics.hotEdge;
    var thickness = metrics.barThickness;
    var pad = metrics.shadowPad;

    if (state === "hidden") {
        if (e.vertical) {
            return {
                x: e.left ? 0 : metrics.surfaceWidth - hot,
                y: 0,
                width: hot,
                height: metrics.surfaceHeight,
            };
        }
        return {
            x: 0,
            y: e.top ? 0 : metrics.surfaceHeight - hot,
            width: metrics.surfaceWidth,
            height: hot,
        };
    }

    if (e.vertical) {
        return {
            x: e.left ? 0 : metrics.surfaceWidth - thickness,
            y: 0,
            width: thickness,
            height: metrics.surfaceHeight,
        };
    }
    return {
        x: pad,
        y: e.top ? 0 : metrics.surfaceHeight - thickness,
        width: metrics.surfaceWidth - 2 * pad,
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
// pasar el ratón no debe empujar las ventanas.
function exclusiveZone(barAnchored, barThickness) {
    return barAnchored ? barThickness : 0;
}
