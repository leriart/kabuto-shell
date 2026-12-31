// Kabuto Handheld — modo touch y mosaico automático estilo Hyprland para KWin.
//
// kabuto-wm handheld --apply sustituye los marcadores __TOUCH_MODE__ y
// __TILING_ENABLED__ y carga este script como «kabuto-handheld».
//
// - Modo touch: oculta la decoración (barra de título y botones) de las
//   ventanas normales; Kabuto Shell pone los controles en un notch lateral.
// - Mosaico: reparte las ventanas visibles de cada monitor/escritorio con un
//   árbol dwindle (cada ventana nueva divide la enfocada por su lado más
//   largo), con huecos de 8 px. Al cerrar, minimizar o pasar de escritorio
//   una ventana, el resto se recoloca.

var TOUCH_MODE = __TOUCH_MODE__;
var TILING_ENABLED = __TILING_ENABLED__;

var TILE_GAP = 8;
var layouts = {};
var watched = {};
var syncTimer = null;
var syncTimerPending = false;
var applying = false;
var pendingSync = false;
var MAXIMIZE_AREA_FALLBACK = 2;

function numberOr(value, fallback) {
    var number = Number(value);
    return isFinite(number) ? number : fallback;
}

// KWin crea ventanas internas (QMenu, QToolTip de los botones de la
// decoración...) que se presentan como Normal pero tienen pid -1. No son
// apps: no deben entrar en el mosaico ni recibir cambios de borde.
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

function maximizeAreaOption() {
    try {
        if (typeof KWin !== "undefined" && KWin
                && KWin.MaximizeArea !== undefined)
            return KWin.MaximizeArea;
    } catch (e) {}
    try {
        if (workspace && workspace.MaximizeArea !== undefined)
            return workspace.MaximizeArea;
    } catch (e2) {}
    return MAXIMIZE_AREA_FALLBACK;
}

function allWindows() {
    try {
        if (workspace && typeof workspace.windowList === "function") {
            var listed = workspace.windowList();
            if (listed && typeof listed.length === "number")
                return listed;
        }
    } catch (e) {}
    try {
        if (workspace && workspace.stackingOrder) {
            var stacked = workspace.stackingOrder;
            if (stacked && typeof stacked.length === "number")
                return stacked;
        }
    } catch (e2) {}
    try {
        if (workspace && workspace.windows) {
            var windows = workspace.windows;
            if (windows && typeof windows.length === "number")
                return windows;
        }
    } catch (e3) {}
    return [];
}

function windowKey(win) {
    if (!win)
        return "";
    try {
        if (win.internalId !== undefined && win.internalId !== null) {
            var internal = String(win.internalId);
            if (internal && internal !== "undefined")
                return internal;
        }
    } catch (e) {}
    try {
        if (win.windowId !== undefined && win.windowId !== 0
                && win.windowId !== null)
            return "x11:" + String(win.windowId);
    } catch (e2) {}
    return "";
}

function outputName(win) {
    try {
        if (win && win.output && win.output.name !== undefined
                && win.output.name !== null)
            return String(win.output.name);
    } catch (e) {}
    return "";
}

function currentDesktopForWindow(win) {
    try {
        if (win && win.output
                && typeof workspace.currentDesktopForScreen === "function") {
            var perScreen = workspace.currentDesktopForScreen(win.output);
            if (perScreen && perScreen.id !== undefined
                    && perScreen.id !== null)
                return perScreen;
        }
    } catch (e) {}
    try {
        if (workspace && workspace.currentDesktop
                && workspace.currentDesktop.id !== undefined
                && workspace.currentDesktop.id !== null)
            return workspace.currentDesktop;
    } catch (e2) {}
    return null;
}

function desktopIdFor(win) {
    var desktop = currentDesktopForWindow(win);
    if (desktop && desktop.id !== undefined && desktop.id !== null)
        return String(desktop.id);
    return "0";
}

function workspaceKey(win) {
    return outputName(win) + "|" + desktopIdFor(win);
}

function windowDesktops(win) {
    var result = [];
    try {
        var list = win.desktops;
        if (list && typeof list.length === "number") {
            for (var i = 0; i < list.length; ++i) {
                if (list[i] && list[i].id !== undefined
                        && list[i].id !== null) {
                    var id = String(list[i].id);
                    if (result.indexOf(id) === -1)
                        result.push(id);
                }
            }
        }
    } catch (e) {}
    if (!result.length) {
        try {
            var single = win.desktop;
            if (single && typeof single === "object"
                    && single.id !== undefined && single.id !== null) {
                result.push(String(single.id));
            } else if (typeof single === "number" && single >= 0) {
                result.push(String(single));
            }
        } catch (e2) {}
    }
    return result;
}

