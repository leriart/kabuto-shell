// Enfoca una ventana concreta desde el selector de ventanas abiertas del
// notch. kabuto-wm window-focus sustituye __WINDOW_ID__ por el internalId
// que publica el puente de ventanas de KWin.
//
// Si la ventana estaba minimizada se restaura y, si pertenece a otro
// escritorio, se cambia a él antes de activarla. Todas las llamadas a la API
// de KWin van protegidas para no romper el script en versiones distintas.

var windowId = "__WINDOW_ID__";

function windowList() {
    try {
        if (typeof workspace !== "undefined" && workspace) {
            if (typeof workspace.windowList === "function")
                return workspace.windowList() || [];
            if (typeof workspace.clientList === "function")
                return workspace.clientList() || [];
            if (workspace.stackingOrder && workspace.stackingOrder.length)
                return workspace.stackingOrder;
        }
    } catch (e) {}
    return [];
}

function findWindow() {
    var wanted = String(windowId || "");
    if (wanted.length === 0)
        return null;
    var list = windowList();
    for (var i = 0; i < list.length; i++) {
        var win = list[i];
        if (!win)
            continue;
        try {
            if (win.deleted === true)
                continue;
            if (String(win.internalId || "") === wanted)
                return win;
        } catch (e) {}
    }
    return null;
}

function restore(win) {
    try {
        if (win.minimized === true)
            win.minimized = false;
    } catch (e) {}
}

function switchDesktopIfNeeded(win) {
    try {
        if (!win.desktops || win.desktops.length === 0)
            return;
        var output = null;
        try { output = win.output || null; } catch (eOut) {}
        var current = null;
        if (output && typeof workspace.currentDesktopForScreen === "function") {
            try { current = workspace.currentDesktopForScreen(output); } catch (eCur) {}
        }
        if (!current) {
            try { current = workspace.currentDesktop; } catch (eDesk) {}
        }
        var currentId = current ? String(current.id || "") : "";
        for (var i = 0; i < win.desktops.length; i++) {
            var desktop = win.desktops[i];
            if (desktop && String(desktop.id || "") === currentId)
                return;
        }
        var target = win.desktops[0];
        if (output && typeof workspace.setCurrentDesktopForScreen === "function") {
            workspace.setCurrentDesktopForScreen(target, output);
            return;
        }
        try {
            workspace.currentDesktop = target;
            return;
        } catch (eSet) {}
        if (typeof workspace.setCurrentDesktop === "function")
            workspace.setCurrentDesktop(target);
    } catch (e) {}
}

function activate(win) {
    var done = false;
    try {
        workspace.activeWindow = win;
        done = true;
    } catch (e1) {}
    if (!done) {
        try {
            if (typeof workspace.activateWindow === "function") {
                workspace.activateWindow(win);
                done = true;
            }
        } catch (e2) {}
    }
    if (!done) {
        try {
            if (typeof win.activate === "function") {
                win.activate();
                done = true;
            }
        } catch (e3) {}
    }
    try {
        if (typeof workspace.raiseWindow === "function")
            workspace.raiseWindow(win);
    } catch (e4) {}
    return done;
}

var result = "none";
try {
    var target = findWindow();
    if (target) {
        restore(target);
        switchDesktopIfNeeded(target);
        result = activate(target) ? "focused" : "failed";
    }
} catch (e5) {}

try {
    console.info("KABUTO_WINDOW_FOCUS:" + JSON.stringify({
        window: String(windowId || ""),
        result: result
    }));
} catch (e6) {}
