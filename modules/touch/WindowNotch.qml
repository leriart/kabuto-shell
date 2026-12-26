import Quickshell
import Quickshell.Wayland
import QtQuick
import "../../theme"
import "../../components"
import "../icons"

/*
  Notch lateral del modo touch/handheld.

  Sustituye a los botones de la barra de título de KDE (que el script KWin
  kabuto-handheld oculta con noBorder) por una columna de botones táctiles de
  52 px pegada al borde izquierdo o derecho del monitor: aplicaciones, Configs
  rápidas, minimizar, maximizar/restaurar y cerrar la ventana activa.

  Es una superficie overlay por pantalla con namespace «utility», sin foco ni
  teclado; la máscara sólo deja interactivo el propio notch cuando está
  visible, así que el resto del escritorio sigue siendo clicable y durante el
  fundido de salida el notch no roba pulsaciones a la ventana o menú de abajo.
  La superficie permanece mapeada mientras el modo touch está activo para no
  parpadear al abrir/cerrar menús o cambiar entre apps y escritorio.
*/
PanelWindow {
    id: root

    required property var modelData
    property string side: "right"
    property bool hasWindow: false
    property bool maximized: false
    property bool fullScreen: false
    property bool suppressed: false

    signal appsRequested()
    signal quickSettingsRequested()
    signal controlRequested(string action)

    readonly property bool rightSide: root.side !== "left"
    readonly property int buttonSize: HandheldMode.notchButtonSize
    readonly property int notchWidth: HandheldMode.notchWidth
    // Franja transparente hacia dentro: la máscara no la cubre y deja aire
    // entre el notch y el contenido de las ventanas.
    readonly property int innerMargin: 8
    readonly property bool active: HandheldMode.enabled && HandheldMode.loaded
    readonly property bool shown: root.active
        && !root.fullScreen && !root.suppressed
    readonly property int contentHeight: notchColumn.implicitHeight + 16

    // Se conserva mapeada durante el fundido de salida (sólo opacidad, sin
    // deslizar ni escalar); antes de ocultarse del todo la máscara ya es 0×0.
    visible: root.active && (root.shown || notchBody.opacity > 0)
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: !root.rightSide
        right: root.rightSide
    }
    implicitWidth: root.notchWidth + root.innerMargin
    implicitHeight: root.screen ? root.screen.height : 1080
    // Ignora la zona exclusiva de barra/dock y conserva el signo con
    // QT_SCALE_FACTOR, como el resto de overlays.
    exclusiveZone: -2
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    // Scope reconocido por KWin: fuera del WindowHeap y sin deslizamiento.
    WlrLayershell.namespace: "utility"
    mask: Region { item: notch }

    component NotchButton: Item {
        id: button

        property string icon: ""
        property bool danger: false
        property bool available: true

        readonly property bool pressed: buttonMouse.pressed && button.available

        signal activated()

        width: root.buttonSize
        height: root.buttonSize
        opacity: button.available ? 1 : 0.35
        scale: button.pressed ? 0.94 : 1

        Behavior on scale {
            NumberAnimation {
                duration: Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        // Fondo base y capa de hover/pulsado en dos superficies opacas:
        // nunca se interpola un color hacia "transparent".
        StyledSurface {
            anchors.fill: parent
            radius: width / 2
            variant: "chip"
            showBorder: false
        }

        StyledSurface {
            anchors.fill: parent
            radius: width / 2
            variant: "focus"
            showBorder: false
            opacity: buttonHover.hovered || button.pressed ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
            }
        }

        LineIcon {
            anchors.centerIn: parent
            name: button.icon
            size: 24
            color: button.danger
                ? Theme.m3Error
                : (buttonHover.hovered || button.pressed
                    ? Theme.iconTintHover : Theme.iconTint)
        }

        HoverHandler {
            id: buttonHover
            enabled: button.available
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            enabled: button.available
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: button.activated()
        }
    }

    // Sólo la geometría visible del notch entra en la máscara; al ocultarse
    // colapsa a 0×0 para no interceptar clics fuera de él.
    Item {
        id: notch

        x: root.rightSide ? parent.width - width : 0
        y: Math.round((parent.height - root.contentHeight) / 2)
        width: root.shown ? root.notchWidth : 0
        height: root.shown ? root.contentHeight : 0
    }

    Item {
        id: notchBody

        x: root.rightSide ? parent.width - width : 0
        y: Math.round((parent.height - height) / 2)
        width: root.notchWidth
        height: root.contentHeight
        opacity: root.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.shown ? Theme.dur : Theme.durFast
                easing.type: Easing.OutQuart
            }
        }

        StyledSurface {
            anchors.fill: parent
            radius: Theme.radiusLarge
            variant: "popup"
            showBorder: true
        }

        // Se tragan los clics en el relleno del notch para que no lleguen a
        // la ventana que hay debajo.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        }

        Column {
            id: notchColumn

            anchors.centerIn: parent
            spacing: 8

            NotchButton {
                icon: "apps"
                onActivated: root.appsRequested()
            }

            NotchButton {
                icon: "sliders"
                onActivated: root.quickSettingsRequested()
            }

            Column {
                visible: root.hasWindow
                spacing: 8

                Item {
                    width: root.buttonSize
                    height: 1

                    Rectangle {
                        anchors.centerIn: parent
                        width: 28
                        height: 1
                        radius: 1
                        color: Theme.hairline
                    }
                }

                NotchButton {
                    icon: "minimize"
                    onActivated: root.controlRequested("minimize")
                }

                NotchButton {
                    icon: root.maximized ? "restore" : "maximize"
                    onActivated: root.controlRequested("maximize")
                }

                NotchButton {
                    icon: "close"
                    danger: true
                    onActivated: root.controlRequested("close")
                }
            }
        }
    }
}
