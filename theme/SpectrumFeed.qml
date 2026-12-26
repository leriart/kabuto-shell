pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

/*
  Sampler compartido del espectro de audio.

  Varios componentes pueden necesitar waves.json a la vez: el modo compacto
  de Música, las ondas de Ajustes rápidos y el visualizador de fondo. El
  sampler (kabuto-spectrumfeed) se arranca con el primer cliente y se detiene
  cuando se va el último, así ninguno mata el trabajo de otro.
*/
Item {
    id: root

    visible: false

    property int clients: 0
    // Backoff si el sampler muere al instante (1 s → 30 s), como el monitor
    // de recursos: evita relanzar un proceso fallido decenas de veces.
    property int retryDelay: 1000
    property real feedStartedAt: 0

    readonly property string cacheHome: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.cache";
    }
    readonly property string dataDir: root.cacheHome + "/kabuto"
    function escapeRegExp(value) {
        return String(value).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    }
    // Sólo mata el sampler de este datadir, nunca el flujo `--wave` ni
    // procesos ajenos que casualmente contengan el nombre.
    readonly property string stopPattern:
        "kabuto-spectrumfeed " + root.escapeRegExp(root.dataDir) + "$"

    function acquire() {
        root.clients += 1;
        if (root.clients === 1 && !feed.running) {
            // Si un pkill anterior sigue en marcha, esperar a que termine
            // evita lanzar un sampler que moriría recién nacido; el timer de
            // rearme lo arranca en cuanto stopProcess salga.
            if (stopProcess.running)
                rearmTimer.restart();
            else
                feed.running = true;
        }
    }

    function release() {
        if (root.clients <= 0)
            return;
        root.clients -= 1;
        if (root.clients === 0 && !stopProcess.running) {
            rearmTimer.interval = 80;
            stopProcess.running = true;
        }
    }

    // Arranca el sampler de cava.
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

        // Si el sampler se cae mientras hay clientes (por ejemplo al
        // cruzarse el pkill de una recarga de la shell con el proceso
        // nuevo), se relanza solo: así los visualizadores no se congelan,
        // con espera creciente si falla una y otra vez al arrancar.
        onExited: {
            if (root.clients > 0 && !rearmTimer.running) {
                if (!root.stopProcess.running) {
                    const lived = Date.now() - root.feedStartedAt;
                    rearmTimer.interval = lived > 30000 ? 1000 : root.retryDelay;
                    root.retryDelay = lived > 30000
                        ? 1000
                        : Math.min(root.retryDelay * 2, 30000);
                } else {
                    rearmTimer.interval = 80;
                }
                rearmTimer.restart();
            }
        }
    }

    // Para el sampler. El patrón se ancla al datadir y excluye `--wave`;
    // pkill no coincide con su propia línea de comandos.
    Process {
        id: stopProcess
        command: ["pkill", "-f", root.stopPattern]
        onExited: {
            // Si alguien pidió el sampler mientras se estaba deteniendo, se
            // vuelve a levantar tras dejar que el pkill termine de matar al
            // anterior: el disparo pudo alcanzarlo recién nacido.
            if (root.clients > 0) {
                rearmTimer.interval = 80;
                rearmTimer.restart();
            }
        }
    }

    // Espera a que el pkill termine antes de relanzar el sampler pedido
    // durante la parada, y evita bucles si ya había otro sampler vivo.
    Timer {
        id: rearmTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (root.clients > 0 && !feed.running) {
                if (stopProcess.running)
                    rearmTimer.restart();
                else
                    feed.running = true;
            }
        }
    }

    Component.onDestruction: {
        if (root.clients > 0) {
            root.clients = 0;
            stopProcess.running = true;
        }
    }
}
