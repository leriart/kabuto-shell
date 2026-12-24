pragma ComponentBehavior: Bound
import QtQuick
import "../../../theme"
import "lib/color.js" as VisualizerColor

/*
  El espectro de escritorio: geometría y color solamente.

  Adaptado de Ryoku (https://github.com/ryoku-dev/ryoku), GPL-3.0:
  shell/quickshell/shell/modules/visualizer/VisualizerView.qml. Kabuto Shell
  es GPL-3.0; ver docs/visualizer-ryoku.md.

  VisualizerMotion (o VisualizerAuraMotion para el campo de borde) suaviza las
  bandas de VisualizerFeed, SpectrumField o AuraField las pinta en un solo pase
  de GPU y aquí se decide la paleta: por defecto sale de los tokens de Theme
  de Kabuto (m3Primary→m3Tertiary, y la tríada primaria/terciaria/secundaria
  para Aura); si el usuario fija color(es), se respetan tal cual. No se usa la
  paleta de wallpaper de Ryoku ni sus singletons.
*/
Item {
    id: root

    required property VizItem cfg
    // La ventana de fondo sólo existe mientras el visualizador está activado.
    property bool active: true
    // Latido de preview en silencio (por si se usa desde un futuro editor).
    property bool demo: false

    readonly property string style: root.cfg.styleId
    readonly property bool aura: root.style === "aura"
    readonly property bool polar: field.polar
    readonly property int govTier: root.aura ? auraMotion.govTier : motion.govTier

    // Fuente de audio compartida: cava a 128 bandas.
    VisualizerFeed {
        id: feed
        active: root.active && root.visible
    }

    VisualizerAuraMotion {
        id: auraMotion
        cfg: root.cfg
        demo: root.demo
        active: root.visible && root.active && root.aura
        sourceLevels: feed.levels
        sourceSounding: feed.sourceSounding
        fps: root.cfg.fps
        adaptive: root.cfg.adaptive
    }

    VisualizerMotion {
        id: motion
        cfg: root.cfg
        style: root.style
        demo: root.demo
        active: root.visible && root.active && !root.aura
        sourceLevels: feed.levels
        sourceSounding: feed.sourceSounding
        fps: root.cfg.fps
        adaptive: root.cfg.adaptive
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

    // Ocho paradas de color barridas a lo largo del espectro. Un gradiente de
    // dos colores fijadas gana; un solo color fijado camina de oscuro a claro
    // sin salirse del tono; sin color propio manda la paleta del tema.
    readonly property var ramp: {
        if (root.cfg.gradient && root.cfg.hasCustomColor && root.cfg.hasColor2) {
            var g0 = VisualizerColor.parseHex(root.cfg.rawColor);
            var g1 = VisualizerColor.parseHex(root.cfg.rawColor2);
            if (g0 && g1)
                return VisualizerColor.rampFromTwo(g0, g1, 8);
        }
        if (root.cfg.hasCustomColor) {
            var base = VisualizerColor.parseHex(root.cfg.rawColor);
            if (base)
                return VisualizerColor.walk(base, 8, 0.36);
        }
        return VisualizerColor.rampFromTwo(root.themePrimary, root.themeTertiary, 8);
    }

    // Tríada del campo aura: una tríada fijada gana; un solo color fijado se
    // respeta caminando su tono; sin nada fijado usan los tokens del tema.
    readonly property var auraTriad: {
        if (root.cfg.hasAuraTriad) {
            var a0 = VisualizerColor.parseHex(root.cfg.rawColor);
            var a1 = VisualizerColor.parseHex(root.cfg.rawAuraColor2);
            var a2 = VisualizerColor.parseHex(root.cfg.rawAuraColor3);
            if (a0 && a1 && a2)
                return [a0, a1, a2];
        }
        if (root.cfg.hasCustomColor) {
            var base = VisualizerColor.parseHex(root.cfg.rawColor);
            if (base)
                return VisualizerColor.triadFromBase(base);
        }
        return [root.themePrimary, root.themeTertiary, root.themeSecondary];
    }

    // Los colores planos de color.js se convierten a color de QML sólo aquí,
    // para no pasar objetos JS a una propiedad `color` (que espera un color
    // convertible) ni usar constantes Qt.rgba.
    function toColor(c) {
        if (!c)
            return Theme.m3Primary;
        return Qt.rgba(Number(c.r) || 0, Number(c.g) || 0, Number(c.b) || 0, 1);
    }

    // Caja que ocupa el aspecto, para guías o para futuros editores.
    readonly property rect boxRect: root.aura
        ? Qt.rect(0, 0, root.width, root.height)
        : field.boxRect

    SpectrumField {
        id: field
        anchors.fill: parent
        visible: !root.aura

        levels: motion.levels
        peaks: motion.peaks
        energy: motion.energy
        fade: motion.fade
        ramp: root.ramp

        style: root.style
        shape: root.cfg.shape
        thickness: root.cfg.thickness
        reflection: root.cfg.reflection
        segments: root.cfg.segments
        // cfg es dueño de la regla: el control de picos no hace nada donde no
        // aplica, como en Ryoku.
        peakCaps: root.cfg.peaks && root.cfg.peaksApply
        glow: root.cfg.bloom
        boxX: root.cfg.x
        boxY: root.cfg.y
        boxW: root.cfg.w
        boxH: root.cfg.h
        grow: root.cfg.grow
        angle: root.cfg.angle
        tiltX: root.cfg.tiltX
        tiltY: root.cfg.tiltY
        spin: motion.spinDeg
        flipped: root.cfg.mirror
        phase: motion.phase
    }

    AuraField {
        id: auraField
        anchors.fill: parent
        visible: root.aura
        active: root.active && root.visible && auraMotion.fade > 0.002

        bands: auraMotion.bands
        peaks: auraMotion.peaks
        energy: auraMotion.energy
        pulse: auraMotion.pulse
        onset: auraMotion.onset
        phase: auraMotion.phase

        edges: root.cfg.auraEdges
        depth: root.cfg.auraDepth
        span: root.cfg.auraSpan
        taper: root.cfg.auraTaper
        cornerRadius: root.cfg.auraCornerRadius
        join: root.cfg.auraJoin
        cornerBlend: root.cfg.auraCornerBlend
        flow: root.cfg.auraFlow
        material: root.cfg.auraMaterial
        shape: root.cfg.auraShape
        effect: root.cfg.auraEffect
        effectStrength: root.cfg.auraEffectStrength
        colorMode: root.cfg.auraColorMode
        colorSpeed: root.cfg.auraColorSpeed
        bodyOpacity: root.cfg.auraBodyOpacity
        crestStrength: root.cfg.auraCrestStrength
        glow: root.cfg.auraGlow
        glowSpread: root.cfg.auraGlowSpread
        audioRange: root.cfg.auraAudioRange
        thickness: root.cfg.auraThickness
        detail: root.cfg.auraDetail
        bassDrive: root.cfg.auraBassDrive
        trebleDrive: root.cfg.auraTrebleDrive
        transientStrength: root.cfg.auraTransient
        beatGlow: root.cfg.auraBeatGlow
        compression: root.cfg.auraCompression
        sensitivity: root.cfg.auraSensitivity
        idleMotion: root.cfg.auraIdleMotion
        pulseStrength: 0.9
        primaryColor: root.toColor(root.auraTriad[0])
        secondaryColor: root.toColor(root.auraTriad[1])
        tertiaryColor: root.toColor(root.auraTriad[2])
        opacity: root.cfg.auraOpacity * auraMotion.fade
    }
}
