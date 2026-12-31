import QtQuick
import "../../theme"

/*
  Escritorio KDE — tablero de Pantallas, Teclado y Comportamiento de ventanas.

  Cada tarjeta lee y aplica los ajustes reales de Plasma mediante los
  comandos de integración de KDE: KScreen para los monitores,
  kxkbrc/org.kde.keyboard para la distribución del teclado y kwinrc para el
  enfoque y el centrado de ventanas.
  La categoría vive en el menú secundario con su rail global: aquí no hay
  barra lateral ni otro scroll que el Flickable del panel. Tampoco lleva
  cabecera ni pie propios: las tarjetas miden su contenido y el tablero se
  desplaza con el resto del menú.
*/
Flickable {
    id: root

    clip: true
    contentWidth: width
    // Holgura inferior: el último elemento no queda pegado al borde
    // redondeado de la tarjeta al desplazar hasta el final.
    contentHeight: body.implicitHeight + 10
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    // Monitores ocupa todo el ancho porque lleva vista previa y controles.
    // En modo normal Teclado y Comportamiento comparten fila; en touch se
    // apilan a ancho completo para que los controles grandes respiren.
    readonly property bool touchLayout: HandheldMode.enabled
    readonly property real columnGap: 10
    readonly property real keyboardWidth: Math.max(260,
        Math.round((width - columnGap) * 0.58))
    readonly property real behaviorWidth: Math.max(180,
        width - columnGap - keyboardWidth)

    Column {
        id: body

        width: root.width
        spacing: 10

        MonitorsPanel {
            width: parent.width
        }

        Item {
            id: lowerRow

            width: parent.width
            height: root.touchLayout
                ? keyboardCard.height + root.columnGap + behaviorCard.height
                : Math.max(keyboardCard.height, behaviorCard.height)

            KeyboardLayoutPanel {
                id: keyboardCard

                x: 0
                y: 0
                width: root.touchLayout ? root.width : root.keyboardWidth
            }

            WindowBehaviorPanel {
                id: behaviorCard

                x: root.touchLayout ? 0 : root.keyboardWidth + root.columnGap
                y: root.touchLayout ? keyboardCard.height + root.columnGap : 0
                width: root.touchLayout ? root.width : root.behaviorWidth
            }
        }
    }
}
