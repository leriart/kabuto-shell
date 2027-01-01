import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import "../../theme"
import "../../components"
import "../icons"
import "DockEntries.js" as DockEntries
import "DockFit.js" as DockFit
import "../../theme/BarDockFusion.js" as BarDockFusion

// Dock compacto embebido en la propia línea de la barra. Sustituye al panel
// del dock cuando ambos comparten borde: una sola fila/columna, sin capas
// superpuestas entre la barra y el dock.
Item {
    id: root

    property string placement: "top"
    property bool vertical: false
    property var windowAppIds: []
    // Ventanas normales con geometría/estado (las publica ActiveWindowService).
    property var windows: []
    property string activeAppId: ""
    property var menuState: null
    property var barScreen: null
    property bool hostActive: true
    // Largo máximo disponible dentro de la línea de la barra.
    property real maxLength: 100000

    signal musicRequested()
    signal swipeRequested(string direction)

    readonly property int buttonBox: 40
    readonly property int buttonSpacing: 6
    readonly property real compactScale: root.buttonBox / 44
    // La tarjeta del reproductor ocupa el mismo alto visible que la barra.
    readonly property real musicScale: root.vertical
        ? root.buttonBox / 44 : root.buttonBox / 42
    readonly property real musicWidth: root.vertical
        ? root.buttonBox : Math.round(256 * root.musicScale)
    readonly property real musicHeight: root.vertical
        ? Math.round(42 * root.musicScale) : root.buttonBox
    readonly property string configHome: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.config";
    }
    readonly property string pinsPath: configHome + "/kabuto/dock.json"

    FileView {
        id: pinsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.pinsPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: pinsAdapter
            property var pinned: DockEntries.defaultPinnedApps()
            property bool dockPinned: false
            property real dockScale: 1.0
            property bool dockRecolor: true
            property real dockRecolorStrength: 1.0
            property string dockIconStyle: "auto"
        }
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.appEntryCache = {};
            root.runningAppsMemo = ({ key: "", pinned: null, value: [] });
        }
    }

    readonly property var pinnedApps: pinsAdapter.pinned || []
    property var appEntryCache: ({})

    property var runningAppsMemo: ({ key: "", pinned: null, value: [] })
    readonly property var runningApps: {
        const ids = root.windowAppIds || [];
        const pinned = root.pinnedApps || [];
        const rows = root.windows || [];
        const memo = root.runningAppsMemo;
        const key = JSON.stringify(ids) + "|" + windowsSignature(rows);
        if (memo.key === key && memo.pinned === pinned)
            return memo.value;
        const seen = ({});
        const result = [];
        for (let i = 0; i < ids.length; ++i) {
            const raw = String(ids[i] || "");
            const id = root.normalizeId(raw);
            if (!id || seen[id])
                continue;
            let isPinned = false;
            for (let j = 0; j < root.pinnedApps.length; ++j) {
                if (root.matchesApp(root.pinnedApps[j], raw)) {
                    isPinned = true;
                    break;
                }
            }
            if (isPinned)
                continue;
            const entry = root.desktopEntryForAppId(raw);
            if (!hasUsableWindowRow(raw, entry, rows))
                continue;
            const entryId = entry ? root.normalizeId(entry.id) : "";
            if (entryId && seen["entry:" + entryId])
                continue;
            const commands = entryCommands(entry);
            seen[id] = true;
            if (entryId)
                seen["entry:" + entryId] = true;
            result.push({
                key: "running:" + (entryId || id),
                name: entry && entry.name ? entry.name : root.displayName(raw),
                entryId: entry
                    ? entry.id + ".desktop"
                    : (raw.endsWith(".desktop") ? raw : raw + ".desktop"),
                icon: entry && entry.icon ? entry.icon : raw,
                iconCandidates: DockEntries.iconCandidates(entry, raw),
                focusId: id,
                matches: [raw],
                command: commands.command,
                newCommand: commands.newCommand,
                pinned: false
            });
        }
        memo.key = key;
        memo.pinned = pinned;
        memo.value = result;
        return result;
    }

    property var dockAppsMemo: ({ pinned: null, running: null, value: [] })
    readonly property var dockApps: {
        const pinned = root.pinnedApps;
        const running = root.runningApps;
        const memo = root.dockAppsMemo;
        if (memo.pinned === pinned && memo.running === running)
            return memo.value;
        const value = pinned.concat(running);
        memo.pinned = pinned;
        memo.running = running;
        memo.value = value;
        return value;
    }

    readonly property bool renderActive: root.visible && root.hostActive
    readonly property var dockRowItem: dockRowLoader.item
    readonly property var dockColumnItem: dockColumnLoader.item
    readonly property var rowRepeater: dockRowLoader.item
        ? dockRowLoader.item.repeater : null
    readonly property var columnRepeater: dockColumnLoader.item
        ? dockColumnLoader.item.repeater : null
    readonly property var noMusicWidget: ({ hasPlayer: false })
    // Sólo se instancia la orientación visible; este alias expone el widget
    // de música activo para que el largo natural y la visibilidad no cambien.
    readonly property var musicWidget: root.vertical
        ? (dockColumnLoader.item ? dockColumnLoader.item.music : noMusicWidget)
        : (dockRowLoader.item ? dockRowLoader.item.music : noMusicWidget)
    readonly property bool hasMusic: musicWidget.hasPlayer
    // Mientras se arrastra una app anclada el recorte del Flickable se abre
    // para que el icono no quede cortado al salir de la línea.
    property bool draggingApp: false
    readonly property real naturalLength: {
        const apps = root.dockApps.length;
        const count = apps + (root.hasMusic ? 1 : 0);
        if (count <= 0)
            return 0;
        const musicSize = root.vertical ? root.musicHeight : root.musicWidth;
        return apps * root.buttonBox
            + (root.hasMusic ? musicSize : 0)
            + (count - 1) * root.buttonSpacing;
    }
    readonly property real userScale: DockFit.normalizeScale(pinsAdapter.dockScale)
    // El dock integrado comparte el grosor fijo de la barra: dockScale lo
    // reduce por debajo de 1 y se limita a 1 al ampliarlo para no recortar
    // los iconos contra el filo de la barra.
    readonly property real effectiveScale: Math.min(1, root.userScale)
    readonly property real scaledLength:
        Math.round(root.naturalLength * root.effectiveScale)
    readonly property real effectiveLength:
        BarDockFusion.inlineDockWidth(root.scaledLength, root.maxLength)
    // Si el espacio no alcanza, encoge el grupo completo para mostrar todos
    // los iconos en vez de recortarlos.
    readonly property real fitRatio:
        root.naturalLength > 0
            ? Math.max(0, Math.min(1,
                root.effectiveLength / root.naturalLength)) : 1

    readonly property bool recolorEnabled: pinsAdapter.dockRecolor !== false
    readonly property real recolorStrength: {
        const value = Number(pinsAdapter.dockRecolorStrength);
        return isFinite(value) ? Math.max(0.2, Math.min(1.0, value)) : 1.0;
    }
    readonly property string recolorStyle:
        normalizeRecolorStyle(pinsAdapter.dockIconStyle)

    visible: (root.dockApps.length > 0 || root.hasMusic)
        && root.effectiveLength > 0
    implicitWidth: root.vertical ? root.buttonBox : root.effectiveLength
    implicitHeight: root.vertical ? root.effectiveLength : root.buttonBox
    width: implicitWidth
    height: implicitHeight

    Process {
        id: windowActionProcess
        running: false
        property string target: ""
        property string active: ""

        command: [
            "kabuto-wm", "window-action",
            windowActionProcess.active,
            windowActionProcess.target
        ]
    }

    Process {
        id: closeAppProcess
        running: false
        property string target: ""

        command: ["kabuto-wm", "close-app", closeAppProcess.target]
    }

    Flickable {
        id: flick
        anchors.fill: parent
        clip: !root.draggingApp
        interactive: root.vertical
            ? contentHeight > height
            : contentWidth > width
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: root.vertical ? width : root.effectiveLength
        contentHeight: root.vertical ? root.effectiveLength : height

        Loader {
            id: dockRowLoader
            active: !root.vertical
            visible: !root.vertical
            y: Math.round((flick.height - height * root.fitRatio) / 2)
            width: item ? item.implicitWidth : 0
            height: item ? item.implicitHeight : 0
            sourceComponent: Component {
                Row {
                    id: dockRow
                    readonly property var repeater: dockRowRepeater
                    readonly property var music: rowMusicWidget
                    spacing: root.buttonSpacing
                    scale: root.fitRatio
                    transformOrigin: Item.TopLeft

                    Item {
                        visible: rowMusicWidget.hasPlayer
                        width: visible ? root.musicWidth : 0
                        height: root.buttonBox

                        MusicWidget {
                            id: rowMusicWidget
                            anchors.centerIn: parent
                            scale: root.musicScale
                            transformOrigin: Item.Center
                            orientationActive: !root.vertical
                            dockActive: root.renderActive
                            compact: false
                            swipeEnabled: true
                            onActivated: root.musicRequested()
                            onSwipeRequested: function(direction) {
                                root.swipeRequested(direction);
                            }
                        }
                    }

                    Repeater {
                        id: dockRowRepeater
                        model: root.dockApps

                        delegate: Item {
                            id: compactSlot
                            required property var modelData
                            width: root.buttonBox
                            height: root.buttonBox

                            DockApp {
                                anchors.centerIn: parent
                                scale: root.compactScale
                                transformOrigin: Item.Center
                                dragEnabled: compactSlot.modelData.pinned === true
                                swipeEnabled: true
                                app: compactSlot.modelData
                                instanceCount: root.countFor(compactSlot.modelData)
                                focused: root.isFocused(compactSlot.modelData)
                                placement: root.placement
                                dockActive: root.renderActive
                                recolorEnabled: root.recolorEnabled
                                recolorStrength: root.recolorStrength
                                recolorStyle: root.recolorStyle
                                suppressTooltip: appMenu.opened
                                onActivated: function(newInstance) {
                                    appMenu.close();
                                    root.launch(compactSlot.modelData, newInstance);
                                }
                                onMenuRequested: function(anchor) {
                                    root.openAppMenu(compactSlot.modelData, compactSlot);
                                }
                                onSwipeRequested: function(direction) {
                                    root.swipeRequested(direction);
                                }
                                onDragStarted: root.draggingApp = true
                                onDragFinished: function(sceneX, sceneY, canceled) {
                                    root.draggingApp = false;
                                    root.finishAppDrag(compactSlot.modelData, sceneX,
                                        sceneY, canceled);
                                }
                            }
                        }
                    }
                }
            }
        }

        Loader {
            id: dockColumnLoader
            active: root.vertical
            visible: root.vertical
            x: Math.round((flick.width - width * root.fitRatio) / 2)
            width: item ? item.implicitWidth : 0
            height: item ? item.implicitHeight : 0
            sourceComponent: Component {
                Column {
                    id: dockColumn
                    readonly property var repeater: dockColumnRepeater
                    readonly property var music: columnMusicTile
                    spacing: root.buttonSpacing
                    scale: root.fitRatio
                    transformOrigin: Item.TopLeft

                    Item {
                        visible: columnMusicTile.hasPlayer
                        width: visible ? root.buttonBox : 0
                        height: visible ? root.musicHeight : 0

                        MusicWidget {
                            id: columnMusicTile
                            anchors.centerIn: parent
                            scale: root.musicScale
                            transformOrigin: Item.Center
                            orientationActive: root.vertical
                            dockActive: root.renderActive
                            compact: true
                            swipeEnabled: true
                            onActivated: root.musicRequested()
                            onSwipeRequested: function(direction) {
                                root.swipeRequested(direction);
                            }
                        }
                    }

                    Repeater {
                        id: dockColumnRepeater
                        model: root.dockApps

                        delegate: Item {
                            id: compactVerticalSlot
                            required property var modelData
                            width: root.buttonBox
                            height: root.buttonBox

                            DockApp {
                                anchors.centerIn: parent
                                scale: root.compactScale
                                transformOrigin: Item.Center
                                dragEnabled: compactVerticalSlot.modelData.pinned === true
                                swipeEnabled: true
                                app: compactVerticalSlot.modelData
                                instanceCount: root.countFor(compactVerticalSlot.modelData)
                                focused: root.isFocused(compactVerticalSlot.modelData)
                                placement: root.placement
                                dockActive: root.renderActive
                                recolorEnabled: root.recolorEnabled
                                recolorStrength: root.recolorStrength
                                recolorStyle: root.recolorStyle
                                suppressTooltip: appMenu.opened
                                onActivated: function(newInstance) {
                                    appMenu.close();
                                    root.launch(compactVerticalSlot.modelData, newInstance);
                                }
                                onMenuRequested: function(anchor) {
                                    root.openAppMenu(compactVerticalSlot.modelData,
                                        compactVerticalSlot);
                                }
                                onSwipeRequested: function(direction) {
                                    root.swipeRequested(direction);
                                }
                                onDragStarted: root.draggingApp = true
                                onDragFinished: function(sceneX, sceneY, canceled) {
                                    root.draggingApp = false;
                                    root.finishAppDrag(compactVerticalSlot.modelData,
                                        sceneX, sceneY, canceled);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    DockMenu {
        id: appMenu
        menuState: root.menuState
        placement: root.placement

        onPinRequested: root.pinApp(appMenu.app)
        onUnpinRequested: root.unpinApp(appMenu.app)
        onMovePrevRequested: root.movePinnedBy(appMenu.app, -1)
        onMoveNextRequested: root.movePinnedBy(appMenu.app, 1)
        onNewWindowRequested: root.launch(appMenu.app, true)
        onCloseRequested: root.closeApp(appMenu.app)
    }

    // El cierre al pulsar fuera lo gestiona el propio PopupWindow (xdg_popup
    // con grab de foco y onClosed). Un PanelWindow a pantalla completa encima
    // interceptaba los clics de las filas y las opciones no respondían.

    function normalizeId(id) {
        return String(id || "").toLowerCase().replace(/\.desktop$/, "");
    }

    function normalizeRecolorStyle(value) {
        const key = String(value || "").trim().toLowerCase();
        if (key === "tint" || key === "duotone" || key === "mono"
                || key === "glow" || key === "original")
            return key;
        return "auto";
    }

    function desktopEntryForAppId(value) {
        const raw = String(value || "");
        if (!raw)
            return null;
        const id = root.normalizeId(raw);
        if (root.appEntryCache[id] !== undefined)
            return root.appEntryCache[id];
        const candidates = [raw, id];
        for (let i = 0; i < candidates.length; ++i) {
            const entry = DesktopEntries.byId(candidates[i]);
            if (entry) {
                root.appEntryCache[id] = entry;
                return entry;
            }
        }
        const guessed = DesktopEntries.heuristicLookup(raw)
            || DesktopEntries.heuristicLookup(id)
            || DesktopEntries.heuristicLookup(root.displayName(raw));
        if (guessed) {
            root.appEntryCache[id] = guessed;
            return guessed;
        }
        const entries = DesktopEntries.applications
            ? DesktopEntries.applications.values : [];
        for (let i = 0; i < entries.length; ++i) {
            const entry = entries[i];
            if (entry && DockEntries.matchesAppId(entry, raw)) {
                if (entries.length > 0)
                    root.appEntryCache[id] = entry;
                return entry;
            }
        }
        if (entries.length > 0)
            root.appEntryCache[id] = null;
        return null;
    }

    function matchesApp(app, appId) {
        const key = root.normalizeId(appId);
        if (!key)
            return false;
        const candidates = app.matches || [app.entryId];
        for (let i = 0; i < candidates.length; ++i) {
            if (key === root.normalizeId(candidates[i]))
                return true;
        }
        const entry = root.desktopEntry(app);
        return !!(entry && DockEntries.matchesAppId(entry, key));
    }

    function windowRowUsable(row) {
        if (!row || typeof row !== "object")
            return false;
        if (row.deleted === true)
            return false;
        if (row.hidden === true && row.minimized !== true
                && row.visible !== false && row.onCurrentDesktop !== false)
            return false;
        return true;
    }

    function windowsSignature(rows) {
        const list = rows || [];
        const parts = [];
        for (let i = 0; i < list.length; ++i) {
            const row = list[i] || {};
            parts.push(String(row.appId || "") + ":"
                + (row.minimized === true ? "m" : "")
                + (row.hidden === true ? "h" : "")
                + (row.visible === false ? "v" : "")
                + (row.onCurrentDesktop === false ? "d" : ""));
        }
        return parts.join(";");
    }

    function entryCommands(entry) {
        const command = entry && entry.command
            ? root.cleanCommand(entry.command) : [];
        let newCommand = [];
        const actions = entry && entry.actions ? entry.actions : [];
        for (let i = 0; i < actions.length; ++i) {
            const action = actions[i];
            if (action && action.id === "new-window" && action.command
                    && action.command.length > 0) {
                newCommand = root.cleanCommand(action.command);
                break;
            }
        }
        if (newCommand.length === 0)
            newCommand = command;
        return { command: command, newCommand: newCommand };
    }

    function hasUsableWindowRow(raw, entry, rows) {
        const list = rows || root.windows || [];
        const probe = {
            focusId: root.normalizeId(raw),
            entryId: entry ? entry.id + ".desktop" : raw,
            matches: [raw]
        };
        for (let i = 0; i < list.length; ++i) {
            const row = list[i];
            if (!windowRowUsable(row))
                continue;
            if (root.matchesApp(probe, row.appId)
                    || (entry && DockEntries.matchesAppId(entry, row.appId)))
                return true;
        }
        return false;
    }

    function appId(app) {
        if (!app)
            return "";
        if (app.focusId)
            return root.normalizeId(app.focusId);
        if (app.matches && app.matches.length > 0)
            return root.normalizeId(app.matches[0]);
        return root.normalizeId(app.entryId || app.key);
    }

    function isPinned(app) {
        const id = root.appId(app);
        if (!id)
            return false;
        for (let i = 0; i < root.pinnedApps.length; ++i) {
            if (root.matchesApp(root.pinnedApps[i], id))
                return true;
        }
        return false;
    }

    function desktopEntry(app) {
        if (!app)
            return null;
        const value = app.focusId
            || (app.matches && app.matches[0])
            || app.entryId
            || app.key;
        return root.desktopEntryForAppId(value)
            || DesktopEntries.heuristicLookup(app.name);
    }

    function cleanCommand(command) {
        const result = [];
        for (let i = 0; i < (command || []).length; ++i) {
            const arg = String(command[i]);
            if (arg.indexOf("@@") !== 0)
                result.push(arg);
        }
        return result;
    }

    function matchesFor(app, id) {
        const result = [];
        const candidates = [id, app.focusId, app.entryId].concat(app.matches || []);
        for (let i = 0; i < candidates.length; ++i) {
            const candidate = root.normalizeId(candidates[i]);
            if (candidate && result.indexOf(candidate) === -1)
                result.push(candidate);
        }
        return result;
    }

    function savePinned(list) {
        pinsAdapter.pinned = list;
        pinsFile.writeAdapter();
    }

    function pinnedIndexOf(app) {
        const id = root.appId(app);
        if (!id)
            return -1;
        for (let i = 0; i < root.pinnedApps.length; ++i) {
            if (root.matchesApp(root.pinnedApps[i], id))
                return i;
        }
        return -1;
    }

    function movePinnedApp(fromIndex, toIndex) {
        const total = root.pinnedApps.length;
        if (fromIndex < 0 || fromIndex >= total)
            return;
        const clamped = Math.max(0, Math.min(total - 1, toIndex));
        if (fromIndex === clamped)
            return;
        const next = root.pinnedApps.slice();
        const moved = next.splice(fromIndex, 1)[0];
        next.splice(clamped, 0, moved);
        root.savePinned(next);
    }

    function movePinnedBy(app, delta) {
        const idx = root.pinnedIndexOf(app);
        if (idx < 0)
            return;
        root.movePinnedApp(idx, idx + delta);
    }

    // Reordena las apps ancladas al soltar una arrastrada (también dentro de
    // la barra unificada): se compara el puntero con el centro de cada icono.
    function finishAppDrag(app, sceneX, sceneY, canceled) {
        if (canceled || !app)
            return;
        let sourceIndex = root.pinnedApps.indexOf(app);
        if (sourceIndex < 0)
            sourceIndex = root.pinnedIndexOf(app);
        if (sourceIndex < 0)
            return;
        const list = root.pinnedApps.slice();
        const dragged = list.splice(sourceIndex, 1)[0];
        const repeater = root.vertical
            ? root.columnRepeater : root.rowRepeater;
        const container = root.vertical ? root.dockColumnItem : root.dockRowItem;
        if (!container)
            return;
        const point = container.mapFromItem(null, sceneX, sceneY);
        const pointer = root.vertical ? point.y : point.x;
        let target = 0;
        for (let i = 0; i < root.pinnedApps.length; ++i) {
            if (i === sourceIndex || !repeater)
                continue;
            const item = repeater.itemAt(i);
            if (!item)
                continue;
            const center = root.vertical
                ? item.y + item.height / 2
                : item.x + item.width / 2;
            if (pointer > center)
                target++;
        }
        target = Math.max(0, Math.min(list.length, target));
        if (target === sourceIndex)
            return;
        list.splice(target, 0, dragged);
        root.savePinned(list);
    }

    function pinApp(app) {
        if (!app || root.isPinned(app))
            return;
        const entry = root.desktopEntry(app);
        const id = entry ? entry.id : root.appId(app);
        const command = entry && entry.command && entry.command.length > 0
            ? root.cleanCommand(entry.command) : (app.command || []);
        const newCommand = app.newCommand && app.newCommand.length > 0
            ? app.newCommand : command;
        const pinnedApp = {
            key: "pinned:" + id,
            name: entry && entry.name ? entry.name : app.name,
            entryId: entry ? entry.id + ".desktop" : (app.entryId || id + ".desktop"),
            icon: entry && entry.icon ? entry.icon : app.icon,
            matches: root.matchesFor(app, id),
            command: command,
            newCommand: newCommand,
            pinned: true
        };
        root.savePinned(root.pinnedApps.concat([pinnedApp]));
    }

    function unpinApp(app) {
        const id = root.appId(app);
        if (!id)
            return;
        const next = [];
        for (let i = 0; i < root.pinnedApps.length; ++i) {
            if (!root.matchesApp(root.pinnedApps[i], id))
                next.push(root.pinnedApps[i]);
        }
        if (next.length !== root.pinnedApps.length)
            root.savePinned(next);
    }

    function openAppMenu(app, anchorItem) {
        if (!app || !anchorItem)
            return;
        const id = root.appId(app);
        const openId = appMenu.app ? root.appId(appMenu.app) : "";
        if (appMenu.opened && id && id === openId) {
            appMenu.close();
            return;
        }
        if (appMenu.opened)
            appMenu.close();
        const idx = root.pinnedIndexOf(app);
        appMenu.app = app;
        appMenu.entry = root.desktopEntry(app);
        appMenu.pinned = idx >= 0;
        appMenu.running = root.countFor(app) > 0;
        appMenu.canMovePrev = idx > 0;
        appMenu.canMoveNext = idx >= 0 && idx < root.pinnedApps.length - 1;
        appMenu.anchorItem = anchorItem;
        Qt.callLater(function() { appMenu.open(); });
    }

    function countFor(app) {
        let count = 0;
        const rows = root.windows || [];
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i];
            if (windowRowUsable(row) && root.matchesApp(app, row.appId))
                ++count;
        }
        return count;
    }

    function isFocused(app) {
        return root.matchesApp(app, root.activeAppId);
    }

    function displayName(appId) {
        let name = root.normalizeId(appId);
        if (name.indexOf("org.kde.") === 0)
            name = name.substring(8);
        name = name.replace(/[._-]+/g, " ").trim();
        return name ? name.charAt(0).toUpperCase() + name.slice(1) : appId;
    }

    function targetIdsFor(app) {
        const ids = [];
        const entry = root.desktopEntry(app);
        const candidates = [app.focusId, app.entryId]
            .concat(app.matches || []);
        if (entry) {
            candidates.push(entry.id);
            candidates.push(entry.id + ".desktop");
            if (entry.startupClass)
                candidates.push(entry.startupClass);
        }
        for (let i = 0; i < candidates.length; ++i) {
            const id = root.normalizeId(candidates[i]);
            if (id && ids.indexOf(id) === -1)
                ids.push(id);
        }
        return ids;
    }

    function activateApp(app) {
        const ids = root.targetIdsFor(app);
        if (ids.length === 0)
            return;
        windowActionProcess.target = ids.join("|");
        windowActionProcess.active = root.activeAppId;
        if (windowActionProcess.running) {
            windowActionProcess.running = false;
            Qt.callLater(function() {
                windowActionProcess.running = true;
            });
            return;
        }
        windowActionProcess.running = true;
    }

    function closeApp(app) {
        const ids = root.targetIdsFor(app);
        if (ids.length === 0)
            return;
        closeAppProcess.target = ids.join("|");
        if (closeAppProcess.running) {
            closeAppProcess.running = false;
            Qt.callLater(function() {
                closeAppProcess.running = true;
            });
            return;
        }
        closeAppProcess.running = true;
    }

    function launch(app, newInstance) {
        if (!newInstance && root.countFor(app) > 0) {
            root.activateApp(app);
            return;
        }
        const command = newInstance ? app.newCommand : app.command;
        if (command && command.length > 0) {
            Quickshell.execDetached(
                ["systemd-run", "--user", "--scope", "--collect"].concat(command));
            return;
        }
        // Respaldo sin comando resuelto: kabuto-wm open-app resuelve el
        // .desktop en las rutas de aplicaciones y lo lanza fuera del
        // cgroup de la shell.
        if (app.entryId)
            Quickshell.execDetached(["kabuto-wm", "open-app", app.entryId]);
    }
}
