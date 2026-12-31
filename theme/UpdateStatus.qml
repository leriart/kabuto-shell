pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

/*
  Estado de actualización de la shell.

  Un proceso pregunta cada hora (y veinte segundos después de
  arrancar) si el clon tiene commits nuevos en la rama de origen. La barra
  enseña el aviso y Configs el botón para actualizar. El archivo
  ~/.config/kabuto/update.conf lo escribe install.sh con la ruta del
  clon, la rama y la copia activa de la shell.
*/
Item {
    id: root
    visible: false

    readonly property string configHome: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
    }
    readonly property string configPath: root.configHome + "/kabuto/update.conf"
    readonly property string binDir: {
        const xdgBin = Quickshell.env("XDG_BIN_HOME");
        return (xdgBin && xdgBin.length > 0)
            ? xdgBin : Quickshell.env("HOME") + "/.local/bin";
    }
    readonly property string checkScript: binDir + "/kabuto-update-check.sh"
    readonly property string updateScript: binDir + "/kabuto-update.sh"

    property string repo: ""
    property string branch: "main"
    property string shellDir: ""
    property bool loaded: false
    // La primera lectura válida de update.conf es la que arranca el sondeo
    // inicial; las recargas posteriores sólo actualizan la configuración.
    property bool configApplied: false

    // idle | checking | uptodate | available | offline | norepo | error | updating
    property string state: "idle"
    property int behind: 0
    property bool dirty: false
    // Rutas (relativas al repo) de los cambios locales que bloquean la
    // actualización; el panel los señala para identificar el parche.
    property var dirtyFiles: []

    readonly property bool pending: root.behind > 0
    readonly property bool available: root.state === "available"
    readonly property bool busy: root.state === "checking" || root.state === "updating"

    readonly property string pendingText: root.behind === 1
        ? "1 commit nuevo en " + root.branch + "."
        : root.behind + " commits nuevos en " + root.branch + "."

    function refresh() {
        if (!root.loaded || root.repo === "" || root.state === "updating"
                || checkProcess.running)
            return;
        root.state = "checking";
        checkProcess.running = true;
    }

    function applyCheck(text) {
        // Primera línea: el estado. Siguientes: los archivos con cambios
        // locales (cuando el chequeo los reporta).
        const lines = String(text || "").trim().split("\n");
        const parts = (lines[0] || "").trim().split(/\s+/);
        const head = parts[0] || "";
        const files = [];
        for (let i = 1; i < lines.length; ++i) {
            const file = lines[i].trim();
            if (file.length > 0)
                files.push(file);
        }
        if (head === "available") {
            root.behind = parseInt(parts[1], 10) || 0;
            root.dirty = parts[2] === "dirty";
            root.dirtyFiles = files;
            root.state = "available";
        } else if (head === "uptodate") {
            root.behind = 0;
            root.dirty = false;
            root.dirtyFiles = [];
            root.state = "uptodate";
        } else if (head === "offline") {
            root.behind = 0;
            root.dirty = false;
            root.dirtyFiles = [];
            root.state = "offline";
        } else if (head === "norepo") {
            root.behind = 0;
            root.dirty = false;
            root.dirtyFiles = [];
            root.state = "norepo";
        } else {
            root.behind = 0;
            root.dirty = false;
            root.dirtyFiles = [];
            root.state = "error";
        }
    }

    // Mismo interruptor que el lanzador/backend: si KABUTO_NO_SYSTEMCTL es
    // verdadero (1/true/yes/on/si/sí), se salta systemd-run y se usa el
    // fallback seguro con setsid.
    function systemctlDisabled() {
        const raw = Quickshell.env("KABUTO_NO_SYSTEMCTL");
        if (!raw)
            return false;
        const value = String(raw).trim().toLowerCase();
        return value === "1" || value === "true" || value === "yes"
            || value === "on" || value === "si" || value === "sí";
    }

    function startUpdate() {
        if (root.state !== "available" || root.dirty)
            return;
        root.state = "updating";
        if (root.systemctlDisabled()) {
            root.startFallback();
            return;
        }
        updateProcess.command = [
            "systemd-run", "--user", "--collect", "--unit=kabuto-update",
            "bash", root.updateScript, root.repo, root.shellDir, root.branch
        ];
        updateProcess.running = true;
    }

    function startFallback() {
        fallbackProcess.command = [
            "setsid", "--fork", "bash", root.updateScript,
            root.repo, root.shellDir, root.branch
        ];
        fallbackProcess.running = true;
    }

    Timer {
        id: periodic
        interval: 3600000
        repeat: true
        running: root.loaded && root.state !== "updating"
        onTriggered: root.refresh()
    }

    Timer {
        id: startup
        interval: 20000
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: updatingTimeout
        interval: 45000
        repeat: false
        running: root.state === "updating"
        onTriggered: {
            if (root.state === "updating") {
                root.behind = 0;
                root.dirty = false;
                root.dirtyFiles = [];
                root.state = "error";
            }
        }
    }

    // Watchdog del chequeo: si el proceso sigue en «checking» a los 120 s
    // (cuota colgada, red muerta), se para y el estado pasa a error en vez
    // de quedar bloqueado en «buscando».
    Timer {
        id: checkingTimeout
        interval: 120000
        repeat: false
        running: root.state === "checking"
        onTriggered: {
            if (root.state === "checking") {
                checkProcess.running = false;
                root.behind = 0;
                root.dirty = false;
                root.dirtyFiles = [];
                root.state = "error";
            }
        }
    }

    Process {
        id: checkProcess
        command: ["bash", root.checkScript, root.repo, root.branch]
        stdout: StdioCollector {
            onStreamFinished: root.applyCheck(text)
        }
        onExited: (exitCode) => {
            if (root.state === "checking")
                root.state = "error";
        }
    }

    Process {
        id: updateProcess
        onExited: (exitCode) => {
            if (exitCode !== 0 && root.state === "updating")
                root.startFallback();
        }
    }

    Process {
        id: fallbackProcess
        onExited: (exitCode) => {
            if (exitCode !== 0 && root.state === "updating") {
                root.behind = 0;
                root.dirty = false;
                root.dirtyFiles = [];
                root.state = "error";
            }
        }
    }

    FileView {
        id: confFile
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: {
            root.repo = "";
            root.branch = "main";
            root.shellDir = "";
            root.behind = 0;
            root.dirty = false;
            root.dirtyFiles = [];
            root.state = "norepo";
            // Sin update.conf la UI no debe quedarse bloqueada en «cargando».
            root.loaded = true;
        }

        JsonAdapter {
            id: conf
            property string repo: ""
            property string branch: "main"
            property string shell: ""
        }
    }

    Connections {
        target: confFile
        function onLoaded() {
            // Siempre se releen los campos: update.conf puede aparecer después
            // de un onLoadFailed o cambiar desde install.sh sin reiniciar.
            const firstConfig = !root.configApplied;
            root.repo = conf.repo;
            root.branch = conf.branch && conf.branch.length > 0
                ? conf.branch
                : "main";
            root.shellDir = conf.shell;
            root.loaded = true;
            root.configApplied = true;
            if (root.repo.length === 0) {
                // Un update.conf sin clon invalida cualquier aviso pendiente.
                root.behind = 0;
                root.dirty = false;
                root.dirtyFiles = [];
                root.state = "norepo";
            }
            if (firstConfig) {
                if (root.state === "norepo" || root.state === "idle")
                    root.state = root.repo.length > 0 ? "idle" : "norepo";
                startup.start();
            } else if (root.state === "norepo" && root.repo.length > 0) {
                root.state = "idle";
            }
        }
    }
}