function windowOnAllDesktops(win) {
    try {
        if (win.onAllDesktops === true)
            return true;
        var list = win.desktops;
        if (list && typeof list.length === "number")
            return list.length === 0;
        if (win.desktop !== undefined && win.desktop !== null)
            return false;
        return true;
    } catch (e) {
        return true;
    }
}

function onCurrentDesktop(win) {
    try {
        if (windowOnAllDesktops(win))
            return true;
        var current = currentDesktopForWindow(win);
        if (!current || current.id === undefined || current.id === null)
            return true;
        var currentId = String(current.id);
        var desktops = windowDesktops(win);
        if (!desktops.length)
            return true;
        return desktops.indexOf(currentId) !== -1;
    } catch (e) {
        return true;
    }
}

function isNormalWindow(win) {
    if (!win)
        return false;
    if (isKWinInternalWindow(win))
        return false;
    try {
        if (win.deleted || !win.normalWindow)
            return false;
        if (win.dock || win.desktopWindow || win.skipTaskbar)
            return false;
    } catch (e) {
        return false;
    }
    return true;
}

function isTileableWindow(win) {
    if (!isNormalWindow(win))
        return false;
    try {
        if (win.transient || win.modal || win.dialog || win.utility
                || win.splash || win.tooltip || win.transientFor)
            return false;
        if (win.fullScreen || win.minimized || win.hidden)
            return false;
        // Maximizar una ventana en mosaico la saca del árbol y la deja
        // ocupar el área de trabajo; al restaurarla vuelve al mosaico.
        if (win.maximizeMode !== undefined && win.maximizeMode !== null
                && numberOr(win.maximizeMode, 0) !== 0)
            return false;
        if (win.maximized === true)
            return false;
    } catch (e) {
        return false;
    }
    return !!windowKey(win);
}

function canTile(win) {
    if (!isTileableWindow(win))
        return false;
    return onCurrentDesktop(win);
}

function validArea(area) {
    if (!area)
        return null;
    try {
        var x = Number(area.x);
        var y = Number(area.y);
        var width = Number(area.width);
        var height = Number(area.height);
        if (!isFinite(x) || !isFinite(y) || !isFinite(width)
                || !isFinite(height))
            return null;
        if (width <= 0 || height <= 0)
            return null;
        return { x: x, y: y, width: width, height: height };
    } catch (e) {
        return null;
    }
}

function clientAreaFor(win) {
    var option = maximizeAreaOption();
    try {
        if (workspace && typeof workspace.clientArea === "function") {
            var area = validArea(workspace.clientArea(option, win));
            if (area)
                return area;
        }
    } catch (e) {}
    try {
        if (win && win.output && workspace
                && typeof workspace.clientArea === "function") {
            var desktop = currentDesktopForWindow(win);
            var areaByOutput = validArea(
                workspace.clientArea(option, win.output, desktop));
            if (areaByOutput)
                return areaByOutput;
        }
    } catch (e2) {}
    try {
        if (win && win.output && win.output.geometry) {
            var outputGeometry = validArea(win.output.geometry);
            if (outputGeometry)
                return outputGeometry;
        }
    } catch (e3) {}
    try {
        if (workspace && workspace.virtualScreenGeometry !== undefined) {
            var virtualGeometry = validArea(workspace.virtualScreenGeometry);
            if (virtualGeometry)
                return virtualGeometry;
        }
    } catch (e4) {}
    try {
        if (workspace && workspace.screens
                && typeof workspace.screens.length === "number") {
            for (var i = 0; i < workspace.screens.length; ++i) {
                var screenGeometry = validArea(workspace.screens[i].geometry);
                if (screenGeometry)
                    return screenGeometry;
            }
        }
    } catch (e5) {}
    return { x: 0, y: 0, width: 1920, height: 1080 };
}

// ── Modo touch: sin decoración ─────────────────────────────────────────────

function applyBorder(win) {
    if (!isNormalWindow(win))
        return;
    try {
        var desired = TOUCH_MODE === true;
        if (win.noBorder === desired)
            return;
        win.noBorder = desired;
    } catch (e) {}
}

function applyBordersToAll() {
    var list = allWindows();
    for (var i = 0; i < list.length; ++i)
        applyBorder(list[i]);
}

// ── Árbol dwindle ──────────────────────────────────────────────────────────

function leaf(id) {
    return { leaf: true, id: id };
}

function containsId(node, id) {
    if (!node)
        return false;
    if (node.leaf)
        return node.id === id;
    return containsId(node.first, id) || containsId(node.second, id);
}

