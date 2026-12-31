import QtQuick
import "../../theme"
import "../../components"
import "../icons"

/*
  Selector compacto de borde para barra y dock.

  Las cuatro flechas sustituyen a las etiquetas largas de la propuesta y
  mantienen la dirección real del ajuste: arriba, abajo, izquierda o
  derecha.
*/

Item {
    id: root

    required property var options
    required property string value

    readonly property bool touchUi: HandheldMode.enabled

    signal picked(string key)

    implicitHeight: root.touchUi ? 46 : 30
    height: implicitHeight

    function iconFor(key) {
        if (key === "top")
            return "chevron-up";
        if (key === "bottom")
            return "chevron-down";
        if (key === "left")
            return "chevron-left";
        if (key === "right")
            return "chevron-right";
        return "layout";
    }

    Row {
        anchors.fill: parent
        spacing: 4

        Repeater {
            model: root.options

            delegate: StyledSurface {
                id: positionButton

                required property var modelData

                // Una opción puede venir inhabilitada (disabled: true): se
                // ve apagada y no responde al clic. El índice del modelo
                // respeta el estado del Modo Marea.
                readonly property bool optionDisabled: modelData.disabled === true
                readonly property bool current: modelData.key === root.value

                // Las flechas reparten el ancho disponible en partes iguales.
                width: root.options && root.options.length > 0
                    ? (root.width - (root.options.length - 1) * 4)
                        / root.options.length
                    : 0
                height: root.height
                radius: root.touchUi ? 14 : 10
                variant: positionButton.current ? "primary" : "chip"
                showBorder: false
                opacity: positionButton.optionDisabled ? 0.35 : 1

                LineIcon {
                    anchors.centerIn: parent
                    name: root.iconFor(positionButton.modelData.key)
                    size: root.touchUi ? 24 : 18
                    color: positionButton.current
                        ? Theme.surfaceItemColor("primary")
                        : Theme.iconTint
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !positionButton.optionDisabled
                    cursorShape: positionButton.optionDisabled
                        ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: root.picked(positionButton.modelData.key)
                }
            }
        }
    }
}
