// Puente escritorios KWin → Kabuto Shell (kabuto-desktops-daemon).
// Empuja {current, desktops:[{pos,id,name}], occupied:[ids],
// active:{caption, class, uuid}} en cada cambio.
var pendingDesktopByScreen = {};

// Las ventanas internas de KWin (QMenu, QToolTip de botones de decoración...)
// se presentan como ventanas normales pero tienen pid -1; se excluyen del
// estado que consume la shell para no contarlas como apps.
function isKWinInternalWindow(win) {
    if (!win)
        return false;
    try {
        var pid = Number(win.pid);
        if (isFinite(pid) && pid < 0)
            return true;
    } catch (e) {}
    return false;
}

// Todos los pushes posteriores al arranque pasan por UN único temporizador
// trailing de 70 ms: cualquier ráfaga de señales (activar/cerrar ventana,
// geometría en movimiento, cambio de escritorio) colapsa en una sola
// llamada a callDBus, 70 ms tras el último aviso. El settle de
// currentDesktopChanged queda absorbido: 70 ms es justo lo que KWin tarda
// en confirmar currentDesktopForScreen, sin push inmediato duplicado.
var pushTimer = null;
var pushPending = false;

function ensurePushTimer() {
    if (pushTimer)
        return pushTimer;
    try {
        pushTimer = new QTimer();
        pushTimer.interval = 70;
        pushTimer.singleShot = false;
        pushTimer.timeout.connect(function () {
            if (pushPending) {
                pushPending = false;
                push();
            }
            if (!pushPending && pushTimer) {
                try { pushTimer.stop(); } catch (e) {}
            }
        });
    } catch (e) {
        pushTimer = null;
    }
    return pushTimer;
}

function schedulePush() {
    pushPending = true;
    if (!ensurePushTimer()) {
        // Sin QTimer no hay coalescencia posible: se empuja ya, una vez.
        pushPending = false;
        push();
        return;
    }
    try { pushTimer.start(); } catch (e) {
        pushPending = false;
        push();
    }
}

// Compatibilidad: la geometría sigue entrando por este nombre.
function scheduleGeometryPush() {
    schedulePush();
}

function onDesktopChanged(previous, current, screen) {
    try {
        var screenName = screen ? String(screen.name || "") : "";
        var desktopId = deskId(current);
        if (screenName && desktopId) {
            pendingDesktopByScreen[screenName] = desktopId;
        }
    } catch (e) {}
    schedulePush();
}

function deskId(d) {
    try { return d ? String(d.id) : ""; } catch (e) { return ""; }
}

function currentDesktopFor(window) {
    try {
        if (window && window.output) {
            var perScreen = workspace.currentDesktopForScreen(window.output);
            if (perScreen) {
                return deskId(perScreen);
            }
        }
    } catch (e) {}
    try {
        return deskId(workspace.currentDesktop);
    } catch (e2) {
        return "";
    }
}

function windowVisibleOnCurrentDesktop(c) {
    try {
        if (c.onAllDesktops) {
            return true;
        }
        var current = currentDesktopFor(c);
        if (!current) {
            return true;
        }
        var ids = deskIds(c);
        if (!ids.length) {
            return true;
        }
        return ids.indexOf(current) !== -1;
    } catch (e) {
        return true;
    }
}

// Rectángulo de la ventana en coordenadas locales de su pantalla. KWin da
// frameGeometry en coordenadas globales del escritorio virtual; se le resta
// el origen del output para que QML lo compare con el tamaño de su monitor.
function windowGeometry(c) {
    var geom = null;
    try { geom = c.frameGeometry; } catch (e) {}
    if (!geom) {
        try { geom = c.geometry; } catch (e2) {}
    }
    if (!geom) {
        return null;
    }
    var ox = 0;
    var oy = 0;
    try {
        var out = c.output;
        if (out && out.geometry) {
            ox = Number(out.geometry.x) || 0;
            oy = Number(out.geometry.y) || 0;
        }
    } catch (e3) {}
    var x = Number(geom.x);
    var y = Number(geom.y);
    var width = Number(geom.width);
    var height = Number(geom.height);
    if (!isFinite(x) || !isFinite(y) || !isFinite(width) || !isFinite(height)) {
        return null;
    }
    return {
        x: Math.round(x - ox),
        y: Math.round(y - oy),
        width: Math.round(width),
        height: Math.round(height)
    };
}

