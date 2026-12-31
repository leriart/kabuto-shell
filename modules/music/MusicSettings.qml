import Quickshell
import Quickshell.Io
import QtQuick
import "visualizer/lib/color.js" as VisualizerColor
import "visualizer/lib/viz.js" as Viz

/*
  Recuerda el modo compacto de la categoría Música y todos los ajustes del
  visualizador de fondo.

  El fichero es un JSON que crece sobre el contrato anterior:
  {"compact": true, "visualizer": "vinyl", "desktopVisualizer": false,
   "desktopVisualizerStyle": "bars", "desktopVisualizerSecondary": true,
   ...todos los ajustes del visualizador...}.
  Vive en ~/.config/kabuto/music-panel.json (preferencia del usuario) y se
  escribe de forma atómica (a un .tmp y renombrando). Si existe una copia
  antigua en la caché (~/.cache/kabuto/music-panel.json) se migra la primera
  vez que falta la configuración, como en PanelSettings.qml.

  Los ajustes del visualizador conservan los nombres de Ryoku (GPL-3.0, ver
  CONTRIBUTING.md) con prefijo `viz` para no chocar con propiedades
  de Item (`x`, `y`, `visible`…) y para dejar intactas las claves históricas
  `desktopVisualizer` y `desktopVisualizerStyle`. Los estilos antiguos `waves`
  y `solid` se leen como `wave` y `bars`; `circle` como `orb`.
*/
Item {
    id: root
    visible: false

    readonly property string settingsDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg + "/kabuto"
            : Quickshell.env("HOME") + "/.config/kabuto";
    }
    readonly property string settingsPath: settingsDir + "/music-panel.json"
    readonly property string legacyPath: {
        const xdg = Quickshell.env("XDG_CACHE_HOME");
        return (xdg && xdg.length > 0 ? xdg : Quickshell.env("HOME") + "/.cache")
            + "/kabuto/music-panel.json";
    }

    // Modo compacto actual. Cambiarlo guarda la elección.
    property bool compact: false

    // Visualizador del modo compacto: "vinyl" (disco) o "retro" (cassette).
    property string visualizer: "vinyl"

    // Visualizador de fondo a pantalla completa en cada monitor (shell.qml
    // crea una instancia por pantalla). Se apaga o se enciende desde
    // Configs > Visualizador de audio.
    property bool desktopVisualizer: false

    // Mostrar el visualizador también en monitores secundarios; apagado
    // queda sólo en el monitor principal.
    property bool desktopVisualizerSecondary: true

    // Estilo del visualizador de fondo: los 16 base (bars, split, dots,
    // segments, wave, ribbon, curtain, line, helix, sparks, frame, radial, orb,
    // spiral, petals, aura), Rayos (lightning), los cinco ambientales (swell,
    // led, aurora, embers, sparkles) y los siete GPU. Los valores viejos
    // waves/solid/circle se aceptan como alias.
    property string desktopVisualizerStyle: "bars"

    // ── Ajustes del visualizador de fondo (instancia única) ───────────────
    property string vizShape: "rounded"
    property int vizBars: 64
    property real vizThickness: 0.58
    property real vizBloom: 0.6
    property real vizReflection: 0.1
    property bool vizIdleWave: true
    property bool vizMirror: false
    property int vizSegments: 10
    property real vizGain: 1.0
    property real vizSmoothing: 0.5
    // Densidad (lluvia digital, escala de Lava) y velocidad de animación de
    // los estilos GPU del visualizador.
    property real vizDensity: 0.6
    property real vizSpeed: 1.0
    property bool vizPeaks: false
    property real vizSpin: 0
    // Caja de colocación en fracciones del monitor (0..1).
    property real vizX: 0
    property real vizY: 0.58
    property real vizW: 1
    property real vizH: 0.42
    property string vizGrow: "up"
    property real vizAngle: 0
    property real vizTiltX: 0
    property real vizTiltY: 0
    // Color personalizado (#rrggbb) o vacío para seguir la paleta del tema.
    property string vizColor: ""
    property string vizColor2: ""
    property bool vizGradient: false
    // Usa la paleta rica extraída del fondo (swatches) en los degradados del
    // espectro y del visualizador cuando no hay colores personalizados.
    property bool vizWallpaperPalette: true
    // Presupuesto global del visualizador.
    property int vizFps: 60
    property bool vizAdaptive: true

    // Campo de borde `aura`: bordes activos como lista separada por comas y
    // todos los controles del shader/campo con los defaults de Ryoku.
    property string vizAuraEdges: "left,right"
    property real vizAuraDepth: 180
    property real vizAuraSpan: 1.0
    property real vizAuraTaper: 0.14
    property real vizAuraCornerRadius: 24
    property string vizAuraJoin: "auto"
    property real vizAuraCornerBlend: 0.55
    property string vizAuraFlow: "clockwise"
    property string vizAuraMaterial: "silk"
    property string vizAuraShape: "flow"
    property string vizAuraEffect: "clean"
    property real vizAuraEffectStrength: 0.38
    property string vizAuraColorMode: "flow"
    property real vizAuraColorSpeed: 0.35
    property string vizAuraColor2: ""
    property string vizAuraColor3: ""
    property real vizAuraOpacity: 1.0
    property real vizAuraBodyOpacity: 0.32
    property real vizAuraCrestStrength: 0.9
    property real vizAuraGlow: 0.52
    property real vizAuraGlowSpread: 0.48
    property real vizAuraAudioRange: 0.78
    property real vizAuraThickness: 0.22
    property real vizAuraDetail: 0.42
    property real vizAuraBassDrive: 0.88
    property real vizAuraTrebleDrive: 0.68
    property real vizAuraTransient: 0.9
    property real vizAuraBeatGlow: 0.64
    property real vizAuraCompression: 0.12
    property real vizAuraMotionSpeed: 1.0
    property real vizAuraIdleMotion: 0.14
    property real vizAuraAttack: 1.05
    property real vizAuraRelease: 0.82
    property string vizAuraProfile: "flat"
    property real vizAuraAccent: 0.7
    property real vizAuraSensitivity: 0.72

    readonly property bool vizHasColor: /^#[0-9a-fA-F]{6}$/.test(root.vizColor)
    readonly property bool vizHasColor2: /^#[0-9a-fA-F]{6}$/.test(root.vizColor2)
    readonly property bool vizHasAura2: /^#[0-9a-fA-F]{6}$/.test(root.vizAuraColor2)
    readonly property bool vizHasAura3: /^#[0-9a-fA-F]{6}$/.test(root.vizAuraColor3)
    readonly property bool vizIsAura: root.desktopVisualizerStyle === "aura"
    readonly property bool vizIsAmbient: Viz.isAmbient(root.desktopVisualizerStyle)

    // Estado para el selector de Configs: "off" o el estilo activo.
    readonly property string desktopVisualizerMode:
        root.desktopVisualizer ? root.desktopVisualizerStyle : "off"

    // Objeto plano que consume VizItem en DesktopVisualizer/VisualizerView.
    // Lee cada propiedad del root para que la vinculación reaccione a
    // cualquier cambio de ajuste.
    readonly property var desktopVisualizerConfig: ({
        "style": root.desktopVisualizerStyle,
        "shape": root.vizShape,
        "bars": root.vizBars,
        "thickness": root.vizThickness,
        "bloom": root.vizBloom,
        "reflection": root.vizReflection,
        "idleWave": root.vizIdleWave,
        "mirror": root.vizMirror,
        "segments": root.vizSegments,
        "gain": root.vizGain,
        "smoothing": root.vizSmoothing,
        "density": root.vizDensity,
        "speed": root.vizSpeed,
        "peaks": root.vizPeaks,
        "spin": root.vizSpin,
        "x": root.vizX,
        "y": root.vizY,
        "w": root.vizW,
        "h": root.vizH,
        "grow": root.vizGrow,
        "angle": root.vizAngle,
        "tiltX": root.vizTiltX,
        "tiltY": root.vizTiltY,
        "color": root.vizColor,
        "color2": root.vizColor2,
        "gradient": root.vizGradient,
        "wallpaperPalette": root.vizWallpaperPalette,
        "fps": root.vizFps,
        "adaptive": root.vizAdaptive,
        "auraEdges": Viz.edgesFromString(root.vizAuraEdges),
        "auraDepth": root.vizAuraDepth,
        "auraSpan": root.vizAuraSpan,
        "auraTaper": root.vizAuraTaper,
        "auraCornerRadius": root.vizAuraCornerRadius,
        "auraJoin": root.vizAuraJoin,
        "auraCornerBlend": root.vizAuraCornerBlend,
        "auraFlow": root.vizAuraFlow,
        "auraMaterial": root.vizAuraMaterial,
        "auraShape": root.vizAuraShape,
        "auraEffect": root.vizAuraEffect,
        "auraEffectStrength": root.vizAuraEffectStrength,
        "auraColorMode": root.vizAuraColorMode,
        "auraColorSpeed": root.vizAuraColorSpeed,
        "auraColor2": root.vizAuraColor2,
        "auraColor3": root.vizAuraColor3,
        "auraOpacity": root.vizAuraOpacity,
        "auraBodyOpacity": root.vizAuraBodyOpacity,
        "auraCrestStrength": root.vizAuraCrestStrength,
        "auraGlow": root.vizAuraGlow,
        "auraGlowSpread": root.vizAuraGlowSpread,
        "auraAudioRange": root.vizAuraAudioRange,
        "auraThickness": root.vizAuraThickness,
        "auraDetail": root.vizAuraDetail,
        "auraBassDrive": root.vizAuraBassDrive,
        "auraTrebleDrive": root.vizAuraTrebleDrive,
        "auraTransient": root.vizAuraTransient,
        "auraBeatGlow": root.vizAuraBeatGlow,
        "auraCompression": root.vizAuraCompression,
        "auraMotionSpeed": root.vizAuraMotionSpeed,
        "auraIdleMotion": root.vizAuraIdleMotion,
        "auraAttack": root.vizAuraAttack,
        "auraRelease": root.vizAuraRelease,
        "auraProfile": root.vizAuraProfile,
        "auraAccent": root.vizAuraAccent,
        "auraSensitivity": root.vizAuraSensitivity
    })

    // true cuando ya se leyó el fichero: antes de eso no se guarda nada,
    // para no pisar la preferencia con el valor por defecto.
    property bool loaded: false
    property bool legacyRequested: false
    // `ensureFile` (kabuto-state ensure de la config) no arranca hasta
    // resolver la lectura: si creara antes el fichero con defaults taparía
    // una copia legacy válida en la caché. Ver handleMissingConfig().
    property bool loadSettled: false
    property bool ensureRequested: false

    onCompactChanged: save()
    onVisualizerChanged: save()
    onDesktopVisualizerChanged: save()
    onDesktopVisualizerStyleChanged: save()
    onDesktopVisualizerSecondaryChanged: save()
    onVizWallpaperPaletteChanged: scheduleSave()

    // Los deslizadores cambian muchos ajustes seguidos: los ajustes nuevos se
    // agrupan 120 ms antes de escribir, manteniendo el mismo writeAdapter
    // atómico. Las claves históricas siguen guardando al momento.
    Timer {
        id: saveTimer
        interval: 120
        repeat: false
        onTriggered: root.save()
    }

    function scheduleSave() {
        if (!root.loaded)
            return;
        saveTimer.restart();
    }

    // Cambia el modo compacto desde el panel. Si el valor no cambia no hace
    // nada, así la carga inicial no reescribe el fichero.
    function setCompact(value) {
        if (root.compact === value)
            return;

        root.compact = value;
    }

    // Cambia el visualizador compacto: "vinyl" o "retro".
    function setVisualizer(value) {
        if (value !== "vinyl" && value !== "retro")
            return;
        if (root.visualizer === value)
            return;

        root.visualizer = value;
    }

    // Enciende o apaga el visualizador de fondo.
    function setDesktopVisualizer(value) {
        if (root.desktopVisualizer === value)
            return;

        root.desktopVisualizer = value;
    }

    // Decide si el fondo también se dibuja en monitores secundarios.
    function setDesktopVisualizerSecondary(value) {
        if (root.desktopVisualizerSecondary === value)
            return;

        root.desktopVisualizerSecondary = value;
    }

    function canonicalStyle(value) {
        if (value === "waves")
            return "wave";
        if (value === "solid")
            return "bars";
        if (value === "circle")
            return "orb";
        return Viz.knownStyles.indexOf("" + value) >= 0 ? ("" + value) : "";
    }

    // Cambia la forma del visualizador de fondo: los 29 estilos del catálogo
    // (16 de Ryoku, Rayos y los cinco ambientales) y alias antiguos.
    function setDesktopVisualizerStyle(value) {
        var style = root.canonicalStyle(value);
        if (style === "")
            return;
        if (root.desktopVisualizerStyle === style)
            return;

        root.desktopVisualizerStyle = style;
        if (style !== "petals" && root.vizBars < 16) {
            root.vizBars = 16;
            scheduleSave();
        }
    }

    // Selector de Configs: "off" o cualquier estilo.
    function setDesktopVisualizerMode(value) {
        if (value === "off") {
            root.setDesktopVisualizer(false);
            return;
        }
        var style = root.canonicalStyle(value);
        if (style === "")
            return;
        root.setDesktopVisualizerStyle(style);
        root.setDesktopVisualizer(true);
    }

    // ── Setters de ajustes del visualizador ───────────────────────────────
    // Un único punto de entrada con clave para los deslizadores y selectores
    // de la UI; valida y recorta cada campo como Ryoku.
    function setVizSetting(key, value) {
        switch (key) {
        case "shape":
            root.vizShape = Viz.oneOf("" + value, Viz.shapeValues, "rounded");
            break;
        case "bars":
            root.vizBars = Viz.clampBars(root.desktopVisualizerStyle, value);
            break;
        case "thickness":
            root.vizThickness = Viz.clampThickness(value);
            break;
        case "bloom":
            root.vizBloom = Viz.clampBloom(value);
            break;
        case "reflection":
            root.vizReflection = Viz.clampReflection(value);
            break;
        case "idleWave":
            root.vizIdleWave = value === true;
            break;
        case "mirror":
            root.vizMirror = value === true;
            break;
        case "segments":
            root.vizSegments = Viz.clampSegments(value);
            break;
        case "gain":
            root.vizGain = Viz.clampGain(value);
            break;
        case "smoothing":
            root.vizSmoothing = Viz.clampSmoothing(value);
            break;
        case "density":
            root.vizDensity = Viz.clampDensity(value);
            break;
        case "speed":
            root.vizSpeed = Viz.clampSpeed(value);
            break;
        case "peaks":
            root.vizPeaks = value === true;
            break;
        case "spin":
            root.vizSpin = Viz.clampSpin(value);
            break;
        case "x":
            root.moveVizBox(Number(value), root.vizY);
            break;
        case "y":
            root.moveVizBox(root.vizX, Number(value));
            break;
        case "w":
            root.sizeVizBox(Number(value), root.vizH);
            break;
        case "h":
            root.sizeVizBox(root.vizW, Number(value));
            break;
        case "grow":
            root.vizGrow = Viz.oneOf("" + value, Viz.growValues, "up");
            break;
        case "angle":
            root.vizAngle = Viz.clampAngle(value);
            break;
        case "tiltX":
            root.vizTiltX = Viz.clampTilt(value);
            break;
        case "tiltY":
            root.vizTiltY = Viz.clampTilt(value);
            break;
        case "gradient":
            root.vizGradient = value === true;
            break;
        case "wallpaperPalette":
            root.vizWallpaperPalette = value === true;
            break;
        case "fps": {
            var f = Math.round(Number(value));
            if (!isFinite(f))
                f = 60;
            root.vizFps = f <= 37 ? 30 : (f <= 52 ? 45 : 60);
            break;
        }
        case "adaptive":
            root.vizAdaptive = value === true;
            break;
        case "color":
        case "color2":
        case "auraColor2":
        case "auraColor3": {
            var text = (value === undefined || value === null) ? "" : ("" + value);
            var hex = text.trim() === "" ? "" : VisualizerColor.normalizeHex(text);
            if (text.trim() !== "" && hex === "")
                return;
            if (key === "color") root.vizColor = hex;
            else if (key === "color2") root.vizColor2 = hex;
            else if (key === "auraColor2") root.vizAuraColor2 = hex;
            else root.vizAuraColor3 = hex;
            break;
        }
        case "auraEdges": {
            var edges = (typeof value === "string")
                ? value
                : (value && typeof value.length === "number"
                    ? Array.prototype.join.call(value, ",") : "left,right");
            root.vizAuraEdges = Viz.edgesToString(Viz.edgesFromString(edges));
            break;
        }
        case "auraDepth":
            root.vizAuraDepth = Viz.clampDepth(value);
            break;
        case "auraSpan":
            root.vizAuraSpan = Viz.clampNumber(value, 0.2, 1, 1);
            break;
        case "auraTaper":
            root.vizAuraTaper = Viz.clampNumber(value, 0, 0.5, 0.14);
            break;
        case "auraCornerRadius":
            root.vizAuraCornerRadius = Viz.clampNumber(value, 0, 64, 24);
            break;
        case "auraJoin":
            root.vizAuraJoin = Viz.oneOf("" + value, Viz.auraJoins, "auto");
            break;
        case "auraCornerBlend":
            root.vizAuraCornerBlend = Viz.clampNumber(value, 0, 1, 0.55);
            break;
        case "auraFlow":
            root.vizAuraFlow = Viz.oneOf("" + value, Viz.auraFlows, "clockwise");
            break;
        case "auraMaterial":
            root.vizAuraMaterial = Viz.oneOf("" + value, Viz.auraMaterials, "silk");
            break;
        case "auraShape":
            root.vizAuraShape = Viz.oneOf("" + value, Viz.auraShapes, "flow");
            break;
        case "auraEffect":
            root.vizAuraEffect = Viz.oneOf("" + value, Viz.auraEffects, "clean");
            break;
        case "auraEffectStrength":
            root.vizAuraEffectStrength = Viz.clampNumber(value, 0, 1, 0.38);
            break;
        case "auraColorMode":
            root.vizAuraColorMode = Viz.oneOf("" + value, Viz.auraColorModes, "flow");
            break;
        case "auraColorSpeed":
            root.vizAuraColorSpeed = Viz.clampNumber(value, 0, 1, 0.35);
            break;
        case "auraOpacity":
            root.vizAuraOpacity = Viz.clampNumber(value, 0.2, 1, 1);
            break;
        case "auraBodyOpacity":
            root.vizAuraBodyOpacity = Viz.clampNumber(value, 0, 1, 0.32);
            break;
        case "auraCrestStrength":
            root.vizAuraCrestStrength = Viz.clampNumber(value, 0, 1, 0.9);
            break;
        case "auraGlow":
            root.vizAuraGlow = Viz.clampNumber(value, 0, 1, 0.52);
            break;
        case "auraGlowSpread":
            root.vizAuraGlowSpread = Viz.clampNumber(value, 0, 1, 0.48);
            break;
        case "auraAudioRange":
            root.vizAuraAudioRange = Viz.clampNumber(value, 0, 1, 0.78);
            break;
        case "auraThickness":
            root.vizAuraThickness = Viz.clampNumber(value, 0.05, 0.6, 0.22);
            break;
        case "auraDetail":
            root.vizAuraDetail = Viz.clampNumber(value, 0, 1, 0.42);
            break;
        case "auraBassDrive":
            root.vizAuraBassDrive = Viz.clampNumber(value, 0, 1.5, 0.88);
            break;
        case "auraTrebleDrive":
            root.vizAuraTrebleDrive = Viz.clampNumber(value, 0, 1.5, 0.68);
            break;
        case "auraTransient":
            root.vizAuraTransient = Viz.clampNumber(value, 0, 1, 0.9);
            break;
        case "auraBeatGlow":
            root.vizAuraBeatGlow = Viz.clampNumber(value, 0, 1, 0.64);
            break;
        case "auraCompression":
            root.vizAuraCompression = Viz.clampNumber(value, 0, 1, 0.12);
            break;
        case "auraMotionSpeed":
            root.vizAuraMotionSpeed = Viz.clampNumber(value, 0, 3, 1);
            break;
        case "auraIdleMotion":
            root.vizAuraIdleMotion = Viz.clampNumber(value, 0, 1, 0.14);
            break;
        case "auraAttack":
            root.vizAuraAttack = Viz.clampNumber(value, 0.2, 3, 1.05);
            break;
        case "auraRelease":
            root.vizAuraRelease = Viz.clampNumber(value, 0.2, 3, 0.82);
            break;
        case "auraProfile":
            root.vizAuraProfile = Viz.oneOf("" + value, Viz.auraProfiles, "flat");
            break;
        case "auraAccent":
            root.vizAuraAccent = Viz.clampNumber(value, 0, 1, 0.7);
            break;
        case "auraSensitivity":
            root.vizAuraSensitivity = Viz.clampNumber(value, 0, 2, 0.72);
            break;
        default:
            return;
        }
        scheduleSave();
    }

    function setVizColor(hex) {
        if (hex === "") {
            root.vizColor = "";
            scheduleSave();
            return true;
        }
        var t = VisualizerColor.normalizeHex(hex);
        if (t === "")
            return false;
        root.vizColor = t;
        scheduleSave();
        return true;
    }

    function setVizColor2(hex) {
        if (hex === "") {
            root.vizColor2 = "";
            scheduleSave();
            return true;
        }
        var t = VisualizerColor.normalizeHex(hex);
        if (t === "")
            return false;
        root.vizColor2 = t;
        scheduleSave();
        return true;
    }

    function setVizAuraColor2(hex) {
        if (hex === "") {
            root.vizAuraColor2 = "";
            scheduleSave();
            return true;
        }
        var t = VisualizerColor.normalizeHex(hex);
        if (t === "")
            return false;
        root.vizAuraColor2 = t;
        scheduleSave();
        return true;
    }

    function setVizAuraColor3(hex) {
        if (hex === "") {
            root.vizAuraColor3 = "";
            scheduleSave();
            return true;
        }
        var t = VisualizerColor.normalizeHex(hex);
        if (t === "")
            return false;
        root.vizAuraColor3 = t;
        scheduleSave();
        return true;
    }

    // "Seguir la paleta del tema" limpia todas las paradas personalizadas
    // (base, segunda parada del degradado y las dos del campo aura) para que
    // el botón desaparezca y no queden colores ocultos guardados.
    function clearVizColor() {
        root.vizGradient = false;
        root.vizColor = "";
        root.vizColor2 = "";
        root.vizAuraColor2 = "";
        root.vizAuraColor3 = "";
        scheduleSave();
    }

    function setVizGradient(on) {
        root.vizGradient = on === true;
        scheduleSave();
    }

    function setVizWallpaperPalette(on) {
        root.setVizSetting("wallpaperPalette", on === true);
    }

    function toggleVizMirror() {
        root.vizMirror = !root.vizMirror;
        scheduleSave();
    }

    function toggleVizPeaks() {
        root.vizPeaks = !root.vizPeaks;
        scheduleSave();
    }

    // Voltear lo que se ve es distinto en cada familia, como en Ryoku. Los
    // estilos ambientales no tienen espejo ni crecimiento: no hacen nada.
    function flipVisualizer() {
        if (Viz.isAmbient(root.desktopVisualizerStyle))
            return;
        if (root.desktopVisualizerStyle === "aura") {
            root.vizAuraFlow = root.vizAuraFlow === "clockwise"
                ? "counterclockwise" : "clockwise";
        } else if (Viz.isPolar(root.desktopVisualizerStyle)) {
            root.vizMirror = !root.vizMirror;
        } else if (root.vizGrow === "up") {
            root.vizGrow = "down";
        } else if (root.vizGrow === "down") {
            root.vizGrow = "up";
        } else if (root.vizGrow === "left") {
            root.vizGrow = "right";
        } else if (root.vizGrow === "right") {
            root.vizGrow = "left";
        } else {
            root.vizMirror = !root.vizMirror;
        }
        scheduleSave();
    }

    function levelVizTilt() {
        root.vizTiltX = 0;
        root.vizTiltY = 0;
        scheduleSave();
    }

    function hasAuraEdge(name) {
        return Viz.hasEdge(root.vizAuraEdges, name);
    }

    function toggleAuraEdge(name) {
        root.vizAuraEdges = Viz.toggleEdge(root.vizAuraEdges, name);
        scheduleSave();
    }

    function screenAspect() {
        var screens = Quickshell.screens;
        if (screens && screens.length > 0 && screens[0]
                && Number(screens[0].width) > 0
                && Number(screens[0].height) > 0) {
            var ratio = Number(screens[0].width) / Number(screens[0].height);
            if (isFinite(ratio) && ratio > 0)
                return ratio;
        }
        return 16 / 9;
    }

    function moveVizBox(nx, ny, aspect) {
        var b = Viz.fitBox(nx, ny, root.vizW, root.vizH, root.vizAngle,
                           aspect || root.screenAspect());
        root.vizX = b.x;
        root.vizY = b.y;
        scheduleSave();
    }

    function sizeVizBox(nw, nh, aspect) {
        root.setVizBox(root.vizX, root.vizY, nw, nh, aspect);
    }

    // Tamaño y posición se aplican juntos para que una caja girada no baile
    // entre dos escrituras.
    function setVizBox(nx, ny, nw, nh, aspect) {
        var b = Viz.fitBox(nx, ny, nw, nh, root.vizAngle,
                           aspect || root.screenAspect());
        root.vizW = b.w;
        root.vizH = b.h;
        root.vizX = b.x;
        root.vizY = b.y;
        scheduleSave();
    }

    function rotateViz(deg) {
        root.vizAngle = Viz.clampAngle(deg);
        root.moveVizBox(root.vizX, root.vizY);
    }

    function applyVizPlacePreset(preset) {
        if (preset === "centre") {
            root.moveVizBox(0.5 - root.vizW / 2, 0.5 - root.vizH / 2);
        } else if (preset === "square") {
            root.vizAngle = 0;
            root.moveVizBox(root.vizX, root.vizY);
        } else if (preset === "fullwidth") {
            root.setVizBox(0, root.vizY, 1, root.vizH);
        } else if (preset === "top") {
            root.moveVizBox(root.vizX, 0);
        } else if (preset === "middle") {
            root.moveVizBox(root.vizX, 0.5 - root.vizH / 2);
        } else if (preset === "bottom") {
            root.moveVizBox(root.vizX, 1 - root.vizH);
        }
    }

    function save() {
        if (!loaded)
            return;

        adapter.compact = root.compact;
        adapter.visualizer = root.visualizer;
        adapter.desktopVisualizer = root.desktopVisualizer;
        adapter.desktopVisualizerStyle = root.desktopVisualizerStyle;
        adapter.desktopVisualizerSecondary = root.desktopVisualizerSecondary;
        adapter.vizShape = root.vizShape;
        adapter.vizBars = root.vizBars;
        adapter.vizThickness = root.vizThickness;
        adapter.vizBloom = root.vizBloom;
        adapter.vizReflection = root.vizReflection;
        adapter.vizIdleWave = root.vizIdleWave;
        adapter.vizMirror = root.vizMirror;
        adapter.vizSegments = root.vizSegments;
        adapter.vizGain = root.vizGain;
        adapter.vizSmoothing = root.vizSmoothing;
        adapter.vizDensity = root.vizDensity;
        adapter.vizSpeed = root.vizSpeed;
        adapter.vizPeaks = root.vizPeaks;
        adapter.vizSpin = root.vizSpin;
        adapter.vizX = root.vizX;
        adapter.vizY = root.vizY;
        adapter.vizW = root.vizW;
        adapter.vizH = root.vizH;
        adapter.vizGrow = root.vizGrow;
        adapter.vizAngle = root.vizAngle;
        adapter.vizTiltX = root.vizTiltX;
        adapter.vizTiltY = root.vizTiltY;
        adapter.vizColor = root.vizColor;
        adapter.vizColor2 = root.vizColor2;
        adapter.vizGradient = root.vizGradient;
        adapter.wallpaperPalette = root.vizWallpaperPalette;
        adapter.vizFps = root.vizFps;
        adapter.vizAdaptive = root.vizAdaptive;
        adapter.vizAuraEdges = root.vizAuraEdges;
        adapter.vizAuraDepth = root.vizAuraDepth;
        adapter.vizAuraSpan = root.vizAuraSpan;
        adapter.vizAuraTaper = root.vizAuraTaper;
        adapter.vizAuraCornerRadius = root.vizAuraCornerRadius;
        adapter.vizAuraJoin = root.vizAuraJoin;
        adapter.vizAuraCornerBlend = root.vizAuraCornerBlend;
        adapter.vizAuraFlow = root.vizAuraFlow;
        adapter.vizAuraMaterial = root.vizAuraMaterial;
        adapter.vizAuraShape = root.vizAuraShape;
        adapter.vizAuraEffect = root.vizAuraEffect;
        adapter.vizAuraEffectStrength = root.vizAuraEffectStrength;
        adapter.vizAuraColorMode = root.vizAuraColorMode;
        adapter.vizAuraColorSpeed = root.vizAuraColorSpeed;
        adapter.vizAuraColor2 = root.vizAuraColor2;
        adapter.vizAuraColor3 = root.vizAuraColor3;
        adapter.vizAuraOpacity = root.vizAuraOpacity;
        adapter.vizAuraBodyOpacity = root.vizAuraBodyOpacity;
        adapter.vizAuraCrestStrength = root.vizAuraCrestStrength;
        adapter.vizAuraGlow = root.vizAuraGlow;
        adapter.vizAuraGlowSpread = root.vizAuraGlowSpread;
        adapter.vizAuraAudioRange = root.vizAuraAudioRange;
        adapter.vizAuraThickness = root.vizAuraThickness;
        adapter.vizAuraDetail = root.vizAuraDetail;
        adapter.vizAuraBassDrive = root.vizAuraBassDrive;
        adapter.vizAuraTrebleDrive = root.vizAuraTrebleDrive;
        adapter.vizAuraTransient = root.vizAuraTransient;
        adapter.vizAuraBeatGlow = root.vizAuraBeatGlow;
        adapter.vizAuraCompression = root.vizAuraCompression;
        adapter.vizAuraMotionSpeed = root.vizAuraMotionSpeed;
        adapter.vizAuraIdleMotion = root.vizAuraIdleMotion;
        adapter.vizAuraAttack = root.vizAuraAttack;
        adapter.vizAuraRelease = root.vizAuraRelease;
        adapter.vizAuraProfile = root.vizAuraProfile;
        adapter.vizAuraAccent = root.vizAuraAccent;
        adapter.vizAuraSensitivity = root.vizAuraSensitivity;
        file.writeAdapter();
    }

    // Crea el fichero si no existe, para que el FileView no falle al leer.
    // No arranca al crear el componente: lo lanza settleLoad() cuando la
    // lectura ya está resuelta (config cargada, legado migrado o ambos
    // ausentes), para que el JSON por defecto no tape una copia legacy.
    Process {
        id: ensureFile
        command: [
            "kabuto-state", "ensure", root.settingsPath,
            '{"compact":false,"visualizer":"vinyl","desktopVisualizer":false,"desktopVisualizerStyle":"bars","desktopVisualizerSecondary":true,"wallpaperPalette":true}'
        ]
        onExited: file.reload()
    }

    FileView {
        id: file
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.settingsPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: root.handleMissingConfig()
        // Inline en vez de Connections: bajo el runtime Kani la señal loaded
        // de un data() síncrono en Component.onCompleted llega antes de que
        // un Connections hermano declarado mucho después conecte, y el
        // visualizador de fondo nunca arrancaba (loaded quedaba false).
        onLoaded: {
            if (!root.loaded) {
                root.applyLoaded(adapter);
                root.settleLoad();
            }
        }

        JsonAdapter {
            id: adapter
            property bool compact: false
            property string visualizer: "vinyl"
            property bool desktopVisualizer: false
            property string desktopVisualizerStyle: "bars"
            property bool desktopVisualizerSecondary: true
            property string vizShape: "rounded"
            property int vizBars: 64
            property real vizThickness: 0.58
            property real vizBloom: 0.6
            property real vizReflection: 0.1
            property bool vizIdleWave: true
            property bool vizMirror: false
            property int vizSegments: 10
            property real vizGain: 1.0
            property real vizSmoothing: 0.5
            property real vizDensity: 0.6
            property real vizSpeed: 1.0
            property bool vizPeaks: false
            property real vizSpin: 0
            property real vizX: 0
            property real vizY: 0.58
            property real vizW: 1
            property real vizH: 0.42
            property string vizGrow: "up"
            property real vizAngle: 0
            property real vizTiltX: 0
            property real vizTiltY: 0
            property string vizColor: ""
            property string vizColor2: ""
            property bool vizGradient: false
            property bool wallpaperPalette: true
            property int vizFps: 60
            property bool vizAdaptive: true
            property string vizAuraEdges: "left,right"
            property real vizAuraDepth: 180
            property real vizAuraSpan: 1.0
            property real vizAuraTaper: 0.14
            property real vizAuraCornerRadius: 24
            property string vizAuraJoin: "auto"
            property real vizAuraCornerBlend: 0.55
            property string vizAuraFlow: "clockwise"
            property string vizAuraMaterial: "silk"
            property string vizAuraShape: "flow"
            property string vizAuraEffect: "clean"
            property real vizAuraEffectStrength: 0.38
            property string vizAuraColorMode: "flow"
            property real vizAuraColorSpeed: 0.35
            property string vizAuraColor2: ""
            property string vizAuraColor3: ""
            property real vizAuraOpacity: 1.0
            property real vizAuraBodyOpacity: 0.32
            property real vizAuraCrestStrength: 0.9
            property real vizAuraGlow: 0.52
            property real vizAuraGlowSpread: 0.48
            property real vizAuraAudioRange: 0.78
            property real vizAuraThickness: 0.22
            property real vizAuraDetail: 0.42
            property real vizAuraBassDrive: 0.88
            property real vizAuraTrebleDrive: 0.68
            property real vizAuraTransient: 0.9
            property real vizAuraBeatGlow: 0.64
            property real vizAuraCompression: 0.12
            property real vizAuraMotionSpeed: 1.0
            property real vizAuraIdleMotion: 0.14
            property real vizAuraAttack: 1.05
            property real vizAuraRelease: 0.82
            property string vizAuraProfile: "flat"
            property real vizAuraAccent: 0.7
            property real vizAuraSensitivity: 0.72
        }
    }

    // Copia antigua en la caché: sólo se lee si falta la configuración.
    // Mismo adapter completo que el principal, para leer el legado con los
    // mismos defaults; sin watchChanges ni escrituras.
    FileView {
        id: legacyFile
        preload: false
        blockAllReads: true
        blockWrites: true
        path: root.legacyPath
        printErrors: false
        onLoadFailed: root.handleMissingConfig()
        // Mismo motivo que el FileView principal: inline en vez de Connections.
        onLoaded: root.applyLegacy()

        JsonAdapter {
            id: legacyAdapter
            property bool compact: false
            property string visualizer: "vinyl"
            property bool desktopVisualizer: false
            property string desktopVisualizerStyle: "bars"
            property bool desktopVisualizerSecondary: true
            property string vizShape: "rounded"
            property int vizBars: 64
            property real vizThickness: 0.58
            property real vizBloom: 0.6
            property real vizReflection: 0.1
            property bool vizIdleWave: true
            property bool vizMirror: false
            property int vizSegments: 10
            property real vizGain: 1.0
            property real vizSmoothing: 0.5
            property real vizDensity: 0.6
            property real vizSpeed: 1.0
            property bool vizPeaks: false
            property real vizSpin: 0
            property real vizX: 0
            property real vizY: 0.58
            property real vizW: 1
            property real vizH: 0.42
            property string vizGrow: "up"
            property real vizAngle: 0
            property real vizTiltX: 0
            property real vizTiltY: 0
            property string vizColor: ""
            property string vizColor2: ""
            property bool vizGradient: false
            property bool wallpaperPalette: true
            property int vizFps: 60
            property bool vizAdaptive: true
            property string vizAuraEdges: "left,right"
            property real vizAuraDepth: 180
            property real vizAuraSpan: 1.0
            property real vizAuraTaper: 0.14
            property real vizAuraCornerRadius: 24
            property string vizAuraJoin: "auto"
            property real vizAuraCornerBlend: 0.55
            property string vizAuraFlow: "clockwise"
            property string vizAuraMaterial: "silk"
            property string vizAuraShape: "flow"
            property string vizAuraEffect: "clean"
            property real vizAuraEffectStrength: 0.38
            property string vizAuraColorMode: "flow"
            property real vizAuraColorSpeed: 0.35
            property string vizAuraColor2: ""
            property string vizAuraColor3: ""
            property real vizAuraOpacity: 1.0
            property real vizAuraBodyOpacity: 0.32
            property real vizAuraCrestStrength: 0.9
            property real vizAuraGlow: 0.52
            property real vizAuraGlowSpread: 0.48
            property real vizAuraAudioRange: 0.78
            property real vizAuraThickness: 0.22
            property real vizAuraDetail: 0.42
            property real vizAuraBassDrive: 0.88
            property real vizAuraTrebleDrive: 0.68
            property real vizAuraTransient: 0.9
            property real vizAuraBeatGlow: 0.64
            property real vizAuraCompression: 0.12
            property real vizAuraMotionSpeed: 1.0
            property real vizAuraIdleMotion: 0.14
            property real vizAuraAttack: 1.05
            property real vizAuraRelease: 0.82
            property string vizAuraProfile: "flat"
            property real vizAuraAccent: 0.7
            property real vizAuraSensitivity: 0.72
        }
    }

    // `loaded` es una señal que se emite cuando el fichero ya está leído y el
    // adapter relleno. La propiedad homónima se pone a true al *empezar* la
    // carga asíncrona, así que leer el adapter con ella devolvía el valor por
    // defecto.
    // Aplica los ~70 campos de un adapter ya cargado (config o legado).
    // El llamante garantiza que root.loaded aún es false; al salir
    // loaded queda a true y los cambios de propiedad no guardan aún
    // porque save() y scheduleSave() exigen loaded.
    function applyLoaded(source) {
        const adapter = source;
        root.compact = adapter.compact;
        root.visualizer = adapter.visualizer === "retro" ? "retro" : "vinyl";
        root.desktopVisualizer = adapter.desktopVisualizer === true;
        root.desktopVisualizerStyle = root.canonicalStyle(
            adapter.desktopVisualizerStyle) || "bars";
        root.desktopVisualizerSecondary =
            adapter.desktopVisualizerSecondary !== false;
        root.setVizSetting("shape", adapter.vizShape);
        root.setVizSetting("bars", adapter.vizBars);
        root.setVizSetting("thickness", adapter.vizThickness);
        root.setVizSetting("bloom", adapter.vizBloom);
        root.setVizSetting("reflection", adapter.vizReflection);
        root.setVizSetting("idleWave", adapter.vizIdleWave !== false);
        root.setVizSetting("mirror", adapter.vizMirror === true);
        root.setVizSetting("segments", adapter.vizSegments);
        root.setVizSetting("gain", adapter.vizGain);
        root.setVizSetting("smoothing", adapter.vizSmoothing);
        root.setVizSetting("density", adapter.vizDensity);
        root.setVizSetting("speed", adapter.vizSpeed);
        root.setVizSetting("peaks", adapter.vizPeaks === true);
        root.setVizSetting("spin", adapter.vizSpin);
        root.vizX = Viz.clampNumber(adapter.vizX, 0, 1, 0);
        root.vizY = Viz.clampNumber(adapter.vizY, 0, 1, 0.58);
        root.vizW = Viz.clampNumber(adapter.vizW, 0.04, 1, 1);
        root.vizH = Viz.clampNumber(adapter.vizH, 0.03, 1, 0.42);
        root.setVizSetting("grow", adapter.vizGrow);
        root.vizAngle = Viz.clampAngle(adapter.vizAngle);
        root.setVizSetting("tiltX", adapter.vizTiltX);
        root.setVizSetting("tiltY", adapter.vizTiltY);
        root.setVizSetting("color", adapter.vizColor);
        root.setVizSetting("color2", adapter.vizColor2);
        root.setVizSetting("gradient", adapter.vizGradient === true);
        root.setVizSetting("wallpaperPalette",
                adapter.wallpaperPalette !== false);
        root.setVizSetting("fps", adapter.vizFps);
        root.setVizSetting("adaptive", adapter.vizAdaptive !== false);
        root.setVizSetting("auraEdges", adapter.vizAuraEdges);
        root.setVizSetting("auraDepth", adapter.vizAuraDepth);
        root.setVizSetting("auraSpan", adapter.vizAuraSpan);
        root.setVizSetting("auraTaper", adapter.vizAuraTaper);
        root.setVizSetting("auraCornerRadius", adapter.vizAuraCornerRadius);
        root.setVizSetting("auraJoin", adapter.vizAuraJoin);
        root.setVizSetting("auraCornerBlend", adapter.vizAuraCornerBlend);
        root.setVizSetting("auraFlow", adapter.vizAuraFlow);
        root.setVizSetting("auraMaterial", adapter.vizAuraMaterial);
        root.setVizSetting("auraShape", adapter.vizAuraShape);
        root.setVizSetting("auraEffect", adapter.vizAuraEffect);
        root.setVizSetting("auraEffectStrength", adapter.vizAuraEffectStrength);
        root.setVizSetting("auraColorMode", adapter.vizAuraColorMode);
        root.setVizSetting("auraColorSpeed", adapter.vizAuraColorSpeed);
        root.setVizSetting("auraColor2", adapter.vizAuraColor2);
        root.setVizSetting("auraColor3", adapter.vizAuraColor3);
        root.setVizSetting("auraOpacity", adapter.vizAuraOpacity);
        root.setVizSetting("auraBodyOpacity", adapter.vizAuraBodyOpacity);
        root.setVizSetting("auraCrestStrength", adapter.vizAuraCrestStrength);
        root.setVizSetting("auraGlow", adapter.vizAuraGlow);
        root.setVizSetting("auraGlowSpread", adapter.vizAuraGlowSpread);
        root.setVizSetting("auraAudioRange", adapter.vizAuraAudioRange);
        root.setVizSetting("auraThickness", adapter.vizAuraThickness);
        root.setVizSetting("auraDetail", adapter.vizAuraDetail);
        root.setVizSetting("auraBassDrive", adapter.vizAuraBassDrive);
        root.setVizSetting("auraTrebleDrive", adapter.vizAuraTrebleDrive);
        root.setVizSetting("auraTransient", adapter.vizAuraTransient);
        root.setVizSetting("auraBeatGlow", adapter.vizAuraBeatGlow);
        root.setVizSetting("auraCompression", adapter.vizAuraCompression);
        root.setVizSetting("auraMotionSpeed", adapter.vizAuraMotionSpeed);
        root.setVizSetting("auraIdleMotion", adapter.vizAuraIdleMotion);
        root.setVizSetting("auraAttack", adapter.vizAuraAttack);
        root.setVizSetting("auraRelease", adapter.vizAuraRelease);
        root.setVizSetting("auraProfile", adapter.vizAuraProfile);
        root.setVizSetting("auraAccent", adapter.vizAuraAccent);
        root.setVizSetting("auraSensitivity", adapter.vizAuraSensitivity);
        root.loaded = true;
    }

    function handleMissingConfig() {
        if (root.loaded)
            return;
        if (!root.legacyRequested) {
            root.legacyRequested = true;
            legacyFile.data();
            return;
        }
        // Ni config ni legado: llegan los defaults. Se marca cargado y
        // el ensure crea la config con el JSON por defecto.
        root.settleLoad();
    }

    function settleLoad() {
        if (root.loadSettled || root.ensureRequested)
            return;
        root.loadSettled = true;
        root.loaded = true;
        root.ensureRequested = true;
        ensureFile.running = true;
    }

    function applyLegacy() {
        if (root.loaded)
            return;
        root.applyLoaded(legacyAdapter);
        root.save();
    }

    // Sin Connections a file/legacyFile: la carga va por los handlers inline
    // onLoaded de cada FileView (ver nota en el FileView principal). applyLoaded
    // y applyLegacy ya guardan la condición root.loaded.
}
