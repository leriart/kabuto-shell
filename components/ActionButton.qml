import QtQuick
import "../theme"

/*
  Botón de acción accesible para el cromo de Kabuto.

  Es la capa de interacción reutilizable de los botones cuyo fondo y contenido
  visual ya aporta un StyledSurface/text del widget contenedor: conserva el
  aspecto y los bindings existentes y añade foco de teclado visible, semántica
  Accessible, activación con Intro/Espacio y cursor de mano. El anillo de foco
  usa los tokens Theme.m3Primary, igual que PillButton/RailButton/CompactToggle,
  sin controles de Qt ni colores fijos. HoverChip sólo pinta el hover y no
  consume clics ni gestiona foco, así que no cubre esta función.

  Uso: sustituir el MouseArea de una acción por:
      ActionButton {
          anchors.fill: parent
          label: "Guardar"
          description: "Vincula el calendario"
          checkable: true        // opcional, para acciones de alternancia
          checked: root.someState
          onClicked: root.save()
      }
*/
Item {
    id: root

    // Nombre y descripción para lectores de pantalla.
    property string label: ""
    property string description: ""
    // Estado de alternancia para acciones que encienden/apagan algo.
    property bool checkable: false
    property bool checked: false
    // Radio del anillo de foco (el del StyledSurface que contiene al botón).
    property real focusRadius: 10
    // Permite apagar el hover en táctil como en el resto de controles.
    property bool hoverEnabled: !HandheldMode.enabled

    readonly property bool containsMouse: hover.hovered
        || (input.hoverEnabled && input.containsMouse)
    readonly property bool hovered: root.containsMouse
    readonly property bool pressed: input.pressed

    signal clicked()
    signal triggered()
    signal pressAndHold()

    activeFocusOnTab: root.enabled && root.visible
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.description: root.description
    Accessible.focusable: true
    Accessible.checkable: root.checkable
    Accessible.checked: root.checked
    Accessible.onPressAction: root.activate()
    Accessible.onToggleAction: {
        if (root.checkable)
            root.activate();
    }

    function activate() {
        if (!root.enabled)
            return;
        root.clicked();
        root.triggered();
    }

    Keys.onReturnPressed: root.activate()
    Keys.onEnterPressed: root.activate()
    Keys.onSpacePressed: root.activate()

    HoverHandler {
        id: hover
        enabled: root.enabled && root.hoverEnabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    // Anillo de foco de teclado (1 px m3Primary, patrón del repo).
    Rectangle {
        anchors.fill: parent
        z: 50
        radius: root.focusRadius
        color: "transparent"
        border.width: root.activeFocus ? 1 : 0
        border.color: Theme.m3Primary
        visible: root.activeFocus
    }

    MouseArea {
        id: input
        anchors.fill: parent
        enabled: root.enabled
        acceptedButtons: Qt.LeftButton
        hoverEnabled: root.hoverEnabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.activate()
        onPressAndHold: root.pressAndHold()
    }
}
