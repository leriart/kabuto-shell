import QtQuick
import Quickshell.Io

/*
  Vía en memoria del feed de espectro (sólo runtime Kani).

  Este archivo es el ÚNICO que referencia el tipo `RawLevelSource` de
  Quickshell.Io. SpectrumFeed.qml lo carga vía Loader con `source` por URL y
  `active` condicionado a la capacidad `raw-levels-stream`, así que
  Quickshell C++ nunca llega a parsearlo (el Loader inactivo no carga el
  archivo). Un `Component` inline con `sourceComponent:` NO sirve: el
  compilador QML resuelve sus tipos al crearse el Loader y rompe en C++
  (verificado: `RawLevelSource is not a type`).

  Los niveles 0..1 del parser (misma normalización que el sampler Go) se
  mapean a 0..255 aquí; el singleton se queda el contrato `spec`/`specTs`.
  El mapeo usa Math.round (mitad hacia arriba): el Go usa RoundToEven y la
  diferencia es ≤1 sólo en medios exactos .5, sin efecto visible a 30 fps.
*/
Item {
    id: root

    // Última muestra lista para publicar (bandas 0..255 + marca en segundos).
    property list<int> levels255: []
    property real ts: 0
    readonly property bool running: feed.running

    signal frameReady

    function start() { feed.running = true; }
    function stop() { feed.running = false; }

    RawLevelSource {
        id: feed
        bands: 128
        framerate: 30
        onLevelsChanged: {
            let out = [];
            const lv = feed.levels;
            for (let i = 0; i < lv.length; i++)
                out.push(Math.round(lv[i] * 255));
            root.levels255 = out;
            root.ts = Date.now() / 1000;
            root.frameReady();
        }
        onExited: root.frameExited()
    }

    signal frameExited
}
