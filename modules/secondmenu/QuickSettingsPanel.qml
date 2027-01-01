import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Shapes
import "../bar/MicState.js" as MicState
import "../profile"
import "../../theme"
import "../../components"
import "../icons"
import "../icons/BarIcons.js" as BarIcons
import "../music"
import "../music/ArtUrls.js" as ArtUrls
import "./BluetoothDevice.js" as BluetoothDevice
import "./Greeting.js" as Greeting
import "./Phrases.js" as Phrases
import "./StyleCycle.js" as StyleCycle
import "./WifiNetworks.js" as WifiNetworks

// Categoría "Configs rápidas" del menú secundario: héroe con reloj, perfil y
// grabación a la izquierda; sliders de volumen, micrófono y brillo más la
// rejilla de tiles a la derecha. Los desplegables flotan sobre el contenido.
//
// El panel no habla con D-Bus de KDE: brillo, captura y grabación pasan por
// `kabuto-wm`; el audio y las radios usan los servicios de Quickshell.
Item {
    id: root

    // Estado global de la shell (no molestar, mantener despierto).
    property var quickState: null
    // Preferencias de música compartidas para la paleta del fondo.
    property var musicSettings: null
    readonly property bool wallpaperPaletteActive:
        (root.musicSettings
            ? root.musicSettings.vizWallpaperPalette !== false : true)
        && MatugenPalette.hasWallpaperPalette
    readonly property var wallpaperGradientStops:
        MatugenPalette.wallpaperGradient || []
    readonly property color wallpaperGradientStart:
        root.wallpaperGradientStops.length > 0
            ? String(root.wallpaperGradientStops[0]) : Theme.m3Primary
    readonly property color wallpaperGradientMid:
        root.wallpaperGradientStops.length > 1
            ? String(root.wallpaperGradientStops[1]) : Theme.m3Tertiary
    readonly property color wallpaperGradientEnd:
        root.wallpaperGradientStops.length > 2
            ? String(root.wallpaperGradientStops[2]) : Theme.m3Secondary

    // Métricas del monitor del sistema: llegan desde la barra y alimentan
    // los anillos de la tarjeta alternativa del héroe.
    property int cpuUsage: 0
    property int ramUsage: 0
    property int gpuUsage: 0
    property int swapUsage: 0
    property int networkUsage: 0
    property int temperature: 0

    // Hay un menú secundario por pantalla, así que hay un panel por
    // pantalla: sólo el que está en pantalla activa consulta y sondea.
    property bool active: false

    // El héroe respeta los perfiles rectos/chaflanados; en kabuto mantiene
    // su radio amplio de tarjeta destacada.
    readonly property int heroRadius:
        (Theme.roundness === 0 || Theme.cutCorners) ? 0 : 28

    signal powerRequested()

    readonly property var clockLocale: Qt.locale("es_MX")
    readonly property bool use24h: ShellLayout.clock24h
    // "hh" de Qt sin ap devuelve 24 horas: la hora de 12 h se calcula a mano.
    readonly property string clockHourText: {
        if (root.use24h) {
            const hour24 = clock.date.getHours();
            return hour24 < 10 ? "0" + hour24 : "" + hour24;
        }
        const hour = clock.date.getHours() % 12;
        const hour12 = hour === 0 ? 12 : hour;
        return hour12 < 10 ? "0" + hour12 : "" + hour12;
    }
    readonly property string clockMinuteText: {
        const minute = clock.date.getMinutes();
        return minute < 10 ? "0" + minute : "" + minute;
    }

    // ── Tarjeta de calendario / anillos ───────────────────────────────
    // Un clic en la tarjeta alterna entre la semana actual y los anillos
    // del monitor del sistema (sin ocupar más espacio en el héroe). La
    // elección se guarda en PanelSettings para no perderla al recargar.
    property bool heroCardShowsRings: false
    // Sólo los anillos visibles del héroe adquieren el sampler compartido;
    // la tarjeta de calendario/Música no mantiene procesos de recursos.
    property bool holdingResourceDemand: false

    function syncResourceDemand() {
        const want = root.active && root.heroCardShowsRings;
        if (want && !root.holdingResourceDemand) {
            root.holdingResourceDemand = true;
            ResourceMonitorService.acquire();
        } else if (!want && root.holdingResourceDemand) {
            root.holdingResourceDemand = false;
            ResourceMonitorService.release();
        }
    }

    onHeroCardShowsRingsChanged: root.syncResourceDemand()
    Component.onDestruction: {
        if (root.holdingResourceDemand) {
            root.holdingResourceDemand = false;
            ResourceMonitorService.release();
        }
    }

    // La tarjeta inferior también alterna entre la frase del día y los
    // controles/información de la música.
    property bool phraseCardShowsMusic: false
    readonly property var weekDayLabels: ["L", "M", "M", "J", "V", "S", "D"]

    readonly property string monthTitle: {
        const month = root.clockLocale.toString(clock.date, "MMMM");
        return month.length > 0
            ? month.charAt(0).toUpperCase() + month.slice(1)
            : month;
    }

    // Semana actual empezando en lunes, con el día de hoy marcado.
    readonly property var currentWeekDays: {
        const now = clock.date;
        const base = new Date(
            now.getFullYear(), now.getMonth(), now.getDate());
        const offset = (base.getDay() + 6) % 7;
        const start = new Date(
            base.getFullYear(), base.getMonth(), base.getDate() - offset);
        const days = [];
        for (let i = 0; i < 7; i++) {
            const day = new Date(
                start.getFullYear(), start.getMonth(), start.getDate() + i);
            days.push({
                day: day.getDate(),
                isToday: day.getFullYear() === base.getFullYear()
                    && day.getMonth() === base.getMonth()
                    && day.getDate() === base.getDate()
            });
        }
        return days;
    }

    readonly property var heroMetrics: [
        { label: "CPU", value: root.cpuUsage, unit: "%" },
        { label: "RAM", value: root.ramUsage, unit: "%" },
        { label: "GPU", value: root.gpuUsage, unit: "%" },
        { label: "Swap", value: root.swapUsage, unit: "%" },
        { label: "Red", value: root.networkUsage, unit: "%" },
        { label: "Temp", value: root.temperature, unit: "°C" }
    ]

    readonly property var dailyPhrase: Phrases.phraseFor(clock.date)

    // La cita se pinta a 14 px por defecto. Si con ese tamaño no cabe en su
    // hueco (muchas líneas o una frase larga), se reduce sólo lo necesario
    // para que quepa; si cabe, conserva los 14 px actuales.
    readonly property real phraseQuoteDefaultSize: 14
    readonly property real phraseQuoteMinSize: 9
    property real phraseQuotePixelSize: phraseQuoteDefaultSize

    function fitPhraseQuote() {
        const measure = phraseQuoteMeasure;
        const slot = phraseQuoteSlot;
        if (!measure || !slot)
            return;
        const availableWidth = slot.width;
        const availableHeight = slot.height;
        if (availableWidth <= 0 || availableHeight <= 0) {
            if (root.phraseQuotePixelSize !== root.phraseQuoteDefaultSize)
                root.phraseQuotePixelSize = root.phraseQuoteDefaultSize;
            return;
        }
        measure.width = availableWidth;
        let chosen = root.phraseQuoteMinSize;
        for (let size = root.phraseQuoteDefaultSize;
                size >= root.phraseQuoteMinSize; size -= 0.25) {
            measure.font.pixelSize = size;
            if (measure.implicitHeight <= availableHeight
                    && !measure.truncated) {
                chosen = size;
                break;
            }
        }
        measure.font.pixelSize = chosen;
        if (root.phraseQuotePixelSize !== chosen)
            root.phraseQuotePixelSize = chosen;
    }

    function metricRingText(metric) {
        const rounded = Math.round(Number(metric.value) || 0);
        return rounded + (metric.unit === "°C" ? "°" : "%");
    }

    function toggleHeroCard() {
        root.heroCardShowsRings = !root.heroCardShowsRings;
        panelSettings.setHeroCard(root.heroCardShowsRings ? "rings" : "calendar");
    }

    function togglePhraseCard() {
        root.phraseCardShowsMusic = !root.phraseCardShowsMusic;
        panelSettings.setPhraseCard(root.phraseCardShowsMusic ? "music" : "phrase");
    }

    // ── Audio ─────────────────────────────────────────────────────────
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var defaultSource: Pipewire.defaultAudioSource
    readonly property var pipewireNodes: Pipewire.nodes ? Pipewire.nodes.values : []
    readonly property var pipewireLinkGroups: Pipewire.linkGroups ? Pipewire.linkGroups.values : []
    readonly property var pipewireLinks: Pipewire.links ? Pipewire.links.values : []
    readonly property var pipewireNodeFlags: ({
        audio: PwNodeType.Audio,
        stream: PwNodeType.Stream,
        source: PwNodeType.Source,
        sink: PwNodeType.Sink
    })
    // El micrófono activo puede no ser la fuente por defecto (o ésta puede
    // ser null mientras un stream captura): MicState resuelve la fuente real
    // capturada y cae al micro por defecto/disponible cuando no hay captura.
    readonly property var micState: MicState.evaluate({
        defaultSource: root.defaultSource,
        preferredSource: Pipewire.preferredDefaultAudioSource,
        nodes: root.pipewireNodes,
        groups: root.pipewireLinkGroups,
        links: root.pipewireLinks,
        activeState: PwLinkState.Active,
        flags: root.pipewireNodeFlags
    })
    readonly property var source: root.micState.source
    readonly property bool hasMicrophone: root.micState.hasSource
    readonly property real sinkVolume: root.sink && root.sink.audio
        ? root.sink.audio.volume : 0
    readonly property bool sinkMuted: root.sink && root.sink.audio
        ? root.sink.audio.muted : false

    // Dispositivos de audio para los submenús: sin monitores ni streams, el
    // activo primero y luego por nombre visible.
    property bool showSinks: false
    property bool showSources: false
    readonly property var sinkNodes: root.sortedNodes(
        root.audioNodes(true), Pipewire.defaultAudioSink)
    readonly property var sourceNodes: root.sortedNodes(
        root.audioNodes(false), root.defaultSource)
    // Streams activos de PipeWire (aplicaciones reproduciendo o grabando)
    // para el mezclador por aplicación de los menús de audio.
    readonly property var outputAppStreams: root.streamNodes(true)
    readonly property var inputAppStreams: root.streamNodes(false)
    readonly property var trackedAppStreams:
        root.outputAppStreams.concat(root.inputAppStreams)
    readonly property string checkIcon: IconResolver.firstOf([
        "emblem-ok", "checkmark", "dialog-ok-apply"
    ])
    readonly property string chevronIcon: IconResolver.firstOf([
        "pan-down", "go-down"
    ])

    // ── Protección auditiva («ear-bang») ──────────────────────────────
    // Limita las subidas bruscas de volumen, persistida en
    // ~/.config/kabuto/quick-settings.json.
    readonly property real maxVolumeJump: 0.15
    property bool earBangProtection: true
    property bool quickSettingsLoaded: false
    property bool quickSettingsApplying: false
    property bool quickSettingsRead: false
    // Cola de escritura de quick-settings.json: si cambia la protección
    // mientras el writer sigue vivo, el último estado se vuelca al salir.
    property bool quickSettingsSavePending: false
    readonly property string quickSettingsPath:
        ThemeStyle.configDir + "/quick-settings.json"

    // ── Luz nocturna ──────────────────────────────────────────────────
    // Un clic recorre apagada → suave → media → fuerte (como el perfil).
    readonly property var nightLightChoices: ["off", "soft", "medium", "strong"]
    property bool bluetoothMenuOpen: false
    property bool networkMenuOpen: false
    property string nightLightLevel: ""
    // Nivel pedido que todavía no ha llegado al compositor: si se pulsa otra
    // vez mientras se aplica, aquí espera su turno en vez de perderse.
    property string nightLightPending: ""
    property bool nightLightAvailable: true

    function audioNodes(sinks) {
        const all = Pipewire.nodes ? Pipewire.nodes.values : [];
        // PwNodeType.AudioSink/AudioSource son combinaciones (Audio|Sink,
        // Audio|Source): se comparan los bits sueltos para que un nodo
        // duplex aparezca en las dos listas y un vídeo no aparezca en ninguna.
        const flag = sinks ? PwNodeType.Sink : PwNodeType.Source;
        return all.filter(function(node) {
            if (node.isStream)
                return false;
            if (String(node.name).endsWith(".monitor"))
                return false;
            if ((node.type & PwNodeType.Audio) === 0)
                return false;
            return (node.type & flag) !== 0;
        });
    }

    function sortedNodes(nodes, defaultNode) {
        const copy = nodes.slice();
        const defaultName = defaultNode ? defaultNode.name : "";
        copy.sort(function(a, b) {
            const aFirst = a.name === defaultName ? 0 : 1;
            const bFirst = b.name === defaultName ? 0 : 1;
            if (aFirst !== bFirst)
                return aFirst - bFirst;
            return String(a.description || a.name)
                .localeCompare(String(b.description || b.name));
        });
        return copy;
    }

    function streamNodes(sinks) {
        const all = Pipewire.nodes ? Pipewire.nodes.values : [];
        return all.filter(function(node) {
            if (!node || !node.isStream || !node.audio)
                return false;
            return node.isSink === sinks;
        });
    }

    // ── Radios ────────────────────────────────────────────────────────
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var devices: Networking.devices
        ? Networking.devices.values : []
    readonly property var wifiDevice: {
        for (let i = 0; i < root.devices.length; ++i) {
            if (root.devices[i].type === DeviceType.Wifi)
                return root.devices[i];
        }
        return null;
    }
    readonly property bool hasWifi: root.wifiDevice !== null
    readonly property bool hasBluetooth: !!root.adapter
    readonly property bool wifiOn: Networking.wifiEnabled
    readonly property bool bluetoothOn: root.adapter
        ? root.adapter.enabled : false
    readonly property bool airplaneActive: !root.wifiOn && !root.bluetoothOn

    readonly property string wifiNetwork: {
        if (!root.wifiDevice)
            return "";
        const networks = root.wifiDevice.networks
            ? root.wifiDevice.networks.values : [];
        for (let i = 0; i < networks.length; ++i) {
            if (networks[i].connected)
                return WifiNetworks.connectedName(networks[i]);
        }
        return "";
    }

    // La conexión por cable, para cuando no hay WiFi.
    readonly property var wiredDevice: {
        for (let i = 0; i < root.devices.length; ++i) {
            if (root.devices[i].type === DeviceType.Wired)
                return root.devices[i];
        }
        return null;
    }
    readonly property bool hasWired: root.wiredDevice !== null
    readonly property bool wiredConnected: root.wiredDevice
        ? root.wiredDevice.connected : false
    readonly property var wiredNetwork: {
        if (!root.wiredDevice || !root.wiredDevice.networks)
            return null;
        const networks = root.wiredDevice.networks.values;
        return networks.length > 0 ? networks[0] : null;
    }

    // Las redes WiFi que ve el dispositivo.
    readonly property var wifiNetworks: {
        if (!root.wifiDevice || !root.wifiDevice.networks)
            return [];
        return root.wifiDevice.networks.values;
    }

    readonly property int bluetoothCount: {
        if (!root.adapter || !root.adapter.devices)
            return 0;
        const values = root.adapter.devices.values;
        let count = 0;
        for (let i = 0; i < values.length; ++i) {
            if (values[i].connected)
                count += 1;
        }
        return count;
    }

    // El dispositivo conectado: lo que muestra la tile con su icono y su
    // batería.
    readonly property var bluetoothDevice: {
        if (!root.adapter || !root.adapter.devices)
            return null;
        const values = root.adapter.devices.values;
        for (let i = 0; i < values.length; ++i) {
            if (values[i].connected)
                return values[i];
        }
        return null;
    }

    // Emparejados primero: son los que se vuelven a conectar solos.
    readonly property var bluetoothDevices: {
        if (!root.adapter || !root.adapter.devices)
            return [];
        const values = root.adapter.devices.values;
        const paired = [];
        const others = [];
        for (let i = 0; i < values.length; ++i) {
            if (values[i].bonded || values[i].paired)
                paired.push(values[i]);
            else
                others.push(values[i]);
        }
        return paired.concat(others);
    }

    readonly property bool bluetoothDiscovering: root.adapter
        ? root.adapter.discovering : false

    // ── Estado global ─────────────────────────────────────────────────
    readonly property bool keepAwake: root.quickState
        ? root.quickState.keepAwake : false
    readonly property bool doNotDisturb: root.quickState
        ? root.quickState.doNotDisturb : false

    // ── Batería (UPower) ──────────────────────────────────────────────
    readonly property var batteryDevice: UPower.displayDevice
    readonly property bool batteryAvailable: root.batteryDevice !== null
        && root.batteryDevice.ready === true
        && root.batteryDevice.isPresent !== false
        && root.batteryDevice.type === UPowerDeviceType.Battery
    readonly property int batteryPercent: root.batteryAvailable
        ? Math.max(0, Math.min(100, Math.round(root.batteryDevice.percentage * 100)))
        : 0
    readonly property bool batteryCharging: root.batteryAvailable
        && root.batteryDevice.state === UPowerDeviceState.Charging
    readonly property bool batteryPlugged: root.batteryAvailable
        && (root.batteryDevice.state === UPowerDeviceState.Charging
            || root.batteryDevice.state === UPowerDeviceState.FullyCharged
            || root.batteryDevice.state === UPowerDeviceState.PendingCharge
            || UPower.onBattery === false)

    function batteryFormatTime(seconds) {
        if (!(seconds > 0) || !isFinite(seconds))
            return "";
        const total = Math.round(seconds / 60);
        const hours = Math.floor(total / 60);
        const minutes = total % 60;
        if (hours > 0)
            return hours + " h " + minutes + " min";
        return minutes + " min";
    }

    function batterySummaryText() {
        if (!root.batteryAvailable)
            return "";
        const base = "Batería " + root.batteryPercent + " %";
        if (root.batteryCharging) {
            const time = root.batteryFormatTime(root.batteryDevice.timeToFull);
            return base + " · Cargando" + (time ? " · " + time + " para llenar" : "");
        }
        if (root.batteryPlugged)
            return base + " · Conectada";
        const time = root.batteryFormatTime(root.batteryDevice.timeToEmpty);
        return base + (time ? " · " + time + " restantes" : "");
    }

    // ── Brillo (CLI) ──────────────────────────────────────────────────
    property bool brightnessAvailable: false
    property real brightnessPercent: 0
    property real brightnessPending: 0

    // ── Perfil de energía (CLI) ───────────────────────────────────────
    property string powerProfile: ""
    property var powerChoices: []

    // ── SteamOS (CLI) ─────────────────────────────────────────────────
    // El tile «Modo juego» sólo aparece si la parte `steamos` de
    // `kabuto-wm status` responde available=true. En escritorio SteamOS es la acción natural:
    // cambia de sesión directamente (como el atajo del dock), con aviso en
    // la línea de estado y sin diálogo modal.
    property bool steamosAvailable: false
    property bool steamosInGameMode: false

    // ── Grabación (CLI) ───────────────────────────────────────────────
    property bool recording: false
    property bool recordPaused: false
    property string recordPath: ""
    // Opciones de captura: las guarda el CLI, el panel sólo las pinta.
    property var recordOptions: ({
        resolution: "native",
        fps: "60",
        cursor: "yes",
        codec: "h264",
        audio: "system"
    })
    // Opciones pendientes de enviar al CLI; se guarda el último valor de cada
    // clave y se envían en serie (recordSet no admite dos a la vez).
    property var recordPendingOptions: ({})
    property bool recordOptionsOpen: false
    property bool recordAvailable: false
    // Menú flotante del Pomodoro (el temporizador vive en PomodoroTimer).
    property bool pomodoroMenuOpen: false
    // Menú flotante de Actividades de KDE.
    property bool activitiesMenuOpen: false

    // Último mensaje de la última acción.
    property string statusMessage: ""
    property bool statusIsError: false

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    ProfileService {
        id: profile
    }

    PanelSettings {
        id: panelSettings
        onLoadedChanged: {
            if (!panelSettings.loaded)
                return;
            root.heroCardShowsRings = panelSettings.heroCard === "rings";
            root.phraseCardShowsMusic = panelSettings.phraseCard === "music";
        }
    }

    ActivitiesService {
        id: activitiesBackend
    }
    // Propiedad de la raíz para que el panel y sus Loaders accedan al
    // servicio como root.activitiesService (antes sólo existía el id local).
    readonly property ActivitiesService activitiesService: activitiesBackend

    Connections {
        target: root.activitiesService
        function onActionFailed(message) {
            root.setStatus(String(message || ""), true);
        }
    }

    onEarBangProtectionChanged: {
        if (!root.quickSettingsApplying)
            root.saveQuickSettings();
    }

    // quick-settings.json: preferencias de Configs rápidas que deben
    // sobrevivir a reinicios (por ahora, la protección auditiva). El
    // archivo se lee al activarse el panel y kabuto-state lo escribe al
    // guardar; abrir Configs rápidas no lanza ningún proceso.
    Process {
        id: quickSettingsWriter
        onExited: {
            if (root.quickSettingsSavePending) {
                root.quickSettingsSavePending = false;
                root.saveQuickSettings();
                return;
            }
            quickSettingsFile.reload();
        }
    }

    FileView {
        id: quickSettingsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: root.quickSettingsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: root.quickSettingsLoaded = true

        JsonAdapter {
            id: quickSettingsAdapter
            property bool earBangProtection: true
        }
    }

    Connections {
        target: quickSettingsFile
        function onLoaded() {
            const enabled = quickSettingsAdapter.earBangProtection !== false;
            root.quickSettingsLoaded = true;
            if (root.earBangProtection === enabled)
                return;
            root.quickSettingsApplying = true;
            root.earBangProtection = enabled;
            root.quickSettingsApplying = false;
        }
    }

    // Los nodos de audio se quedan vivos mientras el panel está montado: sin
    // seguimiento, Pipewire puede soltar el nodo y el valor deja de llegar.
    PwObjectTracker {
        objects: root.sink ? [root.sink] : []
    }

    PwObjectTracker {
        objects: root.source ? [root.source] : []
    }

    // Los estados de enlace/grupo de Pipewire sólo son válidos cuando el
    // objeto está bindeado; sin esto la captura activa nunca se detecta.
    PwObjectTracker {
        objects: root.pipewireLinkGroups
    }

    PwObjectTracker {
        objects: root.pipewireLinks
    }

    PwObjectTracker {
        objects: root.trackedAppStreams
    }

    function setStatus(message, isError) {
        root.statusMessage = String(message || "");
        root.statusIsError = isError === true;
    }

    function applyRecordPayload(payload) {
        if (!payload || typeof payload !== "object")
            return;
        // {"error": ...} de parte: se ignora sin tumbar el resto del batch ni
        // apagar una grabación que sigue viva.
        if (typeof payload.error === "string" && payload.error.length > 0
                && payload.recording === undefined)
            return;
        if (typeof payload.path === "string")
            root.recordPath = payload.path;
        if (payload.recording === false) {
            root.recording = false;
            root.recordPaused = false;
            return;
        }
        if (payload.recording === true) {
            root.recording = true;
            root.recordPaused = payload.paused === true;
        }
    }

    function toggleWifi() {
        const next = !Networking.wifiEnabled;
        Networking.wifiEnabled = next;
        OsdState.show(next ? "wifi" : "wifi-off",
            next ? "Wi-Fi activado" : "Wi-Fi desactivado");
    }

    // ── Red ───────────────────────────────────────────────────────────
    // El tile de red muestra el WiFi si lo hay; si no, la conexión por
    // cable, que se enciende y se apaga.
    function networkTitle() {
        return root.hasWifi ? "WiFi" : "Red";
    }

    function networkSubtitle() {
        if (root.hasWifi) {
            if (!root.wifiOn)
                return "";
            return root.wifiNetwork.length > 0 ? root.wifiNetwork : "Sin red";
        }
        if (!root.hasWired)
            return "";
        return root.wiredConnected ? "Conectado" : "Sin conexión";
    }

    function networkIcon() {
        if (root.hasWifi) {
            return IconResolver.firstOf([
                "network-wireless-connected", "network-wireless"
            ]);
        }
        return IconResolver.firstOf([
            "network-wired", "network-workgroup"
        ]);
    }

    function networkActive() {
        return root.hasWifi ? root.wifiOn : root.wiredConnected;
    }

    // Encender o apagar la conexión por cable.
    function toggleWired() {
        if (!root.wiredDevice)
            return;
        if (root.wiredConnected) {
            root.wiredDevice.disconnect();
            return;
        }
        if (root.wiredNetwork)
            root.wiredNetwork.connect();
    }

    // El tile de red: su radio si hay WiFi, si no la conexión por cable.
    function toggleNetworkTile() {
        if (root.hasWifi) {
            root.toggleWifi();
            return;
        }
        root.toggleWired();
    }

    // Conectar o desconectar una red WiFi.
    function toggleNetwork(network) {
        if (!network)
            return;
        if (network.connected) {
            if (root.wifiDevice)
                root.wifiDevice.disconnect();
            else
                network.disconnect();
            return;
        }
        network.connect();
    }

    // Conectar una red segura nueva con la contraseña introducida en el
    // menú (WifiNetwork.connectWithPsk de Quickshell.Networking).
    function connectWifiNetwork(network, password) {
        if (!network)
            return;
        const psk = String(password || "");
        if (psk.length > 0) {
            network.connectWithPsk(psk);
            return;
        }
        network.connect();
    }

    // Olvidar una red guardada (Network.forget de Quickshell.Networking).
    function forgetWifiNetwork(network) {
        if (!network)
            return;
        network.forget();
        root.setStatus("Red olvidada: " + WifiNetworks.label(network), false);
    }

    // Conectar una red manual (SSID oculto o fuera de alcance) con nmcli.
    function connectWifiManual(ssid, password) {
        const name = String(ssid || "").trim();
        if (name.length === 0)
            return;
        const cmd = ["nmcli", "device", "wifi", "connect", name,
            "hidden", "yes"];
        if (String(password || "").length > 0)
            cmd.push("password", String(password));
        Quickshell.execDetached(cmd);
        root.setStatus("Conectando a " + name + "…", false);
        root.networkMenuOpen = false;
    }

    // ── Actividades y accesos KDE ─────────────────────────────────────
    function selectActivity(activity) {
        if (!activity || typeof activity !== "object")
            return;
        root.activitiesService.setActivity(activity.id);
        root.closeMenus();
    }

    function stepActivity(delta) {
        if (delta < 0)
            root.activitiesService.prev();
        else
            root.activitiesService.next();
        root.closeMenus();
    }

    function openActivitiesSettings() {
        if (!root.activitiesService.settingsAvailable)
            return;
        root.closeMenus();
        Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"]);
        root.activitiesService.openSettings();
    }

    // KRunner y la Vista general son overlays del compositor: se cierran los
    // menús de la shell antes de abrirlos para que no queden debajo.
    function openKrunner() {
        root.closeMenus();
        Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"]);
        Quickshell.execDetached(["kabuto-wm", "krunner", "toggle"]);
    }

    function openOverview() {
        root.closeMenus();
        Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"]);
        Quickshell.execDetached(["kabuto-wm", "overview"]);
    }

    // ── Paleta ────────────────────────────────────────────────────────
    // Cambiar de estilo con un toque: al siguiente disponible.
    function cycleStyle() {
        ThemeStyle.setAutoStyle(false);
        ThemeStyle.setStyle(StyleCycle.next(ThemeStyle.style, ThemeStyle.styles));
    }

    function toggleBluetooth() {
        if (!root.adapter)
            return;
        const next = !root.adapter.enabled;
        root.adapter.enabled = next;
        OsdState.show(next ? "bluetooth" : "bluetooth-off",
            next ? "Bluetooth activado" : "Bluetooth desactivado");
    }

    function bluetoothSubtitle() {
        // Sin radio o apagada no dice nada: lo dice el color del chip.
        if (!root.hasBluetooth || !root.bluetoothOn)
            return "";
        if (root.bluetoothDevice) {
            const name = BluetoothDevice.deviceName(root.bluetoothDevice);
            const battery = BluetoothDevice.batteryText(root.bluetoothDevice);
            if (name.length === 0)
                return "Conectado";
            return battery.length > 0 ? name + " · " + battery : name;
        }
        if (root.bluetoothCount === 1)
            return "1 dispositivo";
        return root.bluetoothCount + " dispositivos";
    }

    function bluetoothDeviceIcon() {
        if (!root.bluetoothDevice)
            return "";
        const names = BluetoothDevice.iconNames(root.bluetoothDevice);
        return names.length > 0 ? IconResolver.firstOf(names) : "";
    }

    // Conectar o desconectar: el estado del dispositivo manda.
    function toggleBluetoothDevice(device) {
        if (!device)
            return;
        if (device.connected)
            device.disconnect();
        else
            device.connect();
    }

    // Olvidar (desemparejar) un dispositivo Bluetooth.
    function forgetBluetoothDevice(device) {
        if (!device)
            return;
        const name = BluetoothDevice.deviceName(device);
        device.forget();
        root.setStatus(
            name.length > 0 ? "Dispositivo olvidado: " + name
                : "Dispositivo olvidado",
            false);
    }

    // Emparejar un dispositivo nuevo (BluetoothDevice.pair de Quickshell).
    function pairBluetoothDevice(device) {
        if (!device)
            return;
        device.pair();
        root.setStatus("Emparejando dispositivo…", false);
    }

    function scanBluetooth() {
        if (!root.adapter || root.adapter.discovering)
            return;
        root.adapter.discovering = true;
        // El descubrimiento de BlueZ no caduca solo: se corta a los 15 s o
        // al cerrar el menú/panel para no dejar la radio encendida.
        bluetoothScanTimeout.restart();
    }

    function stopBluetoothScan() {
        bluetoothScanTimeout.stop();
        if (root.adapter && root.adapter.discovering)
            root.adapter.discovering = false;
    }

    Timer {
        id: bluetoothScanTimeout
        interval: 15000
        repeat: false
        onTriggered: root.stopBluetoothScan()
    }

    function toggleAirplane() {
        const turnOff = root.wifiOn || root.bluetoothOn;
        Networking.wifiEnabled = !turnOff;
        if (root.adapter)
            root.adapter.enabled = !turnOff;
        OsdState.show("airplane", turnOff
            ? "Modo avión activado" : "Modo avión desactivado");
    }

    function toggleKeepAwake() {
        if (!root.quickState)
            return;
        root.quickState.keepAwake = !root.quickState.keepAwake;
    }

    function toggleDoNotDisturb() {
        if (!root.quickState)
            return;
        root.quickState.doNotDisturb = !root.quickState.doNotDisturb;
    }

    function nightLightOsdLabel(level) {
        switch (level) {
        case "soft":
            return "Luz nocturna: suave";
        case "medium":
            return "Luz nocturna: media";
        case "strong":
            return "Luz nocturna: fuerte";
        default:
            return "Luz nocturna desactivada";
        }
    }

    function toggleEarBangProtection() {
        root.earBangProtection = !root.earBangProtection;
    }

    function quickSettingsPayload() {
        return "{\"earBangProtection\":"
            + (root.earBangProtection ? "true" : "false") + "}";
    }

    function saveQuickSettings() {
        if (!root.quickSettingsLoaded)
            return;
        if (quickSettingsWriter.running) {
            root.quickSettingsSavePending = true;
            return;
        }
        root.quickSettingsSavePending = false;
        quickSettingsWriter.command = [
            "kabuto-state", "merge", root.quickSettingsPath,
            root.quickSettingsPayload()
        ];
        quickSettingsWriter.running = true;
    }

    function cyclePowerProfile() {
        if (root.powerChoices.length === 0)
            return;
        let index = root.powerChoices.indexOf(root.powerProfile);
        if (index < 0)
            index = 0;
        const next = root.powerChoices[
            (index + 1) % root.powerChoices.length
        ];
        // Una consulta en marcha traería el perfil anterior.
        statusQuery.running = false;
        root.powerProfile = next;
        Quickshell.execDetached(["kabuto-wm", "power-profile", "--set", next]);
        statusRefresh.restart();
    }

    function powerProfileLabel() {
        switch (String(root.powerProfile || "")) {
        case "low-power":
        case "power-saver":
            return "Ahorro";
        case "balanced":
            return "Equilibrado";
        case "performance":
            return "Rendimiento";
        default:
            return String(root.powerProfile || "");
        }
    }

    function applyBrightness(percent) {
        if (!root.brightnessAvailable)
            return;
        const value = Math.max(0, Math.min(100, Math.round(percent)));
        brightnessSet.command = [
            "kabuto-wm", "brightness", "--set", String(value)
        ];
        brightnessSet.running = true;
    }

    function takeScreenshot() {
        // Cierra los overlays (los menús viven en WlrLayer.Top y la
        // barra/dock/notch en Overlay) antes de lanzar Spectacle para que su
        // UI no quede detrás. El proceso de captura se desacopla en un shell
        // con sleep porque este panel se destruye en ~190 ms al cerrarse y un
        // Timer hijo nunca llegaría a disparar a los 250 ms.
        Quickshell.execDetached(["kabuto-shell-ipc", "overlays", "close"]);
        Quickshell.execDetached(
            ["bash", "-c", "sleep 0.25; exec kabuto-wm screenshot"]);
        root.screenshotDispatched = true;
        screenshotLaunchTimer.restart();
    }

    function toggleRecording() {
        recordToggle.command = [
            "kabuto-wm", "record", root.recording ? "stop" : "start"
        ];
        recordToggle.running = true;
    }

    // ── Opciones de grabación ──────────────────────────────────────────

    function setRecordOption(key, value) {
        if (typeof key !== "string" || typeof value !== "string")
            return;
        // Refleja la elección al instante; el backend confirma después.
        const nextOptions = Object.assign({}, root.recordOptions);
        nextOptions[key] = value;
        root.recordOptions = nextOptions;
        const pending = Object.assign({}, root.recordPendingOptions);
        pending[key] = value;
        root.recordPendingOptions = pending;
        if (!recordSet.running)
            root.flushRecordOption();
    }

    function flushRecordOption() {
        if (recordSet.running)
            return;
        const pending = root.recordPendingOptions || {};
        const keys = Object.keys(pending);
        if (keys.length === 0)
            return;
        const key = keys[0];
        const value = String(pending[key]);
        const next = Object.assign({}, pending);
        delete next[key];
        root.recordPendingOptions = next;
        recordSet.command = ["kabuto-wm", "record", "set", key, value];
        recordSet.running = true;
    }

    function applyRecordSettings(payload) {
        if (!payload || typeof payload !== "object")
            return;
        root.recordAvailable = payload.available === true;
        const options = {};
        const pending = root.recordPendingOptions || {};
        for (const key of ["resolution", "fps", "cursor", "codec", "audio"]) {
            if (typeof payload[key] === "string" && payload[key].length > 0
                    && typeof pending[key] !== "string")
                options[key] = payload[key];
        }
        if (Object.keys(options).length > 0)
            root.recordOptions = Object.assign({}, root.recordOptions, options);
    }

    function applyBrightnessState(payload) {
        if (!payload || typeof payload !== "object")
            return;
        // {"error": ...} de parte: se ignora sin tumbar el resto del batch.
        // El error de datos (available:false) sigue tratándose como antes.
        if (typeof payload.error === "string" && payload.error.length > 0
                && payload.available === undefined)
            return;
        root.brightnessAvailable = payload.available === true;
        // Una lectura anterior a la última escritura devolvería el valor
        // viejo y el asa daría un salto atrás: se ignora mientras se
        // arrastra o hay una escritura pendiente. La lectura posterior a la
        // escritura final sí confirma el valor (o lo revierte si el monitor
        // lo rechaza).
        if (typeof payload.percent === "number" && !isNaN(payload.percent)
                && !brightnessSlider.dragging && !brightnessSet.running
                && !brightnessDebounce.running)
            root.brightnessPercent = payload.percent;
        if (!root.brightnessAvailable && payload.error)
            root.setStatus(String(payload.error), true);
    }

    // En la tile pequeña no cabe el texto con los kelvin: se queda con el
    // nivel. Apagada no dice nada: lo dice el color del chip.
    function nightLightShortState() {
        switch (root.nightLightLevel) {
        case "soft":
            return "Suave";
        case "medium":
            return "Media";
        case "strong":
            return "Fuerte";
        default:
            return "";
        }
    }

    function cycleNightLight() {
        if (!root.nightLightAvailable)
            return;
        const index = root.nightLightChoices.indexOf(root.nightLightLevel);
        const next = index < 0
            ? "soft"
            : root.nightLightChoices[(index + 1) % root.nightLightChoices.length];
        root.nightLightLevel = next;
        root.nightLightPending = next;
        OsdState.show("nightlight", root.nightLightOsdLabel(next));
        // Un proceso vivo no reinicia con setCommand: si ya hay uno en marcha,
        // el nivel espera a que termine (se aplica el último).
        if (!nightLightSet.running)
            root.applyNightLight(next);
    }

    function applyNightLight(level) {
        root.nightLightPending = "";
        nightLightSet.command = level === "off"
            ? ["kabuto-wm", "nightlight", "--off"]
            : ["kabuto-wm", "nightlight", "--level", level];
        nightLightSet.running = true;
    }

    function applyNightLightState(payload) {
        if (!payload || typeof payload !== "object")
            return;
        // {"error": ...} de parte: se ignora sin tumbar el resto del batch.
        // El error de datos (available:false) sigue tratándose como antes.
        if (typeof payload.error === "string" && payload.error.length > 0
                && payload.available === undefined)
            return;
        root.nightLightAvailable = payload.available === true;
        // Mientras hay un nivel en camino, el que se ve es ese: el poll no
        // debe devolver la tile al nivel anterior.
        if (typeof payload.level === "string" && payload.level.length > 0
                && root.nightLightPending === "" && !nightLightSet.running)
            root.nightLightLevel = payload.level;
        if (!root.nightLightAvailable && payload.error)
            root.setStatus(String(payload.error), true);
    }

    function applyPowerProfileState(payload) {
        if (!payload || typeof payload !== "object")
            return;
        // {"error": ...} de parte: se ignora sin tumbar el resto del batch.
        if (typeof payload.error === "string" && payload.error.length > 0
                && payload.available === undefined)
            return;
        if (Array.isArray(payload.choices))
            root.powerChoices = payload.choices;
        if (typeof payload.profile === "string" && payload.profile.length > 0)
            root.powerProfile = payload.profile;
    }

    function applySteamOSState(payload) {
        if (!payload || typeof payload !== "object")
            return;
        // {"error": ...} de parte: se ignora sin tumbar el resto del batch.
        if (typeof payload.error === "string" && payload.error.length > 0
                && payload.available === undefined)
            return;
        root.steamosAvailable = payload.available === true;
        root.steamosInGameMode = payload.inGameMode === true;
    }

    function isPartError(part) {
        return !!part && typeof part === "object"
            && typeof part.error === "string" && part.error.length > 0
            && part.available === undefined;
    }

    function parseBatchStatus(text) {
        const raw = String(text || "").trim();
        if (raw.length === 0)
            return null;
        try {
            const doc = JSON.parse(raw);
            if (doc && typeof doc === "object" && !Array.isArray(doc))
                return doc;
        } catch (e) {}
        // Respaldo: última línea que presente el JSON del batch.
        const lines = raw.split("\n");
        for (let i = lines.length - 1; i >= 0; --i) {
            const line = lines[i].trim();
            if (line.length === 0 || line.charAt(0) !== "{")
                continue;
            try {
                const doc = JSON.parse(line);
                if (doc && typeof doc === "object" && !Array.isArray(doc))
                    return doc;
            } catch (e) {}
        }
        return null;
    }

    function applyBatchStatus(doc) {
        if (!doc || typeof doc !== "object")
            return;
        if (!root.isPartError(doc.brightness))
            root.applyBrightnessState(doc.brightness);
        if (!root.isPartError(doc.power))
            root.applyPowerProfileState(doc.power);
        if (!root.isPartError(doc.nightlight))
            root.applyNightLightState(doc.nightlight);
        if (!root.isPartError(doc.record))
            root.applyRecordPayload(doc.record);
        if (!root.isPartError(doc.steamos))
            root.applySteamOSState(doc.steamos);
    }

    function enterSteamGameMode() {
        if (!root.steamosAvailable || steamosGameMode.running)
            return;
        root.setStatus("Cambiando a Modo juego…", false);
        steamosGameMode.running = true;
    }

    // ── Lecturas por CLI ──────────────────────────────────────────────
    // Una sola invocación batch (`kabuto-wm status`): brillo, perfil
    // energético, luz nocturna, grabación y SteamOS en una línea JSON; una
    // parte con {"error": ...} se ignora sin tumbar el resto.
    property string statusOutputText: ""
    property string statusParts: ""
    property bool statusRefreshPending: false
    property string statusPendingParts: ""
    property bool screenshotDispatched: false

    Process {
        id: statusQuery
        stdout: StdioCollector {
            onStreamFinished: root.statusOutputText = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
        onExited: (exitCode) => {
            const pending = root.statusRefreshPending;
            const pendingParts = root.statusPendingParts;
            root.statusRefreshPending = false;
            root.statusPendingParts = "";
            const doc = root.parseBatchStatus(root.statusOutputText);
            if (doc !== null) {
                root.applyBatchStatus(doc);
            } else if (exitCode === 0
                    && String(root.statusOutputText || "").trim().length > 0) {
                root.setStatus("No se pudieron leer los estados", true);
            }
            if (pending)
                root.refreshStatus(pendingParts);
        }
    }

    function refreshStatus(parts) {
        const wanted = String(parts || "").trim();
        if (!root.active || statusQuery.running) {
            // Recordar la última petición: la confirmación de una escritura
            // no debe perderse porque el poll periódico estuviera en vuelo.
            if (root.active && statusQuery.running) {
                root.statusRefreshPending = true;
                root.statusPendingParts = wanted;
            }
            return;
        }
        root.statusOutputText = "";
        statusQuery.command = [
            "kabuto-wm", "status", "--parts",
            wanted.length > 0 ? wanted : "brightness,power,nightlight,record,steamos",
            "--json"
        ];
        root.statusParts = wanted;
        statusQuery.running = true;
    }

    Process {
        id: brightnessSet
        onExited: (exitCode) => {
            // Si el monitor rechaza la escritura se vuelve a leer el valor
            // real y el slider vuelve a su sitio. El control sigue vivo:
            // un rechazo no significa que el monitor vaya a seguir
            // rechazando.
            root.refreshStatus("brightness");
            if (exitCode !== 0)
                root.setStatus("El monitor no aceptó el brillo", true);
        }
    }

    Timer {
        id: screenshotLaunchTimer
        // Contrato: cerrar los overlays y esperar 0.25 s antes de capturar.
        interval: 250
        repeat: false
        onTriggered: {
            // Si la captura ya salió desacoplada, este Process sólo actúa como
            // respaldo cuando el panel sigue vivo (no duplicar Spectacle).
            if (!root.screenshotDispatched)
                screenshot.running = true;
            root.screenshotDispatched = false;
        }
    }

    Process {
        id: screenshot
        command: ["kabuto-wm", "screenshot"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (raw.length === 0)
                    return;
                try {
                    const payload = JSON.parse(raw);
                    root.setStatus("Captura guardada: " + String(payload.path || ""), false);
                } catch (e) {
                    root.setStatus("No se pudo guardar la captura", true);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
    }

    Process {
        id: recordToggle
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (raw.length === 0)
                    return;
                try {
                    const payload = JSON.parse(raw);
                    root.applyRecordPayload(payload);
                    root.setStatus(
                        root.recording ? "Grabación en curso" : "Grabación detenida",
                        false);
                    OsdState.show(root.recording ? "record" : "stop",
                        root.recording ? "Grabación iniciada" : "Grabación detenida");
                } catch (e) {
                    root.setStatus("No se pudo cambiar la grabación", true);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
    }

    // La lectura de grabación en curso pasa por el batch (`status --parts
    // record`); no hay Process suelto de `record status`.

    Process {
        id: steamosGameMode
        command: ["kabuto-wm", "steamos", "game-mode"]
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
        onExited: (exitCode) => {
            if (exitCode === 0) {
                OsdState.show("games", "Modo juego activado");
                return;
            }
            if (root.statusMessage === "Cambiando a Modo juego…")
                root.setStatus("No se pudo cambiar a Modo juego", true);
        }
    }

    Process {
        id: nightLightSet
        onExited: (exitCode) => {
            // El backend manda: si quedó una pulsación sin aplicar se lanza
            // ahora, y si no, se consulta el estado real de inmediato (el poll
            // tarda un segundo y dejaba la tile anticuada).
            if (exitCode === 0 && root.nightLightPending !== "") {
                root.applyNightLight(root.nightLightPending);
                return;
            }
            root.nightLightPending = "";
            root.refreshStatus("nightlight");
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
    }

    Process {
        id: recordSettingsQuery
        command: ["kabuto-wm", "record", "settings"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (raw.length === 0)
                    return;
                try {
                    root.applyRecordSettings(JSON.parse(raw));
                } catch (e) {
                    root.setStatus("No se pudieron leer las opciones de grabación", true);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
    }

    Process {
        id: recordSet
        onExited: (exitCode) => {
            root.flushRecordOption();
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = String(text || "").trim();
                if (raw.length === 0)
                    return;
                try {
                    root.applyRecordSettings(JSON.parse(raw));
                } catch (e) {
                    root.setStatus("No se pudo guardar la opción", true);
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.setStatus(message, true);
            }
        }
    }

    Timer {
        id: statusRefresh
        // Refresh unificado de 5 s mientras el panel está abierto: un solo
        // batch completo (brillo, perfil, luz nocturna, grabación y SteamOS)
        // en vez de timers separados por estado. Al abrir y al aplicar ya se
        // refresca de inmediato.
        interval: 5000
        repeat: true
        onTriggered: root.refreshStatus()
    }

    Timer {
        id: recordPoll
        interval: 2000
        repeat: true
        // Sólo despierta mientras se graba; en reposo no lanza procesos. Pide
        // sólo la parte `record`: durante la grabación el estado puede
        // cambiar en cualquier momento y no merece el coste del batch entero.
        running: root.active && root.recording
        onTriggered: root.refreshStatus("record")
    }
    // El arrastre emite un evento por píxel: la escritura se agrupa para no
    // lanzar un proceso por cada paso.
    Timer {
        id: brightnessDebounce
        interval: 120
        onTriggered: {
            if (brightnessSet.running) {
                brightnessDebounce.restart();
                return;
            }
            root.applyBrightness(root.brightnessPending);
        }
    }

    // Las lecturas arrancan cuando el panel pasa a estar en pantalla: antes
    // sólo se crearían duplicados por cada monitor.
    onActiveChanged: {
        root.syncResourceDemand();
        if (root.active)
            root.refresh();
        else {
            statusRefresh.running = false;
            root.closeMenus();
        }
    }

    function refresh() {
        if (!root.active)
            return;
        if (!root.quickSettingsRead) {
            root.quickSettingsRead = true;
            quickSettingsFile.data();
        }
        // El batch va en una sola invocación: no hacen falta tandas de 80 ms
        // para no lanzar ocho procesos al abrir. Las opciones de grabación y
        // las actividades son lecturas aparte y se lanzan con el batch.
        root.refreshStatus();
        if (root.active)
            statusRefresh.running = true;
        if (!recordSettingsQuery.running)
            recordSettingsQuery.running = true;
        root.activitiesService.refresh();
    }

    Component.onCompleted: {
        root.syncMediaPosition();
        if (root.active)
            root.refresh();
    }

    // ── Carátula del álbum para el fondo de la tarjeta de perfil ─────
    // El reproductor que está sonando; si ninguno, el primero que haya.
    readonly property var mprisPlayers: Mpris.players && Mpris.players.values
        ? Mpris.players.values : []
    readonly property var albumPlayer: {
        const list = root.mprisPlayers;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].isPlaying)
                return list[i];
        }
        return list.length > 0 && list[0] ? list[0] : null;
    }
    readonly property list<string> artCandidates: ArtUrls.artCandidates(root.albumPlayer)
    property int artIndex: 0
    readonly property string artKey: root.artCandidates.join("|")
    onArtKeyChanged: root.artIndex = 0
    readonly property string albumArt: root.artIndex < root.artCandidates.length
        ? root.artCandidates[root.artIndex]
        : ""

    // ── Música en la tarjeta inferior ────────────────────────────────
    readonly property bool mediaHasPlayer: root.albumPlayer !== null
        && root.albumPlayer !== undefined
    readonly property bool mediaPlaying: root.mediaHasPlayer && root.albumPlayer
        ? root.albumPlayer.isPlaying : false
    readonly property string mediaTitle: root.mediaHasPlayer && root.albumPlayer
        ? (root.albumPlayer.trackTitle || "Sin título")
        : "Sin reproducción"
    readonly property string mediaArtist: root.mediaHasPlayer && root.albumPlayer
        ? (root.albumPlayer.trackArtist || root.albumPlayer.identity || "")
        : "Abre un reproductor"
    readonly property string mediaAlbum: root.mediaHasPlayer && root.albumPlayer
        ? (root.albumPlayer.trackAlbum || "")
        : ""
    readonly property string mediaCover: root.albumArt.length > 0
        ? root.albumArt
        : profile.avatarSource
    readonly property bool mediaCanPrev: root.mediaHasPlayer && root.albumPlayer
        ? Boolean(root.albumPlayer.canGoPrevious) : false
    readonly property bool mediaCanNext: root.mediaHasPlayer && root.albumPlayer
        ? Boolean(root.albumPlayer.canGoNext) : false
    readonly property bool mediaHasLength: root.mediaHasPlayer && root.albumPlayer
        && root.albumPlayer.lengthSupported
        && Number(root.albumPlayer.length) > 0
    property real mediaPosition: 0
    readonly property string mediaTimeText: root.mediaHasPlayer
        ? root.formatMediaTime(root.mediaPosition)
            + (root.mediaHasLength
                ? " / " + root.formatMediaTime(root.albumPlayer.length)
                : "")
        : ""

    function formatMediaTime(secs) {
        const value = Number(secs);
        if (!isFinite(value) || value < 0)
            return "0:00";
        const total = Math.floor(value);
        const minutes = Math.floor(total / 60);
        const seconds = total % 60;
        return minutes + ":" + (seconds < 10 ? "0" + seconds : seconds);
    }

    function syncMediaPosition() {
        root.mediaPosition = root.mediaHasPlayer && root.albumPlayer
            ? Math.max(0, Number(root.albumPlayer.position) || 0)
            : 0;
    }

    onAlbumPlayerChanged: root.syncMediaPosition()
    onPhraseCardShowsMusicChanged: {
        if (root.phraseCardShowsMusic)
            root.syncMediaPosition();
    }

    Connections {
        target: root.albumPlayer
        ignoreUnknownSignals: true
        function onPositionChanged() { root.syncMediaPosition(); }
        function onLengthChanged() { root.syncMediaPosition(); }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.phraseCardShowsMusic && root.mediaPlaying
        onTriggered: {
            if (root.albumPlayer)
                root.albumPlayer.positionChanged();
            root.syncMediaPosition();
        }
    }
    // Si la carátula no carga se pasa a la siguiente; si no hay ninguna, el
    // fondo usa la imagen de perfil.
    function artFailed(url) {
        if (String(url || "") !== root.albumArt)
            return;
        if (root.artIndex < root.artCandidates.length - 1)
            root.artIndex += 1;
        else
            // Agotados los candidatos, se usa la imagen de perfil.
            root.artIndex = root.artCandidates.length;
    }
    readonly property string cardBackgroundSource: root.albumArt.length > 0
        ? root.albumArt
        : profile.avatarSource

    // ── Menús flotantes ───────────────────────────────────────────────
    // Sólo hay uno abierto a la vez. Se pintan encima del resto sin
    // empujarlo, así que la rejilla conserva siempre su tamaño.
    readonly property bool anyMenuOpen: root.showSinks || root.showSources
        || root.bluetoothMenuOpen || root.networkMenuOpen
        || root.recordOptionsOpen || root.pomodoroMenuOpen
        || root.activitiesMenuOpen

    function closeMenus() {
        const hadMenu = root.anyMenuOpen;
        root.showSinks = false;
        root.showSources = false;
        root.bluetoothMenuOpen = false;
        root.networkMenuOpen = false;
        root.recordOptionsOpen = false;
        root.pomodoroMenuOpen = false;
        root.activitiesMenuOpen = false;
        root.stopBluetoothScan();
        return hadMenu;
    }

    // Rectángulo en escena de un ítem; sirve para que la pulsación exterior
    // pasiva no cierre el menú cuando el toque cae dentro de él o de su
    // disparador (si no, el clic de un disparador reabriría el menú recién
    // cerrado en la misma pulsación).
    function itemContains(item, sx, sy) {
        if (!item)
            return false;
        const p = item.mapToItem(null, 0, 0);
        return sx >= p.x && sx <= p.x + item.width
            && sy >= p.y && sy <= p.y + item.height;
    }

    function menuContains(item, sx, sy) {
        return item && item.open && root.itemContains(item, sx, sy);
    }

    function pointInsideOpenMenu(sx, sy) {
        if (root.showSinks && (root.menuContains(sinksMenu, sx, sy)
                || root.itemContains(volumeSlider, sx, sy)))
            return true;
        if (root.showSources && (root.menuContains(sourcesMenu, sx, sy)
                || root.itemContains(micSlider, sx, sy)))
            return true;
        if (root.bluetoothMenuOpen && (root.menuContains(bluetoothMenu, sx, sy)
                || root.itemContains(bluetoothTile, sx, sy)))
            return true;
        if (root.networkMenuOpen && (root.menuContains(networkMenu, sx, sy)
                || root.itemContains(networkTile, sx, sy)))
            return true;
        if (root.recordOptionsOpen && (root.menuContains(recordMenu, sx, sy)
                || root.itemContains(recordPill, sx, sy)))
            return true;
        if (root.activitiesMenuOpen
                && (root.menuContains(activitiesMenu, sx, sy)
                    || root.itemContains(activitiesTile, sx, sy)))
            return true;
        if (root.pomodoroMenuOpen && (root.itemContains(pomodoroCard, sx, sy)
                || (pomodoroCard && typeof pomodoroCard.containsScenePoint
                    === "function"
                    && pomodoroCard.containsScenePoint(sx, sy))))
            return true;
        return false;
    }

    function toggleMenu(name) {
        const wasOpen = name === "sinks" ? root.showSinks
            : name === "sources" ? root.showSources
            : name === "bluetooth" ? root.bluetoothMenuOpen
            : name === "network" ? root.networkMenuOpen
            : name === "pomodoro" ? root.pomodoroMenuOpen
            : name === "activities" ? root.activitiesMenuOpen
            : root.recordOptionsOpen;
        root.closeMenus();
        if (wasOpen)
            return;
        if (name === "sinks") {
            root.showSinks = true;
        } else if (name === "sources") {
            root.showSources = true;
        } else if (name === "bluetooth") {
            root.bluetoothMenuOpen = true;
            // Al abrir se escanea: si no, la lista sale vacía porque BlueZ
            // sólo informa de lo que descubre.
            root.scanBluetooth();
        } else if (name === "network") {
            root.networkMenuOpen = true;
        } else if (name === "pomodoro") {
            root.pomodoroMenuOpen = true;
        } else if (name === "activities") {
            root.activitiesMenuOpen = true;
            root.activitiesService.refresh();
        } else {
            root.recordOptionsOpen = true;
        }
    }

    // Botón compacto para los controles de música de la tarjeta inferior.
    component HeroMediaButton: Item {
        id: btn

        property string icon: ""
        property string label: ""
        property bool filled: false
        property bool available: true

        signal clicked()

        readonly property bool touchUi: HandheldMode.enabled
        width: btn.touchUi ? (filled ? 44 : 40) : (filled ? 30 : 24)
        height: width
        activeFocusOnTab: btn.available

        Accessible.role: Accessible.Button
        Accessible.name: btn.label.length > 0 ? btn.label : btn.icon
        Accessible.description: btn.label
        Accessible.focusable: true
        Accessible.onPressAction: btn.clicked()

        Keys.onPressed: function(event) {
            if (!btn.available)
                return;
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat)
                    btn.clicked();
                event.accepted = true;
            }
        }

        StyledSurface {
            anchors.fill: parent
            radius: width / 2
            variant: btn.filled
                ? (hover.hovered && btn.available ? "primaryFocus" : "primary")
                : (hover.hovered && btn.available ? "focus" : "chip")
            showBorder: false
            visible: btn.filled || (hover.hovered && btn.available)
            opacity: btn.available ? 1 : 0.35
        }

        IconImage {
            anchors.centerIn: parent
            implicitSize: btn.touchUi
                ? (btn.filled ? 20 : 18) : (btn.filled ? 15 : 13)
            source: IconResolver.firstOf([btn.icon])
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: btn.filled
                    ? Theme.surfaceItemColor("primary")
                    : Theme.iconTint
            }
        }

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: hover
            cursorShape: btn.available
                ? Qt.PointingHandCursor : Qt.ArrowCursor
        }

        MouseArea {
            anchors.fill: parent
            enabled: btn.available
            onClicked: {
                btn.forceActiveFocus();
                btn.clicked();
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 1
            border.color: Theme.m3Primary
            visible: btn.activeFocus
            z: 10
        }
    }

    // Panel flotante pegado a su disparador (el Item que lo contiene). Con
    // `above` se abre hacia arriba, para los disparadores del borde de abajo.
    // El alto se limita al hueco visible del panel y el contenido se
    // desplaza con rueda o arrastre (sin anidar un Flickable).
    component FloatingMenu: Item {
        id: menu

        property bool open: false
        property bool above: false
        default property alias content: holder.data
        // Contenido perezoso: los menús cerrados no instancian sus listas,
        // interruptores ni repetidores; se crean al abrirse y se conservan
        // durante el fundido de cierre.
        property Component sourceComponent

        readonly property real gap: 6
        // El alto del contenido sale de la geometría del Loader con su
        // implicitHeight como respaldo: así la raíz cargada conserva su altura
        // real (incluidas las formas que crecen al desplegarse, como la
        // contraseña WiFi o la red manual).
        readonly property real contentHeight: Math.max(
            holder.childrenRect.height, menuLoader.implicitHeight)
        readonly property real desiredHeight: menu.contentHeight + 16
        readonly property real maxScroll: Math.max(0,
            menu.contentHeight - (menu.height - 16))
        property bool placedAbove: menu.above
        property real availableSpace: 0
        property real scrollOffset: 0
        property var scrollHost: null
        property bool hostFound: false
        property string accessibleName: "Menú"

        // Sin Accessible.role: este build no expone el enum (antes Accessible.Menu -> warning).
        Accessible.name: menu.accessibleName

        function findScrollHost() {
            let node = menu.parent;
            for (let depth = 0; node && depth < 32; ++depth) {
                if (typeof node.contentY === "number"
                        && typeof node.contentHeight === "number"
                        && typeof node.height === "number")
                    return node;
                node = node.parent;
            }
            return null;
        }

        function updatePlacement() {
            const host = menu.findScrollHost();
            menu.scrollHost = host;
            if (!host) {
                menu.hostFound = false;
                menu.placedAbove = menu.above;
                menu.availableSpace = 0;
                return;
            }
            menu.hostFound = true;
            const origin = host.mapToItem(menu.parent, 0, 0);
            const below = Math.max(0, origin.y + host.height
                - menu.parent.height - menu.gap);
            // origin.y es la esquina superior del host en coordenadas del
            // disparador (negativa si el disparador está por debajo): el
            // hueco por encima es -origin.y menos el hueco del menú.
            const above = Math.max(0, -origin.y - menu.gap);
            // Si abajo no cabe y arriba hay más sitio, se abre hacia arriba.
            menu.placedAbove = menu.above
                || (below < Math.min(menu.desiredHeight, 160)
                    && above > below);
            menu.availableSpace = menu.placedAbove ? above : below;
        }

        function clampScroll() {
            menu.scrollOffset = Math.max(0,
                Math.min(menu.maxScroll, menu.scrollOffset));
        }

        onOpenChanged: {
            menu.scrollOffset = 0;
            if (menu.open)
                menu.updatePlacement();
        }

        onDesiredHeightChanged: {
            if (menu.open) {
                menu.updatePlacement();
                menu.clampScroll();
            }
        }

        onAboveChanged: if (menu.open) menu.updatePlacement()
        onHeightChanged: if (menu.open) menu.clampScroll()
        onContentHeightChanged: if (menu.open) menu.clampScroll()

        Connections {
            target: menu.scrollHost
            ignoreUnknownSignals: true
            function onContentYChanged() { if (menu.open) menu.updatePlacement(); }
            function onHeightChanged() { if (menu.open) menu.updatePlacement(); }
            function onContentHeightChanged() { if (menu.open) menu.updatePlacement(); }
        }

        Connections {
            target: menu.parent
            ignoreUnknownSignals: true
            function onHeightChanged() { if (menu.open) menu.updatePlacement(); }
            function onXChanged() { if (menu.open) menu.updatePlacement(); }
            function onYChanged() { if (menu.open) menu.updatePlacement(); }
        }

        z: 30
        visible: opacity > 0
        enabled: menu.open
        opacity: menu.open ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: Theme.dur; easing.type: Easing.OutQuart }
        }

        // Fundido puro, sin escala ni deslizamiento desde el disparador.
        y: menu.placedAbove ? -menu.height - 6 : parent.height + 6
        // Alto limitado al hueco real (sin mínimo forzado que desborde el
        // host); si el contenido no cabe, se desplaza con rueda o arrastre.
        height: menu.availableSpace > 0
            ? Math.min(menu.desiredHeight, menu.availableSpace)
            : (menu.hostFound ? 0 : menu.desiredHeight)
        clip: true

        StyledSurface {
            anchors.fill: parent
            radius: Theme.radius + 4
            variant: "popup"
            showBorder: true
            borderWidth: 1
            borderColor: Theme.m3Outline
        }

        // Se traga los clics para que no lleguen a lo que hay debajo.
        MouseArea {
            anchors.fill: parent
        }

        // Arrastre vertical táctil/ratón y rueda del menú cuando su
        // contenido supera el alto disponible.
        DragHandler {
            id: menuDrag
            target: null
            enabled: menu.maxScroll > 0
            xAxis.enabled: false
            yAxis.enabled: true
            property real startOffset: 0

            onActiveChanged: {
                if (active)
                    menuDrag.startOffset = menu.scrollOffset;
            }

            onTranslationChanged: {
                if (!active)
                    return;
                const next = menuDrag.startOffset - translation.y;
                menu.scrollOffset = Math.max(0,
                    Math.min(menu.maxScroll, next));
            }
        }

        WheelHandler {
            id: menuWheel
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                if (menu.maxScroll <= 0) {
                    event.accepted = false;
                    return;
                }
                const delta = event.angleDelta.y !== 0
                    ? -event.angleDelta.y / 120
                    : -event.pixelDelta.y / 40;
                menu.scrollOffset = Math.max(0,
                    Math.min(menu.maxScroll, menu.scrollOffset + delta * 32));
                event.accepted = true;
            }
        }

        Item {
            id: holder
            x: 8
            y: 8 - menu.scrollOffset
            width: menu.width - 16
            // Por encima del MouseArea que se traga los clics del fondo.
            z: 1

            Loader {
                id: menuLoader
                width: parent.width
                // No se fija height en el Loader: al ser explícito, el Loader
                // toma el control de la altura de la raíz cargada y la fuerza
                // a 0 antes de evaluar sus bindings, recortando el menú. Sin
                // height, el Loader adopta el tamaño intrínseco del contenido
                // y sigue sus cambios (formularios que se despliegan, listas
                // que se actualizan).
                active: menu.open || menu.visible
                sourceComponent: menu.sourceComponent
            }
        }

        // Barra de posición discreta cuando hay contenido desplazable.
        StyledSurface {
            visible: menu.maxScroll > 0
            anchors.right: parent.right
            anchors.rightMargin: 3
            z: 2
            width: 3
            readonly property real trackHeight: Math.max(1, menu.height - 16)
            height: Math.max(20, trackHeight * trackHeight
                / Math.max(1, menu.contentHeight))
            y: 8 + (trackHeight - height)
                * (menu.scrollOffset / Math.max(1, menu.maxScroll))
            radius: 2
            variant: "focus"
            showBorder: false
        }
    }

    // ── Contenido ─────────────────────────────────────────────────────
    // Héroe (perfil, reloj y grabación) a la izquierda; a la derecha los
    // sliders y la rejilla de tiles. Todo reparte el alto libre del submenú.
    Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.height
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        clip: true

        Item {
            id: content
            width: scroll.width
            // El mínimo evita que las tiles se aplasten si el submenú sale
            // muy corto; en touch el héroe crece y necesita más alto antes
            // de solaparse con la grabación.
            height: Math.max(scroll.height, HandheldMode.enabled ? 624 : 512) + (root.steamosAvailable ? (HandheldMode.enabled ? 104 : 72) : 0)

            // Clic en un hueco: cierra el desplegable abierto.
            MouseArea {
                anchors.fill: parent
                z: -1
                enabled: root.anyMenuOpen
                onClicked: root.closeMenus()
            }

            // Cierre exterior pasivo: observa la pulsación sin bloquear los
            // menús flotantes (que viven dentro de sus tarjetas) ni robar el
            // clic al control pulsado. Si el toque cae fuera de todos los
            // menús abiertos, los cierra. Antes había una capa MouseArea en
            // z 20 que, al ser hermana del RowLayout, tapaba todos los menús
            // anidados dentro de él e impedía pulsar sus opciones.
            PointHandler {
                id: outsideMenuPress
                onActiveChanged: {
                    if (!active || !root.anyMenuOpen)
                        return;
                    if (!root.pointInsideOpenMenu(point.scenePosition.x,
                            point.scenePosition.y))
                        root.closeMenus();
                }
            }

            RowLayout {
                anchors.fill: parent
                spacing: 12

                // ── Héroe ─────────────────────────────────────────────
                StyledSurface {
                    id: userCard
                    Layout.fillHeight: true
                    Layout.preferredWidth: Math.max(256, Math.min(300, content.width * 0.37))
                    radius: root.heroRadius
                    variant: "card"
                    showBorder: Theme.recorePalette
                    z: (root.recordOptionsOpen || root.pomodoroMenuOpen) ? 30 : 0

                    // El fondo va en su propio recorte: la imagen lleva un
                    // efecto de capa y, sin recortar, se salía por las
                    // esquinas.
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: root.heroRadius
                        color: "transparent"

                        Image {
                            id: cardBackground
                            anchors.fill: parent
                            anchors.margins: -30
                            source: root.cardBackgroundSource
                            // Decode fijo (sin binding a width/height, que
                            // recargaría al redimensionar): el fondo va
                            // desenfocado bajo un velo, 640x360 sobra incluso
                            // a DPR alto para una tarjeta de ~300 px.
                            sourceSize.width: 640
                            sourceSize.height: 360
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            smooth: true
                            opacity: Theme.heroImageOpacity
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                blurEnabled: true
                                // Más desenfoque que antes: la carátula de
                                // fondo del héroe se lee como color, no como
                                // foto, y el texto de encima destaca.
                                blur: 3.0
                                blurMax: 18
                            }
                            onStatusChanged: {
                                if (status === Image.Error)
                                    root.artFailed(source);
                            }
                        }

                        // El tono y la opacidad del tinte salen del perfil
                        // activo (Theme.heroTintColor/Theme.heroTintOpacity;
                        // ReCore tapa la carátula con su panel para que no
                        // tiña el terminal).
                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(Theme.heroTintColor.r, Theme.heroTintColor.g,
                                Theme.heroTintColor.b, Theme.heroTintOpacity)
                        }

                        Spectrum {
                            id: cardWaves
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: parent.height / 2
                            waveStyle: true
                            // Sin reproducción no se mantiene el timer de
                            // 33 ms ni el sampler: sólo decae hasta apagarse.
                            active: root.active
                                && (root.mediaPlaying || cardWaves.hasActivity)
                            playing: root.albumPlayer
                                ? root.albumPlayer.isPlaying
                                : false
                            // ReCore usa señal -> tinta cálida en la onda aunque
                            // el fondo tenga paleta propia, para no meter teal
                            // ni verdes ajenos al terminal.
                            useWallpaperPalette: Theme.recorePalette
                                ? true : root.wallpaperPaletteActive
                            gradientStart: Theme.recorePalette
                                ? Theme.m3Primary : root.wallpaperGradientStart
                            gradientMid: Theme.recorePalette
                                ? Theme.m3Primary : root.wallpaperGradientMid
                            gradientEnd: Theme.recorePalette
                                ? Theme.m3Secondary : root.wallpaperGradientEnd
                            opacity: 0.72
                        }
                    }

                    // Arriba: perfil compacto, reloj en línea, tarjeta
                    // alternable (calendario / anillos) y frase del día.
                    Column {
                        id: userContent
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.margins: 12
                        anchors.topMargin: 16
                        spacing: 6

                        Item {
                            id: userRow
                            width: parent.width
                            height: 64 + (HandheldMode.enabled ? 10 : 0)

                            Item {
                                id: avatarBox
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 64 + (HandheldMode.enabled ? 10 : 0)
                                height: width

                                // Anillo exterior aparte del recorte: así el
                                // borde y la máscara circular son concéntricos
                                // y el avatar no queda con un aro irregular.
                                // En ReCore/ReCore Paper el avatar es cuadrado
                                // con borde de 1 px line, como ReCord.
                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.recorePalette ? 0 : width / 2
                                    color: Theme.recorePalette
                                        ? "transparent" : Theme.m3OnPrimary
                                    border.width: Theme.recorePalette ? 1 : 0
                                    border.color: Theme.m3Outline
                                    antialiasing: true
                                }

                                ClippingRectangle {
                                    id: avatarClip
                                    anchors.centerIn: parent
                                    width: parent.width - (Theme.recorePalette ? 0 : 4)
                                    height: parent.height - (Theme.recorePalette ? 0 : 4)
                                    radius: Theme.recorePalette ? 0 : width / 2
                                    color: Theme.m3Primary

                                    Image {
                                        id: avatarImage
                                        anchors.fill: parent
                                        source: profile.avatarSource
                                        sourceSize.width: 120
                                        sourceSize.height: 120
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                        visible: profile.avatarSource.length > 0
                                            && status === Image.Ready
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: profile.avatarSource.length === 0
                                            || avatarImage.status !== Image.Ready
                                        text: (profile.userName || "?").charAt(0).toUpperCase()
                                        color: Theme.m3OnPrimary
                                        font.family: Theme.fontUI
                                        font.pixelSize: 26 + (HandheldMode.enabled ? 4 : 0)
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }

                            Column {
                                anchors.left: avatarBox.right
                                anchors.leftMargin: 12
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3

                                Text {
                                    id: userName
                                    width: parent.width
                                    text: profile.userName
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 19 + (HandheldMode.enabled ? 2 : 0)
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Row {
                                    id: greetingRow
                                    width: parent.width
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: Theme.m3Primary
                                    }

                                    Text {
                                        id: greetingText
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 12
                                        text: Greeting.greeting(clock.date.getHours())
                                        color: Theme.textDim
                                        font.family: Theme.fontJP
                                        font.pixelSize: 15 + (HandheldMode.enabled ? 1 : 0)
                                        elide: Text.ElideRight
                                    }
                                }

                                Text {
                                    id: batterySummary
                                    visible: root.batteryAvailable
                                    width: parent.width
                                    text: root.batterySummaryText()
                                    color: root.batteryPercent <= 20 && !root.batteryPlugged
                                        ? Theme.m3Error : Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Reloj en una sola línea: hora y minutos grandes,
                        // separados, con día, fecha y A.M./P.M. a la derecha.
                        RowLayout {
                            id: clockRow
                            width: parent.width
                            spacing: 8

                            RowLayout {
                                id: clockDigits
                                spacing: 8

                                Text {
                                    id: clockHours
                                    text: root.clockHourText
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 56 + (HandheldMode.enabled ? 4 : 0)
                                    font.weight: Font.Black
                                }

                                Text {
                                    id: clockMinutes
                                    text: root.clockMinuteText
                                    color: Theme.m3Primary
                                    font.family: Theme.fontUI
                                    font.pixelSize: 56 + (HandheldMode.enabled ? 4 : 0)
                                    font.weight: Font.Black
                                }
                            }

                            Item {
                                id: clockMeta
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: clockDigits.implicitHeight
                                implicitHeight: clockDigits.implicitHeight

                                Text {
                                    id: clockWeekday
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.topMargin: 7
                                    text: root.clockLocale.toString(clock.date, "dddd")
                                        .toUpperCase()
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.0
                                    elide: Text.ElideRight
                                }

                                Text {
                                    id: clockDate
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.clockLocale.toString(clock.date, "d MMM yyyy")
                                    color: Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }

                                Text {
                                    id: clockMeridiem
                                    visible: !root.use24h
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 7
                                    text: root.clockLocale.toString(clock.date, "ap")
                                        .toUpperCase()
                                    color: Theme.m3Primary
                                    font.family: Theme.fontUI
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Tarjeta alternable: un clic pasa de la semana del
                        // calendario a los anillos del monitor del sistema.
                        Item {
                            id: heroInsightCard
                            width: parent.width
                            height: 96 + (HandheldMode.enabled ? 12 : 0)

                            // Tarjeta tonal translúcida del Kabuto original
                            // (no es una superficie de perfil).
                            Rectangle {
                                id: insightBackground
                                anchors.fill: parent
                                radius: Theme.radius
                                color: insightHover.hovered
                                    ? Qt.alpha(Theme.chipHover, 0.94)
                                    : Qt.alpha(Theme.chip, 0.86)
                            }

                            // Vista de calendario: semana actual, lunes a domingo.
                            Item {
                                id: calendarView
                                anchors.fill: parent
                                anchors.margins: 12
                                opacity: root.heroCardShowsRings ? 0 : 1
                                visible: opacity > 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }

                                Column {
                                    anchors.fill: parent
                                    spacing: 4

                                    Text {
                                        id: calendarMonth
                                        width: parent.width
                                        text: root.monthTitle
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        id: calendarWeekdays
                                        width: parent.width

                                        Repeater {
                                            model: root.weekDayLabels

                                            delegate: Item {
                                                required property string modelData
                                                width: calendarWeekdays.width / 7
                                                height: 12

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData
                                                    color: Theme.textDim
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                }
                                            }
                                        }
                                    }

                                    Row {
                                        id: calendarWeek
                                        width: parent.width
                                        height: 36

                                        Repeater {
                                            model: root.currentWeekDays

                                            delegate: Item {
                                                required property var modelData
                                                width: calendarWeek.width / 7
                                                height: 36

                                                Rectangle {
                                                    anchors.centerIn: parent
                                                    visible: modelData.isToday
                                                    width: 26
                                                    height: 32
                                                    radius: 9
                                                    color: Theme.m3Primary
                                                }

                                                Text {
                                                    anchors.centerIn: parent
                                                    text: String(modelData.day)
                                                    color: modelData.isToday
                                                        ? Theme.m3OnPrimary
                                                        : Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 12
                                                    font.weight: modelData.isToday
                                                        ? Font.Bold : Font.Medium
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Vista alternativa: anillos de CPU, RAM, GPU, swap,
                            // red y temperatura.
                            Item {
                                id: ringsView
                                anchors.fill: parent
                                anchors.margins: 12
                                opacity: root.heroCardShowsRings ? 1 : 0
                                visible: opacity > 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: root.heroCardShowsRings || ringsView.visible
                                    sourceComponent: Component {
                                Column {
                                    anchors.fill: parent
                                    spacing: 5

                                    Text {
                                        width: parent.width
                                        text: "Monitor del sistema"
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        id: ringsRow
                                        width: parent.width
                                        height: 52

                                        Repeater {
                                            model: root.heroMetrics

                                            delegate: Item {
                                                required property var modelData
                                                width: ringsRow.width
                                                    / root.heroMetrics.length
                                                height: 52

                                                Item {
                                                    id: ringFace
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.top: parent.top
                                                    width: 28
                                                    height: 28

                                                    Shape {
                                                        anchors.fill: parent
                                                        antialiasing: true
                                                        preferredRendererType: Shape.CurveRenderer

                                                        ShapePath {
                                                            strokeWidth: 2.5
                                                            strokeColor: Theme.hairline
                                                            fillColor: "transparent"
                                                            capStyle: ShapePath.RoundCap

                                                            PathAngleArc {
                                                                centerX: ringFace.width / 2
                                                                centerY: ringFace.height / 2
                                                                radiusX: ringFace.width / 2 - 2
                                                                radiusY: ringFace.height / 2 - 2
                                                                startAngle: -90
                                                                sweepAngle: 360
                                                            }
                                                        }

                                                        ShapePath {
                                                            strokeWidth: 2.5
                                                            strokeColor: Theme.m3Primary
                                                            fillColor: "transparent"
                                                            capStyle: Number(modelData.value) > 0
                                                                ? ShapePath.RoundCap
                                                                : ShapePath.FlatCap

                                                            PathAngleArc {
                                                                centerX: ringFace.width / 2
                                                                centerY: ringFace.height / 2
                                                                radiusX: ringFace.width / 2 - 2
                                                                radiusY: ringFace.height / 2 - 2
                                                                startAngle: -90
                                                                sweepAngle: 360 * Math.max(0,
                                                                    Math.min(1,
                                                                        Number(modelData.value) / 100))
                                                            }
                                                        }
                                                    }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: root.metricRingText(modelData)
                                                        color: Theme.text
                                                        font.family: Theme.fontUI
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                    }
                                                }

                                                Text {
                                                    anchors.top: ringFace.bottom
                                                    anchors.topMargin: 3
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    text: modelData.label
                                                    color: Theme.textDim
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: 10
                                                }
                                            }
                                        }
                                    }
                                }
                                    }
                                }
                            }

                            // Puntitos para insinuar que la tarjeta se alterna.
                            Row {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 10
                                spacing: 4

                                Rectangle {
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    color: root.heroCardShowsRings
                                        ? Qt.alpha(Theme.m3OnSurface, 0.25)
                                        : Theme.m3Primary
                                }

                                Rectangle {
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    color: root.heroCardShowsRings
                                        ? Theme.m3Primary
                                        : Qt.alpha(Theme.m3OnSurface, 0.25)
                                }
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: insightHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleHeroCard()
                            }
                        }

                        // Tarjeta alternable: frase del día / música.
                        Item {
                            id: phraseCard
                            width: parent.width
                            height: 124 + (HandheldMode.enabled ? 12 : 0)

                            Rectangle {
                                id: phraseBackground
                                anchors.fill: parent
                                radius: Theme.radius
                                color: phraseHover.hovered
                                    ? Qt.alpha(Theme.chipHover, 0.94)
                                    : Qt.alpha(Theme.chip, 0.86)
                            }

                            // El fondo alterna la tarjeta; se declara antes de
                            // las vistas para que los botones de música
                            // consuman su propio clic.
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.togglePhraseCard()
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: phraseHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            // Vista de frase: cita, serie, temas, personaje y
                            // referencia.
                            Item {
                                id: phraseView
                                anchors.fill: parent
                                anchors.margins: 10
                                opacity: root.phraseCardShowsMusic ? 0 : 1
                                visible: opacity > 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }

                                Column {
                                    anchors.fill: parent
                                    spacing: 2

                                    Text {
                                        width: parent.width
                                        text: "Frase del día"
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                        font.letterSpacing: 0.4
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        id: phraseSeries
                                        width: parent.width
                                        text: root.dailyPhrase.series
                                        color: Theme.m3Primary
                                        font.family: Theme.fontUI
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Item {
                                        id: phraseQuoteSlot
                                        width: parent.width
                                        height: 58

                                        onWidthChanged: root.fitPhraseQuote()
                                        onHeightChanged: root.fitPhraseQuote()
                                        Component.onCompleted: root.fitPhraseQuote()

                                        // Medidor invisible con el mismo
                                        // ancho, fuente y ajuste que la cita:
                                        // sirve para saber si cabe a 14 px.
                                        Text {
                                            id: phraseQuoteMeasure
                                            visible: false
                                            width: parent.width
                                            text: "«" + root.dailyPhrase.quote + "»"
                                            font.family: Theme.fontUI
                                            font.weight: Font.Medium
                                            font.pixelSize: root.phraseQuoteDefaultSize
                                            lineHeight: 1.0
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 4
                                            elide: Text.ElideRight
                                            onTextChanged: root.fitPhraseQuote()
                                        }

                                        Text {
                                            id: phraseQuote
                                            anchors.fill: parent
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            text: "«" + root.dailyPhrase.quote + "»"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: root.phraseQuotePixelSize
                                            font.weight: Font.Medium
                                            lineHeight: 1.0
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 4
                                            elide: Text.ElideRight
                                            clip: true
                                        }
                                    }

                                    Text {
                                        id: phraseCharacter
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: "— " + root.dailyPhrase.character
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // Vista alternativa: información y controles de la
                            // música que está sonando.
                            Item {
                                id: musicView
                                anchors.fill: parent
                                anchors.margins: 10
                                opacity: root.phraseCardShowsMusic ? 1 : 0
                                visible: opacity > 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }

                                Loader {
                                    anchors.fill: parent
                                    active: root.phraseCardShowsMusic || musicView.visible
                                    sourceComponent: Component {
                                Column {
                                    anchors.fill: parent
                                    spacing: 6

                                    RowLayout {
                                        width: parent.width - 18
                                        height: 12
                                        spacing: 6

                                        Text {
                                            text: "Música"
                                            color: Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            font.letterSpacing: 0.4
                                        }

                                        Item {
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: root.mediaTimeText
                                            color: Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: 10
                                            visible: text.length > 0
                                        }
                                    }

                                    Row {
                                        width: parent.width
                                        height: 44
                                        spacing: 10

                                        ClippingRectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 44
                                            height: 44
                                            radius: 11
                                            color: Theme.chip

                                            Image {
                                                id: mediaCoverImage
                                                anchors.fill: parent
                                                source: root.mediaCover
                                                // Fijo para la caja de 44 px:
                                                // 132 px cubre DPR 3 sin
                                                // recargar al redimensionar.
                                                sourceSize.width: 132
                                                sourceSize.height: 132
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                smooth: true
                                                visible: root.mediaCover.length > 0
                                                    && status === Image.Ready
                                                onStatusChanged: {
                                                    if (status === Image.Error)
                                                        root.artFailed(source);
                                                }
                                            }

                                            LineIcon {
                                                anchors.centerIn: parent
                                                visible: !mediaCoverImage.visible
                                                name: "music"
                                                size: 18
                                                color: Theme.iconTintMuted
                                            }
                                        }

                                        Column {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - 54
                                            spacing: 0

                                            Text {
                                                id: mediaTitleText
                                                width: parent.width
                                                text: root.mediaTitle
                                                color: Theme.text
                                                font.family: Theme.fontUI
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                id: mediaArtistText
                                                width: parent.width
                                                text: root.mediaArtist
                                                color: Theme.textDim
                                                font.family: Theme.fontUI
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                id: mediaAlbumText
                                                width: parent.width
                                                visible: root.mediaAlbum.length > 0
                                                text: root.mediaAlbum
                                                color: Theme.textDim
                                                font.family: Theme.fontUI
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    Item {
                                        width: parent.width
                                        height: 34

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 16

                                            HeroMediaButton {
                                                icon: "media-skip-backward-symbolic"
                                                label: "Anterior"
                                                available: root.mediaCanPrev
                                                onClicked: if (root.albumPlayer)
                                                    root.albumPlayer.previous()
                                            }

                                            HeroMediaButton {
                                                icon: root.mediaPlaying
                                                    ? "media-playback-pause-symbolic"
                                                    : "media-playback-start-symbolic"
                                                label: root.mediaPlaying
                                                    ? "Pausar" : "Reproducir"
                                                filled: true
                                                available: root.mediaHasPlayer
                                                    && root.albumPlayer
                                                    ? root.albumPlayer.canTogglePlaying
                                                    : false
                                                onClicked: if (root.albumPlayer)
                                                    root.albumPlayer.togglePlaying()
                                            }

                                            HeroMediaButton {
                                                icon: "media-skip-forward-symbolic"
                                                label: "Siguiente"
                                                available: root.mediaCanNext
                                                onClicked: if (root.albumPlayer)
                                                    root.albumPlayer.next()
                                            }
                                        }
                                    }
                                }
                                    }
                                }
                            }

                            // Puntitos para insinuar que la tarjeta se alterna.
                            Row {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 10
                                spacing: 4

                                Rectangle {
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    color: root.phraseCardShowsMusic
                                        ? Qt.alpha(Theme.m3OnSurface, 0.25)
                                        : Theme.m3Primary
                                }

                                Rectangle {
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    color: root.phraseCardShowsMusic
                                        ? Theme.m3Primary
                                        : Qt.alpha(Theme.m3OnSurface, 0.25)
                                }
                            }
                        }
                    }

                    // Abajo a la derecha: control discreto de grabación
                    // (icono para grabar/detener y flecha para las opciones).
                    // Su menú sale hacia arriba y puede sobresalir a la
                    // derecha del héroe.
                    Item {
                        id: recordWrap
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 12
                        height: 36

                        PomodoroCard {
                            id: pomodoroCard
                            anchors {
                                left: parent.left
                                bottom: parent.bottom
                            }
                            menuOpen: root.pomodoroMenuOpen
                            onMenuRequested: root.toggleMenu("pomodoro")
                        }

                        Rectangle {
                            id: recordPill
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            width: 52
                            height: 30
                            radius: 15
                            enabled: root.recordAvailable
                            opacity: root.recordAvailable ? 1 : 0.5
                            // La grabación conserva su tinta de error; el
                            // resto usa los tonos chip/chipHover originales.
                            color: root.recording
                                ? Theme.m3ErrorContainer
                                : (recordHover.hovered
                                    ? Theme.chipHover : Theme.chip)

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: recordHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            IconImage {
                                id: recordIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 9
                                anchors.verticalCenter: parent.verticalCenter
                                implicitSize: 14
                                source: IconResolver.firstOf([
                                    "media-record", "record"
                                ])
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: root.recording
                                        ? Theme.m3Error
                                        : Theme.iconTint
                                }
                            }

                            IconImage {
                                id: recordChevron
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                implicitSize: 11
                                source: root.chevronIcon
                                rotation: root.recordOptionsOpen ? 180 : 0
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.iconTintMuted
                                }

                                Behavior on rotation {
                                    NumberAnimation {
                                        duration: Theme.durFast
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            // El icono inicia o detiene la grabación.
                            MouseArea {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.right: parent.right
                                anchors.rightMargin: 26
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleRecording()
                            }

                            // La flecha despliega las opciones; queda por
                            // encima del área del icono.
                            MouseArea {
                                anchors.fill: recordChevron
                                anchors.margins: -8
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleMenu("record")
                            }
                        }

                        FloatingMenu {
                            id: recordMenu
                            open: root.recordOptionsOpen
                            above: true
                            // En pantallas muy estrechas no pasa del ancho
                            // útil del panel; el contenido se trunca con elide.
                            width: Math.min(300, Math.max(180,
                                root.width - 16))
                            accessibleName: "Opciones de grabación"

                            sourceComponent: Component {
                            Column {
                                width: parent.width
                                height: implicitHeight
                                spacing: 8

                                Text {
                                    width: parent.width
                                    text: "Opciones de grabación"
                                    color: Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                // Sin GPU Screen Recorder el bloque se atenúa y no responde.
                                Item {
                                    width: parent.width
                                    height: recordOptionRows.implicitHeight

                                    opacity: root.recordAvailable ? 1 : 0.5

                                    Column {
                                        id: recordOptionRows
                                        width: parent.width
                                        spacing: 8

                                        Text {
                                            width: parent.width
                                            text: "Resolución"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        SegmentedChoice {
                                            width: parent.width
                                            options: [
                                                { key: "native", label: "Nativa" },
                                                { key: "1080p", label: "1080p" },
                                                { key: "720p", label: "720p" }
                                            ]
                                            value: root.recordOptions.resolution
                                            onPicked: (key) => root.setRecordOption("resolution", key)
                                        }

                                        Text {
                                            width: parent.width
                                            text: "Fotogramas por segundo"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }

                                        SegmentedChoice {
                                            width: parent.width
                                            options: [
                                                { key: "30", label: "30" },
                                                { key: "60", label: "60" }
                                            ]
                                            value: root.recordOptions.fps
                                            onPicked: (key) => root.setRecordOption("fps", key)
                                        }

                                        ToggleRow {
                                            width: parent.width
                                            label: "Capturar el cursor"
                                            value: root.recordOptions.cursor === "yes"
                                            onToggled: root.setRecordOption("cursor",
                                                root.recordOptions.cursor === "yes" ? "no" : "yes")
                                        }

                                        Text {
                                            width: parent.width
                                            text: "Códec"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        SegmentedChoice {
                                            width: parent.width
                                            options: [
                                                { key: "h264", label: "H.264" },
                                                { key: "hevc", label: "HEVC" },
                                                { key: "vp9", label: "VP9" },
                                                { key: "av1", label: "AV1" }
                                            ]
                                            value: root.recordOptions.codec
                                            onPicked: (key) => root.setRecordOption("codec", key)
                                        }

                                        Text {
                                            width: parent.width
                                            text: "Audio"
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }

                                        SegmentedChoice {
                                            width: parent.width
                                            options: [
                                                { key: "system", label: "Sistema" },
                                                { key: "microphone", label: "Micrófono" },
                                                { key: "none", label: "Sin audio" }
                                            ]
                                            value: root.recordOptions.audio
                                            onPicked: (key) => root.setRecordOption("audio", key)
                                        }
                                    }

                                    // Se traga los clics cuando no hay grabador: sin él las
                                    // opciones se ven, pero no hacen nada.
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: !root.recordAvailable
                                        cursorShape: Qt.ArrowCursor
                                    }
                                }
                            }
                            }
                        }
                    }
                }

                // ── Derecha: sliders y rejilla ────────────────────────
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    Column {
                        id: slidersColumn
                        Layout.fillWidth: true
                        spacing: 8
                        z: (root.showSinks || root.showSources) ? 30 : 0

                        // Volumen
                        Item {
                            width: parent.width
                            height: volumeSlider.implicitHeight
                            z: root.showSinks ? 30 : 0

                            QuickSlider {
                                id: volumeSlider
                                width: parent.width
                                label: "Volumen"
                                value: root.sinkVolume
                                maximum: 1.5
                                normalMaximum: 1
                                protectionEnabled: root.earBangProtection
                                maxJump: root.maxVolumeJump
                                lineIconName: BarIcons.volumeLineName(
                                    root.sinkMuted, root.sinkVolume, false)
                                iconSource: IconResolver.firstOf(BarIcons.volumeNames(
                                    root.sinkMuted, root.sinkVolume, false))
                                expandable: true
                                expanded: root.showSinks
                                chevronSource: root.chevronIcon
                                onToggled: root.toggleMenu("sinks")
                                onMoved: (value) => {
                                    if (root.sink && root.sink.audio)
                                        root.sink.audio.volume = value;
                                }
                                onIconActivated: {
                                    if (root.sink && root.sink.audio)
                                        root.sink.audio.muted = !root.sink.audio.muted;
                                }
                            }

                            FloatingMenu {
                                id: sinksMenu
                                open: root.showSinks
                                width: parent.width
                                accessibleName: "Dispositivos de salida"

                                sourceComponent: Component {
                                AudioDeviceMenu {
                                    width: parent.width
                                    devices: root.sinkNodes
                                    streams: root.outputAppStreams
                                    protectionEnabled: root.earBangProtection
                                    maxJump: root.maxVolumeJump
                                    defaultName: root.sink ? root.sink.name : ""
                                    checkSource: root.checkIcon
                                    onSelected: (node) => {
                                        Pipewire.preferredDefaultAudioSink = node;
                                        root.showSinks = false;
                                    }
                                }
                                }
                            }
                        }

                        // Micrófono
                        Item {
                            width: parent.width
                            visible: root.hasMicrophone
                            height: visible ? micSlider.implicitHeight : 0
                            z: root.showSources ? 30 : 0

                            QuickSlider {
                                id: micSlider
                                width: parent.width
                                label: "Micrófono"
                                value: root.source && root.source.audio
                                    ? root.source.audio.volume : 0
                                maximum: 1
                                normalMaximum: 1
                                lineIconName: BarIcons.volumeLineName(
                                    root.source && root.source.audio
                                        ? root.source.audio.muted : false,
                                    root.source && root.source.audio
                                        ? root.source.audio.volume : 0,
                                    true)
                                iconSource: IconResolver.firstOf(BarIcons.volumeNames(
                                    root.source && root.source.audio
                                        ? root.source.audio.muted : false,
                                    root.source && root.source.audio
                                        ? root.source.audio.volume : 0,
                                    true))
                                expandable: true
                                expanded: root.showSources
                                chevronSource: root.chevronIcon
                                onToggled: root.toggleMenu("sources")
                                onMoved: (value) => {
                                    if (root.source && root.source.audio)
                                        root.source.audio.volume = value;
                                }
                                onIconActivated: {
                                    if (root.source && root.source.audio)
                                        root.source.audio.muted = !root.source.audio.muted;
                                }
                            }

                            FloatingMenu {
                                id: sourcesMenu
                                open: root.showSources
                                width: parent.width
                                accessibleName: "Dispositivos de entrada"

                                sourceComponent: Component {
                                AudioDeviceMenu {
                                    width: parent.width
                                    devices: root.sourceNodes
                                    streams: root.inputAppStreams
                                    protectionEnabled: root.earBangProtection
                                    maxJump: root.maxVolumeJump
                                    defaultName: root.source ? root.source.name : ""
                                    checkSource: root.checkIcon
                                    onSelected: (node) => {
                                        Pipewire.preferredDefaultAudioSource = node;
                                        root.showSources = false;
                                    }
                                }
                                }
                            }
                        }

                        // Brillo
                        QuickSlider {
                            id: brightnessSlider
                            width: parent.width
                            label: "Brillo"
                            available: root.brightnessAvailable
                            unavailableText: "No disponible"
                            value: root.brightnessPercent
                            maximum: 100
                            normalMaximum: 100
                            lineIconName: "brightness"
                            iconSource: IconResolver.firstOf([
                                "display-brightness-symbolic", "display-brightness",
                                "brightness", "video-display",
                                "preferences-desktop-display"
                            ])
                            onMoved: (value) => {
                                // Optimista: el asa ya está donde el puntero, así que
                                // al soltar no tiene que saltar a la lectura vieja.
                                root.brightnessPercent = value;
                                root.brightnessPending = value;
                                brightnessDebounce.restart();
                            }
                        }

                        // Protección auditiva («ear-bang»): persistida en
                        // quick-settings.json; limita subidas bruscas de
                        // volumen en el altavoz y en las aplicaciones.
                        CompactToggle {
                            width: parent.width
                            height: HandheldMode.enabled ? 48 : 36
                            label: "Protección auditiva"
                            value: root.earBangProtection
                            onToggled: root.toggleEarBangProtection()
                        }
                    }

                    // Tres filas de cuatro columnas que se reparten todo el
                    // alto que dejan los sliders. Bluetooth y Red ocupan dos
                    // columnas cada una.
                    GridLayout {
                        id: tilesGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 4
                        columnSpacing: 8
                        rowSpacing: 8
                        uniformCellWidths: true
                        uniformCellHeights: true

                        // Bluetooth: el menú sale justo debajo.
                        Item {
                            id: bluetoothTile
                            Layout.columnSpan: 2
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            z: root.bluetoothMenuOpen ? 30 : 0

                            QuickTile {
                                anchors.fill: parent
                                available: root.hasBluetooth
                                lineIconName: "bluetooth"
                                iconSource: IconResolver.firstOf([
                                    "bluetooth-active", "bluetooth"
                                ])
                                title: "Bluetooth"
                                subtitle: root.bluetoothSubtitle()
                                subtitleIconSource: root.bluetoothDeviceIcon()
                                active: root.bluetoothOn
                                expandable: true
                                expanded: root.bluetoothMenuOpen
                                chevronSource: root.chevronIcon
                                onToggled: root.toggleMenu("bluetooth")
                                onActivated: root.toggleBluetooth()
                            }

                            FloatingMenu {
                                id: bluetoothMenu
                                open: root.bluetoothMenuOpen
                                width: parent.width
                                accessibleName: "Dispositivos Bluetooth"

                                sourceComponent: Component {
                                BluetoothDeviceMenu {
                                    width: parent.width
                                    devices: root.bluetoothDevices
                                    discovering: root.bluetoothDiscovering
                                    checkSource: root.checkIcon
                                    onScanRequested: root.scanBluetooth()
                                    onActivated: (device) => root.toggleBluetoothDevice(device)
                                    onForgetRequested: (device) => root.forgetBluetoothDevice(device)
                                    onPairRequested: (device) => root.pairBluetoothDevice(device)
                                }
                                }
                            }
                        }

                        // Red: con WiFi abre las redes; sin WiFi, enciende y
                        // apaga la conexión por cable.
                        Item {
                            id: networkTile
                            Layout.columnSpan: 2
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            z: root.networkMenuOpen ? 30 : 0

                            QuickTile {
                                anchors.fill: parent
                                available: root.hasWifi || root.hasWired
                                lineIconName: root.hasWifi
                                    ? (root.wifiOn ? "wifi" : "wifi-off")
                                    : "wired"
                                iconSource: root.networkIcon()
                                title: root.networkTitle()
                                subtitle: root.networkSubtitle()
                                active: root.networkActive()
                                expandable: root.hasWifi
                                expanded: root.networkMenuOpen
                                chevronSource: root.chevronIcon
                                onToggled: root.toggleMenu("network")
                                onActivated: root.toggleNetworkTile()
                            }

                            FloatingMenu {
                                id: networkMenu
                                open: root.networkMenuOpen
                                width: parent.width
                                accessibleName: "Redes Wi-Fi"

                                sourceComponent: Component {
                                WifiNetworkMenu {
                                    width: parent.width
                                    networks: root.wifiNetworks
                                    checkSource: root.checkIcon
                                    onActivated: (network) => root.toggleNetwork(network)
                                    onPskSubmitted: (network, password) => root.connectWifiNetwork(network, password)
                                    onForgetRequested: (network) => root.forgetWifiNetwork(network)
                                    onManualRequested: (ssid, password) => root.connectWifiManual(ssid, password)
                                }
                                }
                            }
                        }

                        // Actividades de KDE: muestra la actual y abre la lista
                        // con selección, Anterior/Siguiente y ajustes.
                        Item {
                            id: activitiesTile
                            Layout.columnSpan: 2
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            z: root.activitiesMenuOpen ? 30 : 0

                            QuickTile {
                                anchors.fill: parent
                                available: root.activitiesService.available
                                lineIconName: "workspaces"
                                iconSource: IconResolver.firstOf([
                                    "activities", "preferences-system-windows",
                                    "view-grid"
                                ])
                                title: "Actividades"
                                subtitle: root.activitiesService.currentName
                                expandable: true
                                expanded: root.activitiesMenuOpen
                                chevronSource: root.chevronIcon
                                onToggled: root.toggleMenu("activities")
                                onActivated: root.toggleMenu("activities")
                            }

                            FloatingMenu {
                                id: activitiesMenu
                                open: root.activitiesMenuOpen
                                width: parent.width
                                accessibleName: "Actividades"

                                sourceComponent: Component {
                                Column {
                                    width: parent.width
                                    height: implicitHeight
                                    spacing: 4

                                    Item {
                                        width: parent.width
                                        height: HandheldMode.enabled ? 40 : 32

                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Actividades"
                                            color: Theme.textDim
                                            font.family: Theme.fontUI
                                            font.pixelSize: HandheldMode.enabled ? 12 : 11
                                        }
                                    }

                                    Repeater {
                                        model: root.activitiesService.activities

                                        delegate: StyledSurface {
                                            id: activityRow

                                            required property var modelData
                                            readonly property bool selected:
                                                root.activitiesService.current.length > 0
                                                && String(modelData.id)
                                                    === root.activitiesService.current

                                            width: parent.width
                                            height: 44 + (HandheldMode.enabled ? 14 : 0)
                                            radius: Theme.radius
                                            variant: activityHover.hovered
                                                ? "focus" : "chip"
                                            showBorder: false

                                            HoverHandler {
                                                id: activityHover
                                                enabled: !HandheldMode.enabled
                                                cursorShape: Qt.PointingHandCursor
                                            }

                                            Text {
                                                anchors.left: parent.left
                                                anchors.leftMargin: 10
                                                anchors.right: activityCheck.left
                                                anchors.rightMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: String(activityRow.modelData.name
                                                    || activityRow.modelData.id)
                                                color: activityRow.selected
                                                    ? Theme.m3Primary : Theme.text
                                                font.family: Theme.fontUI
                                                font.pixelSize: HandheldMode.enabled ? 13 : 12
                                                font.weight: activityRow.selected
                                                    ? Font.DemiBold : Font.Normal
                                                elide: Text.ElideRight
                                            }

                                            LineIcon {
                                                id: activityCheck
                                                visible: activityRow.selected
                                                anchors.right: parent.right
                                                anchors.rightMargin: 10
                                                anchors.verticalCenter: parent.verticalCenter
                                                name: "check"
                                                size: HandheldMode.enabled ? 18 : 16
                                                color: Theme.m3Primary
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.selectActivity(
                                                    activityRow.modelData)
                                            }
                                        }
                                    }

                                    Text {
                                        visible: root.activitiesService.activities.length === 0
                                        width: parent.width
                                        topPadding: 6
                                        bottomPadding: 6
                                        text: root.activitiesService.loaded
                                            ? "No hay actividades"
                                            : "Cargando actividades…"
                                        color: Theme.textDim
                                        font.family: Theme.fontUI
                                        font.pixelSize: HandheldMode.enabled ? 12 : 11
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Row {
                                        id: activitiesNavRow
                                        visible: root.activitiesService.hasMultiple
                                        width: parent.width
                                        spacing: 8

                                        StyledSurface {
                                            id: prevActivityButton
                                            width: (activitiesNavRow.width - 8) / 2
                                            height: 40 + (HandheldMode.enabled ? 10 : 0)
                                            radius: Theme.radius
                                            variant: prevActivityHover.hovered
                                                ? "focus" : "chip"
                                            showBorder: false
                                            enabled: root.activitiesService.available
                                            opacity: enabled ? 1 : 0.5

                                            HoverHandler {
                                                id: prevActivityHover
                                                enabled: !HandheldMode.enabled
                                                cursorShape: Qt.PointingHandCursor
                                            }

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 4

                                                LineIcon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    name: "chevron-left"
                                                    size: HandheldMode.enabled ? 18 : 15
                                                    color: Theme.iconTint
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Anterior"
                                                    color: Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: HandheldMode.enabled ? 13 : 12
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: prevActivityButton.enabled
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.stepActivity(-1)
                                            }
                                        }

                                        StyledSurface {
                                            id: nextActivityButton
                                            width: (activitiesNavRow.width - 8) / 2
                                            height: 40 + (HandheldMode.enabled ? 10 : 0)
                                            radius: Theme.radius
                                            variant: nextActivityHover.hovered
                                                ? "focus" : "chip"
                                            showBorder: false
                                            enabled: root.activitiesService.available
                                            opacity: enabled ? 1 : 0.5

                                            HoverHandler {
                                                id: nextActivityHover
                                                enabled: !HandheldMode.enabled
                                                cursorShape: Qt.PointingHandCursor
                                            }

                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "Siguiente"
                                                    color: Theme.text
                                                    font.family: Theme.fontUI
                                                    font.pixelSize: HandheldMode.enabled ? 13 : 12
                                                    font.weight: Font.DemiBold
                                                }

                                                LineIcon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    name: "chevron-right"
                                                    size: HandheldMode.enabled ? 18 : 15
                                                    color: Theme.iconTint
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: nextActivityButton.enabled
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.stepActivity(1)
                                            }
                                        }
                                    }

                                    StyledSurface {
                                        id: activitiesSettingsButton
                                        visible: root.activitiesService.settingsAvailable
                                        width: parent.width
                                        height: 40 + (HandheldMode.enabled ? 10 : 0)
                                        radius: Theme.radius
                                        variant: settingsActivityHover.hovered
                                            ? "focus" : "chip"
                                        showBorder: false

                                        HoverHandler {
                                            id: settingsActivityHover
                                            enabled: !HandheldMode.enabled
                                            cursorShape: Qt.PointingHandCursor
                                        }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 6

                                            LineIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                name: "settings"
                                                size: HandheldMode.enabled ? 18 : 15
                                                color: Theme.iconTintMuted
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(0, parent.parent.width - x - 12)
                                                text: "Ajustes de actividades"
                                                color: Theme.textDim
                                                font.family: Theme.fontUI
                                                font.pixelSize: HandheldMode.enabled ? 13 : 12
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                                maximumLineCount: 1
                                            }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openActivitiesSettings()
                                        }
                                    }
                                }
                                }
                            }
                        }

                        // Accesos rápidos de KDE en la rejilla.
                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "search"
                            iconSource: IconResolver.firstOf([
                                "system-search", "edit-find", "search"
                            ])
                            title: "KRunner"
                            onActivated: root.openKrunner()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "grid"
                            iconSource: IconResolver.firstOf([
                                "view-grid", "preferences-system-windows"
                            ])
                            title: "Vista general"
                            onActivated: root.openOverview()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "palette"
                            iconSource: IconResolver.firstOf([
                                "preferences-desktop-theme", "applications-graphics"
                            ])
                            title: "Paleta"
                            stateText: StyleCycle.label(ThemeStyle.style)
                            onActivated: root.cycleStyle()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            available: root.powerChoices.length > 0
                            lineIconName: BarIcons.powerProfileLineName(root.powerProfile)
                            iconSource: IconResolver.firstOf(
                                BarIcons.powerProfileNames(root.powerProfile))
                            title: "Energía"
                            stateText: root.powerProfileLabel()
                            active: root.powerProfile === "performance"
                            onActivated: root.cyclePowerProfile()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            available: root.hasWifi || root.hasBluetooth
                            lineIconName: "airplane"
                            iconSource: IconResolver.firstOf([
                                "airplane-mode", "network-offline"
                            ])
                            title: "Modo avión"
                            active: root.airplaneActive
                            onActivated: root.toggleAirplane()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "awake"
                            iconSource: IconResolver.firstOf([
                                "preferences-desktop-screensaver", "video-keep-on"
                            ])
                            title: "Despierto"
                            active: root.keepAwake
                            onActivated: root.toggleKeepAwake()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "nightlight"
                            iconSource: IconResolver.firstOf(BarIcons.nightLightNames())
                            title: "Luz nocturna"
                            stateText: root.nightLightShortState()
                            available: root.nightLightAvailable
                            active: root.nightLightLevel === "soft"
                                || root.nightLightLevel === "medium"
                                || root.nightLightLevel === "strong"
                            onActivated: root.cycleNightLight()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "dnd"
                            iconSource: IconResolver.firstOf([
                                "notification-disabled", "do-not-disturb"
                            ])
                            title: "No molestar"
                            active: root.doNotDisturb
                            onActivated: root.toggleDoNotDisturb()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            iconSource: IconResolver.firstOf([
                                "audio-waveform", "waveform", "audio-x-generic"
                            ])
                            title: "Modo Marea"
                            active: ShellLayout.mareaOn
                            onActivated: ShellLayout.toggleMarea()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "games"
                            iconSource: IconResolver.firstOf([
                                "applications-games", "applications-games"
                            ])
                            title: "Modo Gaming"
                            stateText: GameMode.fullscreen
                                ? "Pantalla completa"
                                : (GameMode.manual ? "Manual" : "")
                            active: GameMode.active
                            onActivated: GameMode.toggleManual()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            visible: root.steamosAvailable
                            lineIconName: "games"
                            iconSource: IconResolver.firstOf([
                                "steam", "applications-games"
                            ])
                            title: "Modo juego"
                            stateText: root.steamosInGameMode ? "En juego" : "SteamOS"
                            active: root.steamosInGameMode
                            onActivated: root.enterSteamGameMode()
                        }

                        QuickMiniTile {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.minimumHeight: 56 + (HandheldMode.enabled ? 16 : 0)
                            lineIconName: "power"
                            iconSource: IconResolver.firstOf([
                                "system-shutdown", "preferences-system-power"
                            ])
                            title: "Sesión"
                            onActivated: root.powerRequested()
                        }
                    }

                    Text {
                        id: statusText
                        Layout.fillWidth: true
                        visible: root.statusMessage.length > 0
                        text: root.statusMessage
                        color: root.statusIsError ? Theme.m3Error : Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
