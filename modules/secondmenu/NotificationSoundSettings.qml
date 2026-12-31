import Quickshell
import Quickshell.Io
import QtQuick
import "../../theme"

/*
  Volumen de los sonidos de notificación.

  Vive en ~/.config/kabuto/sound.json junto al interruptor de sonidos
  de la tarjeta Shell de Configs. El fichero se actualiza con `kabuto-state`
  para no perder `enabled` ni claves futuras; así el volumen sobrevive a los
  reinicios de la shell y de la PC.

  shell.qml lee el mismo fichero con watchChanges y lo aplica en cada
  notificación, sin reiniciar nada.
*/
Item {
    id: root
    visible: false

    readonly property string settingsPath: ThemeStyle.configDir + "/sound.json"

    property int volume: 100
    property bool loaded: false
    property bool loadRequested: false

    // kabuto-state escribe el JSON de forma atómica conservando el resto.

    onVolumeChanged: save()

    // Lectura diferida: el archivo se crea al guardar y abrir el panel no
    // lanza procesos bash.
    function load() {
        if (root.loadRequested)
            return;
        root.loadRequested = true;
        file.data();
    }

    Component.onCompleted: Qt.callLater(function() { root.load() })

    function clamp(value) {
        const number = Math.round(Number(value));
        if (!isFinite(number))
            return 100;
        return Math.max(0, Math.min(100, number));
    }

    function setVolume(value) {
        const next = root.clamp(value);
        if (root.volume === next)
            return;
        root.volume = next;
    }

    property bool savePending: false

    function flushSave() {
        if (!root.loaded || !root.savePending || writer.running)
            return;

        root.savePending = false;
        writer.command = [
            "kabuto-state", "set", root.settingsPath,
            "notificationVolume", String(root.volume)
        ];
        writer.running = true;
    }

    function save() {
        if (!root.loaded)
            return;

        // Si una escritura está en vuelo, no se pisa el comando del proceso:
        // el valor más reciente queda pendiente y se envía al terminar.
        root.savePending = true;
        root.flushSave();
    }

    Process {
        id: writer
        onExited: {
            if (root.savePending)
                root.flushSave();
            else
                file.reload();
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
        onLoadFailed: root.loaded = true

        JsonAdapter {
            id: adapter
            property bool enabled: true
            property int notificationVolume: 100
        }
    }

    Connections {
        target: file
        function onLoaded() {
            if (root.loaded)
                return;

            root.volume = root.clamp(adapter.notificationVolume);
            root.loaded = true;
        }
    }
}
