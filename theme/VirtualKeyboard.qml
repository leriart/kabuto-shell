pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

/*
  Coordinador del teclado virtual de KWin (plasma-keyboard / Maliit).

  La UI de Kabuto nunca habla D-Bus con KWin: las acciones pasan por
  `kabuto-wm keyboard show|hide`, que a su vez provisiona
  `[Wayland] InputMethod` y usa org.kde.kwin.VirtualKeyboard.

  Comportamiento:
  - al tocar/enfocar un campo de texto en modo touch se pide mostrar;
  - los focos programáticos (abrir el lanzador, pulsar una pestaña) usan
    `focusSilently()` y no levantan el teclado;
  - al tocar fuera del campo activo o cerrar el menú se oculta;
  - las peticiones se serializan: mientras un proceso está en vuelo, el
    último estado pedido se aplica al terminar (sin lanzar procesos en vano).
*/
Item {
    id: root
    visible: false

    property bool autoShow: true
    property bool available: false
    property bool shown: false
    property string backend: ""
    property string reason: ""
    property string inputMethod: ""
    property bool activeClientSupportsTextInput: false

    // Estado deseado frente al confirmado por el backend.
    property bool wanted: false
    property bool applied: false
    property bool busy: false
    property string inflightAction: ""
    property string lastError: ""

    // Campo de texto con foco ahora mismo (referencia QML).
    property var activeField: null
    property bool suppressFocusShow: false
    property string stdoutText: ""
    property string stderrText: ""

    function parseState(text) {
        const raw = String(text || "").trim();
        if (raw.length === 0)
            return null;
        try {
            const doc = JSON.parse(raw);
            if (doc && typeof doc === "object" && !Array.isArray(doc))
                return doc;
        } catch (error) {}
        return null;
    }

    function parseError(text, fallback) {
        const raw = String(text || "").trim();
        if (raw.length === 0)
            return fallback;
        const doc = root.parseState(raw);
        if (doc && typeof doc.error === "string"
                && doc.error.trim().length > 0)
            return doc.error.trim();
        return raw;
    }

    function applyFields(doc) {
        if (!doc)
            return;
        if (typeof doc.backend === "string")
            root.backend = doc.backend;
        if (typeof doc.available === "boolean")
            root.available = doc.available;
        if (typeof doc.reason === "string")
            root.reason = doc.reason;
        if (typeof doc.inputMethod === "string")
            root.inputMethod = doc.inputMethod;
        if (typeof doc.activeClientSupportsTextInput === "boolean")
            root.activeClientSupportsTextInput =
                doc.activeClientSupportsTextInput;
        if (doc.visible === true || doc.active === true)
            root.shown = true;
        else if (doc.visible === false && doc.active === false
                && root.inflightAction === "hide")
            root.shown = false;
    }

    function focusSilently(field) {
        if (!field)
            return;
        root.suppressFocusShow = true;
        field.forceActiveFocus();
        root.suppressFocusShow = false;
    }

    function fieldFocused(field) {
        if (!field)
            return;
        root.activeField = field;
        if (root.suppressFocusShow)
            return;
        if (!root.autoShow || !HandheldMode.enabled)
            return;
        root.requestShow();
    }

    function fieldBlurred(field) {
        // null fuerza la limpieza al destruirse el diálogo o el panel.
        if (field && root.activeField !== field)
            return;
        root.activeField = null;
        root.hideSoon();
    }

    // Pulsación pasiva en la ventana: si cae fuera del campo activo oculta
    // el teclado; si vuelve a tocar el campo ya enfocado, lo muestra.
    function notePointerPress(sceneX, sceneY) {
        if (!root.activeField && !root.shown && !root.wanted)
            return;
        if (root.activeField) {
            try {
                const p = root.activeField.mapFromItem(
                    null, sceneX, sceneY);
                if (p.x >= 0 && p.y >= 0
                        && p.x <= root.activeField.width
                        && p.y <= root.activeField.height) {
                    if (root.autoShow && HandheldMode.enabled
                            && root.activeField.activeFocus)
                        root.requestShow();
                    return;
                }
            } catch (error) {}
        }
        root.hideSoon();
    }

    function requestShow() {
        hideTimer.stop();
        root.wanted = true;
        showTimer.restart();
    }

    function requestHide() {
        showTimer.stop();
        hideTimer.stop();
        root.wanted = false;
        root.flush();
    }

    function hideSoon() {
        showTimer.stop();
        root.wanted = false;
        hideTimer.restart();
    }

    function hide() {
        root.requestHide();
    }

    function show() {
        root.requestShow();
    }

    function toggle() {
        if (root.wanted || root.shown)
            root.requestHide();
        else
            root.requestShow();
    }

    function flush() {
        if (root.busy)
            return;
        if (root.wanted === root.applied)
            return;
        if (!root.wanted && !root.shown) {
            root.applied = false;
            return;
        }
        root.busy = true;
        root.lastError = "";
        root.stdoutText = "";
        root.stderrText = "";
        root.inflightAction = root.wanted ? "show" : "hide";
        keyboardProcess.command = [
            "kabuto-wm", "keyboard", root.inflightAction
        ];
        keyboardProcess.running = true;
    }

    function handleExit(exitCode) {
        root.busy = false;
        const action = root.inflightAction;
        root.inflightAction = "";
        const doc = root.parseState(root.stdoutText);
        if (exitCode === 0) {
            root.lastError = "";
            root.applyFields(doc);
            if (action === "show") {
                root.shown = doc
                    ? (doc.visible === true || doc.active === true)
                    : true;
                root.applied = true;
            } else {
                root.shown = false;
                root.applied = false;
            }
        } else {
            root.lastError = root.parseError(root.stderrText,
                action === "show"
                    ? "No se pudo mostrar el teclado virtual."
                    : "No se pudo ocultar el teclado virtual.");
            if (action === "show") {
                root.wanted = false;
                root.applied = false;
                root.shown = false;
            } else {
                root.wanted = true;
                root.applied = true;
                root.shown = true;
            }
        }
        if (!root.busy && root.wanted !== root.applied)
            root.flush();
    }

    Timer {
        id: showTimer
        interval: 80
        repeat: false
        onTriggered: if (root.wanted) root.flush()
    }

    Timer {
        id: hideTimer
        interval: 80
        repeat: false
        onTriggered: root.flush()
    }

    Process {
        id: keyboardProcess
        stdout: StdioCollector {
            onStreamFinished: root.stdoutText = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.stderrText = String(text || "")
        }
        onExited: (exitCode) => root.handleExit(exitCode)
    }
}
