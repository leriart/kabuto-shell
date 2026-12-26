// Cambia de escritorio virtual desde kabuto-wm workspace-switch.
//
// kabuto-wm sustituye __INDEX__ (posición 1-based) y __OUTPUT__ (nombre de
// la pantalla que hizo la petición; vacío = pantalla activa). En KWin 6.7
// cada pantalla puede tener su propio escritorio actual, así que se usa
// setCurrentDesktopForScreen cuando se conoce la salida; si no, se recurre
// al escritorio global.

var targetIndex = __INDEX__;
var outputName = "__OUTPUT__";

function desktopList() {
    try {
        if (typeof workspace !== "undefined" && workspace && workspace.desktops)
            return workspace.desktops;
    } catch (e) {}
    return [];
}

function outputByName(name) {
    var wanted = String(name || "");
    if (wanted.length === 0)
        return null;
    try {
        var screens = workspace.screens || [];
        for (var i = 0; i < screens.length; i++) {
            var screen = screens[i];
            if (screen && String(screen.name || "") === wanted)
                return screen;
        }
    } catch (e) {}
    return null;
}

var result = "none";
try {
    var list = desktopList();
    var index = Number(targetIndex);
    if (isFinite(index) && index >= 1 && index <= list.length) {
        var desktop = list[Math.round(index) - 1];
        var output = outputByName(outputName);
        if (output && typeof workspace.setCurrentDesktopForScreen === "function") {
            workspace.setCurrentDesktopForScreen(desktop, output);
            result = "per-screen";
        } else {
            try {
                workspace.currentDesktop = desktop;
                result = "global";
            } catch (e1) {
                if (typeof workspace.setCurrentDesktopForScreen === "function") {
                    var active = null;
                    try { active = workspace.activeScreen; } catch (e2) {}
                    if (active) {
                        workspace.setCurrentDesktopForScreen(desktop, active);
                        result = "active";
                    }
                }
            }
        }
    }
} catch (e3) {}

try {
    console.info("KABUTO_WORKSPACE_SWITCH:" + JSON.stringify({
        index: Number(targetIndex) || 0,
        output: String(outputName || ""),
        result: result
    }));
} catch (e4) {}
