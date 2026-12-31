import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "../wallpaper/WallpaperLogic.js" as WallpaperLogic

// Selector de fondos dentro del menú central (launcher).
//
// Reúne en una sola vista: cabecera con acciones (aleatorio, panel Fondos y
// recargar/buscar), tarjeta del fondo activo con miniatura y estado del
// motor, filtros por tipo (incluido Online), una rejilla vertical única de
// tarjetas y un pie de estado. Pulsar una tarjeta local aplica el fondo al
// momento; en el filtro Online se busca en Wallhaven/MotionBGs con el
// backend kabuto-wallpaper y pulsar una tarjeta la descarga y la aplica.
//
// Respeta la estética Material 3 opaca de Kabuto: superficies por tono,
// acento sólo para foco/estado, hover por opacidad en dos capas, sin hex ni
// colores inventados y sin scrolls anidados.
Item {
    id: root

    // El lanzador mantiene la galería montada aunque esté en otra pestaña,
    // pero mientras no está activa no recorre el catálogo ni instancia las
    // tarjetas. Los usos externos conservan el comportamiento completo.
    property bool active: true
    // Pantalla del menú que contiene esta galería (la pasa AppMenu desde
    // menuScreen). Sin ella se resuelve a la pantalla primaria según el
    // patrón del repo (ShellLayout.primaryScreen, luego screens[0]).
    property var screen: null
    // Texto del buscador del menú; filtra por nombre/ruta en local y se usa
    // como consulta en el modo Online.
    property string query: ""
    property string activeFilter: "all"
    // Tarjeta enfocada con el teclado (no tiene por qué ser la activa).
    property int selectedIndex: 0
    property string statusMessage: ""
    // Búsqueda online pendiente de lanzar cuando termine la que está en curso.
    property bool pendingOnlineSearch: false
    property int pendingOnlinePage: 1

    // El menú central escucha esta señal para abrir el panel «Fondos».
    signal settingsRequested()

    readonly property var allWallpapers: WallpaperSettings.wallpapers || []
    readonly property bool hasFolders: (WallpaperSettings.folders || []).length > 0
    readonly property string currentPath: String(WallpaperSettings.current || "")
    // Pantalla efectiva de esta galería y su nombre de salida: es la clave
    // del fondo por pantalla ("Aplicar en esta pantalla").
    readonly property var ownScreen: root.screen !== null && root.screen !== undefined
        ? root.screen
        : (typeof ShellLayout !== "undefined" && ShellLayout.primaryScreen !== null
            ? ShellLayout.primaryScreen
            : ((Quickshell.screens || []).length > 0 ? Quickshell.screens[0] : null))
    readonly property string ownScreenName: root.ownScreen
        && root.ownScreen.name ? String(root.ownScreen.name) : ""
    readonly property bool multiScreen: {
        const screens = (typeof Quickshell !== "undefined"
            && Quickshell.screens) ? Quickshell.screens : [];
        return screens.length > 1;
    }
    readonly property var perScreenMap: WallpaperSettings.perScreen || ({})
    readonly property bool onlineMode: root.activeFilter === "online"
    readonly property var onlineItems: WallpaperSettings.onlineResults || []
    readonly property var favoriteList: WallpaperSettings.favorites || []

    readonly property var filterOptions: [
        { key: "all",       label: "Todos" },
        { key: "image",     label: "Imágenes" },
        { key: "gif",       label: "GIF" },
        { key: "video",     label: "Vídeos" },
        { key: "favorites", label: "Favoritas" },
        { key: "online",    label: "Online" }
    ]
    readonly property var onlineSources: [
        { key: "wallhaven",  label: "Wallhaven" },
        { key: "motionbgs",  label: "MotionBGs" }
    ]

    readonly property var filteredWallpapers: {
        if (!root.active)
            return [];
        const all = root.allWallpapers;
        const wanted = String(root.activeFilter || "all");
        const q = root.normalizeText(root.query).trim();
        const out = [];
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (!item)
                continue;
            const path = String(item.path || "");
            if (path.length === 0)
                continue;
            const kind = WallpaperLogic.normalizeKind(item.kind, path);
            if (wanted === "favorites") {
                const favorites = root.favoriteList;
                if (favorites.indexOf(path) === -1)
                    continue;
            } else if (wanted === "gif") {
                if (kind !== "animated")
                    continue;
            } else if (wanted !== "all" && kind !== wanted) {
                continue;
            }
            if (q.length > 0) {
                const name = root.itemName(item);
                const haystack = root.normalizeText(name + " " + path + " "
                    + String(item.folder || ""));
                if (haystack.indexOf(q) === -1)
                    continue;
            }
            out.push(item);
        }
        return out;
    }

    // La rejilla pinta la lista local o los resultados online según el filtro.
    readonly property var gridItems: root.active
        ? (root.onlineMode ? root.onlineItems : root.filteredWallpapers)
        : []

    readonly property int safeIndex: Math.max(0, Math.min(
        root.selectedIndex, Math.max(0, root.gridItems.length - 1)))

    // Pool virtual fijo de la rejilla: el Repeater instancia siempre las
    // mismas tarjetas (filas visibles más overscan arriba y abajo) y cada
    // slot conserva su índice absoluto mientras siga dentro de la ventana.
    // Al cruzar una fila sólo se reciclan los slots del borde que quedan
    // fuera de vista, así las miniaturas visibles no se destruyen ni se
    // recargan (sin parpadeo al subir y bajar). `visibleFirstRow` es el único
    // estado del offset y sólo cambia al cruzar una fila entera; la altura
    // total sale de `gridItems` (catálogo completo).
    property int visibleFirstRow: 0
    property var slotIndexes: []
    readonly property int overscanRows: 2
    readonly property int gridItemCount: root.active ? root.gridItems.length : 0
    readonly property int gridRowCount: gridItemCount === 0 ? 0
        : Math.ceil(gridItemCount / Math.max(1, gridColumns))
    readonly property int gridContentHeight: gridRowCount === 0 ? 0
        : gridRowCount * cardHeight
            + (gridRowCount - 1) * cardSpacing
    readonly property int windowVisibleRows: {
        const step = root.cardHeight + root.cardSpacing;
        if (step <= 0 || !galleryFlick || galleryFlick.height <= 0)
            return 1;
        return Math.max(1, Math.ceil((galleryFlick.height + step - 1) / step));
    }
    readonly property int windowPoolRows:
        root.windowVisibleRows + root.overscanRows * 2
    readonly property int poolSize: root.active && root.gridItemCount > 0
        ? root.windowPoolRows * Math.max(1, root.gridColumns)
        : 0

    function computePoolBounds(visibleFirstRow, rowCount, columns, itemCount,
                               poolRows, overscanRows) {
        const cols = Math.max(1, Number(columns) || 1);
        const rows = Math.max(0, Number(rowCount) || 0);
        const count = Math.max(0, Number(itemCount) || 0);
        const span = Math.max(1, Number(poolRows) || 1);
        const over = Math.max(0, Number(overscanRows) || 0);
        if (rows === 0 || count === 0)
            return { firstIndex: 0, lastIndex: -1 };
        const maxFirstRow = Math.max(0, rows - span);
        const firstRow = Math.min(maxFirstRow, Math.max(0,
            Math.floor(Number(visibleFirstRow) || 0) - over));
        const lastRow = Math.min(rows - 1, firstRow + span - 1);
        return {
            firstIndex: firstRow * cols,
            lastIndex: Math.min(count - 1, (lastRow + 1) * cols - 1)
        };
    }

    // Reutiliza los slots cuyo índice absoluto sigue dentro del rango
    // deseado y asigna los índices nuevos a los slots libres (los reciclados
    // quedan fuera del viewport gracias al overscan). Devuelve un array
    // nuevo sólo cuando cambia alguna asignación.
    function recycleSlotAssignments(current, poolSize, firstIndex, lastIndex,
                                    itemCount) {
        const size = Math.max(0, Number(poolSize) || 0);
        const first = Number(firstIndex);
        const last = Number(lastIndex);
        const count = Math.max(0, Number(itemCount) || 0);
        const next = [];
        for (let i = 0; i < size; ++i)
            next.push(-1);
        if (size === 0 || count === 0 || !(last >= first))
            return next;
        const old = Array.isArray(current) ? current : [];
        const used = Object.create(null);
        for (let i = 0; i < size && i < old.length; ++i) {
            const idx = Number(old[i]);
            if (Number.isInteger(idx) && idx >= first && idx <= last
                    && idx >= 0 && idx < count && !used[idx]) {
                next[i] = idx;
                used[idx] = true;
            }
        }
        let slot = 0;
        for (let idx = Math.max(0, first);
                idx <= last && idx < count; ++idx) {
            if (used[idx])
                continue;
            while (slot < size && next[slot] !== -1)
                ++slot;
            if (slot >= size)
                break;
            next[slot] = idx;
            used[idx] = true;
            ++slot;
        }
        return next;
    }

    function slotIndexAt(slot) {
        const list = root.slotIndexes;
        if (!list || slot < 0 || slot >= list.length)
            return -1;
        return Number(list[slot]);
    }

    function itemAtSlot(slot) {
        const index = root.slotIndexAt(slot);
        const list = root.gridItems;
        if (!list || index < 0 || index >= list.length)
            return null;
        return list[index] || null;
    }

    function syncGallerySlots() {
        if (!root.active || root.poolSize <= 0) {
            if (root.slotIndexes.length !== 0)
                root.slotIndexes = [];
            return;
        }
        const bounds = root.computePoolBounds(
            root.visibleFirstRow, root.gridRowCount,
            Math.max(1, root.gridColumns), root.gridItemCount,
            root.windowPoolRows, root.overscanRows);
        const next = root.recycleSlotAssignments(
            root.slotIndexes, root.poolSize,
            bounds.firstIndex, bounds.lastIndex, root.gridItemCount);
        const current = root.slotIndexes;
        let changed = current.length !== next.length;
        if (!changed) {
            for (let i = 0; i < next.length; ++i) {
                if (Number(current[i]) !== next[i]) {
                    changed = true;
                    break;
                }
            }
        }
        if (changed)
            root.slotIndexes = next;
    }

    function computeFirstRow(contentY, height, cardHeight, cardSpacing) {
        const step = cardHeight + cardSpacing;
        if (step <= 0)
            return 0;
        const y = Math.max(0, Number(contentY) || 0);
        return Math.max(0, Math.floor(y / step));
    }

    // Punto único de actualización: sólo tocar la propiedad si la fila cambia.
    function syncVisibleFirstRow(contentY, height) {
        const row = root.computeFirstRow(contentY, height,
                                         root.cardHeight, root.cardSpacing);
        if (root.visibleFirstRow !== row)
            root.visibleFirstRow = row;
    }

    // Rejilla adaptable: en touch las tarjetas son más anchas y con aire
    // para pulsarlas con el pulgar.
    readonly property bool touchLayout: HandheldMode.enabled
    readonly property int cardSpacing: root.touchLayout ? 12 : 10
    readonly property int gridColumns: {
        const available = Math.max(1, Math.round(root.width));
        const minCard = root.touchLayout ? 212 : 172;
        return Math.max(1, Math.floor(
            (available + root.cardSpacing) / (minCard + root.cardSpacing)));
    }
    readonly property int cardWidth: {
        const columns = Math.max(1, root.gridColumns);
        const usable = Math.max(1, Math.round(root.width)
            - (columns - 1) * root.cardSpacing);
        return Math.max(140, Math.floor(usable / columns));
    }
    readonly property real thumbHeight: Math.round((root.cardWidth - 12) * 9 / 16)
    readonly property int cardHeight: root.thumbHeight
        + (root.touchLayout ? 46 : 34)

    readonly property string activeName: {
        if (!root.active)
            return "";
        const current = root.currentPath;
        if (current.length === 0)
            return "";
        for (let i = 0; i < root.allWallpapers.length; ++i) {
            const item = root.allWallpapers[i];
            if (item && String(item.path || "") === current)
                return root.itemName(item);
        }
        return root.nameFromPath(current);
    }

    // Con el motor apagado el escritorio lo pinta KDE: `current` es sólo el
    // fondo recordado para reactivar el motor, no el fondo activo.
    readonly property bool hasActive:
        WallpaperSettings.enabled && root.currentPath.length > 0

    // Entrada del catálogo que corresponde al fondo activo; si el activo ya
    // no está en las carpetas escaneadas se sintetiza con su ruta.
    readonly property var activeItem: {
        if (!root.active)
            return null;
        const current = root.currentPath;
        if (current.length === 0)
            return null;
        for (let i = 0; i < root.allWallpapers.length; ++i) {
            const item = root.allWallpapers[i];
            if (item && String(item.path || "") === current)
                return item;
        }
        return {
            path: current,
            name: root.nameFromPath(current),
            kind: WallpaperLogic.kindFor(current),
            thumb: "",
            folder: ""
        };
    }

    readonly property string activePreview: {
        if (!root.active)
            return "";
        const item = root.activeItem;
        if (!item)
            return "";
        const thumb = String(item.thumb || "");
        if (thumb.length > 0)
            return WallpaperLogic.fileUrl(thumb);
        const path = String(item.path || "");
        if (path.length > 0 && root.kindOf(item) === "image")
            return WallpaperLogic.fileUrl(path);
        return "";
    }

    readonly property string activeMeta: {
        if (!root.active)
            return "";
        if (!root.hasActive)
            return "Elige un fondo de la galería para aplicarlo al instante";
        const item = root.activeItem || {};
        const parts = [root.kindText(item)];
        const folder = String(item.folder || "");
        if (folder.length > 0)
            parts.push(WallpaperLogic.baseName(folder));
        parts.push(WallpaperSettings.enabled ? "Motor Kabuto" : "Fondo de KDE");
        if (WallpaperSettings.extracting)
            parts.push("Extrayendo paleta…");
        return parts.join(" · ");
    }

    readonly property string subtitleText: {
        if (!root.active)
            return "";
        if (root.onlineMode) {
            const source = WallpaperLogic.onlineSourceLabel(
                WallpaperSettings.onlineSource);
            if (WallpaperSettings.onlineSearching || onlineDebounce.running)
                return "Buscando en " + source + "…";
            const count = root.onlineItems.length;
            const countText = count === 1 ? "1 resultado" : count + " resultados";
            const q = String(root.query || "").trim();
            return source + " · " + (q.length > 0 ? "«" + q + "» · " : "")
                + countText;
        }
        const total = root.allWallpapers.length;
        const countText = total === 1 ? "1 fondo" : total + " fondos";
        if (!root.hasFolders)
            return countText + " · sin carpetas configuradas";
        if (WallpaperSettings.scanning && total === 0)
            return "Buscando fondos…";
        if (!WallpaperSettings.enabled)
            return "Fondo de KDE · " + countText;
        if (root.currentPath === "")
            return "Sin fondo activo · " + countText;
        return "Motor activo · " + root.activeName + " · " + countText;
    }

    readonly property string emptyMessage: {
        if (!root.active)
            return "";
        if (root.onlineMode) {
            if (WallpaperSettings.onlineSearching || onlineDebounce.running)
                return "Buscando fondos online…";
            if (WallpaperSettings.onlineError !== "")
                return WallpaperSettings.onlineError;
            return "Sin resultados en "
                + WallpaperLogic.onlineSourceLabel(WallpaperSettings.onlineSource)
                + ". Prueba con otra búsqueda o cambia de fuente.";
        }
        if (WallpaperSettings.scanning && root.allWallpapers.length === 0)
            return "Buscando fondos en tus carpetas…";
        if (WallpaperSettings.scanError !== "")
            return "No se pudieron leer los fondos: " + WallpaperSettings.scanError;
        if (!root.hasFolders)
            return "Aún no hay carpetas de fondos configuradas.\nAñádelas en el panel «Fondos».";
        if (root.allWallpapers.length === 0)
            return "No hay fondos en las carpetas configuradas.";
        if (String(root.query || "").trim().length > 0)
            return "Ningún fondo coincide con la búsqueda.";
        if (root.activeFilter === "favorites")
            return "Aún no has marcado fondos como favoritos.";
        return "No hay fondos de este tipo.";
    }

    readonly property bool footerError: !root.active ? false
        : (root.onlineMode
            ? (WallpaperSettings.onlineError !== "")
            : (WallpaperSettings.extractError !== ""
                || WallpaperSettings.kdeSyncError !== ""))

    readonly property string footerText: {
        if (!root.active)
            return "";
        if (root.footerError) {
            if (root.onlineMode)
                return WallpaperSettings.onlineError;
            if (WallpaperSettings.extractError !== "")
                return "No se pudieron extraer los colores: "
                    + WallpaperSettings.extractError;
            return "Aviso al aplicar el fondo en KDE: "
                + WallpaperSettings.kdeSyncError;
        }
        if (root.statusMessage !== "")
            return root.statusMessage;
        if (root.onlineMode) {
            if (WallpaperSettings.onlineSearching || onlineDebounce.running)
                return "Buscando en "
                    + WallpaperLogic.onlineSourceLabel(WallpaperSettings.onlineSource)
                    + "…";
            if (WallpaperSettings.onlineDownloading)
                return "Descargando " + root.onlineDownloadingTitle() + "…";
            if (WallpaperSettings.onlineStatus !== "")
                return WallpaperSettings.onlineStatus;
            if (root.gridItems.length > 0)
                return "Pulsa una tarjeta para descargarla y aplicarla";
            return "";
        }
        if (root.gridItems.length > 0)
            return root.multiScreen
                ? "Pulsa una tarjeta para aplicarla · botón derecho: esta o todas"
                : "Pulsa una tarjeta para aplicarla · rueda o flechas para desplazarte";
        return "";
    }

    readonly property string footerHint: {
        if (!root.active || root.gridItems.length === 0)
            return "";
        return root.onlineMode ? "Enter descarga y aplica" : "Enter aplica";
    }

    readonly property var headerActions: {
        if (!root.active)
            return [];
        const actions = [];
        if (!root.onlineMode) {
            actions.push({
                key: "random",
                label: "Aleatorio",
                icon: "shuffle",
                primary: true,
                enabled: root.filteredWallpapers.length > 0
            });
        }
        actions.push({
            key: "panel",
            label: "Panel",
            icon: "sliders",
            primary: false,
            enabled: true
        });
        actions.push({
            key: "refresh",
            label: root.onlineMode
                ? (WallpaperSettings.onlineSearching ? "Buscando…" : "Buscar")
                : (WallpaperSettings.scanning ? "Recargando…" : "Recargar"),
            icon: root.onlineMode ? "search" : "refresh",
            primary: false,
            enabled: root.onlineMode ? !WallpaperSettings.onlineSearching : true
        });
        return actions;
    }

    // Búsqueda tolerante a mayúsculas y acentos ("cancion" encuentra "Canción").
    function normalizeText(value) {
        let text = String(value || "").toLowerCase();
        if (typeof text.normalize === "function")
            text = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
        return text;
    }

    function nameFromPath(path) {
        const base = WallpaperLogic.baseName(String(path || ""));
        const dot = base.lastIndexOf(".");
        return dot > 0 ? base.slice(0, dot) : base;
    }

    function itemName(item) {
        const path = String(item && item.path || "");
        const name = String(item && item.name || "").trim();
        return name.length > 0 ? name : root.nameFromPath(path);
    }

    function kindOf(item) {
        const path = String(item && item.path || "");
        return WallpaperLogic.normalizeKind(item && item.kind, path);
    }

    function kindText(item) {
        return WallpaperLogic.kindLabel(root.kindOf(item));
    }

    function previewSource(item) {
        const path = String(item && item.path || "");
        const thumb = String(item && item.thumb || "");
        if (thumb.length > 0)
            return thumb;
        return root.kindOf(item) === "image" ? path : "";
    }

    function countFor(filterKey) {
        if (filterKey === "online")
            return root.onlineItems.length;
        const all = root.allWallpapers;
        if (filterKey === "all")
            return all.length;
        let count = 0;
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (!item)
                continue;
            if (filterKey === "favorites") {
                if (root.favoriteList.indexOf(String(item.path || "")) !== -1)
                    ++count;
                continue;
            }
            const kind = root.kindOf(item);
            if (filterKey === "gif" ? kind === "animated" : kind === filterKey)
                ++count;
        }
        return count;
    }

    function filterLabel(option) {
        const key = String(option && option.key || "all");
        if (key === "online") {
            const count = root.onlineItems.length;
            return count > 0
                ? option.label + " (" + count + ")" : option.label;
        }
        return option.label + " (" + root.countFor(key) + ")";
    }

    function isFavorite(path) {
        return root.favoriteList.indexOf(String(path || "").trim()) !== -1;
    }

    function toggleFavorite(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return;
        const added = WallpaperSettings.toggleFavorite(target);
        const name = root.itemName({ path: target });
        root.statusMessage = added
            ? "Añadida a favoritas: " + name
            : "Quitada de favoritas: " + name;
    }

    function onlineDownloadingTitle() {
        const id = String(WallpaperSettings.onlineDownloadingId || "");
        const list = root.onlineItems;
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (item && String(item.id || "") === id) {
                const title = String(item.title || "").trim();
                return title.length > 0 ? title : id;
            }
        }
        return id.length > 0 ? id : "fondo";
    }

    function setFilter(key) {
        const next = String(key || "all");
        if (root.activeFilter === next)
            return;
        root.activeFilter = next;
        root.selectedIndex = 0;
        root.statusMessage = "";
        if (!root.onlineMode) {
            root.pendingOnlineSearch = false;
            WallpaperSettings.cancelQueuedOnlineSearch();
        }
        if (root.onlineMode)
            root.onlineEntered();
        if (galleryFlick)
            galleryFlick.contentY = 0;
        root.syncVisibleFirstRow(0, galleryFlick ? galleryFlick.height : 0);
        root.scrollToSelection(false);
    }

    function setOnlineSource(key) {
        const next = WallpaperLogic.normalizeOnlineSource(key);
        if (WallpaperLogic.normalizeOnlineSource(WallpaperSettings.onlineSource)
                === next)
            return;
        WallpaperSettings.onlineSource = next;
        WallpaperSettings.onlineResults = [];
        WallpaperSettings.onlinePage = 1;
        WallpaperSettings.onlineLastPage = 1;
        root.pendingOnlineSearch = false;
        root.pendingOnlinePage = 1;
        root.selectedIndex = 0;
        root.statusMessage = "";
        if (galleryFlick)
            galleryFlick.contentY = 0;
        root.syncVisibleFirstRow(0, galleryFlick ? galleryFlick.height : 0);
        root.searchOnlineNow(1);
    }

    function searchOnlineNow(page) {
        const nextPage = Math.max(1, Math.floor(Number(page) || 1));
        root.statusMessage = "";
        // Buscar ya sustituye al debounce pendiente: si no se detuviera, el
        // temporizador relanzaría la misma consulta 450 ms después.
        onlineDebounce.stop();
        WallpaperSettings.onlineStatus = "";
        WallpaperSettings.onlineError = "";
        // Refleja la consulta actual de inmediato aunque haya una búsqueda en
        // curso: su respuesta quedará marcada como obsoleta y se descartará.
        WallpaperSettings.onlineQuery = String(root.query || "").trim();
        if (WallpaperSettings.onlineSearching) {
            root.pendingOnlineSearch = true;
            root.pendingOnlinePage = nextPage;
            return;
        }
        root.pendingOnlineSearch = false;
        WallpaperSettings.searchOnline(
            WallpaperLogic.normalizeOnlineSource(WallpaperSettings.onlineSource),
            String(root.query || "").trim(), nextPage);
    }

    function onlineEntered() {
        const q = String(root.query || "").trim();
        const sameQuery =
            String(WallpaperSettings.onlineQuery || "").trim() === q;
        const source = WallpaperLogic.normalizeOnlineSource(
            WallpaperSettings.onlineSource);
        const targetSource = WallpaperLogic.normalizeOnlineSource(
            WallpaperSettings.onlineSearchTargetSource || source);
        const sameSource = targetSource === source;
        // Si ya hay una búsqueda en curso para esta misma consulta y fuente,
        // se espera a que termine; si cambió alguna, se encola la nueva.
        if (WallpaperSettings.onlineSearching) {
            if (!sameQuery || !sameSource)
                root.searchOnlineNow(1);
            return;
        }
        if (root.onlineItems.length === 0 || !sameQuery || !sameSource)
            root.searchOnlineNow(1);
    }

    function refreshCurrent() {
        if (root.onlineMode) {
            root.searchOnlineNow(1);
            return;
        }
        WallpaperSettings.refresh();
    }

    function scrollGalleryByWheel(event) {
        const maxY = Math.max(0,
            galleryFlick.contentHeight - galleryFlick.height);
        if (maxY <= 0) {
            event.accepted = false;
            return;
        }
        // angleDelta primero: en Wayland táctil los eventos con pixelDelta
        // pueden competir con el scroll interno de Flickable y devolver la
        // vista al punto inicial.
        const angle = event.angleDelta ? event.angleDelta.y : 0;
        const pixel = event.pixelDelta ? event.pixelDelta.y : 0;
        const delta = angle !== 0 ? (angle / 120) * 88 : pixel;
        if (delta === 0) {
            event.accepted = true;
            return;
        }
        scrollAnim.stop();
        if (typeof galleryFlick.cancelFlick === "function")
            galleryFlick.cancelFlick();
        galleryFlick.contentY = Math.max(0, Math.min(
            maxY, galleryFlick.contentY - delta));
        root.syncVisibleFirstRow(galleryFlick.contentY, galleryFlick.height);
        root.syncSelectionToView();
        event.accepted = true;
    }

    function runHeaderAction(key) {
        if (key === "random")
            root.applyRandom();
        else if (key === "panel")
            root.settingsRequested();
        else if (key === "refresh")
            root.refreshCurrent();
    }

    function select(index, scroll) {
        const list = root.gridItems;
        if (!list || list.length === 0) {
            root.selectedIndex = 0;
            return;
        }
        const clamped = Math.max(0, Math.min(index, list.length - 1));
        if (root.selectedIndex !== clamped)
            root.selectedIndex = clamped;
        if (scroll)
            root.scrollToSelection(true);
    }

    // Navegación por la rejilla: izquierda/derecha avanzan una tarjeta y
    // arriba/abajo una fila completa, sin salir del catálogo.
    function moveSelection(direction) {
        const list = root.gridItems;
        if (!list || list.length === 0)
            return;
        const count = list.length;
        const columns = Math.max(1, root.gridColumns);
        let next = root.safeIndex;
        if (direction === "left")
            next = Math.max(0, next - 1);
        else if (direction === "right")
            next = Math.min(count - 1, next + 1);
        else if (direction === "up")
            next = Math.max(0, next - columns);
        else
            next = Math.min(count - 1, next + columns);
        if (root.selectedIndex !== next)
            root.selectedIndex = next;
        root.statusMessage = "";
        root.scrollToSelection(true);
    }

    // Al desplazar la rejilla con la rueda o un gesto táctil, la selección
    // sigue a la primera tarjeta visible para que Enter aplique lo que se ve.
    function syncSelectionToView() {
        const list = root.gridItems;
        if (!list || list.length === 0)
            return;
        const columns = Math.max(1, root.gridColumns);
        const step = root.cardHeight + root.cardSpacing;
        if (step <= 0)
            return;
        const row = Math.max(0, Math.floor(galleryFlick.contentY / step));
        const index = Math.min(list.length - 1, row * columns);
        if (root.selectedIndex !== index) {
            root.selectedIndex = index;
            root.statusMessage = "";
        }
    }

    function activateCurrent() {
        const list = root.gridItems;
        if (!list || list.length === 0) {
            if (root.onlineMode && !WallpaperSettings.onlineSearching)
                root.searchOnlineNow();
            return;
        }
        const item = list[root.safeIndex];
        if (!item)
            return;
        if (root.onlineMode)
            root.applyOnline(item);
        else
            root.applyWallpaper(String(item.path || ""));
    }

    function applyRandom() {
        const list = root.filteredWallpapers;
        if (!list || list.length === 0)
            return;
        let index = Math.floor(Math.random() * list.length);
        const picked = list[index];
        if (list.length > 1 && String(picked.path || "") === root.currentPath) {
            index = (index + 1 + Math.floor(Math.random() * (list.length - 1)))
                % list.length;
        }
        root.select(index, true);
        root.applyWallpaper(String(list[index].path || ""));
    }

    function applyOnline(item) {
        if (!item || WallpaperSettings.onlineDownloading)
            return;
        root.statusMessage = "";
        const started = WallpaperSettings.downloadOnline(item, true);
        if (!started && WallpaperSettings.onlineError === "")
            root.statusMessage = "No se pudo iniciar la descarga.";
    }

    function applyWallpaper(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return;
        const name = root.itemName({ path: target });
        const applied = WallpaperSettings.setCurrent(target);
        // setCurrent enciende el motor por sí mismo; se conserva esta
        // comprobación para cubrir cualquier estado apagado previo.
        if (!WallpaperSettings.enabled)
            WallpaperSettings.setEnabled(true);
        root.statusMessage = applied
            ? "Fondo aplicado: " + name
            : "Ese fondo ya está activo: " + name;
    }

    // Aplica el fondo sólo a la pantalla de esta galería (perScreen); el
    // fondo global y el resto de pantallas no cambian.
    function applyWallpaperToScreen(path) {
        const target = String(path || "").trim();
        if (target.length === 0 || root.ownScreenName.length === 0)
            return;
        const name = root.itemName({ path: target });
        const applied = WallpaperSettings.setForScreen(root.ownScreenName, target);
        root.statusMessage = applied
            ? "Fondo en " + root.ownScreenName + ": " + name
            : "Ese fondo ya está en " + root.ownScreenName + ": " + name;
    }

    // Aplica el fondo a todas las pantallas (global) y retira cualquier
    // asignación por pantalla: vuelta al comportamiento de una sola imagen.
    function applyWallpaperToAll(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return;
        const name = root.itemName({ path: target });
        const cleared = WallpaperSettings.clearAllScreens();
        const applied = WallpaperSettings.setCurrent(target);
        if (!WallpaperSettings.enabled)
            WallpaperSettings.setEnabled(true);
        root.statusMessage = applied || cleared
            ? "Fondo en todas las pantallas: " + name
            : "Ese fondo ya está en todas las pantallas: " + name;
    }

    // Nombre de pantalla al que está asignado un fondo, o "" si es el global.
    function screenAssignedTo(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return "";
        const map = root.perScreenMap || {};
        const names = Object.keys(map);
        for (let i = 0; i < names.length; ++i) {
            if (String(map[names[i]] || "").trim() === target)
                return names[i];
        }
        return "";
    }

    // Etiqueta corta del badge de asignación por pantalla de una tarjeta.
    function perScreenBadge(path) {
        const screenName = root.screenAssignedTo(path);
        if (screenName.length === 0)
            return "";
        return screenName === root.ownScreenName
            ? "Esta pantalla"
            : "En " + screenName;
    }

    function scrollToSelection(animate) {
        if (galleryFlick.height <= 0 || galleryFlick.contentHeight <= 0)
            return;
        const columns = Math.max(1, root.gridColumns);
        const step = root.cardHeight + root.cardSpacing;
        const list = root.gridItems;
        const index = list && list.length > 0 ? root.safeIndex : 0;
        const row = Math.floor(index / columns);
        const maxY = Math.max(0, galleryFlick.contentHeight - galleryFlick.height);
        const target = Math.max(0, Math.min(
            row * step - (galleryFlick.height - root.cardHeight) / 2, maxY));
        scrollAnim.stop();
        if (animate && !galleryFlick.dragging && !galleryFlick.moving) {
            scrollAnim.to = target;
            scrollAnim.start();
        } else {
            galleryFlick.contentY = target;
        }
    }

    function clampSelection() {
        // `gridItems` puede ser undefined antes de que su binding se evalúe
        // (arranque o cambio de `active`): se trata como lista vacía.
        const count = (root.gridItems
            && typeof root.gridItems.length === "number")
            ? root.gridItems.length : 0;
        if (count === 0) {
            if (root.selectedIndex !== 0)
                root.selectedIndex = 0;
            return;
        }
        if (root.selectedIndex >= count)
            root.selectedIndex = count - 1;
        if (root.selectedIndex < 0)
            root.selectedIndex = 0;
        // No se fuerza scroll aquí: al terminar un escaneo o cambiar las
        // favoritas no debe devolverse la vista a la tarjeta seleccionada.
    }

    onFilteredWallpapersChanged: if (root.active) root.clampSelection()
    onOnlineItemsChanged: if (root.active) root.clampSelection()
    // Un resize o el cambio touch altera el paso de fila aunque contentY no
    // cambie: recalcular el entero conserva la ventana bajo el mismo punto.
    onCardHeightChanged: root.syncVisibleFirstRow(
        galleryFlick.contentY, galleryFlick.height)
    onCardSpacingChanged: root.syncVisibleFirstRow(
        galleryFlick.contentY, galleryFlick.height)
    onVisibleFirstRowChanged: root.syncGallerySlots()
    onActiveChanged: root.syncGallerySlots()
    onGridItemsChanged: root.syncGallerySlots()
    onGridColumnsChanged: root.syncGallerySlots()
    onGridItemCountChanged: root.syncGallerySlots()
    onWindowPoolRowsChanged: root.syncGallerySlots()
    onPoolSizeChanged: root.syncGallerySlots()
    Component.onCompleted: root.syncGallerySlots()
    // Carga perezosa del catálogo: al mostrarse la galería se asegura un
    // escaneo si aún no existe; no se lanza al arrancar la shell.
    Timer {
        interval: 0
        repeat: false
        running: root.active && root.visible
            && !WallpaperSettings.catalogLoaded
        onTriggered: WallpaperSettings.ensureCatalog()
    }
    onQueryChanged: {
        root.selectedIndex = 0;
        root.statusMessage = "";
        if (galleryFlick)
            galleryFlick.contentY = 0;
        root.syncVisibleFirstRow(0, galleryFlick ? galleryFlick.height : 0);
        if (root.onlineMode) {
            // La consulta visible manda desde ya: una respuesta en vuelo de
            // la consulta anterior quedará marcada como obsoleta. Limpiar los
            // resultados viejos evita que Enter aplique una tarjeta de la
            // consulta anterior durante el debounce.
            WallpaperSettings.onlineQuery = String(root.query || "").trim();
            WallpaperSettings.onlineResults = [];
            WallpaperSettings.onlinePage = 1;
            WallpaperSettings.onlineLastPage = 1;
            WallpaperSettings.onlineStatus = "";
            WallpaperSettings.onlineError = "";
            onlineDebounce.stop();
            if (root.visible)
                onlineDebounce.restart();
        }
    }
    onVisibleChanged: {
        if (!root.visible) {
            scrollAnim.stop();
            onlineDebounce.stop();
            root.pendingOnlineSearch = false;
            WallpaperSettings.cancelQueuedOnlineSearch();
            return;
        }
        root.statusMessage = "";
        if (root.onlineMode)
            root.onlineEntered();
        root.clampSelection();
        Qt.callLater(function() {
            if (root.visible)
                root.scrollToSelection(false);
        });
    }

    Connections {
        target: WallpaperSettings
        function onOnlineSearchingChanged() {
            if (!WallpaperSettings.onlineSearching
                    && root.pendingOnlineSearch
                    && root.onlineMode && root.visible) {
                const page = root.pendingOnlinePage;
                root.pendingOnlineSearch = false;
                root.pendingOnlinePage = 1;
                root.searchOnlineNow(page);
            }
        }
    }

    Timer {
        id: onlineDebounce
        interval: 450
        repeat: false
        onTriggered: {
            if (root.onlineMode && root.visible)
                root.searchOnlineNow(1);
        }
    }

    NumberAnimation {
        id: scrollAnim
        target: galleryFlick
        property: "contentY"
        duration: Theme.dur
        easing.type: Easing.OutQuart
    }

    Column {
        id: topStack
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        spacing: root.touchLayout ? 10 : 8

        // ── Cabecera ───────────────────────────────────────────────────
        Item {
            id: header
            width: parent.width
            height: root.touchLayout ? 44 : 32

            Row {
                anchors {
                    left: parent.left
                    right: headerActionsRow.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                spacing: root.touchLayout ? 10 : 8

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.touchLayout ? 22 : 18
                    height: width

                    LineIcon {
                        id: headerLineIcon
                        anchors.centerIn: parent
                        name: "wallpaper"
                        size: root.touchLayout ? 22 : 18
                        color: Theme.m3Primary
                    }

                    IconImage {
                        anchors.centerIn: parent
                        visible: !headerLineIcon.available
                        implicitSize: root.touchLayout ? 22 : 18
                        source: headerLineIcon.available ? ""
                            : IconResolver.source("preferences-desktop-wallpaper",
                                "image-x-generic")
                        layer.enabled: !headerLineIcon.available
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.m3Primary
                        }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - (root.touchLayout ? 32 : 26)
                    spacing: 1

                    Text {
                        width: parent.width
                        text: "Fondos de pantalla"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 15 : 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        width: parent.width
                        text: root.subtitleText
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 11 : 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }

            Row {
                id: headerActionsRow
                anchors {
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                spacing: root.touchLayout ? 8 : 6

                Repeater {
                    model: root.active ? root.headerActions : []

                    delegate: StyledSurface {
                        id: headerAction
                        required property var modelData
                        readonly property bool actionEnabled:
                            modelData.enabled !== false
                        readonly property bool actionPrimary:
                            modelData.primary === true && actionEnabled

                        width: actionRow.implicitWidth
                            + (root.touchLayout ? 28 : 20)
                        height: root.touchLayout ? 40 : 28
                        radius: height / 2
                        variant: !actionEnabled ? "chip"
                            : (actionPrimary
                                ? (actionHover.hovered ? "primaryFocus" : "primary")
                                : (actionHover.hovered ? "focus" : "chip"))
                        showBorder: false
                        opacity: actionEnabled ? 1 : 0.55
                        activeFocusOnTab: actionEnabled
                        Accessible.role: Accessible.Button
                        Accessible.name: String(modelData.label || "")
                        Accessible.description: root.onlineMode
                            ? "Acciones de fondos online" : "Acciones de fondos"

                        Keys.onReturnPressed: if (actionEnabled)
                            root.runHeaderAction(modelData.key)
                        Keys.onSpacePressed: if (actionEnabled)
                            root.runHeaderAction(modelData.key)

                        Row {
                            id: actionRow
                            anchors.centerIn: parent
                            spacing: root.touchLayout ? 7 : 5

                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: root.touchLayout ? 16 : 13
                                height: width

                                LineIcon {
                                    id: actionLineIcon
                                    anchors.centerIn: parent
                                    name: String(headerAction.modelData.icon || "")
                                    size: root.touchLayout ? 16 : 13
                                    color: headerAction.actionPrimary
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.iconTintMuted
                                }

                                IconImage {
                                    anchors.centerIn: parent
                                    visible: !actionLineIcon.available
                                    implicitSize: root.touchLayout ? 16 : 13
                                    source: actionLineIcon.available ? ""
                                        : IconResolver.source(
                                            String(headerAction.modelData.icon || ""),
                                            "view-refresh")
                                    layer.enabled: !actionLineIcon.available
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: headerAction.actionPrimary
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.iconTintMuted
                                    }
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(headerAction.modelData.label || "")
                                color: headerAction.actionPrimary
                                    ? Theme.surfaceItemColor("primary") : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchLayout ? 12 : 10
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled && headerAction.actionEnabled
                            id: actionHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: headerAction.actionEnabled
                            acceptedButtons: Qt.LeftButton
                            cursorShape: enabled
                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.runHeaderAction(headerAction.modelData.key)
                        }
                    }
                }
            }
        }

        // ── Fondo activo ───────────────────────────────────────────────
        StyledSurface {
            id: activeBanner
            width: parent.width
            height: root.hasActive
                ? (root.touchLayout ? 88 : 64)
                : (root.touchLayout ? 64 : 48)
            visible: root.allWallpapers.length > 0 || root.hasActive
            variant: "chip"
            radius: Theme.radiusSmall
            showBorder: false

            Row {
                anchors {
                    fill: parent
                    margins: root.touchLayout ? 10 : 8
                }
                spacing: root.touchLayout ? 12 : 10

                Rectangle {
                    id: activeThumb
                    width: Math.round(height * 16 / 9)
                    height: parent.height
                    radius: Theme.radiusSmall
                    color: Theme.chipHover
                    clip: true

                    Image {
                        id: activeImage
                        anchors.fill: parent
                        visible: root.activePreview.length > 0
                            && status === Image.Ready
                        source: root.activePreview
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        smooth: true
                        sourceSize.width: 256
                        sourceSize.height: 144
                    }

                    LineIcon {
                        id: activeFallbackLine
                        anchors.centerIn: parent
                        visible: !root.hasActive
                            || root.activePreview.length === 0
                            || activeImage.status !== Image.Ready
                        name: "wallpaper"
                        size: root.touchLayout ? 24 : 20
                        color: Theme.iconTintMuted
                    }

                    IconImage {
                        anchors.centerIn: parent
                        visible: !activeFallbackLine.available
                            && (!root.hasActive
                                || root.activePreview.length === 0
                                || activeImage.status !== Image.Ready)
                        implicitSize: root.touchLayout ? 24 : 20
                        source: activeFallbackLine.available ? ""
                            : IconResolver.source("preferences-desktop-wallpaper",
                                "image-x-generic")
                        layer.enabled: !activeFallbackLine.available
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.iconTintMuted
                        }
                    }
                }

                Column {
                    id: activeTextColumn
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - activeThumb.width
                        - (activeBadge.visible
                            ? activeBadge.width + parent.spacing : 0)
                        - parent.spacing
                    spacing: 2

                    Text {
                        width: parent.width
                        text: root.hasActive ? "FONDO ACTIVO" : "SIN FONDO ACTIVO"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 11 : 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        width: parent.width
                        text: root.hasActive
                            ? root.activeName : "Elige un fondo de la galería"
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 14 : 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        width: parent.width
                        text: root.activeMeta
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 11 : 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                StyledSurface {
                    id: activeBadge
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.hasActive
                    width: activeBadgeRow.implicitWidth
                        + (root.touchLayout ? 16 : 12)
                    height: root.touchLayout ? 26 : 20
                    radius: height / 2
                    variant: "primary"
                    showBorder: false

                    Row {
                        id: activeBadgeRow
                        anchors.centerIn: parent
                        spacing: 4

                        LineIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "check"
                            size: root.touchLayout ? 12 : 11
                            color: Theme.surfaceItemColor("primary")
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Activo"
                            color: Theme.surfaceItemColor("primary")
                            font.family: Theme.fontUI
                            font.pixelSize: root.touchLayout ? 11 : 9
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }

        // ── Filtros por tipo y fuente online ───────────────────────────
        Item {
            id: filterBar
            width: parent.width
            height: filterStack.implicitHeight

            Column {
                id: filterStack
                width: parent.width
                spacing: root.touchLayout ? 8 : 6

                // Flow en vez de Row: con los seis filtros y recuentos de dos
                // o tres cifras, en tarjetas estrechas o en touch las chips
                // bajan de línea en vez de recortarse por la derecha.
                Flow {
                    id: filterRow
                    width: parent.width
                    height: childrenRect.height
                    spacing: root.touchLayout ? 6 : 6

                    Repeater {
                        model: root.active ? root.filterOptions : []

                        delegate: StyledSurface {
                            id: filterChip
                            required property var modelData
                            readonly property bool active:
                                !!(root && root.activeFilter === filterChip.modelData.key)

                            width: filterLabel.implicitWidth
                                + (root.touchLayout ? 28 : 20)
                            height: root.touchLayout ? 36 : 26
                            radius: height / 2
                            variant: filterChip.active ? "primary" : "chip"
                            showBorder: false
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: "Filtrar " + filterChip.modelData.label

                            Keys.onReturnPressed:
                                root.setFilter(filterChip.modelData.key)
                            Keys.onSpacePressed:
                                root.setFilter(filterChip.modelData.key)

                            StyledSurface {
                                anchors.fill: parent
                                variant: "focus"
                                radius: height / 2
                                showBorder: false
                                opacity: !filterChip.active
                                    && filterHover.hovered ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            Text {
                                id: filterLabel
                                anchors.centerIn: parent
                                text: root.filterLabel(filterChip.modelData)
                                color: filterChip.active
                                    ? Theme.surfaceItemColor("primary") : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchLayout ? 12 : 10
                                font.weight: Font.DemiBold
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: filterHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.setFilter(filterChip.modelData.key)
                            }
                        }
                    }
                }

                Text {
                    visible: !root.onlineMode && WallpaperSettings.scanning
                        && root.allWallpapers.length > 0
                    text: "Actualizando…"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: 10
                }

                // Flow en vez de Row: con dos fuentes, el contador de página
                // y las flechas, en tarjetas estrechas la fila se reparte en
                // dos líneas en vez de desbordar por la derecha.
                Flow {
                    id: onlineSourceRow
                    width: parent.width
                    height: childrenRect.height
                    visible: root.onlineMode
                    spacing: root.touchLayout ? 8 : 6

                    Repeater {
                        model: root.active && root.onlineMode
                            ? root.onlineSources : []

                        delegate: StyledSurface {
                            id: sourceChip
                            required property var modelData
                            readonly property bool active:
                                WallpaperLogic.normalizeOnlineSource(
                                    WallpaperSettings.onlineSource)
                                    === sourceChip.modelData.key

                            width: sourceRow.implicitWidth
                                + (root.touchLayout ? 28 : 20)
                            height: root.touchLayout ? 36 : 24
                            radius: height / 2
                            variant: sourceChip.active ? "primary" : "chip"
                            showBorder: false
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: "Fuente " + sourceChip.modelData.label

                            Keys.onReturnPressed:
                                root.setOnlineSource(sourceChip.modelData.key)
                            Keys.onSpacePressed:
                                root.setOnlineSource(sourceChip.modelData.key)

                            StyledSurface {
                                anchors.fill: parent
                                variant: "focus"
                                radius: height / 2
                                showBorder: false
                                opacity: !sourceChip.active
                                    && sourceHover.hovered ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            Row {
                                id: sourceRow
                                anchors.centerIn: parent
                                spacing: 5

                                LineIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "globe"
                                    size: root.touchLayout ? 14 : 12
                                    color: sourceChip.active
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.iconTintMuted
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: sourceChip.modelData.label
                                    color: sourceChip.active
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchLayout ? 11 : 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: sourceHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked:
                                    root.setOnlineSource(sourceChip.modelData.key)
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WallpaperSettings.onlineSearching
                            ? "Buscando…"
                            : (root.onlineItems.length > 0
                                ? "Página " + WallpaperSettings.onlinePage
                                    + " de " + WallpaperSettings.onlineLastPage
                                : "")
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 11 : 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    StyledSurface {
                        id: onlinePrevButton
                        readonly property bool canGo:
                            !WallpaperSettings.onlineSearching
                            && WallpaperSettings.onlinePage > 1
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.onlineItems.length > 0
                            && WallpaperSettings.onlineLastPage > 1
                        width: root.touchLayout ? 36 : 26
                        height: width
                        radius: width / 2
                        variant: onlinePrevButton.canGo && onlinePrevHover.hovered
                            ? "focus" : "chip"
                        showBorder: false
                        opacity: onlinePrevButton.canGo ? 1 : 0.45
                        activeFocusOnTab: onlinePrevButton.canGo
                        Accessible.role: Accessible.Button
                        Accessible.name: "Página anterior"

                        LineIcon {
                            anchors.centerIn: parent
                            name: "chevron-left"
                            size: root.touchLayout ? 16 : 14
                            color: Theme.iconTintMuted
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                                && onlinePrevButton.canGo
                            id: onlinePrevHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: onlinePrevButton.canGo
                            acceptedButtons: Qt.LeftButton
                            cursorShape: enabled
                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.searchOnlineNow(
                                WallpaperSettings.onlinePage - 1)
                        }
                    }

                    StyledSurface {
                        id: onlineNextButton
                        readonly property bool canGo:
                            !WallpaperSettings.onlineSearching
                            && WallpaperSettings.onlinePage
                                < WallpaperSettings.onlineLastPage
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.onlineItems.length > 0
                            && WallpaperSettings.onlineLastPage > 1
                        width: root.touchLayout ? 36 : 26
                        height: width
                        radius: width / 2
                        variant: onlineNextButton.canGo && onlineNextHover.hovered
                            ? "focus" : "chip"
                        showBorder: false
                        opacity: onlineNextButton.canGo ? 1 : 0.45
                        activeFocusOnTab: onlineNextButton.canGo
                        Accessible.role: Accessible.Button
                        Accessible.name: "Página siguiente"

                        LineIcon {
                            anchors.centerIn: parent
                            name: "chevron-right"
                            size: root.touchLayout ? 16 : 14
                            color: Theme.iconTintMuted
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                                && onlineNextButton.canGo
                            id: onlineNextHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: onlineNextButton.canGo
                            acceptedButtons: Qt.LeftButton
                            cursorShape: enabled
                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.searchOnlineNow(
                                WallpaperSettings.onlinePage + 1)
                        }
                    }
                }
            }
        }
    }

    // La rueda se captura en la raíz (ancestro del Flickable) y se bloquea
    // antes de llegar a él: en Wayland táctil, si el Flickable también ve el
    // evento con pixelDelta, revierte la vista al inicio del gesto.
    WheelHandler {
        blocking: true
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) {
            root.scrollGalleryByWheel(event);
        }
    }

    // ── Galería en rejilla (desplazamiento vertical) ───────────────────
    Item {
        id: galleryArea
        anchors {
            top: topStack.bottom
            topMargin: root.touchLayout ? 10 : 8
            left: parent.left
            right: parent.right
            bottom: footer.top
            bottomMargin: 4
        }
        clip: true

        Flickable {
            id: galleryFlick
            anchors.fill: parent
            contentWidth: width
            // Altura de TODOS los ítems (catálogo completo), no la del Grid
            // parcial: la ventana se desplaza dentro de este espacio total.
            contentHeight: Math.max(galleryFlick.height,
                root.gridContentHeight + 4)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height
            visible: root.active && root.gridItems.length > 0

            onContentYChanged: root.syncVisibleFirstRow(
                galleryFlick.contentY, galleryFlick.height)
            onHeightChanged: root.syncVisibleFirstRow(
                galleryFlick.contentY, galleryFlick.height)
            onMovementStarted: scrollAnim.stop()
            onFlickEnded: root.syncSelectionToView()

            Item {
                id: galleryGrid
                x: 0
                y: 0
                width: galleryFlick.width
                height: Math.max(0, root.gridContentHeight + 4)

                Repeater {
                    model: root.poolSize

                    delegate: Rectangle {
                        id: wallpaperCard
                        required property int index
                        // El pool fija el número de slots; cada slot recibe su
                        // tarjeta del catálogo y conserva la misma mientras
                        // siga en la ventana de overscan.
                        readonly property var itemData:
                            root.itemAtSlot(wallpaperCard.index) || ({})
                        readonly property int absoluteIndex:
                            root.slotIndexAt(wallpaperCard.index)
                        readonly property bool populated:
                            wallpaperCard.absoluteIndex >= 0
                            && wallpaperCard.absoluteIndex
                                < root.gridItems.length
                        readonly property int slotColumn:
                            Math.max(0, wallpaperCard.absoluteIndex)
                            % Math.max(1, root.gridColumns)
                        readonly property int slotRow: Math.floor(
                            Math.max(0, wallpaperCard.absoluteIndex)
                            / Math.max(1, root.gridColumns))
                        visible: wallpaperCard.populated
                        x: wallpaperCard.slotColumn
                            * (root.cardWidth + root.cardSpacing)
                        y: 2 + wallpaperCard.slotRow
                            * (root.cardHeight + root.cardSpacing)

                        readonly property bool isOnline: root.onlineMode
                        readonly property string itemId:
                            String(wallpaperCard.itemData.id || "")
                        readonly property string path: wallpaperCard.isOnline
                            ? "" : String(wallpaperCard.itemData.path || "")
                        readonly property string onlinePath:
                            wallpaperCard.isOnline
                                ? String(wallpaperCard.itemData.path || "")
                                : ""
                        readonly property bool current: root.currentPath.length > 0
                            && WallpaperSettings.enabled
                            && (wallpaperCard.isOnline
                                ? (wallpaperCard.onlinePath.length > 0
                                    && root.currentPath === wallpaperCard.onlinePath)
                                : root.currentPath === wallpaperCard.path)
                        readonly property bool selected:
                            root.safeIndex === wallpaperCard.absoluteIndex
                            && root.gridItems.length > 0
                        readonly property bool downloading: wallpaperCard.isOnline
                            && WallpaperSettings.onlineDownloading
                            && WallpaperSettings.onlineDownloadingId
                                === wallpaperCard.itemId
                        readonly property bool downloaded: wallpaperCard.isOnline
                            && wallpaperCard.itemData.downloaded === true
                        readonly property bool favorite: !wallpaperCard.isOnline
                            && root.favoriteList.indexOf(
                                wallpaperCard.path) !== -1
                        readonly property string title: wallpaperCard.isOnline
                            ? (String(wallpaperCard.itemData.title || "").trim()
                                || wallpaperCard.itemId || "Fondo")
                            : root.itemName(wallpaperCard.itemData)
                        readonly property string preview: wallpaperCard.isOnline
                            ? String(wallpaperCard.itemData.thumbUrl || "")
                            : root.previewSource(wallpaperCard.itemData)
                        readonly property string previewUrl: {
                            if (wallpaperCard.preview.length === 0)
                                return "";
                            return wallpaperCard.isOnline
                                ? wallpaperCard.preview
                                : WallpaperLogic.fileUrl(wallpaperCard.preview);
                        }
                        readonly property string kind: wallpaperCard.isOnline
                            ? "online" : root.kindOf(wallpaperCard.itemData)
                        readonly property string badgeText: wallpaperCard.isOnline
                            ? (String(wallpaperCard.itemData.resolution || "")
                                + (String(wallpaperCard.itemData.resolution || "").length > 0
                                    ? " · " : "")
                                + WallpaperLogic.onlineSourceLabel(
                                    wallpaperCard.itemData.source
                                        || WallpaperSettings.onlineSource))
                            : root.kindText(wallpaperCard.itemData)
                        // Badge de fondo asignado a una pantalla concreta
                        // (perScreen): vacío si el fondo es el global.
                        readonly property string screenBadge: wallpaperCard.isOnline
                            ? "" : root.perScreenBadge(wallpaperCard.path)
                        readonly property bool hasScreenBadge:
                            wallpaperCard.screenBadge.length > 0

                        width: root.cardWidth
                        height: root.cardHeight
                        radius: Theme.radiusSmall
                        color: Theme.chip
                        clip: true
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: wallpaperCard.title
                        Accessible.description: wallpaperCard.isOnline
                            ? "Fondo online: " + wallpaperCard.badgeText
                            : root.kindText(wallpaperCard.itemData)

                        Keys.onReturnPressed: {
                            root.select(wallpaperCard.absoluteIndex, false);
                            if (wallpaperCard.isOnline)
                                root.applyOnline(wallpaperCard.itemData);
                            else
                                root.applyWallpaper(wallpaperCard.path);
                        }
                        Keys.onSpacePressed: {
                            root.select(wallpaperCard.absoluteIndex, false);
                            if (wallpaperCard.isOnline)
                                root.applyOnline(wallpaperCard.itemData);
                            else
                                root.applyWallpaper(wallpaperCard.path);
                        }

                        // Hover por opacidad en una capa aparte para no
                        // interpolar colores hacia transparente.
                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: Theme.chipHover
                            opacity: cardHover.hovered ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.durFast
                                    easing.type: Easing.OutQuart
                                }
                            }
                        }

                        Column {
                            anchors.fill: parent
                            anchors.margins: root.touchLayout ? 8 : 6
                            spacing: root.touchLayout ? 6 : 4

                            Rectangle {
                                width: parent.width
                                height: root.thumbHeight
                                radius: Theme.radiusSmall
                                color: Theme.chipHover
                                clip: true

                                Image {
                                    id: previewImage
                                    anchors.fill: parent
                                    visible: wallpaperCard.preview.length > 0
                                        && status === Image.Ready
                                    source: wallpaperCard.previewUrl
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    // Sin caché global: el pool fijo conserva
                                    // las miniaturas visibles y acota la
                                    // memoria al tamaño de la ventana.
                                    cache: false
                                    smooth: true
                                    sourceSize.width: 320
                                    sourceSize.height: 180
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    visible: wallpaperCard.preview.length === 0
                                        || previewImage.status !== Image.Ready

                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 24
                                        height: 24

                                        LineIcon {
                                            id: cardFallbackIcon
                                            anchors.centerIn: parent
                                            name: wallpaperCard.isOnline
                                                ? "globe"
                                                : (wallpaperCard.kind === "image"
                                                    ? "wallpaper" : "play")
                                            size: 22
                                            color: Theme.iconTintMuted
                                        }

                                        IconImage {
                                            anchors.centerIn: parent
                                            visible: !cardFallbackIcon.available
                                            implicitSize: 22
                                            source: cardFallbackIcon.available
                                                ? "" : IconResolver.source(
                                                    wallpaperCard.isOnline
                                                        ? "network-workgroup"
                                                        : (wallpaperCard.kind
                                                                === "image"
                                                            ? "preferences-desktop-wallpaper"
                                                            : "media-playback-start"),
                                                    "image-x-generic")
                                            layer.enabled: !cardFallbackIcon.available
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: Theme.iconTintMuted
                                            }
                                        }
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: Math.max(0, parent.parent.width - 12)
                                        horizontalAlignment: Text.AlignHCenter
                                        visible: !wallpaperCard.isOnline
                                            && wallpaperCard.kind !== "image"
                                        text: root.kindText(wallpaperCard.itemData)
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                // Marca de reproducción en medios animados con
                                // miniatura ya cargada.
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: !wallpaperCard.isOnline
                                        && wallpaperCard.kind !== "image"
                                        && wallpaperCard.preview.length > 0
                                        && previewImage.status === Image.Ready
                                    width: root.touchLayout ? 34 : 28
                                    height: width
                                    radius: width / 2
                                    color: Theme.surface

                                    LineIcon {
                                        anchors.centerIn: parent
                                        name: "play"
                                        size: root.touchLayout ? 16 : 14
                                        color: Theme.m3Primary
                                    }
                                }

                                Rectangle {
                                    anchors {
                                        left: parent.left
                                        bottom: parent.bottom
                                        margins: 5
                                    }
                                    width: typeLabel.implicitWidth
                                        + (root.touchLayout ? 16 : 10)
                                    height: root.touchLayout ? 24 : 17
                                    radius: root.touchLayout ? 8 : 5
                                    color: Theme.chipHover

                                    Text {
                                        id: typeLabel
                                        anchors.centerIn: parent
                                        text: wallpaperCard.badgeText
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 9
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                // Badge de asignación por pantalla: a la
                                // izquierda del de estado para no pisarlo.
                                StyledSurface {
                                    anchors {
                                        top: parent.top
                                        right: cardStateBadge.left
                                        rightMargin: 4
                                        topMargin: 5
                                    }
                                    visible: wallpaperCard.hasScreenBadge
                                    width: screenBadgeLabel.implicitWidth
                                        + (root.touchLayout ? 16 : 10)
                                    height: root.touchLayout ? 24 : 17
                                    radius: height / 2
                                    variant: "chip"
                                    showBorder: false

                                    Text {
                                        id: screenBadgeLabel
                                        anchors.centerIn: parent
                                        text: wallpaperCard.screenBadge
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 9
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                StyledSurface {
                                    id: cardStateBadge
                                    anchors {
                                        top: parent.top
                                        right: parent.right
                                        topMargin: 5
                                        rightMargin: 5
                                    }
                                    visible: wallpaperCard.current
                                        || wallpaperCard.downloading
                                        || wallpaperCard.downloaded
                                    width: stateLabel.implicitWidth
                                        + (root.touchLayout ? 20 : 14)
                                    height: root.touchLayout ? 24 : 18
                                    radius: height / 2
                                    variant: wallpaperCard.current
                                        || wallpaperCard.downloaded
                                        ? "primary" : "chip"
                                    showBorder: false

                                    Text {
                                        id: stateLabel
                                        anchors.centerIn: parent
                                        text: wallpaperCard.current ? "Activo"
                                            : (wallpaperCard.downloading
                                                ? "Descargando…"
                                                : "En carpeta")
                                        color: wallpaperCard.current
                                            || wallpaperCard.downloaded
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 11 : 9
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Text {
                                width: parent.width
                                text: wallpaperCard.title
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: root.touchLayout ? 13 : 11
                                font.weight: wallpaperCard.current
                                    || wallpaperCard.selected
                                    ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        // Foco de teclado: contorno de acento de 1 px, como
                        // el foco de búsqueda del menú; el activo lleva 2 px.
                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: "transparent"
                            border.width: wallpaperCard.current
                                ? 2 : (wallpaperCard.selected ? 1 : 0)
                            border.color: Theme.m3Primary
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: cardHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    // Menú contextual de alcance: con dos
                                    // pantallas se elige esta o todas; con una
                                    // sola, el clic izquierdo ya aplica y el
                                    // derecho se ignora (activa la tarjeta).
                                    root.select(
                                        wallpaperCard.absoluteIndex, false);
                                    if (!wallpaperCard.isOnline
                                            && root.multiScreen
                                            && root.ownScreenName.length > 0)
                                        cardMenuOpen.open = true;
                                    mouse.accepted = true;
                                    return;
                                }
                                root.select(
                                    wallpaperCard.absoluteIndex, false);
                                if (wallpaperCard.isOnline)
                                    root.applyOnline(wallpaperCard.itemData);
                                else
                                    root.applyWallpaper(wallpaperCard.path);
                            }
                        }

                        // Menú contextual (clic derecho, sólo local y con
                        // varias pantallas): alcance del fondo. Popup propio
                        // estilo repo anclado a la esquina inferior de la
                        // tarjeta; cada fila aplica y cierra.
                        StyledSurface {
                            id: cardScreenMenu
                            anchors {
                                left: parent.left
                                bottom: parent.bottom
                                leftMargin: 6
                                bottomMargin: 6
                            }
                            z: 30
                            visible: cardMenuOpen.open
                            width: Math.max(
                                cardMenuThisLabel.implicitWidth,
                                cardMenuAllLabel.implicitWidth)
                                + (root.touchLayout ? 28 : 20)
                            height: cardMenuColumn.implicitHeight
                                + (root.touchLayout ? 16 : 12)
                            radius: Theme.radiusSmall
                            variant: "popup"
                            showBorder: false

                            Column {
                                id: cardMenuColumn
                                anchors.fill: parent
                                anchors.margins: root.touchLayout ? 8 : 6
                                spacing: root.touchLayout ? 6 : 4

                                StyledSurface {
                                    width: parent.width
                                    height: root.touchLayout ? 36 : 26
                                    radius: Theme.radiusSmall
                                    variant: cardMenuThisHover.hovered
                                        ? "focus" : "chip"
                                    showBorder: false
                                    opacity: cardMenuThisHover.hovered ? 1 : 0

                                    Text {
                                        id: cardMenuThisLabel
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: root.touchLayout ? 8 : 6
                                        width: parent.width
                                            - (root.touchLayout ? 16 : 12)
                                        text: "Aplicar en esta pantalla"
                                            + (root.ownScreenName.length > 0
                                                ? " (" + root.ownScreenName + ")"
                                                : "")
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 12 : 10
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    HoverHandler {
                                        enabled: !HandheldMode.enabled
                                        id: cardMenuThisHover
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            cardMenuOpen.open = false;
                                            root.applyWallpaperToScreen(
                                                wallpaperCard.path);
                                        }
                                    }
                                }

                                StyledSurface {
                                    width: parent.width
                                    height: root.touchLayout ? 36 : 26
                                    radius: Theme.radiusSmall
                                    variant: "focus"
                                    showBorder: false
                                    opacity: cardMenuAllHover.hovered ? 1 : 0

                                    Text {
                                        id: cardMenuAllLabel
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: root.touchLayout ? 8 : 6
                                        width: parent.width
                                            - (root.touchLayout ? 16 : 12)
                                        text: "Aplicar en todas"
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: root.touchLayout ? 12 : 10
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    HoverHandler {
                                        enabled: !HandheldMode.enabled
                                        id: cardMenuAllHover
                                        cursorShape: Qt.PointingHandCursor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            cardMenuOpen.open = false;
                                            root.applyWallpaperToAll(
                                                wallpaperCard.path);
                                        }
                                    }
                                }
                            }
                        }

                        // Estado abierto del popup anterior (una sola
                        // tarjeta a la vez: al abrir otra se cierra éste por
                        // reciclaje de slot; el fondo fuera de la tarjeta lo
                        // cierra al aplicar o al seleccionar otra).
                        QtObject {
                            id: cardMenuOpen
                            property bool open: false
                        }

                        // Estrella de favorito (sólo fondos locales): se
                        // declara encima del MouseArea de la tarjeta para
                        // consumir su propio clic sin aplicar el fondo.
                        StyledSurface {
                            id: cardFavorite
                            anchors {
                                top: parent.top
                                left: parent.left
                                margins: 5
                            }
                            visible: !wallpaperCard.isOnline
                            width: root.touchLayout ? 36 : 24
                            height: width
                            radius: width / 2
                            variant: wallpaperCard.favorite
                                ? "primary" : "chip"
                            showBorder: false
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: wallpaperCard.favorite
                                ? "Quitar de favoritas" : "Añadir a favoritas"

                            Keys.onReturnPressed:
                                root.toggleFavorite(wallpaperCard.path)
                            Keys.onSpacePressed:
                                root.toggleFavorite(wallpaperCard.path)

                            LineIcon {
                                anchors.centerIn: parent
                                name: "star"
                                size: root.touchLayout ? 16 : 13
                                color: wallpaperCard.favorite
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.iconTint
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleFavorite(wallpaperCard.path)
                            }
                        }
                    }
                }
            }
        }

        // Estados vacíos, de carga y de error.
        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 24, 360)
            spacing: 8
            visible: root.active && root.gridItems.length === 0

            Item {
                width: parent.width
                height: 28

                Item {
                    anchors.centerIn: parent
                    width: 28
                    height: 28

                    LineIcon {
                        id: emptyLineIcon
                        anchors.centerIn: parent
                        name: root.onlineMode ? "globe" : "wallpaper"
                        size: 26
                        color: Theme.iconTintMuted
                    }

                    IconImage {
                        anchors.centerIn: parent
                        visible: !emptyLineIcon.available
                        implicitSize: 26
                        source: emptyLineIcon.available ? ""
                            : IconResolver.source(
                                root.onlineMode
                                    ? "network-workgroup"
                                    : "preferences-desktop-wallpaper",
                                "image-x-generic")
                        layer.enabled: !emptyLineIcon.available
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.iconTintMuted
                        }
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.emptyMessage
                color: root.footerError ? Theme.m3Error : Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 12
                wrapMode: Text.WordWrap
            }

            Item {
                width: parent.width
                height: 36
                visible: !root.onlineMode && !root.hasFolders

                StyledSurface {
                    anchors.centerIn: parent
                    width: openSettingsLabel.implicitWidth + 28
                    height: 36
                    radius: 18
                    variant: settingsHover.hovered ? "primaryFocus" : "primary"
                    showBorder: false

                    Text {
                        id: openSettingsLabel
                        anchors.centerIn: parent
                        text: "Abrir panel Fondos"
                        color: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: settingsHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.settingsRequested()
                    }
                }
            }

            Item {
                width: parent.width
                height: root.touchLayout ? 40 : 30
                visible: WallpaperSettings.scanError !== ""
                    || (root.onlineMode && WallpaperSettings.onlineError !== "")

                StyledSurface {
                    anchors.centerIn: parent
                    width: retryLabel.implicitWidth + 24
                    height: root.touchLayout ? 40 : 30
                    radius: height / 2
                    variant: retryHover.hovered ? "primaryFocus" : "primary"
                    showBorder: false

                    Text {
                        id: retryLabel
                        anchors.centerIn: parent
                        text: "Reintentar"
                        color: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }

                    HoverHandler {
                        enabled: !HandheldMode.enabled
                        id: retryHover
                        cursorShape: Qt.PointingHandCursor
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.refreshCurrent()
                    }
                }
            }
        }
    }

    // ── Pie de estado ──────────────────────────────────────────────────
    Item {
        id: footer
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: 18

        Text {
            anchors {
                left: parent.left
                right: footerHintLabel.left
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            text: root.footerText
            color: root.footerError ? Theme.m3Error : Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        Text {
            id: footerHintLabel
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            visible: root.footerHint.length > 0
            text: root.footerHint
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: 10
            font.weight: Font.DemiBold
        }
    }
}
