import QtQuick
import "../../theme"

/*
  Tinte y estilos de los iconos del dock (Kabuto Shell, GPL-3.0).

  Implementación original de Kabuto Shell: la paleta activa se dibuja en una
  textura Nx1 con una sola Canvas; el fragment shader `docktint.frag`
  proyecta cada píxel en sRGB lineal/OKLab separando neutros de acentos,
  preservando la luminancia y el detalle y aplicando el suelo de contraste
  contra la superficie. Soporta los estilos tint, duotone, mono, glow y
  original, y conserva el alfa del icono. Después se mezcla con el original
  según `intensity` (paletteMix del plan).

  La Canvas de la paleta es única por ventana: la primera instancia crea una
  host oculta bajo la raíz del árbol de la ventana y las demás la comparten
  por clave de paleta, repintando sólo al cambiar el tema. Cada instancia
  conserva su ShaderEffectSource congelado que rasteriza esa Canvas, así
  que el contexto Canvas de CPU se paga una vez por ventana en vez de una
  por icono y la textura que lee el shader es la misma de antes. Sin árbol
  de ventana (o con `sharePalette: false`) manda la Canvas de reserva
  propia histórica, intacta.
*/
Item {
    id: root

    // Image del icono que se va a teñir.
    property Item sourceItem: null
    // Con false no se instancia el ShaderEffect y el icono original queda
    // visible e intacto (interruptor «Recolorear iconos»).
    property bool active: true
    // Comparte la Canvas de paleta de la ventana (por clave de paleta).
    // Apágalo si un consumidor pasa otra paleta por instancia.
    property bool sharePalette: true
    // Fuerza de la mezcla con el original: 0.2..1.0.
    property real intensity: 1.0
    // Nitidez de la proyección (20 es el punto dulce: conserva la identidad
    // del icono y suaviza los degradados).
    property real sharpness: 20.0
    // Estilo de icono: auto/tint/duotone/mono/glow/original. `mode` es el
    // entero que entiende el shader (1 tint, 2 duotone, 3 mono, 4 glow,
    // 5 original); DockApp pasa el plan ya resuelto de DockRecolor.js.
    property string style: "auto"
    property int mode: root.modeForStyle(root.style)
    // Colores extremos del plan para duotono/mono y anclas de contraste.
    property color shadowColor: Theme.m3SurfaceContainerLowest
    property color highlightColor: Theme.m3Primary
    // Tinte del estado y superficie contra la que se normaliza el contraste.
    property color tintColor: Theme.m3Primary
    property color surfaceColor: Theme.surface
    // Contraste mínimo WCAG y detalle (0..1) que aplica el shader.
    property real contrastFloor: 3.0
    property real detail: 1.0

    // Misma lista optimizada de 26 tokens de Theme que usa el dock; la
    // separación neutros/acentos la hace el shader en tiempo de ejecución.
    property var palette: [
        Theme.m3Background, Theme.m3OverBackground, Theme.m3Shadow,
        Theme.m3Surface, Theme.m3SurfaceBright, Theme.m3SurfaceDim,
        Theme.m3SurfaceContainer, Theme.m3SurfaceContainerHigh,
        Theme.m3SurfaceContainerHighest, Theme.m3SurfaceContainerLow,
        Theme.m3SurfaceContainerLowest, Theme.m3Primary, Theme.m3Secondary,
        Theme.m3Tertiary, Theme.m3Red, Theme.m3LightRed, Theme.m3Green,
        Theme.m3LightGreen, Theme.m3Blue, Theme.m3LightBlue, Theme.m3Yellow,
        Theme.m3LightYellow, Theme.m3Cyan, Theme.m3LightCyan,
        Theme.m3Magenta, Theme.m3LightMagenta
    ]
    readonly property int paletteSize: root.palette ? root.palette.length : 0
    readonly property real boundedIntensity: {
        const value = Number(root.intensity);
        if (!isFinite(value))
            return 1.0;
        return Math.max(0.2, Math.min(1.0, value));
    }
    readonly property real boundedSharpness: {
        const value = Number(root.sharpness);
        if (!isFinite(value) || value <= 0)
            return 20.0;
        return Math.min(64.0, value);
    }
    readonly property real boundedContrastFloor: {
        const value = Number(root.contrastFloor);
        if (!isFinite(value))
            return 3.0;
        return Math.max(1.0, Math.min(21.0, value));
    }
    readonly property real boundedDetail: {
        const value = Number(root.detail);
        if (!isFinite(value))
            return 1.0;
        return Math.max(0.0, Math.min(1.0, value));
    }
    readonly property int boundedMode: {
        const value = Number(root.mode);
        if (!isFinite(value) || value < 1 || value > 5)
            return root.modeForStyle(root.style);
        return Math.round(value);
    }
    readonly property bool drawing: root.active && root.visible && root.sourceItem !== null && root.paletteSize > 0

    // Host compartida ya resuelta y su Canvas; null mientras no haya.
    property Item paletteHost: null
    property Item sharedPaletteCanvas: null
    property bool paletteHostResolved: false
    // Canvas efectiva de la paleta: la compartida si la hay, si no la de
    // reserva propia. Nombre histórico: es lo que lee paletteTextureSource.
    readonly property Item paletteSourceItem: root.sharedPaletteCanvas !== null ? root.sharedPaletteCanvas : paletteFallbackLoader.item

    function cssColor(value) {
        if (value === null || value === undefined)
            return "rgba(0,0,0,0)";
        if (typeof value === "string")
            return value;
        var r = Math.max(0, Math.min(255, Math.round(Number(value.r) * 255)));
        var g = Math.max(0, Math.min(255, Math.round(Number(value.g) * 255)));
        var b = Math.max(0, Math.min(255, Math.round(Number(value.b) * 255)));
        var a = Math.max(0, Math.min(1, Number(value.a)));
        return "rgba(" + r + "," + g + "," + b + "," + a.toFixed(3) + ")";
    }

    function modeForStyle(value) {
        const key = String(value || "auto").trim().toLowerCase();
        if (key === "duotone" || key === "duo")
            return 2;
        if (key === "mono" || key === "monochrome" || key === "monocromo")
            return 3;
        if (key === "glow" || key === "halo" || key === "brillo")
            return 4;
        if (key === "original" || key === "none")
            return 5;
        return 1;
    }

    // Paleta ya convertida a rgba(): es lo que guarda la host, para que su
    // Canvas no dependa de ninguna instancia concreta del dock.
    function paletteCssColors() {
        const colors = [];
        const source = root.palette || [];
        for (var i = 0; i < source.length; ++i)
            colors.push(root.cssColor(source[i]));
        return colors;
    }

    function paletteKeyFor(colors) {
        return (colors || []).join(",");
    }

    // Raíz del árbol de esta instancia (la raíz de la ventana si está en
    // una): ahí vive la host única, sobreviviendo a los delegados.
    function paletteRootItem() {
        var top = root;
        while (top && top.parent)
            top = top.parent;
        return top;
    }

    // Si la clave de la host no es la mía, la host se repinta una sola vez
    // (tema nuevo) y todas las instancias programan su textura al volver.
    function syncPaletteHost(host) {
        const colors = root.paletteCssColors();
        const key = root.paletteKeyFor(colors);
        if (host.paletteKey === key)
            return;
        host.paletteCss = colors;
        host.paletteKey = key;
        if (host.paletteCanvas)
            host.paletteCanvas.requestPaint();
    }

    // Adopta la host de otra instancia o crea la única bajo la raíz.
    function ensurePaletteHost() {
        if (root.paletteHost !== null)
            return root.paletteHost;
        const parentItem = root.paletteRootItem();
        if (!parentItem || parentItem === root)
            return null;
        const siblings = parentItem.children || [];
        for (var i = 0; i < siblings.length; ++i) {
            if (siblings[i].objectName === "kabutoDockPaletteHost") {
                root.paletteHost = siblings[i];
                root.sharedPaletteCanvas = siblings[i].paletteCanvas;
                root.syncPaletteHost(root.paletteHost);
                return root.paletteHost;
            }
        }
        const colors = root.paletteCssColors();
        const host = paletteHostComponent.createObject(parentItem, {
            "paletteCss": colors,
            "paletteKey": root.paletteKeyFor(colors)
        });
        if (host !== null && host !== undefined) {
            root.paletteHost = host;
            root.sharedPaletteCanvas = host.paletteCanvas;
        }
        return root.paletteHost;
    }

    function resolvePaletteHost() {
        if (root.sharePalette)
            root.ensurePaletteHost();
        root.paletteHostResolved = true;
        Qt.callLater(function() { paletteTextureSource.scheduleUpdate(); });
    }

    // Repinta la paleta al cambiar el tema: con host, sólo se repinta si
    // la clave cambió; cada instancia programa su textura congelada. La
    // Canvas de reserva la repinta el handler de abajo (literal histórico).
    function refreshPalette() {
        const host = root.sharePalette ? root.ensurePaletteHost() : null;
        if (host !== null)
            root.syncPaletteHost(host);
        Qt.callLater(function() { paletteTextureSource.scheduleUpdate(); });
    }

    Behavior on intensity {
        NumberAnimation {
            duration: Theme.durFast
            easing.type: Easing.OutQuart
        }
    }

    Component.onCompleted: root.resolvePaletteHost()

    // Textura Nx1 con la paleta: una sola Canvas pinta un rectángulo de 1 px
    // por token (26 objetos Rectangle menos por icono). Es el mismo contrato
    // de entrada que el shader ya lee: N celdas Nx1 muestreadas en (i+0.5)/N.
    // Manual (sin binding continuo): se repinta solo al cambiar la lista de
    // tokens, y el ShaderEffectSource que la consume tiene su textura
    // congelada. Esta Canvas es la de reserva histórica, para cuando no
    // hay host compartida que resolver; su dibujo no cambia.
    Component {
        id: paletteCanvasComponent

        Canvas {
            id: paletteSourceItem

            width: Math.max(1, root.paletteSize)
            height: 1
            antialiasing: false
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Immediate
            // Visible con opacidad 0 (como el Item anterior) para que la Canvas
            // entre en el grafo de la escena y pinte siempre; hideSource la
            // retira de la salida cuando ShaderEffectSource la captura.
            visible: true
            opacity: 0

            onPaint: {
                var ctx = getContext("2d");
                ctx.reset();
                ctx.globalCompositeOperation = "source-over";
                ctx.fillStyle = "rgba(0,0,0,0)";
                ctx.fillRect(0, 0, width, height);
                for (var i = 0; i < root.paletteSize; ++i) {
                    ctx.fillStyle = root.cssColor(root.palette[i]);
                    ctx.fillRect(i, 0, 1, 1);
                }
            }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }
    }

    // La reserva sólo se instancia si no hubo host que compartir.
    Loader {
        id: paletteFallbackLoader

        active: root.paletteHostResolved && (!root.sharePalette || root.paletteHost === null)
        sourceComponent: paletteCanvasComponent
    }

    // Host única por ventana: Item invisible (0x0, sin clip) con la Canvas
    // Nx1 de la paleta ya convertida. Vive bajo la raíz del árbol, así que
    // sobrevive a los delegados del dock y muere con la ventana.
    Component {
        id: paletteHostComponent

        Item {
            id: paletteHostItem

            objectName: "kabutoDockPaletteHost"
            width: 0
            height: 0
            visible: true

            property var paletteCss: []
            property string paletteKey: ""
            readonly property Item paletteCanvas: sharedPaletteCanvasItem

            Canvas {
                id: sharedPaletteCanvasItem

                width: Math.max(1, paletteHostItem.paletteCss ? paletteHostItem.paletteCss.length : 0)
                height: 1
                antialiasing: false
                renderTarget: Canvas.Image
                renderStrategy: Canvas.Immediate
                // Mismo truco que la reserva: visible con opacidad 0 para
                // entrar en el grafo; el hideSource de cada ShaderEffectSource
                // la retira de la salida al capturarla.
                visible: true
                opacity: 0

                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    ctx.globalCompositeOperation = "source-over";
                    ctx.fillStyle = "rgba(0,0,0,0)";
                    ctx.fillRect(0, 0, width, height);
                    const colors = paletteHostItem.paletteCss || [];
                    for (var i = 0; i < colors.length; ++i) {
                        ctx.fillStyle = colors[i];
                        ctx.fillRect(i, 0, 1, 1);
                    }
                }
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
            }
        }
    }

    // Textura Nx1 de esta instancia sobre la Canvas efectiva (compartida o
    // de reserva): mismos ajustes que antes, sin re-render por fotograma.
    ShaderEffectSource {
        id: paletteTextureSource
        sourceItem: paletteSourceItem
        hideSource: true
        visible: false
        smooth: false
        recursive: false
        // La paleta cambia sólo al cambiar tema/perfil: no hace falta
        // re-renderizar la textura en cada fotograma.
        live: false
        Component.onCompleted: scheduleUpdate()
    }

    Connections {
        target: root
        function onPaletteChanged() {
            root.refreshPalette();
            if (root.paletteHost === null && root.paletteSourceItem !== null)
                paletteSourceItem.requestPaint();
        }
        function onPaletteSizeChanged() {
            root.refreshPalette();
            if (root.paletteHost === null && root.paletteSourceItem !== null)
                paletteSourceItem.requestPaint();
        }
    }

    Component {
        id: shaderComponent

        Item {
            anchors.fill: parent

            ShaderEffectSource {
                id: iconTextureSource
                sourceItem: root.sourceItem
                hideSource: true
                recursive: false
                smooth: true
                // El icono es estático: se actualiza a mano cuando cambia su
                // fuente o el estado de carga, sin re-renderizar cada cuadro.
                live: false
            }

            Connections {
                target: root.sourceItem

                function onSourceChanged() {
                    iconTextureSource.scheduleUpdate();
                }

                function onStatusChanged() {
                    iconTextureSource.scheduleUpdate();
                }
            }

            Connections {
                target: root

                function onSourceItemChanged() {
                    iconTextureSource.scheduleUpdate();
                }

                function onVisibleChanged() {
                    if (root.visible)
                        iconTextureSource.scheduleUpdate();
                }

                function onDrawingChanged() {
                    if (root.drawing)
                        iconTextureSource.scheduleUpdate();
                }
            }

            Component.onCompleted: iconTextureSource.scheduleUpdate()

            ShaderEffect {
                anchors.fill: parent
                property var source: iconTextureSource
                property var paletteTexture: paletteTextureSource
                property real paletteSize: root.paletteSize
                property real intensity: root.boundedIntensity
                property real sharpness: root.boundedSharpness
                property real mode: root.boundedMode
                property color tintColor: root.tintColor
                property color shadowColor: root.shadowColor
                property color highlightColor: root.highlightColor
                property color surfaceColor: root.surfaceColor
                property real contrastFloor: root.boundedContrastFloor
                property real detail: root.boundedDetail

                vertexShader: Qt.resolvedUrl("shaders/docktint.vert.qsb")
                fragmentShader: Qt.resolvedUrl("shaders/docktint.frag.qsb")
            }
        }
    }

    Loader {
        id: shaderLoader
        anchors.fill: parent
        active: root.drawing
        sourceComponent: shaderComponent
    }
}