function windowAppIds() {
    var ids = [];
    var list = windowList();
    for (var j = 0; j < list.length; j++) {
        var c = list[j];
        try {
            if (!c || c.deleted || !c.normalWindow || c.skipTaskbar
                    || isKWinInternalWindow(c)) { continue; }
        } catch (e) { continue; }
        var appId = String(c.desktopFileName || c.resourceClass || c.resourceName || "");
        if (appId) { ids.push(appId); }
    }
    return ids;
}

// Si una superficie de la propia shell (barra, dock o menú) llega a ser la
// ventana activa de KWin, se conserva la última app normal enfocada para que
// el notch y el chip de ventana activa sigan teniendo un destino válido.
var lastActiveNormalUuid = "";

function activeIdentity(win) {
    var ident = { caption: "", class: "", uuid: "" };
    if (!win)
        return ident;
    try { ident.caption = String(win.caption || ""); } catch (eCaption) {}
    try {
        ident.class = String(win.desktopFileName || win.resourceClass
            || win.resourceName || "");
    } catch (eClass) {}
    try { ident.uuid = String(win.internalId || ""); } catch (eUuid) {}
    return ident;
}

function isShellIdentity(ident) {
    var value = String((ident && ident.class) || "")
        .trim().toLowerCase().replace(/\.desktop$/, "");
    if (!value)
        return false;
    if (value.indexOf("quickshell") !== -1)
        return true;
    return value === "qs" || value === "kani" || value === "qs-rs"
        || value === "qsrs" || value === "kani-shell"
        || value === "kabuto-shell";
}

function isNormalWindow(win) {
    try {
        return !!(win && !win.deleted && win.normalWindow
            && !win.skipTaskbar && !win.desktopWindow && !win.dock
            && !isKWinInternalWindow(win));
    } catch (e) {
        return false;
    }
}

function rememberActiveNormal(win) {
    if (!isNormalWindow(win))
        return;
    var ident = activeIdentity(win);
    if (!ident.uuid || isShellIdentity(ident))
        return;
    lastActiveNormalUuid = ident.uuid;
}

function activeWindowForShell() {
    var aw = null;
    try { aw = workspace.activeWindow; } catch (e0) {}
    if (aw) {
        var ident = activeIdentity(aw);
        if (!isShellIdentity(ident)) {
            rememberActiveNormal(aw);
            return aw;
        }
    }
    // La ventana activa es la propia shell (o no hay): se devuelve la última
    // app normal enfocada si sigue viva. El escritorio (plasmashell) no usa
    // este respaldo para que el notch se oculte con el escritorio enfocado.
    if (lastActiveNormalUuid) {
        var list = windowList();
        for (var i = 0; i < list.length; i++) {
            var c = list[i];
            try {
                if (isNormalWindow(c)
                        && String(c.internalId || "") === lastActiveNormalUuid)
                    return c;
            } catch (eLookup) {}
        }
        lastActiveNormalUuid = "";
    }
    return aw;
}

