// Ajuste del dock al monitor: tamaño elegido por el usuario + auto-fit.
//
// El dock nunca debe salirse de la pantalla aunque se acumulen apps abiertas
// o ancladas. `visualScale` aplica el tamaño pedido (80–120 %, igual que el
// deslizador de Barra y dock) y lo reduce solo si el contenido no cabe en el
// largo disponible.

"use strict";

function normalizeScale(value) {
    var scale = Number(value);
    if (!isFinite(scale) || scale < 0.8 || scale > 1.2)
        return 1.0;
    return scale;
}

function availableLength(screenWidth, screenHeight, vertical, shadowPad) {
    var total = Number(vertical ? screenHeight : screenWidth);
    if (!isFinite(total) || total <= 0)
        total = vertical ? 1080 : 1920;
    var pad = Number(shadowPad);
    if (!isFinite(pad) || pad < 0)
        pad = 12;
    return Math.max(180, total - 2 * pad - 24);
}

function fitScale(naturalLength, available, userScale) {
    var length = Number(naturalLength);
    if (!isFinite(length) || length <= 0)
        return 1.0;
    var wanted = normalizeScale(userScale);
    var room = Number(available);
    if (!isFinite(room) || room <= 0)
        return wanted;
    return Math.min(1.0, room / (length * wanted));
}

function visualScale(naturalLength, available, userScale) {
    return normalizeScale(userScale) * fitScale(naturalLength, available, userScale);
}

function targetLength(naturalLength, available, userScale, minimum) {
    var length = Number(naturalLength);
    if (!isFinite(length) || length <= 0)
        return Math.max(0, Number(minimum) || 0);
    var room = Number(available);
    var scaled = length * visualScale(length, room, userScale);
    var base = Math.max(Number(minimum) || 0, scaled);
    if (isFinite(room) && room > 0)
        base = Math.min(room, base);
    return Math.max(1, Math.round(base));
}

// Posición vertical del dock en columna. De plegado se centra en el monitor;
// al desplegar la tarjeta de música crece hacia abajo, así que si el alto
// extendido ya no cabe se desplaza lo justo hacia arriba para no recortarse
// contra el borde inferior.
function clampVertical(centered, monitorHeight, dockLength) {
    var height = Number(monitorHeight);
    if (!isFinite(height) || height <= 0)
        return 0;
    var length = Number(dockLength);
    if (!isFinite(length) || length < 0)
        length = 0;
    var start = Number(centered);
    if (!isFinite(start))
        start = 0;
    var maxY = Math.max(0, height - length);
    return Math.max(0, Math.min(Math.round(start), maxY));
}

function verticalPosition(monitorHeight, collapsedLength, dockLength) {
    var height = Number(monitorHeight);
    if (!isFinite(height) || height <= 0)
        return 0;
    var collapsed = Number(collapsedLength);
    if (!isFinite(collapsed) || collapsed < 0)
        collapsed = 0;
    var centered = Math.round((height - collapsed) / 2);
    return clampVertical(centered, height, dockLength);
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        normalizeScale: normalizeScale,
        availableLength: availableLength,
        fitScale: fitScale,
        visualScale: visualScale,
        targetLength: targetLength,
        clampVertical: clampVertical,
        verticalPosition: verticalPosition
    };
}
