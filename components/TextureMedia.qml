import QtQuick
import QtQuick.Effects
import QtMultimedia
import "../theme"

/*
  Medio de la apariencia «Textura»: pinta una imagen, GIF animado o vídeo
  dentro de la silueta de StyledSurface (radio, chaflán, labio o lado pegado)
  con una máscara alfa. El medio va debajo del degradado/velo del tema, que
  mantiene la legibilidad de textos e iconos.

  Sólo se instancia en las superficies exteriores (barra, dock, menú y fondo)
  cuando el perfil Textura está activo y hay una fuente; las tarjetas y chips
  interiores son translúcidos y dejan ver la textura de la superficie madre.
  El vídeo no lleva audio y se pausa cuando la superficie deja de verse.

  Cuando kabuto-texture prepara la fuente, las imágenes fijas usan el archivo
  cacheado y las animaciones (GIF) se reproducen desde un único PNG en rejilla
  (atlas) desplazando la ventana de recorte: una sola textura subida y ningún
  decodificador por fotograma. Si no hay preparación, se conserva el fallback
  directo con Image/AnimatedImage/MediaPlayer.
*/
Item {
    id: root

    property string source: ""
    property string kind: "image"
    property bool playing: true
    // Medio cacheado por kabuto-texture (rutas file:// listas para Image).
    property string preparedImageSource: ""
    // Primer fotograma cacheado (póster) mientras se prepara el atlas.
    property string posterSource: ""
    property string atlasPath: ""
    property int atlasFrames: 1
    property int atlasFps: 10
    property int atlasColumns: 1
    property int atlasRows: 1
    property int atlasTileWidth: 0
    property int atlasTileHeight: 0
    // Duración real del bucle (0 = desconocida: se deriva de atlasFps).
    property int atlasDurationMs: 0
    // Fase común del atlas (epoch ms): el fotograma se calcula por tiempo
    // absoluto desde este instante, igual en todas las superficies.
    property real atlasEpochMs: 0
    property int frameIndex: 0
    // Opacidad del medio; la máscara se mantiene siempre opaca para recortar
    // con el alfa completo aunque la textura sea tenue.
    property real fillOpacity: 1
    // Silueta que se recorta; StyledSurface pasa su outlinePath como closure.
    property var outlinePath: null
    // Cambia cuando cambia la geometría del perfil para repintar la máscara.
    property string shapeKey: ""
    property color maskColor: Theme.m3OnSurface
    property string errorText: ""

    // Tamaño físico estable para acotar póster/imagen con sourceSize: se
    // recalcula sólo al cambiar la geometría de la superficie (o la escala
    // de sesión), nunca por fotograma; un sourceSize dinámico recargaría
    // la imagen en cada cambio (oficial Qt: «changing sourceSize reloads»).
    // El atlas NO usa esto: debe conservar la rejilla completa.
    readonly property int boundedWidth: Math.max(1, Math.ceil(
        root.width * ShellLayout.shellScale))
    readonly property int boundedHeight: Math.max(1, Math.ceil(
        root.height * ShellLayout.shellScale))

    signal failed(string message)

    readonly property bool isVideo: root.kind === "video"
    readonly property bool isAnimated: root.kind === "animated"
    readonly property bool isImage: root.kind === "image"
    property bool atlasFailed: false
    readonly property bool useAtlas: root.atlasPath !== "" && root.atlasFrames > 1
        && root.atlasColumns > 0 && root.atlasRows > 0
        && root.atlasColumns * root.atlasRows >= root.atlasFrames
        && root.atlasTileWidth > 0 && root.atlasTileHeight > 0
        && !root.atlasFailed
    // El póster sólo bloquea al original mientras se espera una preparación
    // válida. Si el atlas es incoherente o falla, el vídeo/GIF debe animarse.
    readonly property bool posterActive: root.kind !== "image" && !root.useAtlas
        && !root.atlasFailed
        && root.posterSource.length > 0

    function reportFailure(message) {
        if (root.errorText === message)
            return;
        root.errorText = message;
        root.failed(message);
    }

    function clearFailure() {
        if (root.errorText.length > 0)
            root.errorText = "";
    }

    function refreshMask() {
        if (maskTexture)
            maskTexture.scheduleUpdate();
    }

    onSourceChanged: {
        root.frameIndex = 0;
        root.atlasFailed = false;
        root.clearFailure();
        maskCanvas.requestPaint();
    }
    onAtlasPathChanged: {
        root.frameIndex = 0;
        root.atlasFailed = false;
        root.clearFailure();
    }
    onAtlasFramesChanged: {
        const total = Math.max(1, root.atlasFrames);
        if (root.frameIndex >= total)
            root.frameIndex = root.frameIndex % total;
    }
    onKindChanged: root.clearFailure()
    onVisibleChanged: {
        if (visible) {
            maskCanvas.requestPaint();
            Qt.callLater(root.refreshMask);
        }
    }
    onMaskColorChanged: maskCanvas.requestPaint()
    onPlayingChanged: {
        if (!root.isVideo)
            return;
        if (root.playing) {
            if (player.mediaStatus >= MediaPlayer.LoadedMedia
                    && player.mediaStatus !== MediaPlayer.InvalidMedia
                    && player.playbackState !== MediaPlayer.PlayingState)
                player.play();
        } else if (player.playbackState === MediaPlayer.PlayingState) {
            player.pause();
        }
    }
    onShapeKeyChanged: maskCanvas.requestPaint()
    onOutlinePathChanged: maskCanvas.requestPaint()
    onWidthChanged: maskCanvas.requestPaint()
    onHeightChanged: maskCanvas.requestPaint()

    // Máscara alfa con la silueta exacta de la superficie. Se actualiza a
    // mano (live: false) cuando cambia la geometría, no en cada fotograma.
    Canvas {
        id: maskCanvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const ctx = getContext("2d");
            if (!ctx)
                return;
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w <= 0 || h <= 0)
                return;
            ctx.fillStyle = root.maskColor;
            if (typeof root.outlinePath === "function") {
                root.outlinePath(ctx, w, h);
                ctx.fill();
            } else {
                ctx.fillRect(0, 0, w, h);
            }
            Qt.callLater(root.refreshMask);
        }
        onVisibleChanged: if (visible) requestPaint()
        Component.onCompleted: requestPaint()
    }

    ShaderEffectSource {
        id: maskTexture
        sourceItem: maskCanvas
        hideSource: true
        live: false
        recursive: false
        smooth: true
        visible: false
        Component.onCompleted: scheduleUpdate()
    }

    Item {
        id: mediaClip
        anchors.fill: parent
        visible: root.visible
            && (root.source.length > 0 || root.atlasPath.length > 0)
            && root.width > 0 && root.height > 0
        opacity: root.fillOpacity
        layer.enabled: visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: maskTexture
        }

        // Atlas PNG animado: un solo Image cargado y recortado por celda.
        // Al avanzar el fotograma sólo cambian x/y; no se decodifica nada.
        Item {
            id: atlasViewport
            anchors.fill: parent
            clip: true
            visible: root.useAtlas
            readonly property real atlasScale:
                root.atlasTileWidth > 0 && root.atlasTileHeight > 0
                    ? Math.max(width / root.atlasTileWidth,
                        height / root.atlasTileHeight) : 1
            readonly property real scaledTileWidth:
                root.atlasTileWidth * atlasScale
            readonly property real scaledTileHeight:
                root.atlasTileHeight * atlasScale
            readonly property int columns: Math.max(1, root.atlasColumns)
            readonly property int rows: Math.max(1, root.atlasRows)
            readonly property int currentColumn:
                Math.max(0, root.frameIndex) % columns
            readonly property int currentRow:
                Math.floor(Math.max(0, root.frameIndex) / columns) % rows
            // Cadencia del bucle en el mismo ámbito que la consume el Timer:
            // leerla como atlasViewport.frameMs desde fuera devolvía
            // undefined y el índice nunca avanzaba.
            readonly property int frameMs: root.atlasDurationMs > 0
                ? Math.max(1, Math.round(root.atlasDurationMs
                    / Math.max(1, root.atlasFrames)))
                : Math.round(1000 / Math.max(1, root.atlasFps))

            Image {
                id: atlasImage
                source: root.useAtlas ? root.atlasPath : ""
                visible: root.useAtlas
                x: (atlasViewport.width - atlasViewport.scaledTileWidth) / 2
                    - atlasViewport.currentColumn * root.atlasTileWidth
                        * atlasViewport.atlasScale
                y: (atlasViewport.height - atlasViewport.scaledTileHeight) / 2
                    - atlasViewport.currentRow * root.atlasTileHeight
                        * atlasViewport.atlasScale
                width: root.atlasTileWidth * atlasViewport.columns
                    * atlasViewport.atlasScale
                height: root.atlasTileHeight * atlasViewport.rows
                    * atlasViewport.atlasScale
                fillMode: Image.Stretch
                cache: true
                asynchronous: true
                smooth: true
                onStatusChanged: {
                    if (!root.useAtlas || source.length === 0)
                        return;
                    if (status === Image.Error) {
                        root.atlasFailed = true;
                        root.reportFailure("No se pudo cargar la textura animada; se usa el original.");
                    } else if (status === Image.Ready) {
                        root.clearFailure();
                    }
                }
            }
        }

        // El fotograma sale de la fase común (epoch): la repetición no deriva
        // entre superficies ni se desplaza con cada tick del temporizador.
        // frameMs vive en atlasViewport (arriba), junto a sus consumidores.
        Timer {
            id: atlasTimer
            interval: Math.max(16, atlasViewport.frameMs)
            repeat: true
            triggeredOnStart: true
            running: root.playing && root.visible && root.useAtlas
                && root.atlasFrames > 1
            onTriggered: {
                const total = Math.max(1, root.atlasFrames);
                const frameMs = Math.max(1, atlasViewport.frameMs);
                const elapsed = Math.max(0, Date.now() - root.atlasEpochMs);
                root.frameIndex = Math.floor(elapsed / frameMs) % total;
            }
        }

        Image {
            id: posterImage
            anchors.fill: parent
            visible: root.posterActive
            source: visible ? root.posterSource : ""
            // Acotado al tamaño físico: sin sourceSize se retenía la
            // textura a resolución de origen por superficie exterior.
            sourceSize.width: root.boundedWidth
            sourceSize.height: root.boundedHeight
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            // Ya acotado a tamaño pintado: mipmap sólo añadiría +33 % de
            // VRAM y excluiría la textura del atlas.
            mipmap: false
            smooth: true
            onStatusChanged: {
                if (!visible || source.length === 0)
                    return;
                if (status === Image.Error)
                    root.reportFailure("No se pudo cargar el póster de la textura.");
                else if (status === Image.Ready)
                    root.clearFailure();
            }
        }

        Image {
            id: imageLayer
            anchors.fill: parent
            visible: root.isImage && !root.useAtlas
            source: root.isImage && !root.useAtlas
                ? (root.preparedImageSource.length > 0
                    ? root.preparedImageSource : root.source)
                : ""
            // Acotado al tamaño físico (ver boundedWidth): la textura no
            // se retiene a resolución de origen en cada superficie.
            sourceSize.width: root.boundedWidth
            sourceSize.height: root.boundedHeight
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: root.preparedImageSource.length > 0
            // Tamaño ya acotado al pintado: sin cadena mipmap (VRAM/atlas).
            mipmap: false
            smooth: true
            onStatusChanged: {
                if (root.kind !== "image" || root.useAtlas)
                    return;
                if (status === Image.Error)
                    root.reportFailure("No se pudo cargar la imagen.");
                else if (status === Image.Ready)
                    root.clearFailure();
            }
        }

        AnimatedImage {
            id: animatedLayer
            anchors.fill: parent
            visible: root.isAnimated && !root.useAtlas
                && !root.posterActive
            source: root.isAnimated && !root.useAtlas
                && !root.posterActive ? root.source : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            playing: root.isAnimated && !root.useAtlas
                && !root.posterActive && root.playing
            onStatusChanged: {
                if (root.kind !== "animated" || root.useAtlas
                        || root.posterActive)
                    return;
                if (status === AnimatedImage.Error)
                    root.reportFailure("No se pudo cargar el GIF.");
                else if (status === AnimatedImage.Ready)
                    root.clearFailure();
            }
        }

        VideoOutput {
            id: videoOutput
            anchors.fill: parent
            visible: root.isVideo && !root.useAtlas
                && !root.posterActive
                && player.error === MediaPlayer.NoError
                && player.mediaStatus !== MediaPlayer.InvalidMedia
                && player.mediaStatus > MediaPlayer.NoMedia
            fillMode: VideoOutput.PreserveAspectCrop
        }

        MediaPlayer {
            id: player
            source: root.isVideo && !root.useAtlas
                && !root.posterActive ? root.source : ""
            videoOutput: videoOutput
            audioOutput: null
            autoPlay: root.isVideo && !root.useAtlas
                && !root.posterActive && root.playing
            loops: MediaPlayer.Infinite
            onErrorChanged: {
                if (root.kind === "video" && error !== MediaPlayer.NoError)
                    root.reportFailure("No se pudo reproducir el vídeo.");
            }
            onMediaStatusChanged: {
                if (root.kind !== "video" || root.useAtlas
                        || root.posterActive)
                    return;
                if (mediaStatus === MediaPlayer.InvalidMedia) {
                    root.reportFailure("No se pudo cargar el vídeo.");
                } else if (mediaStatus === MediaPlayer.LoadedMedia
                        || mediaStatus === MediaPlayer.BufferingMedia
                        || mediaStatus === MediaPlayer.BufferedMedia) {
                    root.clearFailure();
                    if (root.playing && playbackState !== MediaPlayer.PlayingState)
                        player.play();
                }
            }
        }
    }
}