// Filas que consume kabuto-wm windows: appId, título, rectángulo local,
// salida, estado minimizado y si está en el escritorio actual de su pantalla.
function windowRecords() {
    var records = [];
    var list = windowList();
    var active = activeWindowForShell();
    var activeUuid = "";
    try {
        activeUuid = active ? String(active.internalId || "") : "";
    } catch (eUuid) {}
    for (var j = 0; j < list.length; j++) {
        var c = list[j];
        try {
            if (!c || c.deleted || !c.normalWindow || c.skipTaskbar
                    || c.desktopWindow || c.dock
                    || isKWinInternalWindow(c)) { continue; }
        } catch (e) { continue; }
        var appId = "";
        try {
            appId = String(c.desktopFileName || c.resourceClass || c.resourceName || "");
        } catch (e2) {}
        if (!appId) { continue; }
        var geom = windowGeometry(c);
        if (!geom) {
            geom = { x: 0, y: 0, width: 0, height: 0 };
        }
        var outputName = "";
        try { outputName = c.output ? String(c.output.name || "") : ""; } catch (e3) {}
        var outputWidth = 0;
        var outputHeight = 0;
        try {
            var outGeom = c.output && c.output.geometry;
            if (outGeom) {
                outputWidth = Math.round(Number(outGeom.width) || 0);
                outputHeight = Math.round(Number(outGeom.height) || 0);
            }
        } catch (eOutGeom) {}
        var minimized = false;
        try { minimized = c.minimized === true; } catch (e4) {}
        var hidden = false;
        try { hidden = c.hidden === true; } catch (eHidden) {}
        var dialog = false;
        try { dialog = c.dialog === true; } catch (eDialog) {}
        var transient = false;
        try { transient = c.transient === true; } catch (eTransient) {}
        var onCurrentDesktop = windowVisibleOnCurrentDesktop(c);
        var maximized = false;
        try {
            maximized = c.maximizeMode === 3 || c.maximizeMode === 1
                || c.maximizeMode === 2 || c.maximized === true;
        } catch (e6) {}
        var fullScreen = false;
        try { fullScreen = c.fullScreen === true; } catch (e7) {}
        var onAllDesktops = false;
        try {
            onAllDesktops = c.onAllDesktops === true;
            if (!onAllDesktops) {
                var clientDesktops = c.desktops;
                if (clientDesktops && typeof clientDesktops.length === "number"
                        && clientDesktops.length === 0)
                    onAllDesktops = true;
            }
        } catch (e9) {}
        var title = "";
        try { title = String(c.caption || ""); } catch (e5) {}
        var uuid = "";
        try { uuid = String(c.internalId || ""); } catch (e8) {}
        var isActive = active === c;
        if (!isActive && activeUuid.length > 0 && uuid.length > 0
                && uuid === activeUuid)
            isActive = true;
        records.push({
            class: appId,
            appId: appId,
            uuid: uuid,
            title: title,
            x: geom.x,
            y: geom.y,
            width: geom.width,
            height: geom.height,
            output: outputName,
            outputWidth: outputWidth,
            outputHeight: outputHeight,
            minimized: minimized,
            hidden: hidden,
            dialog: dialog,
            transient: transient,
            maximized: maximized,
            fullScreen: fullScreen,
            onAllDesktops: onAllDesktops,
            onCurrentDesktop: onCurrentDesktop,
            visible: onCurrentDesktop,
            active: isActive
        });
    }
    return records;
}

function push() {
    try {
        var list = [];
        var ds = workspace.desktops || [];
        for (var i = 0; i < ds.length; i++) {
            list.push({ pos: i, id: deskId(ds[i]), name: String(ds[i].name || ("Escritorio " + (i + 1))) });
        }
        var occ = [];
        var occByOutput = {};
        var screens = [];
        try {
            screens = workspace.screens || [];
            for (var s = 0; s < screens.length; s++) {
                var screenName0 = String(screens[s].name || "");
                if (screenName0) { occByOutput[screenName0] = []; }
            }
        } catch (e0) {}
        var clients = windowList();
        for (var j = 0; j < clients.length; j++) {
            var c = clients[j];
            try {
                if (!c || c.skipTaskbar || c.skipPager || c.desktopWindow
                        || c.dock || isKWinInternalWindow(c)) { continue; }
            } catch (e) { continue; }
            var ids = deskIds(c);
            try {
                if (c.onAllDesktops) {
                    ids = [];
                    for (var d = 0; d < ds.length; d++) { ids.push(deskId(ds[d])); }
                }
            } catch (eAll) {}
            var outName = "";
            try { outName = c.output ? String(c.output.name || "") : ""; } catch (eOut) {}
            if (outName && !occByOutput[outName]) { occByOutput[outName] = []; }
            for (var m = 0; m < ids.length; m++) {
                if (occ.indexOf(ids[m]) === -1) { occ.push(ids[m]); }
                if (outName && occByOutput[outName].indexOf(ids[m]) === -1) {
                    occByOutput[outName].push(ids[m]);
                }
            }
        }
        var cur = "";
        try { cur = deskId(workspace.currentDesktop); } catch (e) {}
        var perOutput = {};
        try {
            var screens = workspace.screens || [];
            for (var s = 0; s < screens.length; s++) {
                var screen = screens[s];
                var screenName = String(screen.name || "");
                if (screenName) {
                    perOutput[screenName] = deskId(workspace.currentDesktopForScreen(screen));
                }
            }
        } catch (e3) {}
        try {
            for (var pendingScreen in pendingDesktopByScreen) {
                if (Object.prototype.hasOwnProperty.call(pendingDesktopByScreen, pendingScreen)) {
                    var pendingId = pendingDesktopByScreen[pendingScreen];
                    if (perOutput[pendingScreen] === pendingId) {
                        // KWin ya confirmó el cambio; dejamos de forzarlo.
                        delete pendingDesktopByScreen[pendingScreen];
                    } else {
                        // KWin todavía reporta el anterior: mantenemos el nuevo.
                        perOutput[pendingScreen] = pendingId;
                    }
                }
            }
        } catch (ePending) {}
        var focusedScreen = "";
        try {
            var awScreen = workspace.activeWindow && workspace.activeWindow.output;
            if (awScreen) { focusedScreen = String(awScreen.name || ""); }
        } catch (e4) {}
        if (!focusedScreen) {
            try { focusedScreen = String(workspace.activeScreen.name || ""); } catch (e5) {}
        }
        var act = { caption: "", class: "", uuid: "" };
        try {
            var aw = activeWindowForShell();
            if (aw) {
                var actIdent = activeIdentity(aw);
                act.caption = actIdent.caption;
                act.class = actIdent.class;
                act.uuid = actIdent.uuid;
            }
        } catch (e) {}
        callDBus("org.kabuto.Desktops", "/Desktops", "org.kabuto.Desktops",
            "PushState", JSON.stringify({ current: cur, desktops: list, occupied: occ, active: act,
                                          windows: windowRecords(),
                                          perOutput: perOutput, focusedScreen: focusedScreen,
                                          occupiedPerOutput: occByOutput,
                                          updatedAt: Date.now() }));
    } catch (e) { /* demonio aún no corre; reintentará en el próximo cambio */ }
}

