pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

/*
  Filtros de pantalla de Kabuto Shell.

  Estado persistente gestionado por el backend Go
  (`kabuto-wm screen-filter`), guardado en
  ~/.config/kabuto/screen-filter.json. El backend genera un perfil ICC por
  filtro y lo aplica a cada salida mediante kscreen-doctor (gestión de color
  de KWin); QML no habla con KWin.

  La UI actualiza su estado de forma optimista y envía las escrituras en una
  cola serializada: mientras una llamada está en vuelo, los cambios nuevos se
  acumulan en `pendingValues` y se envían juntos al terminar (con un pequeño
  debounce para los deslizadores). La respuesta del backend se aplica cuando
  no hay cambios más recientes, para reflejar los presets canónicos y los
  clamps. Si el backend falta, la carga reintenta con acotación y la UI sigue
  siendo usable con los valores por defecto.

  Rangos canónicos:
  - intensity 0..2; temperature -1..1; brightness -0.5..0.5;
    contrast 0.2..2; saturation 0..2; gamma 0.4..2.2;
    grayscale/invert/sepia/hdr/tintStrength 0..1;
    chroma 0..0.02; tintColor #rrggbb.
*/
Item {
    id: root
    visible: false

    readonly property var presets: [
        { key: "none", label: "Ninguno", note: "Sin filtro de pantalla." },
        { key: "nightlight", label: "Luz cálida", note: "Luz cálida suave para la noche." },
        { key: "eyecare", label: "Cuidado ocular", note: "Tono cálido suave y contraste ligero para leer." },
        { key: "cool", label: "Frío", note: "Balance frío para pantallas muy cálidas." },
        { key: "grayscale", label: "Escala de grises", note: "Escala de grises con algo de contraste." },
        { key: "invert", label: "Invertir", note: "Invierte todos los colores de la pantalla." },
        { key: "sepia", label: "Sepia", note: "Papel envejecido cálido." },
        { key: "contrast", label: "Alto contraste", note: "Alto contraste para texto y detalles." },
        { key: "hdr", label: "HDR", note: "Curva S HDR con un punto extra de saturación." },
        { key: "chroma", label: "Cromático", note: "Realce cromático RGB sutil (rojo/azul)." },
        { key: "vivid", label: "Vívido", note: "Saturación y contraste vivos." },
        { key: "noir", label: "Noir", note: "Blanco y negro duro con contraste alto." },
        { key: "amber", label: "Ámbar", note: "Ámbar cálido de terminal clásico." },
        { key: "matrix", label: "Matriz", note: "Tinte verde de pantalla de fósforo." },
        { key: "custom", label: "Personalizado", note: "Parámetros propios; conserva lo que ya tengas." }
    ]

    property bool enabled: false
    property string preset: "none"
    property real intensity: 1.0
    property real temperature: 0.0
    property real brightness: 0.0
    property real contrast: 1.0
    property real saturation: 1.0
    property real gamma: 1.0
    property real grayscale: 0.0
    property real invert: 0.0
    property real sepia: 0.0
    property real chroma: 0.0
    property real hdr: 0.0
    property real tintStrength: 0.0
    property string tintColor: root.defaultTintColor()

    property bool loaded: false
    property bool writing: false
    property bool writeQueued: false
    property string lastError: ""
    property string writerStdout: ""
    property string attemptError: ""
    property string loaderStdout: ""
    property string loadError: ""
    property int retryAttempts: 0
    property int loaderRetryAttempts: 0
    property int revision: 0
    property int inflightRevision: -1
    property var pendingValues: ({})
    property bool pendingOff: false
    property bool pendingApply: false
    property bool lastSentOff: false
    property bool lastSentApply: false
    property var lastSentAssignments: ({})
    property bool startupSyncDone: false

    // Al arrancar la shell se ejecuta un --apply por la misma cola que las
    // escrituras del usuario: si el filtro está activo regenera el perfil ICC
    // y lo reaplica a las salidas actuales; si está apagado, el backend
    // restaura/limpia restos de un apagado fallido (sin coste si no hay nada).
    function reconcileOnStartup() {
        if (root.startupSyncDone || !root.loaded)
            return;
        root.startupSyncDone = true;
        if (root.revision > 0 || root.hasPendingChanges()) {
            root.flushWrite();
            return;
        }
        root.pendingApply = true;
        root.flushWrite();
    }

    function definitionFor(key) {
        const wanted = String(key === undefined || key === null
            ? "" : key).toLowerCase();
        for (let i = 0; i < root.presets.length; ++i) {
            if (root.presets[i].key === wanted)
                return root.presets[i];
        }
        return null;
    }

    function labelFor(key) {
        const item = root.definitionFor(key);
        return item ? item.label : "Personalizado";
    }

    function noteFor(key) {
        const item = root.definitionFor(key);
        return item ? item.note : "";
    }

    function defaultTintColor() {
        const palette = Theme.m3Colors;
        const white = palette ? String(palette.white || "") : "";
        const normalized = root.normalizeTintColor(white);
        if (normalized.length > 0)
            return normalized;
        const fallback = Theme.m3OnSurface;
        function channel(value) {
            const number = Number(value);
            const safe = isFinite(number)
                ? Math.max(0, Math.min(1, number)) : 0;
            const byte = Math.round(safe * 255);
            return (byte < 16 ? "0" : "") + byte.toString(16);
        }
        return "#" + channel(fallback.r) + channel(fallback.g)
            + channel(fallback.b);
    }

    function normalizeTintColor(value) {
        let text = String(value === undefined || value === null
            ? "" : value).trim().toLowerCase();
        if (text.length > 0 && text.charAt(0) !== "#")
            text = "#" + text;
        return /^#[0-9a-f]{6}$/.test(text) ? text : "";
    }

    function boolValue(value, fallback) {
        if (value === true || value === 1)
            return true;
        if (value === false || value === 0)
            return false;
        const text = String(value === undefined || value === null
            ? "" : value).trim().toLowerCase();
        if (text === "true" || text === "1" || text === "yes" || text === "on")
            return true;
        if (text === "false" || text === "0" || text === "no" || text === "off")
            return false;
        return fallback;
    }

    function numberValue(value, fallback) {
        if (value === null || value === undefined || value === "")
            return fallback;
        const parsed = Number(value);
        return isFinite(parsed) ? parsed : fallback;
    }

    function clampNumber(value, min, max, fallback) {
        const number = root.numberValue(value, fallback);
        return Math.round(Math.max(min, Math.min(max, number)) * 10000) / 10000;
    }

    function formatNumber(value) {
        const rounded = Math.round(Number(value) * 10000) / 10000;
        return String(rounded);
    }

    function formatBool(value) {
        return value === true ? "true" : "false";
    }

    function neutralState() {
        return {
            enabled: false,
            preset: "none",
            intensity: 1.0,
            temperature: 0.0,
            brightness: 0.0,
            contrast: 1.0,
            saturation: 1.0,
            gamma: 1.0,
            grayscale: 0.0,
            invert: 0.0,
            sepia: 0.0,
            chroma: 0.0,
            hdr: 0.0,
            tintStrength: 0.0,
            tintColor: root.defaultTintColor()
        };
    }

    function parsePayload(text) {
        let data = {};
        const raw = String(text || "").trim();
        if (raw.length > 0) {
            try {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed))
                    data = parsed;
            } catch (error) {
                data = {};
            }
        }
        let preset = String(data.preset === undefined || data.preset === null
            ? "none" : data.preset).trim().toLowerCase();
        if (!root.definitionFor(preset))
            preset = "none";
        if (preset === "none")
            return root.neutralState();
        return {
            enabled: root.boolValue(data.enabled, true),
            preset: preset,
            intensity: root.clampNumber(data.intensity, 0, 2, 1.0),
            temperature: root.clampNumber(data.temperature, -1, 1, 0.0),
            brightness: root.clampNumber(data.brightness, -0.5, 0.5, 0.0),
            contrast: root.clampNumber(data.contrast, 0.2, 2, 1.0),
            saturation: root.clampNumber(data.saturation, 0, 2, 1.0),
            gamma: root.clampNumber(data.gamma, 0.4, 2.2, 1.0),
            grayscale: root.clampNumber(data.grayscale, 0, 1, 0.0),
            invert: root.clampNumber(data.invert, 0, 1, 0.0),
            sepia: root.clampNumber(data.sepia, 0, 1, 0.0),
            chroma: root.clampNumber(data.chroma, 0, 0.02, 0.0),
            hdr: root.clampNumber(data.hdr, 0, 1, 0.0),
            tintStrength: root.clampNumber(data.tintStrength, 0, 1, 0.0),
            tintColor: root.normalizeTintColor(data.tintColor)
                || root.defaultTintColor()
        };
    }

    function applyState(state) {
        root.enabled = state.enabled === true;
        root.preset = state.preset;
        root.intensity = state.intensity;
        root.temperature = state.temperature;
        root.brightness = state.brightness;
        root.contrast = state.contrast;
        root.saturation = state.saturation;
        root.gamma = state.gamma;
        root.grayscale = state.grayscale;
        root.invert = state.invert;
        root.sepia = state.sepia;
        root.chroma = state.chroma;
        root.hdr = state.hdr;
        root.tintStrength = state.tintStrength;
        root.tintColor = state.tintColor;
    }

    function applyPayload(text) {
        root.applyState(root.parsePayload(text));
    }

    function hasPendingChanges() {
        return root.pendingOff || root.pendingApply
            || Object.keys(root.pendingValues).length > 0;
    }

    // Conserva la intención optimista del usuario sobre el estado cargado:
    // sólo se superponen las claves cuyos cambios aún no se han enviado.
    function overlayPendingValues(state) {
        if (root.pendingOff)
            return root.neutralState();
        let base = state && typeof state === "object" && !Array.isArray(state)
            ? Object.assign({}, state) : root.neutralState();
        const values = root.pendingValues || {};
        const own = function(key) {
            return Object.prototype.hasOwnProperty.call(values, key);
        };
        let presetAssigned = "";
        if (own("preset")) {
            const rawPreset = String(values.preset === undefined
                || values.preset === null ? "" : values.preset)
                .trim().toLowerCase();
            const preset = root.definitionFor(rawPreset);
            if (preset) {
                presetAssigned = preset.key;
                if (preset.key === "none") {
                    base = root.neutralState();
                    base.preset = "none";
                    base.enabled = false;
                } else {
                    base.preset = preset.key;
                    base.enabled = true;
                }
            }
        }
        const numericRanges = {
            intensity: [0, 2],
            temperature: [-1, 1],
            brightness: [-0.5, 0.5],
            contrast: [0.2, 2],
            saturation: [0, 2],
            gamma: [0.4, 2.2],
            grayscale: [0, 1],
            invert: [0, 1],
            sepia: [0, 1],
            chroma: [0, 0.02],
            hdr: [0, 1],
            tintStrength: [0, 1]
        };
        const numericKeys = Object.keys(numericRanges);
        let hasOption = false;
        for (let i = 0; i < numericKeys.length; ++i) {
            const key = numericKeys[i];
            if (!own(key))
                continue;
            hasOption = true;
            const range = numericRanges[key];
            base[key] = root.clampNumber(values[key], range[0], range[1],
                base[key]);
        }
        if (own("tintColor")) {
            const color = root.normalizeTintColor(values.tintColor);
            if (color.length > 0) {
                base.tintColor = color;
                hasOption = true;
            }
        }
        if (hasOption && (!own("preset") || presetAssigned === "none"))
            base.preset = "custom";
        if (own("enabled")) {
            base.enabled = root.boolValue(values.enabled, base.enabled);
            if (base.enabled && base.preset === "none")
                base.preset = "custom";
        }
        return base;
    }

    function queueAssignments(assignments, immediate) {
        const pending = {};
        for (const key in root.pendingValues)
            pending[key] = root.pendingValues[key];
        for (const key in assignments)
            pending[key] = assignments[key];
        root.pendingValues = pending;
        root.pendingOff = false;
        root.retryAttempts = 0;
        retryTimer.stop();
        root.writeQueued = true;
        root.lastError = "";
        if (immediate) {
            debounceTimer.stop();
            root.flushWrite();
        } else {
            debounceTimer.restart();
        }
    }

    function flushWrite() {
        if (!root.loaded || root.writing)
            return;
        const keys = Object.keys(root.pendingValues);
        if (!root.pendingOff && !root.pendingApply && keys.length === 0)
            return;

        const sentOff = root.pendingOff;
        let sentApply = false;
        const sentAssignments = {};
        const args = ["kabuto-wm", "screen-filter"];
        if (sentOff) {
            args.push("--off");
        } else if (keys.length > 0) {
            args.push("--set");
            keys.sort();
            for (let i = 0; i < keys.length; ++i) {
                const key = keys[i];
                sentAssignments[key] = root.pendingValues[key];
                args.push(key + "=" + root.pendingValues[key]);
            }
        } else {
            args.push("--apply");
            sentApply = true;
        }

        root.lastSentOff = sentOff;
        root.lastSentApply = sentApply;
        root.lastSentAssignments = sentAssignments;
        root.pendingOff = false;
        root.pendingApply = false;
        root.pendingValues = ({});
        root.writeQueued = false;
        root.writing = true;
        root.inflightRevision = root.revision;
        root.attemptError = "";
        root.writerStdout = "";
        writer.command = args;
        writer.running = true;
    }

    function retryPendingWrite() {
        if (!root.loaded || root.writing || root.pendingOff || root.pendingApply
                || Object.keys(root.pendingValues).length > 0)
            return;
        if (root.retryAttempts >= 2)
            return;
        root.retryAttempts += 1;
        if (root.lastSentOff) {
            root.pendingOff = true;
        } else if (root.lastSentApply) {
            root.pendingApply = true;
        } else {
            const restored = {};
            for (const key in root.lastSentAssignments)
                restored[key] = root.lastSentAssignments[key];
            if (Object.keys(restored).length === 0)
                return;
            root.pendingValues = restored;
        }
        retryTimer.restart();
    }

    function setEnabled(value) {
        const next = value === true;
        if (root.enabled === next)
            return false;
        root.enabled = next;
        root.revision += 1;
        if (next && root.preset === "none")
            root.preset = "custom";
        root.queueAssignments({ enabled: root.formatBool(next) }, true);
        return true;
    }

    function setPreset(key) {
        const normalized = String(key === undefined || key === null
            ? "" : key).trim().toLowerCase();
        if (!root.definitionFor(normalized))
            return false;
        root.preset = normalized;
        root.revision += 1;
        if (normalized === "none") {
            root.applyState(root.neutralState());
        } else {
            root.enabled = true;
        }
        // Elegir un preset descarta cualquier ajuste suelto que aún esperaba
        // su debounce: el preset es la última intención del usuario y, en
        // particular, "none" no debe arrastrar un enabled=true rezagado que
        // el backend convertiría en un filtro personalizado activo.
        root.pendingValues = ({});
        root.pendingApply = false;
        root.queueAssignments({ preset: normalized }, true);
        return true;
    }

    function clearFilter() {
        root.revision += 1;
        root.applyState(root.neutralState());
        root.pendingValues = ({});
        root.pendingOff = true;
        root.pendingApply = false;
        root.retryAttempts = 0;
        retryTimer.stop();
        root.writeQueued = true;
        root.lastError = "";
        debounceTimer.stop();
        root.flushWrite();
        return true;
    }

    function reset() {
        return root.clearFilter();
    }

    function optionClamp(key, value) {
        switch (key) {
        case "intensity":
            return root.clampNumber(value, 0, 2, root.intensity);
        case "temperature":
            return root.clampNumber(value, -1, 1, root.temperature);
        case "brightness":
            return root.clampNumber(value, -0.5, 0.5, root.brightness);
        case "contrast":
            return root.clampNumber(value, 0.2, 2, root.contrast);
        case "saturation":
            return root.clampNumber(value, 0, 2, root.saturation);
        case "gamma":
            return root.clampNumber(value, 0.4, 2.2, root.gamma);
        case "grayscale":
            return root.clampNumber(value, 0, 1, root.grayscale);
        case "invert":
            return root.clampNumber(value, 0, 1, root.invert);
        case "sepia":
            return root.clampNumber(value, 0, 1, root.sepia);
        case "chroma":
            return root.clampNumber(value, 0, 0.02, root.chroma);
        case "hdr":
            return root.clampNumber(value, 0, 1, root.hdr);
        case "tintStrength":
            return root.clampNumber(value, 0, 1, root.tintStrength);
        default:
            return null;
        }
    }

    function setOption(key, value) {
        if (key === "enabled")
            return root.setEnabled(value === true);
        if (key === "preset")
            return root.setPreset(value);

        let formatted = "";
        if (key === "tintColor") {
            const color = root.normalizeTintColor(value);
            if (color.length === 0)
                return false;
            if (root.tintColor === color)
                return false;
            root.tintColor = color;
            formatted = color;
        } else {
            const clamped = root.optionClamp(key, value);
            if (clamped === null)
                return false;
            switch (key) {
            case "intensity": if (root.intensity === clamped) return false; break;
            case "temperature": if (root.temperature === clamped) return false; break;
            case "brightness": if (root.brightness === clamped) return false; break;
            case "contrast": if (root.contrast === clamped) return false; break;
            case "saturation": if (root.saturation === clamped) return false; break;
            case "gamma": if (root.gamma === clamped) return false; break;
            case "grayscale": if (root.grayscale === clamped) return false; break;
            case "invert": if (root.invert === clamped) return false; break;
            case "sepia": if (root.sepia === clamped) return false; break;
            case "chroma": if (root.chroma === clamped) return false; break;
            case "hdr": if (root.hdr === clamped) return false; break;
            case "tintStrength": if (root.tintStrength === clamped) return false; break;
            }
            switch (key) {
            case "intensity": root.intensity = clamped; break;
            case "temperature": root.temperature = clamped; break;
            case "brightness": root.brightness = clamped; break;
            case "contrast": root.contrast = clamped; break;
            case "saturation": root.saturation = clamped; break;
            case "gamma": root.gamma = clamped; break;
            case "grayscale": root.grayscale = clamped; break;
            case "invert": root.invert = clamped; break;
            case "sepia": root.sepia = clamped; break;
            case "chroma": root.chroma = clamped; break;
            case "hdr": root.hdr = clamped; break;
            case "tintStrength": root.tintStrength = clamped; break;
            }
            formatted = root.formatNumber(clamped);
        }

        root.revision += 1;
        const wasEnabled = root.enabled;
        if (root.preset !== "custom")
            root.preset = "custom";
        if (!root.enabled)
            root.enabled = true;
        const assignments = {};
        assignments[key] = formatted;
        if (!wasEnabled)
            assignments.enabled = "true";
        root.queueAssignments(assignments, false);
        return true;
    }

    function setIntensity(value) { return root.setOption("intensity", value); }
    function setTemperature(value) { return root.setOption("temperature", value); }
    function setBrightness(value) { return root.setOption("brightness", value); }
    function setContrast(value) { return root.setOption("contrast", value); }
    function setSaturation(value) { return root.setOption("saturation", value); }
    function setGamma(value) { return root.setOption("gamma", value); }
    function setGrayscale(value) { return root.setOption("grayscale", value); }
    function setInvert(value) { return root.setOption("invert", value); }
    function setSepia(value) { return root.setOption("sepia", value); }
    function setChroma(value) { return root.setOption("chroma", value); }
    function setHdr(value) { return root.setOption("hdr", value); }
    function setTintStrength(value) { return root.setOption("tintStrength", value); }
    function setTintColor(value) { return root.setOption("tintColor", value); }

    Timer {
        id: startupSyncTimer
        interval: 250
        repeat: false
        onTriggered: root.reconcileOnStartup()
    }

    Timer {
        id: debounceTimer
        interval: 60
        repeat: false
        onTriggered: root.flushWrite()
    }

    Timer {
        id: retryTimer
        interval: 1200
        repeat: false
        onTriggered: root.flushWrite()
    }

    Timer {
        id: loaderRetryTimer
        repeat: false
        onTriggered: {
            if (root.loaded)
                return;
            root.loaderStdout = "";
            root.loadError = "";
            loader.running = true;
        }
    }

    Process {
        id: loader
        running: true
        command: ["kabuto-wm", "screen-filter"]
        stdout: StdioCollector {
            onStreamFinished: root.loaderStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0) {
                    root.loadError = message;
                    if (!root.loaded)
                        root.lastError = message;
                }
            }
        }
        onExited: (exitCode) => {
            if (root.loaded)
                return;
            const payload = root.loaderStdout;
            root.loaderStdout = "";
            if (exitCode === 0 && payload.trim().length > 0) {
                root.loadError = "";
                root.lastError = "";
                const hadLocalChanges = root.revision > 0
                    || root.hasPendingChanges();
                if (hadLocalChanges) {
                    // El usuario tocó controles antes de terminar la carga:
                    // superponer su intención al estado del backend y enviarla.
                    const loadedState = root.parsePayload(payload);
                    root.applyState(root.overlayPendingValues(loadedState));
                    root.loaded = true;
                    root.startupSyncDone = true;
                    root.flushWrite();
                } else {
                    root.applyPayload(payload);
                    root.loaded = true;
                    startupSyncTimer.restart();
                }
                return;
            }
            root.lastError = root.loadError.length > 0
                ? root.loadError
                : "No se pudo leer la configuración de filtros de pantalla";
            if (root.loaderRetryAttempts < 3) {
                root.loaderRetryAttempts += 1;
                loaderRetryTimer.interval = Math.min(
                    1000 * Math.pow(2, root.loaderRetryAttempts), 30000);
                loaderRetryTimer.restart();
            }
        }
    }

    Process {
        id: writer
        stdout: StdioCollector {
            onStreamFinished: root.writerStdout = String(text || "")
        }
        stderr: StdioCollector {
            onStreamFinished: root.attemptError = String(text || "").trim()
        }
        onExited: (exitCode) => {
            root.writing = false;
            const message = root.attemptError;
            const payload = root.writerStdout;
            root.attemptError = "";
            root.writerStdout = "";
            const hasPending = root.pendingOff || root.pendingApply
                || Object.keys(root.pendingValues).length > 0;
            if (exitCode === 0) {
                root.retryAttempts = 0;
                root.lastError = "";
                if (!hasPending && root.inflightRevision === root.revision
                        && payload.trim().length > 0)
                    root.applyPayload(payload);
                root.flushWrite();
            } else {
                root.lastError = message.length > 0
                    ? message : "No se pudo aplicar el filtro de pantalla";
                if (!hasPending && root.inflightRevision === root.revision) {
                    root.retryPendingWrite();
                } else {
                    root.flushWrite();
                }
            }
        }
    }
}
