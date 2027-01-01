import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"
import "../music"
import "../music/visualizer"
import "../music/visualizer/lib/color.js" as VizColor
import "../music/visualizer/lib/viz.js" as Viz

/*
  Configs de Kabuto Shell — tablero de apariencia, disposición y escala.

  La tarjeta principal «Apariencia» (AppearancePanel.qml) reúne tres ejes
  independientes:
  - Forma: barra, dock y esquinas (overrides en style.json).
  - Estilo visual: los 44 perfiles de StyleProfiles.js.
  - Paleta: las cinco paletas y el modo automático por hora.

  Debajo queda el tablero operativo: Barra y dock, Batería, Escala, Música
  y Shell. La tarjeta y el tablero se reparten en cuatro pestañas superiores
  (Apariencia, Interfaz, Música y Sistema) para no mostrar todo de golpe.
  Barra y dock abre el panel único BarDockPanel; Batería comparte
  BatterySettings; Escala escribe scale.env y reinicia el servicio; Música
  usa musicSettings; Shell revisa/aplica actualizaciones y los sonidos de
  eventos. Todo el panel vive dentro del Flickable del submenú y usa los
  tokens de Theme.
*/
Flickable {
    id: root

    clip: true
    contentWidth: width
    // Holgura inferior: sin ella el último elemento queda pegado al borde
    // redondeado de la tarjeta al desplazar hasta el final.
    contentHeight: body.implicitHeight + 10
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    // Preferencia compartida con MusicPanel y el visualizador de fondo (la
    // instancia vive en shell.qml).
    property var musicSettings: null
    // La tarjeta Barra y dock es una entrada al panel único "Barra y dock".
    signal openBarDockRequested()

    // Pestañas superiores del panel: separan Apariencia del resto de tarjetas
    // operativas y abren en la sección más usada.
    property string section: "apariencia"
    // Secciones ya visitadas: sus tarjetas se cargan la primera vez que se
    // abren y se conservan después para no recrearlas al volver. Las nunca
    // visitadas no instancian controles ni vistas previas.
    property var visitedSections: ({ apariencia: true })
    readonly property var sectionRows: [
        { key: "apariencia", label: "Apariencia" },
        { key: "interfaz", label: "Interfaz" },
        { key: "musica", label: "Música" },
        { key: "sistema", label: "Sistema" }
    ]
    onSectionChanged: root.contentY = 0

    Connections {
        target: root
        function onSectionChanged() {
            if (root.visitedSections[root.section] === true)
                return;
            const next = {};
            for (const key in root.visitedSections)
                next[key] = true;
            next[root.section] = true;
            root.visitedSections = next;
            root.loadSectionFiles(root.section);
        }
    }

    // Cada sección lee sus archivos de preferencias la primera vez que se
    // abre: al entrar en Configs no se lanzan lecturas que aún no se usan.
    function loadSectionFiles(key) {
        if (key === "interfaz") {
            scaleFile.data();
        } else if (key === "sistema") {
            soundPrefsFile.data();
            clipboardPrefsFile.data();
            kdeGlobalsFile.data();
        }
    }

    Component.onCompleted: {
        if (root.section !== "apariencia")
            root.loadSectionFiles(root.section);
    }

    // Mensaje de error al guardar la escala (el reinicio sólo ocurre si el
    // CLI confirma la escritura).
    property string scaleError: ""
    property var pendingScaleCommand: []
    property var pendingSoundCommand: []
    property var pendingClipboardCommand: []

    readonly property string currentVisualizer: musicSettings
        ? musicSettings.visualizer
        : "vinyl"

    readonly property var visualizerRows: [
        {
            key: "vinyl",
            label: "Vinilo",
            note: "Disco girando con la carátula, como hasta ahora."
        },
        {
            key: "retro",
            label: "Cassette",
            note: "Cassette con carretes y cinta; se muestra en modo compacto."
        }
    ]

    // Los 29 estilos del catálogo de Kabuto (16 base, Rayos, los cinco
    // ambientales y los siete GPU); las claves y descripciones salen de
    // lib/viz.js para que UI y motor no se separen.
    readonly property var desktopVisualizerRows: Viz.styles

    readonly property var vizShapeOptions: root.vizOptionRows(
        Viz.shapeValues, ["Redondeadas", "Planas"])
    readonly property var vizGrowOptions: root.vizOptionRows(
        Viz.growValues, ["Arriba", "Abajo", "Centro", "Izquierda", "Derecha"])
    readonly property var vizFpsOptions: root.vizOptionRows(
        ["30", "45", "60"], ["30", "45", "60"])
    readonly property var vizAuraShapeOptions: root.vizOptionRows(
        Viz.auraShapes, ["Flujo", "Cinta", "Células", "Filamento"])
    readonly property var vizAuraMaterialOptions: root.vizOptionRows(
        Viz.auraMaterials, ["Seda", "Aurora", "Contorno", "Líquido"])
    readonly property var vizAuraEffectOptions: root.vizOptionRows(
        Viz.auraEffects, ["Limpio", "Destello", "Eco", "Prisma", "Fulgor",
                          "Cáustica", "Resplandor"])
    readonly property var vizAuraColorModeOptions: root.vizOptionRows(
        Viz.auraColorModes, ["Flujo", "Espectro", "Pulso", "Fijo"])
    readonly property var vizAuraJoinOptions: root.vizOptionRows(
        Viz.auraJoins, ["Auto", "Separadas"])
    readonly property var vizAuraFlowOptions: root.vizOptionRows(
        Viz.auraFlows, ["Horario", "Antihorario"])
    readonly property var vizAuraProfileOptions: root.vizOptionRows(
        Viz.auraProfiles, ["Plano", "Graves", "Cálido", "Voz", "Agudos",
                           "Sonrisa"])

    // Filas del bloque Campo (aura): todas las perillas del shader, con los
    // mismos rangos que VisualizerOptions de Ryoku (auraDepth en px reales).
    readonly property var vizAuraEnumRows: [
        { key: "auraShape", label: "Movimiento", options: root.vizAuraShapeOptions },
        { key: "auraMaterial", label: "Material", options: root.vizAuraMaterialOptions },
        { key: "auraEffect", label: "Efecto", options: root.vizAuraEffectOptions },
        { key: "auraColorMode", label: "Modo de color", options: root.vizAuraColorModeOptions },
        { key: "auraJoin", label: "Esquinas", options: root.vizAuraJoinOptions },
        { key: "auraFlow", label: "Flujo", options: root.vizAuraFlowOptions },
        { key: "auraProfile", label: "Perfil", options: root.vizAuraProfileOptions }
    ]

    readonly property var vizAuraSliderRows: [
        { key: "auraDepth", label: "Alcance", from: 24, to: 600, step: 1, scale: 1, suffix: " px" },
        { key: "auraThickness", label: "Ancho del cuerpo", from: 5, to: 60, step: 1, scale: 100, suffix: " %" },
        { key: "auraSpan", label: "Tramo", from: 20, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraTaper", label: "Desvanecido", from: 0, to: 50, step: 1, scale: 100, suffix: " %" },
        { key: "auraCornerRadius", label: "Radio de esquina", from: 0, to: 64, step: 1, scale: 1, suffix: " px" },
        { key: "auraCornerBlend", label: "Mezcla de esquina", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraEffectStrength", label: "Fuerza del efecto", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraColorSpeed", label: "Deriva de color", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraOpacity", label: "Opacidad del campo", from: 20, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraBodyOpacity", label: "Opacidad del cuerpo", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraCrestStrength", label: "Cresta", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraGlow", label: "Brillo", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraGlowSpread", label: "Difusión del brillo", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraAudioRange", label: "Rango de audio", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraDetail", label: "Detalle", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraBassDrive", label: "Impulso de graves", from: 0, to: 150, step: 1, scale: 100, suffix: " %" },
        { key: "auraTrebleDrive", label: "Impulso de agudos", from: 0, to: 150, step: 1, scale: 100, suffix: " %" },
        { key: "auraTransient", label: "Golpe transitorio", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraBeatGlow", label: "Brillo de golpe", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraCompression", label: "Compresión", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraSensitivity", label: "Sensibilidad", from: 0, to: 200, step: 1, scale: 100, suffix: " %" },
        { key: "auraMotionSpeed", label: "Velocidad de movimiento", from: 0, to: 300, step: 1, scale: 100, suffix: " %" },
        { key: "auraIdleMotion", label: "Deriva en reposo", from: 0, to: 100, step: 1, scale: 100, suffix: " %" },
        { key: "auraAttack", label: "Ataque", from: 20, to: 300, step: 1, scale: 100, suffix: " %" },
        { key: "auraRelease", label: "Caída", from: 20, to: 300, step: 1, scale: 100, suffix: " %" },
        { key: "auraAccent", label: "Acento del perfil", from: 0, to: 100, step: 1, scale: 100, suffix: " %" }
    ]

    readonly property var vizAuraEdgeRows: [
        { key: "top", label: "Arriba" },
        { key: "right", label: "Derecha" },
        { key: "bottom", label: "Abajo" },
        { key: "left", label: "Izquierda" }
    ]

    // Estado derivado del estilo activo: filas que no aplican se ocultan,
    // igual que en VisualizerOptions de Ryoku.
    readonly property var viz: root.musicSettings
    readonly property string vizStyle: root.viz ? root.viz.desktopVisualizerStyle : "bars"
    readonly property bool vizAura: Viz.isAura(root.vizStyle)
    readonly property bool vizAmbient: Viz.isAmbient(root.vizStyle)
    readonly property bool vizShapeSet: Viz.shapeApplies(root.vizStyle)
    readonly property bool vizGrowSet: Viz.growApplies(root.vizStyle)
    readonly property bool vizPolarSet: Viz.polarApplies(root.vizStyle)
    readonly property bool vizBloomSet: Viz.bloomApplies(root.vizStyle)
    readonly property bool vizSegSet: Viz.segmentsApply(root.vizStyle)
    readonly property bool vizGpu: Viz.isGpu(root.vizStyle)
    readonly property bool vizDensitySet: Viz.densityApplies(root.vizStyle)
    readonly property bool vizSpeedSet: Viz.speedApplies(root.vizStyle)
    readonly property bool vizReflSet: root.viz
        ? Viz.reflectionApplies(root.vizStyle, root.viz.vizGrow) : false
    readonly property var vizThemePrimary: ({
        r: Theme.m3Primary.r, g: Theme.m3Primary.g, b: Theme.m3Primary.b, a: 1
    })

    readonly property real scaleMin: 0.5
    readonly property real scaleMax: 2.0
    readonly property real scaleStep: 0.05
    // Vista previa local mientras se arrastra; -1 muestra el valor guardado.
    property real scalePreview: -1

    // Catálogo de referencia continuo (50–200 %, paso 5 %). La tarjeta ya no
    // pinta chips: el control es ScalePicker y escribe sólo al confirmar.
    readonly property var scaleRows: {
        const rows = [];
        const total = Math.round(
            (root.scaleMax - root.scaleMin) / root.scaleStep);
        for (let i = 0; i <= total; ++i) {
            const value = Math.round(
                (root.scaleMin + i * root.scaleStep) * 100) / 100;
            rows.push({
                key: root.formatScaleKey(value),
                label: Math.round(value * 100) + " %",
                note: root.scaleNote(value)
            });
        }
        return rows;
    }

    readonly property real scaleValue: root.normalizeScale(
        scaleFile.text().trim().replace(/^QT_SCALE_FACTOR=/, ""))

    readonly property real scaleShown: root.scalePreview >= 0
        ? root.scalePreview : root.scaleValue
    readonly property string scaleLabel: Math.round(root.scaleShown * 100) + " %"

    // Chips táctiles de los umbrales de batería. BatterySettings valida
    // igualmente los rangos al recibir el clic; los chips imposibles
    // (crítica >= baja o baja <= crítica) se pintan apagados.
    readonly property var batteryWarningChoices: [15, 20, 25, 30]
    readonly property var batteryCriticalChoices: [5, 10, 15]

    // La escala es una variable de entorno del servicio, no un ajuste de QML:
    // el drop-in de systemd lee este fichero al arrancar. Se escribe atómico
    // para no dejar texto a medias si la shell se reinicia en ese momento.
    // El drop-in se reescribe aquí también porque quien actualice con un
    // simple git pull no habrá pasado por install.sh.
    function noteFor(rows, key) {
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].key === key)
                return rows[i].note;
        }
        return "";
    }

    function labelFor(rows, key) {
        for (let i = 0; i < rows.length; i++) {
            if (rows[i].key === key)
                return rows[i].label;
        }
        return "";
    }

    function vizOptionRows(keys, labels) {
        const out = [];
        for (let i = 0; i < keys.length; i++)
            out.push({ key: String(keys[i]), label: labels[i] || String(keys[i]) });
        return out;
    }

    // Valor numérico actual de una perilla del bloque Campo.
    function vizValueOf(key) {
        if (!root.musicSettings)
            return 0;
        switch (key) {
        case "auraDepth": return root.musicSettings.vizAuraDepth;
        case "auraThickness": return root.musicSettings.vizAuraThickness;
        case "auraSpan": return root.musicSettings.vizAuraSpan;
        case "auraTaper": return root.musicSettings.vizAuraTaper;
        case "auraCornerRadius": return root.musicSettings.vizAuraCornerRadius;
        case "auraCornerBlend": return root.musicSettings.vizAuraCornerBlend;
        case "auraEffectStrength": return root.musicSettings.vizAuraEffectStrength;
        case "auraColorSpeed": return root.musicSettings.vizAuraColorSpeed;
        case "auraOpacity": return root.musicSettings.vizAuraOpacity;
        case "auraBodyOpacity": return root.musicSettings.vizAuraBodyOpacity;
        case "auraCrestStrength": return root.musicSettings.vizAuraCrestStrength;
        case "auraGlow": return root.musicSettings.vizAuraGlow;
        case "auraGlowSpread": return root.musicSettings.vizAuraGlowSpread;
        case "auraAudioRange": return root.musicSettings.vizAuraAudioRange;
        case "auraDetail": return root.musicSettings.vizAuraDetail;
        case "auraBassDrive": return root.musicSettings.vizAuraBassDrive;
        case "auraTrebleDrive": return root.musicSettings.vizAuraTrebleDrive;
        case "auraTransient": return root.musicSettings.vizAuraTransient;
        case "auraBeatGlow": return root.musicSettings.vizAuraBeatGlow;
        case "auraCompression": return root.musicSettings.vizAuraCompression;
        case "auraSensitivity": return root.musicSettings.vizAuraSensitivity;
        case "auraMotionSpeed": return root.musicSettings.vizAuraMotionSpeed;
        case "auraIdleMotion": return root.musicSettings.vizAuraIdleMotion;
        case "auraAttack": return root.musicSettings.vizAuraAttack;
        case "auraRelease": return root.musicSettings.vizAuraRelease;
        case "auraAccent": return root.musicSettings.vizAuraAccent;
        }
        return 0;
    }

    // Valor de texto actual de un desplegable del bloque Campo.
    function vizStringOf(key) {
        if (!root.musicSettings)
            return "";
        switch (key) {
        case "auraShape": return root.musicSettings.vizAuraShape;
        case "auraMaterial": return root.musicSettings.vizAuraMaterial;
        case "auraEffect": return root.musicSettings.vizAuraEffect;
        case "auraColorMode": return root.musicSettings.vizAuraColorMode;
        case "auraJoin": return root.musicSettings.vizAuraJoin;
        case "auraFlow": return root.musicSettings.vizAuraFlow;
        case "auraProfile": return root.musicSettings.vizAuraProfile;
        }
        return "";
    }

    // Al activar el degradado ambos extremos tienen que existir: fija el
    // color base y su gemelo más claro si faltaban, sin hex fijos en QML.
    function ensureVizStops() {
        if (!root.musicSettings)
            return;
        if (!root.musicSettings.vizHasColor) {
            root.musicSettings.setVizColor(
                VizColor.hexOf(root.vizThemePrimary));
        }
        if (!root.musicSettings.vizHasColor2) {
            root.musicSettings.setVizColor2(
                VizColor.hexOf(VizColor.lighter(root.vizThemePrimary, 1.5)));
        }
    }

    function normalizeScale(value) {
        const number = Number(String(value === undefined || value === null
            ? "" : value).trim());
        if (!isFinite(number) || number < root.scaleMin || number > root.scaleMax)
            return 1;
        const steps = Math.round((number - root.scaleMin) / root.scaleStep);
        const snapped = root.scaleMin + steps * root.scaleStep;
        return Math.round(
            Math.max(root.scaleMin, Math.min(root.scaleMax, snapped)) * 100) / 100;
    }

    function formatScaleKey(value) {
        return String(Math.round(root.normalizeScale(value) * 100) / 100);
    }

    function scaleNote(value) {
        const scale = root.normalizeScale(value);
        if (scale < 0.7)
            return "Muy compacta: cabe mucho más en pantallas pequeñas.";
        if (scale < 0.9)
            return "Más compacta sin perder demasiada legibilidad.";
        if (scale < 1)
            return "Ligeramente más pequeña que el tamaño de diseño.";
        if (scale < 1.1)
            return "Tamaño de diseño de la shell.";
        if (scale < 1.3)
            return "Algo más grande, para pantallas de mucha resolución.";
        if (scale <= 1.5)
            return "Grande, para pantallas muy densas o vista amplia.";
        if (scale < 1.9)
            return "Muy grande: pensada para 4K o monitores de alta densidad.";
        return "Tamaño máximo: máximo confort visual en pantallas 4K o mayores.";
    }

    function setScale(key) {
        const wanted = root.normalizeScale(key);
        if (Math.abs(root.scaleValue - wanted) < 0.0001)
            return;
        root.scaleError = "";
        const command = [
            "kabuto-state", "scale",
            ThemeStyle.configDir + "/scale.env",
            ThemeStyle.configDir + "/../systemd/user/"
                + "kabuto-shell.service.d/scale.conf",
            root.formatScaleKey(wanted)
        ];
        if (scaleWriter.running) {
            root.pendingScaleCommand = command;
            return;
        }
        scaleWriter.command = command;
        scaleWriter.running = true;
    }

    // El interruptor de sonidos vive en sound.json: se actualiza con
    // kabuto-state conservando el resto de claves del archivo.
    readonly property bool soundsEnabled: soundPrefsPanel.enabled

    // El tema de sonido lo aplica Plasma en kdeglobals ([Sounds] Theme);
    // la nota del interruptor lo enseña y watchChanges lo mantiene al día.
    // `recore` es el tema propio con el RECORD Signal Pack de ReCord/ReCore.
    readonly property string soundTheme: root.parseSoundTheme(kdeGlobalsFile.text())
    readonly property string soundThemeLabel: root.labelSoundTheme(root.soundTheme)
    // kdeglobals respeta XDG_CONFIG_HOME (KDE/Plasma lo usan) y cae a
    // ~/.config si la variable no está definida.
    readonly property string kdeGlobalsPath: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kdeglobals";
    }

    function labelSoundTheme(id) {
        switch (String(id)) {
        case "recore":
            return "ReCore";
        case "ocean":
            return "Ocean";
        case "oxygen":
            return "Oxygen";
        case "freedesktop":
            return "Freedesktop";
        case "breeze":
            return "Breeze";
        default:
            return String(id);
        }
    }

    function setSoundsEnabled(enabled) {
        if (root.soundsEnabled === enabled)
            return;
        const command = [
            "kabuto-state", "set",
            ThemeStyle.configDir + "/sound.json",
            "enabled", enabled ? "true" : "false"
        ];
        if (soundPrefsWriter.running) {
            root.pendingSoundCommand = command;
            return;
        }
        soundPrefsWriter.command = command;
        soundPrefsWriter.running = true;
    }

    // Historial del portapapeles: el interruptor vive en clipboard.json y lo
    // lee ClipboardHistoryService; el borrado usa kabuto-clipboard para
    // respetar el flock y la escritura atómica del historial.
    readonly property bool clipboardEnabled: clipboardPrefsPanel.enabled
    property string clipboardStatus: ""
    property bool clipboardStatusIsError: false

    function blurVizColorFields() {
        // La tarjeta del visualizador sólo existe al abrir Música.
        const card = visualizerCardLoader.item;
        if (card && typeof card.blurVizColorFields === "function")
            card.blurVizColorFields();
    }

    function setClipboardEnabled(enabled) {
        if (root.clipboardEnabled === enabled)
            return;
        const command = [
            "kabuto-state", "set",
            ThemeStyle.configDir + "/clipboard.json",
            "enabled", enabled ? "true" : "false"
        ];
        if (clipboardPrefsWriter.running) {
            root.pendingClipboardCommand = command;
            return;
        }
        clipboardPrefsWriter.command = command;
        clipboardPrefsWriter.running = true;
    }

    function clearClipboardHistory() {
        if (clipboardClearWriter.running)
            return;
        root.clipboardStatus = "";
        root.clipboardStatusIsError = false;
        clipboardClearWriter.command = ["kabuto-clipboard", "clear"];
        clipboardClearWriter.running = true;
    }

    function parseSoundTheme(text) {
        const lines = String(text).split("\n");
        let inSounds = false;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line === "[Sounds]") {
                inSounds = true;
                continue;
            }
            if (line.startsWith("["))
                inSounds = false;
            if (inSounds && line.startsWith("Theme="))
                return line.slice(6).trim() || "ocean";
        }
        return "ocean";
    }

    function updateStatusText() {
        if (!UpdateStatus.loaded || UpdateStatus.repo === "")
            return "Actualizaciones no disponibles.";
        if (UpdateStatus.state === "checking")
            return "Buscando actualizaciones…";
        if (UpdateStatus.state === "updating")
            return "Actualizando y reiniciando la shell…";
        if (UpdateStatus.dirty) {
            // El actualizador no toca un repo con cambios locales: la
            // sugerencia es reescribirlos (guardarlos o descartarlos)
            // antes de actualizar — hacerlo con ellos puede romper la
            // shell. Los archivos se nombran (basename) para que el
            // usuario identifique qué parche local bloquea.
            const names = UpdateStatus.dirtyFiles.map(function (f) {
                return String(f).split("/").pop();
            }).filter(function (f) {
                return f.length > 0;
            });
            const shown = names.slice(0, 6).join(", ");
            const files = names.length > 6
                ? shown + " y " + (names.length - 6) + " más"
                : shown;
            if (files.length === 0)
                return "Tienes cambios locales: reescríbelos antes de actualizar.";
            return "Cambios locales: " + files +
                ". Reescríbelos antes de actualizar: puede romper la shell.";
        }
        if (UpdateStatus.state === "available")
            return UpdateStatus.pendingText;
        if (UpdateStatus.state === "offline")
            return "Sin conexión; se reintentará sola.";
        if (UpdateStatus.state === "error")
            return "No se pudo actualizar; mira update.log.";
        if (UpdateStatus.state === "uptodate")
            return "Estás al día.";
        return "Se revisa sola cada hora.";
    }

    readonly property bool touchLayout: HandheldMode.enabled
    readonly property real columnGap: root.touchLayout ? 10 : 12
    readonly property real dashboardGap: root.touchLayout ? 12 : 8
    // Interfaz reparte las dos columnas a mitades para que las tarjetas de
    // touch, barra/dock y escala respiren; el resto conserva la columna
    // lateral estrecha de Sistema.
    readonly property real halfColumnWidth: Math.max(0,
        Math.floor((root.width - root.columnGap) / 2))
    readonly property real rightColumnWidth: root.touchLayout
        ? root.width
        : (root.section === "interfaz"
            ? root.halfColumnWidth
            : Math.max(210,
                Math.min(270, (root.width - root.columnGap) * 0.38)))
    readonly property real leftColumnWidth: root.touchLayout
        ? root.width
        : (root.section === "interfaz"
            ? root.halfColumnWidth
            : Math.max(260,
                root.width - root.columnGap - root.rightColumnWidth))
    readonly property real rightColumnX: root.touchLayout
        ? 0
        : root.leftColumnWidth + root.columnGap

    // Secciones plegables del visualizador de audio: la cabecera va fuera
    // del ExpandableBlock (si va dentro, al estar plegado desaparece también
    // la cabecera y no hay forma de abrir las opciones). Arrancan plegadas
    // para descomprimir la tarjeta y se abren con su cabecera.
    property bool vizPlacementExpanded: false
    property bool vizColorExpanded: false
    property bool vizPlaybackExpanded: false
    property bool vizShapeExpanded: false
    property bool vizAuraExpanded: false

    component FoldHeader: StyledSurface {
        id: foldHeader

        property bool open: false

        readonly property bool touchUi: HandheldMode.enabled

        default property alias headerItems: headerRow.data

        signal toggled()

        Layout.fillWidth: true
        implicitHeight: foldHeader.touchUi ? 42 : 32
        radius: foldHeader.touchUi ? 12 : 9
        variant: foldHover.hovered ? "focus" : "chip"
        showBorder: false

        RowLayout {
            id: headerRow

            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 30
            }
            spacing: 6
        }

        LineIcon {
            anchors {
                right: parent.right
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            name: foldHeader.open ? "chevron-up" : "chevron-down"
            size: 15
            color: Theme.iconTint
        }

        HoverHandler {
            id: foldHover
            enabled: !HandheldMode.enabled
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: foldHeader.toggled()
        }
    }

    // Interruptor de avisos de batería en el encabezado de su tarjeta.
    Component {
        id: batteryToggle

        CompactToggle {
            height: 44
            label: "Avisos"
            value: BatterySettings.enabled
            onToggled: BatterySettings.setEnabled(!BatterySettings.enabled)
        }
    }

    // Modo compacto de Música en el encabezado de su tarjeta.
    Component {
        id: musicCompactToggle

        CompactToggle {
            height: 44
            label: "Compacto"
            value: root.musicSettings ? root.musicSettings.compact : false
            available: root.musicSettings !== null
            onToggled: {
                if (root.musicSettings)
                    root.musicSettings.setCompact(!root.musicSettings.compact);
            }
        }
    }

    Column {
        id: body

        width: root.width
        height: implicitHeight
        spacing: 0

        // Pestañas superiores: el tablero no muestra todas las tarjetas a la
        // vez. En escritorio va compacto; en táctil conserva su altura grande.
        Item {
            id: sectionTabsRow

            width: root.width
            height: sectionTabs.height + root.dashboardGap
            implicitHeight: height

            SegmentedChoice {
                id: sectionTabs

                width: body.width
                compact: !root.touchLayout
                options: root.sectionRows
                value: root.section
                onPicked: (key) => root.section = key
            }
        }

        // Apariencia unificada: estilo visual, paleta y perfiles (escenas)
        // comparten una sola tarjeta con tres pestañas claras.
        Item {
            id: appearanceSection

            visible: root.section === "apariencia"
            width: root.width
            height: appearanceCard.height + root.dashboardGap
            implicitHeight: height

            AppearancePanel {
                id: appearanceCard

                x: 0
                y: 0
                width: root.width
                height: implicitHeight
            }
        }

        // Tablero: izquierda con Barra y dock, Música y Batería; derecha con
        // Escala y Shell. Cada tarjeta mide su contenido y el Flickable único
        // del panel hace el resto sin recortar nada.
        Item {
            id: dashboard

            visible: root.section !== "apariencia"
            width: root.width
            // En touch las dos columnas se apilan a ancho completo.
            height: root.touchLayout
                ? leftColumn.implicitHeight + root.dashboardGap
                    + (rightColumn.visible
                        ? rightColumn.implicitHeight + root.dashboardGap
                        : 0)
                : Math.max(leftColumn.implicitHeight,
                    rightColumn.implicitHeight) + root.dashboardGap
            implicitHeight: height

            Column {
                id: leftColumn

                width: root.leftColumnWidth
                spacing: root.dashboardGap

                Text {
                    width: parent.width
                    visible: root.section === "interfaz"
                    text: "Escritorio y entrada"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchLayout ? 11 : 10
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Loader {
                    visible: root.section === "interfaz"
                    active: root.section === "interfaz"
                        || root.visitedSections.interfaz === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: handheldCard
                    visible: root.section === "interfaz"
                    width: parent.width
                    height: implicitHeight
                    title: "Modo touch / handheld"
                    subtitle: HandheldMode.enabled
                        ? "Activo · notch a la "
                            + (HandheldMode.notchLeft
                                ? "izquierda" : "derecha")
                            + (HandheldMode.tiling ? " · mosaico" : "")
                        : "Interfaz táctil desactivada"
                    iconKind: "handheld"

                    contentSpacing: 8

                    SettingSwitch {
                        Layout.fillWidth: true
                        label: "Modo touch/handheld"
                        note: "Interfaz táctil y notch lateral."
                        value: HandheldMode.enabled
                        available: HandheldMode.loaded
                        onToggled: HandheldMode.setEnabled(!HandheldMode.enabled)
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: HandheldMode.enabled
                        text: "Desliza el asa del borde para abrir el notch. Su forma se elige en Apariencia → Forma → Notch táctil."
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: HandheldMode.enabled
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: "Lado del notch"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        SegmentedChoice {
                            // Se mide contra la tarjeta, no contra el panel: en
                            // columnas estrechas debe encogerse sin ocultar la
                            // etiqueta «Lado del notch».
                            Layout.preferredWidth: Math.min(210,
                                Math.max(140, handheldCard.width - 120))
                            Layout.minimumWidth: 140
                            options: [
                                { key: "left", label: "Izquierda" },
                                { key: "right", label: "Derecha" }
                            ]
                            value: HandheldMode.side
                            onPicked: (key) => HandheldMode.setSide(key)
                        }
                    }

                    SettingSwitch {
                        Layout.fillWidth: true
                        label: "Mosaico automático"
                        note: "Organiza ventanas como Hyprland."
                        value: HandheldMode.tiling
                        available: HandheldMode.loaded
                        onToggled: HandheldMode.setTiling(!HandheldMode.tiling)
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: HandheldMode.lastError.length > 0
                        text: HandheldMode.lastError
                        color: Theme.m3Error
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                        }
                    }
                }

                Loader {
                    visible: root.section === "interfaz"
                    active: root.section === "interfaz"
                        || root.visitedSections.interfaz === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: layoutCard
                    visible: root.section === "interfaz"
                    width: parent.width
                    height: implicitHeight
                    title: "Barra y dock"
                    subtitle: "Módulos, posición, ancho y apps del dock"
                    iconKind: "layout"

                    contentSpacing: 8

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: "Modo, posición, monitores, módulos, dock y apps ancladas en un solo panel."
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                    }

                    StyledSurface {
                        id: openBarDockButton
                        Layout.fillWidth: true
                        Layout.preferredHeight: HandheldMode.enabled ? 46 : 38
                        radius: 12
                        variant: openBarDockHover.hovered
                            ? "primaryFocus" : "primary"
                        showBorder: false

                        Text {
                            anchors.centerIn: parent
                            text: "Abrir Barra y dock"
                            color: Theme.surfaceItemColor("primary")
                            font.family: Theme.fontUI
                            font.pixelSize: HandheldMode.enabled ? 13 : 12
                            font.weight: Font.DemiBold
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: openBarDockHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openBarDockRequested()
                        }
                    }
                        }
                    }
                }

                Text {
                    width: parent.width
                    visible: root.section === "musica"
                        || root.section === "sistema"
                    text: "Multimedia y energía"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchLayout ? 11 : 10
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Loader {
                    visible: root.section === "musica"
                    active: root.section === "musica"
                        || root.visitedSections.musica === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: musicCard
                    visible: root.section === "musica"
                    width: parent.width
                    // La tarjeta crece con su contenido: el único
                    // Flickable del panel hace el resto sin
                    // recortar ningún ajuste.
                    height: implicitHeight
                    title: "Música"
                    subtitle: "Visualizador y modo compacto"
                    iconKind: "music"
                    headerAction: musicCompactToggle
                    headerActionWidth: HandheldMode.enabled ? 132 : 104

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        // Vinilo / Cassette: una sola línea compacta (icono
                        // inline + texto), con la misma etiqueta a la izquierda.
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: HandheldMode.enabled ? 40 : 30
                            spacing: 6

                            Text {
                                Layout.preferredWidth: 72
                                Layout.fillHeight: true
                                verticalAlignment: Text.AlignVCenter
                                text: "Estilo"
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Repeater {
                                model: root.visualizerRows

                                delegate: StyledSurface {
                                    id: musicOption

                                    required property var modelData

                                    readonly property bool current:
                                        root.currentVisualizer === musicOption.modelData.key

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: HandheldMode.enabled ? 38 : 28
                                    radius: height / 2
                                    variant: musicOption.current
                                        ? "primary" : "chip"
                                    showBorder: false

                                    Row {
                                        anchors.centerIn: parent
                                        width: Math.max(0, parent.width - 16)
                                        spacing: 5

                                        ConfigIcon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: HandheldMode.enabled ? 16 : 13
                                            height: width
                                            kind: musicOption.modelData.key === "retro"
                                                ? "cassette"
                                                : "vinyl"
                                            color: musicOption.current
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.iconTint
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Math.max(0, parent.width - x)
                                            text: musicOption.modelData.label
                                            color: musicOption.current
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: HandheldMode.enabled ? 12 : 10
                                            font.weight: musicOption.current
                                                ? Font.DemiBold
                                                : Font.Normal
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.musicSettings)
                                                root.musicSettings.setVisualizer(musicOption.modelData.key);
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.noteFor(root.visualizerRows, root.currentVisualizer)
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                        }
                    }
                        }
                    }
                }

                Loader {
                    visible: root.section === "sistema"
                    active: root.section === "sistema"
                        || root.visitedSections.sistema === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: batteryCard
                    visible: root.section === "sistema"
                    width: parent.width
                    height: implicitHeight
                    title: "Batería"
                    subtitle: BatterySettings.enabled
                        ? "Baja " + BatterySettings.warningThreshold
                            + " % · Crítica "
                            + BatterySettings.criticalThreshold + " %"
                        : "Avisos desactivados"
                    glyph: "電"
                    headerAction: batteryToggle
                    headerActionWidth: HandheldMode.enabled ? 120 : 96

                    GridLayout {
                        Layout.fillWidth: true
                        columns: batteryCard.width >= 340 ? 2 : 1
                        columnSpacing: 12
                        rowSpacing: 10

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: "Batería baja · "
                                    + BatterySettings.warningThreshold + " %"
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: root.batteryWarningChoices

                                    delegate: StyledSurface {
                                        id: warningChip

                                        required property int modelData

                                        readonly property bool current:
                                            BatterySettings.warningThreshold
                                                === warningChip.modelData
                                        readonly property bool available:
                                            warningChip.modelData
                                                > BatterySettings.criticalThreshold

                                        Layout.fillWidth: true
                                        Layout.minimumHeight: 36 + (HandheldMode.enabled ? 8 : 0)
                                        Layout.preferredHeight: 36 + (HandheldMode.enabled ? 8 : 0)
                                        height: 36 + (HandheldMode.enabled ? 8 : 0)
                                        radius: HandheldMode.enabled ? 14 : 12
                                        variant: warningChip.current
                                            ? "primary" : "chip"
                                        showBorder: false
                                        opacity: warningChip.available ? 1 : 0.45

                                        Text {
                                            anchors.centerIn: parent
                                            width: parent.width - 4
                                            horizontalAlignment: Text.AlignHCenter
                                            text: warningChip.modelData + " %"
                                            color: warningChip.current
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: HandheldMode.enabled ? 12 : 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: warningChip.available
                                            cursorShape: warningChip.available
                                                ? Qt.PointingHandCursor
                                                : Qt.ArrowCursor
                                            onClicked: {
                                                BatterySettings.setWarningThreshold(
                                                    warningChip.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: "Batería crítica · "
                                    + BatterySettings.criticalThreshold + " %"
                                color: Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: root.batteryCriticalChoices

                                    delegate: StyledSurface {
                                        id: criticalChip

                                        required property int modelData

                                        readonly property bool current:
                                            BatterySettings.criticalThreshold
                                                === criticalChip.modelData
                                        readonly property bool available:
                                            criticalChip.modelData
                                                < BatterySettings.warningThreshold

                                        Layout.fillWidth: true
                                        Layout.minimumHeight: 36 + (HandheldMode.enabled ? 8 : 0)
                                        Layout.preferredHeight: 36 + (HandheldMode.enabled ? 8 : 0)
                                        height: 36 + (HandheldMode.enabled ? 8 : 0)
                                        radius: HandheldMode.enabled ? 14 : 12
                                        variant: criticalChip.current
                                            ? "primary" : "chip"
                                        showBorder: false
                                        opacity: criticalChip.available ? 1 : 0.45

                                        Text {
                                            anchors.centerIn: parent
                                            width: parent.width - 4
                                            horizontalAlignment: Text.AlignHCenter
                                            text: criticalChip.modelData + " %"
                                            color: criticalChip.current
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: HandheldMode.enabled ? 12 : 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            enabled: criticalChip.available
                                            cursorShape: criticalChip.available
                                                ? Qt.PointingHandCursor
                                                : Qt.ArrowCursor
                                            onClicked: {
                                                BatterySettings.setCriticalThreshold(
                                                    criticalChip.modelData);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                        }
                    }
                }
            }

            Column {
                id: rightColumn

                visible: root.section === "interfaz"
                    || root.section === "sistema"
                x: root.rightColumnX
                y: root.touchLayout
                    ? leftColumn.implicitHeight + root.dashboardGap
                    : 0
                width: root.rightColumnWidth
                spacing: root.dashboardGap

                Text {
                    width: parent.width
                    visible: root.section === "interfaz"
                    text: "Pantalla y escala"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchLayout ? 11 : 10
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: root.section === "sistema"
                    text: "Sistema"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchLayout ? 11 : 10
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Loader {
                    visible: root.section === "interfaz"
                    active: root.section === "interfaz"
                        || root.visitedSections.interfaz === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: scaleCard
                    visible: root.section === "interfaz"
                    width: parent.width
                    height: implicitHeight
                    title: "Escala"
                    subtitle: root.labelFor(root.scaleRows,
                            root.formatScaleKey(root.scaleShown))
                        + " · " + root.scaleNote(root.scaleShown)
                    iconKind: "scale"

                    ScalePicker {
                        Layout.fillWidth: true
                        label: "Tamaño de la interfaz"
                        value: root.scaleShown
                        from: 0.5
                        to: 2.0
                        step: 0.05
                        valueScale: 100
                        suffix: " %"
                        onMoved: (value) => root.scalePreview = value
                        onPicked: (value) => root.scalePreview = value
                        onCommitted: (value) => root.setScale(value)
                        onCanceled: root.scalePreview = -1
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.scaleError.length > 0
                            ? root.scaleError
                            : "Se aplica al instante: la shell se reiniciará."
                        color: root.scaleError.length > 0
                            ? Theme.m3Error
                            : Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                        }
                    }
                }

                Loader {
                    visible: root.section === "sistema"
                    active: root.section === "sistema"
                        || root.visitedSections.sistema === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: shellCard
                    visible: root.section === "sistema"
                    width: parent.width
                    height: implicitHeight
                    title: "Shell"
                    subtitle: "Actualización de la shell"
                    glyph: "兜"

                    readonly property bool upToDate:
                        UpdateStatus.loaded && UpdateStatus.repo !== ""
                        && UpdateStatus.state === "uptodate"
                    readonly property bool hasProblem:
                        UpdateStatus.dirty || UpdateStatus.state === "error"
                    readonly property bool canCheck: UpdateStatus.loaded
                        && UpdateStatus.repo !== ""
                        && !UpdateStatus.dirty
                        && UpdateStatus.state !== "updating"

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            // Indicador de estado: al día, problema o revisando.
                            Rectangle {
                                Layout.preferredWidth: HandheldMode.enabled ? 32 : 26
                                Layout.preferredHeight: HandheldMode.enabled ? 32 : 26
                                width: HandheldMode.enabled ? 32 : 26
                                height: width
                                radius: width / 2
                                color: shellCard.upToDate
                                    ? Theme.m3Primary
                                    : shellCard.hasProblem
                                        ? Theme.m3ErrorContainer
                                        : Theme.chipHover

                                Behavior on color {
                                    ColorAnimation { duration: Theme.durFast }
                                }

                                LineIcon {
                                    anchors.centerIn: parent
                                    visible: shellCard.upToDate
                                    name: "check"
                                    size: 15
                                    color: Theme.m3OnPrimary
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !shellCard.upToDate
                                    text: shellCard.hasProblem ? "!" : "…"
                                    color: shellCard.hasProblem
                                        ? Theme.m3OnErrorContainer
                                        : Theme.textDim
                                    font.family: Theme.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: root.updateStatusText()
                                textFormat: Text.PlainText
                                color: UpdateStatus.state === "error"
                                    ? Theme.m3Error
                                    : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11
                                wrapMode: Text.WordWrap
                                elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        // A ancho completo: en la columna estrecha el texto
                        // largo («Actualizar ahora») no deja sitio al estado.
                        StyledSurface {
                            id: updateButton

                            Layout.fillWidth: true
                            Layout.preferredHeight: HandheldMode.enabled ? 44 : 32
                            height: HandheldMode.enabled ? 44 : 32
                            radius: 11
                            variant: UpdateStatus.pending && !UpdateStatus.dirty
                                ? "primary" : "chip"
                            showBorder: false
                            opacity: shellCard.canCheck ? 1 : 0.6

                            Text {
                                id: updateLabel

                                anchors.centerIn: parent
                                width: Math.max(0, parent.width - 16)
                                horizontalAlignment: Text.AlignHCenter
                                text: UpdateStatus.pending && !UpdateStatus.dirty
                                    ? "Actualizar ahora"
                                    : UpdateStatus.state === "updating"
                                        ? "Actualizando…"
                                        : UpdateStatus.state === "checking"
                                            ? "Buscando…"
                                            : "Buscar"
                                color: UpdateStatus.pending && !UpdateStatus.dirty
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: HandheldMode.enabled ? 12 : 11
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: shellCard.canCheck
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (UpdateStatus.pending && !UpdateStatus.dirty)
                                        UpdateStatus.startUpdate();
                                    else
                                        UpdateStatus.refresh();
                                }
                            }
                        }

                        // Sonidos de la shell: el interruptor vive junto a la
                        // tarjeta de actualización; la nota enseña el tema activo.
                        SettingSwitch {
                            Layout.fillWidth: true
                            compact: true
                            label: "Sonidos de eventos"
                            note: "Tema: " + root.soundThemeLabel
                            value: root.soundsEnabled
                            onToggled: root.setSoundsEnabled(!root.soundsEnabled)
                        }
                    }
                        }
                    }
                }

                Text {
                    width: parent.width
                    visible: root.section === "sistema"
                    text: "Datos y privacidad"
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: root.touchLayout ? 11 : 10
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Loader {
                    visible: root.section === "sistema"
                    active: root.section === "sistema"
                        || root.visitedSections.sistema === true
                    width: parent.width
                    sourceComponent: Component {
                        ConfigCard {
                    id: clipboardCard
                    visible: root.section === "sistema"
                    width: parent.width
                    height: implicitHeight
                    title: "Portapapeles"
                    subtitle: "Historial local y privacidad"
                    iconKind: "clipboard"

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        SettingSwitch {
                            Layout.fillWidth: true
                            compact: true
                            label: "Historial del portapapeles"
                            note: root.clipboardEnabled
                                ? "Guardando copias nuevas"
                                : "En pausa; no guarda copias nuevas"
                            value: root.clipboardEnabled
                            onToggled: root.setClipboardEnabled(!root.clipboardEnabled)
                        }

                        StyledSurface {
                            id: clipboardClearButton
                            Layout.fillWidth: true
                            Layout.preferredHeight: HandheldMode.enabled ? 44 : 36
                            height: HandheldMode.enabled ? 44 : 36
                            radius: 12
                            variant: clipboardClearHover.hovered
                                ? "focus" : "chip"
                            showBorder: false

                            Text {
                                anchors.centerIn: parent
                                text: "Borrar historial"
                                color: clipboardClearHover.hovered
                                    ? Theme.m3Error
                                    : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: HandheldMode.enabled ? 13 : 12
                                font.weight: Font.DemiBold
                            }

                            HoverHandler {
                                enabled: !HandheldMode.enabled
                                id: clipboardClearHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !clipboardClearWriter.running
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.clearClipboardHistory()
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: root.clipboardStatus.length > 0
                            text: root.clipboardStatus
                            color: root.clipboardStatusIsError
                                ? Theme.m3Error
                                : Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Con el historial desactivado no se guardan copias nuevas. Lo marcado como sensible por wl-clipboard no se guarda."
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            wrapMode: Text.WordWrap
                            elide: Text.ElideRight
                        }
                    }
                        }
                    }
                }
            }
        }

        // Visualizador de audio de fondo: tarjeta propia a ancho completo
        // para que todos los estilos y perillas quepan y se lean sin recortes.
        Loader {
            id: visualizerCardLoader
            visible: root.section === "musica"
            active: root.section === "musica"
                || root.visitedSections.musica === true
            width: parent.width
            sourceComponent: Component {
                ConfigCard {
            id: visualizerCard

            visible: root.section === "musica"
            width: parent.width
            height: implicitHeight
            title: "Visualizador de audio"
            subtitle: "29 estilos, colocación por pantalla, color, forma y campo aura"
            iconKind: "multimedia"

            function blurVizColorFields() {
                vizColorBaseField.blurInput();
                vizColor2Field.blurInput();
                vizAuraColor2Field.blurInput();
                vizAuraColor3Field.blurInput();
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                // Visualizador de fondo: interruptor maestro y los 29 estilos
                // y ajustes (Ryoku + Rayos + los cinco ambientales).
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    text: "Estilo y ajustes"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }

                SettingSwitch {
                    Layout.fillWidth: true
                    compact: true
                    label: "Visualizador de fondo"
                    note: root.musicSettings && root.musicSettings.desktopVisualizer
                        ? "Activo · " + Viz.labelOf(root.vizStyle)
                        : "Apagado"
                    value: root.musicSettings
                        ? root.musicSettings.desktopVisualizer : false
                    onToggled: {
                        if (root.musicSettings) {
                            root.musicSettings.setDesktopVisualizer(
                                !root.musicSettings.desktopVisualizer);
                        }
                    }
                }

                SettingSwitch {
                    Layout.fillWidth: true
                    compact: true
                    visible: root.musicSettings
                        && root.musicSettings.desktopVisualizer
                    label: "Monitores secundarios"
                    note: ShellLayout.screens.length <= 1
                        ? "Sólo hay un monitor conectado"
                        : (root.musicSettings
                            && root.musicSettings.desktopVisualizerSecondary
                            ? "También en los monitores secundarios"
                            : "Sólo en el monitor principal")
                    value: root.musicSettings
                        ? root.musicSettings.desktopVisualizerSecondary : true
                    available: ShellLayout.screens.length > 1
                    onToggled: {
                        if (root.musicSettings) {
                            root.musicSettings.setDesktopVisualizerSecondary(
                                !root.musicSettings.desktopVisualizerSecondary);
                        }
                    }
                }

                SettingSwitch {
                    Layout.fillWidth: true
                    compact: true
                    label: "Paleta del fondo"
                    note: "Usa los colores extraídos del fondo para los degradados del espectro y el visualizador"
                    value: root.musicSettings
                        ? root.musicSettings.vizWallpaperPalette : true
                    onToggled: {
                        if (root.musicSettings) {
                            root.musicSettings.setVizSetting("wallpaperPalette",
                                !root.musicSettings.vizWallpaperPalette);
                        }
                    }
                }

                ColumnLayout {
                    id: vizControls

                    Layout.fillWidth: true
                    spacing: 4
                    visible: root.musicSettings
                        && root.musicSettings.desktopVisualizer

                    // ── Estilo ───────────────────────────
                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        text: "Estilo"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }

                    GridLayout {
                        id: vizStyleGrid
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 4
                        rowSpacing: 4

                        Repeater {
                            model: root.desktopVisualizerRows

                            delegate: StyledSurface {
                                id: vizStyleChip

                                required property var modelData

                                readonly property bool current:
                                    root.viz
                                    && root.viz.desktopVisualizerStyle
                                        === vizStyleChip.modelData.key

                                Layout.fillWidth: true
                                Layout.preferredHeight: HandheldMode.enabled ? 36 : 26
                                radius: HandheldMode.enabled ? 12 : 9
                                variant: vizStyleChip.current
                                    ? "primary" : "internalbg"
                                showBorder: false

                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 4
                                    horizontalAlignment: Text.AlignHCenter
                                    text: vizStyleChip.modelData.label
                                    color: vizStyleChip.current
                                        ? Theme.surfaceItemColor("primary")
                                        : Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.musicSettings) {
                                            root.musicSettings.setDesktopVisualizerStyle(
                                                vizStyleChip.modelData.key);
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Viz.noteOf(root.vizStyle)
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: root.vizStyle === "frame"
                        text: "El marco ocupa todo el borde de la pantalla; la caja y la colocación no aplican."
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                    }

                    // ── Colocación ───────────────────────
                    FoldHeader {
                        Layout.fillWidth: true
                        visible: !root.vizAura && root.vizStyle !== "frame"
                        open: root.vizPlacementExpanded
                        onToggled: root.vizPlacementExpanded = !root.vizPlacementExpanded

                        Text {
                            Layout.fillWidth: true
                            text: "Colocación"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    ExpandableBlock {
                        Layout.fillWidth: true
                        expanded: root.vizPlacementExpanded
                        visible: !root.vizAura && root.vizStyle !== "frame"

                        ColumnLayout {
                            width: parent.width
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: "La caja se normaliza en cada pantalla: se acomoda al tamaño y resolución de cada monitor."
                                color: Theme.textDim
                                font.family: Theme.fontUI
                                font.pixelSize: 10
                                wrapMode: Text.WordWrap
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Ancho"
                                labelWidth: 70
                                from: 4
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizW * 100 : 100
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.sizeVizBox(v / 100, root.musicSettings.vizH);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.sizeVizBox(v / 100, root.musicSettings.vizH);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Alto"
                                labelWidth: 70
                                from: 3
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizH * 100 : 42
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.sizeVizBox(root.musicSettings.vizW, v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.sizeVizBox(root.musicSettings.vizW, v / 100);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Centro X"
                                labelWidth: 70
                                from: 0
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? (root.viz.vizX + root.viz.vizW / 2) * 100 : 50
                                onMoved: (v) => {
                                    if (root.musicSettings) {
                                        root.musicSettings.moveVizBox(
                                            v / 100 - root.musicSettings.vizW / 2,
                                            root.musicSettings.vizY);
                                    }
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings) {
                                        root.musicSettings.moveVizBox(
                                            v / 100 - root.musicSettings.vizW / 2,
                                            root.musicSettings.vizY);
                                    }
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Centro Y"
                                labelWidth: 70
                                from: 0
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? (root.viz.vizY + root.viz.vizH / 2) * 100 : 79
                                onMoved: (v) => {
                                    if (root.musicSettings) {
                                        root.musicSettings.moveVizBox(
                                            root.musicSettings.vizX,
                                            v / 100 - root.musicSettings.vizH / 2);
                                    }
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings) {
                                        root.musicSettings.moveVizBox(
                                            root.musicSettings.vizX,
                                            v / 100 - root.musicSettings.vizH / 2);
                                    }
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Giro"
                                labelWidth: 70
                                from: -180
                                to: 180
                                step: 1
                                suffix: "°"
                                value: root.viz
                                    ? (root.viz.vizAngle > 180
                                        ? root.viz.vizAngle - 360
                                        : root.viz.vizAngle)
                                    : 0
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.rotateViz(v);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.rotateViz(v);
                                }
                            }

                            GridLayout {
                                id: vizPlaceGrid
                                Layout.fillWidth: true
                                columns: 3
                                columnSpacing: 4
                                rowSpacing: 4

                                Repeater {
                                    model: [
                                        { key: "centre", label: "Centro" },
                                        { key: "square", label: "Cuadrado" },
                                        { key: "fullwidth", label: "Ancho completo" },
                                        { key: "top", label: "Arriba" },
                                        { key: "middle", label: "Medio" },
                                        { key: "bottom", label: "Abajo" }
                                    ]

                                    delegate: StyledSurface {
                                        id: vizPlaceChip

                                        required property var modelData

                                        Layout.fillWidth: true
                                        Layout.preferredHeight: HandheldMode.enabled ? 36 : 26
                                        radius: HandheldMode.enabled ? 12 : 9
                                        variant: "chip"
                                        showBorder: false

                                        Text {
                                            anchors.centerIn: parent
                                            width: parent.width - 4
                                            horizontalAlignment: Text.AlignHCenter
                                            text: vizPlaceChip.modelData.label
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.musicSettings) {
                                                    root.musicSettings.applyVizPlacePreset(
                                                        vizPlaceChip.modelData.key);
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── Color ────────────────────────────
                    FoldHeader {
                        Layout.fillWidth: true
                        open: root.vizColorExpanded
                        onToggled: root.vizColorExpanded = !root.vizColorExpanded

                        Text {
                            Layout.fillWidth: true
                            text: "Color"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    ExpandableBlock {
                        Layout.fillWidth: true
                        expanded: root.vizColorExpanded

                        ColumnLayout {
                            width: parent.width
                            spacing: 4

                            SettingSwitch {
                                Layout.fillWidth: true
                                compact: true
                                visible: !root.vizAura
                            label: "Degradado"
                                note: root.viz && root.viz.vizHasColor && root.viz.vizHasColor2
                                    ? "De la base al segundo color"
                                    : "Actívalo para fijar dos paradas"
                                value: root.viz ? root.viz.vizGradient : false
                                onToggled: {
                                    if (!root.musicSettings)
                                        return;
                                    if (!root.musicSettings.vizGradient)
                                        root.ensureVizStops();
                                    root.musicSettings.setVizGradient(
                                        !root.musicSettings.vizGradient);
                                }
                            }

                            VizHexField {
                                id: vizColorBaseField
                                Layout.fillWidth: true
                                label: "Color base"
                                value: root.viz ? root.viz.vizColor : ""
                                showSwatch: true
                                onCommitted: (value) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizColor(value);
                                }
                            }

                            VizHexField {
                                id: vizColor2Field
                                Layout.fillWidth: true
                                visible: !root.vizAura
                                && (root.viz ? root.viz.vizGradient : false)
                                label: "Segundo color"
                                value: root.viz ? root.viz.vizColor2 : ""
                                showSwatch: true
                                onCommitted: (value) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizColor2(value);
                                }
                            }

                            VizHexField {
                                id: vizAuraColor2Field
                                Layout.fillWidth: true
                                visible: root.vizAura
                                label: "Campo 2"
                                value: root.viz ? root.viz.vizAuraColor2 : ""
                                showSwatch: true
                                onCommitted: (value) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizAuraColor2(value);
                                }
                            }

                            VizHexField {
                                id: vizAuraColor3Field
                                Layout.fillWidth: true
                                visible: root.vizAura
                                label: "Campo 3"
                                value: root.viz ? root.viz.vizAuraColor3 : ""
                                showSwatch: true
                                onCommitted: (value) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizAuraColor3(value);
                                }
                            }

                            StyledSurface {
                                id: vizAutoColor

                                Layout.fillWidth: true
                                Layout.preferredHeight: HandheldMode.enabled ? 38 : 28
                                visible: root.viz && (root.viz.vizHasColor
                                    || (root.vizAura
                                        && (root.viz.vizHasAura2
                                            || root.viz.vizHasAura3)))
                                radius: 9
                                variant: autoColorHover.hovered
                                    ? "focus" : "chip"
                                showBorder: false

                                Text {
                                    anchors.centerIn: parent
                                    text: "Seguir la paleta del tema"
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: autoColorHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.blurVizColorFields();
                                        if (root.musicSettings)
                                            root.musicSettings.clearVizColor();
                                    }
                                }
                            }
                        }
                    }

                    // ── Reproducción ─────────────────────
                    FoldHeader {
                        Layout.fillWidth: true
                        open: root.vizPlaybackExpanded
                        onToggled: root.vizPlaybackExpanded = !root.vizPlaybackExpanded

                        Text {
                            Layout.fillWidth: true
                            text: "Reproducción"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    ExpandableBlock {
                        Layout.fillWidth: true
                        expanded: root.vizPlaybackExpanded

                        ColumnLayout {
                            width: parent.width
                            spacing: 4

                            SettingSwitch {
                                Layout.fillWidth: true
                                compact: true
                                label: "Onda en silencio"
                                note: "Deja una onda mínima cuando no suena nada."
                                value: root.viz ? root.viz.vizIdleWave : true
                                onToggled: {
                                    if (root.musicSettings) {
                                        root.musicSettings.setVizSetting("idleWave",
                                            !root.musicSettings.vizIdleWave);
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    Layout.preferredWidth: 84
                                    text: "Fotogramas"
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                SegmentedChoice {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    compact: true
                                    options: root.vizFpsOptions
                                    value: root.viz ? String(root.viz.vizFps) : "60"
                                    onPicked: (key) => {
                                        if (root.musicSettings)
                                            root.musicSettings.setVizSetting("fps", key);
                                    }
                                }
                            }

                            SettingSwitch {
                                Layout.fillWidth: true
                                compact: true
                                label: "Adaptativo"
                                note: "Baja los fps si la shell se sobrecarga."
                                value: root.viz ? root.viz.vizAdaptive : true
                                onToggled: {
                                    if (root.musicSettings) {
                                        root.musicSettings.setVizSetting("adaptive",
                                            !root.musicSettings.vizAdaptive);
                                    }
                                }
                            }
                        }
                    }

                    // ── Forma ────────────────────────────
                    FoldHeader {
                        Layout.fillWidth: true
                        open: root.vizShapeExpanded
                        onToggled: root.vizShapeExpanded = !root.vizShapeExpanded

                        Text {
                            Layout.fillWidth: true
                            text: "Forma"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    ExpandableBlock {
                        Layout.fillWidth: true
                        expanded: root.vizShapeExpanded

                        ColumnLayout {
                            width: parent.width
                            spacing: 4

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: !root.vizAura && !root.vizAmbient
                                    && (!root.vizGpu
                                        || root.vizStyle === "glassSolid"
                                        || root.vizStyle === "glassSegments")
                                label: "Bandas"
                                labelWidth: 96
                                from: root.vizStyle === "petals" ? 4 : 16
                                to: 128
                                step: 1
                                suffix: ""
                                value: root.viz ? root.viz.vizBars : 64
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("bars", v);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("bars", v);
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                visible: root.vizShapeSet
                                // La lista del desplegable flota sobre los
                                // deslizadores siguientes: toda la fila sube.
                                z: 10

                                Text {
                                    Layout.preferredWidth: 96
                                    text: "Esquinas"
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                DropdownChoice {
                                    Layout.fillWidth: true
                                    compact: true
                                    options: root.vizShapeOptions
                                    value: root.viz ? root.viz.vizShape : "rounded"
                                    onPicked: (key) => {
                                        if (root.musicSettings)
                                            root.musicSettings.setVizSetting("shape", key);
                                    }
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.vizSegSet
                                label: "Segmentos"
                                labelWidth: 96
                                from: 3
                                to: 24
                                step: 1
                                suffix: ""
                                value: root.viz ? root.viz.vizSegments : 10
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("segments", v);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("segments", v);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.viz
                                    ? Viz.thicknessApplies(root.vizStyle)
                                    : root.vizShapeSet
                                label: "Grosor"
                                labelWidth: 96
                                from: 20
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizThickness * 100 : 58
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("thickness", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("thickness", v / 100);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.vizDensitySet
                                label: root.vizStyle === "lava"
                                    ? "Escala" : "Densidad"
                                labelWidth: 96
                                from: 15
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz
                                    ? root.viz.vizDensity * 100 : 60
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("density", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("density", v / 100);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.vizSpeedSet
                                label: "Velocidad"
                                labelWidth: 96
                                from: 25
                                to: 200
                                step: 1
                                suffix: " %"
                                value: root.viz
                                    ? root.viz.vizSpeed * 100 : 100
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("speed", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("speed", v / 100);
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                visible: root.vizGrowSet
                                z: 10

                                Text {
                                    Layout.preferredWidth: 96
                                    text: "Crecimiento"
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                DropdownChoice {
                                    Layout.fillWidth: true
                                    compact: true
                                    options: root.vizGrowOptions
                                    value: root.viz ? root.viz.vizGrow : "up"
                                    onPicked: (key) => {
                                        if (root.musicSettings)
                                            root.musicSettings.setVizSetting("grow", key);
                                    }
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.vizPolarSet
                                label: "Rotación"
                                labelWidth: 96
                                from: -30
                                to: 30
                                step: 1
                                suffix: "°"
                                value: root.viz ? root.viz.vizSpin : 0
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("spin", v);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("spin", v);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.vizReflSet
                                label: "Reflejo"
                                labelWidth: 96
                                from: 0
                                to: 30
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizReflection * 100 : 10
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("reflection", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("reflection", v / 100);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                visible: root.vizBloomSet
                                label: "Brillo"
                                labelWidth: 96
                                from: 0
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizBloom * 100 : 60
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("bloom", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("bloom", v / 100);
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 3
                                columnSpacing: 4
                                rowSpacing: 4

                                StyledSurface {
                                    id: vizMirrorChip

                                    readonly property bool current:
                                        root.viz && root.viz.vizMirror
                                    visible: root.vizStyle !== "frame"
                                        && root.vizStyle !== "lightning"
                                        && root.vizStyle !== "aura"
                                        && !root.vizAmbient
                                        && (!root.vizGpu
                                            || root.vizStyle === "glassSegments")
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: HandheldMode.enabled ? 36 : 26
                                    radius: HandheldMode.enabled ? 12 : 9
                                    variant: vizMirrorChip.current
                                        ? "primary" : "internalbg"
                                    showBorder: false

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Espejo"
                                        color: vizMirrorChip.current
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.musicSettings)
                                                root.musicSettings.toggleVizMirror();
                                        }
                                    }
                                }

                                StyledSurface {
                                    id: vizPeaksChip

                                    readonly property bool current:
                                        root.viz && root.viz.vizPeaks
                                    visible: root.viz ? Viz.peaksApply(root.vizStyle) : false
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: HandheldMode.enabled ? 36 : 26
                                    radius: HandheldMode.enabled ? 12 : 9
                                    variant: vizPeaksChip.current
                                        ? "primary" : "internalbg"
                                    showBorder: false

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Picos"
                                        color: vizPeaksChip.current
                                            ? Theme.surfaceItemColor("primary")
                                            : Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.musicSettings)
                                                root.musicSettings.toggleVizPeaks();
                                        }
                                    }
                                }

                                StyledSurface {
                                    id: vizFlipChip

                                    visible: root.vizStyle !== "frame"
                                        && root.vizStyle !== "lightning"
                                        && !root.vizAmbient
                                        && !root.vizGpu
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: HandheldMode.enabled ? 36 : 26
                                    radius: HandheldMode.enabled ? 12 : 9
                                    variant: "internalbg"
                                    showBorder: false

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Voltear"
                                        color: Theme.text
                                        font.family: Theme.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.musicSettings)
                                                root.musicSettings.flipVisualizer();
                                        }
                                    }
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Ganancia"
                                labelWidth: 96
                                from: 50
                                to: 200
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizGain * 100 : 100
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("gain", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("gain", v / 100);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Suavizado"
                                labelWidth: 96
                                from: 0
                                to: 100
                                step: 1
                                suffix: " %"
                                value: root.viz ? root.viz.vizSmoothing * 100 : 50
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("smoothing", v / 100);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("smoothing", v / 100);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Inclinación X"
                                labelWidth: 96
                                from: -35
                                to: 35
                                step: 1
                                suffix: "°"
                                value: root.viz ? root.viz.vizTiltX : 0
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("tiltX", v);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("tiltX", v);
                                }
                            }

                            SettingSlider {
                                Layout.fillWidth: true
                                compact: true
                                label: "Inclinación Y"
                                labelWidth: 96
                                from: -35
                                to: 35
                                step: 1
                                suffix: "°"
                                value: root.viz ? root.viz.vizTiltY : 0
                                onMoved: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("tiltY", v);
                                }
                                onCommitted: (v) => {
                                    if (root.musicSettings)
                                        root.musicSettings.setVizSetting("tiltY", v);
                                }
                            }

                            StyledSurface {
                                id: vizLevelChip

                                Layout.fillWidth: true
                                Layout.preferredHeight: HandheldMode.enabled ? 38 : 28
                                radius: HandheldMode.enabled ? 12 : 9
                                variant: levelHover.hovered
                                    ? "focus" : "internalbg"
                                showBorder: false

                                Text {
                                    anchors.centerIn: parent
                                    text: "Nivelar inclinación"
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }

                                HoverHandler {
                                    enabled: !HandheldMode.enabled
                                    id: levelHover
                                    cursorShape: Qt.PointingHandCursor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.musicSettings)
                                            root.musicSettings.levelVizTilt();
                                    }
                                }
                            }
                        }
                    }

                    // ── Campo (aura) ─────────────────────
                    FoldHeader {
                        Layout.fillWidth: true
                        visible: root.vizAura
                        open: root.vizAuraExpanded
                        onToggled: root.vizAuraExpanded = !root.vizAuraExpanded

                        Text {
                            Layout.fillWidth: true
                            text: "Campo"
                            color: Theme.textDim
                            font.family: Theme.fontUI
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }
                    }

                    ExpandableBlock {
                        Layout.fillWidth: true
                        expanded: root.vizAuraExpanded
                        visible: root.vizAura

                        ColumnLayout {
                            width: parent.width
                            spacing: 4

                            GridLayout {
                                id: vizAuraEdgeGrid
                                Layout.fillWidth: true
                                columns: 4
                                columnSpacing: 4
                                rowSpacing: 4

                                Repeater {
                                    model: root.vizAuraEdgeRows

                                    delegate: StyledSurface {
                                        id: vizEdgeChip

                                        required property var modelData

                                        readonly property bool current:
                                            root.viz
                                            && root.viz.hasAuraEdge(vizEdgeChip.modelData.key)

                                        Layout.fillWidth: true
                                        Layout.preferredHeight: HandheldMode.enabled ? 36 : 26
                                        radius: HandheldMode.enabled ? 12 : 9
                                        variant: vizEdgeChip.current
                                            ? "primary" : "internalbg"
                                        showBorder: false

                                        Text {
                                            anchors.centerIn: parent
                                            width: parent.width - 4
                                            horizontalAlignment: Text.AlignHCenter
                                            text: vizEdgeChip.modelData.label
                                            color: vizEdgeChip.current
                                                ? Theme.surfaceItemColor("primary")
                                                : Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.musicSettings) {
                                                    root.musicSettings.toggleAuraEdge(
                                                        vizEdgeChip.modelData.key);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            GridLayout {
                                id: vizAuraEnumGrid
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 12
                                rowSpacing: 4
                                // El desplegable de una fila debe quedar por
                                // encima de las filas siguientes y de los
                                // deslizadores que vienen después.
                                z: 10

                                Repeater {
                                    model: root.vizAuraEnumRows

                                    delegate: RowLayout {
                                        id: vizEnumRow

                                        required property var modelData

                                        Layout.fillWidth: true
                                        spacing: 6
                                        z: vizEnumDropdown.open ? 30 : 0

                                        Text {
                                            Layout.preferredWidth: 104
                                            text: vizEnumRow.modelData.label
                                            color: Theme.text
                                            font.family: Theme.fontUI
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }

                                        DropdownChoice {
                                            id: vizEnumDropdown
                                            Layout.fillWidth: true
                                            compact: true
                                            options: vizEnumRow.modelData.options
                                            value: root.vizStringOf(vizEnumRow.modelData.key)
                                            onPicked: (key) => {
                                                if (root.musicSettings) {
                                                    root.musicSettings.setVizSetting(
                                                        vizEnumRow.modelData.key, key);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Repeater {
                                model: root.vizAuraSliderRows

                                delegate: SettingSlider {
                                    id: vizAuraSlider

                                    required property var modelData

                                    Layout.fillWidth: true
                                    compact: true
                                    label: vizAuraSlider.modelData.label
                                    labelWidth: 152
                                    from: vizAuraSlider.modelData.from
                                    to: vizAuraSlider.modelData.to
                                    step: vizAuraSlider.modelData.step
                                    suffix: vizAuraSlider.modelData.suffix
                                    value: root.vizValueOf(vizAuraSlider.modelData.key)
                                        * vizAuraSlider.modelData.scale
                                    onMoved: (v) => {
                                        if (root.musicSettings) {
                                            root.musicSettings.setVizSetting(
                                                vizAuraSlider.modelData.key,
                                                v / vizAuraSlider.modelData.scale);
                                        }
                                    }
                                    onCommitted: (v) => {
                                        if (root.musicSettings) {
                                            root.musicSettings.setVizSetting(
                                                vizAuraSlider.modelData.key,
                                                v / vizAuraSlider.modelData.scale);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
                }
            }
        }
    }

    FileView {
        id: scaleFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: ThemeStyle.configDir + "/scale.env"
        watchChanges: true
        printErrors: false
        onFileChanged: {
            reload();
            root.scalePreview = -1;
        }
    }

    Process {
        id: scaleWriter
        onExited: (exitCode) => {
            if (root.pendingScaleCommand
                    && root.pendingScaleCommand.length > 0) {
                scaleWriter.command = root.pendingScaleCommand;
                root.pendingScaleCommand = [];
                scaleWriter.running = true;
                return;
            }
            if (exitCode === 0) {
                scaleFile.reload();
                root.scalePreview = -1;
                shellRestart.running = true;
                return;
            }
            root.scalePreview = -1;
            root.scaleError = "No se pudo guardar la escala.";
        }
    }

    FileView {
        id: soundPrefsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: ThemeStyle.configDir + "/sound.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: soundPrefsPanel
            property bool enabled: true
        }
    }

    Process {
        id: soundPrefsWriter
        onExited: {
            if (root.pendingSoundCommand
                    && root.pendingSoundCommand.length > 0) {
                soundPrefsWriter.command = root.pendingSoundCommand;
                root.pendingSoundCommand = [];
                soundPrefsWriter.running = true;
                return;
            }
            soundPrefsFile.reload();
        }
    }

    FileView {
        id: clipboardPrefsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: ThemeStyle.configDir + "/clipboard.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: clipboardPrefsPanel.enabled = true

        JsonAdapter {
            id: clipboardPrefsPanel
            property bool enabled: true
        }
    }

    Process {
        id: clipboardPrefsWriter
        onExited: {
            if (root.pendingClipboardCommand
                    && root.pendingClipboardCommand.length > 0) {
                clipboardPrefsWriter.command = root.pendingClipboardCommand;
                root.pendingClipboardCommand = [];
                clipboardPrefsWriter.running = true;
                return;
            }
            clipboardPrefsFile.reload();
        }
    }

    Process {
        id: clipboardClearWriter
        onExited: (exitCode) => {
            if (exitCode === 0) {
                root.clipboardStatus = "Historial borrado.";
                root.clipboardStatusIsError = false;
            } else {
                root.clipboardStatus = "No se pudo borrar el historial.";
                root.clipboardStatusIsError = true;
            }
            clipboardConfirmTimer.restart();
        }
    }

    Timer {
        id: clipboardConfirmTimer
        interval: 2600
        repeat: false
        onTriggered: {
            root.clipboardStatus = "";
            root.clipboardStatusIsError = false;
        }
    }

    FileView {
        id: kdeGlobalsFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: root.kdeGlobalsPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    // El reinicio va desacoplado en su propia sesión (setsid): si muriera con
    // la shell no llegaría a relanzarla. QML nunca habla con systemd: el
    // reinicio (y daemon-reload) lo hace el binario Go `kabuto restart`,
    // que respeta KABUTO_NO_SYSTEMCTL.
    Process {
        id: shellRestart
        command: ["setsid", "kabuto", "restart"]
    }
}