function firstLeafId(node) {
    if (!node)
        return "";
    if (node.leaf)
        return node.id;
    return firstLeafId(node.first) || firstLeafId(node.second);
}

function lastLeafId(node) {
    if (!node)
        return "";
    if (node.leaf)
        return node.id;
    return lastLeafId(node.second) || lastLeafId(node.first);
}

function pruneTree(node, valid) {
    if (!node)
        return null;
    if (node.leaf)
        return valid[node.id] ? node : null;
    var first = pruneTree(node.first, valid);
    var second = pruneTree(node.second, valid);
    if (!first)
        return second;
    if (!second)
        return first;
    node.first = first;
    node.second = second;
    return node;
}

function splitAt(node, targetId, newLeaf, dir) {
    if (!node)
        return newLeaf;
    if (node.leaf) {
        if (node.id === targetId) {
            return {
                leaf: false,
                dir: dir,
                ratio: 0.5,
                first: node,
                second: newLeaf
            };
        }
        return node;
    }
    if (containsId(node.first, targetId))
        node.first = splitAt(node.first, targetId, newLeaf, dir);
    else if (containsId(node.second, targetId))
        node.second = splitAt(node.second, targetId, newLeaf, dir);
    return node;
}

function collectRects(node, rect, gap, out) {
    if (!node || !rect)
        return;
    var rx = numberOr(rect.x, 0);
    var ry = numberOr(rect.y, 0);
    var rw = Math.max(1, Math.round(numberOr(rect.width, 1)));
    var rh = Math.max(1, Math.round(numberOr(rect.height, 1)));
    if (node.leaf) {
        out.push({
            id: node.id,
            x: Math.round(rx),
            y: Math.round(ry),
            width: rw,
            height: rh
        });
        return;
    }
    var ratio = numberOr(node.ratio, 0.5);
    if (!(ratio > 0 && ratio < 1))
        ratio = 0.5;
    var safeGap = Math.max(0, Math.round(numberOr(gap, 0)));
    if (node.dir === "v") {
        var gapV = (rh - safeGap >= 2) ? safeGap : 0;
        var availableH = rh - gapV;
        if (availableH < 2) {
            var sameRect = { x: rx, y: ry, width: rw, height: rh };
            collectRects(node.first, sameRect, gap, out);
            collectRects(node.second, sameRect, gap, out);
            return;
        }
        var firstH = Math.max(1, Math.min(availableH - 1,
            Math.round(availableH * ratio)));
        var secondH = availableH - firstH;
        collectRects(node.first, {
            x: rx, y: ry, width: rw, height: firstH
        }, gap, out);
        collectRects(node.second, {
            x: rx, y: ry + firstH + gapV, width: rw, height: secondH
        }, gap, out);
    } else {
        var gapH = (rw - safeGap >= 2) ? safeGap : 0;
        var availableW = rw - gapH;
        if (availableW < 2) {
            var sameWideRect = { x: rx, y: ry, width: rw, height: rh };
            collectRects(node.first, sameWideRect, gap, out);
            collectRects(node.second, sameWideRect, gap, out);
            return;
        }
        var firstW = Math.max(1, Math.min(availableW - 1,
            Math.round(availableW * ratio)));
        var secondW = availableW - firstW;
        collectRects(node.first, {
            x: rx, y: ry, width: firstW, height: rh
        }, gap, out);
        collectRects(node.second, {
            x: rx + firstW + gapH, y: ry,
            width: secondW, height: rh
        }, gap, out);
    }
}

function tileRect(area) {
    var x = numberOr(area && area.x, 0);
    var y = numberOr(area && area.y, 0);
    var areaWidth = Math.max(1, Math.round(numberOr(area && area.width, 1)));
    var areaHeight = Math.max(1, Math.round(numberOr(area && area.height, 1)));
    var gapX = TILE_GAP;
    if (areaWidth - 2 * gapX < 1)
        gapX = Math.floor(Math.max(0, areaWidth - 1) / 2);
    var gapY = TILE_GAP;
    if (areaHeight - 2 * gapY < 1)
        gapY = Math.floor(Math.max(0, areaHeight - 1) / 2);
    return {
        x: x + gapX,
        y: y + gapY,
        width: Math.max(1, areaWidth - 2 * gapX),
        height: Math.max(1, areaHeight - 2 * gapY)
    };
}

