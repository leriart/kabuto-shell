pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../modules/wallpaper/WallpaperLogic.js" as WallpaperLogic

/*
  Ajustes del motor de fondos de Kabuto Shell.

  Se guardan en ~/.config/kabuto/wallpaper.json (respetando
  XDG_CONFIG_HOME) y kabuto-state los escribe con fusión y rename atómico;
  FileView con watchChanges y JsonAdapter recarga los cambios externos
  sin reiniciar.

  Decisión de coherencia: "Colores del fondo" sólo se aplica mientras el
  motor está activo. Con enabled=false la shell usa siempre la paleta del
  acento del sistema (paletteSource="accent"), aunque colorsFromWallpaper
  siga marcado para cuando se vuelva a encender el motor. Así apagar el
  fondo propio con "Usar fondo de KDE" devuelve de inmediato los colores de
  KDE sin perder la preferencia.

  Los wallpapers se escanean con kabuto-wallpaper (backend Go) y la paleta se extrae
  para las cinco variantes de estilo; ThemeStyle decide qué archivo lee
  MatugenPalette. Si ThemeStyle aún no ha terminado de cargar, se espera a
  loadedChanged antes de llamar a setPaletteSource().
*/

Item {
    id: root
    visible: false

    // Las carpetas de fondos no están fijas: el usuario las elige en el
    // panel Fondos y se guardan en wallpaper.json.
    readonly property var validSchemes: [
        "scheme-tonal-spot",
        "scheme-vibrant",
        "scheme-expressive",
        "scheme-content",
        "scheme-fidelity",
        "scheme-neutral",
        "scheme-monochrome",
        "scheme-rainbow",
        "scheme-fruit-salad"
    ]
    readonly property var validTransitions: ["fade", "zoom", "slide"]
    // Encaje de la imagen/vídeo en la pantalla (crop = rellenar recortando).
    readonly property var validFillModes: ["crop", "fit", "stretch", "tile", "pad"]
    readonly property int minTransitionMs: 200
    readonly property int maxTransitionMs: 1500
    readonly property int defaultTransitionMs: 300
    readonly property var validRotationOrders: ["random", "sequential"]
    readonly property int minRotationMinutes: 15
    readonly property int maxRotationMinutes: 1440
    readonly property int defaultRotationMinutes: 30
    // Copia ligera H.264 de vídeos y GIF: ancho y fps máximos; el backend
    // nunca amplía un clip más pequeño que estos límites.
    readonly property int minOptimizeWidth: 640
    readonly property int maxOptimizeWidth: 3840
    readonly property int defaultOptimizeWidth: 1920
    readonly property int minOptimizeFps: 15
    readonly property int maxOptimizeFps: 60
    readonly property int defaultOptimizeFps: 30

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string configPath: root.configDir + "/wallpaper.json"
    readonly property string cacheDir: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.cache";
        return base + "/kabuto";
    }
    readonly property string homeDir: Quickshell.env("HOME") || ""
    // Binarios del backend Go instalados en PATH (~/.local/bin).
    readonly property string scriptPath: "kabuto-wallpaper"
    readonly property string kdeSyncPath: "kabuto-kde-wallpaper"
    readonly property string kdeThemeSyncPath: "kabuto-kde-theme"
    // En Plasma la capa QML WallpaperLayer va en WlrLayer.Bottom (sobre el
    // escritorio de Plasma y bajo las ventanas) y el plugin
    // org.kabuto.shell.wallpaper queda debajo como respaldo estático.
    readonly property bool plasmaSession: {
        const desktop = (String(Quickshell.env("XDG_CURRENT_DESKTOP") || "")
            + ":" + String(Quickshell.env("XDG_SESSION_DESKTOP") || ""))
            .toUpperCase();
        if (desktop.indexOf("NIRI") >= 0)
            return false;
        if (desktop.indexOf("KDE") >= 0 || desktop.indexOf("PLASMA") >= 0)
            return true;
        const full = String(Quickshell.env("KDE_FULL_SESSION") || "")
            .toLowerCase();
        return full === "true" || full === "1" || full === "yes";
    }

    // ── Configuración persistida ───────────────────────────────────────
    property bool enabled: false
    property string current: ""
    // Fondo propio por monitor: {"<nombre de pantalla>": "<ruta>"}. Una
    // entrada presente gana a `current` sólo en esa pantalla; sin entrada,
    // la pantalla usa el fondo global (playbackSource), que sigue siendo la
    // fuente del comportamiento histórico "todas las pantallas".
    property var perScreen: ({})
    property var folders: []
    property string scheme: "scheme-tonal-spot"
    property bool colorsFromWallpaper: true
    property string transition: "fade"
    property int transitionMs: 300
    property string fillMode: "crop"
    property bool kenBurns: false
    // Interruptor de la copia ligera; ancho/fps por encima son sus límites.
    property bool optimizeMedia: true
    property int optimizeWidth: 1920
    property int optimizeFps: 30
    // Pausa vídeo/GIF/Ken Burns y el visualizador de audio de un monitor
    // mientras una ventana a pantalla completa cubre esa salida.
    property bool pauseFullscreen: true
    // Favoritos (rutas absolutas) y rotación automática del fondo.
    property var favorites: []
    property bool rotationEnabled: false
    property bool rotationFavoritesOnly: false
    property int rotationMinutes: 30
    property string rotationOrder: "random"
    // Lo actualiza shell.qml mientras cualquier monitor tiene una ventana a
    // pantalla completa; pausa la rotación sin perder la preferencia.
    property bool fullscreenPaused: false
    property bool loaded: false
    // El catálogo (scan + we-scan) se carga por demanda al abrir el panel o
    // la galería, no en el arranque ni en cada guardado de configuración.
    property bool catalogLoaded: false
    property bool catalogWanted: false
    property bool syncing: false
    property bool savePending: false
    property string lastSaveError: ""
    property bool kdeSyncRunning: false
    property bool kdeSyncPending: false
    property string kdeSyncError: ""
    property string kdeSyncStdout: ""
    property string kdeSyncStderr: ""
    // Además del wallpaper, el esquema de color del tema global Kabuto se
    // regenera con la paleta del fondo: así el splash de KDE y las ventanas
    // usan el último color extraído, no el del arranque anterior.
    property bool kdeThemeSyncRunning: false
    property bool kdeThemeSyncPending: false

    // ── Estado del escaneo y de la extracción ──────────────────────────
    property var wallpapers: []
    property var localWallpapers: []
    // Catálogo de Wallpaper Engine (Steam Workshop 431960).
    property var weWallpapers: []
    property var weWorkshops: []
    property string weEngine: ""
    property bool weEngineAvailable: false
    property bool weScanning: false
    property string weError: ""
    property string weScanStdout: ""
    property string weScanStderr: ""
    property bool weScanPending: false
    property bool weRenderActive: false
    property bool weRenderStopping: false
    property string weRenderItem: ""
    property string weRenderFailedItem: ""
    property string weRenderError: ""
    property string weRenderStderr: ""
    readonly property var currentWeEntry: {
        const current = String(root.current || "");
        const list = root.weWallpapers || [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (!item)
                continue;
            if (String(item.path || "") === current
                    || String(item.itemPath || "") === current)
                return item;
        }
        return null;
    }
    readonly property bool currentIsWeExternal: root.currentWeEntry !== null
        && WallpaperLogic.isWeExternalKind(root.currentWeEntry.kind)
    readonly property bool externalWeActive: root.enabled
        && root.currentIsWeExternal && root.weEngineAvailable
        && root.weRenderActive
        && root.weRenderFailedItem !== root.current
    property var scannedFolders: []
    property bool scanning: false
    property string scanError: ""
    property bool extracting: false
    property string extractError: ""
    property string lastExtracted: ""
    // Destino combinado (paletteTarget) y esquema de la última extracción
    // válida; la clave incluye los fondos por pantalla, no sólo `current`.
    property string lastExtractedTarget: ""
    property string lastExtractedScheme: ""
    // Último destino/esquema fallido: evita relanzar matugen en bucle
    // mientras no cambie el fondo o el esquema.
    property string failedExtractTarget: ""
    property string failedExtractScheme: ""
    property string pickError: ""

    // ── Copia ligera de vídeos/GIF (caché H.264) ──────────────────────
    // El backend devuelve la ruta del MP4 cacheado; WallpaperLayer reproduce
    // esa copia cuando ya está lista. Si aún no existe, el cambio de fondo es
    // inmediato con el original y la transcodificación sigue en segundo plano
    // sin cortar la reproducción actual; la copia queda en optimizedPaths
    // para el siguiente cambio o reinicio.
    property var optimizedPaths: ({})
    property string fallbackKey: ""
    property string optimizedSource: ""
    property string optimizedKey: ""
    property string failedOptimizeKey: ""
    property bool optimizing: false
    property string optimizeError: ""
    property string optimizeStdout: ""
    property string optimizeStderr: ""
    property string lastOptimizeKey: ""
    property bool optimizePending: false

    readonly property string optimizeCacheKey: root.current + "|"
        + String(root.optimizeWidth) + "x" + String(root.optimizeFps)
    readonly property bool optimizeApplies: root.enabled && root.current !== ""
        && root.optimizeMedia
        && (WallpaperLogic.kindFor(root.current) === "video"
            || WallpaperLogic.kindFor(root.current) === "animated")
    readonly property string playbackSource: {
        // Escenas/web de Wallpaper Engine: el motor externo pinta el
        // escritorio y WallpaperLayer se oculta mientras está activo; si
        // falta el motor o falla, se muestra su vista previa estática.
        if (root.currentIsWeExternal) {
            // WallpaperLayer pinta la vista previa estática; si el motor
            // externo está activo se oculta su superficie (externalWeActive).
            return String(root.currentWeEntry.preview
                || root.currentWeEntry.thumb || "");
        }
        if (!root.optimizeApplies)
            return root.current;
        // Si se eligió el original para no retrasar el cambio, no se cambia
        // a mitad de reproducción cuando termina la transcodificación.
        if (root.fallbackKey === root.optimizeCacheKey)
            return root.current;
        if (root.optimizedKey === root.optimizeCacheKey
                && root.optimizedSource !== "")
            return root.optimizedSource;
        return root.current;
    }

    // Fuente efectiva de una pantalla: su fondo propio si lo tiene asignado
    // en perScreen, o la global (playbackSource ya resuelto a la copia
    // ligera cuando aplica). Los nombres de pantalla llegan de
    // Quickshell.screens[i].name; sin nombre no hay asignación posible y se
    // cae a la global. WallpaperLayer lee esta función al montar y escucha
    // perScreenChanged para transicionar sólo la pantalla afectada.
    function sourceFor(screenName) {
        const assigned = WallpaperLogic.perScreenSource(
            root.perScreen, screenName, "");
        return assigned.length > 0 ? assigned : root.playbackSource;
    }

    // Nombre de pantalla asignado a un fondo, o "" si el fondo es el global
    // (o no está asignado a ninguna pantalla conocida).
    function screenForSource(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return "";
        const map = root.perScreen || {};
        const names = Object.keys(map);
        for (let i = 0; i < names.length; ++i) {
            if (String(map[names[i]] || "").trim() === target)
                return names[i];
        }
        return "";
    }

    // ¿Hay alguna pantalla con fondo propio? (badge de la galería y aviso de
    // vuelta atrás sin tocar el fondo global).
    readonly property bool hasPerScreenOverrides:
        Object.keys(root.perScreen || {}).length > 0

    property string lastExtractTarget: ""
    property string lastExtractScheme: ""
    property bool scanPending: false
    property bool extractPending: false
    property bool paletteSyncPending: false
    property string scanStdout: ""
    property string scanStderr: ""
    property string extractStdout: ""
    property string extractStderr: ""

    // ── Fondos online (Wallhaven y MotionBGs) ──────────────────────────
    property string onlineSource: "wallhaven"
    property string onlineQuery: ""
    property string onlineQuality: "best"
    property int onlinePage: 1
    property int onlineLastPage: 1
    property var onlineResults: []
    property bool onlineSearching: false
    property bool onlineDownloading: false
    property string onlineDownloadingId: ""
    // Si la descarga en curso debe aplicarse como fondo al terminar (lo usa
    // la galería del lanzador con downloadOnline(item, true)).
    property bool onlineApplyPending: false
    property string onlineError: ""
    property string onlineStatus: ""
    // Búsqueda online en curso: qué se pidió exactamente (para descartar
    // respuestas obsoletas) y cola de una única petición posterior.
    property string onlineSearchTargetSource: ""
    property string onlineSearchTargetQuery: ""
    property int onlineSearchTargetPage: 1
    property bool onlineSearchQueued: false
    property string onlineQueuedSource: ""
    property string onlineQueuedQuery: ""
    property int onlineQueuedPage: 1
    property string onlineStdout: ""
    property string onlineStderr: ""
    property string onlineDownloadStdout: ""
    property string onlineDownloadStderr: ""

    // Los fondos online se guardan en la primera carpeta configurada o, si
    // no hay ninguna todavía, en la carpeta Pictures/Wallpapers del home (se
    // añade al descargar para que aparezcan directamente en la galería).
    readonly property string onlineDownloadDir: {
        const folders = WallpaperLogic.cleanFolderList(root.folders) || [];
        if (folders.length > 0)
            return root.expandFolder(folders[0]);
        const home = String(root.homeDir || "").replace(/\/+$/, "");
        return home.length > 0 ? home + "/Pictures/Wallpapers" : "";
    }

    function normalizeDuration(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return root.defaultTransitionMs;
        const rounded = Math.round(number);
        if (rounded < root.minTransitionMs)
            return root.minTransitionMs;
        if (rounded > root.maxTransitionMs)
            return root.maxTransitionMs;
        return rounded;
    }

    function normalizeRotationMinutes(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return root.defaultRotationMinutes;
        const rounded = Math.round(number);
        if (rounded < root.minRotationMinutes)
            return root.minRotationMinutes;
        if (rounded > root.maxRotationMinutes)
            return root.maxRotationMinutes;
        return rounded;
    }

    function normalizeOptimizeWidth(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return root.defaultOptimizeWidth;
        const rounded = Math.round(number);
        if (rounded < root.minOptimizeWidth)
            return root.minOptimizeWidth;
        if (rounded > root.maxOptimizeWidth)
            return root.maxOptimizeWidth;
        return rounded;
    }

    function normalizeOptimizeFps(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return root.defaultOptimizeFps;
        const rounded = Math.round(number);
        if (rounded < root.minOptimizeFps)
            return root.minOptimizeFps;
        if (rounded > root.maxOptimizeFps)
            return root.maxOptimizeFps;
        return rounded;
    }

    function expandFolder(folder) {
        return WallpaperLogic.expandFolder(folder, root.homeDir);
    }

    // Con el motor apagado la paleta vuelve al acento del sistema. Si
    // ThemeStyle todavía no está listo, onLoadedChanged reintenta.
    function syncPaletteSource() {
        if (typeof ThemeStyle === "undefined"
                || typeof ThemeStyle.setPaletteSource !== "function")
            return;
        if (!ThemeStyle.loaded) {
            root.paletteSyncPending = true;
            return;
        }
        root.paletteSyncPending = false;
        if (root.enabled && root.colorsFromWallpaper) {
            ThemeStyle.setPaletteSource("wallpaper");
        } else {
            ThemeStyle.setPaletteSource("accent");
        }
    }

    // ── Carga y validación de wallpaper.json ───────────────────────────
    // Normaliza el mapa por pantalla que trae el JsonAdapter (puede ser un
    // objeto QVariantMap o ausente en configs antiguas): siempre un objeto
    // plano JS con claves y rutas recortadas.
    function plainPerScreen(value) {
        if (!value || typeof value !== "object")
            return ({});
        const plain = {};
        const keys = Object.keys(value);
        for (let i = 0; i < keys.length; ++i) {
            const name = String(keys[i] || "").trim();
            if (name.length === 0)
                continue;
            const raw = value[keys[i]];
            const source = typeof raw === "string" ? raw.trim() : "";
            if (source.length > 0)
                plain[name] = source;
        }
        const out = {};
        const names = Object.keys(plain).sort();
        for (let i = 0; i < names.length; ++i)
            out[names[i]] = plain[names[i]];
        return out;
    }

    function applyAdapter() {
        const wasLoaded = root.loaded;
        const prevCurrent = root.current;
        const prevScheme = root.scheme;
        const prevEnabled = root.enabled;
        const prevColors = root.colorsFromWallpaper;
        const prevFolders = JSON.stringify(root.folders || []);
        const prevPerScreen = JSON.stringify(root.perScreen || {});
        const prevTransition = root.transition;
        const prevTransitionMs = root.transitionMs;
        const prevFillMode = root.fillMode;
        const prevKenBurns = root.kenBurns;
        const prevOptimizeMedia = root.optimizeMedia;
        const prevOptimizeWidth = root.optimizeWidth;
        const prevOptimizeFps = root.optimizeFps;

        const nextEnabled = adapter.enabled === true;
        const nextCurrent = typeof adapter.current === "string"
            ? adapter.current.trim() : "";
        const cleanFolders = WallpaperLogic.cleanFolderList(adapter.folders);
        const nextFolders = cleanFolders;
        const nextScheme = root.validSchemes.indexOf(adapter.scheme) >= 0
            ? adapter.scheme : "scheme-tonal-spot";
        const nextColors = adapter.colorsFromWallpaper === true;
        const nextTransition =
            root.validTransitions.indexOf(adapter.transition) >= 0
                ? adapter.transition : "fade";
        const nextDuration = root.normalizeDuration(adapter.transitionMs);
        const nextFillMode = root.validFillModes.indexOf(adapter.fillMode) >= 0
            ? String(adapter.fillMode) : "crop";
        const nextKenBurns = adapter.kenBurns === true;
        const nextOptimizeMedia = adapter.optimizeMedia !== false;
        const nextOptimizeWidth =
            root.normalizeOptimizeWidth(adapter.optimizeWidth);
        const nextOptimizeFps =
            root.normalizeOptimizeFps(adapter.optimizeFps);
        const nextPauseFullscreen = adapter.pauseFullscreen !== false;
        // JsonAdapter entrega las listas JSON como array-like (QVariantList),
        // que puede no pasar Array.isArray: plainList las convierte a un array
        // JS real antes de normalizar y comparar.
        const rawFavorites = WallpaperLogic.plainList(adapter.favorites);
        const nextFavorites = WallpaperLogic.cleanFolderList(rawFavorites);
        const nextRotationEnabled = adapter.rotationEnabled === true;
        const nextRotationFavoritesOnly =
            adapter.rotationFavoritesOnly === true;
        const nextRotationMinutes =
            root.normalizeRotationMinutes(adapter.rotationMinutes);
        const nextRotationOrder =
            root.validRotationOrders.indexOf(adapter.rotationOrder) >= 0
                ? adapter.rotationOrder : "random";
        // Configuraciones antiguas sin `perScreen`: mapa vacío, es decir, el
        // comportamiento global de siempre en todas las pantallas.
        const nextPerScreen = root.plainPerScreen(adapter.perScreen);

        const rawFolders = WallpaperLogic.plainList(adapter.folders);
        const needsRewrite =
            adapter.enabled !== nextEnabled
            || adapter.current !== nextCurrent
            || JSON.stringify(rawFolders) !== JSON.stringify(nextFolders)
            || adapter.scheme !== nextScheme
            || adapter.colorsFromWallpaper !== nextColors
            || adapter.transition !== nextTransition
            || adapter.transitionMs !== nextDuration
            || adapter.fillMode !== nextFillMode
            || adapter.kenBurns !== nextKenBurns
            || adapter.optimizeMedia !== nextOptimizeMedia
            || adapter.optimizeWidth !== nextOptimizeWidth
            || adapter.optimizeFps !== nextOptimizeFps
            || adapter.pauseFullscreen !== nextPauseFullscreen
            || JSON.stringify(rawFavorites) !== JSON.stringify(nextFavorites)
            || adapter.rotationEnabled !== nextRotationEnabled
            || adapter.rotationFavoritesOnly !== nextRotationFavoritesOnly
            || adapter.rotationMinutes !== nextRotationMinutes
            || adapter.rotationOrder !== nextRotationOrder
            || JSON.stringify(root.plainPerScreen(adapter.perScreen))
                !== JSON.stringify(nextPerScreen);

        root.syncing = true;
        root.enabled = nextEnabled;
        root.current = nextCurrent;
        root.folders = nextFolders;
        root.scheme = nextScheme;
        root.colorsFromWallpaper = nextColors;
        root.transition = nextTransition;
        root.transitionMs = nextDuration;
        root.fillMode = nextFillMode;
        root.kenBurns = nextKenBurns;
        root.optimizeMedia = nextOptimizeMedia;
        root.optimizeWidth = nextOptimizeWidth;
        root.optimizeFps = nextOptimizeFps;
        root.pauseFullscreen = nextPauseFullscreen;
        root.favorites = nextFavorites;
        root.rotationEnabled = nextRotationEnabled;
        root.rotationFavoritesOnly = nextRotationFavoritesOnly;
        root.rotationMinutes = nextRotationMinutes;
        root.rotationOrder = nextRotationOrder;
        // No reasignar si el mapa normalizado no cambió: evita disparar
        // onPerScreenChanged y re-extraer la paleta en cada recarga/guardado.
        if (prevPerScreen !== JSON.stringify(nextPerScreen))
            root.perScreen = nextPerScreen;
        root.syncing = false;
        root.loaded = true;

        root.syncWeRender();
        root.syncPaletteSource();
        const perScreenChanged = prevPerScreen
            !== JSON.stringify(root.perScreen || {});
        const paletteInputsChanged = !wasLoaded
            || prevCurrent !== root.current
            || prevScheme !== root.scheme
            || prevEnabled !== root.enabled
            || prevColors !== root.colorsFromWallpaper
            || perScreenChanged;
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "" && paletteInputsChanged)
            root.extractColors();

        const optimizeInputsChanged = !wasLoaded
            || prevCurrent !== root.current
            || prevEnabled !== root.enabled
            || prevOptimizeMedia !== root.optimizeMedia
            || prevOptimizeWidth !== root.optimizeWidth
            || prevOptimizeFps !== root.optimizeFps;
        if (optimizeInputsChanged) {
            root.syncPlaybackChoice();
            root.scheduleOptimize();
        }

        if (needsRewrite)
            root.scheduleSave();
        // Cambiar las carpetas invalida el catálogo pero no lanza un escaneo
        // desde la carga/guardado: se hará al abrir panel/galería o con la
        // recarga explícita. `catalogWanted` cubre una petición previa a que
        // terminara la carga del singleton.
        if (wasLoaded && prevFolders !== JSON.stringify(root.folders || []))
            root.catalogLoaded = false;
        if (root.catalogWanted)
            root.refreshCatalog();

        const kdeInputsChanged = !wasLoaded
            || prevEnabled !== root.enabled
            || prevCurrent !== root.current
            || prevTransition !== root.transition
            || prevTransitionMs !== root.transitionMs
            || prevFillMode !== root.fillMode
            || prevKenBurns !== root.kenBurns;
        if (kdeInputsChanged)
            root.scheduleKdeSync();

        // Con el motor activo y colores del fondo, la extracción que sigue
        // programa la sincronización al terminar; en el resto de casos se
        // sincroniza ya la paleta efectiva (acento o fondo ya extraído).
        const extractsPalette = root.enabled && root.colorsFromWallpaper
            && root.current !== "";
        if (!wasLoaded && !extractsPalette && root.current !== "")
            root.scheduleKdeThemeSync();
    }

    // ── Escritura atómica ──────────────────────────────────────────────
    function configText() {
        return JSON.stringify({
            "enabled": root.enabled,
            "current": root.current,
            "folders": root.folders || [],
            "scheme": root.scheme,
            "colorsFromWallpaper": root.colorsFromWallpaper,
            "transition": root.transition,
            "transitionMs": root.transitionMs,
            "fillMode": root.fillMode,
            "kenBurns": root.kenBurns,
            "optimizeMedia": root.optimizeMedia,
            "optimizeWidth": root.optimizeWidth,
            "optimizeFps": root.optimizeFps,
            "pauseFullscreen": root.pauseFullscreen,
            "favorites": root.favorites || [],
            "rotationEnabled": root.rotationEnabled,
            "rotationFavoritesOnly": root.rotationFavoritesOnly,
            "rotationMinutes": root.rotationMinutes,
            "rotationOrder": root.rotationOrder,
            "perScreen": root.perScreen || {}
        });
    }

    function scheduleSave() {
        if (!root.loaded)
            return;
        saveTimer.restart();
    }

    function flushSave() {
        if (!root.loaded)
            return;
        if (writer.running) {
            root.savePending = true;
            return;
        }
        root.savePending = false;
        writer.stderrText = "";
        writer.command = [
            "kabuto-state", "merge", root.configPath, root.configText()
        ];
        writer.running = true;
    }

    // ── Setters públicos ───────────────────────────────────────────────
    function cancelKdeSync() {
        kdeSyncTimer.stop();
        root.kdeSyncPending = false;
        if (kdeSyncProcess.running)
            kdeSyncProcess.running = false;
    }

    function setEnabled(value) {
        const next = value === true;
        if (root.enabled === next)
            return false;
        root.syncing = true;
        root.enabled = next;
        root.syncing = false;
        if (!next && root.plasmaSession) {
            root.cancelKdeSync();
            root.kdeSyncError = "";
        }
        if (!next) {
            // Al volver a encender se revalida la copia con el backend; el
            // mapa de copias conocidas se conserva para reutilizarla.
            root.optimizedKey = "";
            root.optimizedSource = "";
            root.fallbackKey = "";
            root.failedOptimizeKey = "";
        }
        root.scheduleSave();
        root.syncPaletteSource();
        root.syncWeRender();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
        else if (root.current !== "")
            root.scheduleKdeThemeSync();
        if (next)
            root.syncPlaybackChoice();
        root.scheduleOptimize();
        root.scheduleKdeSync();
        return true;
    }

    function setCurrent(path) {
        const next = String(path || "").trim();
        if (next.length === 0)
            return false;
        if (root.current === next && root.enabled)
            return false;
        root.syncing = true;
        root.current = next;
        root.enabled = true;
        root.syncing = false;
        root.weRenderFailedItem = "";
        root.weRenderError = "";
        root.syncPlaybackChoice();
        root.scheduleSave();
        root.syncPaletteSource();
        root.syncWeRender();
        if (root.colorsFromWallpaper)
            root.extractColors();
        else
            root.scheduleKdeThemeSync();
        root.scheduleOptimize();
        root.scheduleKdeSync();
        if (root.rotationEnabled && rotationTimer.running)
            rotationTimer.restart();
        return true;
    }

    // Asigna un fondo a UNA pantalla (por nombre de salida, p. ej. "eDP-1").
    // Sólo esa WallpaperLayer transiciona: las demás conservan su fuente
    // efectiva. Enciende el motor igual que setCurrent porque una pantalla
    // con fondo propio necesita la capa activa. Un nombre vacío no hace nada.
    function setForScreen(screenName, source) {
        const name = String(screenName || "").trim();
        const next = String(source || "").trim();
        if (name.length === 0 || next.length === 0)
            return false;
        const current = root.perScreen || {};
        if (String(current[name] || "") === next && root.enabled)
            return false;
        const updated = Object.assign({}, current);
        updated[name] = next;
        root.syncing = true;
        root.perScreen = WallpaperLogic.cleanPerScreen(updated);
        if (!root.enabled)
            root.enabled = true;
        root.syncing = false;
        root.scheduleSave();
        // El fondo global (y su paleta) no cambia: KDE y los colores siguen
        // mandando del fondo global, como siempre.
        console.log("wallpaper: fondo por pantalla", name, "->", next);
        return true;
    }

    // Vuelve una pantalla al fondo global, sin tocar el resto de asignaciones.
    function clearScreen(screenName) {
        const name = String(screenName || "").trim();
        if (name.length === 0)
            return false;
        const current = root.perScreen || {};
        if (!Object.prototype.hasOwnProperty.call(current, name))
            return false;
        const updated = Object.assign({}, current);
        delete updated[name];
        root.syncing = true;
        root.perScreen = WallpaperLogic.cleanPerScreen(updated);
        root.syncing = false;
        root.scheduleSave();
        console.log("wallpaper: pantalla", name, "vuelve al fondo global");
        return true;
    }

    // Borra todas las asignaciones por pantalla: todas vuelven a `current`.
    function clearAllScreens() {
        if (Object.keys(root.perScreen || {}).length === 0)
            return false;
        root.syncing = true;
        root.perScreen = ({});
        root.syncing = false;
        root.scheduleSave();
        console.log("wallpaper: asignaciones por pantalla borradas");
        return true;
    }

    // Suelta el fondo propio y deja de gestionar el escritorio de KDE.
    // Conserva `current` para poder volver a encender el motor con el mismo
    // fondo; la paleta efectiva pasa a "accent" mientras esté apagado.
    // No se invoca la sincronización con KDE: apagar el motor no debe pisar
    // el fondo que el usuario tenga en Plasma.
    function clearToKde() {
        return root.setEnabled(false);
    }

    function folderForStorage(path) {
        const value = String(path || "").trim();
        if (value.length === 0)
            return "";
        const home = String(root.homeDir || "").replace(/\/+$/, "");
        if (home.length > 0) {
            if (value === home)
                return "~";
            if (value.indexOf(home + "/") === 0)
                return "~" + value.slice(home.length);
        }
        return value;
    }

    function setFolders(list) {
        const cleaned = WallpaperLogic.cleanFolderList(list);
        if (JSON.stringify(cleaned) === JSON.stringify(root.folders || []))
            return false;
        root.syncing = true;
        root.folders = cleaned;
        root.syncing = false;
        root.scheduleSave();
        if (root.loaded)
            root.refreshCatalog();
        return true;
    }

    function addFolder(path) {
        const expanded = root.expandFolder(String(path || "").trim());
        if (expanded.length === 0)
            return false;
        const current = WallpaperLogic.cleanFolderList(root.folders) || [];
        return root.setFolders(current.concat([root.folderForStorage(expanded)]));
    }

    function removeFolder(folder) {
        const target = String(folder || "");
        const current = WallpaperLogic.cleanFolderList(root.folders) || [];
        const next = [];
        for (let i = 0; i < current.length; ++i) {
            if (current[i] !== target)
                next.push(current[i]);
        }
        if (next.length === current.length)
            return false;
        return root.setFolders(next);
    }

    // Abre el selector nativo de carpetas (kdialog en Plasma, zenity como
    // respaldo) y añade la elegida a las carpetas de fondos. Antes de lanzar
    // el diálogo se cierran los overlays/menús de la shell con
    // kabuto-shell-ipc: las superficies layer-shell (Top/Overlay) quedarían
    // por encima del diálogo nativo y le robarían el foco. Cerrar Configs
    // descarga el panel, pero WallpaperSettings es singleton y su Process
    // sigue vivo: la carpeta elegida se añade y persiste al cerrarse el
    // diálogo aunque el panel haya quedado cerrado.
    function chooseFolder() {
        if (folderPicker.running)
            return false;
        const folders = WallpaperLogic.cleanFolderList(root.folders) || [];
        const start = folders.length > 0
            ? root.expandFolder(folders[0])
            : (root.homeDir || "/");
        root.pickError = "";
        folderPicker.command = [
            "bash", "-c",
            // Best-effort y secuencial: si kabuto-shell-ipc falta o falla, el
            // selector se abre igual; la espera deja que KWin desmapee los
            // overlays antes de que el diálogo pida el foco.
            'if command -v kabuto-shell-ipc >/dev/null 2>&1; then kabuto-shell-ipc overlays close >/dev/null 2>&1 || true; sleep 0.25; fi; ' +
            'if command -v kdialog >/dev/null 2>&1; then exec kdialog --title "Elegir carpeta de fondos" --getexistingdirectory "$1"; fi; ' +
            'if command -v zenity >/dev/null 2>&1; then exec zenity --file-selection --directory --title="Elegir carpeta de fondos" --filename="$1/"; fi; ' +
            'exit 127',
            "bash",
            start
        ];
        folderPicker.running = true;
        return true;
    }

    function handleFolderPicked(exitCode, output) {
        const path = String(output || "").trim();
        if (exitCode === 0 && path.length > 0) {
            root.addFolder(path);
            root.pickError = "";
        } else if (exitCode === 127) {
            root.pickError = "No hay selector de carpetas disponible (kdialog o zenity).";
        }
    }

    function setScheme(value) {
        if (root.validSchemes.indexOf(value) < 0)
            return false;
        if (root.scheme === value)
            return false;
        root.syncing = true;
        root.scheme = value;
        root.syncing = false;
        root.scheduleSave();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
        return true;
    }

    function setColorsFromWallpaper(value) {
        const next = value === true;
        if (root.colorsFromWallpaper === next)
            return false;
        root.syncing = true;
        root.colorsFromWallpaper = next;
        root.syncing = false;
        root.scheduleSave();
        root.syncPaletteSource();
        if (root.enabled && next && root.current !== "")
            root.extractColors();
        else if (root.current !== "")
            root.scheduleKdeThemeSync();
        return true;
    }

    function setTransition(value) {
        if (root.validTransitions.indexOf(value) < 0)
            return false;
        if (root.transition === value)
            return false;
        root.syncing = true;
        root.transition = value;
        root.syncing = false;
        root.scheduleSave();
        root.scheduleKdeSync();
        return true;
    }

    function setTransitionMs(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return false;
        const next = root.normalizeDuration(number);
        if (root.transitionMs === next)
            return false;
        root.syncing = true;
        root.transitionMs = next;
        root.syncing = false;
        root.scheduleSave();
        root.scheduleKdeSync();
        return true;
    }

    function setFillMode(value) {
        const next = String(value || "").trim().toLowerCase();
        if (root.validFillModes.indexOf(next) < 0)
            return false;
        if (root.fillMode === next)
            return false;
        root.syncing = true;
        root.fillMode = next;
        root.syncing = false;
        root.scheduleSave();
        root.scheduleKdeSync();
        return true;
    }

    function setKenBurns(value) {
        const next = value === true;
        if (root.kenBurns === next)
            return false;
        root.syncing = true;
        root.kenBurns = next;
        root.syncing = false;
        root.scheduleSave();
        root.scheduleKdeSync();
        return true;
    }

    function setPauseFullscreen(value) {
        const next = value === true;
        if (root.pauseFullscreen === next)
            return false;
        root.syncing = true;
        root.pauseFullscreen = next;
        root.syncing = false;
        root.scheduleSave();
        return true;
    }

    function setOptimizeMedia(value) {
        const next = value === true;
        if (root.optimizeMedia === next)
            return false;
        root.syncing = true;
        root.optimizeMedia = next;
        root.failedOptimizeKey = "";
        root.optimizeError = "";
        root.syncing = false;
        root.syncPlaybackChoice();
        root.scheduleSave();
        root.scheduleOptimize();
        return true;
    }

    function setOptimizeWidth(value) {
        const next = root.normalizeOptimizeWidth(value);
        if (root.optimizeWidth === next)
            return false;
        root.syncing = true;
        root.optimizeWidth = next;
        root.failedOptimizeKey = "";
        root.optimizeError = "";
        root.syncing = false;
        root.syncPlaybackChoice();
        root.scheduleSave();
        root.scheduleOptimize();
        return true;
    }

    function setOptimizeFps(value) {
        const next = root.normalizeOptimizeFps(value);
        if (root.optimizeFps === next)
            return false;
        root.syncing = true;
        root.optimizeFps = next;
        root.failedOptimizeKey = "";
        root.optimizeError = "";
        root.syncing = false;
        root.syncPlaybackChoice();
        root.scheduleSave();
        root.scheduleOptimize();
        return true;
    }

    function setFavorites(list) {
        const cleaned = WallpaperLogic.cleanFolderList(list);
        if (JSON.stringify(cleaned) === JSON.stringify(root.favorites || []))
            return false;
        root.syncing = true;
        root.favorites = cleaned;
        root.syncing = false;
        root.scheduleSave();
        return true;
    }

    function isFavorite(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return false;
        return (root.favorites || []).indexOf(target) !== -1;
    }

    function toggleFavorite(path) {
        const target = String(path || "").trim();
        if (target.length === 0)
            return false;
        const current = WallpaperLogic.cleanFolderList(root.favorites);
        const next = [];
        let found = false;
        for (let i = 0; i < current.length; ++i) {
            if (current[i] === target)
                found = true;
            else
                next.push(current[i]);
        }
        if (!found)
            next.push(target);
        root.setFavorites(next);
        return !found;
    }

    function setRotationEnabled(value) {
        const next = value === true;
        if (root.rotationEnabled === next)
            return false;
        root.syncing = true;
        root.rotationEnabled = next;
        root.syncing = false;
        root.scheduleSave();
        return true;
    }

    function setRotationFavoritesOnly(value) {
        const next = value === true;
        if (root.rotationFavoritesOnly === next)
            return false;
        root.syncing = true;
        root.rotationFavoritesOnly = next;
        root.syncing = false;
        root.scheduleSave();
        return true;
    }

    function setRotationMinutes(value) {
        const next = root.normalizeRotationMinutes(value);
        if (root.rotationMinutes === next)
            return false;
        root.syncing = true;
        root.rotationMinutes = next;
        root.syncing = false;
        root.scheduleSave();
        return true;
    }

    function setRotationOrder(value) {
        if (root.validRotationOrders.indexOf(value) < 0)
            return false;
        if (root.rotationOrder === value)
            return false;
        root.syncing = true;
        root.rotationOrder = value;
        root.syncing = false;
        root.scheduleSave();
        return true;
    }

    // Catálogo efectivo de la rotación: con "solo favoritas" se limita a los
    // fondos marcados, pero si no hay ninguno en el catálogo se conserva el
    // catálogo completo para que la rotación no se detenga en silencio.
    function rotationPool() {
        const all = root.wallpapers || [];
        if (!root.rotationFavoritesOnly)
            return all;
        const favorites = WallpaperLogic.cleanFolderList(root.favorites);
        if (favorites.length === 0)
            return all;
        const filtered = [];
        for (let i = 0; i < all.length; ++i) {
            const item = all[i];
            if (!item)
                continue;
            const path = String(item.path || "").trim();
            if (path.length > 0 && favorites.indexOf(path) !== -1)
                filtered.push(item);
        }
        return filtered.length > 0 ? filtered : all;
    }

    // Avanza a la siguiente entrada del catálogo según el orden configurado.
    function rotateNext() {
        const next = WallpaperLogic.nextInRotation(
            root.rotationPool(), root.current, root.rotationOrder);
        if (!next)
            return false;
        return root.setCurrent(next);
    }

    // ── Sincronización del fondo con KDE Plasma ────────────────────────
    // La shell sólo manda el estado actual al sincronizador; éste habla con
    // plasmashell por D-Bus (evaluateScript) si hay sesión Plasma y el
    // plugin de Kabuto está instalado, o cae a org.kde.image. No bloquea la
    // UI y coalesce cambios rápidos: si hay un proceso en marcha se encola
    // una única nueva pasada con los valores más recientes.
    function kdeSyncArgs() {
        const args = [
            root.kdeSyncPath,
            "--path", root.current,
            "--transition", root.transition,
            "--duration-ms", String(root.transitionMs),
            "--fill-mode", String(WallpaperLogic.fillModeValue(root.fillMode))
        ];
        args.push(root.kenBurns ? "--ken-burns=1" : "--ken-burns=0");
        // Mapa nombre→índice para que el sincronizador aplique el fondo
        // propio de cada pantalla a su escritorio de Plasma (containment).
        // El orden de Quickshell.screens es el de QScreen, el mismo que usa
        // plasmashell para desktop.screen; sin mapa no hay asignación y el
        // comportamiento es el global histórico.
        const screens = (typeof Quickshell.screens !== "undefined"
            && Quickshell.screens) ? Quickshell.screens : [];
        for (let i = 0; i < screens.length; ++i) {
            const name = screens[i] && screens[i].name
                ? String(screens[i].name) : "";
            if (name.length > 0)
                args.push("--screen-map", name + "=" + i);
        }
        return args;
    }

    function scheduleKdeSync() {
        if (!root.loaded || !root.enabled || root.current === ""
                || !root.plasmaSession) {
            kdeSyncTimer.stop();
            root.kdeSyncPending = false;
            return;
        }
        kdeSyncTimer.restart();
    }

    function applyKdeSync() {
        if (!root.loaded || !root.enabled || root.current === ""
                || !root.plasmaSession)
            return false;
        if (kdeSyncProcess.running) {
            root.kdeSyncPending = true;
            return false;
        }
        root.kdeSyncPending = false;
        root.kdeSyncError = "";
        root.kdeSyncStdout = "";
        root.kdeSyncStderr = "";
        root.kdeSyncRunning = true;
        kdeSyncProcess.command = root.kdeSyncArgs();
        kdeSyncProcess.running = true;
        return true;
    }

    function kdeThemeSyncSource() {
        return root.enabled && root.colorsFromWallpaper
            ? "wallpaper" : "accent";
    }

    function kdeThemeSyncArgs() {
        // El estilo activo decide la paleta; la fuente efectiva puede ser el
        // último fondo extraído o el acento del sistema si el motor está
        // apagado o no pinta los colores.
        if (root.kdeThemeSyncSource() === "wallpaper") {
            return [
                root.kdeThemeSyncPath, "--sync", "--no-apply",
                "--palette-source", "wallpaper", "--style", ThemeStyle.style
            ];
        }
        return [
            root.kdeThemeSyncPath, "--sync", "--no-apply",
            "--palette-source", "accent", "--style", ThemeStyle.style
        ];
    }

    function applyKdeThemeSync() {
        if (!root.loaded || !root.plasmaSession || root.current === "")
            return false;
        if (typeof ThemeStyle === "undefined" || !ThemeStyle.loaded) {
            root.kdeThemeSyncPending = true;
            return false;
        }
        if (kdeThemeSyncProcess.running) {
            root.kdeThemeSyncPending = true;
            return false;
        }
        root.kdeThemeSyncPending = false;
        root.kdeThemeSyncRunning = true;
        kdeThemeSyncProcess.command = root.kdeThemeSyncArgs();
        kdeThemeSyncProcess.running = true;
        return true;
    }

    function scheduleKdeThemeSync() {
        return root.applyKdeThemeSync();
    }

    function handleKdeThemeSyncExit() {
        root.kdeThemeSyncRunning = false;
        if (root.kdeThemeSyncPending) {
            root.kdeThemeSyncPending = false;
            root.applyKdeThemeSync();
        }
    }

    function handleKdeSyncExit(exitCode) {
        root.kdeSyncRunning = false;
        // Apagar el motor mata la sincronización en curso: su salida (aunque
        // sea por señal) no debe mostrar error ni aplicar un pendiente.
        if (!root.enabled || !root.plasmaSession) {
            root.kdeSyncPending = false;
            root.kdeSyncError = "";
            return;
        }
        if (exitCode !== 0) {
            const detail = String(root.kdeSyncStderr || "").trim()
                || String(root.kdeSyncStdout || "").trim();
            root.kdeSyncError = WallpaperLogic.parseError(detail,
                "No se pudo aplicar el fondo a KDE.");
        } else {
            root.kdeSyncError = "";
        }
        if (root.kdeSyncPending) {
            root.kdeSyncPending = false;
            if (root.enabled && root.current !== "")
                root.applyKdeSync();
        }
    }

    // Reacciones a cambios directos de propiedades (además de los setters).
    onEnabledChanged: {
        if (root.syncing)
            return;
        if (!root.enabled && root.plasmaSession) {
            root.cancelKdeSync();
            root.kdeSyncError = "";
        }
        root.scheduleSave();
        root.syncPaletteSource();
        root.syncWeRender();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
        else if (root.current !== "")
            root.scheduleKdeThemeSync();
        root.scheduleKdeSync();
    }
    onCurrentChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.syncWeRender();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
        else if (root.current !== "")
            root.scheduleKdeThemeSync();
        root.scheduleKdeSync();
    }
    onColorsFromWallpaperChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.syncPaletteSource();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
        else if (root.current !== "")
            root.scheduleKdeThemeSync();
    }
    onSchemeChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
    }
    onTransitionChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.scheduleKdeSync();
    }
    onTransitionMsChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.scheduleKdeSync();
    }
    onFillModeChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.scheduleKdeSync();
    }
    onKenBurnsChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.scheduleKdeSync();
    }
    onPauseFullscreenChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
    }
    onFavoritesChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
    }
    onPerScreenChanged: {
        root.scheduleKdeSync();
        if (root.syncing)
            return;
        // La paleta fusiona los fondos de todas las pantallas: cualquier
        // asignación por pantalla la regenera. Qt.callLater evita reentrar
        // en la extracción desde el propio handler de cambio de propiedad.
        Qt.callLater(root.extractColors);
        root.scheduleSave();
    }
    onRotationEnabledChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
    }
    onRotationFavoritesOnlyChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
    }
    onRotationMinutesChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
    }
    onRotationOrderChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
    }
    onFoldersChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        if (root.loaded)
            root.refreshCatalog();
    }

    // ── Escaneo del catálogo ───────────────────────────────────────────
    function scanCommand() {
        const command = [root.scriptPath, "scan"];
        const folders = WallpaperLogic.cleanFolderList(root.folders);
        for (let i = 0; i < folders.length; ++i) {
            const expanded = root.expandFolder(folders[i]);
            if (expanded.length === 0)
                continue;
            command.push("--dir");
            command.push(expanded);
        }
        command.push("--cache", root.cacheDir);
        return command;
    }

    // Recarga explícita del catálogo: conserva el nombre `refresh()` para
    // los botones «Recargar» y el lanzador, pero la carga automática al
    // arrancar/guardar ya no lo invoca.
    function refresh() {
        return root.refreshCatalog();
    }

    function refreshCatalog() {
        if (!root.loaded) {
            root.catalogWanted = true;
            return false;
        }
        root.catalogWanted = false;
        root.catalogLoaded = true;
        root.refreshWorkshop();
        const folders = WallpaperLogic.cleanFolderList(root.folders) || [];
        if (folders.length === 0) {
            root.scanPending = false;
            root.scanning = false;
            root.scanError = "";
            root.localWallpapers = [];
            root.wallpapers = [];
            root.scannedFolders = [];
            return true;
        }
        if (scanProcess.running) {
            root.scanPending = true;
            return true;
        }
        root.scanPending = false;
        root.scanning = true;
        root.scanError = "";
        root.scanStdout = "";
        root.scanStderr = "";
        scanProcess.command = root.scanCommand();
        scanProcess.running = true;
        return true;
    }

    // Carga perezosa: sólo escanea si el catálogo aún no se pidió y no hay
    // un escaneo local/Workshop en curso.
    function ensureCatalog() {
        if (!root.loaded) {
            root.catalogWanted = true;
            return false;
        }
        if (root.catalogLoaded || root.scanning || root.weScanning)
            return false;
        return root.refreshCatalog();
    }

    function handleScanExit(exitCode) {
        if ((WallpaperLogic.cleanFolderList(root.folders) || []).length === 0) {
            root.scanning = false;
            root.scanPending = false;
            root.scanError = "";
            root.localWallpapers = [];
            root.wallpapers = (root.weWallpapers || []).slice();
            root.scannedFolders = [];
            return;
        }
        root.scanning = false;
        const parsed = exitCode === 0
            ? WallpaperLogic.parseScan(root.scanStdout) : null;
        if (exitCode !== 0 || !parsed) {
            root.scanError = WallpaperLogic.parseError(root.scanStderr,
                "No se pudieron leer los fondos.");
            root.localWallpapers = [];
        } else {
            root.localWallpapers = parsed.wallpapers;
            if (parsed.folders.length > 0)
                root.scannedFolders = parsed.folders;
            root.scanError = "";
        }
        root.wallpapers = (root.localWallpapers || [])
            .concat(root.weWallpapers || []);
        if (root.scanPending) {
            root.scanPending = false;
            root.refresh();
        }
    }

    // ── Catálogo y motor de Wallpaper Engine ───────────────────────────
    function refreshWorkshop() {
        if (!root.loaded)
            return;
        if (weScanProcess.running) {
            root.weScanPending = true;
            return;
        }
        root.weScanPending = false;
        root.weScanning = true;
        root.weError = "";
        root.weScanStdout = "";
        root.weScanStderr = "";
        weScanProcess.command = [root.scriptPath, "we-scan",
            "--cache", root.cacheDir];
        weScanProcess.running = true;
    }

    function handleWeScanExit(exitCode) {
        root.weScanning = false;
        const parsed = exitCode === 0
            ? WallpaperLogic.parseWeScan(root.weScanStdout) : null;
        if (exitCode !== 0 || !parsed) {
            root.weError = WallpaperLogic.parseError(root.weScanStderr,
                "No se pudo leer la biblioteca de Wallpaper Engine.");
            root.weWallpapers = [];
        } else {
            root.weWallpapers = parsed.wallpapers;
            root.weWorkshops = parsed.workshops;
            root.weEngine = parsed.engine;
            root.weEngineAvailable = parsed.engineAvailable;
            root.weError = "";
        }
        root.wallpapers = (root.localWallpapers || [])
            .concat(root.weWallpapers || []);
        root.syncWeRender();
        if (root.weScanPending) {
            root.weScanPending = false;
            root.refreshWorkshop();
        }
    }

    function weScalingArg() {
        const code = WallpaperLogic.fillModeValue(root.fillMode);
        if (code === 1)
            return "fit";
        if (code === 0)
            return "stretch";
        return "fill";
    }

    function stopWeRender() {
        if (weRenderProcess.running) {
            root.weRenderStopping = true;
            weRenderProcess.running = false;
        }
        root.weRenderActive = false;
        root.weRenderItem = "";
    }

    function syncWeRender() {
        const want = root.loaded && root.enabled
            && root.currentIsWeExternal && root.weEngineAvailable
            && root.weRenderFailedItem !== root.current;
        if (!want) {
            root.stopWeRender();
            return false;
        }
        if (weRenderProcess.running) {
            if (root.weRenderItem === root.current)
                return true;
            root.weRenderStopping = true;
            weRenderProcess.running = false;
            return false;
        }
        const entry = root.currentWeEntry;
        const itemDir = String(entry.itemPath || entry.path || "");
        if (itemDir.length === 0)
            return false;
        const command = [root.scriptPath, "we-render",
            "--item", itemDir, "--cache", root.cacheDir,
            "--scaling", root.weScalingArg()];
        const screens = (typeof Quickshell.screens !== "undefined"
            && Quickshell.screens) ? Quickshell.screens : [];
        for (let i = 0; i < screens.length; ++i) {
            const name = screens[i] && screens[i].name
                ? String(screens[i].name) : "";
            if (name.length > 0)
                command.push("--screen", name);
        }
        if (!root.pauseFullscreen)
            command.push("--no-fullscreen-pause");
        root.weRenderItem = root.current;
        root.weRenderStopping = false;
        root.weRenderActive = true;
        root.weRenderError = "";
        root.weRenderStderr = "";
        weRenderProcess.command = command;
        weRenderProcess.running = true;
        return true;
    }

    function handleWeRenderExit(exitCode) {
        const wasStopping = root.weRenderStopping;
        const item = root.weRenderItem;
        root.weRenderStopping = false;
        root.weRenderActive = false;
        root.weRenderItem = "";
        if (!wasStopping && exitCode !== 0) {
            root.weRenderFailedItem = item || root.current;
            root.weRenderError = WallpaperLogic.parseError(root.weRenderStderr,
                "No se pudo iniciar el motor de Wallpaper Engine; se muestra la vista previa.");
        }
        const want = root.loaded && root.enabled
            && root.currentIsWeExternal && root.weEngineAvailable
            && root.weRenderFailedItem !== root.current;
        if (want)
            root.syncWeRender();
    }

    // ── Búsqueda y descarga online ─────────────────────────────────────
    function launchOnlineSearch(nextSource, nextQuery, nextPage) {
        root.onlineSearchTargetSource = nextSource;
        root.onlineSearchTargetQuery = nextQuery;
        root.onlineSearchTargetPage = nextPage;
        root.onlineSearching = true;
        root.onlineError = "";
        root.onlineStatus = "";
        root.onlineStdout = "";
        root.onlineStderr = "";
        onlineSearchProcess.command = [root.scriptPath].concat(
            WallpaperLogic.onlineSearchArgs(nextSource, nextQuery,
                nextPage, root.onlineDownloadDir));
        onlineSearchProcess.running = true;
    }

    function searchOnline(source, query, page) {
        const nextSource = WallpaperLogic.normalizeOnlineSource(
            source === undefined ? root.onlineSource : source);
        const nextQuery = query !== undefined && query !== null
            ? String(query) : String(root.onlineQuery || "");
        const nextPage = Math.max(1, Math.floor(Number(page) || 1));
        const prevSource = WallpaperLogic.normalizeOnlineSource(root.onlineSource);
        const prevQuery = String(root.onlineQuery || "");
        const changedContext = nextSource !== prevSource
            || nextQuery.trim() !== prevQuery.trim();
        root.onlineSource = nextSource;
        root.onlineQuery = nextQuery;
        if (changedContext) {
            root.onlineResults = [];
            root.onlinePage = 1;
            root.onlineLastPage = 1;
        }
        if (onlineSearchProcess.running) {
            root.onlineSearchQueued = true;
            root.onlineQueuedSource = nextSource;
            root.onlineQueuedQuery = nextQuery.trim();
            root.onlineQueuedPage = nextPage;
            return true;
        }
        root.onlineSearchQueued = false;
        root.launchOnlineSearch(nextSource, nextQuery.trim(), nextPage);
        return true;
    }

    function cancelQueuedOnlineSearch() {
        root.onlineSearchQueued = false;
        root.onlineQueuedSource = "";
        root.onlineQueuedQuery = "";
        root.onlineQueuedPage = 1;
    }

    function handleOnlineSearchExit(exitCode) {
        // Captura local antes de tocar onlineSearching/stdout: así una
        // búsqueda encolada no pisa el resultado que se va a parsear.
        const stdout = root.onlineStdout;
        const stderr = root.onlineStderr;
        const targetSource = root.onlineSearchTargetSource;
        const targetQuery = root.onlineSearchTargetQuery;
        const targetPage = root.onlineSearchTargetPage;
        const currentSource = WallpaperLogic.normalizeOnlineSource(
            root.onlineSource);
        const currentQuery = String(root.onlineQuery || "").trim();
        const superseded = targetSource !== currentSource
            || targetQuery !== currentQuery
            || (root.onlineSearchQueued
                && (root.onlineQueuedSource !== targetSource
                    || root.onlineQueuedQuery !== targetQuery
                    || root.onlineQueuedPage !== targetPage));
        if (!superseded) {
            if (exitCode !== 0) {
                root.onlineError = WallpaperLogic.parseError(stderr,
                    "No se pudo buscar fondos online.");
            } else {
                const parsed = WallpaperLogic.parseOnlineSearch(stdout);
                if (!parsed) {
                    root.onlineError =
                        "No se pudo interpretar la respuesta de fondos online.";
                } else if (parsed.source !== targetSource
                        || parsed.page !== targetPage) {
                    // Respuesta de otra petición: no pisa la actual.
                } else {
                    root.onlineResults = parsed.results;
                    root.onlinePage = parsed.page;
                    root.onlineLastPage = parsed.lastPage;
                    root.onlineError = "";
                }
            }
        }
        if (root.onlineSearchQueued) {
            const queuedSource = root.onlineQueuedSource;
            const queuedQuery = root.onlineQueuedQuery;
            const queuedPage = root.onlineQueuedPage;
            root.onlineSearchQueued = false;
            root.launchOnlineSearch(queuedSource, queuedQuery, queuedPage);
            return;
        }
        root.onlineSearching = false;
    }

    function downloadOnline(item, applyAfter) {
        if (!item || typeof item !== "object")
            return false;
        if (onlineDownloadProcess.running)
            return false;
        const dir = root.onlineDownloadDir;
        if (dir.length === 0) {
            root.onlineError = "No hay carpeta para guardar los fondos.";
            return false;
        }
        const payload = {
            id: String(item.id || ""),
            source: WallpaperLogic.normalizeOnlineSource(
                item.source || root.onlineSource),
            fullUrl: String(item.fullUrl || ""),
            title: String(item.title || "")
        };
        const args = WallpaperLogic.onlineDownloadArgs(
            payload, dir, root.onlineQuality, root.onlineSource);
        if (args.length === 0)
            return false;
        root.onlineDownloading = true;
        root.onlineDownloadingId = payload.id;
        root.onlineApplyPending = applyAfter === true;
        root.onlineError = "";
        root.onlineStatus = "";
        root.onlineDownloadStdout = "";
        root.onlineDownloadStderr = "";
        onlineDownloadProcess.command = [root.scriptPath].concat(args);
        onlineDownloadProcess.running = true;
        return true;
    }

    function handleOnlineDownloadExit(exitCode) {
        root.onlineDownloading = false;
        const id = root.onlineDownloadingId;
        const applyAfter = root.onlineApplyPending;
        root.onlineDownloadingId = "";
        root.onlineApplyPending = false;
        if (exitCode !== 0) {
            root.onlineError = WallpaperLogic.parseError(
                root.onlineDownloadStderr,
                "No se pudo descargar el fondo.");
            return;
        }
        const parsed = WallpaperLogic.parseOnlineDownload(
            root.onlineDownloadStdout);
        if (!parsed) {
            root.onlineError = "No se pudo interpretar la descarga del fondo.";
            return;
        }
        root.onlineStatus = parsed.existed
            ? "Ya estaba descargado: " + WallpaperLogic.baseName(parsed.path)
            : "Descargado: " + WallpaperLogic.baseName(parsed.path);
        const next = [];
        const rows = root.onlineResults || [];
        for (let i = 0; i < rows.length; ++i) {
            const row = rows[i];
            if (!row)
                continue;
            const copy = Object.assign({}, row);
            if (String(copy.id || "") === id && copy.source === parsed.source) {
                copy.downloaded = true;
                copy.path = parsed.path;
            }
            next.push(copy);
        }
        root.onlineResults = next;
        const folders = WallpaperLogic.cleanFolderList(root.folders) || [];
        if (folders.length === 0)
            root.addFolder(root.onlineDownloadDir);
        else
            root.refresh();
        if (applyAfter) {
            const name = WallpaperLogic.baseName(parsed.path);
            const applied = root.setCurrent(parsed.path);
            root.onlineStatus = applied
                ? "Fondo aplicado: " + name
                : "Ese fondo ya está activo: " + name;
        }
    }

    // ── Extracción de paleta ───────────────────────────────────────────
    // Fuentes extra de la paleta: los fondos propios de cada pantalla
    // (perScreen) distintos del global. Orden estable (sorted + dedupe) para
    // que la clave combinada de la paleta sea determinista entre sesiones.
    function paletteExtraSources() {
        const target = String(root.current || "");
        const map = root.perScreen || {};
        const names = Object.keys(map);
        const out = [];
        for (let i = 0; i < names.length; ++i) {
            const value = String(map[names[i]] || "").trim();
            if (value.length > 0 && value !== target && out.indexOf(value) < 0)
                out.push(value);
        }
        out.sort();
        return out;
    }

    // Clave del conjunto de fondos que alimenta la paleta: el global más
    // los propios de cada pantalla. La paleta se regenera cuando cambia
    // cualquiera de ellos, no sólo el global.
    function paletteTarget() {
        const extras = root.paletteExtraSources();
        const target = String(root.current || "");
        return extras.length > 0 ? target + "|" + extras.join("|") : target;
    }

    function extractCommand() {
        const args = [
            root.scriptPath, "extract", root.current,
            "--cache", root.cacheDir, "--scheme", root.scheme
        ];
        const extras = root.paletteExtraSources();
        for (let i = 0; i < extras.length; ++i)
            args.push("--with", extras[i]);
        return args;
    }

    function extractColors(force) {
        if (!root.enabled || root.current === "")
            return false;
        if (!root.colorsFromWallpaper)
            return false;
        if (root.syncing)
            return false;
        const target = root.paletteTarget();
        const scheme = root.scheme;
        const alreadyExtracted = root.lastExtractedTarget === target
            && root.lastExtractedScheme === scheme;
        const alreadyFailed = root.failedExtractTarget === target
            && root.failedExtractScheme === scheme;
        // Sin force, no relanzar si el mismo destino+esquema ya se extrajo o
        // falló: el botón «Extraer colores ahora» sí fuerza el reintento.
        if (force !== true && (alreadyExtracted || alreadyFailed))
            return false;
        if (extractProcess.running) {
            root.extractPending = true;
            return true;
        }
        root.extracting = true;
        root.extractError = "";
        root.extractStdout = "";
        root.extractStderr = "";
        // Cualquier extracción nueva invalida la paleta válida anterior
        // mientras está en curso (si falla o queda obsoleta se reintenta).
        root.lastExtractedTarget = "";
        root.lastExtractedScheme = "";
        root.failedExtractTarget = "";
        root.failedExtractScheme = "";
        root.lastExtractTarget = target;
        root.lastExtractScheme = scheme;
        extractProcess.command = root.extractCommand();
        extractProcess.running = true;
        return true;
    }

    function handleExtractExit(exitCode) {
        root.extracting = false;
        const target = root.lastExtractTarget;
        const scheme = root.lastExtractScheme;
        const currentTarget = root.paletteTarget();
        const stillCurrent = root.enabled && root.colorsFromWallpaper
            && target === currentTarget
            && scheme === root.scheme;
        // Si mientras se extraía cambió el fondo o el esquema, este resultado
        // ya no sirve: no se pinta su paleta ni se pisa lastExtracted. La
        // extracción pendiente del destino actual arranca justo abajo.
        if (stillCurrent) {
            if (exitCode !== 0) {
                root.extractError = WallpaperLogic.parseError(
                    root.extractStderr,
                    "No se pudieron extraer los colores del fondo.");
                root.failedExtractTarget = target;
                root.failedExtractScheme = scheme;
            } else {
                const parsed = WallpaperLogic.parseExtract(root.extractStdout);
                if (!parsed) {
                    root.extractError =
                        "No se pudo interpretar la paleta extraída.";
                    root.failedExtractTarget = target;
                    root.failedExtractScheme = scheme;
                } else {
                    root.lastExtracted = parsed.source.length > 0
                        ? parsed.source : target;
                    root.lastExtractedTarget = target;
                    root.lastExtractedScheme = scheme;
                    root.extractError = "";
                    root.failedExtractTarget = "";
                    root.failedExtractScheme = "";
                    if (typeof MatugenPalette !== "undefined"
                            && typeof MatugenPalette.reload === "function")
                        MatugenPalette.reload();
                    root.syncPaletteSource();
                    root.scheduleKdeThemeSync();
                }
            }
        }
        if (root.extractPending) {
            root.extractPending = false;
            if (root.enabled && root.colorsFromWallpaper && root.current !== "")
                root.extractColors();
        } else if (root.enabled && root.colorsFromWallpaper
                && root.current !== ""
                && !(root.lastExtractedTarget === currentTarget
                    && root.lastExtractedScheme === root.scheme)
                && !(root.failedExtractTarget === currentTarget
                    && root.failedExtractScheme === root.scheme)) {
            // Un fallo de extracción no debe quedarse pegado al cambiar de
            // fondo si quedó un resultado viejo en la caché, pero tampoco
            // relanzarse en bucle mientras el destino siga siendo el mismo.
            root.extractColors();
        }
    }

    // ── Copia ligera de fondos animados ────────────────────────────────
    // Elige la fuente de reproducción sin dejar nunca la capa vacía: si hay
    // copia cacheada conocida se usa ya; si no, se reproduce el original al
    // instante mientras el backend prepara la copia en segundo plano.
    function syncPlaybackChoice() {
        const key = root.optimizeCacheKey;
        const paths = root.optimizedPaths || {};
        const cached = root.optimizeApplies
                && typeof paths[key] === "string"
            ? String(paths[key]).trim() : "";
        if (cached.length > 0) {
            root.optimizedSource = cached;
            root.optimizedKey = key;
            root.fallbackKey = "";
            return cached;
        }
        root.optimizedSource = "";
        root.optimizedKey = "";
        root.fallbackKey = root.optimizeApplies ? key : "";
        return "";
    }

    function optimizeCommand() {
        return [
            root.scriptPath,
            "optimize",
            root.expandFolder(root.current),
            "--cache",
            root.cacheDir,
            "--width",
            String(root.optimizeWidth),
            "--fps",
            String(root.optimizeFps)
        ];
    }

    // True cuando el fondo mostrado es el original del wallpaper actual y la
    // copia ligera de ese mismo wallpaper acaba de estar lista: WallpaperLayer
    // la usa para heredar la posición del vídeo en la transición.
    function isSameWallpaperCacheSwap(shown, target) {
        return shown !== "" && shown === root.current
            && target !== shown && target === root.playbackSource;
    }

    function scheduleOptimize() {
        if (!root.loaded || !root.optimizeApplies)
            return false;
        optimizeTimer.restart();
        return true;
    }

    function runOptimize() {
        if (!root.optimizeApplies)
            return false;
        const key = root.optimizeCacheKey;
        const paths = root.optimizedPaths || {};
        if (typeof paths[key] === "string" && String(paths[key]).trim().length > 0)
            return false;
        if (root.failedOptimizeKey === key)
            return false;
        if (optimizeProcess.running) {
            root.optimizePending = true;
            return true;
        }
        root.optimizePending = false;
        root.optimizing = true;
        root.optimizeError = "";
        root.optimizeStdout = "";
        root.optimizeStderr = "";
        root.lastOptimizeKey = key;
        optimizeProcess.command = root.optimizeCommand();
        optimizeProcess.running = true;
        return true;
    }

    function handleOptimizeExit(exitCode) {
        root.optimizing = false;
        const key = root.lastOptimizeKey;
        const stillCurrent = root.optimizeApplies && key === root.optimizeCacheKey;
        if (exitCode !== 0) {
            if (stillCurrent) {
                root.optimizeError = WallpaperLogic.parseError(
                    root.optimizeStderr,
                    "No se pudo preparar la copia ligera del fondo.");
                root.failedOptimizeKey = key;
            }
        } else {
            const parsed = WallpaperLogic.parseOptimize(root.optimizeStdout);
            if (!parsed) {
                if (stillCurrent) {
                    root.optimizeError =
                        "No se pudo interpretar la copia ligera del fondo.";
                    root.failedOptimizeKey = key;
                }
            } else if (parsed.optimized && parsed.path.length > 0) {
                // Guardar por clave aunque el usuario ya haya cambiado de
                // fondo: la copia queda lista para el siguiente cambio.
                const nextPaths = Object.assign({}, root.optimizedPaths || {});
                nextPaths[key] = parsed.path;
                root.optimizedPaths = nextPaths;
                if (stillCurrent) {
                    root.optimizedSource = parsed.path;
                    root.optimizedKey = key;
                    root.failedOptimizeKey = "";
                    root.optimizeError = "";
                    // En cuanto la copia está lista se usa también para el
                    // fondo actual: WallpaperLayer sincroniza la posición del
                    // vídeo y hace la transición normal, liberando el
                    // decodificador del original (más pesado) al terminar.
                    root.fallbackKey = "";
                }
            } else if (stillCurrent) {
                // El backend devolvió el original (por ejemplo, ya no es un
                // formato animado): se reproduce directamente.
                root.failedOptimizeKey = key;
            }
        }
        if (root.optimizePending) {
            root.optimizePending = false;
            root.runOptimize();
        } else if (root.loaded && root.optimizeApplies
                && root.optimizedKey !== root.optimizeCacheKey
                && root.failedOptimizeKey !== root.optimizeCacheKey) {
            root.scheduleOptimize();
        }
    }

    Connections {
        target: ThemeStyle
        function onLoadedChanged() {
            if (!ThemeStyle.loaded || !root.loaded)
                return;
            root.syncPaletteSource();
            if (root.enabled && root.colorsFromWallpaper
                    && root.current !== "" && !root.extracting
                    && !(root.lastExtractedTarget === root.paletteTarget()
                        && root.lastExtractedScheme === root.scheme))
                root.extractColors();
            if (root.kdeThemeSyncPending)
                root.scheduleKdeThemeSync();
        }
        function onStyleChanged() {
            if (!root.loaded || !root.plasmaSession)
                return;
            root.scheduleKdeThemeSync();
        }
        function onPaletteSourceChanged() {
            if (!root.loaded || !root.plasmaSession)
                return;
            root.scheduleKdeThemeSync();
        }
    }

    Timer {
        id: saveTimer
        interval: 80
        repeat: false
        onTriggered: root.flushSave()
    }

    Timer {
        id: optimizeTimer
        interval: 120
        repeat: false
        onTriggered: root.runOptimize()
    }

    // Rotación automática: se pausa en pantalla completa y sólo corre con el
    // motor activo y catálogo disponible.
    Timer {
        id: rotationTimer
        interval: Math.max(1, root.rotationMinutes) * 60000
        repeat: true
        running: root.loaded && root.rotationEnabled && root.enabled
            && !root.fullscreenPaused
            && (root.wallpapers || []).length > 0
        onTriggered: root.rotateNext()
    }

    Process {
        id: writer
        property string stderrText: ""
        stderr: StdioCollector {
            onStreamFinished: writer.stderrText = String(text || "")
        }
        onExited: (exitCode) => {
            if (exitCode !== 0) {
                root.lastSaveError = WallpaperLogic.parseError(
                    writer.stderrText,
                    "No se pudo guardar la configuración de fondos.");
            } else {
                root.lastSaveError = "";
            }
            if (root.savePending) {
                root.flushSave();
                return;
            }
            if (exitCode === 0)
                file.reload();
        }
    }

    Process {
        id: ensureFile
        running: true
        command: [
            "kabuto-state", "ensure", root.configPath,
            '{"enabled":false,"current":"","folders":[],"scheme":"scheme-tonal-spot","colorsFromWallpaper":true,"transition":"fade","transitionMs":300,"fillMode":"crop","kenBurns":false,"optimizeMedia":true,"optimizeWidth":1920,"optimizeFps":30,"pauseFullscreen":true,"favorites":[],"rotationEnabled":false,"rotationFavoritesOnly":false,"rotationMinutes":30,"rotationOrder":"random","perScreen":{}}'
        ]
        onExited: file.reload()
    }

    FileView {
        id: file
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property bool enabled: false
            property string current: ""
            property var folders: []
            property string scheme: "scheme-tonal-spot"
            property bool colorsFromWallpaper: true
            property string transition: "fade"
            property int transitionMs: 300
            property string fillMode: "crop"
            property bool kenBurns: false
            property bool optimizeMedia: true
            property int optimizeWidth: 1920
            property int optimizeFps: 30
            property bool pauseFullscreen: true
            property var favorites: []
            property bool rotationEnabled: false
            property bool rotationFavoritesOnly: false
            property int rotationMinutes: 30
            property string rotationOrder: "random"
            property var perScreen: ({})
        }
    }

    Connections {
        target: file
        function onLoaded() {
            // Mientras hay una escritura propia en vuelo o en cola, la
            // recarga puede traer el contenido anterior (el aviso del watcher
            // puede llegar antes de que termine el mv atómico): no pisar el
            // estado optimista ni el favorito recién marcado.
            if (writer.running || root.savePending || saveTimer.running)
                return;
            root.applyAdapter();
        }
    }

    Process {
        id: folderPicker
        property string output: ""
        stdout: StdioCollector {
            onStreamFinished: folderPicker.output = String(text || "")
        }
        onExited: (exitCode) => {
            root.handleFolderPicked(exitCode, folderPicker.output);
            folderPicker.output = "";
        }
    }

    Process {
        id: scanProcess
        stdout: StdioCollector {
            onStreamFinished: root.scanStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.scanStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleScanExit(exitCode)
    }

    Process {
        id: weScanProcess
        stdout: StdioCollector {
            onStreamFinished: root.weScanStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.weScanStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleWeScanExit(exitCode)
    }

    Process {
        id: weRenderProcess
        stderr: StdioCollector {
            onStreamFinished: root.weRenderStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleWeRenderExit(exitCode)
    }

    Process {
        id: extractProcess
        stdout: StdioCollector {
            onStreamFinished: root.extractStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.extractStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleExtractExit(exitCode)
    }

    Process {
        id: optimizeProcess
        stdout: StdioCollector {
            onStreamFinished: root.optimizeStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.optimizeStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleOptimizeExit(exitCode)
    }

    Process {
        id: onlineSearchProcess
        stdout: StdioCollector {
            onStreamFinished: root.onlineStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.onlineStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleOnlineSearchExit(exitCode)
    }

    Process {
        id: onlineDownloadProcess
        stdout: StdioCollector {
            onStreamFinished: root.onlineDownloadStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.onlineDownloadStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleOnlineDownloadExit(exitCode)
    }

    Timer {
        id: kdeSyncTimer
        interval: 140
        repeat: false
        onTriggered: root.applyKdeSync()
    }

    Process {
        id: kdeSyncProcess
        stdout: StdioCollector {
            onStreamFinished: root.kdeSyncStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.kdeSyncStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleKdeSyncExit(exitCode)
    }

    Process {
        id: kdeThemeSyncProcess
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: root.handleKdeThemeSyncExit()
    }
}
