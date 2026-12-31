import Quickshell
import Quickshell.Io
import QtQuick

/*
  Letras desde LRCLIB (mismo endpoint que usa el plugin de Noctalia) con una
  mejora opcional a tiempos por palabra vía lrcmux.

  kabuto-lyrics imprime una línea JSON por resultado:
    1) lo de LRCLIB, en cuanto llega (la letra aparece rápido);
    2) si lrcmux trae marcas <mm:ss.xx> por palabra, esa línea la reemplaza.
  Lo mejor se guarda en ~/.cache/kabuto/lyrics/ para no volver a pedirlo.
*/
Item {
    id: root

    property string lyrics: ""        // sincronizada (LRC), si existe
    property string plainLyrics: ""   // texto plano
    property string status: "idle"    // idle | loading | ok | empty | error
    property string errorText: ""

    property var pending: null        // { args, generation } de la siguiente pista
    property int requestGeneration: 0
    property int activeGeneration: 0

    function fetchFor(artist, title, album, duration) {
        root.lyrics = "";
        root.plainLyrics = "";
        root.errorText = "";
        root.requestGeneration += 1;
        const generation = root.requestGeneration;

        if (!artist || !title) {
            root.pending = null;
            root.status = "idle";
            // Invalida la respuesta de cualquier proceso anterior.
            root.activeGeneration = generation;
            if (proc.running)
                proc.running = false;
            return;
        }

        const args = [artist, title, album || "", String(Math.round(duration || 0))];
        root.status = "loading";
        if (proc.running) {
            // Cancela la petición anterior en vez de esperar hasta 30 s a que
            // termine; se arranca la nueva en su onExited.
            root.pending = { args: args, generation: generation };
            proc.running = false;
            return;
        }
        root.start(args, generation);
    }

    function start(args, generation) {
        root.activeGeneration = generation;
        root.status = "loading";
        proc.command = ["kabuto-lyrics"].concat(args);
        proc.running = true;
    }

    function pick(obj) {
        // /get devuelve un objeto; /search devuelve una lista.
        if (Array.isArray(obj)) {
            for (let i = 0; i < obj.length; ++i) {
                if (obj[i] && (obj[i].plainLyrics || obj[i].syncedLyrics))
                    return obj[i];
            }
            return null;
        }
        return obj;
    }

    Process {
        id: proc

        // Una línea JSON por resultado; la última (la mejor) manda.
        stdout: SplitParser {
            onRead: data => {
                // Ignora respuestas de generaciones anteriores.
                if (root.activeGeneration !== root.requestGeneration)
                    return;
                const raw = String(data || "").trim();
                if (!raw) return;
                try {
                    const hit = root.pick(JSON.parse(raw));
                    const synced = hit && hit.syncedLyrics ? hit.syncedLyrics : "";
                    const plain = hit && hit.plainLyrics ? hit.plainLyrics : "";
                    if (!synced && !plain) return;
                    root.lyrics = synced;
                    root.plainLyrics = plain;
                    root.status = "ok";
                    if (synced)
                        console.log("[lyrics]", /<\d+:\d+(?:[.:]\d+)?>/.test(synced)
                            ? "con tiempos por palabra"
                            : "solo tiempos por línea");
                } catch (e) {
                    console.warn("[lyrics] JSON inválido:", e);
                    root.status = "error";
                }
            }
        }

        stderr: StdioCollector {
            onStreamFinished: if (text) {
                root.errorText = String(text).trim();
                console.warn("[lyrics]", root.errorText);
            }
        }

        onExited: function(exitCode) {
            if (root.activeGeneration === root.requestGeneration
                    && root.status === "loading") {
                // Un fallo del binario/red no es lo mismo que «sin letra».
                root.status = exitCode === 0 ? "empty" : "error";
            }
            if (root.pending) {
                const p = root.pending;
                root.pending = null;
                if (p.generation === root.requestGeneration)
                    root.start(p.args, p.generation);
            }
        }
    }
}