function windowList() {
    try {
        if (workspace.stackingOrder && workspace.stackingOrder.length) { return workspace.stackingOrder; }
    } catch (e) {}
    try {
        if (workspace.clientList) { return workspace.clientList(); }
    } catch (e) {}
    return [];
}

function deskIds(c) {
    var out = [];
    try {
        var arr = c.desktops;
        if (arr && arr.length) {
            for (var i = 0; i < arr.length; i++) {
                var id = deskId(arr[i]);
                if (id && out.indexOf(id) === -1) { out.push(id); }
            }
            if (out.length) { return out; }
        }
    } catch (e) {}
    try {
        var single = deskId(c.desktop);
        if (single) { out.push(single); }
    } catch (e) {}
    return out;
}

function watchClient(c) {
    // Plasma 6 avisa con desktopsChanged, también al fijar en todos los
    // escritorios; desktopChanged queda para versiones anteriores.
    try {
        if (c.desktopsChanged && c.desktopsChanged.connect) { c.desktopsChanged.connect(schedulePush); }
    } catch (e) {}
    try {
        if (c.desktopChanged && c.desktopChanged.connect) { c.desktopChanged.connect(schedulePush); }
    } catch (e) {}
    try {
        if (c.skipTaskbarChanged && c.skipTaskbarChanged.connect) { c.skipTaskbarChanged.connect(schedulePush); }
    } catch (e) {}
    try {
        if (c.outputChanged && c.outputChanged.connect) { c.outputChanged.connect(schedulePush); }
    } catch (e) {}
    try {
        if (c.onAllDesktopsChanged && c.onAllDesktopsChanged.connect) { c.onAllDesktopsChanged.connect(schedulePush); }
    } catch (e) {}
    try {
        if (c.captionChanged && c.captionChanged.connect) {
            c.captionChanged.connect(function () {
                try { if (workspace.activeWindow === c) { schedulePush(); } } catch (e) {}
            });
        }
    } catch (e) {}
    // Movimiento/redimensionado: la barra y el dock leen la geometría para
    // apartarse cuando una ventana se acerca a su borde.
    onConnect(c, "frameGeometryChanged", scheduleGeometryPush);
    onConnect(c, "geometryChanged", scheduleGeometryPush);
    onConnect(c, "moveResizedChanged", scheduleGeometryPush);
    onConnect(c, "minimizedChanged", schedulePush);
    onConnect(c, "maximizedChanged", schedulePush);
    onConnect(c, "fullScreenChanged", schedulePush);
    onConnect(c, "activeChanged", function () {
        try { if (c.active === true) { rememberActiveNormal(c); } } catch (e) {}
        schedulePush();
    });
    onConnect(c, "hiddenChanged", function () {
        schedulePush();
        raiseInputMethodWindows();
    });
    onConnect(c, "windowShown", function () {
        schedulePush();
        raiseInputMethodWindows();
    });
}

