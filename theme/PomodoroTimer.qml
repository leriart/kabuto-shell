pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "PomodoroMath.js" as PomodoroMath

/*
  Temporizador Pomodoro de Kabuto Shell.

  Vive como singleton para seguir contando con el menú cerrado; la UI de
  Configs rápidas (modules/secondmenu/PomodoroCard.qml) sólo lo refleja y lo
  controla. El tiempo restante se calcula contra la marca de tiempo guardada
  en ~/.config/kabuto/pomodoro.json, así que sobrevive a suspender el equipo
  o reiniciar la shell. La escritura es atómica mediante
  `kabuto-state merge`.

  Al terminar una fase emite `phaseFinished(fase)` y encadena la siguiente
  (Enfoque → Descanso → Enfoque…); shell.qml reproduce el aviso sonoro del
  tema activo sin que la UI tenga que estar abierta.
*/
Item {
    id: root
    visible: false

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string statePath: root.configDir + "/pomodoro.json"

    property int workMinutes: PomodoroMath.DEFAULT_WORK
    property int breakMinutes: PomodoroMath.DEFAULT_BREAK
    property string phase: "work"
    property bool running: false
    property int remaining: PomodoroMath.DEFAULT_WORK * 60
    property real endsAt: 0
    property bool loaded: false
    property bool syncing: false
    property bool writing: false
    property bool writeQueued: false

    readonly property int totalSeconds:
        PomodoroMath.durationSeconds(root.snapshot(), root.phase)
    readonly property string timeText: PomodoroMath.formatTime(root.remaining)
    readonly property string phaseLabel:
        root.phase === "break" ? "Descanso" : "Enfoque"
    readonly property string statusLabel: {
        if (root.running)
            return "En curso";
        if (root.remaining < root.totalSeconds)
            return "En pausa";
        return "Listo";
    }
    readonly property real progress: {
        if (root.totalSeconds <= 0)
            return 0;
        return Math.max(0, Math.min(1,
            1 - root.remaining / root.totalSeconds));
    }

    signal phaseFinished(string phase)

    function snapshot() {
        return {
            workMinutes: root.workMinutes,
            breakMinutes: root.breakMinutes,
            phase: root.phase,
            running: root.running,
            remaining: root.remaining,
            endsAt: root.endsAt
        };
    }

    function applyState(state) {
        if (!state)
            return;
        root.workMinutes = state.workMinutes;
        root.breakMinutes = state.breakMinutes;
        root.phase = state.phase;
        root.running = state.running;
        root.remaining = state.remaining;
        root.endsAt = state.endsAt;
    }

    function payload() {
        return JSON.stringify(root.snapshot());
    }

    function sameState(left, right) {
        if (!left || !right)
            return false;
        if (left.workMinutes !== right.workMinutes
                || left.breakMinutes !== right.breakMinutes
                || left.phase !== right.phase
                || left.running !== right.running)
            return false;
        if (left.running)
            return left.endsAt === right.endsAt;
        return left.remaining === right.remaining;
    }

    function save() {
        if (!root.loaded)
            return;
        root.writeQueued = true;
        root.flushWrite();
    }

    function flushWrite() {
        if (!root.loaded || !root.writeQueued || root.writing)
            return;
        root.writeQueued = false;
        root.writing = true;
        writer.command = [
            "kabuto-state", "merge", root.statePath, root.payload()
        ];
        writer.running = true;
    }

    function refresh() {
        if (!root.loaded)
            return;
        const result = PomodoroMath.tickState(root.snapshot(), Date.now());
        root.syncing = true;
        root.applyState(result.state);
        root.syncing = false;
        if (result.completed !== "") {
            root.phaseFinished(result.completed);
            root.save();
        }
    }

    function toggle() {
        if (!root.loaded)
            return;
        const now = Date.now();
        root.applyState(root.running
            ? PomodoroMath.pauseState(root.snapshot(), now)
            : PomodoroMath.startState(root.snapshot(), now));
        root.save();
    }

    function reset() {
        if (!root.loaded)
            return;
        root.applyState(PomodoroMath.resetState(
            root.snapshot(), Date.now()));
        root.save();
    }

    function skip() {
        if (!root.loaded)
            return;
        root.applyState(PomodoroMath.skipState(
            root.snapshot(), Date.now()));
        root.save();
    }

    function setWorkMinutes(value) {
        if (!root.loaded)
            return;
        root.applyState(PomodoroMath.setMinutesState(
            root.snapshot(), "work", value, Date.now()));
        root.save();
    }

    function setBreakMinutes(value) {
        if (!root.loaded)
            return;
        root.applyState(PomodoroMath.setMinutesState(
            root.snapshot(), "break", value, Date.now()));
        root.save();
    }

    Timer {
        interval: 250
        repeat: true
        running: root.loaded && root.running
        onTriggered: root.refresh()
    }

    Process {
        id: ensureFile
        running: true
        command: [
            "bash", "-c",
            "mkdir -p \"$1\"; [ -f \"$2\" ] || "
                + "printf '%s\\n' "
                + "'{\"workMinutes\":25,\"breakMinutes\":5,"
                + "\"phase\":\"work\",\"running\":false,"
                + "\"remaining\":1500,\"endsAt\":0}' > \"$2\"",
            "bash",
            root.configDir,
            root.statePath
        ]
        onExited: stateFile.reload()
    }

    Process {
        id: writer
        onExited: {
            root.writing = false;
            if (root.writeQueued) {
                root.flushWrite();
                return;
            }
            stateFile.reload();
        }
    }

    FileView {
        id: stateFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: stateAdapter
            property int workMinutes: 25
            property int breakMinutes: 5
            property string phase: "work"
            property bool running: false
            property int remaining: 1500
            property real endsAt: 0
        }
    }

    Connections {
        target: stateFile
        function onLoaded() {
            if (root.syncing)
                return;
            const raw = {
                workMinutes: stateAdapter.workMinutes,
                breakMinutes: stateAdapter.breakMinutes,
                phase: stateAdapter.phase,
                running: stateAdapter.running,
                remaining: stateAdapter.remaining,
                endsAt: stateAdapter.endsAt
            };
            const normalized = PomodoroMath.normalizeState(raw, Date.now());

            if (!root.loaded) {
                root.syncing = true;
                root.applyState(normalized);
                root.syncing = false;
                root.loaded = true;
                if (!root.sameState(normalized, raw))
                    root.save();
                return;
            }

            if (root.writing || root.writeQueued)
                return;
            if (root.sameState(normalized, root.snapshot()))
                return;
            root.syncing = true;
            root.applyState(normalized);
            root.syncing = false;
        }
    }
}
