import Quickshell
import Quickshell.Io
import QtQuick

/*
  Recuerda las preferencias del menú secundario:
  - `view`: si la columna izquierda muestra notificaciones o eventos.
  - `heroCard`: si la tarjeta del héroe muestra el calendario o los anillos.
  - `phraseCard`: si la tarjeta inferior muestra la frase o la música.

  El fichero es un JSON mínimo de preferencias del usuario y vive en
  ~/.config/kabuto (no en la caché). kabuto-state lo escribe con fusión y
  rename atómico, como el resto de estado del repo. Si existe una copia
  antigua en la caché se migra la primera vez.
*/
Item {
    id: root
    visible: false

    readonly property string settingsDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg + "/kabuto"
            : Quickshell.env("HOME") + "/.config/kabuto";
    }
    readonly property string settingsPath: settingsDir + "/secondmenu.json"
    readonly property string legacyPath: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0 ? xdg : Quickshell.env("HOME") + "/.cache")
            + "/kabuto/secondmenu.json";
    }

    property string view: "notifications"
    property string heroCard: "calendar"
    property string phraseCard: "phrase"
    property bool loaded: false
    property bool loadRequested: false
    property bool legacyRequested: false

    onViewChanged: save()
    onHeroCardChanged: save()
    onPhraseCardChanged: save()

    // La lectura se difiere al primer turno tras montar el panel: abrir el
    // menú no lanza procesos ni lecturas en el mismo tick.
    function load() {
        if (root.loadRequested)
            return;
        root.loadRequested = true;
        file.data();
    }

    Component.onCompleted: Qt.callLater(function() { root.load() })

    function handleMissingConfig() {
        if (root.loaded)
            return;
        if (!root.legacyRequested) {
            root.legacyRequested = true;
            legacyFile.data();
            return;
        }
        root.loaded = true;
    }

    function applyLegacy() {
        if (root.loaded)
            return;
        root.view = legacyAdapter.view === "events" ? "events" : "notifications";
        root.heroCard = legacyAdapter.heroCard === "rings" ? "rings" : "calendar";
        root.phraseCard = legacyAdapter.phraseCard === "music" ? "music" : "phrase";
        root.loaded = true;
        root.save();
    }

    function setView(value) {
        if (value !== "events" && value !== "notifications")
            return;
        if (root.view === value)
            return;

        root.view = value;
    }

    function setHeroCard(value) {
        if (value !== "calendar" && value !== "rings")
            return;
        if (root.heroCard === value)
            return;

        root.heroCard = value;
    }

    function setPhraseCard(value) {
        if (value !== "phrase" && value !== "music")
            return;
        if (root.phraseCard === value)
            return;

        root.phraseCard = value;
    }

    function payload() {
        return JSON.stringify({
            view: root.view === "events" ? "events" : "notifications",
            heroCard: root.heroCard === "rings" ? "rings" : "calendar",
            phraseCard: root.phraseCard === "music" ? "music" : "phrase"
        });
    }

    property bool savePending: false

    function flushSave() {
        if (!root.loaded || !root.savePending || writer.running)
            return;

        root.savePending = false;
        writer.command = [
            "kabuto-state", "merge", root.settingsPath, root.payload()
        ];
        writer.running = true;
    }

    function save() {
        if (!root.loaded)
            return;

        // Varios clics seguidos comparten el proceso de escritura: se
        // guarda el último estado pendiente y se vuelca al terminar.
        root.savePending = true;
        root.flushSave();
    }

    Process {
        id: writer
        onExited: {
            if (root.savePending)
                root.flushSave();
        }
    }

    FileView {
        id: file
        preload: false
        blockAllReads: true
        blockWrites: true
        path: root.settingsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: root.handleMissingConfig()
        // Inline en vez de Connections (mismo motivo que MusicSettings: bajo
        // Kani la señal loaded puede llegar antes de que el Connections
        // hermano conecte y loaded quedaba false para siempre).
        onLoaded: {
            if (root.loaded)
                return;
            root.view = adapter.view === "events" ? "events" : "notifications";
            root.heroCard = adapter.heroCard === "rings" ? "rings" : "calendar";
            root.phraseCard = adapter.phraseCard === "music" ? "music" : "phrase";
            root.loaded = true;
        }

        JsonAdapter {
            id: adapter
            property string view: "notifications"
            property string heroCard: "calendar"
            property string phraseCard: "phrase"
        }
    }

    // Copia antigua en la caché: sólo se lee si falta la configuración.
    FileView {
        id: legacyFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: root.legacyPath
        printErrors: false
        onLoadFailed: root.handleMissingConfig()
        onLoaded: root.applyLegacy()

        JsonAdapter {
            id: legacyAdapter
            property string view: "notifications"
            property string heroCard: "calendar"
            property string phraseCard: "phrase"
        }
    }

    // Sin Connections: la carga va por los handlers inline onLoaded.
}