function insertWindow(layout, id, byId) {
    var newLeaf = leaf(id);
    if (!layout.tree) {
        layout.tree = newLeaf;
        layout.lastId = id;
        return;
    }
    var targetId = layout.lastId;
    if (!targetId || !containsId(layout.tree, targetId))
        targetId = lastLeafId(layout.tree);
    if (!targetId) {
        layout.tree = newLeaf;
        layout.lastId = id;
        return;
    }
    var dir = "h";
    var found = false;
    var targetWin = byId[targetId];
    if (targetWin) {
        var rects = [];
        collectRects(layout.tree, tileRect(clientAreaFor(targetWin)),
            TILE_GAP, rects);
        for (var i = 0; i < rects.length; ++i) {
            if (rects[i].id === targetId) {
                dir = rects[i].width >= rects[i].height ? "h" : "v";
                found = true;
                break;
            }
        }
    }
    if (!found) {
        var area = clientAreaFor(targetWin);
        dir = area.width >= area.height ? "h" : "v";
    }
    layout.tree = splitAt(layout.tree, targetId, newLeaf, dir);
    layout.lastId = id;
}

function applyLayout(key, layout, byId) {
    if (!layout || !layout.tree)
        return;
    var probeId = firstLeafId(layout.tree);
    var probe = probeId ? byId[probeId] : null;
    if (!probe) {
        probeId = lastLeafId(layout.tree);
        probe = probeId ? byId[probeId] : null;
    }
    if (!probe)
        return;
    var area = clientAreaFor(probe);
    var rects = [];
    collectRects(layout.tree, tileRect(area), TILE_GAP, rects);
    for (var i = 0; i < rects.length; ++i) {
        var target = rects[i];
        var win = byId[target.id];
        if (!win || !canTile(win))
            continue;
        try {
            var current = win.frameGeometry;
            if (current
                    && Math.abs(Number(current.x) - target.x) <= 1
                    && Math.abs(Number(current.y) - target.y) <= 1
                    && Math.abs(Number(current.width) - target.width) <= 1
                    && Math.abs(Number(current.height) - target.height) <= 1)
                continue;
        } catch (eCurrent) {}
        try {
            win.frameGeometry = {
                x: target.x,
                y: target.y,
                width: target.width,
                height: target.height
            };
        } catch (eSet) {}
    }
}

function layoutKeyParts(key) {
    var separator = key.lastIndexOf("|");
    if (separator < 0)
        return { output: key, desktop: "" };
    return {
        output: key.substring(0, separator),
        desktop: key.substring(separator + 1)
    };
}

function layoutMatchesWindow(key, win) {
    var parts = layoutKeyParts(key);
    if (parts.output !== outputName(win))
        return false;
    if (windowOnAllDesktops(win))
        return true;
    var desktops = windowDesktops(win);
    if (!desktops.length)
        return true;
    return desktops.indexOf(parts.desktop) !== -1;
}

function syncLayouts() {
    if (!TILING_ENABLED)
        return;
    if (applying) {
        pendingSync = true;
        return;
    }
    applying = true;
    pendingSync = false;
    try {
        var list = allWindows();
        var byId = {};
        var groups = {};
        var tileable = [];
        for (var i = 0; i < list.length; ++i) {
            var win = list[i];
            if (!isTileableWindow(win))
                continue;
            var id = windowKey(win);
            if (!id)
                continue;
            tileable.push(win);
            if (!canTile(win))
                continue;
            byId[id] = win;
            var key = workspaceKey(win);
            if (!groups[key])
                groups[key] = [];
            groups[key].push(id);
        }

        var existingKeys = [];
        for (var existing in layouts) {
            if (Object.prototype.hasOwnProperty.call(layouts, existing))
                existingKeys.push(existing);
        }
        for (var e = 0; e < existingKeys.length; ++e) {
            var keyOld = existingKeys[e];
            var layoutOld = layouts[keyOld];
            if (!layoutOld) {
                delete layouts[keyOld];
                continue;
            }
            var valid = {};
            for (var t = 0; t < tileable.length; ++t) {
                if (layoutMatchesWindow(keyOld, tileable[t]))
                    valid[windowKey(tileable[t])] = true;
            }
            layoutOld.tree = pruneTree(layoutOld.tree, valid);
            if (!layoutOld.tree) {
                delete layouts[keyOld];
                continue;
            }
            if (!layoutOld.lastId || !valid[layoutOld.lastId])
                layoutOld.lastId = lastLeafId(layoutOld.tree);
        }

        var groupKeys = [];
        for (var groupKey in groups) {
            if (Object.prototype.hasOwnProperty.call(groups, groupKey))
                groupKeys.push(groupKey);
        }
        for (var g = 0; g < groupKeys.length; ++g) {
            var keyNew = groupKeys[g];
            var layout = layouts[keyNew];
            if (!layout) {
                layout = { tree: null, lastId: "" };
                layouts[keyNew] = layout;
            }
            var members = groups[keyNew];
            for (var m = 0; m < members.length; ++m) {
                if (containsId(layout.tree, members[m]))
                    continue;
                insertWindow(layout, members[m], byId);
            }
            if (!layout.lastId || !containsId(layout.tree, layout.lastId))
                layout.lastId = lastLeafId(layout.tree);
        }

        // Sólo se recolocan las ventanas del escritorio/salida activos; los
        // árboles de escritorios inactivos se conservan podados.
        for (var a = 0; a < groupKeys.length; ++a)
            applyLayout(groupKeys[a], layouts[groupKeys[a]], byId);
    } catch (e) {
        // Un fallo puntual no debe dejar el script a medias.
    } finally {
        applying = false;
        if (pendingSync) {
            pendingSync = false;
            scheduleSync();
        }
    }
}

