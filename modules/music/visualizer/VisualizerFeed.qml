import Quickshell
import Quickshell.Io
import QtQuick
import "../../../theme"
import "lib/spectrum.js" as SpectrumMath

/*
  Lector del sampler de espectro para el visualizador de fondo.

  Reutiliza kabuto-spectrumfeed a través del singleton compartido
  SpectrumFeed (cava a 128 bandas, 30 fps en waves.json) y entrega los niveles
  ya normalizados 0..1 junto con si el frame tiene señal. El sampler sólo vive
  mientras hay clientes: lo comparte con el modo compacto y Marea sin pisar
  sus contratos.
*/
Item {
    id: root

    property bool active: false
    property var levels: []
    property real peak: 0
    property bool sourceSounding: false
    property bool holdingFeed: false

    function syncFeed() {
        if (root.active && !root.holdingFeed) {
            root.holdingFeed = true;
            SpectrumFeed.acquire();
        } else if (!root.active && root.holdingFeed) {
            root.holdingFeed = false;
            SpectrumFeed.release();
        }
    }

    onActiveChanged: {
        root.syncFeed();
        if (!root.active) {
            root.levels = [];
            root.peak = 0;
            root.sourceSounding = false;
        }
    }

    Component.onCompleted: root.syncFeed()

    Component.onDestruction: {
        if (root.holdingFeed) {
            root.holdingFeed = false;
            SpectrumFeed.release();
        }
    }

    // La lista es `list<int>` por la misma razón que en Spectrum.qml: con
    // `var`, el JsonAdapter entrega una QVariantList y Quickshell 0.3.2
    // revienta al convertirla a JavaScript en cada recarga.
    FileView {
        id: waves
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: Quickshell.env("HOME") + "/.cache/caparazon/waves.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: wavesAdapter
            property list<int> spec: []
        }
    }

    // A 30 fps, como publica el sampler. Motion suaviza a su propio ritmo
    // (30/45/60) sobre estos niveles, así que no se pierde resolución.
    Timer {
        running: root.active
        interval: 33
        repeat: true
        onTriggered: {
            var frame = SpectrumMath.levelsFromBytes(wavesAdapter.spec)
                || { levels: [], peak: 0 };
            var peak = Number(frame.peak);
            if (!isFinite(peak))
                peak = 0;
            root.levels = frame.levels || [];
            root.peak = peak;
            root.sourceSounding = frame.peak > 0.02;
        }
    }
}
