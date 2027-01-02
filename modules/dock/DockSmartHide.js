// Estados del dock inteligente.
//
// El dock está oculto por defecto y sale al acercar el puntero al borde donde
// vive (inferior, superior, izquierda o derecha); se puede usar encima de
// cualquier ventana y se retira al dejarlo. El modo anclado se elige en
// Configs de Kabuto Shell: visible y reservando su franja, como el dock de
// siempre. Los lados izquierdo y derecho lo convierten en una columna.
//
// Aquí sólo vive el cálculo: qué estado corresponde a cada situación, dónde
// queda la zona clicable y cuánto espacio reserva el dock. Sin QML, para que
// se pueda comprobar con node.
//
// Las coordenadas son las de la ventana del dock: a lo ancho ocupa toda la
// pantalla cuando está arriba/abajo, y a lo alto cuando está en un lado.

function stateFor(dockPinned, pointerOnDock) {
    if (dockPinned) {
        return "anchored";
    }
    return pointerOnDock ? "revealed" : "hidden";
}

// Modo inteligente: anclado sigue fijo; si no, se revela al pasar el ratón,
// se oculta cuando una ventana se acerca a su zona y se queda visible en un
// escritorio sin ventanas cercanas (modo "dodge windows").
// En pantalla completa ni el dock anclado se queda fijo: se comporta como
// dinámico (oculto en reposo, revelado al tocar el filo) para no tapar el
// juego o el vídeo y no reservar su franja sobre la ventana a plena pantalla.
function smartStateFor(dockPinned, pointerOnDock, nearWindow, fullscreen) {
    if (dockPinned && !fullscreen) {
        return "anchored";
    }
    if (pointerOnDock) {
        return "revealed";
    }
    if (fullscreen) {
        return "hidden";
    }
    return nearWindow ? "hidden" : "revealed";
}

// Rectángulo visible del dock en coordenadas de la pantalla, centrado a lo
// largo del borde donde vive.
function bodyRect(metrics) {
    var e = edges(metrics);
    var screenWidth = Number(metrics.screenWidth) || Number(metrics.surfaceWidth) || 0;
    var screenHeight = Number(metrics.screenHeight) || Number(metrics.surfaceHeight) || 0;
    var thickness = Number(metrics.dockThickness) || 0;
    var length = metrics.fullLength === true
        ? (e.vertical ? screenHeight : screenWidth)
        : (Number(metrics.dockLength) || 0);

    if (e.vertical) {
        var y = Math.round((screenHeight - length) / 2);
        return {
            x: e.left ? 0 : screenWidth - thickness,
            y: y,
            width: thickness,
            height: length,
        };
    }
    var x = Math.round((screenWidth - length) / 2);
    return {
        x: x,
        y: e.top ? 0 : screenHeight - thickness,
        width: length,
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
// comparar: mejor dejar el dock visible que ocultarlo a ciegas.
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

// El puente KWin publica la geometría en coordenadas del compositor, pero el
// dock vive en coordenadas QML divididas por QT_SCALE_FACTOR (QScreen::size).
// Se pasa la ventana a las mismas unidades antes de compararla con bodyRect.
function coordinateScale(metrics, win) {
    // El puente publica el tamaño de la salida en las mismas unidades que la
    // geometría de la ventana. Su cociente con el ancho lógico de QScreen es
    // la escala real, aunque el escalado de KDE y QT_SCALE_FACTOR difieran.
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
// rectángulo visible del dock. El borde exacto cuenta como contacto.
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
    var position = metrics.position || "bottom";
    var vertical = position === "left" || position === "right";
    return {
        position: position,
        vertical: vertical,
        left: position === "left",
        right: position === "right",
        top: position === "top",
        bottom: position === "bottom",
    };
}

// Posición del dock a lo largo de su eje: centrado en la pantalla.
function alongOffset(metrics) {
    var axis = edges(metrics).vertical ? metrics.surfaceHeight : metrics.surfaceWidth;
    return Math.round((axis - metrics.dockLength) / 2);
}

// Rectángulo de la parte visible del dock (cuerpo o franja sensible),
// relativo a la ventana. El cuerpo se pega al filo y el aire de la sombra
// queda del lado de dentro.
function maskRect(state, metrics) {
    var e = edges(metrics);
    var along = alongOffset(metrics);
    var length = metrics.dockLength;
    var thickness = metrics.dockThickness;
    var hot = metrics.hotEdge;

    if (state === "hidden") {
        if (e.vertical) {
            return {
                x: e.left ? 0 : metrics.surfaceWidth - hot,
                y: along,
                width: hot,
                height: length,
            };
        }
        return {
            x: along,
            y: e.top ? 0 : metrics.surfaceHeight - hot,
            width: length,
            height: hot,
        };
    }

    if (e.vertical) {
        return {
            x: e.left ? 0 : metrics.surfaceWidth - thickness,
            y: along,
            width: thickness,
            height: length,
        };
    }
    return {
        x: along,
        y: e.top ? 0 : metrics.shadowPad,
        width: length,
        height: thickness,
    };
}

// Distancia que recorre el dock para salirse de la pantalla (la misma en los
// cuatro bordes: atraviesa su grosor más el aire de la sombra).
function dockOffset(state, metrics) {
    return state === "hidden"
        ? metrics.dockThickness + metrics.shadowPad
        : 0;
}

// Franja que el compositor le reserva: sólo cuando el dock está anclado.
// La QML mide en unidades divididas por QT_SCALE_FACTOR y el compositor en
// píxeles nativos (ver coordinateScale): la reserva se multiplica por la
// escala para que la ventana no quede tapada por el dock.
function exclusiveZone(dockPinned, metrics) {
    if (!dockPinned)
        return 0;
    var thickness = Number(metrics.dockThickness) || 0;
    var gap = Number(metrics.bottomGap) || 0;
    return Math.round((thickness + gap) * coordinateScale(metrics));
}
