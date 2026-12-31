// Control de la ventana activa para el notch de Kabuto Shell.
//
// kabuto-wm window-control sustituye __ACTION__ por minimize, maximize,
// close o pin y carga este script en KWin. La decisión de maximizar/restaurar
// y de fijar en todos los escritorios se toma aquí porque KWin es el único
// que conoce el estado real de la ventana.

var action = "__ACTION__";

function activeWindow() {
    try {
        if (typeof workspace === "undefined" || !workspace)
            return null;
        return workspace.activeWindow || null;
    } catch (e) {
        return null;
    }
}

function windowAlive(win) {
    if (!win)
        return false;
    try {
        if (win.deleted === true)
            return false;
    } catch (e) {
        return false;
    }
    return true;
}

function maximizeToggle(win) {
    var mode = 0;
    try {
        if (win.maximizeMode !== undefined && win.maximizeMode !== null)
            mode = Number(win.maximizeMode);
        if (!isFinite(mode))
            mode = 0;
    } catch (e) {}
    var maximized = mode === 1 || mode === 2 || mode === 3;
    if (!maximized) {
        try {
            if (win.maximized === true)
                maximized = true;
        } catch (e2) {}
    }
    var want = !maximized;
    var applied = false;
    try {
        if (typeof win.setMaximize === "function") {
            win.setMaximize(want, want);
            applied = true;
        }
    } catch (e3) {}
    if (!applied) {
        try {
            if (typeof workspace !== "undefined" && workspace
                    && typeof workspace.setMaximize === "function") {
                workspace.setMaximize(win, want, want);
                applied = true;
            }
        } catch (e4) {}
    }
    if (!applied) {
        try {
            if (typeof workspace !== "undefined" && workspace
                    && typeof workspace.slotWindowMaximize === "function"
                    && workspace.activeWindow === win) {
                workspace.slotWindowMaximize();
                applied = true;
            }
        } catch (e5) {}
    }
    return maximized ? "restore" : "maximize";
}

function minimizeWindow(win) {
    try {
        win.minimized = true;
        if (win.minimized !== false)
            return true;
    } catch (e) {}
    try {
        if (typeof win.setMinimized === "function") {
            win.setMinimized(true);
            return true;
        }
    } catch (e2) {}
    return false;
}

function closeWindow(win) {
    try {
        if (typeof win.closeWindow === "function") {
            win.closeWindow();
            return true;
        }
    } catch (e) {}
    try {
        if (typeof win.close === "function") {
            win.close();
            return true;
        }
    } catch (e2) {}
    return false;
}

function windowOnAllDesktops(win) {
    try {
        if (win.onAllDesktops !== undefined && win.onAllDesktops !== null)
            return win.onAllDesktops === true;
    } catch (e) {}
    try {
        var list = win.desktops;
        if (list && typeof list.length === "number")
            return list.length === 0;
    } catch (e2) {}
    return false;
}

function setOnAllDesktops(win, pinned) {
    var applied = false;
    try {
        win.onAllDesktops = pinned;
        if (windowOnAllDesktops(win) === pinned)
            applied = true;
    } catch (e) {}
    if (!applied) {
        try {
            if (typeof win.setOnAllDesktops === "function") {
                win.setOnAllDesktops(pinned);
                if (windowOnAllDesktops(win) === pinned)
                    applied = true;
            }
        } catch (e2) {}
    }
    if (!applied) {
        try {
            if (pinned) {
                win.desktops = [];
                applied = true;
            } else {
                var desktop = null;
                if (typeof workspace !== "undefined" && workspace)
                    desktop = workspace.currentDesktop || null;
                if (desktop) {
                    win.desktops = [desktop];
                    applied = true;
                }
            }
        } catch (e3) {}
    }
    if (!applied) {
        try {
            if (typeof workspace !== "undefined" && workspace
                    && workspace.activeWindow === win
                    && typeof workspace.slotWindowOnAllDesktops === "function") {
                workspace.slotWindowOnAllDesktops();
                applied = true;
            }
        } catch (e4) {}
    }
    return applied;
}

function toggleOnAllDesktops(win) {
    var want = !windowOnAllDesktops(win);
    if (!setOnAllDesktops(win, want))
        return "none";
    return want ? "pin" : "unpin";
}

var result = "none";
try {
    var targetWindow = activeWindow();
    if (windowAlive(targetWindow)) {
        if (action === "minimize") {
            if (minimizeWindow(targetWindow))
                result = "minimize";
        } else if (action === "maximize") {
            result = maximizeToggle(targetWindow);
        } else if (action === "close") {
            if (closeWindow(targetWindow))
                result = "close";
        } else if (action === "pin" || action === "desktop-pin"
                || action === "pin-desktop") {
            result = toggleOnAllDesktops(targetWindow);
        }
    }
} catch (e6) {}

try {
    console.info("KABUTO_WINDOW_CONTROL:" + JSON.stringify({
        action: action,
        result: result
    }));
} catch (e7) {}
