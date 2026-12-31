import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../theme"

/*
  Esquinas redondeadas de pantalla (equivalente a enableCorners/ScreenCorners
  de Ambxst): cuñas por monitor, sin entrada ni reserva, que simulan el
  redondeo físico del panel. Se activan desde Apariencia → Forma
  (ThemeStyle.screenCorners), exigen un perfil con radio > 0 y permanecen
  siempre visibles, también sobre ventanas a pantalla completa.

  Cada monitor usa dos bandas finas (superior e inferior, de alto cornerSize)
  en una PanelWindow en capa Overlay: KWin sube las ventanas activas a
  pantalla completa a ActiveLayer (por encima de Top/Above), así que en Top
  las esquinas quedarían tapadas. Dos bandas evitan tanto una superficie
  transparente a pantalla completa (su buffer de swapchain costaba decenas
  de MB en 4K) como los cuatro contextos OpenGL por monitor que antes
  costaban las cuatro PanelWindow mínimas. El scope "utility" mantiene el
  tipo KWin fuera del WindowHeap de Overview y sin slidingnotifications /
  fadingpopups; el mask 0 deja pasar el puntero.
*/
Item {
    id: root

    required property var modelData
    property var screen: null
    // Se conserva la propiedad por compatibilidad con shell.qml, pero las
    // cuñas ya no se ocultan cuando hay una ventana a pantalla completa.
    property var windows: []
    property int cornerSize: Theme.roundness > 0 && !Theme.cutCorners
        ? Theme.roundness + 4 : 0
    readonly property bool shown: ThemeStyle.screenCorners
        && ThemeStyle.loaded && root.cornerSize > 0

    component CornerStrip: PanelWindow {
        id: strip
        property var cornerScreen: null
        property string edge: "top"
        property int stripSize: 0
        property bool shown: false

        screen: strip.cornerScreen
        visible: strip.shown
        color: "transparent"
        exclusiveZone: -2
        focusable: false
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "utility"
        mask: Region {
            x: 0
            y: 0
            width: 0
            height: 0
        }
        anchors {
            top: strip.edge === "top"
            bottom: strip.edge === "bottom"
            left: true
            right: true
        }
        implicitWidth: strip.cornerScreen
            ? strip.cornerScreen.width : 0
        implicitHeight: strip.stripSize

        ScreenCorner {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            corner: strip.edge === "top" ? "topLeft" : "bottomLeft"
            size: strip.stripSize
        }

        ScreenCorner {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            corner: strip.edge === "top" ? "topRight" : "bottomRight"
            size: strip.stripSize
        }
    }

    CornerStrip {
        cornerScreen: root.screen || root.modelData
        edge: "top"
        stripSize: root.cornerSize
        shown: root.shown
    }

    CornerStrip {
        cornerScreen: root.screen || root.modelData
        edge: "bottom"
        stripSize: root.cornerSize
        shown: root.shown
    }
}
