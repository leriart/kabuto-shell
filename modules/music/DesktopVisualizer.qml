import Quickshell
import QtQuick
import "visualizer"

/*
  Visualizador de audio de fondo de Kabuto Shell.

  Vive como hijo de WallpaperLayer, dentro de su misma superficie
  layer-shell (Bottom en Plasma / Background en el resto): así queda
  siempre por encima de la imagen, GIF o vídeo del fondo y por debajo de
  ventanas, barra, dock y menús, sin depender del orden de apilado entre
  dos superficies distintas de la misma capa. Comparte ventana con el
  fondo (un contexto GL menos y ninguna superficie transparente extra).

  El motor es el port del visualizador de Ryoku (GPL-3.0, ver CONTRIBUTING.md):
  29 estilos, todos adaptados a los tokens de Kabuto, con sus ajustes por
  instancia y los globales de fps/adaptive. La fuente de audio es el
  sampler compartido de Kabuto (kabuto-spectrumfeed + SpectrumFeed a
  través de VisualizerFeed).

  Se enciende y configura desde Configs > Visualizador de audio; los ajustes
  los guarda MusicSettings (~/.config/kabuto/music-panel.json). shell.qml
  crea una WallpaperLayer por pantalla y cada una monta su propio
  DesktopVisualizer (VizItem normalizado y VisualizerView), así que ninguna
  comparte estado mutable. El sampler de audio sí es único y compartido por
  referencia en SpectrumFeed.
*/
Item {
    id: root

    // La capa de fondo lo crea sólo cuando está activado.
    property bool enabled: false
    // Pausa temporal por pantalla completa: mantiene el árbol montado pero
    // apaga el render y la captura del visualizador en esta salida.
    property bool paused: false
    // Compatibilidad con el contrato anterior: si no se pasa `settings`,
    // `visualizerStyle` decide el estilo (acepta alias antiguos).
    property string visualizerStyle: "bars"
    // MusicSettings de shell.qml; su desktopVisualizerConfig trae todos los
    // ajustes de la instancia.
    property var settings: null
    // Pantalla de la ventana de fondo (informativo; la geometría la hereda
    // del padre, que ocupa todo el monitor).
    property var screen: null

    // Configuración de respaldo para instancias sueltas sin MusicSettings.
    readonly property var fallbackConfig: ({
        "style": root.visualizerStyle
    })

    readonly property var configData: root.settings
        && root.settings.desktopVisualizerConfig
        ? root.settings.desktopVisualizerConfig
        : root.fallbackConfig

    // La ventana de fondo se mapea mientras el visualizador esté activo y
    // el audio no lleve tiempo callado. Cuando no hay sonido (tras el
    // fundido de silencio) o está pausado se oculta la capa entera si el
    // fondo tampoco está visible; el árbol QML y el sampler siguen vivos
    // para volver en cuanto llegue audio.
    readonly property bool shown: root.enabled && !root.paused
        && !visualizerView.silenceHidden
    readonly property bool active: root.enabled && !root.paused
    readonly property alias visualizerView: visualizerView

    anchors.fill: parent
    z: 10

    VizItem {
        id: vizConfig
        data: root.configData
    }

    VisualizerView {
        id: visualizerView
        anchors.fill: parent
        active: root.enabled && !root.paused
        cfg: vizConfig
    }
}
