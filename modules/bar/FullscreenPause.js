// Detección pura de ventanas a pantalla completa por salida.
//
// La usan la pausa de fondos animados y el visualizador de audio: cuando una
// ventana a pantalla completa visible cubre un monitor, se congela su vídeo,
// GIF, Ken Burns y visualizador sin destruir la superficie. Igual que en
// BarSmartHide/DockSmartHide, una ventana minimizada, oculta o sin salida
// válida nunca pausa a ciegas; el nombre de salida se normaliza (minúsculas,
// sin espacios) para tolerar diferencias entre KWin y QML.
"use strict";

function normalizeOutputName(value) {
    if (value === undefined || value === null)
        return "";
    return String(value).trim().toLowerCase();
}

function coversOutput(row, screenName) {
    if (!row || row.fullScreen !== true)
        return false;
    if (row.minimized === true || row.visible === false
            || row.hidden === true || row.onCurrentDesktop === false
            || row.deleted === true || row.dialog === true
            || row.transient === true)
        return false;
    const output = normalizeOutputName(row.output);
    const target = normalizeOutputName(screenName);
    return output.length > 0 && target.length > 0 && output === target;
}

function isFullscreenOn(windows, screenName) {
    if (!Array.isArray(windows))
        return false;
    for (let i = 0; i < windows.length; ++i) {
        if (coversOutput(windows[i], screenName))
            return true;
    }
    return false;
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        normalizeOutputName: normalizeOutputName,
        coversOutput: coversOutput,
        isFullscreenOn: isFullscreenOn
    };
}
