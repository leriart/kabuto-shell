pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../modules/wallpaper/WallpaperLogic.js" as WallpaperLogic

/*
  Ajustes del motor de fondos de Kabuto Shell.

  Se guardan en ~/.config/caparazon/wallpaper.json (respetando
  XDG_CONFIG_HOME) y se escriben de forma atómica (.tmp + mv) desde un
  Process de bash; FileView con watchChanges y JsonAdapter recarga los
  cambios externos sin reiniciar.

  Decisión de coherencia: "Colores del fondo" sólo se aplica mientras el
  motor está activo. Con enabled=false la shell usa siempre la paleta del
  acento del sistema (paletteSource="accent"), aunque colorsFromWallpaper
  siga marcado para cuando se vuelva a encender el motor. Así apagar el
  fondo propio con "Usar fondo de KDE" devuelve de inmediato los colores de
  KDE sin perder la preferencia.

  Los wallpapers se escanean con scripts/wallpaper.py y la paleta se extrae
  para las cinco variantes de estilo; ThemeStyle decide qué archivo lee
  MatugenPalette. Si ThemeStyle aún no ha terminado de cargar, se espera a
  loadedChanged antes de llamar a setPaletteSource().
*/

Item {
    id: root
    visible: false

    readonly property var defaultFolders: [
        "~/Pictures/Wallpapers",
        "~/Pictures",
        "~/.local/share/wallpapers"
    ]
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
    readonly property int minTransitionMs: 200
    readonly property int maxTransitionMs: 1500
    readonly property int defaultTransitionMs: 700

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/caparazon";
    }
    readonly property string configPath: root.configDir + "/wallpaper.json"
    readonly property string cacheDir: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.cache";
        return base + "/caparazon";
    }
    readonly property string homeDir: Quickshell.env("HOME") || ""
    // URL relativa al QML -> ruta real que entiende python3.
    readonly property string scriptPath: decodeURIComponent(
        String(Qt.resolvedUrl("../scripts/wallpaper.py"))
            .replace(/^file:\/\//, ""))

    // ── Configuración persistida ───────────────────────────────────────
    property bool enabled: false
    property string current: ""
    property var folders: [
        "~/Pictures/Wallpapers",
        "~/Pictures",
        "~/.local/share/wallpapers"
    ]
    property string scheme: "scheme-tonal-spot"
    property bool colorsFromWallpaper: true
    property string transition: "fade"
    property int transitionMs: 700
    property bool kenBurns: false
    property bool loaded: false
    property bool syncing: false
    property bool savePending: false

    // ── Estado del escaneo y de la extracción ──────────────────────────
    property var wallpapers: []
    property var scannedFolders: []
    property bool scanning: false
    property string scanError: ""
    property bool extracting: false
    property string extractError: ""
    property string lastExtracted: ""

    property string lastExtractTarget: ""
    property bool scanPending: false
    property bool extractPending: false
    property bool paletteSyncPending: false
    property string scanStdout: ""
    property string scanStderr: ""
    property string extractStdout: ""
    property string extractStderr: ""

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
    function applyAdapter() {
        const wasLoaded = root.loaded;
        const prevCurrent = root.current;
        const prevScheme = root.scheme;
        const prevEnabled = root.enabled;
        const prevColors = root.colorsFromWallpaper;
        const prevFolders = JSON.stringify(root.folders || []);

        const nextEnabled = adapter.enabled === true;
        const nextCurrent = typeof adapter.current === "string"
            ? adapter.current.trim() : "";
        const cleanFolders = WallpaperLogic.cleanFolderList(adapter.folders);
        const nextFolders = cleanFolders.length > 0
            ? cleanFolders : root.defaultFolders.slice();
        const nextScheme = root.validSchemes.indexOf(adapter.scheme) >= 0
            ? adapter.scheme : "scheme-tonal-spot";
        const nextColors = adapter.colorsFromWallpaper === true;
        const nextTransition =
            root.validTransitions.indexOf(adapter.transition) >= 0
                ? adapter.transition : "fade";
        const nextDuration = root.normalizeDuration(adapter.transitionMs);
        const nextKenBurns = adapter.kenBurns === true;

        const needsRewrite =
            adapter.enabled !== nextEnabled
            || adapter.current !== nextCurrent
            || JSON.stringify(cleanFolders) !== JSON.stringify(nextFolders)
            || adapter.scheme !== nextScheme
            || adapter.colorsFromWallpaper !== nextColors
            || adapter.transition !== nextTransition
            || adapter.transitionMs !== nextDuration
            || adapter.kenBurns !== nextKenBurns;

        root.syncing = true;
        root.enabled = nextEnabled;
        root.current = nextCurrent;
        root.folders = nextFolders;
        root.scheme = nextScheme;
        root.colorsFromWallpaper = nextColors;
        root.transition = nextTransition;
        root.transitionMs = nextDuration;
        root.kenBurns = nextKenBurns;
        root.syncing = false;
        root.loaded = true;

        root.syncPaletteSource();
        const paletteInputsChanged = !wasLoaded
            || prevCurrent !== root.current
            || prevScheme !== root.scheme
            || prevEnabled !== root.enabled
            || prevColors !== root.colorsFromWallpaper;
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "" && paletteInputsChanged)
            root.extractColors();

        if (needsRewrite)
            root.scheduleSave();
        if (!wasLoaded)
            root.refresh();
        else if (prevFolders !== JSON.stringify(root.folders || []))
            root.refresh();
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
            "kenBurns": root.kenBurns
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
        writer.command = [
            "bash", "-c",
            "mkdir -p \"$1\"; printf '%s\\n' \"$2\" > \"$3.tmp\" && mv \"$3.tmp\" \"$3\"",
            "bash",
            root.configDir,
            root.configText(),
            root.configPath
        ];
        writer.running = true;
    }

    // ── Setters públicos ───────────────────────────────────────────────
    function setEnabled(value) {
        const next = value === true;
        if (root.enabled === next)
            return false;
        root.syncing = true;
        root.enabled = next;
        root.syncing = false;
        root.scheduleSave();
        root.syncPaletteSource();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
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
        root.scheduleSave();
        root.syncPaletteSource();
        if (root.colorsFromWallpaper)
            root.extractColors();
        return true;
    }

    // Suelta el fondo propio y devuelve el escritorio al wallpaper de KDE.
    // Conserva `current` para poder volver a encender el motor con el mismo
    // fondo; la paleta efectiva pasa a "accent" mientras esté apagado.
    function clearToKde() {
        return root.setEnabled(false);
    }

    function setFolders(list) {
        const cleaned = WallpaperLogic.cleanFolderList(list);
        if (cleaned.length === 0)
            return false;
        if (JSON.stringify(cleaned) === JSON.stringify(root.folders || []))
            return false;
        root.syncing = true;
        root.folders = cleaned;
        root.syncing = false;
        root.scheduleSave();
        if (root.loaded)
            root.refresh();
        return true;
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
        return true;
    }

    // Reacciones a cambios directos de propiedades (además de los setters).
    onEnabledChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.syncPaletteSource();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
    }
    onCurrentChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
    }
    onColorsFromWallpaperChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        root.syncPaletteSource();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
    }
    onSchemeChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        if (root.enabled && root.colorsFromWallpaper
                && root.current !== "")
            root.extractColors();
    }
    onTransitionChanged: if (!root.syncing) root.scheduleSave()
    onTransitionMsChanged: if (!root.syncing) root.scheduleSave()
    onKenBurnsChanged: if (!root.syncing) root.scheduleSave()
    onFoldersChanged: {
        if (root.syncing)
            return;
        root.scheduleSave();
        if (root.loaded)
            root.refresh();
    }

    // ── Escaneo del catálogo ───────────────────────────────────────────
    function scanCommand() {
        const command = ["python3", root.scriptPath, "scan"];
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

    function refresh() {
        if (scanProcess.running) {
            root.scanPending = true;
            return;
        }
        root.scanPending = false;
        root.scanning = true;
        root.scanError = "";
        root.scanStdout = "";
        root.scanStderr = "";
        scanProcess.command = root.scanCommand();
        scanProcess.running = true;
    }

    function handleScanExit(exitCode) {
        root.scanning = false;
        const parsed = exitCode === 0
            ? WallpaperLogic.parseScan(root.scanStdout) : null;
        if (exitCode !== 0 || !parsed) {
            root.scanError = WallpaperLogic.parseError(root.scanStderr,
                "No se pudieron leer los fondos.");
        } else {
            root.wallpapers = parsed.wallpapers;
            if (parsed.folders.length > 0)
                root.scannedFolders = parsed.folders;
            root.scanError = "";
        }
        if (root.scanPending) {
            root.scanPending = false;
            root.refresh();
        }
    }

    // ── Extracción de paleta ───────────────────────────────────────────
    function extractCommand() {
        return [
            "python3", root.scriptPath, "extract", root.current,
            "--cache", root.cacheDir, "--scheme", root.scheme
        ];
    }

    function extractColors() {
        if (!root.enabled || root.current === "")
            return false;
        if (extractProcess.running) {
            root.extractPending = true;
            return true;
        }
        root.extracting = true;
        root.extractError = "";
        root.extractStdout = "";
        root.extractStderr = "";
        root.lastExtractTarget = root.current;
        extractProcess.command = root.extractCommand();
        extractProcess.running = true;
        return true;
    }

    function handleExtractExit(exitCode) {
        root.extracting = false;
        const target = root.lastExtractTarget;
        if (exitCode !== 0) {
            root.extractError = WallpaperLogic.parseError(root.extractStderr,
                "No se pudieron extraer los colores del fondo.");
        } else {
            const parsed = WallpaperLogic.parseExtract(root.extractStdout);
            if (!parsed) {
                root.extractError =
                    "No se pudo interpretar la paleta extraída.";
            } else {
                root.lastExtracted = parsed.source.length > 0
                    ? parsed.source : target;
                root.extractError = "";
                if (typeof MatugenPalette !== "undefined"
                        && typeof MatugenPalette.reload === "function")
                    MatugenPalette.reload();
                if (root.enabled && root.colorsFromWallpaper)
                    root.syncPaletteSource();
            }
        }
        if (root.extractPending) {
            root.extractPending = false;
            if (root.enabled && root.current !== "")
                root.extractColors();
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
                    && root.lastExtracted !== root.current)
                root.extractColors();
        }
    }

    Timer {
        id: saveTimer
        interval: 80
        repeat: false
        onTriggered: root.flushSave()
    }

    Process {
        id: writer
        onExited: {
            if (root.savePending)
                root.flushSave();
        }
    }

    Process {
        id: ensureFile
        running: true
        command: [
            "bash", "-c",
            "mkdir -p \"$1\"; [ -f \"$2\" ] || printf '%s\\n' '{\"enabled\":false,\"current\":\"\",\"folders\":[\"~/Pictures/Wallpapers\",\"~/Pictures\",\"~/.local/share/wallpapers\"],\"scheme\":\"scheme-tonal-spot\",\"colorsFromWallpaper\":true,\"transition\":\"fade\",\"transitionMs\":700,\"kenBurns\":false}' > \"$2\"",
            "bash",
            root.configDir,
            root.configPath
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
            property int transitionMs: 700
            property bool kenBurns: false
        }
    }

    Connections {
        target: file
        function onLoaded() {
            root.applyAdapter();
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
        id: extractProcess
        stdout: StdioCollector {
            onStreamFinished: root.extractStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.extractStderr = String(text || "")
        }
        onExited: (exitCode) => root.handleExtractExit(exitCode)
    }
}
