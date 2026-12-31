import QtQuick
import Quickshell

/*
  Adaptador de destino del vídeo compartido (sólo runtime Kani).

  Este archivo es el ÚNICO que referencia el tipo `VideoFrameRelay` del
  namespace Quickshell. WallpaperLayer lo carga vía Loader con `active`
  condicionado a `Quickshell.hasVersion(0, 3, ["video-frame-relay"])`, así
  que Quickshell C++ nunca llega a parsearlo (el Loader inactivo no carga el
  componente). Verificado con prototipo aislado: el tipo resuelve en Kani y
  el Loader inactivo no rompe.

  Reconecta todo en diferido (`Qt.callLater`): asignar source/sink y recibir
  el primer frame en el mismo turno puede perder el priming del relay, y
  varias propiedades a la vez no deben pisarse.
*/
Item {
    id: root

    // QVideoSink de la fuente compartida (host) y del VideoOutput destino.
    property var sourceSink: null
    property var targetSink: null
    // Congela ESTE destino (pausa por pantalla completa de esta salida): el
    // último fotograma queda en pantalla y el decodificador compartido sigue
    // si otra pantalla demanda reproducción.
    property bool paused: false
    readonly property bool ready: relayItem.ready
    readonly property var relayRef: relayItem

    onSourceSinkChanged: Qt.callLater(function () { relayItem.source = root.sourceSink; })
    onTargetSinkChanged: Qt.callLater(function () { relayItem.sink = root.targetSink; })
    onPausedChanged: Qt.callLater(function () { relayItem.paused = root.paused; })

    VideoFrameRelay {
        id: relayItem
        // Tope de 30 fps en el fan-out a cada pantalla: es el mismo tope que
        // la copia ligera H.264 del fondo (WallpaperSettings.optimizeFps), así
        // que con la copia cacheada no descarta frames, pero si se reproduce
        // el original a 60 fps deja de convertir/dibujar el frame dos veces
        // por pantalla. El relay limita por deadline (sin ráfaga de
        // recuperación al reanudar) y el primer frame (prime) pasa igual.
        maxFps: 30
    }
}
