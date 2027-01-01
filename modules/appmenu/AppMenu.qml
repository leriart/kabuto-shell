import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "EmojiData.js" as EmojiData
import "InputMode.js" as InputMode
import "Calculator.js" as Calculator
import "AppMenuLogic.js" as AppMenuLogic
import "LauncherActions.js" as LauncherActions
import "WindowSearch.js" as WindowSearch
import "SearchKeys.js" as SearchKeys
import "../dock/DockEntries.js" as DockEntries

// Menú central de aplicaciones. La tarjeta vive en una capa overlay para que
// la búsqueda reciba el teclado sin pelearse con la barra ni con el dock.
PanelWindow {
    id: root

    required property var menuState
    property var clipboardHistory: null
    // Ventanas abiertas publicadas por ActiveWindowService; el spotlight las
    // busca con el prefijo @ y las enfoca con kabuto-wm window-focus.
    property var windows: []

    // La galería de fondos pide abrir su panel de configuración (categoría
    // Fondos del submenú) cuando todavía no hay carpetas.
    signal wallpaperSettingsRequested()
    // Pantalla que instancia este menú (la de su barra). Se pasa como valor
    // plano: la propiedad `screen` de la ventana se re-resuelve al
    // mapearse y, si `visible` depende de ella, Qt avisa de un ciclo.
    required property var menuScreen

    readonly property bool opened: menuState ? menuState.opened : false
    // El Loader de la barra monta esta ventana al abrir. Sin `armed` nacería
    // ya con `active` en true y los Behavior de entrada no tendrían ninguna
    // transición que animar; se enciende un turno después del montaje.
    property bool armed: false
    readonly property bool active: armed && opened
        && menuState.activeScreen === root.menuScreen
    property bool closing: false

    readonly property int animDuration: 220
    // Lenguaje unificado de apertura/cierre (ver tests/test_menus_animacion.py):
    // abrir y cerrar en fundido con OutQuart; sin deslizamiento desde abajo.
    readonly property int animOpen: 260
    readonly property int animClose: 170
    readonly property int cardWidth: {
        const vw = root.menuScreen ? root.menuScreen.width : 1920;
        const limit = Math.max(280, vw - 16);
        if (HandheldMode.enabled)
            return Math.min(limit, Math.max(280, Math.round(vw * 0.94)));
        return Math.min(860, limit,
            Math.max(Math.min(640, limit), Math.round(vw * 0.60)));
    }
    readonly property int cardHeight: {
        const vh = root.menuScreen ? root.menuScreen.height : 1080;
        const limit = Math.max(360, vh - 16);
        if (HandheldMode.enabled)
            return Math.min(limit, Math.max(360, Math.round(vh * 0.92)));
        return Math.min(620, limit,
            Math.max(Math.min(460, limit), Math.round(vh * 0.62)));
    }
    // Columna reservada para el rail (margen + barra). La barra mide
    // railWidth - 2 * railInset de ancho; baja railInset para pegarla más al
    // borde del menú o sube railWidth para hacerla más ancha.
    readonly property int railWidth: HandheldMode.enabled ? 84 : 60
    readonly property int railInset: 8
    // Radio de la tarjeta: 24 en kabuto (16 + 8), 22 en Liquid Glass
    // (14 + 8) y 0 en los perfiles rectos (Dotsquared, Retro).
    readonly property int cardRadius: Theme.roundness === 0 ? 0 : Theme.roundness + 8
    // En modo touch/handheld los controles de la cabecera y las filas del
    // spotlight crecen para pulsarse con el pulgar; el resto del shell sigue
    // igual cuando el modo está apagado.
    readonly property bool touchLayout: HandheldMode.enabled
    readonly property int contentSideMargin: root.touchLayout ? 16 : 20
    readonly property int contentVerticalMargin: root.touchLayout ? 14 : 18
    readonly property int contentWidth:
        root.cardWidth - root.railWidth - 2 * root.contentSideMargin
    readonly property int topBarHeight: HandheldMode.enabled ? 56 : 46
    readonly property int topButtonSize: HandheldMode.enabled ? 44 : 38
    readonly property int modeTabHeight: HandheldMode.enabled ? 46 : 38
    readonly property int modeTabIconSize: HandheldMode.enabled ? 16 : 14
    readonly property int modeTabFontSize: HandheldMode.enabled ? 12 : 11
    readonly property int scopeChipHeight: HandheldMode.enabled ? 36 : 26
    readonly property int spotlightRowHeight: HandheldMode.enabled ? 58 : 48
    readonly property int spotlightBestHeight: HandheldMode.enabled ? 74 : 64
    readonly property string mode: menuState ? menuState.mode : "apps"
    readonly property string category: menuState ? menuState.category : "all"

    readonly property string configHome: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const home = Quickshell.env("HOME") || "";
        return (xdg && xdg.length > 0) ? xdg : home + "/.config";
    }
    readonly property string pinsPath: configHome + "/kabuto/dock.json"
    readonly property string usagePath: configHome + "/kabuto/appmenu.json"

    property int appRevision: 0
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            // El escaneo de .desktop termina después de abrir el menú.
            root.appRevision += 1;
        }
    }

    readonly property var allApps: {
        root.appRevision;
        const entries = DesktopEntries.applications
            ? DesktopEntries.applications.values
            : [];
        return root.filterApps(entries, "all", "");
    }
    readonly property var filteredApps: {
        // DesktopEntries se llena de forma asíncrona al arrancar; la
        // revisión fuerza una lectura nueva cada vez que se abre el menú.
        root.appRevision;
        // Al abrir sin categoría ni búsqueda, la lista filtrada es idéntica a
        // allApps: se reutiliza para no ordenar y deduplicar dos veces.
        if (root.category === "all"
                && String(searchInput.text || "").trim().length === 0)
            return root.applyHidden(root.allApps);
        const entries = DesktopEntries.applications
            ? DesktopEntries.applications.values
            : [];
        return root.applyHidden(root.filterApps(entries, root.category, searchInput.text));
    }
    // Categorías de emojis: Todo, Recientes y los grupos del catálogo.
    property string emojiGroup: "all"
    readonly property var emojiCategories: {
        if (root.mode !== "emoji")
            return [];
        const list = [
            { key: "all", label: "Todos" },
            { key: "recent", label: "Recientes" }
        ];
        const names = EmojiData.groupNames();
        for (let i = 0; i < names.length; ++i)
            list.push({ key: names[i], label: names[i] });
        return list;
    }
    readonly property var recentEmojis: {
        const list = usageAdapter.recentEmojis;
        return list && typeof list.length === "number" ? list : [];
    }
    readonly property var filteredEmojis: {
        // La rejilla de emojis no está montada en otras pestañas: no se
        // construye el catálogo ni se busca hasta entrar en su modo.
        if (root.mode !== "emoji")
            return [];
        if (root.emojiGroup === "recent")
            return EmojiData.recent(root.recentEmojis, searchInput.text);
        return EmojiData.search(searchInput.text,
            root.emojiGroup === "all" ? "" : root.emojiGroup);
    }
    readonly property var clipboardItems: root.clipboardHistory
        ? root.clipboardHistory.items
        : []
    readonly property var filteredClipboard: root.mode === "clipboard"
        ? root.filterClipboard(root.clipboardItems, searchInput.text)
        : []

    readonly property int appsAreaWidth:
        root.contentWidth - (HandheldMode.enabled ? 28 : 22)
    readonly property int appColumns: Math.max(3,
        Math.floor(root.appsAreaWidth / 142))
    readonly property int appCellWidth: Math.floor(
        root.appsAreaWidth / root.appColumns)
    readonly property int appCellHeight: HandheldMode.enabled ? 124 : 108
    readonly property int emojiColumns: Math.max(4,
        Math.floor(root.contentWidth / (HandheldMode.enabled ? 62 : 54)))
    readonly property int emojiCellWidth: Math.floor(root.contentWidth / root.emojiColumns)
    readonly property int emojiCellHeight: HandheldMode.enabled ? 60 : 52

    readonly property var categories: [
        { key: "all",         icon: "apps",       label: "Todas" },
        { key: "development", icon: "code",       label: "Desarrollo" },
        { key: "graphics",    icon: "palette",    label: "Gráficos" },
        { key: "internet",    icon: "globe",      label: "Internet" },
        { key: "multimedia",  icon: "multimedia", label: "Multimedia" },
        { key: "office",      icon: "office",     label: "Oficina" },
        { key: "games",       icon: "games",      label: "Juegos" },
        { key: "system",      icon: "system",     label: "Sistema" },
        { key: "utilities",   icon: "utilities",  label: "Utilidades" },
        { key: "other",       icon: "other",      label: "Otras" }
    ]
    readonly property var modeTabs: [
        { key: "apps",       icon: "apps",      label: "Apps" },
        { key: "emoji",      icon: "emoji",     label: "Emojis" },
        { key: "clipboard",  icon: "clipboard", label: "Portapapeles" },
        { key: "wallpapers", icon: "wallpaper", label: "Fondos" }
    ]
    readonly property var searchScopes: [
        { key: "all",       label: "Todo" },
        { key: "apps",      label: "Apps" },
        { key: "windows",   label: "Ventanas" },
        { key: "emoji",     label: "Emojis" },
        { key: "clipboard", label: "Portapapeles" },
        { key: "files",     label: "Archivos" },
        { key: "actions",   label: "Acciones" }
    ]
    readonly property var searchHints: [
        { key: "<", label: "emojis" },
        { key: "=", label: "calcular" },
        { key: ">", label: "portapapeles" },
        { key: "/", label: "archivos" },
        { key: ":", label: "acciones" },
        { key: "@", label: "ventanas" }
    ]

    // Vista de la pestaña Apps: la cuadrícula de la imagen de diseño o la
    // lista con panel de detalle. Se recuerda mientras la shell sigue viva.
    property string appsView: "grid"
    // Buscador tipo spotlight (se activa al escribir en Apps).
    property string spotlightScope: "all"
    property int spotlightIndex: 0
    property var fileResults: []
    property string fileQuery: ""
    // Búsqueda de archivos con generación: el stdout de un proceso cancelado
    // o antiguo nunca puede aceptarse como resultado de la consulta nueva.
    property var fileSearchPending: null
    property int fileSearchGeneration: 0
    property int fileSearchRunningGeneration: 0
    property string fileSearchRunningQuery: ""
    property bool fileSearchBusy: false
    // Apertura de ubicación: también serializada para no reiniciar el
    // Process en el mismo tick en que se cancela el anterior.
    property var locationPending: null
    property bool locationBusy: false
    property int usageStamp: 0
    property bool usageFileEnsureTried: false
    // Caché de haystacks normalizados de .desktop por revisión del catálogo.
    // Se muta en sitio para no invalidar los bindings que leen las listas.
    property var appSearchCache: ({ revision: -1, byId: {} })

    // Menú flotante de un tile de la cuadrícula (clic derecho). Guarda la
    // entrada y el rectángulo del tile llevado a coordenadas de la tarjeta,
    // igual que los FloatingMenu de Configs rápidas flotan sobre su
    // disparador. Nulo = cerrado.
    property var tileMenuEntry: null
    // Mantiene el contenido del menú durante el fundido de cierre: la entrada
    // se limpia cuando ya es invisible, no al pulsar.
    property bool tileMenuShown: false
    property rect tileMenuAnchor: Qt.rect(0, 0, 0, 0)
    readonly property var tileMenuActions: root.quickActionsFor(root.tileMenuEntry)
    // En pantallas estrechas las pestañas muestran sólo su icono para que el
    // buscador no se colapse cuando también está el botón de apps ocultas.
    readonly property bool compactHeader: !root.touchLayout
        && root.contentWidth < 660
    property int recentHoverIndex: -1
    // Confirmación en dos pasos para limpiar el portapapeles.
    property bool clipboardConfirmClear: false
    // Las entradas fijadas se conservan al limpiar y quedan exentas del tope
    // del historial.
    readonly property bool clipboardHasPinned: {
        if (root.mode !== "clipboard")
            return false;
        const list = root.clipboardItems || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].pinned === true)
                return true;
        }
        return false;
    }

    // Categoría bajo el puntero. Se cuenta el movimiento desde que se abre el
    // menú: la tarjeta crece al aparecer y puede quedar debajo del puntero sin
    // que nadie haya señalado nada.
    property string railHovered: ""
    property var railStart: null
    property bool railMoved: false
    readonly property string railTarget: AppMenuLogic.railTarget(root.railHovered, {
        enabled: ShellLayout.appMenuHover && root.active,
        moved: root.railMoved,
        mode: root.mode,
        current: root.category,
        text: searchInput.text,
        menuOpen: root.tileMenuEntry !== null
    })
    onRailTargetChanged: {
        if (root.railTarget !== "")
            railTimer.restart();
        else
            railTimer.stop();
    }

    function noteRailPointer(position) {
        if (root.railMoved)
            return;
        if (root.railStart === null)
            root.railStart = Qt.point(position.x, position.y);
        else if (Math.abs(position.x - root.railStart.x)
                + Math.abs(position.y - root.railStart.y) >= 4)
            root.railMoved = true;
    }

    // Espera corta: ir en diagonal hacia las apps cruza otras categorías.
    Timer {
        id: railTimer
        interval: 120
        onTriggered: {
            if (root.railTarget !== "")
                root.selectCategory(root.railTarget);
        }
    }

    // Apps ocultas de la cuadrícula: sus ids viven en
    // ~/.config/kabuto/hidden-apps.json. Ctrl+H con el menú abierto las
    // enseña otra vez, al final y atenuadas, para poder recuperarlas.
    readonly property string hiddenPath: root.configHome + "/kabuto/hidden-apps.json"
    property bool showHidden: false
    readonly property var hiddenApps: {
        const list = hiddenAdapter.hidden;
        return list && typeof list.length === "number" ? list : [];
    }

    // Cualquier cambio de contexto cierra el menú flotante del tile y
    // cancela la confirmación de borrado del portapapeles.
    onModeChanged: {
        root.clipboardConfirmClear = false;
        root.closeTileMenu();
        // El cambio de pestaña desde la barra (sin pasar por selectMode)
        // también deja la búsqueda y la selección en un estado limpio: si no,
        // volver de Fondos a Apps conservaba la consulta de fondos y abría el
        // spotlight filtrado en vez de la cuadrícula.
        root.cancelFileSearch();
        searchInput.text = "";
        root.spotlightIndex = 0;
        root.spotlightScope = "all";
        root.fileResults = [];
        root.fileQuery = "";
        root.resetSelection();
        emojiGrid.currentIndex = 0;
        emojiGrid.positionViewAtBeginning();
        clipboardList.currentIndex = 0;
        clipboardList.positionViewAtBeginning();
        spotlightList.positionViewAtBeginning();
        if (root.mode === "wallpapers")
            root.refreshWallpapers();
        Qt.callLater(function() {
            if (root.active)
                VirtualKeyboard.focusSilently(searchInput);
        });
    }
    onCategoryChanged: root.closeTileMenu()
    onAppsViewChanged: root.closeTileMenu()
    onSpotlightActiveChanged: root.closeTileMenu()
    onActiveChanged: {
        if (!root.active) {
            root.clipboardConfirmClear = false;
            root.closeTileMenu();
            root.showHidden = false;
            root.recentHoverIndex = -1;
            VirtualKeyboard.hide();
        }
    }

    readonly property var queryInfo: AppMenuLogic.parseQuery(searchInput.text)
    readonly property string effectiveScope: root.queryInfo.scope !== ""
        ? root.queryInfo.scope : root.spotlightScope
    readonly property bool spotlightActive: root.mode === "apps"
        && root.queryInfo.text.length > 0
    readonly property var spotlightItems: root.spotlightActive
        ? root.buildSpotlight() : []
    readonly property int spotlightCount: root.spotlightItems.length
    readonly property int safeSpotlightIndex: Math.max(0,
        Math.min(root.spotlightIndex, root.spotlightCount - 1))
    readonly property var selectedApp: root.filteredApps[root.safeIndex] || null
    readonly property var letterIndexes:
        (root.mode === "apps" && !root.spotlightActive && root.appsView === "grid")
            ? AppMenuLogic.letterIndexes(root.filteredApps) : []
    readonly property string currentLetter: root.letterForName(
        root.filteredApps[root.safeIndex]
            ? root.filteredApps[root.safeIndex].name : "")

    readonly property var pinnedApps: {
        const list = pinsAdapter.pinned;
        return list && typeof list.length === "number" ? list : [];
    }
    readonly property var launches: {
        const list = usageAdapter.launches;
        return list && typeof list.length === "number" ? list : [];
    }
    readonly property var recentApps: {
        if (root.mode !== "apps" || root.spotlightActive
                || root.appsView !== "grid" || root.category !== "all")
            return [];
        const ids = AppMenuLogic.recentIds(root.launches, 5);
        const result = [];
        for (let i = 0; i < ids.length; ++i) {
            const entry = root.findAppById(ids[i]);
            if (entry && !root.isHidden(entry))
                result.push(entry);
        }
        return result;
    }

    FileView {
        id: pinsFile
        path: root.pinsPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.adoptPinnedDefaults()
        onLoadFailed: root.adoptPinnedDefaults()

        JsonAdapter {
            id: pinsAdapter
            property var pinned: []
            // Las mismas claves y defaults que leen y escriben Dock.qml e
            // IntegratedDock.qml: si no se declaran aquí, writeAdapter() las
            // borraría de dock.json al anclar/desanclar desde el lanzador.
            property bool dockPinned: false
            property real dockScale: 1.0
            property bool dockRecolor: true
            property real dockRecolorStrength: 1.0
            property string dockIconStyle: "auto"
        }
    }

    FileView {
        id: usageFile
        path: root.usagePath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: {
            // Solo se crea el archivo si falta; si ya existe no se lanza un
            // ensure en cada apertura del lanzador. El intento se hace una vez
            // para no entrar en bucle si el archivo existe pero no es válido.
            if (!root.usageFileEnsureTried) {
                root.usageFileEnsureTried = true;
                Qt.callLater(function() {
                    if (!ensureUsageFile.running)
                        ensureUsageFile.running = true;
                });
            }
        }

        JsonAdapter {
            id: usageAdapter
            property var launches: []
            // Vista elegida (cuadrícula o lista): se recuerda entre aperturas.
            property string appsView: "grid"
            // Últimos emojis insertados (más reciente primero, sin repetir).
            property var recentEmojis: []
        }
    }

    Connections {
        target: usageFile
        function onLoaded() {
            root.usageFileEnsureTried = false;
            root.appsView = usageAdapter.appsView === "list" ? "list" : "grid";
        }
    }

    // Ids de las apps que el usuario escondió de la cuadrícula. Mismo
    // trato que los anclados: archivo propio, vigilado y con escritura
    // atómica para que la shell viva en otra sesión no lo corrompa.
    FileView {
        id: hiddenFile
        path: root.hiddenPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: hiddenAdapter
            property var hidden: []
        }
    }

    // Crea la carpeta y el archivo de uso si FileView no encontró el archivo.
    Process {
        id: ensureUsageFile
        running: false
        command: [
            "kabuto-state", "ensure", root.usagePath,
            '{"launches":[],"appsView":"grid"}'
        ]
        onExited: {
            usageFile.reload();
            root.usageStamp += 1;
        }
    }

    function normalizeId(id) {
        return AppMenuLogic.normalizeId(id);
    }

    function cleanCommand(command) {
        const result = [];
        const list = command && typeof command.length === "number" ? command : [];
        for (let i = 0; i < list.length; ++i) {
            const arg = String(list[i]);
            if (arg.indexOf("@@") !== 0)
                result.push(arg);
        }
        return result;
    }

    // Si dock.json aún no existe o no trae la lista "pinned", las ancladas de
    // fábrica son las mismas que usan Dock.qml e IntegratedDock.qml.
    function adoptPinnedDefaults() {
        let hasList = false;
        try {
            const raw = String(pinsFile.text() || "").trim();
            if (raw.length > 0) {
                const parsed = JSON.parse(raw);
                hasList = parsed !== null && Array.isArray(parsed.pinned);
            }
        } catch (error) {
            hasList = false;
        }
        if (!hasList)
            pinsAdapter.pinned = DockEntries.defaultPinnedApps();
    }

    function entryIcon(entry) {
        const raw = entry && entry.icon ? String(entry.icon) : "";
        const found = IconResolver.resolved(raw);
        if (found && found.length > 0)
            return found;
        return IconResolver.source("application-x-executable", "application-x-executable");
    }

    function entryName(entry) {
        return entry && entry.name ? String(entry.name) : "";
    }

    function findAppById(id) {
        const key = root.normalizeId(id);
        if (!key)
            return null;
        for (let i = 0; i < root.allApps.length; ++i) {
            const entry = root.allApps[i];
            if (entry && AppMenuLogic.idsMatch(entry.id, id))
                return entry;
        }
        return null;
    }

    function categoryLabel(entry) {
        if (!entry)
            return "";
        for (let i = 0; i < root.categories.length; ++i) {
            const item = root.categories[i];
            if (item.key === "all")
                continue;
            if (root.categoryMatches(entry, item.key))
                return item.label;
        }
        return "Otras";
    }

    function entrySubtitle(entry) {
        if (!entry)
            return "";
        const parts = [];
        const generic = entry.genericName ? String(entry.genericName).trim() : "";
        const category = root.categoryLabel(entry);
        if (generic.length > 0)
            parts.push(generic);
        if (category.length > 0)
            parts.push(category);
        return parts.join(" · ");
    }

    function letterForName(value) {
        let name = String(value || "").trim().toUpperCase();
        let letter = name.charAt(0);
        if (!/[A-ZÁÉÍÓÚÜÑ]/.test(letter))
            return "#";
        if ("ÁÀÄÂ".indexOf(letter) !== -1) return "A";
        if ("ÉÈËÊ".indexOf(letter) !== -1) return "E";
        if ("ÍÌÏÎ".indexOf(letter) !== -1) return "I";
        if ("ÓÒÖÔ".indexOf(letter) !== -1) return "O";
        if ("ÚÙÜÛ".indexOf(letter) !== -1) return "U";
        return letter;
    }

    function statsFor(entry) {
        root.usageStamp;
        return AppMenuLogic.usageStats(root.launches,
            entry && entry.id ? entry.id : "", Date.now() / 1000);
    }

    function usageSummary(entry) {
        if (!entry)
            return "";
        const stats = root.statsFor(entry);
        const base = AppMenuLogic.lastUsedLabel(stats.lastUsed, Date.now() / 1000);
        if (stats.week > 0) {
            return base + " · " + stats.week
                + (stats.week === 1 ? " vez esta semana" : " veces esta semana");
        }
        return base;
    }

    function recordLaunch(entry) {
        if (!entry || !entry.id)
            return;
        const list = (root.launches && root.launches.length
            ? root.launches : []).slice();
        list.push({ id: String(entry.id), ts: Date.now() / 1000 });
        while (list.length > 400)
            list.shift();
        usageAdapter.launches = list;
        usageFile.writeAdapter();
        root.usageStamp += 1;
    }

    function setAppsView(value) {
        const next = value === "list" ? "list" : "grid";
        if (root.appsView === next)
            return;
        root.appsView = next;
        usageAdapter.appsView = next;
        usageFile.writeAdapter();
    }

    function recordEmoji(char) {
        const emoji = String(char || "");
        if (emoji.length === 0)
            return;
        const list = [];
        list.push(emoji);
        const current = root.recentEmojis;
        for (let i = 0; i < current.length && list.length < 24; ++i) {
            const value = String(current[i] || "");
            if (value.length > 0 && list.indexOf(value) === -1)
                list.push(value);
        }
        usageAdapter.recentEmojis = list;
        usageFile.writeAdapter();
    }

    function selectEmojiGroup(key) {
        const next = String(key || "all");
        if (root.emojiGroup === next)
            return;
        root.emojiGroup = next;
        emojiGrid.currentIndex = 0;
        emojiGrid.positionViewAtBeginning();
    }

    function isPinned(entry) {
        if (!entry || !entry.id)
            return false;
        for (let i = 0; i < root.pinnedApps.length; ++i) {
            const app = root.pinnedApps[i];
            if (!app)
                continue;
            const candidates = [app.entryId, app.key]
                .concat(app.matches || []);
            for (let j = 0; j < candidates.length; ++j) {
                let candidate = String(candidates[j] || "");
                if (candidate.indexOf("pinned:") === 0)
                    candidate = candidate.slice(7);
                if (AppMenuLogic.idsMatch(candidate, entry.id))
                    return true;
            }
        }
        return false;
    }

    function matchesForEntry(entry, id) {
        const result = [];
        const candidates = [id, entry ? entry.id : "",
            entry ? entry.startupClass : ""];
        for (let i = 0; i < candidates.length; ++i) {
            const value = root.normalizeId(candidates[i]);
            if (value && result.indexOf(value) === -1)
                result.push(value);
        }
        return result;
    }

    function savePinned(list) {
        pinsAdapter.pinned = list;
        pinsFile.writeAdapter();
    }

    function pinEntry(entry) {
        if (!entry || !entry.id || root.isPinned(entry))
            return;
        const id = String(entry.id);
        const key = root.normalizeId(id);
        const command = root.cleanCommand(entry.command || []);
        const pinnedApp = {
            key: "pinned:" + key,
            name: entry.name ? String(entry.name) : key,
            entryId: /\.desktop$/.test(id) ? id : id + ".desktop",
            icon: entry.icon ? String(entry.icon) : key,
            matches: root.matchesForEntry(entry, key),
            command: command,
            newCommand: command,
            pinned: true
        };
        root.savePinned(root.pinnedApps.concat([pinnedApp]));
    }

    function unpinEntry(entry) {
        if (!entry || !entry.id)
            return;
        const next = [];
        for (let i = 0; i < root.pinnedApps.length; ++i) {
            const app = root.pinnedApps[i];
            let match = false;
            if (app) {
                const candidates = [app.entryId, app.key]
                    .concat(app.matches || []);
                for (let j = 0; j < candidates.length; ++j) {
                    let candidate = String(candidates[j] || "");
                    if (candidate.indexOf("pinned:") === 0)
                        candidate = candidate.slice(7);
                    if (AppMenuLogic.idsMatch(candidate, entry.id)) {
                        match = true;
                        break;
                    }
                }
            }
            if (!match)
                next.push(app);
        }
        if (next.length !== root.pinnedApps.length)
            root.savePinned(next);
    }

    function togglePin(entry) {
        if (root.isPinned(entry))
            root.unpinEntry(entry);
        else
            root.pinEntry(entry);
    }

    // Abre el menú flotante anclado al tile pulsado: guarda el rectángulo
    // del tile llevado a coordenadas de contentArea (el padre de la burbuja,
    // no de la tarjeta: si no, la burbuja aparece desplazada por el ancho del
    // raíl y el margen superior del contenido).
    function openTileMenu(entry, tile) {
        if (!entry || !tile)
            return;
        const topLeft = contentArea.mapFromItem(tile, 0, 0);
        const bottomRight = contentArea.mapFromItem(
            tile, tile.width, tile.height);
        root.tileMenuAnchor = Qt.rect(
            topLeft.x, topLeft.y,
            bottomRight.x - topLeft.x, bottomRight.y - topLeft.y);
        // Cada app abre su menú desde arriba aunque el anterior quedara
        // desplazado por tener muchas acciones.
        tileMenuFlick.contentY = 0;
        root.tileMenuEntry = entry;
        root.tileMenuShown = true;
        tileMenuHideTimer.stop();
    }

    function closeTileMenu() {
        if (root.tileMenuEntry === null)
            return;
        root.tileMenuShown = false;
        tileMenuHideTimer.restart();
    }

    // Clave de orden alfabético que ignora acentos: así "Árbol" cae en la A
    // del índice y no después de la Z.
    function sortKey(value) {
        return AppMenuLogic.normalizeSearch(value);
    }

    // ── Apps ocultas ─────────────────────────────────────────────────
    // La lista guarda los ids tal cual llegaron; la comparación pasa por
    // AppMenuLogic.idsMatch, que tolera el ".desktop" con o sin extensión.
    function isHidden(entry) {
        if (!entry || !entry.id)
            return false;
        for (let i = 0; i < root.hiddenApps.length; ++i) {
            if (AppMenuLogic.idsMatch(root.hiddenApps[i], entry.id))
                return true;
        }
        return false;
    }

    function saveHidden(list) {
        hiddenAdapter.hidden = list;
        hiddenFile.writeAdapter();
    }

    function hideEntry(entry) {
        if (!entry || !entry.id || root.isHidden(entry))
            return;
        root.saveHidden(root.hiddenApps.concat([String(entry.id)]));
    }

    function unhideEntry(entry) {
        if (!entry || !entry.id)
            return;
        const next = [];
        for (let i = 0; i < root.hiddenApps.length; ++i) {
            const id = root.hiddenApps[i];
            if (!AppMenuLogic.idsMatch(id, entry.id))
                next.push(id);
        }
        if (next.length !== root.hiddenApps.length)
            root.saveHidden(next);
    }

    function toggleHide(entry) {
        if (root.isHidden(entry))
            root.unhideEntry(entry);
        else
            root.hideEntry(entry);
    }

    // Por defecto las ocultas no salen; con Ctrl+H vuelven al final de la
    // cuadrícula, atenuadas, para poder recuperarlas desde su menú.
    function applyHidden(list) {
        // Sin apps ocultas ni Ctrl+H no hay nada que separar: al abrir el
        // menú se evita recorrer y comparar toda la lista de apps.
        if (!root.showHidden && root.hiddenApps.length === 0)
            return list;
        const visible = [];
        const hidden = [];
        for (let i = 0; i < list.length; ++i) {
            const entry = list[i];
            if (entry && root.isHidden(entry))
                hidden.push(entry);
            else
                visible.push(entry);
        }
        return root.showHidden ? visible.concat(hidden) : visible;
    }

    function toggleHidden() {
        root.showHidden = !root.showHidden;
        root.closeTileMenu();
        root.resetSelection();
    }

    function quickActionsFor(entry) {
        const result = [];
        if (!entry)
            return result;
        const actions = entry.actions && typeof entry.actions.length === "number"
            ? entry.actions : [];
        for (let i = 0; i < actions.length; ++i) {
            const action = actions[i];
            if (!action || !action.name)
                continue;
            const command = root.cleanCommand(action.command || []);
            if (command.length === 0)
                continue;
            result.push({
                key: "action:" + (action.id || i),
                name: String(action.name),
                icon: action.icon || "window-new",
                action: action,
                command: []
            });
        }
        if (result.length === 0 && entry.command
                && root.cleanCommand(entry.command).length > 0) {
            result.push({
                key: "new-window",
                name: "Abrir nueva ventana",
                icon: "window-new",
                action: null,
                command: root.cleanCommand(entry.command)
            });
        }
        return result;
    }

    function launchAction(action, entry) {
        const command = root.cleanCommand(action && action.command
            ? action.command : []);
        if (command.length === 0)
            return;
        if (entry)
            root.recordLaunch(entry);
        root.close();
        Quickshell.execDetached(
            ["systemd-run", "--user", "--scope", "--collect"].concat(command));
    }

    function launchDetachedCommand(command, entry) {
        const args = root.cleanCommand(command || []);
        if (args.length === 0)
            return;
        if (entry)
            root.recordLaunch(entry);
        root.close();
        Quickshell.execDetached(
            ["systemd-run", "--user", "--scope", "--collect"].concat(args));
    }

    function saveImageClipboard(text) {
        if (text === undefined || text === null)
            return;
        Quickshell.clipboardText = String(text);
    }

    function openPath(path) {
        if (!path)
            return;
        root.close();
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "--collect",
            "xdg-open", String(path)]);
    }

    function openUrl(url) {
        if (!url)
            return;
        root.close();
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "--collect",
            "xdg-open", String(url)]);
    }

    function openEntryLocation(entry) {
        if (!entry || !entry.id)
            return;
        const id = String(entry.id).replace(/^application:/, "");
        if (!/^[A-Za-z0-9._-]+$/.test(id))
            return;
        root.close();
        // Conserva la extensión doble ("org.telegram.desktop.desktop"): se
        // prueba el id tal cual y también sin el último ".desktop", igual
        // que kabuto-wm open-app. Se abre fuera del cgroup para sobrevivir
        // a un reinicio de la shell.
        const script = [
            "id=\"$1\"",
            "[ -n \"$id\" ] || exit 1",
            "data_home=\"${XDG_DATA_HOME:-$HOME/.local/share}\"",
            "found=\"\"",
            "for candidate in \"$id\" \"${id%.desktop}\"; do",
            "  [ -n \"$candidate\" ] || continue",
            "  for dir in \"$data_home/applications\" /usr/local/share/applications /usr/share/applications \"$data_home/flatpak/exports/share/applications\" /var/lib/flatpak/exports/share/applications; do",
            "    if [ -f \"$dir/$candidate.desktop\" ]; then",
            "      found=\"$dir\"",
            "      break 2",
            "    fi",
            "  done",
            "done",
            "[ -n \"$found\" ] || exit 1",
            "if command -v systemd-run >/dev/null 2>&1 && [ -n \"${XDG_RUNTIME_DIR:-}\" ] && [ -d \"$XDG_RUNTIME_DIR/systemd\" ]; then",
            "  setsid systemd-run --user --scope --collect xdg-open \"$found\" >/dev/null 2>&1 </dev/null &",
            "else",
            "  setsid xdg-open \"$found\" >/dev/null 2>&1 </dev/null &",
            "fi"
        ].join("\n");
        const command = ["bash", "-c", script, "bash", id];
        if (root.locationBusy) {
            // No se reinicia el Process en el mismo tick: se guarda el
            // último destino y se lanza cuando termine el anterior.
            root.locationPending = command;
            if (locationProcess.running)
                locationProcess.running = false;
            return;
        }
        root.locationPending = null;
        root.locationBusy = true;
        locationProcess.command = command;
        locationProcess.running = true;
    }

    function fileName(path) {
        const value = String(path || "");
        const parts = value.split("/");
        return parts.length > 0 ? parts[parts.length - 1] : value;
    }

    function fileDir(path) {
        const value = String(path || "");
        const cut = value.lastIndexOf("/");
        return cut > 0 ? value.slice(0, cut) : "/";
    }

    function entryNameMatches(entry, query) {
        if (!entry)
            return false;
        const haystack = String(entry.name || "") + " "
            + String(entry.genericName || "") + " "
            + String(entry.comment || "") + " "
            + String(entry.id || "") + " "
            + String(entry.keywords || "");
        return AppMenuLogic.matchesTokens(haystack, query);
    }

    function rankSpotlightApps(query) {
        const list = root.filterApps(root.allApps, "all", query)
            .filter(function(entry) {
                return !root.isHidden(entry);
            });
        const q = AppMenuLogic.normalizeSearch(query).trim();
        function score(entry) {
            const name = AppMenuLogic.normalizeSearch(
                entry && entry.name ? entry.name : "");
            if (name === q)
                return 0;
            if (name.indexOf(q) === 0)
                return 1;
            if (name.indexOf(q) !== -1)
                return 2;
            const generic = AppMenuLogic.normalizeSearch(
                entry && entry.genericName ? entry.genericName : "");
            if (generic.indexOf(q) === 0)
                return 3;
            return 4;
        }
        list.sort(function(a, b) {
            const diff = score(a) - score(b);
            if (diff !== 0)
                return diff;
            const left = root.sortKey(a && a.name ? a.name : "");
            const right = root.sortKey(b && b.name ? b.name : "");
            return left < right ? -1 : (left > right ? 1 : 0);
        });
        return list;
    }

    function spotlightActionLabel(item) {
        if (!item)
            return "Abrir";
        if (item.kind === "calc")
            return "Copiar";
        if (item.kind === "emoji")
            return "Insertar";
        if (item.kind === "clipboard")
            return "Copiar";
        if (item.kind === "system")
            return "Ejecutar";
        if (item.kind === "window")
            return "Enfocar";
        return "Abrir";
    }

    function windowIconSource(appId) {
        const raw = String(appId || "").trim();
        if (raw.length === 0)
            return IconResolver.source("application-x-executable",
                "application-x-executable");
        const found = IconResolver.appIcon(raw);
        if (found && found.length > 0)
            return found;
        return IconResolver.source(raw, "application-x-executable");
    }

    function focusWindow(item) {
        if (!item || !item.uuid)
            return;
        root.close();
        Quickshell.execDetached(["kabuto-wm", "window-focus", String(item.uuid)]);
    }

    function spotlightIconSource(item) {
        if (!item)
            return IconResolver.source("application-x-executable",
                "application-x-executable");
        if (item.kind === "app")
            return root.entryIcon(item.entry);
        if (item.kind === "window")
            return root.windowIconSource(item.appId);
        if (item.kind === "calc")
            return IconResolver.source("accessories-calculator", "application-x-executable");
        if (item.kind === "clipboard")
            return IconResolver.source("xclipboard", "application-x-executable");
        if (item.kind === "file")
            return IconResolver.source("text-x-generic", "application-x-executable");
        if (item.icon)
            return IconResolver.source(item.icon, "application-x-executable");
        return IconResolver.source("application-x-executable",
            "application-x-executable");
    }

    function buildSpotlight() {
        if (!root.spotlightActive)
            return [];
        const info = root.queryInfo;
        const q = info.query;
        const scope = info.scope !== "" ? info.scope : root.spotlightScope;
        if (!q && scope !== "actions" && scope !== "windows")
            return [];

        const windowItems = [];
        if (scope === "windows" || (scope === "all" && q.length > 0)) {
            const windows = WindowSearch.search(root.windows || [], q,
                scope === "windows" ? 12 : 3);
            for (let i = 0; i < windows.length; ++i) {
                const row = windows[i];
                windowItems.push({
                    kind: "window",
                    section: "VENTANAS",
                    title: row.title,
                    subtitle: row.subtitle,
                    uuid: row.uuid,
                    appId: row.appId,
                    windowRow: row,
                    best: false
                });
            }
        }

        const systemItems = [];
        if (scope === "all" || scope === "actions") {
            const matches = LauncherActions.search(q,
                scope === "actions" ? 12 : 3);
            for (let i = 0; i < matches.length; ++i) {
                const action = matches[i];
                systemItems.push({
                    kind: "system",
                    section: "SISTEMA",
                    title: action.label,
                    subtitle: action.subtitle,
                    icon: action.icon,
                    systemAction: action,
                    best: false
                });
            }
        }

        if (scope === "calculator") {
            const calc = Calculator.compute(q);
            if (!calc.ok) {
                return [{
                    kind: "calc-error",
                    section: "CALCULADORA",
                    title: "Operación no válida",
                    subtitle: calc.error,
                    result: "",
                    icon: "accessories-calculator",
                    best: false
                }];
            }
            return [{
                kind: "calc",
                section: "CALCULADORA",
                title: calc.text,
                subtitle: info.text + " = " + calc.text,
                result: calc.text,
                icon: "accessories-calculator",
                best: true
            }];
        }

        const appItems = [];
        if (scope === "all" || scope === "apps") {
            const apps = root.rankSpotlightApps(q);
            const limit = scope === "apps" ? 18 : 7;
            for (let i = 0; i < apps.length && i < limit; ++i) {
                const entry = apps[i];
                appItems.push({
                    kind: "app",
                    section: "APLICACIONES",
                    title: root.entryName(entry),
                    subtitle: root.entrySubtitle(entry),
                    entry: entry,
                    best: false
                });
            }
        }

        const emojiItems = [];
        if (scope === "all" || scope === "emoji") {
            const emojis = EmojiData.search(q);
            const limit = scope === "emoji" ? 24 : 6;
            for (let i = 0; i < emojis.length && i < limit; ++i) {
                const emoji = emojis[i];
                emojiItems.push({
                    kind: "emoji",
                    section: "EMOJIS",
                    title: emoji.char + "   " + emoji.name,
                    subtitle: "Emoji · " + emoji.group,
                    char: emoji.char,
                    best: false
                });
            }
        }

        const clipItems = [];
        if (scope === "all" || scope === "clipboard") {
            const clips = root.filterClipboard(root.clipboardItems, q);
            const limit = scope === "clipboard" ? 12 : 3;
            for (let i = 0; i < clips.length && i < limit; ++i) {
                const item = clips[i];
                clipItems.push({
                    kind: "clipboard",
                    section: "PORTAPAPELES",
                    title: root.preview(item.text),
                    subtitle: (item.pinned === true ? "Fijada · " : "")
                        + "Portapapeles · " + root.formatTime(item.ts),
                    text: item.text,
                    best: false
                });
            }
        }

        const fileItems = [];
        if (scope === "files" && root.fileQuery === q) {
            for (let i = 0; i < root.fileResults.length && i < 20; ++i) {
                const path = String(root.fileResults[i] || "");
                if (!path)
                    continue;
                fileItems.push({
                    kind: "file",
                    section: "ARCHIVOS",
                    title: root.fileName(path),
                    subtitle: root.fileDir(path),
                    path: path,
                    icon: "text-x-generic",
                    best: false
                });
            }
        }

        const actionItems = [];
        if (scope === "all" || scope === "apps") {
            actionItems.push({
                kind: "action",
                section: "ACCIONES",
                title: "Buscar “" + q + "” en la web",
                subtitle: "Abrir en el navegador · DuckDuckGo",
                icon: "web-browser",
                url: "https://duckduckgo.com/?q=" + encodeURIComponent(q),
                best: false
            });
        }

        let best = null;
        if (appItems.length > 0)
            best = appItems[0];
        else if (windowItems.length > 0)
            best = windowItems[0];
        else if (emojiItems.length > 0)
            best = emojiItems[0];
        else if (clipItems.length > 0)
            best = clipItems[0];
        else if (fileItems.length > 0)
            best = fileItems[0];
        else if (systemItems.length > 0)
            best = systemItems[0];

        const result = [];
        if (best) {
            best.best = true;
            best.section = "MEJOR RESULTADO";
            result.push(best);
        }

        function appendSection(section, items) {
            for (let i = 0; i < items.length; ++i) {
                const item = items[i];
                if (item === best)
                    continue;
                item.best = false;
                item.section = section;
                result.push(item);
            }
        }

        appendSection("APLICACIONES", appItems);
        appendSection("VENTANAS", windowItems);
        appendSection("EMOJIS", emojiItems);
        appendSection("PORTAPAPELES", clipItems);
        appendSection("ARCHIVOS", fileItems);
        appendSection(scope === "actions" ? "ACCIONES" : "SISTEMA",
            systemItems);
        appendSection("ACCIONES", actionItems);
        return result;
    }

    function spotlightEmptyText() {
        const info = root.queryInfo;
        const scope = root.effectiveScope;
        const query = String(info.query || "").trim();
        if (scope === "calculator")
            return "Escribe una operación para calcularla";
        if (scope === "files") {
            if (fileSearchDebounce.running || fileSearchProcess.running
                    || root.fileSearchPending !== null
                    || root.fileSearchBusy)
                return "Buscando archivos…";
            if (query.length === 0)
                return "Escribe un nombre de archivo para buscar…";
            return "No hay archivos que coincidan";
        }
        if (scope === "emoji") {
            if (query.length === 0)
                return "Escribe para buscar emojis…";
            return "Ningún emoji coincide con la búsqueda";
        }
        if (scope === "clipboard") {
            if (root.clipboardItems.length === 0)
                return "El historial está vacío";
            if (query.length === 0)
                return "Escribe para buscar en el portapapeles…";
            return "No hay coincidencias en el portapapeles";
        }
        if (scope === "actions")
            return "No hay acciones que coincidan";
        if (scope === "windows") {
            if ((root.windows || []).length === 0)
                return "No hay ventanas abiertas";
            return "No hay ventanas que coincidan";
        }
        if (scope === "apps")
            return "No hay aplicaciones que coincidan";
        return "Sin resultados";
    }

    function launchSystemAction(action) {
        if (!action || !action.command || action.command.length === 0)
            return;
        root.close();
        if (action.overlayClose === true) {
            Quickshell.execDetached(
                ["kabuto-shell-ipc", "overlays", "close"]);
        }
        Quickshell.execDetached(
            ["systemd-run", "--user", "--scope", "--collect"]
                .concat(action.command));
    }

    function activateSpotlight(index) {
        const items = root.spotlightItems;
        if (!items || items.length === 0)
            return;
        const item = items[Math.max(0, Math.min(index, items.length - 1))];
        if (!item)
            return;
        if (item.kind === "app")
            root.launchEntry(item.entry);
        else if (item.kind === "emoji")
            root.insertEmoji(item.char);
        else if (item.kind === "clipboard")
            root.copyClipboard(item.text);
        else if (item.kind === "file")
            root.openPath(item.path);
        else if (item.kind === "calc") {
            Quickshell.clipboardText = String(item.result);
            root.close();
        } else if (item.kind === "system")
            root.launchSystemAction(item.systemAction);
        else if (item.kind === "window")
            root.focusWindow(item);
        else if (item.kind === "action")
            root.openUrl(item.url);
    }

    function selectSpotlightScope(scope) {
        const info = root.queryInfo;
        if (info.prefix !== "") {
            searchInput.text = info.query;
            root.spotlightScope = scope;
        } else {
            root.spotlightScope = scope;
        }
        root.spotlightIndex = 0;
        spotlightList.positionViewAtBeginning();
        root.scheduleFileSearch();
        Qt.callLater(function() {
            if (root.active)
                VirtualKeyboard.focusSilently(searchInput);
        });
    }

    function cancelFileSearch() {
        fileSearchDebounce.stop();
        root.fileSearchGeneration += 1;
        root.fileSearchPending = null;
        root.fileResults = [];
        root.fileQuery = "";
        if (fileSearchProcess.running)
            fileSearchProcess.running = false;
    }

    function scheduleFileSearch() {
        const info = AppMenuLogic.parseQuery(searchInput.text);
        const scope = info.scope !== "" ? info.scope : root.spotlightScope;
        if (root.mode !== "apps" || info.text.length === 0
                || scope !== "files" || !info.query) {
            root.cancelFileSearch();
            return;
        }
        fileSearchDebounce.restart();
    }

    function runFileSearch() {
        const info = AppMenuLogic.parseQuery(searchInput.text);
        const scope = info.scope !== "" ? info.scope : root.spotlightScope;
        if (root.mode !== "apps" || info.text.length === 0
                || scope !== "files" || !info.query) {
            root.cancelFileSearch();
            return;
        }
        root.fileSearchGeneration += 1;
        const generation = root.fileSearchGeneration;
        if (root.fileSearchBusy) {
            // Hay una búsqueda en marcha: se cancela y se arranca la última
            // pendiente cuando salga, nunca reiniciando el Process en el
            // mismo tick.
            root.fileSearchPending = { info: info, generation: generation };
            if (fileSearchProcess.running)
                fileSearchProcess.running = false;
            return;
        }
        root.startFileSearch(info, generation);
    }

    function startFileSearch(info, generation) {
        root.fileSearchPending = null;
        root.fileSearchRunningQuery = info.query;
        root.fileSearchRunningGeneration = generation;
        root.fileSearchBusy = true;
        fileSearchProcess.command = [
            "bash", "-c", root.fileSearchScript, "bash", info.query
        ];
        fileSearchProcess.running = true;
    }

    function resumeFileSearch() {
        const pending = root.fileSearchPending;
        root.fileSearchPending = null;
        if (pending && pending.generation === root.fileSearchGeneration) {
            root.startFileSearch(pending.info, pending.generation);
            return;
        }
        root.fileSearchBusy = false;
    }

    readonly property string fileSearchScript:
        "q=\"$1\"\n"
        + "case \"$q\" in \"\"|*$'\\n'*|*$'\\r'*) exit 0 ;; esac\n"
        + "[ -n \"${q//[[:space:]]/}\" ] || exit 0\n"
        + "home=\"${HOME%/}\"\n"
        + "declare -A seen=()\n"
        + "count=0\n"
        + "handle() {\n"
        + "  local p=\"$1\"\n"
        + "  [ -n \"$p\" ] || return 0\n"
        + "  case \"$p\" in \"$home\"/*) ;; *) return 0 ;; esac\n"
        + "  [ -e \"$p\" ] || return 0\n"
        + "  [ -z \"${seen[$p]+x}\" ] || return 0\n"
        + "  seen[\"$p\"]=1\n"
        + "  printf '%s\\n' \"$p\"\n"
        + "  count=$((count + 1))\n"
        + "  [ \"$count\" -lt 20 ]\n"
        + "}\n"
        + "baloo=\"\"\n"
        + "for tool in baloosearch6 baloosearch; do\n"
        + "  if command -v \"$tool\" >/dev/null 2>&1; then baloo=\"$tool\"; break; fi\n"
        + "done\n"
        + "if [ -n \"$baloo\" ]; then\n"
        + "  while IFS= read -r p; do handle \"$p\" || break; done < <(timeout 2 \"$baloo\" -l 20 -- \"$q\" 2>/dev/null)\n"
        + "fi\n"
        + "if [ \"$count\" -eq 0 ]; then\n"
        + "  while IFS= read -r p; do handle \"$p\" || break; done < <(timeout 2 find \"$HOME\" -maxdepth 4 \\( -name '.*' -o -name node_modules \\) -prune -o -type f -iname \"*$q*\" -print 2>/dev/null)\n"
        + "fi\n"
        + "exit 0\n"

    function selectCategory(key) {
        if (!root.menuState)
            return;
        root.menuState.mode = "apps";
        root.menuState.category = key;
        searchInput.text = "";
        root.spotlightIndex = 0;
        root.spotlightScope = "all";
        root.resetSelection();
        root.scheduleFileSearch();
        Qt.callLater(function() {
            if (root.active)
                VirtualKeyboard.focusSilently(searchInput);
        });
    }

    // Cursor único de la cuadrícula de apps. El teclado y el ratón ya no
    // llevan cada uno su propia posición: el estado (InputMode.js) recuerda
    // cuál de los dos lo manda, así que el último dispositivo usado toma el
    // control y el otro deja de robar la selección.
    property var selector: InputMode.initial()
    readonly property int selectedIndex: root.selector.cursor
    readonly property int appCount: root.filteredApps.length
    readonly property int safeIndex: Math.max(0,
        Math.min(root.selectedIndex, root.appCount - 1))

    function resetSelection() {
        root.selector = InputMode.transition(root.selector, { type: "reset" });
        root.syncGridCursor();
        if (appGrid.visible)
            appGrid.positionViewAtBeginning();
        if (appList.visible)
            appList.positionViewAtBeginning();
    }

    function chooseApp(index) {
        root.selector = InputMode.transition(root.selector,
            { type: "select", index: index });
        root.syncGridCursor();
    }

    // El puntero se ha movido por el menú. El recorrido se acumula y sólo al
    // superar el umbral el ratón vuelve a mandar: el temblor del puntero no
    // roba la selección del teclado.
    function notePointerPosition(x, y) {
        root.selector = InputMode.transition(root.selector,
            { type: "pointer", x: x, y: y });
        root.syncGridCursor();
    }

    // El puntero ha entrado en una tarjeta: con el ratón mandando el cursor
    // pasa a ella, con el teclado mandando sólo se anota.
    function noteHover(index) {
        root.selector = InputMode.transition(root.selector,
            { type: "hover", index: index });
        root.syncGridCursor();
    }

    function noteHoverExit(index) {
        root.selector = InputMode.transition(root.selector,
            { type: "hoverExit", index: index });
    }

    // Escribir en el buscador devuelve el control al teclado.
    function noteTyping() {
        root.selector = InputMode.transition(root.selector, { type: "text" });
    }

    // Aplica un atajo Readline del buscador. Sólo consume la tecla si
    // SearchKeys la reconoce; el resto sigue el camino normal del TextInput.
    function applySearchKey(event) {
        const result = SearchKeys.apply(searchInput.text,
            searchInput.cursorPosition, searchInput.selectionStart,
            searchInput.selectionEnd, event.key, event.modifiers);
        if (!result || result.handled !== true)
            return false;
        if (result.text !== searchInput.text)
            searchInput.text = result.text;
        if (result.selectionStart !== result.selectionEnd) {
            searchInput.select(result.selectionStart, result.selectionEnd);
        } else {
            searchInput.deselect();
            searchInput.cursorPosition = result.cursorPosition;
        }
        return true;
    }

    // Mantiene el currentIndex de la cuadrícula al día con el cursor.
    function syncGridCursor() {
        const index = root.safeIndex;
        if (appGrid.currentIndex !== index)
            appGrid.currentIndex = index;
        if (appList.currentIndex !== index)
            appList.currentIndex = index;
    }

    // Mueve la selección con las flechas. El foco se queda en el buscador
    // para poder seguir escribiendo.
    function moveAppSelection(direction) {
        const count = root.appCount;
        if (count === 0)
            return;
        const columns = root.appsView === "list"
            ? 1
            : Math.max(1, Math.floor(appGrid.width
                / Math.max(1, appGrid.cellWidth)));
        root.selector = InputMode.transition(root.selector, {
            type: "move",
            direction: direction,
            columns: columns,
            count: count
        });
        const index = root.safeIndex;
        root.syncGridCursor();
        if (appGrid.visible)
            appGrid.positionViewAtIndex(index, GridView.Contain);
        if (appList.visible)
            appList.positionViewAtIndex(index, ListView.Contain);
    }

    function moveSpotlight(direction) {
        if (root.spotlightCount === 0)
            return;
        const step = direction === "up" ? -1 : 1;
        root.spotlightIndex = Math.max(0,
            Math.min(root.spotlightIndex + step, root.spotlightCount - 1));
        spotlightList.positionViewAtIndex(root.spotlightIndex, ListView.Contain);
    }

    function jumpToLetter(index) {
        if (index < 0 || index >= root.appCount)
            return;
        root.chooseApp(index);
        appGrid.positionViewAtIndex(index, GridView.Beginning);
    }

    // Enter en el buscador: lanza la app seleccionada (o la emoji/entrada
    // de portapapeles que corresponda al modo).
    function activateSelection() {
        if (root.spotlightActive) {
            root.activateSpotlight(root.safeSpotlightIndex);
        } else if (root.mode === "apps") {
            const entry = root.filteredApps[root.safeIndex];
            if (entry)
                root.launchEntry(entry);
        } else if (root.mode === "emoji" && root.filteredEmojis.length > 0) {
            root.insertEmoji(root.filteredEmojis[0].char);
        } else if (root.mode === "clipboard" && root.filteredClipboard.length > 0) {
            root.copyClipboard(root.filteredClipboard[0].text);
        } else if (root.mode === "wallpapers") {
            wallpaperGallery.activateCurrent();
        }
    }

    // La galería de fondos relee el catálogo cada vez que se abre el launcher
    // o se entra en la pestaña Fondos (el singleton además observa sus
    // carpetas y el backend avisa al terminar).
    function refreshWallpapers() {
        // Si ya hay un escaneo en marcha no se encola otro: el resultado en
        // curso actualizará la galería en caliente al terminar.
        if (!WallpaperSettings.scanning)
            WallpaperSettings.refresh();
    }

    function moveWallpaperSelection(direction) {
        if (root.mode !== "wallpapers")
            return;
        wallpaperGallery.moveSelection(direction);
    }

    function selectMode(nextMode) {
        if (!root.menuState)
            return;
        root.menuState.mode = nextMode;
        if (nextMode === "apps")
            root.menuState.category = "all";
        if (nextMode === "wallpapers")
            root.refreshWallpapers();
        searchInput.text = "";
        root.spotlightIndex = 0;
        root.spotlightScope = "all";
        root.fileResults = [];
        root.fileQuery = "";
        root.resetSelection();
        emojiGrid.currentIndex = 0;
        emojiGrid.positionViewAtBeginning();
        clipboardList.currentIndex = 0;
        clipboardList.positionViewAtBeginning();
        spotlightList.positionViewAtBeginning();
        root.scheduleFileSearch();
        Qt.callLater(function() {
            if (root.active)
                VirtualKeyboard.focusSilently(searchInput);
        });
    }

    // Escape cierra primero lo que esté abierto encima (menú del tile o
    // lista de emojis/portapapeles en foco) antes de cerrar el lanzador.
    function dismiss() {
        if (root.tileMenuShown) {
            root.closeTileMenu();
            return;
        }
        if (emojiGrid.activeFocus || clipboardList.activeFocus) {
            VirtualKeyboard.focusSilently(searchInput);
            return;
        }
        root.close();
    }

    function close() {
        root.clipboardConfirmClear = false;
        VirtualKeyboard.hide();
        if (root.menuState)
            root.menuState.close();
    }

    function launchEntry(entry) {
        if (!entry)
            return;
        root.recordLaunch(entry);
        root.close();
        // Siempre por kabuto-wm open-app, aunque la entrada traiga
        // execute(): execute() lanza el proceso dentro del cgroup del
        // servicio y systemd se lo lleva al reiniciar la shell.
        // kabuto-wm open-app lo abre en su propio scope systemd para que
        // la app sobreviva al reinicio.
        if (entry.id) {
            // "gio launch" trata su argumento como una RUTA, no como un id
            // de .desktop: con "gio launch nuvio.desktop" busca
            // ./nuvio.desktop en el directorio actual y falla.
            // kabuto-wm open-app resuelve el archivo en las rutas de
            // aplicaciones (incluidas las de Flatpak) y le pasa la ruta
            // completa.
            const desktopId = String(entry.id);
            const withExtension = desktopId.endsWith(".desktop")
                ? desktopId
                : desktopId + ".desktop";
            Quickshell.execDetached(["kabuto-wm", "open-app", withExtension]);
        } else if (typeof entry.execute === "function") {
            // Sin id no hay .desktop que resolver: queda el método directo.
            entry.execute();
        }
    }

    function insertEmoji(emoji) {
        if (!emoji)
            return;
        root.recordEmoji(emoji);
        // wtype no puede mapear emojis a un keysym, así que se deja el emoji
        // en el portapapeles y se pega en la ventana que recupera el foco.
        // La espera y el pegado van en un proceso desacoplado: el menú se
        // desmonta al acabar el fundido (190 ms) y un Timer de QML moriría
        // antes del pegado (280 ms).
        Quickshell.clipboardText = emoji;
        root.close();
        Quickshell.execDetached([
            "bash", "-lc",
            "sleep 0.28; wtype -M ctrl -k v -m ctrl 2>/dev/null"
                + " || ydotool key 29:1 47:1 47:0 29:0"
        ]);
    }

    function copyClipboard(text) {
        if (text === undefined || text === null)
            return;
        Quickshell.clipboardText = String(text);
        root.close();
    }

    function clearClipboard() {
        if (root.clipboardHistory
                && typeof root.clipboardHistory.clear === "function")
            root.clipboardHistory.clear(root.clipboardHasPinned);
        root.clipboardConfirmClear = false;
    }

    // filterClipboard devuelve las entradas originales en el mismo orden; si
    // hay búsqueda, la posición visible ya no es la del historial. Esta ayuda
    // recupera el índice original para borrar la entrada correcta.
    function clipboardOriginalIndex(filteredIndex) {
        const filtered = root.filteredClipboard;
        const index = Number(filteredIndex);
        if (!isFinite(index) || Math.floor(index) !== index
                || index < 0 || index >= filtered.length)
            return -1;
        if (String(searchInput.text || "").trim().length === 0)
            return index;
        const item = filtered[index];
        const source = root.clipboardItems;
        for (let i = 0; i < source.length; ++i) {
            if (source[i] === item)
                return i;
        }
        for (let j = 0; j < source.length; ++j) {
            const candidate = source[j];
            if (candidate && item && candidate.text === item.text
                    && candidate.ts === item.ts)
                return j;
        }
        return -1;
    }

    function removeClipboard(filteredIndex) {
        root.clipboardConfirmClear = false;
        const original = root.clipboardOriginalIndex(filteredIndex);
        if (original < 0)
            return;
        if (root.clipboardHistory
                && typeof root.clipboardHistory.removeAt === "function")
            root.clipboardHistory.removeAt(original);
    }

    function toggleClipboardPin(filteredIndex) {
        root.clipboardConfirmClear = false;
        const original = root.clipboardOriginalIndex(filteredIndex);
        if (original < 0 || !root.clipboardHistory)
            return;
        const item = root.clipboardItems[original];
        if (!item)
            return;
        if (item.pinned === true) {
            if (typeof root.clipboardHistory.unpinAt === "function")
                root.clipboardHistory.unpinAt(original);
        } else if (typeof root.clipboardHistory.pinAt === "function") {
            root.clipboardHistory.pinAt(original);
        }
    }

    // Haystack normalizado de una app, cacheado por revisión del catálogo y
    // por id de entrada: teclear no vuelve a normalizar todos los .desktop.
    function appHaystack(entry) {
        if (!entry)
            return "";
        const cache = root.appSearchCache;
        if (cache.revision !== root.appRevision) {
            cache.revision = root.appRevision;
            cache.byId = {};
        }
        const id = entry.id === undefined || entry.id === null
            ? "" : String(entry.id);
        if (id.length > 0) {
            const cached = cache.byId[id];
            if (typeof cached === "string")
                return cached;
        }
        const haystack = AppMenuLogic.normalizeSearch(
            String(entry.name || "") + " "
            + String(entry.genericName || "") + " "
            + String(entry.comment || "") + " "
            + String(entry.id || "") + " "
            + String(entry.keywords || ""));
        if (id.length > 0)
            cache.byId[id] = haystack;
        return haystack;
    }

    function filterApps(entries, filter, query) {
        const list = entries && typeof entries.length === "number" ? entries : [];
        const q = AppMenuLogic.normalizeSearch(query).trim();
        const tokens = q.length > 0 ? q.split(/\s+/) : [];
        const result = [];

        for (let i = 0; i < list.length; ++i) {
            const entry = list[i];
            if (!entry || entry.noDisplay)
                continue;
            if (!root.categoryMatches(entry, filter))
                continue;
            if (tokens.length > 0) {
                const haystack = root.appHaystack(entry);
                let matches = true;
                for (let t = 0; t < tokens.length; ++t) {
                    if (haystack.indexOf(tokens[t]) === -1) {
                        matches = false;
                        break;
                    }
                }
                if (!matches)
                    continue;
            }
            result.push(entry);
        }

        // Varias fuentes exponen el mismo .desktop (Flatpak del sistema y del
        // usuario, AppImage con dos IDs, restos de KDE4) con distinto id o
        // comando, así que la identidad real es el nombre visible. Se
        // conserva la primera entrada de cada nombre.
        const unique = [];
        const seen = Object.create(null);
        for (let i = 0; i < result.length; ++i) {
            const entry = result[i];
            const key = String(entry.name || "").trim().toLowerCase();
            if (!key || seen[key])
                continue;
            seen[key] = true;
            unique.push(entry);
        }

        unique.sort(function(a, b) {
            const left = root.sortKey(a.name || "");
            const right = root.sortKey(b.name || "");
            return left < right ? -1 : (left > right ? 1 : 0);
        });
        return unique;
    }

    // Categorías de freedesktop (en minúsculas) que cuentan para cada pestaña.
    // Los .desktop reales usan muchas subcategorías sin la principal (p. ej.
    // "Audio;Player", "Settings", "Emulator"), así que no basta con la principal.
    readonly property var categoryAliases: ({
        development: ["development", "ide", "debugger", "webdevelopment",
            "building", "guidesigner", "revisioncontrol", "profiling",
            "translation", "database"],
        graphics: ["graphics", "2dgraphics", "3dgraphics", "rastergraphics",
            "vectorgraphics", "photography", "scanning", "ocr"],
        internet: ["network", "webbrowser", "email", "instantmessaging", "chat",
            "ircclient", "filetransfer", "p2p", "remoteaccess", "telephony",
            "videoconference", "news", "feed"],
        multimedia: ["audiovideo", "audio", "video", "music", "player",
            "recorder", "midi", "mixer", "sequencer", "tuner", "tv",
            "audiovideoediting", "discburning"],
        office: ["office", "wordprocessor", "spreadsheet", "presentation",
            "calendar", "contactmanagement", "projectmanagement", "finance",
            "publishing", "dictionary"],
        games: ["game", "emulator", "roleplaying", "shooter"],
        system: ["system", "settings", "desktopsettings", "hardwaresettings",
            "packagemanager", "monitor", "terminalemulator", "filemanager",
            "filesystem", "security", "printing"],
        utilities: ["utility", "texteditor", "archiving", "compression",
            "calculator", "clock", "accessibility", "texttools", "filetools"]
    })

    // Categorías del .desktop como lista de minúsculas, sea cual sea la forma
    // en que Quickshell las entregue (lista, secuencia de Qt o texto "A;B;").
    function categoryValues(entry) {
        const raw = entry ? entry.categories : null;
        const values = [];
        if (raw === null || raw === undefined)
            return values;
        if (typeof raw === "string") {
            const parts = raw.split(/[;,]/);
            for (let i = 0; i < parts.length; ++i) {
                const value = parts[i].trim().toLowerCase();
                if (value !== "")
                    values.push(value);
            }
        } else if (typeof raw.length === "number") {
            for (let i = 0; i < raw.length; ++i) {
                const value = String(raw[i]).trim().toLowerCase();
                if (value !== "")
                    values.push(value);
            }
        }
        return values;
    }

    function matchesKey(values, key) {
        const aliases = root.categoryAliases[key];
        if (!aliases)
            return false;
        for (let i = 0; i < values.length; ++i) {
            const value = values[i];
            if (aliases.indexOf(value) !== -1)
                return true;
            // ActionGame, BoardGame, StrategyGame...
            if (key === "games" && value.length > 4
                    && value.slice(-4) === "game")
                return true;
        }
        return false;
    }

    function categoryMatches(entry, filter) {
        if (filter === "all")
            return true;

        const values = root.categoryValues(entry);
        // "Otras": lo que no cae en ninguna de las demás pestañas (incluye
        // educación, ciencia y apps sin categoría reconocible).
        if (filter === "other") {
            const keys = Object.keys(root.categoryAliases);
            for (let i = 0; i < keys.length; ++i) {
                if (root.matchesKey(values, keys[i]))
                    return false;
            }
            return true;
        }
        return root.matchesKey(values, filter);
    }

    function filterClipboard(items, query) {
        const list = items && typeof items.length === "number" ? items : [];
        const q = String(query || "").trim().toLowerCase();
        if (!q)
            return list;
        const result = [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (item && String(item.text || "").toLowerCase().indexOf(q) !== -1)
                result.push(item);
        }
        return result;
    }

    // El portapapeles puede traer HTML (copiar desde un navegador). Un Text
    // en formato automático renderizaba las etiquetas <img> a tamaño natural
    // encima de todo el historial: se pinta plano y de las imágenes queda su
    // texto alt como descripción.
    function preview(value) {
        let text = String(value || "");
        if (/<[a-z][^>]*>/i.test(text)) {
            const described = /alt="([^"]*)"/i.exec(text);
            text = (described ? described[1] : "") + " "
                + text.replace(/<style[\s\S]*?<\/style>/gi, " ")
                    .replace(/<[^>]*>/g, " ");
        }
        text = text.replace(/\s+/g, " ").trim();
        return text.length > 0 ? text : "…";
    }

    function formatTime(value) {
        const date = new Date(Number(value || 0) * 1000);
        if (isNaN(date.getTime()))
            return "";
        return Qt.formatTime(date, "hh:mm");
    }

    // La ventana vive solo mientras el menu esta abierto o cerrando (ver
    // Bar.qml): se mapea solo en la pantalla que lo abrio.
    visible: (root.opened || root.closing
        || (root.menuState && root.menuState.closing))
        && root.menuState
        && root.menuState.activeScreen === root.menuScreen
    anchors { top: true; left: true; right: true; bottom: true }
    // Ignora las zonas exclusivas de barra/dock también con QT_SCALE_FACTOR
    // < 1: el centinela -1 de ExclusionMode.Ignore se escala y llega como 0
    // a KWin (mismo motivo que en PowerMenu).
    exclusiveZone: -2
    aboveWindows: true
    focusable: root.active
    color: "transparent"
    // Capa Top (AboveLayer): el lanzador no se dibuja en Overlay; esa capa
    // queda reservada para barra, dock, notch y el teclado virtual.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: root.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    // KWin mapea el scope/namespace a WindowType (scopeToType): con el
    // "quickshell" por defecto sería una ventana Normal y el efecto Overview
    // incluiría su miniatura en el WindowHeap, colapsándola hacia la esquina
    // superior izquierda. "notification" también lo excluye, pero KWin 6.7
    // activa por defecto el efecto slidingnotifications, que desliza esas
    // ventanas con un muelle al mapearlas. "utility" queda fuera del
    // WindowHeap (máscara 0 en WindowFilterModel), no es Notification ni
    // popup/OSD y conserva la capa Top sin animación del compositor.
    // En niri no cambia nada.
    WlrLayershell.namespace: "utility"

    onOpenedChanged: {
        root.clipboardConfirmClear = false;
        if (root.opened) {
            root.closing = false;
            closeTimer.stop();
            searchInput.text = "";
            root.spotlightScope = "all";
            root.spotlightIndex = 0;
            root.fileResults = [];
            root.fileQuery = "";
            // En un montaje nuevo los bindings ya leen el estado actual; sólo
            // una reapertura sobre la misma ventana necesita forzar recuento.
            if (root.armed) {
                root.usageStamp += 1;
                root.appRevision += 1;
            }
            // La pestaña recordada por el menú puede ser Fondos (clic derecho
            // en el lanzador): se refresca el catálogo al abrir.
            if (root.mode === "wallpapers")
                root.refreshWallpapers();
            root.resetSelection();
            root.selector = InputMode.transition(root.selector, { type: "open" });
            root.railStart = null;
            root.railMoved = false;
            root.railHovered = "";
            root.recentHoverIndex = -1;
            root.emojiGroup = "all";
            emojiGrid.currentIndex = 0;
            emojiGrid.positionViewAtBeginning();
            clipboardList.currentIndex = 0;
            clipboardList.positionViewAtBeginning();
            spotlightList.positionViewAtBeginning();
            Qt.callLater(function() {
                if (root.active)
                    VirtualKeyboard.focusSilently(searchInput);
            });
        } else {
            root.closing = true;
            root.selector = InputMode.initial();
            VirtualKeyboard.hide();
            closeTimer.restart();
        }
    }

    Component.onCompleted: {
        // El Loader monta la ventana al abrir: `armed` se enciende un turno
        // después para que los Behavior de entrada tengan transición, y va
        // antes del callLater de foco para que éste ya vea `active` en true.
        Qt.callLater(function() {
            root.armed = true;
        });
        if (root.opened) {
            searchInput.text = "";
            root.recentHoverIndex = -1;
            root.emojiGroup = "all";
            emojiGrid.currentIndex = 0;
            clipboardList.currentIndex = 0;
            if (root.mode === "wallpapers")
                root.refreshWallpapers();
            Qt.callLater(function() {
                if (root.active)
                    VirtualKeyboard.focusSilently(searchInput);
            });
        } else if (root.menuState && root.menuState.closing) {
            // El Loader puede montar la ventana cuando el menú ya está
            // cerrando: se retiene el fundido y se termina el cierre para no
            // dejar ventana ni Loader colgados.
            root.closing = true;
            closeTimer.restart();
        }
    }

    Timer {
        id: closeTimer
        interval: root.animClose + 20
        onTriggered: {
            root.closing = false;
            if (root.menuState
                    && typeof root.menuState.finishClose === "function")
                root.menuState.finishClose();
        }
    }

    Timer {
        id: tileMenuHideTimer
        interval: Theme.dur + 20
        onTriggered: {
            if (root.tileMenuEntry !== null && !root.tileMenuShown)
                root.tileMenuEntry = null;
        }
    }

    Timer {
        id: clipboardConfirmTimer
        interval: 3000
        running: root.clipboardConfirmClear
        repeat: false
        onTriggered: root.clipboardConfirmClear = false
    }

    Timer {
        id: fileSearchDebounce
        interval: 180
        onTriggered: root.runFileSearch()
    }

    Process {
        id: fileSearchProcess

        stdout: StdioCollector {
            id: fileSearchOutput

            onStreamFinished: {
                const generation = root.fileSearchRunningGeneration;
                const q = root.fileSearchRunningQuery;
                if (generation !== root.fileSearchGeneration)
                    return;
                const info = AppMenuLogic.parseQuery(searchInput.text);
                const scope = info.scope !== "" ? info.scope : root.spotlightScope;
                if (root.mode !== "apps" || info.text.length === 0
                        || scope !== "files" || info.query !== q)
                    return;
                const lines = String(fileSearchOutput.text || "")
                    .split("\n")
                    .map(function(line) { return line.trim(); })
                    .filter(function(line) { return line.length > 0; });
                root.fileResults = lines;
                root.fileQuery = q;
            }
        }

        onExited: Qt.callLater(root.resumeFileSearch)
    }

    Process {
        id: locationProcess
        onExited: Qt.callLater(function() {
            const pending = root.locationPending;
            root.locationPending = null;
            if (!pending) {
                root.locationBusy = false;
                return;
            }
            locationProcess.command = pending;
            locationProcess.running = true;
        })
    }

    // Fila del menú flotante del tile: 32 px, icono y etiqueta, con el hover
    // en una capa de opacidad (un color nunca se interpola hacia
    // "transparent": en Qt pasa por tonos negros a mitad de fundido).
    component TileMenuRow: Rectangle {
        id: tileMenuRow

        property string label: ""
        property string icon: ""
        readonly property bool touchUi: HandheldMode.enabled
        signal activated()

        width: parent ? parent.width : 0
        height: tileMenuRow.touchUi ? 44 : 32
        radius: Theme.radius
        color: "transparent"

        StyledSurface {
            anchors.fill: parent
            variant: "focus"
            radius: Theme.radius
            showBorder: false
            opacity: tileMenuRowHover.hovered ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: tileMenuRowHover.hovered ? Theme.durFast : 0
                    easing.type: Easing.OutQuart
                }
            }
        }

        Row {
            anchors {
                left: parent.left
                right: parent.right
                leftMargin: 10
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            spacing: 10

            LineIcon {
                id: tileMenuLineIcon
                anchors.verticalCenter: parent.verticalCenter
                name: tileMenuRow.icon
                size: tileMenuRow.touchUi ? 18 : 16
                color: Theme.iconTint
            }

            IconImage {
                anchors.verticalCenter: parent.verticalCenter
                visible: !tileMenuLineIcon.available
                implicitSize: tileMenuRow.touchUi ? 18 : 16
                source: tileMenuLineIcon.available ? ""
                    : IconResolver.source(tileMenuRow.icon,
                        "application-x-executable")
                layer.enabled: !tileMenuLineIcon.available
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.iconTint
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - (tileMenuRow.touchUi ? 28 : 26)
                text: tileMenuRow.label
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: tileMenuRow.touchUi ? 13 : 12
                font.weight: Font.Medium
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: tileMenuRowHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: tileMenuRow.activated()
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.active
        onActivated: root.dismiss()
    }

    // Ctrl+H con el menú de apps abierto: enseña o vuelve a esconder las
    // apps ocultas de la cuadrícula.
    Shortcut {
        sequence: "Ctrl+H"
        enabled: root.active && root.mode === "apps"
        onActivated: root.toggleHidden()
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: VirtualKeyboard.hide()
        onClicked: root.close()
    }

    // Observador pasivo para ocultar el teclado al tocar cualquier control
    // que no sea el campo activo (los MouseArea no roban el foco al TextInput).
    PointHandler {
        onActiveChanged: {
            if (active)
                VirtualKeyboard.notePointerPress(
                    point.scenePosition.x, point.scenePosition.y);
        }
    }

    Item {
        id: card
        anchors.centerIn: parent
        width: root.cardWidth
        height: root.cardHeight
        // Aparición y cierre en fundido, sin desplazamiento vertical ni pop
        // de escala: el menú no debe subir desde abajo.
        opacity: root.active ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.active ? 200 : root.animClose
                easing.type: Easing.OutQuart
            }
        }

        // Marca la geometría de la tarjeta para la región de blur.
        Item {
            id: cardBounds
            anchors.fill: parent
        }

        // Superficie visible y sombra en su propia capa: no depende de que un
        // item oculto (Canvas incluido) se rasterice como fuente externa.
        StyledSurface {
            id: cardSurface
            anchors.fill: parent
            variant: "popup"
            radius: root.cardRadius
            layer.enabled: true
            layer.effect: MultiEffect {
                id: cardFx
                // Sombra amplia y suave: el desenfoque grande evita el borde
                // duro, el desplazamiento vertical la "levanta" y la escala
                // algo menor que 1 impide que asome como marco alrededor.
                blurMax: 16
                shadowEnabled: true
                shadowColor: Theme.shadowColor
                shadowOpacity: 0.38
                shadowBlur: 0.5
                shadowScale: 0.97
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 16
            }
        }

        // Evita que un clic en el fondo de la tarjeta cierre el menú.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onPressed: VirtualKeyboard.hide()
            onClicked: {}
        }

        StyledSurface {
            id: rail
            x: root.railInset
            y: root.railInset
            width: root.railWidth - 2 * root.railInset
            height: parent.height - 2 * root.railInset
            variant: "rail"
            radius: Theme.roundness === 0 ? 0 : Theme.radius + 2

            HoverHandler {
                enabled: !HandheldMode.enabled
                onPointChanged: root.noteRailPointer(point.scenePosition)
            }

            Column {
                id: categoryColumn
                anchors {
                    top: parent.top
                    topMargin: 12
                    horizontalCenter: parent.horizontalCenter
                }
                spacing: HandheldMode.enabled ? 6 : 3

                Repeater {
                    model: root.categories
                    delegate: RailButton {
                        icon: modelData.icon
                        tint: modelData.tint !== false
                        label: modelData.label || ""
                        selected: root.mode === "apps"
                            && root.category === modelData.key
                        onActivated: root.selectCategory(modelData.key)
                        onHoveredChanged: {
                            if (hovered)
                                root.railHovered = modelData.key;
                            else if (root.railHovered === modelData.key)
                                root.railHovered = "";
                        }
                    }
                }
            }

            // Cierre táctil dedicado: la tarjeta ocupa casi toda la pantalla
            // y no debe depender de acertar una franja mínima exterior.
            Item {
                id: railCloseButton
                visible: root.touchLayout
                anchors {
                    bottom: parent.bottom
                    bottomMargin: 8
                    horizontalCenter: parent.horizontalCenter
                }
                width: 48
                height: 48
                Accessible.role: Accessible.Button
                Accessible.name: "Cerrar lanzador"

                StyledSurface {
                    anchors.fill: parent
                    radius: 12
                    variant: closeRailHover.hovered ? "focus" : "chip"
                    showBorder: false
                }

                LineIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 22
                    color: Theme.iconTintMuted
                }

                HoverHandler {
                    enabled: !HandheldMode.enabled
                    id: closeRailHover
                    cursorShape: Qt.PointingHandCursor
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.close()
                }
            }
        }

        Item {
            id: contentArea
            anchors {
                left: rail.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                leftMargin: root.contentSideMargin + root.railInset
                rightMargin: root.contentSideMargin
                topMargin: root.contentVerticalMargin
                bottomMargin: root.contentVerticalMargin
            }

            StyledSurface {
                id: searchBox
                x: 0
                y: 0
                // En touch la búsqueda ocupa toda la fila superior y las
                // pestañas/botones bajan a una segunda fila: así los controles
                // grandes no se comen el campo en pantallas estrechas.
                width: root.touchLayout
                    ? parent.width
                    : Math.max(0, topControls.x - 12)
                height: root.topBarHeight
                variant: "chip"
                radius: Theme.roundness === 0 ? 0 : height / 2

                Item {
                    id: searchIcon
                    x: root.touchLayout ? 20 : 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.touchLayout ? 22 : 18
                    height: width

                    LineIcon {
                        id: searchLineIcon
                        anchors.centerIn: parent
                        name: "search"
                        size: root.touchLayout ? 21 : 18
                        color: Theme.iconTintMuted
                    }

                    IconImage {
                        anchors.fill: parent
                        visible: !searchLineIcon.available
                        source: searchLineIcon.available ? ""
                            : IconResolver.firstOf(["edit-find", "system-search", "edit-find-symbolic"])
                        layer.enabled: !searchLineIcon.available
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.iconTintMuted
                        }
                    }
                }

                TextInput {
                    id: searchInput
                    anchors {
                        left: searchIcon.right
                        right: clearButton.left
                        leftMargin: root.touchLayout ? 12 : 10
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    height: root.touchLayout ? root.topBarHeight - 14 : 30
                    clip: true
                    color: Theme.text
                    selectionColor: Theme.m3Primary
                    selectedTextColor: Theme.surfaceItemColor("primary")
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchLayout ? 16 : 14
                    font.weight: Font.Medium
                    verticalAlignment: TextInput.AlignVCenter
                    Accessible.name: "Buscar"
                    activeFocusOnPress: true
                    inputMethodHints: Qt.ImhNoPredictiveText
                    selectByMouse: true
                    onActiveFocusChanged: {
                        if (activeFocus)
                            VirtualKeyboard.fieldFocused(searchInput);
                        else
                            VirtualKeyboard.fieldBlurred(searchInput);
                    }

                    onTextChanged: {
                        root.resetSelection();
                        root.spotlightIndex = 0;
                        emojiGrid.currentIndex = 0;
                        emojiGrid.positionViewAtBeginning();
                        clipboardList.currentIndex = 0;
                        clipboardList.positionViewAtBeginning();
                        spotlightList.positionViewAtBeginning();
                        root.scheduleFileSearch();
                    }

                    onTextEdited: root.noteTyping()

                    // Atajos Readline (Ctrl+A/E/B/F/K/U/W/D/H, Alt+B/F,
                    // Ctrl+Backspace/Delete, inicio/fin de línea). Si SearchKeys
                    // no reconoce la tecla, el evento sigue al TextInput.
                    Keys.onPressed: function(event) {
                        if (root.applySearchKey(event)) {
                            event.accepted = true;
                            return;
                        }
                        event.accepted = false;
                    }

                    Keys.onEscapePressed: root.dismiss()
                    // Flechas: en apps mueven la selección sin quitar el foco al
                    // buscador; en emoji y portapapeles pasan el foco a su lista.
                    Keys.onDownPressed: {
                        if (root.spotlightActive)
                            root.moveSpotlight("down");
                        else if (root.mode === "apps")
                            root.moveAppSelection("down");
                        else if (root.mode === "emoji") {
                            if (root.filteredEmojis.length > 0
                                    && (emojiGrid.currentIndex < 0
                                        || emojiGrid.currentIndex
                                            >= root.filteredEmojis.length))
                                emojiGrid.currentIndex = 0;
                            emojiGrid.forceActiveFocus();
                        } else if (root.mode === "wallpapers")
                            root.moveWallpaperSelection("down");
                        else {
                            if (root.filteredClipboard.length > 0
                                    && (clipboardList.currentIndex < 0
                                        || clipboardList.currentIndex
                                            >= root.filteredClipboard.length))
                                clipboardList.currentIndex = 0;
                            clipboardList.forceActiveFocus();
                        }
                    }
                    Keys.onUpPressed: function(event) {
                        if (root.spotlightActive)
                            root.moveSpotlight("up");
                        else if (root.mode === "apps")
                            root.moveAppSelection("up");
                        else if (root.mode === "wallpapers")
                            root.moveWallpaperSelection("up");
                        else
                            event.accepted = false;
                    }
                    Keys.onLeftPressed: function(event) {
                        if (root.applySearchKey(event)) {
                            event.accepted = true;
                            return;
                        }
                        if (root.spotlightActive)
                            event.accepted = false;
                        else if (root.mode === "apps" && root.filteredApps.length > 0)
                            root.moveAppSelection("left");
                        else if (root.mode === "wallpapers")
                            root.moveWallpaperSelection("left");
                        else
                            event.accepted = false;
                    }
                    Keys.onRightPressed: function(event) {
                        if (root.applySearchKey(event)) {
                            event.accepted = true;
                            return;
                        }
                        if (root.spotlightActive)
                            event.accepted = false;
                        else if (root.mode === "apps" && root.filteredApps.length > 0)
                            root.moveAppSelection("right");
                        else if (root.mode === "wallpapers")
                            root.moveWallpaperSelection("right");
                        else
                            event.accepted = false;
                    }
                    Keys.onReturnPressed: root.activateSelection()
                    Keys.onEnterPressed: root.activateSelection()
                }

                Text {
                    id: placeholder
                    anchors {
                        left: searchInput.left
                        right: searchInput.right
                        verticalCenter: parent.verticalCenter
                    }
                    text: root.mode === "emoji"
                        ? "Buscar emojis…"
                        : root.mode === "clipboard"
                            ? "Buscar en el portapapeles…"
                            : root.mode === "wallpapers"
                                ? "Buscar fondos…"
                                : "Buscar aplicaciones…"
                    color: Theme.textDim
                    font: searchInput.font
                    elide: Text.ElideRight
                    visible: searchInput.text.length === 0
                }

                Item {
                    id: clearButton
                    anchors {
                        right: escBadge.left
                        rightMargin: 4
                        verticalCenter: parent.verticalCenter
                    }
                    width: searchInput.text.length > 0
                        ? (root.touchLayout ? 36 : 26)
                        : 0
                    height: root.touchLayout ? 36 : 26
                    opacity: width > 0 ? 1 : 0
                    Accessible.role: Accessible.Button
                    Accessible.name: "Limpiar búsqueda"

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
                    }

                    StyledSurface {
                        anchors.fill: parent
                        variant: "focus"
                        radius: height / 2
                        showBorder: false
                        opacity: clearHover.hovered ? 1 : 0
                    }

                    LineIcon {
                        anchors.centerIn: parent
                        name: "close"
                        size: root.touchLayout ? 20 : 18
                        color: clearHover.hovered
                            ? Theme.iconTintHover : Theme.iconTintMuted
                    }

                    HoverHandler {
                        id: clearHover
                        enabled: (clearButton.width > 0) && !HandheldMode.enabled
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: clearButton.width > 0
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            searchInput.text = "";
                            VirtualKeyboard.focusSilently(searchInput);
                        }
                    }
                }

                Rectangle {
                    id: escBadge
                    anchors {
                        right: parent.right
                        rightMargin: 10
                        verticalCenter: parent.verticalCenter
                    }
                    width: root.touchLayout ? 0 : 30
                    height: root.touchLayout ? 0 : 22
                    visible: !root.touchLayout
                    radius: 6
                    color: Theme.surface

                    Text {
                        anchors.centerIn: parent
                        text: "Esc"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        font.weight: Font.Medium
                    }
                }

                // El foco del buscador conserva el acento del tema por
                // encima de la superficie del perfil.
                Rectangle {
                    anchors.fill: parent
                    radius: searchBox.radius
                    color: "transparent"
                    border.width: searchInput.activeFocus ? 1 : 0
                    border.color: Theme.m3Primary
                }
            }

            Row {
                id: topControls
                x: root.touchLayout ? 0 : parent.width - width
                y: root.touchLayout ? searchBox.height + 8 : 0
                width: root.touchLayout ? parent.width : implicitWidth
                height: root.topBarHeight
                spacing: 8
                // En touch la fila mide el ancho entero: las pestañas quedan a
                // la izquierda y los botones de vista/ocultas a la derecha.
                layoutDirection: root.touchLayout
                    ? Qt.RightToLeft : Qt.LeftToRight

                Rectangle {
                    id: viewToggle
                    visible: root.mode === "apps" && !root.spotlightActive
                    width: root.topButtonSize
                    height: root.topButtonSize
                    y: (topControls.height - height) / 2
                    radius: width / 2
                    color: "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: root.appsView === "grid"
                        ? "Ver como lista" : "Ver como cuadrícula"

                    StyledSurface {
                        anchors.fill: parent
                        variant: viewToggleHover.hovered ? "focus" : "chip"
                        radius: width / 2
                        showBorder: false
                    }

                    LineIcon {
                        id: viewToggleLineIcon
                        anchors.centerIn: parent
                        name: root.appsView === "grid" ? "list" : "grid"
                        size: HandheldMode.enabled ? 20 : 17
                        color: Theme.iconTintMuted
                    }

                    IconImage {
                        anchors.centerIn: parent
                        visible: !viewToggleLineIcon.available
                        implicitSize: HandheldMode.enabled ? 20 : 17
                        source: viewToggleLineIcon.available ? ""
                            : IconResolver.source(root.appsView === "grid"
                                ? "view-list" : "view-grid", "view-list")
                        layer.enabled: !viewToggleLineIcon.available
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.iconTintMuted
                        }
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: viewToggleHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.setAppsView(root.appsView === "grid" ? "list" : "grid");
                            root.resetSelection();
                            Qt.callLater(function() {
                                if (root.active)
                                    VirtualKeyboard.focusSilently(searchInput);
                            });
                        }
                    }
                }

                // Acceso táctil a las apps ocultas: Ctrl+H no existe en una
                // pantalla táctil y sin esto no se podrían recuperar.
                StyledSurface {
                    id: hiddenToggle
                    visible: root.mode === "apps" && !root.spotlightActive
                        && root.hiddenApps.length > 0
                    width: hiddenToggleRow.implicitWidth + 18
                        + (root.touchLayout ? 6 : 0)
                    height: 36 + (root.touchLayout ? 8 : 0)
                    y: (topControls.height - height) / 2
                    radius: height / 2
                    variant: root.showHidden
                        ? "primary"
                        : (hiddenToggleHover.hovered ? "focus" : "chip")
                    showBorder: false
                    Accessible.role: Accessible.Button
                    Accessible.name: root.showHidden
                        ? "Ocultar apps ocultas"
                        : root.hiddenApps.length + " apps ocultas"

                    Row {
                        id: hiddenToggleRow
                        anchors.centerIn: parent
                        spacing: 6

                        LineIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: root.showHidden ? "eye-off" : "eye"
                            size: root.touchLayout ? 17 : 15
                            color: root.showHidden
                                ? Theme.surfaceItemColor("primary")
                                : Theme.iconTintMuted
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.showHidden
                                ? "Ocultar"
                                : root.hiddenApps.length + " ocultas"
                            color: root.showHidden
                                ? Theme.surfaceItemColor("primary")
                                : Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchLayout ? 12 : 11
                            font.weight: Font.DemiBold
                        }
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: hiddenToggleHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleHidden()
                    }
                }

                StyledSurface {
                    id: modeTabsBox
                    width: modeTabsRow.implicitWidth + 8
                    height: root.topBarHeight
                    y: (topControls.height - height) / 2
                    variant: "chip"
                    radius: Theme.roundness === 0 ? 0 : height / 2

                    Row {
                        id: modeTabsRow
                        anchors.centerIn: parent
                        spacing: 2

                        Repeater {
                            model: root.modeTabs

                            delegate: Rectangle {
                                id: modeTab
                                width: modeTabRow.implicitWidth
                                    + (root.touchLayout ? 22 : 18)
                                height: root.modeTabHeight
                                radius: height / 2
                                color: "transparent"
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData ? modelData.label : ""

                                StyledSurface {
                                    anchors.fill: parent
                                    variant: (root && (root && root.mode === (modelData && modelData.key)))
                                            && modeTabHover.hovered
                                        ? "primaryFocus" : "primary"
                                    radius: height / 2
                                    showBorder: false
                                    opacity: (root && (root && root.mode === (modelData && modelData.key))) ? 1 : 0

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.durFast
                                            easing.type: Easing.OutQuart
                                        }
                                    }
                                }

                                StyledSurface {
                                    anchors.fill: parent
                                    variant: "focus"
                                    radius: height / 2
                                    showBorder: false
                                    opacity: (!root || root.mode !== (modelData && modelData.key))
                                        && modeTabHover.hovered ? 1 : 0

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.durFast
                                            easing.type: Easing.OutQuart
                                        }
                                    }
                                }

                                Row {
                                    id: modeTabRow
                                    anchors.centerIn: parent
                                    spacing: root.touchLayout ? 6 : 5

                                    LineIcon {
                                        id: modeTabLineIcon
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: modelData.icon
                                        size: root.modeTabIconSize
                                        color: (root && root.mode === (modelData && modelData.key))
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.iconTintMuted
                                    }

                                    IconImage {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !modeTabLineIcon.available
                                        implicitSize: root.modeTabIconSize
                                        source: modeTabLineIcon.available ? ""
                                            : IconResolver.source(modelData.icon,
                                                "application-x-executable")
                                        layer.enabled: !modeTabLineIcon.available
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: (root && root.mode === (modelData && modelData.key))
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.iconTintMuted
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        // En ventanas estrechas la pestaña queda
                                        // sólo con su icono para no ahogar al
                                        // buscador; en touch nunca se oculta.
                                        visible: !root.compactHeader
                                        text: modelData.label
                                        color: (root && root.mode === (modelData && modelData.key))
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.modeTabFontSize
                                        font.weight: Font.DemiBold
                                    }
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: modeTabHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { if (modelData) root.selectMode(modelData.key) }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: scopeBar
                x: 0
                y: (root.touchLayout
                        ? topControls.y + topControls.height
                        : searchBox.height)
                    + (root.touchLayout ? 10 : 12)
                width: parent.width
                // Flow dinámico: en touch o pantallas estrechas los chips
                // bajan de línea en vez de recortarse por el borde derecho.
                height: root.spotlightActive ? scopeRow.height : 0
                visible: root.spotlightActive

                Flow {
                    id: scopeRow
                    width: parent.width
                    height: childrenRect.height
                    spacing: root.touchLayout ? 8 : 6

                    Repeater {
                        model: root.spotlightActive ? root.searchScopes : []

                        delegate: Rectangle {
                            id: scopeChip
                            readonly property bool active: root.effectiveScope === modelData.key
                            width: scopeLabel.implicitWidth
                                + (root.touchLayout ? 28 : 22)
                            height: root.scopeChipHeight
                            radius: height / 2
                            color: "transparent"
                            Accessible.role: Accessible.Button
                            Accessible.name: "Buscar en " + modelData.label

                            StyledSurface {
                                anchors.fill: parent
                                variant: scopeChip.active && scopeHover.hovered
                                    ? "primaryFocus" : "primary"
                                radius: height / 2
                                showBorder: false
                                opacity: scopeChip.active ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            StyledSurface {
                                anchors.fill: parent
                                variant: "focus"
                                radius: height / 2
                                showBorder: false
                                opacity: !scopeChip.active && scopeHover.hovered ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            Text {
                                id: scopeLabel
                                anchors.centerIn: parent
                                text: modelData.label
                                color: scopeChip.active
                                    ? Theme.surfaceItemColor("primary") : Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchLayout ? 12 : 11
                                font.weight: Font.DemiBold
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: scopeHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectSpotlightScope(modelData.key)
                            }
                        }
                    }
                }
            }

            Item {
                id: body
                x: 0
                y: scopeBar.y + scopeBar.height
                    + (root.spotlightActive ? 10 : 0)
                width: parent.width
                height: Math.max(0, parent.height - y)
                clip: true

                // Recorrido del puntero por el cuerpo del menú. Se mide en
                // coordenadas de esta área, así que no salta cuando la lista
                // se desplaza con el teclado bajo un cursor quieto.
                HoverHandler {
                    enabled: !HandheldMode.enabled
                    onPointChanged: root.notePointerPosition(
                        point.position.x, point.position.y)
                }

                Item {
                    id: appsGridPane
                    anchors.fill: parent
                    visible: root.mode === "apps" && !root.spotlightActive
                        && root.appsView === "grid"

                    Column {
                        id: gridHeader
                        width: parent.width - (root.touchLayout ? 28 : 22)
                        spacing: root.touchLayout ? 8 : 6
                        visible: root.filteredApps.length > 0

                        Column {
                            width: parent.width
                            spacing: 4
                            visible: root.category === "all"
                                && root.recentApps.length > 0

                            Row {
                                spacing: 6

                                LineIcon {
                                    id: recentLineIcon
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "recent"
                                    size: root.touchLayout ? 16 : 14
                                    color: Theme.iconTintMuted
                                }

                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !recentLineIcon.available
                                    implicitSize: root.touchLayout ? 16 : 14
                                    source: recentLineIcon.available ? ""
                                        : IconResolver.source("document-open-recent",
                                            "document-open-recent")
                                    layer.enabled: !recentLineIcon.available
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.iconTintMuted
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Recientes"
                                    color: Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchLayout ? 12 : 11
                                    font.weight: Font.DemiBold
                                }
                            }

                            Row {
                                spacing: root.touchLayout ? 4 : 2

                                Repeater {
                                    id: recentRepeater
                                    model: root.recentApps

                                    delegate: Item {
                                        id: recentCell
                                        // Se reparte el ancho de la cabecera:
                                        // en ventanas estrechas las cinco
                                        // recientes no se salen del grid.
                                        width: Math.min(root.touchLayout ? 118 : 96,
                                            Math.floor((gridHeader.width
                                                - Math.max(0, root.recentApps.length - 1)
                                                    * (root.touchLayout ? 4 : 2))
                                                / Math.max(1, root.recentApps.length)))
                                        height: root.touchLayout ? 124 : 100

                                        AppTile {
                                            anchors.fill: parent
                                            entry: modelData
                                            selected: index === root.recentHoverIndex
                                            dimmed: root.isHidden(modelData)
                                            pinned: root.isPinned(modelData)
                                            onHoverEntered: root.recentHoverIndex = index
                                            onHoverExited: {
                                                if (root.recentHoverIndex === index)
                                                    root.recentHoverIndex = -1;
                                            }
                                            onActivated: root.launchEntry(modelData)
                                            onContextRequested: root.openTileMenu(modelData, recentCell)
                                            onPinToggled: root.togglePin(modelData)
                                        }
                                    }
                                }
                            }
                        }

                        Row {
                            spacing: 6

                            LineIcon {
                                id: appsHeaderLineIcon
                                anchors.verticalCenter: parent.verticalCenter
                                name: "apps"
                                size: root.touchLayout ? 16 : 14
                                color: Theme.iconTintMuted
                            }

                            IconImage {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !appsHeaderLineIcon.available
                                implicitSize: root.touchLayout ? 16 : 14
                                source: appsHeaderLineIcon.available ? ""
                                    : IconResolver.source("applications-all",
                                        "applications-all")
                                layer.enabled: !appsHeaderLineIcon.available
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.iconTintMuted
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(0, parent.width - x)
                                text: root.category === "all"
                                    ? "Todas las aplicaciones"
                                    : (root.categories[root.categories.findIndex(
                                        function(item) {
                                            return item.key === root.category;
                                        })] || {}).label
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchLayout ? 12 : 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        Text {
                            visible: root.showHidden
                            width: parent.width
                            text: "Las apps ocultas van al final, atenuadas · Ctrl+H para esconderlas otra vez"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchLayout ? 11 : 10
                            wrapMode: Text.WordWrap
                            elide: Text.ElideRight
                            maximumLineCount: 2
                        }
                    }

                    GridView {
                        id: appGrid
                        anchors {
                            top: gridHeader.bottom
                            topMargin: gridHeader.visible ? 8 : 0
                            left: parent.left
                            right: parent.right
                            rightMargin: root.touchLayout ? 28 : 22
                            bottom: parent.bottom
                        }
                        visible: root.mode === "apps"
                            && !root.spotlightActive
                            && root.appsView === "grid"
                        model: root.mode === "apps" && !root.spotlightActive
                            && root.appsView === "grid" ? root.filteredApps : []
                        reuseItems: false
                        cellWidth: root.appCellWidth
                        cellHeight: root.appCellHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        keyNavigationWraps: true

                        delegate: Item {
                            id: gridCell
                            width: appGrid.cellWidth
                            height: appGrid.cellHeight
                            // Ola de tiles: fundido con desfase acotado por índice;
                            // al cerrar el desfase vale cero y la despedida es 1:1.
                            // Sin desplazamiento vertical ni escala.
                            opacity: root.active ? 1 : 0
                            Behavior on opacity {
                                SequentialAnimation {
                                    PauseAnimation {
                                        duration: root.active ? Math.min(index * 10, 150) : 0
                                    }
                                    NumberAnimation {
                                        duration: root.active ? root.animOpen : root.animClose
                                        easing.type: root.active ? Easing.OutQuart : Easing.OutQuart
                                    }
                                }
                            }

                            AppTile {
                                anchors.centerIn: parent
                                width: Math.min(root.touchLayout ? 154 : 146,
                                    parent.width - 8)
                                entry: modelData
                                selected: root.safeIndex === index
                                dimmed: root.isHidden(modelData)
                                pinned: root.isPinned(modelData)
                                onActivated: root.launchEntry(modelData)
                                onHoverEntered: root.noteHover(index)
                                onHoverExited: root.noteHoverExit(index)
                                onContextRequested: root.openTileMenu(modelData, gridCell)
                                onPinToggled: root.togglePin(modelData)
                            }
                        }

                        Keys.onEscapePressed: root.dismiss()
                        Keys.onReturnPressed: {
                            const entry = appGrid.model[appGrid.currentIndex];
                            if (entry)
                                root.launchEntry(entry);
                        }
                    }

                    Item {
                        id: alphabetIndex
                        anchors {
                            right: parent.right
                            top: appGrid.top
                            bottom: appGrid.bottom
                        }
                        width: root.touchLayout ? 28 : 18
                        visible: root.filteredApps.length > 1
                            && root.letterIndexes.length > 1
                            && root.appsView === "grid"

                        // Flickable propio para que las 25-27 letras no se
                        // salgan del grid ni tapen la cabecera en alturas
                        // mínimas; con scroll se alcanzan todas.
                        Flickable {
                            id: alphabetFlick
                            anchors.fill: parent
                            contentWidth: width
                            contentHeight: alphabetColumn.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            interactive: contentHeight > height

                        Column {
                            id: alphabetColumn
                            width: alphabetFlick.width
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 1

                            Repeater {
                                model: root.letterIndexes

                                delegate: Rectangle {
                                    id: letterButton
                                    readonly property bool activeLetter:
                                        root.currentLetter === modelData.letter
                                    width: root.touchLayout ? 28 : 18
                                    height: root.touchLayout ? 36 : 16
                                    radius: height / 2
                                    color: "transparent"

                                    // Sólo la letra activa necesita su píldora:
                                    // 25 superficies ocultas de más al abrir.
                                    Loader {
                                        anchors.fill: parent
                                        active: letterButton.activeLetter
                                        sourceComponent: Component {
                                            StyledSurface {
                                                anchors.fill: parent
                                                variant: "primary"
                                                radius: letterButton.height / 2
                                                showBorder: false
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.letter
                                        color: letterButton.activeLetter
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 10
                                        font.weight: Font.DemiBold
                                    }

                                    HoverHandler {
                                        enabled: !HandheldMode.enabled
                                        id: letterHover
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.jumpToLetter(modelData.index)
                                    }
                                }
                            }
                        }
                        }
                    }
                }

                Item {
                    id: appsListPane
                    anchors.fill: parent
                    visible: root.mode === "apps" && !root.spotlightActive
                        && root.appsView === "list"

                    ListView {
                        id: appList
                        anchors {
                            left: parent.left
                            top: parent.top
                            bottom: parent.bottom
                        }
                        width: Math.min(root.touchLayout ? 300 : 244,
                            parent.width * (root.touchLayout ? 0.40 : 0.36))
                        model: root.mode === "apps" && !root.spotlightActive
                            && root.appsView === "list" ? root.filteredApps : []
                        spacing: root.touchLayout ? 6 : 4
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        keyNavigationWraps: true

                        delegate: Rectangle {
                            id: appListRow
                            readonly property bool selectedRow: root.safeIndex === index
                            width: appList.width
                            height: root.touchLayout ? 64 : 52
                            radius: root.touchLayout ? 14 : 12
                            color: "transparent"

                            Rectangle {
                                anchors.fill: parent
                                radius: root.touchLayout ? 14 : 12
                                color: Theme.chipHover
                                opacity: appListRow.selectedRow || listRowHover.hovered
                                    ? 1 : 0
                            }

                            Row {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    leftMargin: root.touchLayout ? 12 : 10
                                    rightMargin: root.touchLayout ? 12 : 10
                                    verticalCenter: parent.verticalCenter
                                }
                                height: root.touchLayout ? 44 : 36
                                spacing: root.touchLayout ? 12 : 10

                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitSize: root.touchLayout ? 34 : 30
                                    source: root.entryIcon(modelData)
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - (root.touchLayout ? 46 : 40)
                                    spacing: 1

                                    Text {
                                        width: parent.width
                                        text: root.entryName(modelData)
                                        color: appListRow.selectedRow
                                            ? Theme.text : Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 13 : 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Text {
                                        width: parent.width
                                        text: root.categoryLabel(modelData)
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 10
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: listRowHover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: {
                                    if (hovered)
                                        root.noteHover(index);
                                    else
                                        root.noteHoverExit(index);
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.chooseApp(index)
                                onDoubleClicked: root.launchEntry(modelData)
                            }
                        }

                        Keys.onEscapePressed: root.dismiss()
                        Keys.onReturnPressed: {
                            const entry = appList.model[appList.currentIndex];
                            if (entry)
                                root.launchEntry(entry);
                        }
                    }

                    Item {
                        id: appDetail
                        anchors {
                            left: appList.right
                            leftMargin: 16
                            right: parent.right
                            top: parent.top
                            bottom: parent.bottom
                        }
                        visible: root.filteredApps.length > 0
                        readonly property var entry: root.selectedApp
                        readonly property var actions: appDetailLoader.active
                            ? root.quickActionsFor(root.selectedApp) : []
                        onEntryChanged: {
                            const detail = appDetailLoader.item;
                            if (detail && typeof detail.resetScroll === "function")
                                detail.resetScroll();
                        }

                        // El panel de detalle sólo existe en la vista de lista:
                        // en cuadrícula no se crean sus botones ni superficies.
                        Loader {
                            id: appDetailLoader
                            anchors.fill: parent
                            active: root.mode === "apps" && !root.spotlightActive
                                && root.appsView === "list"
                            sourceComponent: Component {
                                Item {
                                    anchors.fill: parent
                                    function resetScroll() {
                                        if (detailFlick.contentY !== 0)
                                            detailFlick.contentY = 0;
                                    }

                                    StyledSurface {
                                        anchors.fill: parent
                                        variant: "chip"
                                        radius: 18
                                        showBorder: false
                                    }

                                    Flickable {
                                        id: detailFlick
                                        anchors.fill: parent
                                        anchors.margins: root.touchLayout ? 16 : 20
                                        contentWidth: width
                                        contentHeight: detailColumn.implicitHeight
                                        clip: true
                                        boundsBehavior: Flickable.StopAtBounds
                                        interactive: contentHeight > height

                                        Column {
                                            id: detailColumn
                                            width: detailFlick.width
                                            spacing: 14

                                            Row {
                                                width: parent.width
                                                spacing: 16

                                                Rectangle {
                                                    width: root.touchLayout ? 78 : 68
                                                    height: width
                                                    radius: root.touchLayout ? 20 : 18
                                                    color: Theme.surface

                                                    IconImage {
                                                        anchors.centerIn: parent
                                                        implicitSize: root.touchLayout ? 58 : 50
                                                        source: root.entryIcon(appDetail.entry)
                                                    }
                                                }

                                                Column {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - (root.touchLayout ? 98 : 84)
                                                    spacing: 4

                                                    Text {
                                                        width: parent.width
                                                        text: root.entryName(appDetail.entry)
                                                        color: Theme.text
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: root.touchLayout ? 22 : 20
                                                        font.weight: Font.Bold
                                                        elide: Text.ElideRight
                                                        maximumLineCount: 1
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: root.entrySubtitle(appDetail.entry)
                                                        color: Theme.textDim
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: root.touchLayout ? 12 : 11
                                                        wrapMode: Text.WordWrap
                                                        elide: Text.ElideRight
                                                        maximumLineCount: 2
                                                    }
                                                }
                                            }

                                            // Flow en vez de Row: en el panel de detalle
                                            // estrecho los tres botones bajan de línea en
                                            // lugar de recortarse por el borde derecho.
                                            Flow {
                                                width: parent.width
                                                spacing: 8

                                                PillButton {
                                                    label: "Abrir"
                                                    icon: "media-playback-start"
                                                    primary: true
                                                    enabled: appDetail.entry !== null
                                                    onActivated: root.launchEntry(appDetail.entry)
                                                }

                                                PillButton {
                                                    label: root.isPinned(appDetail.entry)
                                                        ? "Quitar del dock" : "Anclar al dock"
                                                    icon: root.isPinned(appDetail.entry)
                                                        ? "non-starred" : "starred"
                                                    enabled: appDetail.entry !== null
                                                    onActivated: root.togglePin(appDetail.entry)
                                                }

                                                PillButton {
                                                    label: "Ubicación"
                                                    icon: "folder-open"
                                                    enabled: appDetail.entry !== null
                                                    onActivated: root.openEntryLocation(appDetail.entry)
                                                }
                                            }

                                            Text {
                                                text: "Acciones rápidas"
                                                color: Theme.textDim
                                                font.family: Theme.fontUI
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                topPadding: 4
                                            }

                                            Column {
                                                id: quickActionsColumn
                                                width: parent.width
                                                spacing: 4

                                                Repeater {
                                                    model: appDetail.actions

                                                    delegate: Rectangle {
                                                        id: quickActionRow
                                                        width: quickActionsColumn.width
                                                        height: root.touchLayout ? 52 : 42
                                                        radius: root.touchLayout ? 14 : 12
                                                        color: "transparent"

                                                        StyledSurface {
                                                            anchors.fill: parent
                                                            variant: "focus"
                                                            radius: root.touchLayout ? 14 : 12
                                                            showBorder: false
                                                            opacity: quickActionHover.hovered ? 1 : 0
                                                        }

                                                        Row {
                                                            anchors {
                                                                left: parent.left
                                                                right: parent.right
                                                                leftMargin: 12
                                                                rightMargin: 12
                                                                verticalCenter: parent.verticalCenter
                                                            }
                                                            spacing: 10

                                                            LineIcon {
                                                                id: quickActionLineIcon
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                name: modelData.icon
                                                                size: root.touchLayout ? 18 : 16
                                                                color: Theme.iconTint
                                                            }

                                                            IconImage {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                visible: !quickActionLineIcon.available
                                                                implicitSize: root.touchLayout ? 18 : 16
                                                                source: quickActionLineIcon.available ? ""
                                                                    : IconResolver.source(modelData.icon,
                                                                        "application-x-executable")
                                                                layer.enabled: !quickActionLineIcon.available
                                                                layer.effect: MultiEffect {
                                                                    colorization: 1.0
                                                                    colorizationColor: Theme.iconTint
                                                                }
                                                            }

                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                width: parent.width - (root.touchLayout ? 30 : 26)
                                                                text: modelData.name
                                                                color: Theme.text
                                                                font.family: Theme.fontUI
                                                                font.pixelSize: root.touchLayout ? 13 : 12
                                                                font.weight: Font.Medium
                                                                elide: Text.ElideRight
                                                                maximumLineCount: 1
                                                            }
                                                        }

                                                        HoverHandler {
                                                            enabled: !HandheldMode.enabled
                                                            id: quickActionHover
                                                            cursorShape: Qt.PointingHandCursor
                                                        }

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            acceptedButtons: Qt.LeftButton
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                if (modelData.action)
                                                                    root.launchAction(modelData.action, appDetail.entry);
                                                                else
                                                                    root.launchDetachedCommand(modelData.command, appDetail.entry);
                                                            }
                                                        }
                                                    }
                                                }

                                                Text {
                                                    visible: appDetail.actions.length === 0
                                                    text: "Sin acciones rápidas"
                                                    color: Theme.textDim
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 11
                                                }
                                            }

                                            Text {
                                                width: parent.width
                                                text: root.usageSummary(appDetail.entry)
                                                color: Theme.textDim
                                                font.family: Theme.fontUI
                                                font.pixelSize: 10
                                                wrapMode: Text.WordWrap
                                                elide: Text.ElideRight
                                                maximumLineCount: 2
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: emojiPane
                    anchors.fill: parent
                    visible: root.mode === "emoji"

                    Flow {
                        id: emojiCategoryBar
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                        }
                        height: childrenRect.height
                        spacing: root.touchLayout ? 6 : 5

                        Repeater {
                            model: root.mode === "emoji"
                                ? root.emojiCategories : []

                            delegate: StyledSurface {
                                id: emojiCategoryChip
                                required property var modelData
                                readonly property bool active:
                                    root.emojiGroup === emojiCategoryChip.modelData.key

                                width: emojiCategoryLabel.implicitWidth
                                    + (root.touchLayout ? 26 : 18)
                                height: root.touchLayout ? 36 : 26
                                radius: height / 2
                                variant: emojiCategoryChip.active
                                    ? "primary" : "chip"
                                showBorder: false
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: "Categoría "
                                    + emojiCategoryChip.modelData.label

                                Keys.onReturnPressed:
                                    root.selectEmojiGroup(emojiCategoryChip.modelData.key)
                                Keys.onSpacePressed:
                                    root.selectEmojiGroup(emojiCategoryChip.modelData.key)

                                StyledSurface {
                                    anchors.fill: parent
                                    variant: "focus"
                                    radius: height / 2
                                    showBorder: false
                                    opacity: !emojiCategoryChip.active
                                        && emojiCategoryHover.hovered ? 1 : 0

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.durFast
                                            easing.type: Easing.OutQuart
                                        }
                                    }
                                }

                                Text {
                                    id: emojiCategoryLabel
                                    anchors.centerIn: parent
                                    text: emojiCategoryChip.modelData.label
                                    color: emojiCategoryChip.active
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchLayout ? 11 : 10
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: emojiCategoryHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.selectEmojiGroup(
                                        emojiCategoryChip.modelData.key)
                                }
                            }
                        }
                    }

                    GridView {
                        id: emojiGrid
                        anchors {
                            top: emojiCategoryBar.bottom
                            topMargin: root.touchLayout ? 8 : 6
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                        }
                        visible: root.mode === "emoji"
                        model: root.mode === "emoji" ? root.filteredEmojis : []
                        cellWidth: root.emojiCellWidth
                        cellHeight: root.emojiCellHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        keyNavigationWraps: true

                    delegate: Item {
                        width: emojiGrid.cellWidth
                        height: emojiGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: root.touchLayout ? 4 : 3
                            radius: 12
                            // Se anima la opacidad, no el color: "transparent"
                            // es negro con alfa 0 y el fundido ennegrecía el chip.
                            color: Theme.chipHover
                            opacity: emojiHover.hovered ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.durFast
                                    easing.type: Easing.OutQuart
                                }
                            }
                        }

                        // Selección de teclado visible (la lista recibe foco
                        // con ↓ desde el buscador).
                        StyledSurface {
                            anchors.fill: parent
                            anchors.margins: root.touchLayout ? 4 : 3
                            variant: "focus"
                            radius: 12
                            showBorder: true
                            borderWidth: 1
                            borderColor: Theme.m3Primary
                            opacity: emojiGrid.activeFocus
                                && emojiGrid.currentIndex === index ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: emojiGrid.activeFocus
                                        && emojiGrid.currentIndex === index
                                        ? Theme.durFast : 0
                                    easing.type: Easing.OutQuart
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.char
                            font.family: "Noto Color Emoji"
                            font.pixelSize: root.touchLayout ? 32 : 26
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: emojiHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.insertEmoji(modelData.char)
                        }
                    }

                    Keys.onEscapePressed: function(event) {
                        // Vuelve al buscador; un segundo Escape cierra el menú.
                        root.dismiss();
                        event.accepted = true;
                    }
                    Keys.onReturnPressed: {
                        const emoji = emojiGrid.model[emojiGrid.currentIndex];
                        if (emoji)
                            root.insertEmoji(emoji.char);
                    }
                    }
                }

                Item {
                    id: clipboardView
                    anchors.fill: parent
                    visible: root.mode === "clipboard"

                    Item {
                        id: clipboardHeader
                        width: parent.width
                        height: root.touchLayout ? 38 : 28

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Portapapeles"
                            color: Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchLayout ? 15 : 13
                            font.weight: Font.DemiBold
                        }

                        Item {
                            anchors {
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            width: Math.max(root.touchLayout ? 76 : 54,
                                clearHistoryLabel.implicitWidth
                                    + (root.touchLayout ? 24 : 18))
                            height: root.touchLayout ? 36 : 26
                            visible: root.clipboardItems.length > 0
                            Accessible.role: Accessible.Button
                            Accessible.name: root.clipboardConfirmClear
                                ? (root.clipboardHasPinned
                                    ? "Confirmar quitar no fijadas"
                                    : "Confirmar borrar todo")
                                : "Limpiar portapapeles"

                            StyledSurface {
                                anchors.fill: parent
                                variant: "focus"
                                radius: height / 2
                                showBorder: false
                                opacity: clearHistoryHover.hovered
                                    || root.clipboardConfirmClear ? 1 : 0
                            }

                            Text {
                                id: clearHistoryLabel
                                anchors.centerIn: parent
                                text: root.clipboardConfirmClear
                                    ? (root.clipboardHasPinned
                                        ? "¿Quitar no fijadas?" : "¿Borrar todo?")
                                    : "Limpiar"
                                color: root.clipboardConfirmClear
                                    || clearHistoryHover.hovered
                                    ? Theme.m3Error : Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchLayout ? 12 : 11
                                font.weight: Font.Medium
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: clearHistoryHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.clipboardConfirmClear) {
                                        root.clipboardConfirmClear = false;
                                        root.clearClipboard();
                                    } else {
                                        root.clipboardConfirmClear = true;
                                    }
                                }
                            }
                        }
                    }

                    ListView {
                        id: clipboardList
                        anchors {
                            top: clipboardHeader.bottom
                            topMargin: 4
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                        }
                        model: root.mode === "clipboard"
                            ? root.filteredClipboard : []
                        clip: true
                        spacing: 4
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Item {
                            id: clipDelegate

                            readonly property bool imagePreview: {
                                const low = String(modelData.text).toLowerCase();
                                return low.endsWith(".png") || low.endsWith(".jpg")
                                    || low.endsWith(".jpeg") || low.endsWith(".webp");
                            }
                            readonly property bool pinned:
                                modelData.pinned === true

                            readonly property int rowHeight:
                                clipDelegate.imagePreview ? 80 : 58
                            width: clipboardList.width
                            height: rowHeight
                                + (root.touchLayout
                                    ? (clipDelegate.imagePreview ? 16 : 14)
                                    : 0)

                            // Dos capas: el chip se enciende con el hover y el
                            // contenido vive fuera de él para no heredar su
                            // opacidad (igual que los emojis y el raíl).
                            Rectangle {
                                anchors.fill: parent
                                radius: root.touchLayout ? 14 : 12
                                color: Theme.chipHover
                                opacity: clipHover.hovered ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            // Selección de teclado visible en la lista.
                            StyledSurface {
                                anchors.fill: parent
                                radius: root.touchLayout ? 14 : 12
                                variant: "focus"
                                showBorder: true
                                borderWidth: 1
                                borderColor: Theme.m3Primary
                                opacity: clipboardList.activeFocus
                                    && clipboardList.currentIndex === index ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: clipboardList.activeFocus
                                            && clipboardList.currentIndex === index
                                            ? Theme.durFast : 0
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            Image {
                                id: clipImage
                                anchors {
                                    left: parent.left
                                    leftMargin: 14
                                    verticalCenter: parent.verticalCenter
                                }
                                width: 64 + (root.touchLayout ? 8 : 0)
                                height: 64 + (root.touchLayout ? 8 : 0)
                                // `source` se evalúa aunque la miniatura esté
                                // oculta: con el texto crudo, cada entrada del
                                // historial (HTML, URLs, rutas .rar) se abría
                                // como imagen y disparaba descargas y
                                // decodificaciones que no llevaban a nada.
                                source: clipDelegate.imagePreview
                                    ? modelData.text : ""
                                sourceSize.width: 64 + (root.touchLayout ? 8 : 0)
                                sourceSize.height: 64 + (root.touchLayout ? 8 : 0)
                                cache: false
                                asynchronous: true
                                fillMode: Image.PreserveAspectFit
                                visible: clipDelegate.imagePreview
                            }

                            Column {
                                anchors {
                                    left: clipDelegate.imagePreview
                                        ? clipImage.right : parent.left
                                    leftMargin: clipDelegate.imagePreview ? 12 : 14
                                    right: clipActions.left
                                    rightMargin: 8
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: root.preview(modelData.text)
                                    textFormat: Text.PlainText
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchLayout ? 13 : 11
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Row {
                                    spacing: 5

                                    LineIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: clipDelegate.pinned
                                        name: "pin"
                                        size: root.touchLayout ? 13 : 11
                                        color: Theme.m3Primary
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (clipDelegate.pinned ? "Fijada · " : "")
                                            + root.formatTime(modelData.ts)
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 10
                                    }
                                }
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: clipHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.copyClipboard(modelData.text)
                            }

                            // Fijar y borrar una entrada: objetivos táctiles
                            // amplios siempre visibles, sin depender del hover.
                            Row {
                                id: clipActions
                                anchors {
                                    right: parent.right
                                    rightMargin: root.touchLayout ? 8 : 6
                                    verticalCenter: parent.verticalCenter
                                }
                                spacing: 0

                                Item {
                                    id: clipPin
                                    width: 36 + (root.touchLayout ? 8 : 0)
                                    height: 36 + (root.touchLayout ? 8 : 0)
                                    Accessible.role: Accessible.Button
                                    Accessible.name: clipDelegate.pinned
                                        ? "Desfijar entrada" : "Fijar entrada"

                                    StyledSurface {
                                        anchors.fill: parent
                                        variant: "focus"
                                        radius: width / 2
                                        showBorder: false
                                        opacity: clipPinHover.hovered ? 1 : 0

                                        Behavior on opacity {
                                            NumberAnimation {
                                                duration: Theme.durFast
                                                easing.type: Easing.OutQuart
                                            }
                                        }
                                    }

                                    LineIcon {
                                        anchors.centerIn: parent
                                        name: "pin"
                                        size: root.touchLayout ? 20 : 17
                                        color: clipDelegate.pinned
                                            ? Theme.m3Primary
                                            : (clipPinHover.hovered
                                                ? Theme.iconTintHover
                                                : Theme.iconTintMuted)
                                    }

                                    HoverHandler {
                                        enabled: !HandheldMode.enabled
                                        id: clipPinHover
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.toggleClipboardPin(index)
                                    }
                                }

                                Item {
                                    id: clipRemove
                                    width: 36 + (root.touchLayout ? 8 : 0)
                                    height: 36 + (root.touchLayout ? 8 : 0)
                                    Accessible.role: Accessible.Button
                                    Accessible.name: "Borrar entrada"

                                    StyledSurface {
                                        anchors.fill: parent
                                        variant: "focus"
                                        radius: width / 2
                                        showBorder: false
                                    }

                                    LineIcon {
                                        anchors.centerIn: parent
                                        name: "close"
                                        size: root.touchLayout ? 22 : 18
                                        color: clipRemoveHover.hovered
                                            ? Theme.m3Error
                                            : Theme.iconTintMuted
                                    }

                                    HoverHandler {
                                        enabled: !HandheldMode.enabled
                                        id: clipRemoveHover
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.removeClipboard(index)
                                    }
                                }
                            }
                        }

                        Keys.onEscapePressed: function(event) {
                            // Vuelve al buscador; otro Escape cierra el menú.
                            root.dismiss();
                            event.accepted = true;
                        }
                        Keys.onReturnPressed: {
                            const item = clipboardList.model[clipboardList.currentIndex];
                            if (item)
                                root.copyClipboard(item.text);
                        }
                    }

                    Text {
                        visible: root.filteredClipboard.length === 0
                        anchors.centerIn: parent
                        text: searchInput.text.length > 0
                            ? "No hay coincidencias"
                            : "El historial está vacío"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 13
                    }
                }

                WallpaperGallery {
                    id: wallpaperGallery
                    anchors.fill: parent
                    active: root.mode === "wallpapers"
                    visible: root.mode === "wallpapers"
                    query: root.mode === "wallpapers" ? searchInput.text : ""
                    screen: root.menuScreen
                    onSettingsRequested: root.wallpaperSettingsRequested()
                }

                Item {
                    id: spotlightPane
                    anchors.fill: parent
                    visible: root.spotlightActive

                    ListView {
                        id: spotlightList
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            bottom: searchHintRow.top
                            bottomMargin: 6
                        }
                        model: root.spotlightActive ? root.spotlightItems : []
                        currentIndex: root.safeSpotlightIndex
                        clip: true
                        spacing: 4
                        boundsBehavior: Flickable.StopAtBounds
                        section.property: "section"
                        section.delegate: Rectangle {
                            width: spotlightList.width
                            height: 26
                            color: "transparent"

                            Text {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    bottom: parent.bottom
                                    leftMargin: 8
                                    rightMargin: 8
                                    bottomMargin: 4
                                }
                                text: section
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.6
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        delegate: Rectangle {
                            id: spotlightRow
                            readonly property bool isBest: modelData.best === true
                            readonly property int iconSlotWidth: spotlightRow.isBest
                                ? (root.touchLayout ? 44 : 40)
                                : (root.touchLayout ? 34 : 30)
                            readonly property int actionWidth:
                                root.touchLayout ? 96 : 76
                            width: spotlightList.width
                            height: spotlightRow.isBest
                                ? root.spotlightBestHeight
                                : root.spotlightRowHeight
                            radius: 14
                            color: "transparent"
                            Accessible.role: Accessible.Button
                            Accessible.name: String(modelData.title || "")

                            StyledSurface {
                                anchors.fill: parent
                                variant: "focus"
                                radius: 14
                                showBorder: false
                                opacity: !spotlightRow.isBest
                                    && (root.safeSpotlightIndex === index
                                        || spotHover.hovered) ? 1 : 0
                            }

                            StyledSurface {
                                anchors.fill: parent
                                variant: spotlightRow.isBest && spotHover.hovered
                                    ? "primaryFocus" : "primary"
                                radius: 14
                                showBorder: false
                                opacity: spotlightRow.isBest ? 1 : 0
                            }

                            Row {
                                anchors {
                                    fill: parent
                                    leftMargin: spotlightRow.isBest ? 14 : 12
                                    rightMargin: 14
                                }
                                spacing: 12

                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: spotlightRow.iconSlotWidth
                                    height: width

                                    Text {
                                        visible: modelData.kind === "emoji"
                                        anchors.centerIn: parent
                                        text: modelData.char || ""
                                        font.family: "Noto Color Emoji"
                                        font.pixelSize: spotlightRow.isBest
                                            ? (root.touchLayout ? 34 : 28)
                                            : (root.touchLayout ? 24 : 20)
                                    }

                                    LineIcon {
                                        visible: modelData.kind === "system"
                                        anchors.centerIn: parent
                                        name: modelData.icon || "settings"
                                        size: spotlightRow.isBest
                                            ? (root.touchLayout ? 36 : 30)
                                            : (root.touchLayout ? 24 : 22)
                                        color: spotlightRow.isBest
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.iconTint
                                    }

                                    IconImage {
                                        visible: modelData.kind !== "emoji"
                                            && modelData.kind !== "system"
                                        anchors.centerIn: parent
                                        implicitSize: spotlightRow.isBest
                                            ? (root.touchLayout ? 40 : 34)
                                            : (root.touchLayout ? 28 : 24)
                                        source: root.spotlightIconSource(modelData)
                                        layer.enabled: spotlightRow.isBest
                                            && modelData.kind !== "app"
                                            && modelData.kind !== "window"
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: Theme.surfaceItemColor("primary")
                                        }
                                    }
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - spotlightRow.iconSlotWidth
                                        - 12 - (spotlightRow.isBest
                                            ? spotlightRow.actionWidth + 12 : 0)
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: modelData.title || ""
                                        color: spotlightRow.isBest
                                            ? Theme.surfaceItemColor("primary") : Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: spotlightRow.isBest
                                            ? (root.touchLayout ? 15 : 14)
                                            : (root.touchLayout ? 13 : 12)
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Text {
                                        width: parent.width
                                        text: modelData.subtitle || ""
                                        color: spotlightRow.isBest
                                            ? Theme.surfaceItemColor("primary") : Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 12 : 11
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                Row {
                                    visible: spotlightRow.isBest
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 5

                                    // Tecla Intro como superficie opaca del
                                    // perfil (sin alfa inventado).
                                    StyledSurface {
                                        width: root.touchLayout ? 28 : 24
                                        height: root.touchLayout ? 26 : 22
                                        radius: 6
                                        variant: "primaryFocus"
                                        showBorder: false

                                        Text {
                                            anchors.centerIn: parent
                                            text: "↵"
                                            color: Theme.surfaceItemColor("primary")
                                            font.family: Theme.fontUI
                                            font.pixelSize: root.touchLayout ? 13 : 12
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.spotlightActionLabel(modelData)
                                        color: Theme.surfaceItemColor("primary")
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 12 : 11
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: spotHover
                                cursorShape: Qt.PointingHandCursor
                                onHoveredChanged: {
                                    if (hovered)
                                        root.spotlightIndex = index;
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.activateSpotlight(index)
                            }
                        }

                        Keys.onEscapePressed: root.dismiss()
                        Keys.onReturnPressed: root.activateSpotlight(root.safeSpotlightIndex)
                    }

                    Flow {
                        id: searchHintRow
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                        }
                        height: childrenRect.height
                        spacing: root.touchLayout ? 8 : 14

                        Repeater {
                            model: root.spotlightActive ? root.searchHints : []

                            delegate: Row {
                                spacing: 5

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root.touchLayout ? 24 : 20
                                    height: root.touchLayout ? 22 : 18
                                    radius: 5
                                    color: Theme.chip

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.key
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 10
                                        font.weight: Font.DemiBold
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchLayout ? 11 : 10
                                }
                            }
                        }
                    }

                    Text {
                        visible: root.spotlightItems.length === 0
                        anchors.centerIn: parent
                        width: Math.max(0, parent.width - 24)
                        horizontalAlignment: Text.AlignHCenter
                        text: root.spotlightEmptyText()
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                        maximumLineCount: 3
                    }
                }

                Text {
                    visible: root.mode === "apps" && !root.spotlightActive
                        && root.filteredApps.length === 0
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 24)
                    horizontalAlignment: Text.AlignHCenter
                    text: "No hay aplicaciones"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 13
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    visible: root.mode === "emoji" && root.filteredEmojis.length === 0
                    anchors.centerIn: parent
                    width: Math.max(0, parent.width - 24)
                    horizontalAlignment: Text.AlignHCenter
                    text: root.emojiGroup === "recent"
                        && root.recentEmojis.length === 0
                        && searchInput.text.length === 0
                        ? "Aún no has usado emojis"
                        : (root.emojiGroup !== "all"
                            && root.emojiGroup !== "recent"
                            ? "No hay emojis en esta categoría"
                            : "No hay emojis")
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                    maximumLineCount: 2
                }
            }

            // Con el menú del tile abierto, un clic en cualquier parte de la
            // tarjeta lo cierra y se queda con el clic, como un menú de
            // contexto. Acepta todos los botones para que un clic derecho
            // fuera de la burbuja no le llegue a un tile de abajo.
            MouseArea {
                anchors.fill: parent
                z: 40
                enabled: root.tileMenuEntry !== null
                hoverEnabled: !HandheldMode.enabled
                acceptedButtons: Qt.AllButtons
                onClicked: root.closeTileMenu()
            }

            // Menú flotante de la app (clic derecho sobre un tile). Mismo
            // lenguaje que los FloatingMenu de Configs rápidas: burbuja chip
            // con borde, aparición en fundido y filas de 32 px.
            StyledSurface {
                id: tileMenu

                // `open` marca el fundido; la entrada se conserva hasta que
                // termina para que la burbuja no quede vacía al cerrarse.
                readonly property bool open: root.tileMenuEntry !== null
                    && root.tileMenuShown
                // Debajo del tile no cabe: se abre hacia arriba, igual que
                // los FloatingMenu con `above`.
                readonly property bool above: root.tileMenuAnchor.y
                    + root.tileMenuAnchor.height + height + 6
                    > contentArea.height - 8

                x: Math.max(8, Math.min(
                    root.tileMenuAnchor.x + root.tileMenuAnchor.width / 2 - width / 2,
                    contentArea.width - width - 8))
                y: tileMenu.above
                    ? Math.max(8, root.tileMenuAnchor.y - height - 6)
                    : root.tileMenuAnchor.y + root.tileMenuAnchor.height + 6
                width: root.touchLayout ? 280 : 244
                height: Math.min(tileMenuColumn.implicitHeight + 16,
                    Math.max(120, contentArea.height - 16))
                z: 50
                visible: opacity > 0
                opacity: tileMenu.open ? 1 : 0
                // Fundido puro: sin escala ni deslizamiento desde el tile.
                Behavior on opacity {
                    NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
                }

                radius: Theme.radius + 4
                variant: "popup"
                showBorder: true
                borderWidth: 1
                borderColor: Theme.m3Outline
                clip: true

                // Se traga los clics (y el hover) para que no lleguen a los
                // tiles que queden debajo de la burbuja.
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: !HandheldMode.enabled
                    acceptedButtons: Qt.AllButtons
                }

                Item {
                    id: tileMenuHolder
                    x: 8
                    y: 8
                    width: tileMenu.width - 16
                    height: tileMenu.height - 16

                    // Un solo Flickable para acciones extra largas: el menú
                    // nunca corta filas sin forma de alcanzarlas.
                    Flickable {
                        id: tileMenuFlick
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: tileMenuColumn.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: contentHeight > height

                        Column {
                            id: tileMenuColumn
                            width: tileMenuFlick.width
                            spacing: 6

                        // Info de la app: icono, nombre y categoría, lo mismo
                        // que encabeza el panel de detalle del modo lista.
                        Row {
                            width: parent.width
                            spacing: 10

                            Rectangle {
                                width: 44
                                height: 44
                                radius: 12
                                color: Theme.surface

                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: 30
                                    source: root.entryIcon(root.tileMenuEntry)
                                }
                            }

                            Column {
                                width: parent.width - 54
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    width: parent.width
                                    text: root.entryName(root.tileMenuEntry)
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                Text {
                                    width: parent.width
                                    text: root.entrySubtitle(root.tileMenuEntry)
                                    color: Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }
                        }

                        TileMenuRow {
                            label: "Abrir"
                            icon: "media-playback-start"
                            onActivated: root.launchEntry(root.tileMenuEntry)
                        }

                        TileMenuRow {
                            label: root.isPinned(root.tileMenuEntry)
                                ? "Quitar del dock" : "Anclar al dock"
                            icon: root.isPinned(root.tileMenuEntry)
                                ? "non-starred" : "starred"
                            onActivated: {
                                root.togglePin(root.tileMenuEntry);
                                root.closeTileMenu();
                            }
                        }

                        TileMenuRow {
                            label: "Ubicación"
                            icon: "folder-open"
                            onActivated: root.openEntryLocation(root.tileMenuEntry)
                        }

                        TileMenuRow {
                            label: root.isHidden(root.tileMenuEntry)
                                ? "Mostrar" : "Ocultar"
                            icon: root.isHidden(root.tileMenuEntry)
                                ? "view-visible" : "view-hidden"
                            onActivated: {
                                root.toggleHide(root.tileMenuEntry);
                                root.closeTileMenu();
                            }
                        }

                        // Acciones estándar del .desktop (nueva ventana,
                        // perfil nuevo, etc.), como en el modo lista.
                        Repeater {
                            model: root.tileMenuActions

                            delegate: TileMenuRow {
                                label: modelData.name
                                icon: modelData.icon
                                onActivated: {
                                    if (modelData.action)
                                        root.launchAction(modelData.action, root.tileMenuEntry);
                                    else
                                        root.launchDetachedCommand(modelData.command, root.tileMenuEntry);
                                }
                            }
                        }

                            Text {
                                visible: root.tileMenuActions.length === 0
                                width: parent.width
                                topPadding: 2
                                text: "Sin acciones rápidas"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                            }
                        }
                    }
                }
            }
        }
    }
}
