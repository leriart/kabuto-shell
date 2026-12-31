// Atajos de edición tipo Readline para el buscador del lanzador.
//
// Lógica pura y testeable con node: recibe el texto, cursor, selección, la
// tecla (código Qt) y la máscara de modificadores (Qt.KeyboardModifier) y
// devuelve el nuevo estado o handled=false para dejar que TextInput haga lo
// suyo (Escritura, flechas normales, IME, pegar/copiar/deshacer...).

"use strict";

var CTRL = 0x04000000;
var SHIFT = 0x02000000;
var ALT = 0x08000000;
var META = 0x10000000;

var KEY = {
    A: 65, B: 66, D: 68, E: 69, F: 70, H: 72, K: 75, U: 85, W: 87,
    BACKSPACE: 0x01000003,
    DELETE: 0x01000007,
    HOME: 0x01000010,
    END: 0x01000011,
    LEFT: 0x01000012,
    RIGHT: 0x01000013
};

function clamp(value, min, max) {
    if (!isFinite(value))
        return min;
    return Math.max(min, Math.min(max, value));
}

function isSpace(ch) {
    return /\s/.test(ch);
}

function wordLeft(text, position) {
    var pos = clamp(position, 0, text.length);
    while (pos > 0 && isSpace(text.charAt(pos - 1)))
        --pos;
    while (pos > 0 && !isSpace(text.charAt(pos - 1)))
        --pos;
    return pos;
}

function wordRight(text, position) {
    var pos = clamp(position, 0, text.length);
    while (pos < text.length && !isSpace(text.charAt(pos)))
        ++pos;
    while (pos < text.length && isSpace(text.charAt(pos)))
        ++pos;
    return pos;
}

function result(text, start, end, handled) {
    var safeStart = clamp(start, 0, text.length);
    var safeEnd = clamp(end, 0, text.length);
    if (safeEnd < safeStart) {
        var swap = safeStart;
        safeStart = safeEnd;
        safeEnd = swap;
    }
    return {
        handled: handled !== false,
        text: text,
        cursorPosition: safeEnd,
        selectionStart: safeStart,
        selectionEnd: safeEnd
    };
}

function collapse(text, position) {
    var pos = clamp(position, 0, text.length);
    return {
        handled: true,
        text: text,
        cursorPosition: pos,
        selectionStart: pos,
        selectionEnd: pos
    };
}

function replaceRange(text, start, end, replacement) {
    var safeStart = clamp(Math.min(start, end), 0, text.length);
    var safeEnd = clamp(Math.max(start, end), 0, text.length);
    return {
        handled: true,
        text: text.slice(0, safeStart) + (replacement || "")
            + text.slice(safeEnd),
        cursorPosition: safeStart + (replacement ? replacement.length : 0),
        selectionStart: safeStart + (replacement ? replacement.length : 0),
        selectionEnd: safeStart + (replacement ? replacement.length : 0)
    };
}

function hasSelection(start, end) {
    return end > start;
}

function deleteBackward(text, cursor, selectionStart, selectionEnd) {
    if (hasSelection(selectionStart, selectionEnd))
        return replaceRange(text, selectionStart, selectionEnd, "");
    if (cursor <= 0)
        return collapse(text, 0);
    return replaceRange(text, cursor - 1, cursor, "");
}

function deleteForward(text, cursor, selectionStart, selectionEnd) {
    if (hasSelection(selectionStart, selectionEnd))
        return replaceRange(text, selectionStart, selectionEnd, "");
    if (cursor >= text.length)
        return collapse(text, text.length);
    return replaceRange(text, cursor, cursor + 1, "");
}

function apply(text, cursorPosition, selectionStart, selectionEnd,
               key, modifiers) {
    const source = String(text === undefined || text === null
        ? "" : text);
    const rawCursor = Number(cursorPosition);
    const cursor = clamp(
        isFinite(rawCursor) ? rawCursor : source.length,
        0, source.length);
    let selStart = clamp(Number(selectionStart), 0, source.length);
    let selEnd = clamp(Number(selectionEnd), 0, source.length);
    if (!isFinite(selStart))
        selStart = cursor;
    if (!isFinite(selEnd))
        selEnd = cursor;
    if (selEnd < selStart) {
        const swap = selStart;
        selStart = selEnd;
        selEnd = swap;
    }

    const mods = Number(modifiers) || 0;
    const ctrl = (mods & CTRL) !== 0;
    const alt = (mods & ALT) !== 0;
    const shift = (mods & SHIFT) !== 0;
    const meta = (mods & META) !== 0;
    if (meta || shift || (ctrl && alt))
        return { handled: false };
    if (alt) {
        if (key === KEY.B)
            return collapse(source, wordLeft(source, cursor));
        if (key === KEY.F)
            return collapse(source, wordRight(source, cursor));
        return { handled: false };
    }
    if (!ctrl)
        return { handled: false };

    switch (key) {
    case KEY.A:
        return collapse(source, 0);
    case KEY.E:
        return collapse(source, source.length);
    case KEY.B:
        return collapse(source, hasSelection(selStart, selEnd)
            ? selStart : cursor - 1);
    case KEY.F:
        return collapse(source, hasSelection(selStart, selEnd)
            ? selEnd : cursor + 1);
    case KEY.D:
        return deleteForward(source, cursor, selStart, selEnd);
    case KEY.H:
        return deleteBackward(source, cursor, selStart, selEnd);
    case KEY.K:
        if (hasSelection(selStart, selEnd))
            return replaceRange(source, selStart, selEnd, "");
        if (cursor >= source.length)
            return collapse(source, source.length);
        return replaceRange(source, cursor, source.length, "");
    case KEY.U:
        if (hasSelection(selStart, selEnd))
            return replaceRange(source, selStart, selEnd, "");
        if (cursor <= 0)
            return collapse(source, 0);
        return replaceRange(source, 0, cursor, "");
    case KEY.W: {
        if (hasSelection(selStart, selEnd))
            return replaceRange(source, selStart, selEnd, "");
        const start = wordLeft(source, cursor);
        return replaceRange(source, start, cursor, "");
    }
    case KEY.BACKSPACE:
        if (hasSelection(selStart, selEnd))
            return replaceRange(source, selStart, selEnd, "");
        return replaceRange(source, wordLeft(source, cursor), cursor, "");
    case KEY.DELETE:
        if (hasSelection(selStart, selEnd))
            return replaceRange(source, selStart, selEnd, "");
        return replaceRange(source, cursor, wordRight(source, cursor), "");
    case KEY.LEFT:
        return collapse(source, wordLeft(source, cursor));
    case KEY.RIGHT:
        return collapse(source, wordRight(source, cursor));
    case KEY.HOME:
        return collapse(source, 0);
    case KEY.END:
        return collapse(source, source.length);
    default:
        return { handled: false };
    }
}

if (typeof module !== "undefined" && module && module.exports) {
    module.exports = {
        KEY: KEY,
        CTRL: CTRL,
        SHIFT: SHIFT,
        ALT: ALT,
        META: META,
        wordLeft: wordLeft,
        wordRight: wordRight,
        apply: apply
    };
}
