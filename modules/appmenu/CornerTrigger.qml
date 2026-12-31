import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../theme"

/*
  Esquina activa del lanzador.

  Superficie mínima de 12×12 px en la esquina inferior izquierda de cada
  monitor. Dejar el puntero quieto 160 ms (o tocar la esquina) emite
  `triggered`; el shell abre el menú de aplicaciones en esa misma pantalla.
  Está desactivada por defecto desde Configs → Barra y dock para no abrir el
  menú por accidente.

  Idea adaptada de la hot corner / Launchpad de Ryoku
  (origin/feat/desktop-experience, GPL-3.0), reimplementada para la capa
  overlay de Kabuto con namespace "utility", sin foco ni teclado.
*/
PanelWindow {
    id: root

    required property var modelData
    property bool enabled: false
    // Espera para confirmar intención: evita disparos al cruzar el borde.
    property int holdMs: 160
    property bool armed: true

    signal triggered()

    function fire() {
        holdTimer.stop();
        if (!root.enabled || !root.armed)
            return;
        // Ratón: hasta que el puntero salga de la esquina no se vuelve a
        // disparar (así cerrar el menú con Esc no lo reabre al instante).
        // Táctil: no hay hover de salida; se mantiene armado para que el
        // siguiente toque tras cerrar el menú vuelva a funcionar.
        if (!HandheldMode.enabled)
            root.armed = false;
        root.triggered();
    }

    visible: root.enabled
    implicitWidth: 12
    implicitHeight: 12
    color: "transparent"
    // Ignora la zona exclusiva de barra/dock y conserva el signo con
    // QT_SCALE_FACTOR, igual que el resto de overlays.
    exclusiveZone: -2
    focusable: false
    // Top: trigger del lanzador sobre ventanas normales; Overlay queda para
    // barra, dock, notch y el teclado virtual.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Scope reconocido por KWin: fuera del WindowHeap y sin deslizamiento.
    WlrLayershell.namespace: "utility"

    anchors {
        left: true
        bottom: true
    }

    onEnabledChanged: holdTimer.stop()

    Timer {
        id: holdTimer
        interval: root.holdMs
        repeat: false
        onTriggered: root.fire()
    }

    MouseArea {
        id: hitArea
        anchors.fill: parent
        hoverEnabled: !HandheldMode.enabled
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor

        onEntered: {
            if (root.enabled && root.armed)
                holdTimer.restart();
        }
        onExited: {
            holdTimer.stop();
            // Si la superficie se oculta porque el menú acaba de abrirse, no
            // se rearma: al cerrarlo con el puntero aún en la esquina no debe
            // reabrirse hasta salir y volver a entrar.
            if (root.enabled)
                root.armed = true;
        }
        onCanceled: {
            holdTimer.stop();
            if (root.enabled)
                root.armed = true;
        }
        onClicked: root.fire()
    }
}
