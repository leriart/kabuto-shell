pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

/*
  Sampler compartido del espectro de audio.

  Varios componentes pueden necesitar el espectro a la vez: el modo compacto
  de Música, las ondas de Ajustes rápidos y el visualizador de fondo. El feed
  se arranca con el primer cliente y se detiene cuando se va el último, así
  ninguno mata el trabajo de otro. El frame se normaliza una sola vez aquí y
  se expone como `spec` (`list<int>` 0..255) para Spectrum y para cada
  VisualizerFeed, sin lectores propios por consumidor.

  Dos vías, según el runtime:
  - Kani con capacidad `raw-levels-stream`: `RawLevelSource` lanza cava una
    vez en memoria (raw 16-bit a stdout, sin FIFO ni JSON). Sin proceso Go,
    sin watcher de archivo y sin latencia de disco.
  - Quickshell C++ (sin la capacidad): el sampler Go `kabuto-spectrumfeed`
    publica `waves.json` y el único `FileView` de aquí lo lee.

  En ambas el contrato público es el mismo: `spec` (bandas 0..255, redondeo
  al par como el sampler Go), `specTs` (segundos con parte fraccionaria del
  último frame), refcount `acquire()`/`release()`, backoff de rearme y la
  parada en Modo Gaming. `spec` es `property list<int>` y nunca
  `property var`: con `var` la QVariantList de JsonAdapter reventaba al
  convertirse a JavaScript en cada recarga (Quickshell 0.3.2).
*/
Item {
    id: root

    visible: false

    property int clients: 0
    // Backoff si el feed muere al instante (1 s → 30 s), como el monitor
    // de recursos: evita relanzar un proceso fallido decenas de veces.
    property int retryDelay: 1000
    property real feedStartedAt: 0

    readonly property string cacheHome: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.cache";
    }
    readonly property string dataDir: root.cacheHome + "/kabuto"

    // Kani expone el sampler en memoria; Quickshell C++ no. Sin la capacidad
    // el tipo ni se instancia (Loader perezoso), así que el C++ nunca lo ve.
    readonly property bool inMemoryFeed: Quickshell.hasVersion(0, 3, ["raw-levels-stream"])

    // Bandas del último frame, 0..255 como el protocolo de waves.json.
    property list<int> spec: []
    // Marca (s) del último frame recibido, para detectar frames nuevos.
    property real specTs: 0

    // --- Vía C++: único watcher de waves.json -----------------------------
    // Sólo lee, nunca arranca procesos. El sampler publica el archivo en
    // $XDG_RUNTIME_DIR/kabuto (tmpfs de sesión) cuando puede, con fallback al
    // datadir; misma resolución que runtimeWavesPath() del backend.
    readonly property string wavesPath: {
        const rt = Quickshell.env("XDG_RUNTIME_DIR");
        return (rt && rt.length > 0)
            ? rt + "/kabuto/waves.json"
            : root.dataDir + "/waves.json";
    }
    FileView {
        id: waves
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.wavesPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadedChanged: {
            if (loaded && !root.inMemoryFeed) {
                root.spec = wavesAdapter.spec;
                root.specTs = wavesAdapter.ts;
            }
        }

        JsonAdapter {
            id: wavesAdapter
            property real ts: 0
            property list<int> spec: []
            onSpecChanged: if (!root.inMemoryFeed) root.spec = wavesAdapter.spec
            onTsChanged: if (!root.inMemoryFeed) root.specTs = wavesAdapter.ts
        }
    }

    // --- Vía Kani: cava en memoria ----------------------------------------
    // Loader perezoso: sin la capacidad el componente nunca se carga, así
    // Quickshell C++ jamás intenta resolver el tipo. Los niveles 0..1 del
    // parser (misma normalización que el Go) se mapean a 0..255 con redondeo
    // al par, igual que `normalizeInts`.
    // Por URL, nunca por Component inline: el Loader inactivo no parsea el
    // archivo, así Quickshell C++ jamás intenta resolver RawLevelSource.
    Loader {
        id: memLoader
        active: root.inMemoryFeed
        source: "SpectrumFeedMem.qml"
        onLoaded: {
            if (item) {
                item.frameReady.connect(root.onMemFrame);
                item.frameExited.connect(root.onMemFeedExited);
            }
        }
    }

    function memFeedRunning() {
        const item = memLoader.item;
        return item ? item.running : false;
    }

    function onMemFrame() {
        const item = memLoader.item;
        if (!item)
            return;
        root.spec = item.levels255;
        root.specTs = item.ts;
    }

    function startFeed() {
        root.feedStartedAt = Date.now();
        if (root.inMemoryFeed) {
            const item = memLoader.item;
            if (item)
                item.start();
            else
                memLoader.active = true;
        } else {
            feed.running = true;
        }
    }

    function feedIsRunning() {
        return root.inMemoryFeed ? root.memFeedRunning() : feed.running;
    }

    function acquire() {
        root.clients += 1;
        if (root.clients === 1 && !root.feedIsRunning() && !GameMode.active) {
            // En la vía C++: si una parada anterior (<datadir>/spectrumfeed.pid
            // vía `kabuto-spectrumfeed stop`) sigue en marcha, esperar a que
            // termine evita lanzar un sampler que moriría recién nacido; el
            // timer de rearme lo arranca en cuanto stopProcess salga.
            if (!root.inMemoryFeed && stopProcess.running)
                rearmTimer.restart();
            else
                root.startFeed();
        }
    }

    // Modo Gaming: el feed se detiene aunque haya clientes y vuelve solo
    // al salir si alguien lo sigue necesitando.
    Connections {
        target: GameMode
        function onActiveChanged() {
            if (GameMode.active) {
                if (root.inMemoryFeed) {
                    const item = memLoader.item;
                    if (item)
                        item.stop();
                } else if (!stopProcess.running) {
                    stopProcess.running = true;
                }
            } else if (root.clients > 0 && !root.feedIsRunning()) {
                rearmTimer.restart();
            }
        }
    }

    function release() {
        if (root.clients <= 0)
            return;
        root.clients -= 1;
        if (root.clients === 0) {
            if (root.inMemoryFeed) {
                const item = memLoader.item;
                if (item)
                    item.stop();
            } else if (!stopProcess.running) {
                rearmTimer.interval = 80;
                stopProcess.running = true;
            }
        }
    }

    // Si el feed muere mientras hay clientes (por ejemplo al cruzarse la
    // parada de una recarga de la shell con el proceso nuevo), se relanza
    // solo: así los visualizadores no se congelan, con espera creciente si
    // falla una y otra vez al arrancar.
    function onFeedExited() {
        // Un arranque fallido puede no emitir running=true: sin marca
        // propia, feedStartedAt quedaría vieja y el backoff no crecería.
        const lived = root.feedStartedAt > 0
            ? Date.now() - root.feedStartedAt : 0;
        root.feedStartedAt = 0;
        if (root.clients > 0 && !GameMode.active && !rearmTimer.running) {
            if (!root.inMemoryFeed && stopProcess.running) {
                rearmTimer.interval = 80;
            } else {
                rearmTimer.interval = lived > 30000 ? 1000 : root.retryDelay;
                root.retryDelay = lived > 30000
                    ? 1000
                    : Math.min(root.retryDelay * 2, 30000);
            }
            rearmTimer.restart();
        }
    }

    function onMemFeedExited() {
        root.onFeedExited();
    }

    // Arranca el sampler de cava (vía C++: proceso Go + waves.json).
    Process {
        id: feed
        command: [
            "kabuto-spectrumfeed",
            root.dataDir
        ]

        onRunningChanged: {
            if (running)
                root.feedStartedAt = Date.now();
        }
        onExited: root.onFeedExited()
    }

    // Para el sampler por su pidfile (`stop <datadir>`): el backend verifica
    // que /proc/<pid>/cmdline es este sampler y nunca toca otro datadir ni el
    // flujo `--wave`, sin escanear /proc. La cadencia de 80 ms se conserva:
    // stopProcess.onExited y rearmTimer esperan a que salga antes de
    // relanzar, y stop es rápido (SIGTERM + poll de 50 ms).
    Process {
        id: stopProcess
        command: ["kabuto-spectrumfeed", "stop", root.dataDir]
        onExited: {
            // Si alguien pidió el feed mientras se estaba deteniendo, se
            // vuelve a levantar tras dejar que la parada termine de matar al
            // anterior: el disparo pudo alcanzarlo recién nacido.
            if (root.clients > 0 && !GameMode.active) {
                rearmTimer.interval = 80;
                rearmTimer.restart();
            }
        }
    }

    // Espera a que la parada termine antes de relanzar el sampler pedido
    // durante la parada, y evita bucles si ya había otro sampler vivo.
    Timer {
        id: rearmTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (root.clients > 0 && !GameMode.active && !root.feedIsRunning()) {
                if (!root.inMemoryFeed && stopProcess.running)
                    rearmTimer.restart();
                else
                    root.startFeed();
            }
        }
    }

    Component.onDestruction: {
        if (root.clients > 0) {
            root.clients = 0;
            if (root.inMemoryFeed) {
                const item = memLoader.item;
                if (item)
                    item.stop();
            } else {
                stopProcess.running = true;
            }
        }
    }
}
