// Acción de ventana para el dock: enfoca, minimiza o restaura la ventana de
// una app, o cierra todas sus ventanas.
//
// Quickshell sustituye los marcadores antes de cargarlo en KWin:
//   __TARGET__  appIds candidatos de la app pulsada, separados por "|"
//   __ACTIVE__  appId que la shell cree que está enfocada (puede ir vacío)
//   __MODE__    "activate" (por defecto) o "close"
//
// La decisión se toma aquí, y no en el QML, porque KWin es el único sitio donde
// se sabe si una ventana está minimizada: KWin 6.7.4 no implementa
// ext-foreign-toplevel-management y Quickshell no ve ese estado.
//
// Reglas:
//   - hay una ventana minimizada  -> se restaura y se enfoca
//   - la app está enfocada        -> se minimiza
//   - la app no está enfocada     -> se enfoca (comportamiento de siempre)

function appIdFor(window) {
    return window.desktopFileName || window.resourceClass || window.resourceName || "";
}

function normalizeId(id) {
    return String(id || "").toLowerCase().replace(/\.desktop$/, "");
}

function compactId(value) {
    return String(value || "").trim().toLowerCase().replace(/[^a-z0-9]/g, "");
}

function lastSegment(value) {
    const raw = String(value || "").trim();
    if (raw.length === 0)
        return "";
    const parts = raw.split(".");
    return parts[parts.length - 1];
}

function bounded(value, key, atStart) {
    const raw = String(value || "").toLowerCase();
    if (raw.length === 0 || key.length === 0)
        return false;
    const index = atStart ? raw.indexOf(key) : raw.lastIndexOf(key);
    if (index === -1)
        return false;
    const boundaryIndex = atStart ? key.length : raw.length - key.length;
    if (boundaryIndex === 0 || boundaryIndex === raw.length)
        return true;
    const char = atStart
        ? raw.charAt(boundaryIndex) : raw.charAt(boundaryIndex - 1);
    return /[._-]/.test(char);
}

// Mismo criterio laxo que DockEntries.matchesAppId: dominios, separadores y
// StartupWMClass distintos no impiden encontrar la ventana real de la app.
function idMatches(candidate, appId) {
    const left = normalizeId(candidate);
    const right = normalizeId(appId);
    if (!left || !right)
        return false;
    if (left === right)
        return true;
    const a = compactId(left);
    const b = compactId(right);
    const tailA = compactId(lastSegment(left));
    const tailB = compactId(lastSegment(right));
    if (a && (a === b || a === tailB || b === tailA))
        return true;
    if (a.length >= 5 && (bounded(right, a, true)
            || bounded(right, a, false)))
        return true;
    if (b.length >= 5 && (bounded(left, b, true)
            || bounded(left, b, false)))
        return true;
    return false;
}

function candidatesOf(target) {
    const ids = [];
    const parts = String(target || "").split("|");
    for (let i = 0; i < parts.length; ++i) {
        const id = normalizeId(parts[i]);
        if (id && ids.indexOf(id) === -1)
            ids.push(id);
    }
    return ids;
}

function matchesTargets(appId, wanted) {
    for (let i = 0; i < wanted.length; ++i) {
        if (idMatches(wanted[i], appId))
            return true;
    }
    return false;
}

function windowsOf(targets) {
    const wanted = candidatesOf(targets);
    return workspace.windowList().filter(function(window) {
        return window && !window.deleted && window.normalWindow
            && !window.skipTaskbar
            && matchesTargets(appIdFor(window), wanted);
    });
}

function isFromApp(window, targets) {
    if (!window)
        return false;
    return matchesTargets(appIdFor(window), candidatesOf(targets));
}

function restore(window) {
    window.minimized = false;
    workspace.activeWindow = window;
}

function minimize(window) {
    window.minimized = true;
}

function focus(window) {
    workspace.activeWindow = window;
}

function closeWindow(window) {
    try {
        if (typeof window.closeWindow === "function") {
            window.closeWindow();
            return true;
        }
    } catch (e) {}
    try {
        if (typeof window.close === "function") {
            window.close();
            return true;
        }
    } catch (e2) {}
    return false;
}

function closeApp(targets) {
    const windows = windowsOf(targets);
    let closed = 0;
    for (let i = 0; i < windows.length; ++i) {
        if (closeWindow(windows[i]))
            closed++;
    }
    return closed > 0 ? "close" : "none";
}

function windowIsOnCurrentDesktop(window) {
    try {
        if (!window)
            return true;
        if (window.onAllDesktops === true)
            return true;
        const desktops = window.desktops;
        if (desktops && typeof desktops.length === "number") {
            if (desktops.length === 0)
                return true;
            let output = null;
            try { output = window.output || null; } catch (eOut) {}
            let current = null;
            try {
                if (output && workspace
                        && typeof workspace.currentDesktopForScreen
                            === "function")
                    current = workspace.currentDesktopForScreen(output);
            } catch (ePer) {}
            if (!current && workspace && workspace.currentDesktop)
                current = workspace.currentDesktop;
            if (!current)
                return true;
            const currentId = String(current.id !== undefined
                ? current.id : current);
            for (let i = 0; i < desktops.length; ++i) {
                const desk = desktops[i];
                const id = String(desk && desk.id !== undefined
                    ? desk.id : desk);
                if (id === currentId)
                    return true;
            }
            return false;
        }
    } catch (e) {}
    return true;
}

function applyAction(targets, activeHint) {
    const windows = windowsOf(targets);
    if (windows.length === 0)
        return "none";

    // Una ventana minimizada manda: el usuario la escondió y la quiere de
    // vuelta. Se restaura la última minimizada y se enfoca.
    const minimized = windows.filter(function(window) {
        return window.minimized === true;
    });
    if (minimized.length > 0) {
        restore(minimized[minimized.length - 1]);
        return "restore";
    }

    const activeWindow = workspace.activeWindow;
    const activeIsTarget = isFromApp(activeWindow, targets);
    // La pista de la shell cubre el caso en que el clic robó el foco: sin ella
    // no se podría distinguir "enfocar" de "minimizar". Si la app no está en
    // el escritorio actual, el clic debe cambiarse a su escritorio y enfocar,
    // nunca minimizar una ventana que el usuario no está viendo.
    const hintIsTarget = !!activeHint
        && matchesTargets(activeHint, candidatesOf(targets));
    const focusedWindow = activeIsTarget
        ? activeWindow : windows[windows.length - 1];
    if ((activeIsTarget || hintIsTarget)
            && windowIsOnCurrentDesktop(focusedWindow)) {
        minimize(focusedWindow);
        return "minimize";
    }

    focus(focusedWindow);
    return "focus";
}

const target = "__TARGET__";
const activeHint = "__ACTIVE__";
const mode = "__MODE__";

const action = mode === "close"
    ? closeApp(target)
    : applyAction(target, activeHint);
console.info("KABUTO_WINDOW_ACTION:" + JSON.stringify({
    target: target,
    mode: mode,
    action: action
}));
