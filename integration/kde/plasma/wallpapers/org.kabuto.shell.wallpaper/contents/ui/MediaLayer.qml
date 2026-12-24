import QtQuick
import QtMultimedia
import "WallpaperCore.js" as Core

/*
  Una capa del fondo de Kabuto Shell para Plasma 6.

  Cada capa tiene su propia fuente y su propio decodificador: imagen fija o
  medio animado (GIF o vídeo) silenciado en bucle. Tanto los GIF como los
  vídeos pasan por MediaPlayer + VideoOutput (el mismo camino que Ax-Less),
  porque AnimatedImage no reproduce de forma fiable GIF grandes. La capa
  informa con contentReady cuando su renderer ya tiene contenido y con
  contentFailed si el archivo no se puede abrir; el plugin principal decide
  cuándo entrar y salir.
*/
Item {
    id: layer

    property string sourcePath: ""
    property string kind: ""
    property bool active: false
    property bool preloading: false
    property bool playbackEnabled: true
    property bool kbActive: false
    property int fillMode: 2
    property bool ready: false
    property bool failed: false

    signal contentReady()
    signal contentFailed()

    opacity: 0
    scale: 1
    property real slideOffset: 0
    transform: Translate {
        x: layer.slideOffset * layer.width
    }

    function imageFillMode() {
        if (layer.fillMode === 0)
            return Image.Stretch;
        if (layer.fillMode === 1)
            return Image.PreserveAspectFit;
        if (layer.fillMode === 3)
            return Image.Tile;
        if (layer.fillMode === 4)
            return Image.Pad;
        return Image.PreserveAspectCrop;
    }

    function videoFillMode() {
        if (layer.fillMode === 0)
            return VideoOutput.Stretch;
        if (layer.fillMode === 1)
            return VideoOutput.PreserveAspectFit;
        return VideoOutput.PreserveAspectCrop;
    }

    readonly property bool mediaKind: layer.kind === "video"
        || layer.kind === "animated"

    function updatePlayback() {
        if (!layer.mediaKind) {
            videoPlayer.pause();
            return;
        }
        const shouldPlay = layer.playbackEnabled
            && layer.sourcePath !== ""
            && (layer.active || layer.preloading);
        if (shouldPlay) {
            if (videoPlayer.playbackState !== MediaPlayer.PlayingState)
                videoPlayer.play();
        } else {
            videoPlayer.pause();
        }
    }

    function reset() {
        videoPlayer.pause();
        videoPlayer.stop();
        sourcePath = "";
        kind = "";
        active = false;
        preloading = false;
        kbActive = false;
        ready = false;
        failed = false;
        opacity = 0;
        scale = 1;
        slideOffset = 0;
        z = 0;
        content.scale = 1;
        kbTranslate.x = 0;
        kbTranslate.y = 0;
    }

    onSourcePathChanged: layer.updatePlayback()
    onKindChanged: layer.updatePlayback()
    onActiveChanged: layer.updatePlayback()
    onPreloadingChanged: layer.updatePlayback()
    onPlaybackEnabledChanged: layer.updatePlayback()
    onMediaKindChanged: layer.updatePlayback()
    Component.onCompleted: layer.updatePlayback()

    Item {
        id: content

        anchors.fill: parent
        scale: 1
        transformOrigin: Item.Center
        transform: Translate {
            id: kbTranslate
            x: 0
            y: 0
        }

        Image {
            id: stillImage

            anchors.fill: parent
            visible: layer.kind === "image"
            source: layer.kind === "image"
                ? Core.fileUrl(layer.sourcePath) : ""
            fillMode: layer.imageFillMode()
            asynchronous: true
            mipmap: true
            cache: false
            smooth: true
            onStatusChanged: {
                if (layer.kind !== "image" || layer.sourcePath === "")
                    return;
                if (status === Image.Ready)
                    layer.contentReady();
                else if (status === Image.Error)
                    layer.contentFailed();
            }
        }

        MediaPlayer {
            id: videoPlayer

            source: layer.mediaKind
                ? Core.fileUrl(layer.sourcePath) : ""
            loops: MediaPlayer.Infinite
            autoPlay: false
            audioOutput: AudioOutput {
                muted: true
                volume: 0
            }
            videoOutput: VideoOutput {
                id: videoOutput

                anchors.fill: parent
                fillMode: layer.videoFillMode()
                visible: layer.mediaKind
            }
            onSourceChanged: layer.updatePlayback()
            onMediaStatusChanged: {
                if (!layer.mediaKind || layer.sourcePath === "")
                    return;
                if (mediaStatus === MediaPlayer.LoadedMedia
                        || mediaStatus === MediaPlayer.BufferedMedia) {
                    layer.updatePlayback();
                    layer.contentReady();
                } else if (mediaStatus === MediaPlayer.InvalidMedia) {
                    layer.contentFailed();
                }
            }
            onErrorOccurred: function(error, errorString) {
                if (error === MediaPlayer.NoError || !layer.mediaKind)
                    return;
                console.warn("wallpaper KDE: error de medio:",
                    String(errorString || ""));
                layer.contentFailed();
            }
        }
    }

    // Ken Burns sólo en imágenes fijas; no toca opacidad, escala ni
    // desplazamiento de la capa que anima la transición.
    ParallelAnimation {
        id: kenBurns

        running: layer.kbActive && layer.kind === "image"
        onStopped: {
            content.scale = 1;
            kbTranslate.x = 0;
            kbTranslate.y = 0;
        }

        SequentialAnimation {
            loops: Animation.Infinite
            NumberAnimation {
                target: content
                property: "scale"
                from: 1.02
                to: 1.08
                duration: 16000
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: content
                property: "scale"
                from: 1.08
                to: 1.02
                duration: 16000
                easing.type: Easing.InOutSine
            }
        }
        SequentialAnimation {
            loops: Animation.Infinite
            NumberAnimation {
                target: kbTranslate
                property: "x"
                from: -layer.width * 0.006
                to: layer.width * 0.006
                duration: 13000
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: kbTranslate
                property: "x"
                from: layer.width * 0.006
                to: -layer.width * 0.006
                duration: 13000
                easing.type: Easing.InOutSine
            }
        }
        SequentialAnimation {
            loops: Animation.Infinite
            NumberAnimation {
                target: kbTranslate
                property: "y"
                from: -layer.height * 0.004
                to: layer.height * 0.004
                duration: 18000
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: kbTranslate
                property: "y"
                from: layer.height * 0.004
                to: -layer.height * 0.004
                duration: 18000
                easing.type: Easing.InOutSine
            }
        }
    }
}
