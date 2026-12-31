import Quickshell
import Quickshell.Io
import QtQuick
import "../../../theme"
import "lib/spectrum.js" as SpectrumMath

/*
  Lector del sampler de espectro para el visualizador de fondo.

  Reutiliza kabuto-spectrumfeed a través del singleton compartido
  SpectrumFeed (cava a 128 bandas, 30 fps; waves.json vive en el tmpfs de
  sesión con fallback a cache) y entrega los niveles ya normalizados 0..1
  junto con si el frame tiene señal. El sampler sólo vive mientras hay clientes:
  lo comparte con el modo compacto y Marea sin pisar sus contratos.
*/
Item {
    id: root

    property bool active: false
    // Silencio prolongado (la ventana ya está desmapeada): el sondeo baja a
    // 250 ms; `onFileChanged` sigue detectando al volver el audio.
    property bool quiet: false
    // El estilo `line` necesita la forma de onda real del monitor; se pide
    // sólo para ese estilo y el backend Go la publica en wave.json.
    property bool wantWaveform: false
    property var levels: []
    property real peak: 0
    property bool sourceSounding: false
    property bool holdingFeed: false
    property var waveSamples: []
    property bool waveSounding: false
    property bool waveReady: false

    readonly property string cacheHome: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.cache";
    }
    readonly property string dataDir: root.cacheHome + "/kabuto"

    function syncFeed() {
        if (root.active && !root.holdingFeed) {
            root.holdingFeed = true;
            SpectrumFeed.acquire();
        } else if (!root.active && root.holdingFeed) {
            root.holdingFeed = false;
            SpectrumFeed.release();
        }
    }

    function clearWave() {
        // Sin reasignar si ya está limpio: el Timer llama esto en cada tick
        // sin onda y un array nuevo dispararía señales en vano.
        if (root.waveSamples && root.waveSamples.length > 0)
            root.waveSamples = [];
        if (root.waveSounding)
            root.waveSounding = false;
        if (root.waveReady)
            root.waveReady = false;
    }

    onActiveChanged: {
        root.syncFeed();
        root.lastSpecTs = -1;
        if (!root.active) {
            root.levels = [];
            root.peak = 0;
            root.sourceSounding = false;
            root.clearWave();
        }
    }

    onWantWaveformChanged: {
        if (!root.wantWaveform)
            root.clearWave();
    }

    Component.onCompleted: root.syncFeed()

    Component.onDestruction: {
        if (root.holdingFeed) {
            root.holdingFeed = false;
            SpectrumFeed.release();
        }
    }

    // Sin FileView propio: el singleton SpectrumFeed es el único lector de
    // waves.json y expone el frame como `list<int> spec`. Su watcher
    // alimenta este binding sin arrancar procesos ni romper Quickshell
    // 0.3.2 con una QVariantList.

    // Último `ts` de waves.json ya normalizado: el backend omite frames
    // idénticos salvo heartbeat de 1 s, así que entre frames nuevos el Timer
    // no re-procesa 128 bandas ni reasigna `levels`/`peak`. Se resiembra a
    // -1 al inactivar para que el primer tick tras reanudar procese siempre.
    property real lastSpecTs: -1

    // Captura de forma de onda del backend Go, sólo viva mientras el estilo
    // `line` la pide. Usa el mismo binario que el sampler (modo --wave).
    // El arranque/parada es siempre declarativo (running): GameMode y el
    // rearme por caída se modelan con `waveRetryPending` en vez de asignar
    // `running` a mano, que rompería el binding para siempre. El Timer de
    // rearme lleva backoff y stdout se drena para no bloquear el pipe.
    property int waveRetryDelay: 300
    property bool waveRetryPending: false

    Timer {
        id: waveRestart
        interval: root.waveRetryDelay
        repeat: false
        onTriggered: root.waveRetryPending = false
    }

    Process {
        id: waveFeed
        running: root.active && root.wantWaveform
            && !GameMode.active && !root.waveRetryPending
        command: [
            "kabuto-spectrumfeed", "--wave",
            root.dataDir
        ]
        stdout: StdioCollector { }
        onExited: {
            if (root.active && root.wantWaveform && !GameMode.active) {
                root.waveRetryDelay = Math.min(root.waveRetryDelay * 2, 5000);
                root.waveRetryPending = true;
                waveRestart.restart();
            }
        }
    }

    FileView {
        id: waveFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.dataDir + "/wave.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: waveAdapter
            property real ts: 0
            property list<real> samples: []
            property bool silent: true
        }
    }

    // A 30 fps, como publica el sampler, salvo en silencio (`quiet`), donde
    // baja a 250 ms para no sondear sin ventana; el backoff lo cubre el
    // watcher único de SpectrumFeed. Motion suaviza a su propio ritmo
    // (30/45/60) sobre estos niveles, así que no se pierde resolución.
    Timer {
        running: root.active
        interval: root.quiet ? 250 : 33
        repeat: true
        onTriggered: {
            // Sólo se normaliza cuando el frame es nuevo (`specTs` cambió):
            // el backend omite frames idénticos salvo heartbeat de 1 s, así
            // que entre frames no hay 128 bandas que convertir ni `levels`
            // que reasignar. El fundido al silencio no se congela: el frame
            // de silencio llega con `ts` nuevo y Motion desciende solo; al
            // volver el audio, su primer frame también trae `ts` nuevo.
            var ts = Number(SpectrumFeed.specTs);
            var changed = !isFinite(ts) || ts !== root.lastSpecTs;
            if (changed)
                root.lastSpecTs = isFinite(ts) ? ts : -1;
            if (changed) {
                var frame = SpectrumMath.levelsFromBytes(SpectrumFeed.spec)
                    || { levels: [], peak: 0 };
                var peak = Number(frame.peak);
                if (!isFinite(peak))
                    peak = 0;
                root.levels = frame.levels || [];
                root.peak = peak;
                root.sourceSounding = frame.peak > 0.02;
            }

            if (!root.active || !root.wantWaveform) {
                root.clearWave();
            } else {
                var raw = waveAdapter.samples;
                var count = (raw && typeof raw.length === "number")
                    ? raw.length : 0;
                var stamp = Number(waveAdapter.ts);
                var fresh = isFinite(stamp)
                    && Math.abs(Date.now() / 1000 - stamp) < 1.0;
                if (fresh && count >= 2) {
                    var samples = new Array(count);
                    for (var i = 0; i < count; i++) {
                        var value = Number(raw[i]);
                        samples[i] = isFinite(value)
                            ? Math.max(-1, Math.min(1, value)) : 0;
                    }
                    root.waveSamples = samples;
                    root.waveSounding = waveAdapter.silent !== true;
                    root.waveReady = true;
                } else {
                    root.clearWave();
                }
            }
        }
    }
}
