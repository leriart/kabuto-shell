import Quickshell
import Quickshell.Io
import QtQuick
import "../../theme"

// Una sola instancia para toda la shell: evita un proceso de muestreo por
// monitor. El backend (kabuto-wm watch-resources) entrega los valores en
// JSON una vez por segundo.
//
// F6 + demanda: sampler y discos duermen sin consumidores visibles y
// siempre se detienen en Modo Gaming. La demanda es un refcount simétrico
// (acquire/release, como SpectrumFeed): cada consumidor visible adquiere
// una vez y libera al ocultarse o destruirse, sin `visible` local que
// ignore ancestros. Al adquirir se refresca de inmediato (primer tick del
// sampler y una pasada de discos); sin consumidores se paran el
// sampler (con backoff cancelado), la sonda de discos y su Timer.
Item {
    id: root
    visible: false

    property int cpu: 0
    property int ram: 0
    property int gpu: 0
    property int swap: 0
    property int network: 0
    property real networkRxBytes: 0
    property real networkTxBytes: 0
    property int temperature: 0
    property int diskUsage: 0
    property real diskTotalSize: 0
    property real diskTotalUsed: 0
    property real diskTotalAvail: 0
    property var disks: []
    property string powerProfile: "balanced"
    // Modelo de CPU una sola vez al arrancar, para la cabecera del panel.
    property string cpuModel: ""

    // Historial para los gráficos del panel: una muestra por segundo con los
    // últimos dos minutos.
    readonly property int historySize: 120
    property var samples: []

    // Medidores apagados desde la barra (por clave: cpu, ram, gpu, ...). Se
    // guardan en disco para que sigan apagados tras reiniciar la shell.
    // ThemeStyle.configDir respeta XDG_CONFIG_HOME con fallback a ~/.config.
    readonly property string metersPath: ThemeStyle.configDir + "/meters.json"
    property var hiddenMeters: []

    // El muestreador es un proceso largo: si muere se relanza con backoff
    // exponencial suave para no entrar en un bucle de procesos si falla.
    property int samplerRetryDelay: 1000
    property real samplerStartedAt: 0

    // Demanda real (refcount): anillos de barra renderizándose, el panel del
    // sistema abierto y los anillos del héroe de Configs rápidas. Cada
    // consumidor visible adquiere una vez (holdingDemand) y libera al
    // ocultarse o destruirse; el servicio duerme sólo con 0, salvo GameMode.
    property int clients: 0
    // Momento de la última muestra de discos; al adquirir se refresca si
    // lleva más de este intervalo sin leer (los datos viejos no valen).
    readonly property int disksRefreshInterval: 15000
    property real disksLastReadAt: 0
    readonly property bool demandActive: root.clients > 0
    readonly property bool samplingActive:
        root.demandActive && !GameMode.active

    function acquire() {
        root.clients += 1;
        if (root.clients === 1)
            root.startSampling();
    }

    function release() {
        if (root.clients <= 0)
            return;
        root.clients -= 1;
        if (root.clients === 0)
            root.stopSampling();
    }

    // Punto de entrada de cada consumidor al aparecer: arranca el sampler
    // (o lo relanza tras GameMode) y refresca los discos si hacen falta.
    function startSampling() {
        if (GameMode.active)
            return;
        samplerRestart.stop();
        if (!sampler.running) {
            root.samplerStartedAt = Date.now();
            sampler.running = true;
        }
        // El Timer lleva la cadencia de discos mientras haya demanda: se
        // (re)arma aquí, no con binding, para poder reiniciarlo al adquirir.
        disksTimer.restart();
        root.refreshDisksIfStale();
    }

    // Último consumidor fuera (o Gaming): nada de procesos ni backoff
    // colgados, haya o no clientes pendientes de liberar.
    function stopSampling() {
        samplerRestart.stop();
        if (sampler.running)
            sampler.running = false;
        if (disksProbe.running)
            disksProbe.running = false;
        disksTimer.stop();
    }

    Component.onDestruction: root.stopSampling()

    // Refresco inmediato al adquirir: si nunca se leyó o pasó el intervalo
    // de 15 s, se lanza la sonda ya (la pasa normal la repite vía Timer).
    function refreshDisksIfStale() {
        if (!root.samplingActive)
            return;
        const stale = root.disksLastReadAt <= 0
            || (Date.now() - root.disksLastReadAt) >= root.disksRefreshInterval;
        if (!stale)
            return;
        if (disksProbe.running)
            return;
        // startSampling() ya (re)armó el Timer de cadencia; aquí sólo se
        // lanza la pasada inmediata si tocaba, sin reiniciarlo de nuevo.
        disksProbe.running = true;
    }

    function clamp(value) {
        return Math.max(0, Math.min(100, Math.round(Number(value) || 0)));
    }

    function formatRate(bytesPerSec) {
        const b = Math.max(0, Number(bytesPerSec) || 0);
        if (b < 1024)
            return Math.round(b) + " B/s";
        if (b < 1024 * 1024) {
            const kb = b / 1024;
            return (kb < 100 ? kb.toFixed(1) : Math.round(kb)) + " KB/s";
        }
        if (b < 1024 * 1024 * 1024)
            return (b / (1024 * 1024)).toFixed(1) + " MB/s";
        return (b / (1024 * 1024 * 1024)).toFixed(2) + " GB/s";
    }

    function formatBytes(bytes) {
        const b = Math.max(0, Number(bytes) || 0);
        if (b < 1024)
            return Math.round(b) + " B";
        if (b < 1024 * 1024)
            return Math.round(b / 1024) + " KB";
        if (b < 1024 * 1024 * 1024)
            return Math.round(b / (1024 * 1024)) + " MB";
        if (b < 1024 * 1024 * 1024 * 1024) {
            const gb = b / (1024 * 1024 * 1024);
            return (gb < 10 ? gb.toFixed(1) : Math.round(gb)) + " GB";
        }
        return (b / (1024 * 1024 * 1024 * 1024)).toFixed(2) + " TB";
    }

    function disksSummaryTip() {
        const list = (root.disks || []).filter(function(d) { return !!d; });
        if (list.length === 0)
            return "Discos " + root.diskUsage + "%";
        // El globo es un resumen: si hay muchos montajes se listan los seis
        // primeros y se avisa del resto (la lista completa vive en el panel).
        const maxTipDisks = 6;
        const lines = [];
        const shown = Math.min(list.length, maxTipDisks);
        for (let i = 0; i < shown; i++) {
            const d = list[i];
            const rawLabel = d.label !== undefined && d.label !== null && String(d.label) !== ""
                ? String(d.label)
                : String(d.mount || "Disco");
            const label = rawLabel.replace(/\s+/g, " ").trim() || "Disco";
            const pct = Math.max(0, Math.min(100, Number(d.percent) || 0));
            lines.push(label + "  " + pct + "% · "
                + root.formatBytes(d.used) + " usados · "
                + root.formatBytes(d.avail) + " libres");
        }
        if (list.length > shown)
            lines.push("… y " + (list.length - shown) + " más");
        return lines.join("\n");
    }

    // "AMD Ryzen 5 5600G with Radeon Graphics" -> "Ryzen 5 5600G".
    function cleanCpuModel(raw) {
        let name = String(raw || "").replace(/\s+/g, " ").trim();
        if (name.length === 0)
            return "";
        name = name.replace(/^(AMD|Intel|ARM|Qualcomm)\s+/i, "");
        name = name.replace(/\s+with\s+.*$/i, "");
        name = name.replace(/\s+Processor$/i, "");
        return name;
    }

    function pushSample(sample) {
        const next = root.samples.concat([sample]);
        root.samples = next.length > root.historySize
            ? next.slice(next.length - root.historySize)
            : next;
    }

    function isHidden(key) {
        return root.hiddenMeters.indexOf(key) >= 0;
    }

    function toggleMeter(key) {
        const next = root.hiddenMeters.slice();
        const index = next.indexOf(key);
        if (index >= 0)
            next.splice(index, 1);
        else
            next.push(key);
        root.saveMeters(next);
    }

    function restoreMeters() {
        root.saveMeters([]);
    }

    // El estado en memoria se actualiza al instante: la interfaz no debe
    // esperar a que el archivo se relea. El archivo solo lo recuerda.
    function saveMeters(meters) {
        root.hiddenMeters = meters;
        metersAdapter.hidden = meters;
        metersFile.writeAdapter();
    }

    // El adaptador carga de forma asíncrona: al terminar se copia lo guardado
    // en memoria, que es lo que consultan los anillos de la barra.
    function adoptStoredMeters() {
        const stored = metersAdapter.hidden;
        const meters = [];
        if (stored) {
            for (let index = 0; index < stored.length; index++)
                meters.push(String(stored[index]));
        }
        root.hiddenMeters = meters;
    }

    FileView {
        id: metersFile
        path: root.metersPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.adoptStoredMeters()

        JsonAdapter {
            id: metersAdapter
            property var hidden: []
        }
    }

    // Nombre comercial del procesador, leído una sola vez vía el backend
    // (kabuto-wm cpu-model devuelve la línea "model name" cruda).
    Process {
        id: cpuModelProc
        running: true
        command: ["kabuto-wm", "cpu-model"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.cpuModel = root.cleanCpuModel(String(text || ""));
            }
        }
    }

    // Crea la carpeta y el archivo con la forma esperada antes de leerlo.
    Process {
        id: metersInit
        running: true
        command: [
            "kabuto-state", "ensure", root.metersPath, '{"hidden":[]}'
        ]
        onExited: metersFile.reload()
    }

    // GameMode manda sobre la demanda: con clientes el sampler duerme y
    // vuelve solo al salir; sin clientes no arranca nada.
    Connections {
        target: GameMode

        function onActiveChanged() {
            if (GameMode.active)
                root.stopSampling();
            else if (root.demandActive)
                root.startSampling();
        }
    }

    Timer {
        id: samplerRestart
        interval: root.samplerRetryDelay
        repeat: false
        onTriggered: {
            if (!sampler.running && root.samplingActive)
                sampler.running = true;
        }
    }

    Process {
        id: sampler
        running: false
        command: ["kabuto-wm", "watch-resources"]
        stdout: SplitParser {
            onRead: function(line) {
                // JSON por línea del backend Go. Si una línea no parsea se
                // ignora conservando los valores anteriores.
                let data;
                try {
                    data = JSON.parse(String(line).trim());
                } catch (e) {
                    return;
                }
                if (!data)
                    return;

                root.cpu = clamp(data.cpu);
                root.ram = clamp(data.ram);
                root.gpu = clamp(data.gpu);
                root.swap = clamp(data.swap);
                root.network = clamp(data.net);
                root.powerProfile = data.powerProfile || "balanced";
                root.temperature = Math.max(0, Math.round(Number(data.temperature) || 0));
                root.networkRxBytes = Math.max(0, Number(data.rxRate) || 0);
                root.networkTxBytes = Math.max(0, Number(data.txRate) || 0);
                root.pushSample([
                    root.cpu, root.ram, root.gpu,
                    root.swap, root.network, root.temperature,
                    root.diskUsage, root.networkRxBytes, root.networkTxBytes]);
            }
        }
        onRunningChanged: {
            if (running)
                root.samplerStartedAt = Date.now();
        }
        onExited: {
            // Parada deliberada (GameMode o último consumidor fuera): el
            // reinicio lo gobierna startSampling(), no el backoff.
            if (!root.samplingActive)
                return;
            const lived = Date.now() - root.samplerStartedAt;
            samplerRestart.interval = lived > 30000 ? 1000 : root.samplerRetryDelay;
            root.samplerRetryDelay = lived > 30000
                ? 2000
                : Math.min(root.samplerRetryDelay * 2, 30000);
            samplerRestart.restart();
        }
    }

    // Muestreo de discos montados cada 15 s (espacio ocupado y libre). Sólo
    // corre con demanda: al adquirir se refresca si los datos van viejos.
    Process {
        id: disksProbe
        running: false
        command: ["kabuto-wm", "disks"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.disksLastReadAt = Date.now();
                try {
                    const data = JSON.parse(String(text || "{}"));
                    root.diskUsage = clamp(data.overallPercent);
                    root.diskTotalSize = Math.max(0, Number(data.totalSize) || 0);
                    root.diskTotalUsed = Math.max(0, Number(data.totalUsed) || 0);
                    root.diskTotalAvail = Math.max(0, Number(data.totalAvail) || 0);
                    root.disks = Array.isArray(data.disks) ? data.disks : [];
                } catch (e) {
                    // Si el parseo falla se conservan las últimas lecturas.
                }
            }
        }
    }

    Timer {
        id: disksTimer
        interval: root.disksRefreshInterval
        repeat: true
        running: false
        onTriggered: {
            if (!disksProbe.running && root.samplingActive)
                disksProbe.running = true;
        }
    }
}
