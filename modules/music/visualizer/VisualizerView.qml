pragma ComponentBehavior: Bound
import QtQuick
import "../../../theme"
import "lib/color.js" as VisualizerColor
import "lib/place.js" as PlaceMath

/*
  El espectro de escritorio: geometría y color solamente.

  Adaptado de Ryoku (https://github.com/ryoku-dev/ryoku), GPL-3.0:
  shell/quickshell/shell/modules/visualizer/VisualizerView.qml. Kabuto Shell
  es GPL-3.0; ver CONTRIBUTING.md.

  VisualizerMotion (o VisualizerAuraMotion para el campo de borde) suaviza las
  bandas de VisualizerFeed; SpectrumField, AuraField, LightningField y los
  cinco campos ambientales (Oleaje, LED, Aurora, Brasas y Destellos) las pintan
  en su propia capa. Aquí se decide la paleta: si no hay color(es)
  personalizados y la paleta del fondo está activa, se usan los swatches
  extraídos del wallpaper; si faltan, salen de los tokens de Theme de Kabuto
  (m3Primary→m3Tertiary, y la tríada primaria/terciaria/secundaria para Aura).
  Un color fijado por el usuario siempre manda. No se usa la paleta de
  wallpaper de Ryoku ni sus singletons. Los estilos ambientales adaptan los de
  Caparazón Shell (GPL-3.0, mismo linaje; ver CONTRIBUTING.md).
*/
Item {
    id: root

    // Configuración normalizada; si no se pasa o llega nula se usa una
    // instancia neutra para no leer propiedades de null en los bindings.
    property VizItem cfg: fallbackCfg
    // La ventana de fondo sólo existe mientras el visualizador está activado.
    property bool active: true
    // Latido de preview en silencio (por si se usa desde un futuro editor).
    property bool demo: false
    // Tras este tiempo sin señal, incluso la onda de reposo se desvanece.
    readonly property int silenceTimeout: 4000
    property bool silenceHidden: false
    property real silenceFade: root.silenceHidden && !root.demo ? 0 : 1

    Behavior on silenceFade {
        NumberAnimation {
            duration: Theme.dur * 2
            easing.type: Easing.OutQuart
        }
    }

    readonly property string style: root.cfg ? root.cfg.styleId : "bars"
    readonly property bool aura: root.style === "aura"
    readonly property bool lightning: root.style === "lightning"
    readonly property bool ambientStyle: root.style === "swell"
        || root.style === "led" || root.style === "aurora"
        || root.style === "embers" || root.style === "sparkles"
    readonly property bool ambient: root.ambientStyle
    readonly property bool isAmbient: root.ambientStyle
    readonly property bool gpuStyle: root.style === "glassSwell"
        || root.style === "glassSolid" || root.style === "glassSegments"
        || root.style === "rain" || root.style === "scope"
        || root.style === "lava" || root.style === "retrowave"
    readonly property bool polar: field.polar
    readonly property int govTier: root.aura ? auraMotion.govTier : motion.govTier

    VizItem {
        id: fallbackCfg
    }

    // Fuente de audio compartida: cava a 128 bandas y, para `line`, la onda
    // real del monitor capturada por el backend Go.
    VisualizerFeed {
        id: feed
        active: root.active && root.visible
        wantWaveform: root.active && root.visible && root.style === "line"
        quiet: root.silenceHidden
    }

    readonly property bool soundActive: root.demo || feed.sourceSounding
        || (root.style === "line" && feed.waveSounding)

    Timer {
        id: silenceTimer
        interval: root.silenceTimeout
        repeat: false
        running: root.active && root.visible && !root.soundActive
            && !root.demo && !root.silenceHidden
        onTriggered: root.silenceHidden = true
    }

    onSoundActiveChanged: if (root.soundActive || root.demo)
        root.silenceHidden = false
    onDemoChanged: if (root.demo)
        root.silenceHidden = false

    VisualizerAuraMotion {
        id: auraMotion
        cfg: root.cfg ? root.cfg : fallbackCfg
        demo: root.demo
        active: root.visible && root.active && root.aura
        sourceLevels: feed.levels
        sourceSounding: feed.sourceSounding
        fps: root.cfg ? root.cfg.fps : 60
        adaptive: root.cfg ? root.cfg.adaptive : true
    }

    VisualizerMotion {
        id: motion
        cfg: root.cfg ? root.cfg : fallbackCfg
        style: root.style
        demo: root.demo
        active: root.visible && root.active && !root.aura
        sourceLevels: feed.levels
        sourceSounding: feed.sourceSounding
            || (root.style === "line" && feed.waveSounding)
        sourceWaveform: feed.waveSamples
        sourceWaveSounding: feed.waveSounding
        sourceWaveReady: feed.waveReady
        fps: root.cfg ? root.cfg.fps : 60
        adaptive: root.cfg ? root.cfg.adaptive : true
    }

    // Los estilos GPU comparten este único reloj: VisualizerMotion ya aplica
    // cfg.fps y el governor adaptativo; aquí sólo se reenvía su tick.
    Connections {
        target: motion
        function onTicked(dt) {
            const item = gpuLoader.item;
            if (item && typeof item.step === "function")
                item.step(dt);
        }
    }

    // Paleta del tema en formato plano para las funciones puras de color.js
    // (así no se llama a Qt.lighter/darker con colores ajenos a Theme.*).
    readonly property var themePrimary: ({
        r: Theme.m3Primary.r, g: Theme.m3Primary.g, b: Theme.m3Primary.b, a: 1
    })
    readonly property var themeTertiary: ({
        r: Theme.m3Tertiary.r, g: Theme.m3Tertiary.g, b: Theme.m3Tertiary.b, a: 1
    })
    readonly property var themeSecondary: ({
        r: Theme.m3Secondary.r, g: Theme.m3Secondary.g, b: Theme.m3Secondary.b, a: 1
    })

    // Paleta rica del fondo: se activa con el ajuste y una paleta extraída,
    // y nunca pisa un color fijado por el usuario.
    readonly property bool wallpaperPaletteEnabled: root.cfg
        ? root.cfg.wallpaperPalette !== false : true
    readonly property var wallpaperSwatches: MatugenPalette.wallpaperSwatches || []
    readonly property bool wallpaperPaletteActive:
        root.wallpaperPaletteEnabled
        && MatugenPalette.hasWallpaperPalette
        && !(root.cfg && root.cfg.hasCustomColor)

    // Ocho paradas de color barridas a lo largo del espectro. Un gradiente de
    // dos colores fijadas gana; un solo color fijado camina de oscuro a claro
    // sin salirse del tono; si no hay color propio y la paleta del fondo está
    // activa se reparte la rampa entre los swatches extraídos; si no, manda la
    // paleta del tema.
    readonly property var ramp: {
        if (root.cfg && root.cfg.gradient && root.cfg.hasCustomColor
                && root.cfg.hasColor2) {
            var g0 = VisualizerColor.parseHex(root.cfg.rawColor);
            var g1 = VisualizerColor.parseHex(root.cfg.rawColor2);
            if (g0 && g1)
                return VisualizerColor.rampFromTwo(g0, g1, 8);
        }
        if (root.cfg && root.cfg.hasCustomColor) {
            var base = VisualizerColor.parseHex(root.cfg.rawColor);
            if (base)
                return VisualizerColor.walk(base, 8, 0.36);
        }
        if (root.wallpaperPaletteActive
                && !(root.cfg && root.cfg.hasColor2)
                && root.wallpaperSwatches.length > 0) {
            var swatchRamp = VisualizerColor.rampFromSwatches(
                root.wallpaperSwatches, 8);
            if (swatchRamp.length === 8)
                return swatchRamp;
        }
        return VisualizerColor.rampFromTwo(root.themePrimary, root.themeTertiary, 8);
    }

    // Tríada del campo aura: una tríada fijada gana; un solo color fijado se
    // respeta caminando su tono; sin nada fijado se usan los swatches del
    // fondo (si están activos) o los tokens del tema.
    readonly property var auraTriad: {
        if (root.cfg && root.cfg.hasAuraTriad) {
            var a0 = VisualizerColor.parseHex(root.cfg.rawColor);
            var a1 = VisualizerColor.parseHex(root.cfg.rawAuraColor2);
            var a2 = VisualizerColor.parseHex(root.cfg.rawAuraColor3);
            if (a0 && a1 && a2)
                return [a0, a1, a2];
        }
        if (root.cfg && root.cfg.hasCustomColor) {
            var base = VisualizerColor.parseHex(root.cfg.rawColor);
            if (base)
                return VisualizerColor.triadFromBase(base);
        }
        if (root.wallpaperPaletteActive
                && !(root.cfg && root.cfg.hasAnyCustomAura)) {
            var swatchTriad = VisualizerColor.triadFromSwatches(
                root.wallpaperSwatches);
            if (swatchTriad.length === 3)
                return swatchTriad;
        }
        return [root.themePrimary, root.themeTertiary, root.themeSecondary];
    }

    // Los colores planos de color.js se convierten a color de QML sólo aquí,
    // para no pasar objetos JS a una propiedad `color` (que espera un color
    // convertible) ni usar constantes Qt.rgba.
    function channel(value) {
        var n = Number(value);
        return isFinite(n) ? Math.max(0, Math.min(1, n)) : 0;
    }

    function toColor(c) {
        if (!c)
            return Theme.m3Primary;
        return Qt.rgba(root.channel(c.r), root.channel(c.g), root.channel(c.b), 1);
    }

    // Caja que ocupa el aspecto, para guías o para futuros editores.
    readonly property rect boxRect: root.aura
        ? Qt.rect(0, 0, root.width, root.height)
        : field.boxRect

    SpectrumField {
        id: field
        anchors.fill: parent
        visible: root.active && root.visible && !root.aura && !root.lightning
            && !root.ambient && !root.gpuStyle

        levels: motion.levels
        peaks: motion.peaks
        energy: motion.energy
        fade: motion.fade * root.silenceFade
        ramp: root.ramp

        style: root.style
        shape: root.cfg ? root.cfg.shape : "rounded"
        thickness: root.cfg ? root.cfg.thickness : 0.58
        reflection: root.cfg ? root.cfg.reflection : 0.1
        segments: root.cfg ? root.cfg.segments : 10
        // cfg es dueño de la regla: el control de picos no hace nada donde no
        // aplica, como en Ryoku.
        peakCaps: root.cfg ? (root.cfg.peaks && root.cfg.peaksApply) : false
        glow: root.cfg ? root.cfg.bloom : 0.6
        boxX: root.cfg ? root.cfg.x : 0
        boxY: root.cfg ? root.cfg.y : 0.58
        boxW: root.cfg ? root.cfg.w : 1
        boxH: root.cfg ? root.cfg.h : 0.42
        grow: root.cfg ? root.cfg.grow : "up"
        angle: root.cfg ? root.cfg.angle : 0
        tiltX: root.cfg ? root.cfg.tiltX : 0
        tiltY: root.cfg ? root.cfg.tiltY : 0
        spin: motion.spinDeg
        flipped: root.cfg ? root.cfg.mirror : false
        phase: motion.phase
    }

    AuraField {
        id: auraField
        anchors.fill: parent
        visible: root.active && root.visible && root.aura
            && auraMotion.fade > 0.002 && root.silenceFade > 0.002

        bands: auraMotion.bands
        peaks: auraMotion.peaks
        energy: auraMotion.energy
        pulse: auraMotion.pulse
        onset: auraMotion.onset
        phase: auraMotion.phase

        edges: root.cfg ? root.cfg.auraEdges : ["left", "right"]
        depth: root.cfg ? root.cfg.auraDepth : 180
        span: root.cfg ? root.cfg.auraSpan : 1.0
        taper: root.cfg ? root.cfg.auraTaper : 0.14
        cornerRadius: root.cfg ? root.cfg.auraCornerRadius : 24
        join: root.cfg ? root.cfg.auraJoin : "auto"
        cornerBlend: root.cfg ? root.cfg.auraCornerBlend : 0.55
        flow: root.cfg ? root.cfg.auraFlow : "clockwise"
        material: root.cfg ? root.cfg.auraMaterial : "silk"
        shape: root.cfg ? root.cfg.auraShape : "flow"
        effect: root.cfg ? root.cfg.auraEffect : "clean"
        effectStrength: root.cfg ? root.cfg.auraEffectStrength : 0.38
        colorMode: root.cfg ? root.cfg.auraColorMode : "flow"
        colorSpeed: root.cfg ? root.cfg.auraColorSpeed : 0.35
        bodyOpacity: root.cfg ? root.cfg.auraBodyOpacity : 0.32
        crestStrength: root.cfg ? root.cfg.auraCrestStrength : 0.9
        glow: root.cfg ? root.cfg.auraGlow : 0.52
        glowSpread: root.cfg ? root.cfg.auraGlowSpread : 0.48
        audioRange: root.cfg ? root.cfg.auraAudioRange : 0.78
        thickness: root.cfg ? root.cfg.auraThickness : 0.22
        detail: root.cfg ? root.cfg.auraDetail : 0.42
        bassDrive: root.cfg ? root.cfg.auraBassDrive : 0.88
        trebleDrive: root.cfg ? root.cfg.auraTrebleDrive : 0.68
        transientStrength: root.cfg ? root.cfg.auraTransient : 0.9
        beatGlow: root.cfg ? root.cfg.auraBeatGlow : 0.64
        compression: root.cfg ? root.cfg.auraCompression : 0.12
        sensitivity: root.cfg ? root.cfg.auraSensitivity : 0.72
        idleMotion: root.cfg ? root.cfg.auraIdleMotion : 0.14
        pulseStrength: 0.9
        primaryColor: root.toColor(root.auraTriad[0])
        secondaryColor: root.toColor(root.auraTriad[1])
        tertiaryColor: root.toColor(root.auraTriad[2])
        opacity: (root.cfg ? root.cfg.auraOpacity : 1.0) * auraMotion.fade
            * root.silenceFade
    }

    // Rayos: colocado en la misma caja que el resto de estilos, con la rampa
    // del tema (o los colores propios) y la intensidad del brillo.
    Item {
        id: lightningLayer

        x: field.boxRect.x
        y: field.boxRect.y
        width: field.boxRect.width
        height: field.boxRect.height
        visible: root.active && root.visible && root.lightning
        opacity: motion.fade * root.silenceFade

        // Rayos nunca instancia su Canvas (capa GPU por pantalla) si el estilo
        // activo no es `lightning`; en el resto de estilos no debe existir.
        Loader {
            anchors.fill: parent
            active: lightningLayer.visible && root.active && root.visible
            sourceComponent: Component {
                LightningField {
                    anchors.fill: parent
                    active: root.active && root.visible && root.lightning
                    playing: motion.sounding || motion.demoing
                    levels: motion.levels
                    barCount: motion.bands
                    fps: Math.min(30, motion.fpsCap)
                    intensity: root.cfg ? root.cfg.bloom : 0.7
                    colorLow: root.toColor(root.ramp[0])
                    colorMid: root.toColor(root.ramp[3])
                    colorHigh: root.toColor(root.ramp[7])
                }
            }
        }
    }

    // Estilos GPU de Caparazón Shell (cristal, lluvia digital, osciloscopio,
    // lava y retrowave): misma caja, giro e inclinación que el espectro y un
    // único Loader con el componente del estilo activo.
    Item {
        id: gpuLayer

        x: field.boxRect.x
        y: field.boxRect.y
        width: field.boxRect.width
        height: field.boxRect.height
        visible: root.active && root.visible && root.gpuStyle
        opacity: motion.fade * root.silenceFade

        transform: Matrix4x4 {
            matrix: {
                var m = PlaceMath.flat(PlaceMath.boxMatrix(
                    root.cfg ? root.cfg.angle : 0,
                    root.cfg ? root.cfg.tiltX : 0,
                    root.cfg ? root.cfg.tiltY : 0,
                    gpuLayer.width, gpuLayer.height));
                return Qt.matrix4x4(m[0], m[1], m[2], m[3],
                    m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11],
                    m[12], m[13], m[14], m[15]);
            }
        }

        Loader {
            id: gpuLoader
            anchors.fill: parent
            active: gpuLayer.visible
            sourceComponent: root.style === "glassSwell" ? glassSwellView
                : (root.style === "glassSolid" ? glassSolidView
                : (root.style === "glassSegments" ? glassSegmentsView
                : (root.style === "rain" ? rainView
                : (root.style === "scope" ? scopeView
                : (root.style === "lava" ? lavaView
                : (root.style === "retrowave" ? retrowaveView : null))))))
        }

        Component {
            id: glassSwellView
            GlassSwellVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                thickness: root.cfg
                    ? Math.max(0.10, Math.min(0.90, root.cfg.thickness))
                    : 0.72
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
                surfaceColor: Theme.m3SurfaceContainer
            }
        }

        Component {
            id: glassSolidView
            GlassSolidVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                thickness: root.cfg ? root.cfg.thickness : 0.58
                rounding: root.cfg && root.cfg.shape === "flat" ? 0 : 1
                columns: root.cfg ? root.cfg.bars : 64
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
                surfaceColor: Theme.m3SurfaceContainer
            }
        }

        Component {
            id: glassSegmentsView
            GlassSegmentsVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                thickness: root.cfg ? root.cfg.thickness : 0.58
                rounding: root.cfg && root.cfg.shape === "flat" ? 0 : 1
                columns: root.cfg ? root.cfg.bars : 64
                rows: root.cfg
                    ? Math.max(4, Math.min(12, root.cfg.segments)) : 8
                peaks: root.cfg ? root.cfg.peaks : false
                mirror: root.cfg ? root.cfg.mirror : false
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
                surfaceColor: Theme.m3SurfaceContainer
            }
        }

        Component {
            id: rainView
            RainVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                density: root.cfg ? root.cfg.density : 0.6
                speed: root.cfg ? root.cfg.speed : 1.0
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: scopeView
            ScopeVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                thickness: root.cfg ? root.cfg.thickness : 0.5
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: lavaView
            LavaVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                lavaScale: 0.5 + (root.cfg ? root.cfg.density : 0.6)
                speed: root.cfg ? root.cfg.speed : 1.0
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: retrowaveView
            RetrowaveVisualizer {
                anchors.fill: parent
                active: gpuLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                speed: root.cfg ? root.cfg.speed : 1.0
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }
    }

    // Estilos ambientales: ocupan la misma caja que el espectro, con su giro e
    // inclinación, y sólo se instancia el campo del estilo activo. La opacidad
    // sigue el fundido de VisualizerMotion y el silencio de la vista.
    Item {
        id: ambientLayer

        x: field.boxRect.x
        y: field.boxRect.y
        width: field.boxRect.width
        height: field.boxRect.height
        visible: root.active && root.visible && root.ambient
        opacity: motion.fade * root.silenceFade

        transform: Matrix4x4 {
            matrix: {
                var m = PlaceMath.flat(PlaceMath.boxMatrix(
                    root.cfg ? root.cfg.angle : 0,
                    root.cfg ? root.cfg.tiltX : 0,
                    root.cfg ? root.cfg.tiltY : 0,
                    ambientLayer.width, ambientLayer.height));
                return Qt.matrix4x4(m[0], m[1], m[2], m[3],
                    m[4], m[5], m[6], m[7], m[8], m[9], m[10], m[11],
                    m[12], m[13], m[14], m[15]);
            }
        }

        Loader {
            id: ambientLoader
            anchors.fill: parent
            active: ambientLayer.visible
            sourceComponent: root.style === "swell" ? swellField
                : (root.style === "led" ? ledField
                : (root.style === "aurora" ? auroraField
                : (root.style === "embers" ? embersField
                : (root.style === "sparkles" ? sparklesField : null))))
        }

        Component {
            id: swellField
            SwellField {
                anchors.fill: parent
                active: ambientLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: ledField
            LedField {
                anchors.fill: parent
                active: ambientLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: auroraField
            AuroraField {
                anchors.fill: parent
                active: ambientLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: embersField
            EmbersField {
                anchors.fill: parent
                active: ambientLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }

        Component {
            id: sparklesField
            SparklesField {
                anchors.fill: parent
                active: ambientLayer.visible && root.active && root.visible
                playing: motion.sounding || motion.demoing
                levels: motion.levels
                primaryColor: root.toColor(root.ramp[0])
                secondaryColor: root.toColor(root.ramp[4])
                tertiaryColor: root.toColor(root.ramp[7])
            }
        }
    }
}
