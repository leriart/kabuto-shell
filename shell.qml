//@ pragma UseQApplication
//@ pragma DropExpensiveFonts
// Evita texturas de vídeo corruptas/invisibles con Mesa 25.1+ en SteamOS
// (QtMultimedia + VideoOutput sobre superficies transparentes).
//@ pragma DefaultEnv QT_DISABLE_HW_TEXTURES_CONVERSION = 1
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import QtQuick
import "components"
import "modules/bar"
import "modules/appmenu"
import "modules/corners"
import "modules/dock"
import "modules/icons"
import "modules/music"
import "modules/osd"
import "modules/touch"
import "modules/wallpaper"
import "modules/bar/BarConfig.js" as BarConfig
import "theme"

// Kabuto — punto de entrada.
// Una barra por pantalla (Quickshell.screens).
ShellRoot {
    id: shellRoot

    // Watcher de la ventana activa: un solo journalctl para todas las barras.
    ActiveWindowService {
        id: activeWindowService
    }

    // Avisos de batería baja (una sola instancia para todas las pantallas).
    BatteryAlertService {
        id: batteryAlertService
    }

    // Spectacle/Screenshot crea una ventana normal; los menús de la shell
    // (WlrLayer.Top) y la barra/dock/notch (Overlay) quedarían por encima de
    // su interfaz de captura. Al detectar la app de captura como activa se
    // cierran los overlays.
    Connections {
        target: activeWindowService
        function onAppIdChanged() {
            if (shellRoot.isCaptureApp(activeWindowService.appId,
                    activeWindowService.title))
                shellRoot.closeOverlaysForCapture();
        }
        function onTitleChanged() {
            if (shellRoot.isCaptureApp(activeWindowService.appId,
                    activeWindowService.title))
                shellRoot.closeOverlaysForCapture();
        }
    }

    // Preferencias de Música compartidas por el panel, Configs y el
    // visualizador de fondo: una sola instancia evita que se pisen al
    // guardar y mantiene viva la preferencia con el menú cerrado.
    MusicSettings {
        id: musicSettingsStore
    }

    // Eventos locales del calendario: el singleton vive desde el arranque
    // para avisar de los recordatorios aunque el menú esté cerrado.
    readonly property var localEvents: LocalEvents

    // Rotación automática de fondos: se pausa mientras cualquier monitor
    // tenga una ventana a pantalla completa (misma señal que la pausa de
    // reproducción de WallpaperLayer/DesktopVisualizer).
    readonly property bool anyScreenFullscreen: {
        const windows = activeWindowService.windows || [];
        if (windows.length === 0)
            return false;
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; ++i) {
            const name = String(screens[i] && screens[i].name || "");
            if (name.length > 0 && activeWindowService.isFullscreenOn(name))
                return true;
        }
        return false;
    }

    Binding {
        target: WallpaperSettings
        property: "fullscreenPaused"
        value: shellRoot.anyScreenFullscreen
    }

    // Fondo propio de Kabuto Shell (imagen fija, GIF o vídeo) y, dentro de
    // su misma superficie, el visualizador de audio de fondo: una capa por
    // pantalla en WlrLayer.Bottom (Plasma) / Background (resto), por encima
    // del escritorio del compositor y por debajo de ventanas, barra y dock.
    // El visualizador va dentro de esta ventana (no en otra superficie de la
    // misma capa, donde KWin la tapaba con el fondo opaco). Se activa desde
    // Configs y sólo se mapea si el fondo o el visualizador tienen algo que
    // pintar.
    // Hub único del vídeo de fondo compartido (Kani): un decodificador por
    // slot A/B y URL distinta para todas las pantallas (mismo fondo en ambas
    // = un solo decodificador; fondos distintos por pantalla = uno por URL).
    // Sólo se instancia cuando el runtime anuncia `video-frame-relay`; en
    // Quickshell C++ ni se crea y cada capa sigue con su MediaPlayer local
    // (fallback completo). Cada WallpaperLayer resuelve su fuente por
    // pantalla (perScreen o global), así que cambiar una no transiciona la otra.
    Loader {
        id: sharedVideoLoader
        active: Quickshell.hasVersion(0, 3, ["video-frame-relay"])
        source: "modules/wallpaper/WallpaperSharedVideo.qml"
    }

    Variants {
        model: Quickshell.screens
        delegate: WallpaperLayer {
            screen: modelData
            sharedVideo: sharedVideoLoader.item
            playbackPaused: WallpaperSettings.pauseFullscreen
                && activeWindowService.isFullscreenOn(modelData.name)
            visualizerEnabled: musicSettingsStore.loaded
                && musicSettingsStore.desktopVisualizer
                && !GameMode.active
                && (musicSettingsStore.desktopVisualizerSecondary
                    || (ShellLayout.primaryScreen !== null
                        && modelData.name === ShellLayout.primaryScreen.name))
            visualizerPaused: WallpaperSettings.pauseFullscreen
                && activeWindowService.isFullscreenOn(modelData.name)
            visualizerStyle: musicSettingsStore.desktopVisualizerStyle
            visualizerSettings: musicSettingsStore
        }
    }

    // Esquinas redondeadas de pantalla (Ambxst): cuatro superficies mínimas
    // overlay sin entrada por monitor, con el tamaño y el color del perfil
    // activo; evitan una superficie transparente a pantalla completa.
    Variants {
        model: Quickshell.screens
        delegate: ScreenCorners {
            screen: modelData
        }
    }

    // Fuentes Pixel Operator (CC0) de los perfiles ReCore: se registran una
    // sola vez en la aplicación, sin depender de que estén instaladas, y
    // sólo con un perfil recore* activo (o un rice derivado de ellos).
    Loader {
        id: recoreFontsLoader
        active: Theme.profileBaseId === "recore"
            || Theme.profileBaseId === "recore-paper"
        sourceComponent: ReCoreFonts {}
    }

    // OSD breve de acciones propias (No molestar, despierto, Pomodoro...).
    // Sólo se monta la superficie de la pantalla destino mientras se muestra.
    Binding {
        target: OsdState
        property: "defaultScreen"
        value: ShellLayout.primaryScreen !== null
            ? ShellLayout.primaryScreen
            : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    }

    Variants {
        model: Quickshell.screens
        delegate: Loader {
            id: osdLoader
            required property var modelData
            readonly property bool osdHere: OsdState.active || OsdState.closing
            active: osdHere && OsdState.targets(osdLoader.modelData)
            sourceComponent: OsdWindow {
                osdScreen: osdLoader.modelData
            }
        }
    }

    // Capa CRT opcional (desactivada por defecto en todos los perfiles):
    // un Loader por monitor crea la PanelWindow sólo cuando el CRT está
    // activo, ya visible y con su pantalla asignada al mapearse. Se
    // configura por perfil/rice.
    Variants {
        model: Quickshell.screens
        delegate: Loader {
            id: crtLoader
            required property var modelData
            active: Theme.crtEnabled && ThemeStyle.loaded
            sourceComponent: ReCoreCrt {
                modelData: crtLoader.modelData
                screen: crtLoader.modelData
            }
        }
    }

    // Arranca (si hace falta) el puente KWin que publica escritorios ocupados.
    // Va desacoplado: no necesita lector de salida ni seguimiento de salida.
    Component.onCompleted: Quickshell.execDetached(["bash", (Quickshell.env("XDG_BIN_HOME") || (Quickshell.env("HOME") + "/.local/bin")) + "/kabuto-desktops-bootstrap.sh"])

    // Muestreo de CPU/RAM: una sola instancia para todas las barras.
    ResourceMonitorService {
        id: resourceService
    }

    // Gestor de escritorios virtuales: un solo dbus-monitor para todas las barras.
    WorkspacesService {
        id: workspacesSvc
    }

    // Historial de portapapeles: un solo watcher para toda la shell.
    ClipboardHistoryService {
        id: clipboardHistoryService
    }

    // Vigilante del tema de iconos: reinicia la shell cuando KDE cambia de
    // tema, porque el proceso lee el tema una sola vez al arrancar.
    IconThemeWatcher {
        id: iconThemeWatcher
    }

    // Sonidos de eventos con el tema de sonido activo de KDE. El script lee
    // el tema de kdeglobals en cada reproducción: un tema recién instalado
    // y aplicado en Preferencias suena sin reiniciar la shell. Qt.resolvedUrl
    // devuelve una URL (file:///...), y execDetached necesita una ruta real.
    readonly property string playSoundScript: decodeURIComponent(
        String(Qt.resolvedUrl("scripts/playsound.sh")).replace(/^file:\/\//, ""))

    function playEventSound(event, volume) {
        if (!soundPrefs.enabled)
            return;
        const command = [shellRoot.playSoundScript, event];
        if (volume !== undefined)
            command.push(String(Math.max(0, Math.min(100, Math.round(volume)))));
        Quickshell.execDetached(command);
    }

    // Preferencias de sonido compartidas: la tarjeta Shell de Configs
    // escribe el interruptor y aquí se lee con watchChanges, sin reinicio.
    // El volumen de notificaciones vive en el mismo fichero para que
    // sobreviva a reinicios y lo pueda cambiar el menú de Calendario.
    FileView {
        id: soundPrefsFile
        path: ThemeStyle.configDir + "/sound.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: soundPrefs
            property bool enabled: true
            property int notificationVolume: 100
        }
    }

    // Defaults de arranque que deben existir antes de que los FileView
    // empiecen a vigilarlos. Se aseguran en un único `kabuto-state
    // ensure-many` (manifiesto por stdin) en vez de un proceso por archivo.
    readonly property string startupCacheDir: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.cache";
        return base + "/kabuto";
    }
    readonly property var startupDefaults: [
        {
            "path": ThemeStyle.configDir + "/sound.json",
            "default": { "enabled": true, "notificationVolume": 100 }
        },
        {
            "path": ThemeStyle.configDir + "/meters.json",
            "default": { "hidden": [] }
        },
        {
            "path": shellRoot.startupCacheDir + "/clipboard-history.json",
            "default": { "items": [] }
        },
        {
            "path": ThemeStyle.configDir + "/clipboard.json",
            "default": { "enabled": true }
        },
        {
            "path": ThemeStyle.configDir + "/local-events.json",
            "default": { "events": [] }
        },
        {
            "path": ThemeStyle.configDir + "/pomodoro.json",
            "default": {
                "workMinutes": 25, "breakMinutes": 5, "phase": "work",
                "running": false, "remaining": 1500, "endsAt": 0
            }
        },
        {
            "path": ThemeStyle.configDir + "/style.json",
            "default": {
                "style": "material", "profile": "kabuto",
                "paletteSource": "accent"
            }
        },
        {
            "path": ThemeStyle.configDir + "/bar.json",
            "default": JSON.parse(
                BarConfig.serialize(BarConfig.defaults()))
        },
        {
            "path": ThemeStyle.configDir + "/display.json",
            "default": {
                "barPrimary": true, "barSecondary": true,
                "dockPrimary": true, "dockSecondary": true,
                "barPosition": "top", "dockPosition": "bottom",
                "clock24h": false, "appMenuHover": false,
                "hotCorner": false, "barWidth": 0.88,
                "mareaActive": false,
                "savedBarPosition": "top",
                "savedDockPosition": "bottom",
                "savedBarWidth": 0.88
            }
        },
        {
            "path": ThemeStyle.configDir + "/wallpaper.json",
            "default": {
                "enabled": false, "current": "", "folders": [],
                "scheme": "scheme-tonal-spot",
                "colorsFromWallpaper": true, "transition": "fade",
                "transitionMs": 300, "fillMode": "crop",
                "kenBurns": false, "optimizeMedia": true,
                "optimizeWidth": 1920, "optimizeFps": 30,
                "pauseFullscreen": true, "favorites": [],
                "rotationEnabled": false, "rotationFavoritesOnly": false,
                "rotationMinutes": 30, "rotationOrder": "random",
                "perScreen": {}
            }
        }
    ]
    readonly property string startupEnsureManifest:
        JSON.stringify(shellRoot.startupDefaults)

    // Asegura los defaults en un solo proceso. El manifiesto va por stdin y
    // se cierra tras escribirlo (`stdinEnabled = false`). Los FileView que
    // dependen de estos archivos siguen recargando al terminar.
    Process {
        id: startupEnsure
        running: true
        stdinEnabled: true
        command: ["kabuto-state", "ensure-many", "/dev/stdin"]
        onStarted: {
            startupEnsure.write(shellRoot.startupEnsureManifest);
            startupEnsure.stdinEnabled = false;
        }
        onExited: soundPrefsFile.reload()
    }

    // Volumen: el sink por defecto agrupa todos los cambios (rueda del
    // chip, sliders de ajustes rápidos, teclas multimedia). El temporizador
    // junta los pasos seguidos de un mismo gesto en un solo click.
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    Timer {
        id: volumeSoundTimer
        interval: 200
        onTriggered: shellRoot.playEventSound("audio-volume-change")
    }

    Connections {
        target: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
        function onVolumeChanged() {
            // Silenciar no es subir ni bajar: no suena, como en Plasma.
            if (!Pipewire.defaultAudioSink.audio.muted)
                volumeSoundTimer.restart();
        }
    }

    // La actualización encontrada celebra; el fallo del comprobador avisa.
    // UpdateStatus es un singleton: los avisos valgan con el panel abierto
    // o cerrado.
    Connections {
        target: UpdateStatus
        function onPendingChanged() {
            if (UpdateStatus.pending)
                shellRoot.playEventSound("completion-success");
        }
        function onStateChanged() {
            if (UpdateStatus.state === "error")
                shellRoot.playEventSound("dialog-error");
        }
    }

    // Pomodoro: al terminar una fase suena el aviso del tema activo aunque
    // el menú esté cerrado. El temporizador vive en PomodoroTimer (singleton).
    Connections {
        target: PomodoroTimer
        function onPhaseFinished(phase) {
            shellRoot.playEventSound(phase === "work"
                ? "completion-success" : "dialog-information");
            OsdState.show(phase === "work" ? "check" : "timer",
                phase === "work"
                    ? "Enfoque terminado · descansa"
                    : "Descanso terminado · a trabajar");
        }
    }

    // Estado persistente de notificaciones y ajustes rápidos. Respeta
    // XDG_CONFIG_HOME y cae a ~/.config/kabuto como el resto de la shell.
    readonly property string stateConfigDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string notificationsPath:
        shellRoot.stateConfigDir + "/notifications.json"
    readonly property string quickStatePath:
        shellRoot.stateConfigDir + "/quick.json"
    readonly property int notificationHistoryLimit: 50
    readonly property int notificationHistoryDedupeWindow: 60000
    property bool notificationHistoryLoaded: false
    property bool quickStateWriteQueued: false
    // Evita que una recarga externa de quick.json (por ejemplo al aplicar un
    // perfil) dispare a su vez una escritura de vuelta.
    property bool quickStateSyncing: false
    property int notificationSequence: 0
    property var pendingHistoryWrites: []
    property bool historyClearPending: false
    property var notificationClosedHooks: ({})
    property var pendingNotificationUpdates: []

    // Servidor de notificaciones: una sola instancia para toda la shell.
    // Las barras sólo consumen el modelo; así no se pelea el bus D-Bus.
    NotificationServer {
        id: notifServer
        keepOnReload: true
        bodySupported: true
        imageSupported: true
        actionsSupported: true

        onNotification: function(notification) {
            // Todas las notificaciones activas se conservan en
            // trackedNotifications: el chip las recorre en cola y el cierre
            // de una no descarta a las demás.
            notification.tracked = true;

            // Un reemplazo (replaces_id) reutiliza la misma notificación y su
            // entrada de historial; no vuelve a sonar como un aviso nuevo.
            const replacement =
                shellRoot.findLiveEntryId(notification).length > 0;

            // El historial se guarda siempre, también con "No molestar":
            // sólo se silencian el sonido y el chip.
            shellRoot.recordNotification(notification);

            // Sonido del tema activo de KDE: las críticas avisan y el resto
            // notifica. "No molestar" silencia igual que silencia el chip.
            // El volumen es el elegido en Calendario > Volumen y sólo afecta
            // a los avisos, no al resto de sonidos de la shell.
            if (!quickState.doNotDisturb) {
                if (!replacement)
                    shellRoot.playEventSound(
                        notification.urgency === NotificationUrgency.Critical
                            ? "dialog-warning" : "message-new-instant",
                        soundPrefs.notificationVolume);
            }
        }
    }

    // Historial de notificaciones para el menú secundario: guarda las más
    // recientes, de la más nueva a la más vieja, y se restauran desde
    // notifications.json al arrancar o recargar la shell. Las notificaciones
    // vivas de NotificationServer se enlazan por entryId para sus acciones.
    ListModel {
        id: notificationHistoryModel
    }

    function cleanNotificationText(value) {
        let text = String(value || "");
        if (/<\/?[a-z][^>]*>/i.test(text))
            text = text.replace(/<style[\s\S]*?<\/style>/gi, " ")
                .replace(/<script[\s\S]*?<\/script>/gi, " ")
                .replace(/<[^>]*>/g, " ");
        function decodeCodePoint(code, fallback) {
            if (!isFinite(code) || code <= 0 || code > 0x10ffff
                    || (code >= 0xd800 && code <= 0xdfff))
                return fallback;
            if (code <= 0xffff)
                return String.fromCharCode(code);
            const offset = code - 0x10000;
            return String.fromCharCode(
                0xd800 + (offset >> 10), 0xdc00 + (offset & 0x3ff));
        }
        return text
            .replace(/&#x([0-9a-f]+);/gi, (match, hex) =>
                decodeCodePoint(parseInt(hex, 16), match))
            .replace(/&#([0-9]+);/g, (match, dec) =>
                decodeCodePoint(parseInt(dec, 10), match))
            .replace(/&nbsp;|&ensp;|&emsp;|&thinsp;/gi, " ")
            .replace(/&shy;/gi, "")
            .replace(/&hellip;/gi, "…")
            .replace(/&mdash;/gi, "—")
            .replace(/&ndash;/gi, "–")
            .replace(/&lsquo;/gi, "‘")
            .replace(/&rsquo;/gi, "’")
            .replace(/&ldquo;/gi, "“")
            .replace(/&rdquo;/gi, "”")
            .replace(/&laquo;/gi, "«")
            .replace(/&raquo;/gi, "»")
            .replace(/&bull;/gi, "•")
            .replace(/&middot;/gi, "·")
            .replace(/&copy;/gi, "©")
            .replace(/&reg;/gi, "®")
            .replace(/&trade;/gi, "™")
            .replace(/&euro;/gi, "€")
            .replace(/&pound;/gi, "£")
            .replace(/&yen;/gi, "¥")
            .replace(/&cent;/gi, "¢")
            .replace(/&deg;/gi, "°")
            .replace(/&plusmn;/gi, "±")
            .replace(/&times;/gi, "×")
            .replace(/&divide;/gi, "÷")
            .replace(/&frac12;/gi, "½")
            .replace(/&frac14;/gi, "¼")
            .replace(/&frac34;/gi, "¾")
            .replace(/&aacute;/gi, "á")
            .replace(/&eacute;/gi, "é")
            .replace(/&iacute;/gi, "í")
            .replace(/&oacute;/gi, "ó")
            .replace(/&uacute;/gi, "ú")
            .replace(/&ntilde;/gi, "ñ")
            .replace(/&uuml;/gi, "ü")
            .replace(/&iexcl;/gi, "¡")
            .replace(/&iquest;/gi, "¿")
            .replace(/&apos;/gi, "'")
            .replace(/&quot;/gi, "\"")
            .replace(/&lt;/gi, "<")
            .replace(/&gt;/gi, ">")
            .replace(/&amp;/gi, "&")
            .replace(/\s+/g, " ").trim();
    }

    function notificationUrgencyName(value) {
        const text = value === null || value === undefined
            ? "" : String(value).toLowerCase();
        if (value === NotificationUrgency.Critical || value === 2
                || text === "critical")
            return "critical";
        if (value === NotificationUrgency.Low || value === 0
                || text === "low")
            return "low";
        return "normal";
    }

    function notificationActionsList(notification) {
        const result = [];
        const actions = notification && notification.actions
            ? notification.actions : [];
        for (let i = 0; i < actions.length; ++i) {
            const action = actions[i];
            if (!action)
                continue;
            const identifier = String(action.identifier || "");
            const text = String(action.text || action.label || identifier);
            if (identifier.length === 0 && text.length === 0)
                continue;
            result.push({
                identifier: identifier || text,
                text: text || identifier
            });
        }
        return result;
    }

    function parseNotificationActions(raw) {
        let actions = raw;
        if (typeof actions === "string") {
            try {
                actions = JSON.parse(actions);
            } catch (error) {
                actions = [];
            }
        }
        if (!Array.isArray(actions))
            return [];
        const result = [];
        for (const action of actions) {
            if (!action || typeof action !== "object")
                continue;
            const identifier = String(action.identifier || action.id || "");
            const text = String(action.text || action.label || identifier);
            if (identifier.length === 0 && text.length === 0)
                continue;
            result.push({
                identifier: identifier || text,
                text: text || identifier
            });
        }
        return result;
    }

    function nextHistoryEntryId() {
        shellRoot.notificationSequence += 1;
        return Date.now().toString(36) + "-"
            + shellRoot.notificationSequence;
    }

    function makeHistoryEntry(notification, timestamp, forcedEntryId) {
        const actions = shellRoot.notificationActionsList(notification);
        return {
            entryId: forcedEntryId && forcedEntryId.length > 0
                ? forcedEntryId : shellRoot.nextHistoryEntryId(),
            appName: String(notification.appName || ""),
            summary: String(notification.summary || ""),
            body: shellRoot.cleanNotificationText(notification.body || ""),
            appIcon: String(notification.appIcon || ""),
            image: String(notification.image || ""),
            desktopEntry: String(notification.desktopEntry || ""),
            urgency: shellRoot.notificationUrgencyName(notification.urgency),
            stamp: timestamp,
            timestamp: timestamp,
            actionsJson: JSON.stringify(actions)
        };
    }

    function historyEntryFromStored(raw, index) {
        if (!raw || typeof raw !== "object")
            return null;
        const storedStamp = raw.timestamp !== undefined
            ? raw.timestamp : raw.stamp;
        let stamp = Number(storedStamp);
        if (!isFinite(stamp) || stamp <= 0)
            stamp = Date.now();
        const actions = shellRoot.parseNotificationActions(
            raw.actions !== undefined ? raw.actions : raw.actionsJson);
        return {
            entryId: String(raw.entryId || raw.id
                || ("stored-" + stamp + "-" + index)),
            appName: String(raw.appName || ""),
            summary: String(raw.summary || ""),
            body: shellRoot.cleanNotificationText(raw.body || ""),
            appIcon: String(raw.appIcon || ""),
            image: String(raw.image || ""),
            desktopEntry: String(raw.desktopEntry || ""),
            urgency: shellRoot.notificationUrgencyName(raw.urgency),
            stamp: stamp,
            timestamp: stamp,
            actionsJson: JSON.stringify(actions)
        };
    }

    function sameHistoryNotification(a, b) {
        if (!a || !b)
            return false;
        if (String(a.appName || "") !== String(b.appName || "")
                || String(a.summary || "") !== String(b.summary || "")
                || String(a.body || "") !== String(b.body || "")
                || String(a.desktopEntry || "")
                    !== String(b.desktopEntry || "")
                || String(a.urgency || "normal")
                    !== String(b.urgency || "normal"))
            return false;
        return Math.abs(Number(a.stamp || 0) - Number(b.stamp || 0))
            <= shellRoot.notificationHistoryDedupeWindow;
    }

    function normalizeHistoryEntries(entries) {
        const sorted = entries.slice().sort(
            (a, b) => Number(b.stamp || 0) - Number(a.stamp || 0));
        const kept = [];
        for (const entry of sorted) {
            let duplicate = false;
            for (const existing of kept) {
                if (shellRoot.sameHistoryNotification(existing, entry)) {
                    duplicate = true;
                    break;
                }
            }
            if (!duplicate)
                kept.push(entry);
            if (kept.length >= shellRoot.notificationHistoryLimit)
                break;
        }
        return kept;
    }

    function insertHistoryEntry(entry) {
        for (let i = notificationHistoryModel.count - 1; i >= 0; --i) {
            const existing = notificationHistoryModel.get(i);
            if (shellRoot.sameHistoryNotification(existing, entry))
                notificationHistoryModel.remove(i);
        }
        notificationHistoryModel.insert(0, entry);
        while (notificationHistoryModel.count
                > shellRoot.notificationHistoryLimit)
            notificationHistoryModel.remove(
                notificationHistoryModel.count - 1);
    }

    function findLiveEntryId(notification) {
        if (!notification)
            return "";
        const live = shellRoot.quickState.liveNotifications || {};
        const wantedId = notification.id;
        for (const key in live) {
            const item = live[key];
            if (!item)
                continue;
            if (item === notification)
                return key;
            if (wantedId !== undefined && wantedId !== null
                    && item.id === wantedId)
                return key;
        }
        return "";
    }

    function liveEntryIds() {
        const live = shellRoot.quickState.liveNotifications || {};
        const keys = [];
        for (const key in live)
            keys.push(key);
        return keys;
    }

    // La notificación «activa» principal (para los campos liveEntryId /
    // liveActions heredados) es la última viva; el resto siguen accesibles
    // por entryId en liveNotifications y liveActionsFor().
    function refreshPrimaryLiveNotification() {
        const live = shellRoot.quickState.liveNotifications || {};
        const keys = shellRoot.liveEntryIds();
        if (keys.length === 0) {
            shellRoot.quickState.liveEntryId = "";
            shellRoot.quickState.liveActions = [];
            return;
        }
        const lastKey = keys[keys.length - 1];
        const notification = live[lastKey];
        if (!notification) {
            shellRoot.quickState.liveEntryId = "";
            shellRoot.quickState.liveActions = [];
            return;
        }
        shellRoot.quickState.liveEntryId = lastKey;
        shellRoot.quickState.liveActions =
            shellRoot.notificationActionsList(notification);
    }

    function hookNotificationClosed(notification) {
        if (!notification || !notification.closed
                || typeof notification.closed.connect !== "function")
            return;
        if (notification.id === undefined || notification.id === null)
            return;
        const key = String(notification.id);
        if (shellRoot.notificationClosedHooks[key])
            return;
        const hooks = Object.assign({},
            shellRoot.notificationClosedHooks || {});
        hooks[key] = true;
        shellRoot.notificationClosedHooks = hooks;
        notification.closed.connect(function() {
            shellRoot.handleNotificationClosed(notification);
        });
        // Quickshell actualiza en sitio las notificaciones reemplazadas
        // (replaces_id) sin volver a emitir onNotification: reflejamos sus
        // cambios en el historial y en las acciones vivas.
        const updated = function() {
            shellRoot.queueNotificationUpdate(notification);
        };
        const signals = [
            "appNameChanged", "appIconChanged", "summaryChanged",
            "bodyChanged", "urgencyChanged", "actionsChanged",
            "desktopEntryChanged", "imageChanged"
        ];
        for (const name of signals) {
            const signal = notification[name];
            if (signal && typeof signal.connect === "function")
                signal.connect(updated);
        }
    }

    function queueNotificationUpdate(notification) {
        if (!notification)
            return;
        if (shellRoot.pendingNotificationUpdates.indexOf(notification) < 0) {
            const pending = shellRoot.pendingNotificationUpdates.slice();
            pending.push(notification);
            shellRoot.pendingNotificationUpdates = pending;
        }
        notificationUpdateTimer.restart();
    }

    function flushNotificationUpdates() {
        const pending = shellRoot.pendingNotificationUpdates.slice();
        shellRoot.pendingNotificationUpdates = [];
        for (const notification of pending) {
            const entryId = shellRoot.findLiveEntryId(notification);
            if (entryId.length === 0)
                continue;
            const updated = shellRoot.makeHistoryEntry(
                notification, Date.now(), entryId);
            shellRoot.updateHistoryEntry(updated);
            shellRoot.persistNotification(updated);
            if (shellRoot.quickState.liveEntryId === entryId)
                shellRoot.quickState.liveActions =
                    shellRoot.notificationActionsList(notification);
            shellRoot.quickState.liveRevision += 1;
        }
    }

    function handleNotificationClosed(notification) {
        if (!notification)
            return;
        if (notification.id !== undefined && notification.id !== null) {
            const hookKey = String(notification.id);
            const hooks = Object.assign({},
                shellRoot.notificationClosedHooks || {});
            if (hooks[hookKey]) {
                delete hooks[hookKey];
                shellRoot.notificationClosedHooks = hooks;
            }
        }
        const live = Object.assign({},
            shellRoot.quickState.liveNotifications || {});
        const closedId = notification.id;
        let changed = false;
        for (const key in live) {
            const item = live[key];
            if (item === notification
                    || (closedId !== undefined && closedId !== null
                        && item && item.id === closedId)) {
                delete live[key];
                changed = true;
            }
        }
        if (changed)
            shellRoot.quickState.liveNotifications = live;
        shellRoot.refreshPrimaryLiveNotification();
        shellRoot.quickState.liveRevision += 1;
    }

    function attachLiveNotification(notification, entryId) {
        if (!notification || !entryId || entryId.length === 0)
            return;
        const live = Object.assign({},
            shellRoot.quickState.liveNotifications || {});
        const attachmentId = notification.id;
        for (const key in live) {
            const item = live[key];
            if (key === entryId || item === notification
                    || (attachmentId !== undefined && attachmentId !== null
                        && item && item.id === attachmentId))
                delete live[key];
        }
        live[entryId] = notification;
        shellRoot.quickState.liveNotifications = live;
        shellRoot.quickState.liveEntryId = entryId;
        shellRoot.quickState.liveActions =
            shellRoot.notificationActionsList(notification);
        shellRoot.quickState.liveRevision += 1;
        shellRoot.hookNotificationClosed(notification);
    }

    function updateHistoryEntry(entry) {
        for (let i = 0; i < notificationHistoryModel.count; ++i) {
            const existing = notificationHistoryModel.get(i);
            if (String(existing.entryId || "")
                    === String(entry.entryId || "")) {
                notificationHistoryModel.remove(i);
                break;
            }
        }
        notificationHistoryModel.insert(0, entry);
    }

    // Agrupa las actualizaciones de una propiedad en un solo cambio de
    // historial (un replaces_id puede cambiar summary y body a la vez).
    Timer {
        id: notificationUpdateTimer
        interval: 50
        repeat: false
        onTriggered: shellRoot.flushNotificationUpdates()
    }

    function recordNotification(notification) {
        if (!notification)
            return "";
        const timestamp = Date.now();
        const existingId = shellRoot.findLiveEntryId(notification);
        if (existingId.length > 0) {
            const updated = shellRoot.makeHistoryEntry(
                notification, timestamp, existingId);
            shellRoot.updateHistoryEntry(updated);
            shellRoot.persistNotification(updated);
            shellRoot.attachLiveNotification(notification, existingId);
            return existingId;
        }
        const entry = shellRoot.makeHistoryEntry(notification, timestamp);
        shellRoot.insertHistoryEntry(entry);
        shellRoot.persistNotification(entry);
        shellRoot.attachLiveNotification(notification, entry.entryId);
        return entry.entryId;
    }

    // Al recargar con keepOnReload el servidor conserva vivas las
    // notificaciones pero no vuelve a emitir onNotification; se recuperan
    // todas y se enlazan con su entrada de historial (o se añaden si el
    // archivo aún no las tenía) para no dejar ninguna sin acciones.
    function mergeTrackedNotifications() {
        const tracked = notifServer.trackedNotifications
            ? notifServer.trackedNotifications.values.slice() : [];
        if (tracked.length === 0)
            return;
        const claimed = {};
        for (const notification of tracked) {
            if (!notification)
                continue;
            notification.tracked = true;
            const already = shellRoot.findLiveEntryId(notification);
            if (already.length > 0) {
                claimed[already] = true;
                continue;
            }
            const appName = String(notification.appName || "");
            const summary = String(notification.summary || "");
            const body = shellRoot.cleanNotificationText(
                notification.body || "");
            const desktopEntry = String(notification.desktopEntry || "");
            let matched = "";
            for (let i = 0; i < notificationHistoryModel.count; ++i) {
                const entry = notificationHistoryModel.get(i);
                const entryId = String(entry.entryId || "");
                if (entryId.length === 0 || claimed[entryId])
                    continue;
                if (String(entry.appName || "") === appName
                        && String(entry.summary || "") === summary
                        && String(entry.body || "") === body
                        && String(entry.desktopEntry || "")
                            === desktopEntry) {
                    matched = entryId;
                    break;
                }
            }
            if (matched.length > 0) {
                claimed[matched] = true;
                shellRoot.attachLiveNotification(notification, matched);
            } else {
                const newId = shellRoot.recordNotification(notification);
                if (newId.length > 0)
                    claimed[newId] = true;
            }
        }
    }

    function persistNotification(entry) {
        const payload = {
            appName: entry.appName,
            // Recorta antes de pasar por argv: un cuerpo enorme supera el
            // límite de argumento de Linux y el aviso se perdía.
            summary: String(entry.summary || "").slice(0, 2048),
            body: String(entry.body || "").slice(0, 16000),
            appIcon: entry.appIcon,
            image: entry.image,
            desktopEntry: entry.desktopEntry,
            urgency: entry.urgency,
            timestamp: entry.timestamp,
            actions: shellRoot.parseNotificationActions(entry.actionsJson)
        };
        shellRoot.pendingHistoryWrites.push(JSON.stringify(payload));
        shellRoot.flushHistoryWrites();
    }

    // Payload en vuelo: solo se retira de la cola cuando exitCode confirma la
    // escritura; si falla se re-encola una vez con backoff para no perder el
    // aviso en silencio.
    property string historyInFlight: ""
    property int historyRetries: 0

    function flushHistoryWrites() {
        if (shellRoot.historyClearPending
                || historyWriter.running
                || shellRoot.pendingHistoryWrites.length === 0)
            return;
        const payload = shellRoot.pendingHistoryWrites[0];
        shellRoot.historyInFlight = payload;
        shellRoot.historyRetries = 0;
        shellRoot.runHistoryWrite();
    }

    function runHistoryWrite() {
        historyWriter.command = [
            "kabuto-state",
            "add-history", "--path", shellRoot.notificationsPath,
            "--entry", shellRoot.historyInFlight
        ];
        historyWriter.running = true;
    }

    function clearNotificationHistory() {
        shellRoot.pendingHistoryWrites = [];
        shellRoot.historyClearPending = true;
        shellRoot.runHistoryClear();
    }

    function runHistoryClear() {
        if (!shellRoot.historyClearPending || historyClearProcess.running
                || historyWriter.running)
            return;
        shellRoot.historyClearPending = false;
        historyClearProcess.command = [
            "kabuto-state", "clear-history",
            "--path", shellRoot.notificationsPath
        ];
        historyClearProcess.running = true;
    }

    Process {
        id: historyWriter
        onExited: function(exitCode) {
            if (exitCode === 0) {
                shellRoot.pendingHistoryWrites.shift();
                shellRoot.historyInFlight = "";
                shellRoot.historyRetries = 0;
            } else if (shellRoot.historyRetries === 0
                    && shellRoot.historyInFlight !== "") {
                shellRoot.historyRetries += 1;
                historyRetryTimer.restart();
                return;
            } else {
                shellRoot.pendingHistoryWrites.shift();
                shellRoot.historyInFlight = "";
                shellRoot.historyRetries = 0;
            }
            if (shellRoot.historyClearPending) {
                // Los avisos nuevos que lleguen durante el borrado se
                // conservan en la cola y se escriben cuando termine.
                Qt.callLater(shellRoot.runHistoryClear);
            } else {
                shellRoot.flushHistoryWrites();
            }
        }
    }

    Timer {
        id: historyRetryTimer
        interval: 2000
        repeat: false
        onTriggered: shellRoot.runHistoryWrite()
    }

    Process {
        id: historyClearProcess
        onExited: {
            if (shellRoot.historyClearPending)
                Qt.callLater(shellRoot.runHistoryClear);
            else
                shellRoot.flushHistoryWrites();
        }
    }

    function applyLoadedHistory(raw) {
        if (shellRoot.notificationHistoryLoaded)
            return;
        let stored = [];
        const text = String(raw || "").trim();
        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (Array.isArray(parsed))
                    stored = parsed;
                else if (parsed && Array.isArray(parsed.notifications))
                    stored = parsed.notifications;
            } catch (error) {
                stored = [];
            }
        }
        const combined = [];
        for (let i = 0; i < notificationHistoryModel.count; ++i)
            combined.push(notificationHistoryModel.get(i));
        for (let i = 0; i < stored.length; ++i) {
            const entry = shellRoot.historyEntryFromStored(stored[i], i);
            if (entry)
                combined.push(entry);
        }
        const normalized = shellRoot.normalizeHistoryEntries(combined);
        notificationHistoryModel.clear();
        for (const entry of normalized)
            notificationHistoryModel.append(entry);
        shellRoot.notificationHistoryLoaded = true;
        shellRoot.mergeTrackedNotifications();
    }

    Process {
        id: notificationHistoryLoader
        running: true
        command: [
            "kabuto-state",
            "load-history", "--path", shellRoot.notificationsPath
        ]
        stdout: StdioCollector {
            onStreamFinished: shellRoot.applyLoadedHistory(text)
        }
        onExited: (exitCode) => {
            if (exitCode !== 0 && !shellRoot.notificationHistoryLoaded)
                shellRoot.applyLoadedHistory("");
        }
    }

    // Los menús pesados (lanzador, Configs, energía, selector de ventanas)
    // destruyen su árbol al cerrarse; una GC diferida evita que decenas de MB
    // de objetos JS sigan retenidos hasta la siguiente recolección.
    function scheduleMenuGc() {
        menuGcTimer.restart();
    }

    Timer {
        id: menuGcTimer
        interval: 600
        repeat: false
        onTriggered: if (typeof gc === "function") gc();
    }

    // Estado global del menú de energía: una sola capa para todas las
    // pantallas, pero los botones sólo se dibujan en la pantalla activa.
    property QtObject powerMenuState: QtObject {
        property bool opened: false
        property bool closing: false
        property var activeScreen: null
        property var lastScreen: null

        function open(screen) {
            if (appMenuState && appMenuState.opened)
                appMenuState.close();
            if (secondMenuState && secondMenuState.opened)
                secondMenuState.close();
            if (windowSwitcherState && windowSwitcherState.opened)
                windowSwitcherState.close();
            shellRoot.closeActiveTrayMenu();
            activeScreen = screen;
            lastScreen = screen;
            closing = false;
            opened = true;
        }

        function close() {
            if (!opened) return;
            // `closing` va antes para que el Loader no desmonte la ventana
            // durante el fundido de salida.
            closing = true;
            opened = false;
        }

        function finishClose() {
            if (opened)
                return;
            closing = false;
            activeScreen = null;
            shellRoot.scheduleMenuGc();
        }
    }

    // Cierra el menú de bandeja activo (y su submenú) antes de abrir otro
    // overlay: si se queda mapeado, su máscara a pantalla completa captura
    // los clics y el teclado del menú recién abierto.
    function closeActiveTrayMenu() {
        const activeTray = trayMenuState ? trayMenuState.active : null;
        if (!activeTray)
            return;
        const top = typeof activeTray.topMenu === "function"
            ? activeTray.topMenu() : activeTray;
        if (top && typeof top.close === "function")
            top.close();
        if (trayMenuState)
            trayMenuState.active = null;
    }

    // Estado global del menú de aplicaciones. Sólo hay una tarjeta, en la
    // pantalla cuya barra lo abrió.
    property QtObject appMenuState: QtObject {
        property bool opened: false
        property bool closing: false
        property var activeScreen: null
        // Última pantalla donde se abrió; el atajo de teclado la reutiliza.
        property var lastScreen: null
        property string mode: "apps"
        property string category: "all"

        // El modo es opcional y compatible con las llamadas de siempre:
        // sin él abre en Apps; con "wallpapers" entra directo en Fondos.
        function open(screen, wantedMode) {
            if (secondMenuState.opened)
                secondMenuState.close();
            if (windowSwitcherState.opened)
                windowSwitcherState.close();
            if (powerMenuState && powerMenuState.opened)
                powerMenuState.close();
            shellRoot.closeActiveTrayMenu();
            activeScreen = screen;
            lastScreen = screen;
            closing = false;
            const wanted = wantedMode ? String(wantedMode) : "apps";
            const valid = ["apps", "emoji", "clipboard", "wallpapers"];
            mode = valid.indexOf(wanted) !== -1 ? wanted : "apps";
            category = "all";
            opened = true;
        }

        function close() {
            if (!opened)
                return;
            // Primero `closing`: el Loader conserva la ventana mientras dura
            // el fundido de salida.
            closing = true;
            opened = false;
        }

        function finishClose() {
            if (opened)
                return;
            closing = false;
            activeScreen = null;
            shellRoot.scheduleMenuGc();
        }
    }

    // Estado global del menú secundario (calendario). Es independiente del
    // de apps: abrir uno cierra al otro.
    property QtObject secondMenuState: QtObject {
        property bool opened: false
        property bool closing: false
        property var activeScreen: null
        property var lastScreen: null
        property string category: "calendario"

        readonly property var validCategories: [
            "rapidas", "barra-dock", "calendario", "musica", "audio",
            "fondos", "sistema", "escritorio", "atajos", "configs"
        ]
        function validCategory(value) {
            return validCategories.indexOf(String(value || "")) !== -1;
        }
        // La categoría es opcional: si no se indica se conserva la última.
        // El reloj pide "calendario" y el widget de música del dock "musica".
        function open(screen, wantedCategory) {
            if (appMenuState.opened)
                appMenuState.close();
            if (powerMenuState && powerMenuState.opened)
                powerMenuState.close();
            if (windowSwitcherState.opened)
                windowSwitcherState.close();
            shellRoot.closeActiveTrayMenu();
            activeScreen = screen;
            lastScreen = screen;
            if (wantedCategory && validCategory(wantedCategory))
                category = wantedCategory;
            closing = false;
            opened = true;
        }

        function close() {
            if (!opened)
                return;
            // Primero `closing`: el Loader conserva la ventana mientras dura
            // el fundido de salida.
            closing = true;
            opened = false;
        }

        function finishClose() {
            if (opened)
                return;
            closing = false;
            activeScreen = null;
            shellRoot.scheduleMenuGc();
        }
    }

    // Selector de ventanas abiertas del notch lateral: una sola tarjeta en
    // la pantalla donde se abrió; abre desde el botón «ventanas».
    property QtObject windowSwitcherState: QtObject {
        property bool opened: false
        property bool closing: false
        property var activeScreen: null
        property var lastScreen: null

        function open(screen) {
            if (appMenuState.opened)
                appMenuState.close();
            if (secondMenuState.opened)
                secondMenuState.close();
            if (powerMenuState && powerMenuState.opened)
                powerMenuState.close();
            shellRoot.closeActiveTrayMenu();
            activeScreen = screen;
            lastScreen = screen;
            closing = false;
            opened = true;
        }

        function close() {
            if (!opened)
                return;
            closing = true;
            opened = false;
        }

        function finishClose() {
            if (opened)
                return;
            closing = false;
            activeScreen = null;
            shellRoot.scheduleMenuGc();
        }
    }

    // Estado global de los ajustes rápidos: "no molestar" silencia el chip
    // de notificaciones y "mantener despierto" inhibe la inactividad. Se
    // guarda en quick.json y se restaura al arrancar o recargar la shell.
    property QtObject quickState: QtObject {
        property bool doNotDisturb: false
        property bool keepAwake: false
        property bool loaded: false

        // Notificaciones vivas en NotificationServer, indexadas por entryId
        // del historial. liveEntryId/liveActions apuntan a la última viva
        // por compatibilidad; cualquier entryId se consulta/invoca aparte.
        property string liveEntryId: ""
        property var liveActions: []
        property var liveNotifications: ({})
        property int liveRevision: 0

        function liveNotification(entryId) {
            const notification = liveNotifications[String(entryId || "")];
            if (!notification)
                return null;
            const values = notifServer.trackedNotifications
                ? notifServer.trackedNotifications.values : [];
            return values.indexOf(notification) !== -1 ? notification : null;
        }

        function liveActionsFor(entryId) {
            // liveRevision fuerza a QML a recalcular los bindings cuando
            // cambia el conjunto de notificaciones vivas.
            const revision = liveRevision;
            if (revision < 0)
                return [];
            const notification = liveNotification(entryId);
            if (!notification)
                return [];
            return shellRoot.notificationActionsList(notification);
        }

        function clearHistory() {
            shellRoot.clearNotificationHistory();
        }

        function invokeNotificationAction(entryId, identifier) {
            const notification = liveNotification(entryId);
            if (!notification || !notification.actions)
                return false;
            const wanted = String(identifier || "");
            for (let i = 0; i < notification.actions.length; ++i) {
                const action = notification.actions[i];
                if (!action)
                    continue;
                const actionId = String(action.identifier || "");
                const actionText = String(
                    action.text || action.label || actionId);
                if (actionId === wanted
                        || (actionId.length === 0 && actionText === wanted)) {
                    action.invoke();
                    return true;
                }
            }
            return false;
        }

        function invokeLiveAction(identifier) {
            return invokeNotificationAction(liveEntryId, identifier);
        }
    }

    // Modo Gaming: No molestar y perfil de energía en rendimiento mientras
    // dura, restaurando lo que hubiera al salir. El cambio de DND es
    // temporal y no se persiste en quick.json.
    property bool gameSavedDnd: false
    property string gameSavedProfile: ""

    Connections {
        target: GameMode
        function onActiveChanged() {
            if (GameMode.active) {
                shellRoot.gameSavedDnd = shellRoot.quickState.doNotDisturb;
                shellRoot.quickStateSyncing = true;
                shellRoot.quickState.doNotDisturb = true;
                shellRoot.quickStateSyncing = false;
                shellRoot.gameSavedProfile = "";
                if (!gamePowerQuery.running)
                    gamePowerQuery.running = true;
            } else {
                shellRoot.quickStateSyncing = true;
                shellRoot.quickState.doNotDisturb = shellRoot.gameSavedDnd;
                shellRoot.quickStateSyncing = false;
                if (shellRoot.gameSavedProfile.length > 0) {
                    Quickshell.execDetached(["kabuto-wm", "power-profile",
                        "--set", shellRoot.gameSavedProfile]);
                    shellRoot.gameSavedProfile = "";
                }
            }
        }
    }

    Process {
        id: gamePowerQuery
        command: ["kabuto-wm", "power-profile"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!GameMode.active)
                    return;
                try {
                    const doc = JSON.parse(text);
                    const choices = Array.isArray(doc.choices)
                        ? doc.choices : [];
                    if (choices.indexOf("performance") === -1)
                        return;
                    if (typeof doc.profile === "string"
                            && doc.profile.length > 0
                            && doc.profile !== "performance") {
                        shellRoot.gameSavedProfile = doc.profile;
                        Quickshell.execDetached(["kabuto-wm",
                            "power-profile", "--set", "performance"]);
                    }
                } catch (e) { }
            }
        }
    }

    function setQuickStateValues(doNotDisturb, keepAwake) {
        shellRoot.quickStateSyncing = true;
        shellRoot.quickState.doNotDisturb = doNotDisturb === true;
        shellRoot.quickState.keepAwake = keepAwake === true;
        shellRoot.quickStateSyncing = false;
    }

    function applyQuickState(raw) {
        if (shellRoot.quickState.loaded)
            return;
        let data = {};
        const text = String(raw || "").trim();
        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (parsed && typeof parsed === "object"
                        && !Array.isArray(parsed))
                    data = parsed;
            } catch (error) {
                data = {};
            }
        }
        shellRoot.setQuickStateValues(
            GameMode.active ? true : data.doNotDisturb, data.keepAwake);
        shellRoot.quickState.loaded = true;
    }

    function flushQuickStateWrite() {
        if (!shellRoot.quickState.loaded
                || !shellRoot.quickStateWriteQueued
                || quickStateWriter.running)
            return;
        shellRoot.quickStateWriteQueued = false;
        quickStateWriter.command = [
            "kabuto-state",
            "save-quick", "--path", shellRoot.quickStatePath,
            "--do-not-disturb",
            shellRoot.quickState.doNotDisturb ? "true" : "false",
            "--keep-awake",
            shellRoot.quickState.keepAwake ? "true" : "false"
        ];
        quickStateWriter.running = true;
    }

    function saveQuickState() {
        if (!shellRoot.quickState.loaded)
            return;
        shellRoot.quickStateWriteQueued = true;
        shellRoot.flushQuickStateWrite();
    }

    Connections {
        target: shellRoot.quickState
        function onDoNotDisturbChanged() {
            if (!shellRoot.quickStateSyncing) {
                shellRoot.saveQuickState();
                if (shellRoot.quickState.loaded) {
                    OsdState.show(shellRoot.quickState.doNotDisturb
                        ? "dnd" : "notifications",
                        shellRoot.quickState.doNotDisturb
                            ? "No molestar activado"
                            : "No molestar desactivado");
                }
            }
        }
        function onKeepAwakeChanged() {
            if (!shellRoot.quickStateSyncing) {
                shellRoot.saveQuickState();
                if (shellRoot.quickState.loaded) {
                    OsdState.show(shellRoot.quickState.keepAwake
                        ? "awake" : "power",
                        shellRoot.quickState.keepAwake
                            ? "Mantener despierto activado"
                            : "Mantener despierto desactivado");
                }
            }
        }
    }

    // quick.json también puede cambiar desde fuera (scripts/ajustes): se
    // recarga en caliente sin reiniciar la shell y sin escribir de vuelta.
    FileView {
        id: quickStateFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: shellRoot.quickStatePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: quickStateAdapter
            property bool doNotDisturb: false
            property bool keepAwake: false
        }

        onLoaded: {
            if (!shellRoot.quickState.loaded)
                return;
            // Mientras hay una escritura propia en vuelo o en cola, la
            // recarga puede traer el contenido anterior y revertir el toggle
            // recién pulsado (No molestar / Mantener despierto).
            if (quickStateWriter.running || shellRoot.quickStateWriteQueued)
                return;
            const nextDnd = quickStateAdapter.doNotDisturb === true;
            const nextAwake = quickStateAdapter.keepAwake === true;
            if (shellRoot.quickState.doNotDisturb === nextDnd
                    && shellRoot.quickState.keepAwake === nextAwake)
                return;
            shellRoot.setQuickStateValues(nextDnd, nextAwake);
        }
    }

    Process {
        id: quickStateLoader
        running: true
        command: [
            "kabuto-state",
            "load-quick", "--path", shellRoot.quickStatePath
        ]
        stdout: StdioCollector {
            onStreamFinished: shellRoot.applyQuickState(text)
        }
        onExited: (exitCode) => {
            if (exitCode !== 0 && !shellRoot.quickState.loaded)
                shellRoot.applyQuickState("");
            // Arranca la vigilancia aunque quick.json todavía no exista (en
            // una instalación nueva): así la primera copia externa de un
            // perfil/escena se recarga en caliente sin reiniciar la shell.
            quickStateFile.reload();
        }
    }

    Process {
        id: quickStateWriter
        onExited: (exitCode) => {
            if (shellRoot.quickStateWriteQueued) {
                shellRoot.flushQuickStateWrite();
                return;
            }
            if (exitCode === 0)
                quickStateFile.reload();
        }
    }

    // Notch lateral del modo touch/handheld: vista general de KDE
    // (escritorios y programas, como Super+Tab) y controles grandes de la
    // ventana activa (minimizar, maximizar/restaurar, cerrar). Vive en el
    // borde izquierdo o derecho elegido en Configs; el script KWin
    // kabuto-handheld oculta la barra de título.
    function openOverview() {
        overviewProc.running = false;
        overviewProc.command = ["kabuto-wm", "overview"];
        overviewProc.running = true;
    }

    Process {
        id: overviewProc
        command: ["kabuto-wm", "overview"]
    }

    function windowControl(action) {
        const allowed = ["minimize", "maximize", "close", "pin"];
        if (allowed.indexOf(String(action)) === -1)
            return;
        windowControlProc.running = false;
        windowControlProc.command = [
            "kabuto-wm", "window-control", String(action)
        ];
        windowControlProc.running = true;
    }

    Process {
        id: windowControlProc
        command: ["kabuto-wm", "window-control", "minimize"]
    }

    // El notch táctil es una superficie pesada (botones, gestos y su propia
    // PanelWindow por pantalla). En escritorio no debe existir: se carga sólo
    // cuando el modo handheld está activo, y se destruye al apagarlo.
    Loader {
        id: windowNotchLoader
        active: HandheldMode.enabled && HandheldMode.loaded
        sourceComponent: Component {
            Variants {
                model: Quickshell.screens
                delegate: WindowNotch {
                    screen: modelData
                    side: HandheldMode.side
                    hasWindow: activeWindowService.hasWindow
                    activeOutput: activeWindowService.activeWindowOutput
                    windows: activeWindowService.windows
                    maximized: activeWindowService.activeWindowMaximized
                    fullScreen: activeWindowService.activeWindowFullScreen
                    pinned: activeWindowService.activeWindowOnAllDesktops
                    suppressed: shellRoot.appMenuState.opened
                        || shellRoot.appMenuState.closing
                        || shellRoot.secondMenuState.opened
                        || shellRoot.secondMenuState.closing
                        || shellRoot.windowSwitcherState.opened
                        || shellRoot.windowSwitcherState.closing
                        || shellRoot.powerMenuState.opened
                        || shellRoot.powerMenuState.closing
                        || shellRoot.trayMenuState.active !== null
                        || shellRoot.isCaptureApp(activeWindowService.appId,
                            activeWindowService.title)
                    onOverviewRequested: shellRoot.openOverview()
                    onControlRequested: (action) => shellRoot.windowControl(action)
                }
            }
        }
    }

    // Esquina activa del lanzador (opcional, apagada por defecto): una
    // superficie mínima por monitor que abre el menú de apps en esa pantalla
    // tras una pausa breve. Se desactiva con menús abiertos o apps de captura.
    // Sólo se monta cuando el ajuste está encendido: apagada no crea ventanas.
    Loader {
        id: cornerTriggerLoader
        active: ShellLayout.loaded && ShellLayout.hotCorner
        sourceComponent: Component {
            Variants {
                model: Quickshell.screens
                delegate: CornerTrigger {
                    screen: modelData
                    enabled: ShellLayout.hotCorner
                        && !shellRoot.appMenuState.opened
                        && !shellRoot.appMenuState.closing
                        && !shellRoot.secondMenuState.opened
                        && !shellRoot.secondMenuState.closing
                        && !shellRoot.powerMenuState.opened
                        && !shellRoot.powerMenuState.closing
                        && !shellRoot.windowSwitcherState.opened
                        && !shellRoot.windowSwitcherState.closing
                        && !(shellRoot.trayMenuState
                            && shellRoot.trayMenuState.active !== null)
                        && !shellRoot.isCaptureApp(activeWindowService.appId,
                            activeWindowService.title)
                    onTriggered: {
                        if (modelData)
                            shellRoot.appMenuState.open(modelData);
                    }
                }
            }
        }
    }

    // Ventana auxiliar de 1×1 px para el inhibidor de inactividad. El
    // protocolo de Wayland exige una ventana mapeada asociada al inhibidor,
    // pero una ventana visible cuesta su propio contexto GL y su hilo de
    // render aunque mida 1×1: sólo se mapea mientras "mantener despierto"
    // está activo.
    PanelWindow {
        id: keepAwakeWindow
        visible: shellRoot.quickState.keepAwake
        implicitWidth: 1
        implicitHeight: 1
        color: "transparent"
        anchors { top: true; left: true }
        exclusiveZone: 0
        focusable: false
        // Top: sólo barra/dock/notch y el teclado quedan reservados a Overlay.
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        // "utility": fuera de Overview y sin el deslizamiento de KWin.
        WlrLayershell.namespace: "utility"
    }

    IdleInhibitor {
        id: idleInhibitor
        window: keepAwakeWindow
        enabled: shellRoot.quickState.keepAwake
    }

    // Pantalla donde abre el menú cuando se invoca por teclado: la última en
    // la que se abrió (si sigue conectada) o, si no, la primera.
    function appMenuScreen() {
        const last = shellRoot.appMenuState.lastScreen;
        for (let i = 0; i < Quickshell.screens.length; ++i) {
            if (Quickshell.screens[i] === last)
                return last;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    // Pantalla donde abre el menú secundario por teclado.
    function secondMenuScreen() {
        const last = shellRoot.secondMenuState.lastScreen;
        for (let i = 0; i < Quickshell.screens.length; ++i) {
            if (Quickshell.screens[i] === last)
                return last;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    // Pantalla donde abre el menú de sesión por teclado.
    function powerMenuScreen() {
        const last = shellRoot.powerMenuState.lastScreen;
        for (let i = 0; i < Quickshell.screens.length; ++i) {
            if (Quickshell.screens[i] === last)
                return last;
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
    }

    // Pantalla cuyo nombre de salida coincide (p. ej. "DP-1"); null si no hay.
    function screenByName(name) {
        for (let i = 0; i < Quickshell.screens.length; ++i) {
            if (Quickshell.screens[i].name === name)
                return Quickshell.screens[i];
        }
        return null;
    }

    // Pantalla activa (ventana enfocada o cursor) vía kabuto-wm; el
    // backend kwin/niri resuelve el nombre y el menú abre ahí.
    Process {
        id: activeOutputQuery
        command: ["kabuto-wm", "active-output"]
        stdout: StdioCollector {
            onStreamFinished: {
                // text puede venir undefined si el proceso no arranco: guarda
                // obligatoria (TypeError si se lee trim directo).
                const name = String(text || "").trim();
                const screen = (name && shellRoot.screenByName(name))
                    || shellRoot.appMenuScreen();
                shellRoot.appMenuState.open(screen);
            }
        }
    }

    // Igual que activeOutputQuery, pero para el menú secundario (calendario).
    Process {
        id: secondOutputQuery
        command: ["kabuto-wm", "active-output"]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = String(text || "").trim();
                const screen = (name && shellRoot.screenByName(name))
                    || shellRoot.secondMenuScreen();
                shellRoot.secondMenuState.open(screen);
            }
        }
    }

    // Control por línea de comandos / atajos de KDE:
    //   quickshell -p <ruta> ipc call menu toggle   (también: open, close)
    IpcHandler {
        target: "menu"

        function toggle(): void {
            if (shellRoot.appMenuState.opened)
                shellRoot.appMenuState.close();
            else
                activeOutputQuery.running = true;
        }

        function open(): void {
            if (!shellRoot.appMenuState.opened)
                activeOutputQuery.running = true;
        }

        function close(): void {
            shellRoot.appMenuState.close();
        }
    }

    // Control del menú secundario (calendario).
    IpcHandler {
        target: "menu2"

        function toggle(): void {
            if (shellRoot.secondMenuState.opened)
                shellRoot.secondMenuState.close();
            else
                secondOutputQuery.running = true;
        }

        // La categoría es opcional: "quickshell ipc call menu2 open sistema".
        // kabuto-shell-ipc siempre envía exactamente un argumento ("" si no
        // hay categoría) porque Kani valida la aridad de las llamadas IPC.
        function open(category: string): void {
            if (!shellRoot.secondMenuState.opened)
                secondOutputQuery.running = true;
            if (category
                    && shellRoot.secondMenuState.validCategory(category))
                shellRoot.secondMenuState.category = category;
        }

        function close(): void {
            shellRoot.secondMenuState.close();
        }
    }

    // Control del menú de sesión (bloquear, cerrar sesión, reiniciar, apagar).
    IpcHandler {
        target: "power"

        function toggle(): void {
            if (shellRoot.powerMenuState.opened)
                shellRoot.powerMenuState.close();
            else
                shellRoot.powerMenuState.open(shellRoot.powerMenuScreen());
        }

        function open(): void {
            if (!shellRoot.powerMenuState.opened)
                shellRoot.powerMenuState.open(shellRoot.powerMenuScreen());
        }

        function close(): void {
            shellRoot.powerMenuState.close();
        }
    }

    // Estado global de menús de bandeja: sólo puede haber uno abierto.
    property QtObject trayMenuState: QtObject {
        property var active: null

        function activate(menu) {
            if (active && active !== menu) {
                // Si el activo es un submenú, cerrar su menú raíz; cerrar
                // solo el submenú dejaría el menú del icono anterior abierto.
                const top = typeof active.topMenu === "function"
                    ? active.topMenu()
                    : active;
                if (top !== menu)
                    top.close();
            }
            active = menu;
        }

        function deactivate(menu) {
            if (active === menu)
                active = null;
        }
    }

    function isCaptureApp(appId, title) {
        const text = (String(appId || "") + " " + String(title || "")).toLowerCase();
        return text.indexOf("spectacle") >= 0
            || text.indexOf("ksnapshot") >= 0
            || text.indexOf("screenshot") >= 0;
    }

    // Cierra los overlays de la shell de forma inmediata (sin animación de
    // cierre) para que la interfaz de Spectacle no quede dibujada detrás de
    // ellos. Los Loader de las barras los desmontan al vaciar activeScreen.
    function closeOverlaysForCapture() {
        const states = [appMenuState, secondMenuState, windowSwitcherState,
            powerMenuState];
        for (let i = 0; i < states.length; ++i) {
            const state = states[i];
            if (!state)
                continue;
            state.opened = false;
            state.closing = false;
            state.activeScreen = null;
        }
        shellRoot.closeActiveTrayMenu();
    }

    // Permite que los disparadores de captura (reloj, Configs rápidas) pidan
    // el cierre inmediato antes de abrir Spectacle.
    IpcHandler {
        target: "overlays"

        function close(): void {
            shellRoot.closeOverlaysForCapture();
        }
    }

    // Una barra por pantalla. Las apagadas desde el panel quedan ocultas
    // (ver Bar.shown), no destruidas: sus menús se usan desde el dock o los
    // atajos aunque no haya barra a la vista.
    Variants {
        model: Quickshell.screens
        delegate: Bar {
            shown: ShellLayout.barShownFor(modelData)
            fullscreenHere: activeWindowService.isFullscreenOn(modelData.name)
            position: ShellLayout.effectiveBarPosition
            anchored: ShellLayout.effectiveBarAnchored
            workspacesService: workspacesSvc
            powerMenuState: shellRoot.powerMenuState
            appMenuState: shellRoot.appMenuState
            secondMenuState: shellRoot.secondMenuState
            windowSwitcherState: shellRoot.windowSwitcherState
            quickState: shellRoot.quickState
            clipboardHistory: clipboardHistoryService
            notificationHistory: notificationHistoryModel
            trayMenuState: shellRoot.trayMenuState
            notificationServer: notifServer
            activeWindowAppId: activeWindowService.appId
            windows: activeWindowService.windows
            windowAppIds: activeWindowService.windowAppIds
            musicSettings: musicSettingsStore
            cpuUsage: resourceService.cpu
            ramUsage: resourceService.ram
            gpuUsage: resourceService.gpu
            swapUsage: resourceService.swap
            networkUsage: resourceService.network
            resources: resourceService
        }
    }

    Variants {
        model: ShellLayout.dockScreens
        delegate: Dock {
            screen: modelData
            fullscreenHere: activeWindowService.isFullscreenOn(modelData.name)
            position: ShellLayout.effectiveDockPosition
            activeAppId: activeWindowService.appId
            windowAppIds: activeWindowService.windowAppIds
            windows: activeWindowService.windows
            appMenuState: shellRoot.appMenuState
            secondMenuState: shellRoot.secondMenuState
            trayMenuState: shellRoot.trayMenuState
            workspacesService: workspacesSvc
        }
    }

}
