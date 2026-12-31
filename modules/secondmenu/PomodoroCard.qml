import QtQuick
import "../../theme"
import "../../components"
import "../icons"
import "../appmenu"

/*
  Temporizador Pomodoro compacto para Configs rápidas.

  La píldora muestra el tiempo restante y alterna iniciar/pausar con un clic;
  la flecha abre un menú flotante con reiniciar, saltar de fase y la duración
  de Enfoque y Descanso. El estado real vive en el singleton PomodoroTimer
  (theme/PomodoroTimer.qml) para seguir funcionando con el menú cerrado.
*/
Item {
    id: root

    property bool menuOpen: false
    signal menuRequested()

    // Permite a Configs rápidas saber si un toque cae dentro del popup
    // abierto (cierre exterior pasivo sin capa que bloquee los controles).
    function containsScenePoint(x, y) {
        if (!root.menuOpen)
            return false;
        const p = popup.mapToItem(null, 0, 0);
        return x >= p.x && x <= p.x + popup.width
            && y >= p.y && y <= p.y + popup.height;
    }

    implicitWidth: 126
    implicitHeight: 36
    width: implicitWidth
    height: implicitHeight

    readonly property bool accentActive:
        PomodoroTimer.running && PomodoroTimer.phase === "work"
    readonly property color pillInk: root.accentActive
        ? Theme.surfaceItemColor("primary") : Theme.text
    readonly property color pillIconInk: root.accentActive
        ? Theme.surfaceItemColor("primary") : Theme.iconTint

    StyledSurface {
        anchors.fill: parent
        radius: height / 2
        variant: root.accentActive ? "primary" : "chip"
        showBorder: false
    }

    Row {
        anchors {
            left: parent.left
            leftMargin: 10
            verticalCenter: parent.verticalCenter
        }
        spacing: 6

        LineIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: "timer"
            size: 15
            color: root.pillIconInk
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: PomodoroTimer.timeText
            color: root.pillInk
            font.family: Theme.fontUI
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }

    LineIcon {
        id: chevron
        anchors {
            right: parent.right
            rightMargin: 11
            verticalCenter: parent.verticalCenter
        }
        name: "chevron-up"
        size: 12
        color: root.pillIconInk
        rotation: root.menuOpen ? 180 : 0

        Behavior on rotation {
            NumberAnimation {
                duration: Theme.durFast
                easing.type: Easing.OutQuart
            }
        }
    }

    // Clic en el cuerpo: iniciar o pausar sin abrir el menú.
    MouseArea {
        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
            right: chevronArea.left
        }
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: PomodoroTimer.toggle()
    }

    // Clic en la flecha: despliega las opciones y duraciones.
    MouseArea {
        id: chevronArea
        anchors {
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }
        width: 36
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.menuRequested()
    }

    Item {
        id: popup

        x: 0
        y: -popup.height - 6
        width: 228
        height: popupBody.childrenRect.height + 20
        z: 100
        visible: opacity > 0
        enabled: root.menuOpen
        opacity: root.menuOpen ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.dur
                easing.type: Easing.OutQuart
            }
        }

        StyledSurface {
            anchors.fill: parent
            radius: Theme.radius + 4
            variant: "popup"
            showBorder: true
            borderWidth: 1
            borderColor: Theme.m3Outline
        }

        // Se tragan los clics para que no lleguen al fondo del panel.
        MouseArea {
            anchors.fill: parent
        }

        Item {
            id: popupBody

            x: 12
            y: 10
            width: popup.width - 24

            Loader {
                width: parent.width
                // Sin height explícito: el Loader adopta la altura intrínseca
                // del menú y sigue sus cambios al abrirse el formulario.
                active: root.menuOpen || popup.visible
                sourceComponent: Component {
            Column {
                width: parent.width
                height: implicitHeight
                spacing: 8

                Item {
                    width: parent.width
                    height: 18

                    Text {
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                        }
                        text: PomodoroTimer.phaseLabel
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }

                    Text {
                        anchors {
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                        }
                        text: PomodoroTimer.statusLabel
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 10
                    }
                }

                Rectangle {
                    id: progressTrack
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Theme.chipHover

                    Rectangle {
                        width: Math.max(0, Math.min(1,
                            PomodoroTimer.progress)) * progressTrack.width
                        height: parent.height
                        radius: 2
                        color: Theme.m3Primary
                    }
                }

                Row {
                    width: parent.width
                    height: 36
                    spacing: 6

                    PillButton {
                        height: 36
                        primary: true
                        icon: PomodoroTimer.running ? "pause" : "play"
                        label: PomodoroTimer.running ? "Pausar" : "Iniciar"
                        onActivated: PomodoroTimer.toggle()
                    }

                    Item {
                        width: 36
                        height: 36

                        StyledSurface {
                            anchors.fill: parent
                            radius: 11
                            variant: resetHover.hovered ? "focus" : "chip"
                            showBorder: false
                        }

                        LineIcon {
                            anchors.centerIn: parent
                            name: "refresh"
                            size: 16
                            color: Theme.iconTint
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: resetHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PomodoroTimer.reset()
                        }
                    }

                    Item {
                        width: 60
                        height: 36

                        StyledSurface {
                            anchors.fill: parent
                            radius: 11
                            variant: skipHover.hovered ? "focus" : "chip"
                            showBorder: false
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "Saltar"
                            color: Theme.text
                            font.family: Theme.fontUI
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            id: skipHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PomodoroTimer.skip()
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 36
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - workStepper.width - 8
                        text: "Enfoque"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    StepperInput {
                        id: workStepper
                        anchors.verticalCenter: parent.verticalCenter
                        width: 60
                        height: 36
                        compact: true
                        minimum: 1
                        maximum: 120
                        value: PomodoroTimer.workMinutes
                        onValueEdited: (value) => PomodoroTimer.setWorkMinutes(value)
                    }
                }

                Row {
                    width: parent.width
                    height: 36
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - breakStepper.width - 8
                        text: "Descanso"
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    StepperInput {
                        id: breakStepper
                        anchors.verticalCenter: parent.verticalCenter
                        width: 60
                        height: 36
                        compact: true
                        minimum: 1
                        maximum: 60
                        value: PomodoroTimer.breakMinutes
                        onValueEdited: (value) => PomodoroTimer.setBreakMinutes(value)
                    }
                }
            }
                }
            }
        }
    }
}