function createSyncTimer() {
    if (syncTimer)
        return true;
    try {
        if (typeof QTimer === "undefined" || !QTimer)
            return false;
        var timer = new QTimer();
        timer.interval = 40;
        try {
            timer.singleShot = true;
        } catch (eSingle) {}
        if (!timer.timeout || typeof timer.timeout.connect !== "function")
            return false;
        timer.timeout.connect(function() {
            try {
                timer.stop();
            } catch (eStop) {}
            syncTimerPending = false;
            syncLayouts();
        });
        syncTimer = timer;
        return true;
    } catch (e) {
        syncTimer = null;
        return false;
    }
}

function scheduleSync() {
    if (!TILING_ENABLED)
        return;
    if (applying) {
        pendingSync = true;
        return;
    }
    if (createSyncTimer()) {
        try {
            syncTimer.stop();
        } catch (eStop) {}
        syncTimerPending = true;
        try {
            syncTimer.start();
            return;
        } catch (eStart) {
            syncTimerPending = false;
            try {
                syncTimer.stop();
            } catch (eStop2) {}
            syncTimer = null;
        }
    }
    syncLayouts();
}

function noteActive(win) {
    if (!TILING_ENABLED || !win)
        return;
    var id = windowKey(win);
    if (!id)
        return;
    var key = workspaceKey(win);
    var layout = layouts[key];
    if (layout && containsId(layout.tree, id))
        layout.lastId = id;
}

function connectSignal(obj, name, handler) {
    try {
        if (!obj)
            return false;
        var signal = obj[name];
        if (signal && typeof signal.connect === "function") {
            signal.connect(handler);
            return true;
        }
    } catch (e) {}
    return false;
}

function watchWindow(win) {
    var id = windowKey(win);
    if (!id || watched[id])
        return;
    watched[id] = true;
    connectSignal(win, "minimizedChanged", scheduleSync);
    connectSignal(win, "fullScreenChanged", scheduleSync);
    connectSignal(win, "maximizedChanged", scheduleSync);
    connectSignal(win, "desktopsChanged", scheduleSync);
    connectSignal(win, "onAllDesktopsChanged", scheduleSync);
    connectSignal(win, "desktopChanged", scheduleSync);
    connectSignal(win, "outputChanged", scheduleSync);
    connectSignal(win, "skipTaskbarChanged", scheduleSync);
    connectSignal(win, "hiddenChanged", scheduleSync);
    connectSignal(win, "transientChanged", scheduleSync);
    connectSignal(win, "modalChanged", scheduleSync);
    connectSignal(win, "closed", function() {
        delete watched[id];
        scheduleSync();
    });
}

function unwatchWindow(win) {
    var id = windowKey(win);
    if (id)
        delete watched[id];
}

applyBordersToAll();

var initial = allWindows();
for (var w = 0; w < initial.length; ++w)
    watchWindow(initial[w]);

connectSignal(workspace, "windowAdded", function(win) {
    applyBorder(win);
    if (win)
        watchWindow(win);
    scheduleSync();
});
connectSignal(workspace, "windowRemoved", function(win) {
    unwatchWindow(win);
    scheduleSync();
});
connectSignal(workspace, "windowActivated", noteActive);
connectSignal(workspace, "activeWindowChanged", noteActive);
connectSignal(workspace, "currentDesktopChanged", scheduleSync);
connectSignal(workspace, "desktopsChanged", scheduleSync);
connectSignal(workspace, "screensChanged", scheduleSync);
connectSignal(workspace, "screenOrderChanged", scheduleSync);
connectSignal(workspace, "virtualScreenGeometryChanged", scheduleSync);
connectSignal(workspace, "activeOutputChanged", scheduleSync);

if (TILING_ENABLED)
    syncLayouts();