function onConnect(obj, name, fn) {
    try {
        if (obj && obj[name] && obj[name].connect) { obj[name].connect(fn); return true; }
    } catch (e) {}
    return false;
}

// ── Teclado virtual por encima de los overlays ────────────────────────────
// KWin pone InputPanelV1Window (plasma-keyboard/Maliit) en OverlayLayer, la
// misma capa que barra, dock y notch (AppMenu/SecondMenu viven en Top). El
// orden dentro de una capa depende del apilado: si la barra/dock/notch se
// mapeó después, tapa el teclado. Se eleva la ventana inputMethod mientras
// esté visible para que el teclado quede siempre encima.
var raisingInputMethod = false;

function isVisibleInputMethod(win) {
    try {
        return !!(win && !win.deleted && win.inputMethod === true
            && win.hidden !== true);
    } catch (e) {
        return false;
    }
}

function raiseInputMethodWindows() {
    if (raisingInputMethod)
        return;
    var list = windowList();
    if (!list || list.length === 0)
        return;
    if (isVisibleInputMethod(list[list.length - 1]))
        return;
    var inputs = [];
    for (var i = 0; i < list.length; ++i) {
        if (isVisibleInputMethod(list[i]))
            inputs.push(list[i]);
    }
    if (inputs.length === 0)
        return;
    try {
        if (!workspace || typeof workspace.raiseWindow !== "function")
            return;
        raisingInputMethod = true;
        for (var j = 0; j < inputs.length; ++j)
            workspace.raiseWindow(inputs[j]);
    } catch (e) {
    } finally {
        raisingInputMethod = false;
    }
}

try {
    var initial = windowList();
    for (var k = 0; k < initial.length; k++) { watchClient(initial[k]); }
    onConnect(workspace, "clientAdded", function (c) {
        watchClient(c); schedulePush(); raiseInputMethodWindows();
    });
    onConnect(workspace, "windowAdded", function (c) {
        watchClient(c); schedulePush(); raiseInputMethodWindows();
    });
    onConnect(workspace, "clientRemoved", schedulePush);
    onConnect(workspace, "windowRemoved", schedulePush);
    onConnect(workspace, "currentDesktopChanged", onDesktopChanged);
    onConnect(workspace, "desktopsChanged", schedulePush);
    onConnect(workspace, "windowActivated", function (win) {
        rememberActiveNormal(win);
        schedulePush();
        raiseInputMethodWindows();
    });
    onConnect(workspace, "clientActivated", function (win) {
        rememberActiveNormal(win);
        schedulePush();
        raiseInputMethodWindows();
    });
    onConnect(workspace, "activeWindowChanged", function () {
        schedulePush();
        raiseInputMethodWindows();
    });
    onConnect(workspace, "activeOutputChanged", schedulePush);
    onConnect(workspace, "stackingOrderChanged", raiseInputMethodWindows);
    onConnect(workspace, "stackingOrderChanged", schedulePush);
} catch (e) {}

push();
raiseInputMethodWindows();

// Al inicio de la sesión KWin puede cargar este script antes de que el
// demonio esté escuchando: el push inicial se pierde y el caché se queda con
// las ventanas del arranque anterior. Se reintenta durante un rato; en cuanto
// el demonio responde el estado queda fresco sin esperar a abrir una app.
var bootPushTimer = null;
var bootPushAttempts = 0;
try {
    bootPushTimer = new QTimer();
    bootPushTimer.interval = 2000;
    bootPushTimer.singleShot = false;
    bootPushTimer.timeout.connect(function () {
        bootPushAttempts += 1;
        if (bootPushAttempts === 20) {
            // Tras la ventana de arranque, el mismo timer queda como latido
            // lento para repoblar el caché si el daemon se reinicia o un push
            // se perdió mientras estaba caído.
            try { bootPushTimer.interval = 15000; } catch (e) {}
        }
        if (bootPushAttempts > 20) {
            schedulePush();
            return;
        }
        push();
    });
    bootPushTimer.start();
} catch (e) {}
