import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"

// Slider de los ajustes rápidos: tarjeta con el nombre del control, el
// porcentaje a la derecha y la barra rellena hasta el valor.
//
// No usa QtQuick.Controls: la barra es un rectángulo y el valor sale de la
// posición del puntero. El componente no escribe su propio `value`: sólo
// avisa con `moved`, y quien lo usa decide si el valor se aplica (un nodo
// de Pipewire) o se revierte (el CLI del brillo, que el monitor puede
// rechazar).
Item {
    id: root

    // Valor en su unidad natural: 0..maximum.
    property real value: 0
    // Techo de la escala (1.5 en el altavoz, 1 en el resto).
    property real maximum: 1
    // Marca del 100 %: a partir de aquí el relleno va en color de exceso.
    property real normalMaximum: 1
    // Arrastre local: el asa sigue al puntero aunque el backend tarde en
    // confirmar (el brillo tarda cientos de ms). Sin esto, el valor que
    // devuelve la lectura vieja tira del asa hacia atrás al arrastrar.
    property bool dragging: false
    property real dragValue: 0
    readonly property real shownValue: root.dragging ? root.dragValue : root.value
    // Porcentaje real del control: se mide sobre el 100 % (normalMaximum) y
    // no sobre el tope, para que un volumen de 1.0 marque 100 % y no 67 %.
    readonly property real percent: root.normalMaximum > 0
        ? Math.round((root.shownValue / root.normalMaximum) * 100)
        : 0
    // Sin backend el slider se apaga y se dice por qué.
    property bool available: true
    property string unavailableText: "No disponible"
    property string iconSource: ""
    // Si se indica, el icono lineal propio tiene prioridad con respaldo del tema.
    property string lineIconName: ""
    property string label: ""
    // Chevron opcional (sólo audio): despliega la lista de dispositivos.
    property bool expandable: false
    property bool expanded: false
    property string chevronSource: ""
    // Protección auditiva («ear-bang»): limita las subidas bruscas de
    // volumen, como al tocar el extremo de la barra con auriculares puestos.
    // Bajar el volumen siempre es inmediato.
    property bool protectionEnabled: false
    property real maxJump: 0.15
    property bool protectionLimited: false

    signal moved(real value)
    // Pulsar el icono es una acción aparte (silenciar el audio).
    signal iconActivated()
    signal toggled()
    readonly property bool touchUi: HandheldMode.enabled

    signal protectionTriggered()

    implicitHeight: root.touchUi ? 80 : 62
    implicitWidth: 240
    activeFocusOnTab: root.available

    Accessible.role: Accessible.Slider
    Accessible.name: root.label
    Accessible.description: root.available
        ? root.percent + " %" : root.unavailableText
    Accessible.focusable: true
    Accessible.onIncreaseAction: root.nudgeBy(1)
    Accessible.onDecreaseAction: root.nudgeBy(-1)

    function nudgeBy(steps) {
        if (!root.available || root.maximum <= 0)
            return;
        const base = root.shownValue;
        const unit = root.normalMaximum > 0
            ? root.normalMaximum * 0.05 : root.maximum * 0.05;
        const next = root.clampProtected(base, base + steps * unit);
        if (next !== base)
            root.moved(next);
    }

    Keys.onPressed: function(event) {
        if (!root.available)
            return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
            root.nudgeBy(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
            root.nudgeBy(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            const next = root.clampProtected(root.shownValue, 0);
            if (next !== root.shownValue)
                root.moved(next);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            const next = root.clampProtected(root.shownValue, root.maximum);
            if (next !== root.shownValue)
                root.moved(next);
            event.accepted = true;
        }
    }

    // Valor que corresponde a una posición del puntero.
    function valueAt(x) {
        const usable = track.width;
        if (usable <= 0 || root.maximum <= 0)
            return 0;
        const local = track.mapFromItem(root, x, 0).x;
        const ratio = Math.max(0, Math.min(1, local / usable));
        return ratio * root.maximum;
    }

    function noteProtection() {
        root.protectionLimited = true;
        protectionReset.restart();
        root.protectionTriggered();
    }

    // Devuelve el valor seguro para pasar de `current` a `target`. Sólo
    // recorta subidas: bajar o silenciar nunca debe esperar.
    function clampProtected(current, target) {
        const bounded = Math.max(0, Math.min(root.maximum, target));
        if (!root.protectionEnabled || root.maxJump <= 0)
            return bounded;
        const jump = bounded - current;
        if (jump <= 0 || jump <= root.maxJump)
            return bounded;
        const allowed = Math.max(0, Math.min(root.maximum,
            current + root.maxJump));
        root.noteProtection();
        return allowed;
    }

    Timer {
        id: protectionReset
        interval: 1200
        onTriggered: root.protectionLimited = false
    }

    StyledSurface {
        id: card
        anchors.fill: parent
        radius: Theme.radius
        variant: "chip"
        showBorder: false
        // Mismo apagado que los tiles sin backend (WiFi): 0.5.
        opacity: root.available ? 1 : 0.5

        Behavior on opacity {
            NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
        }

        LineIcon {
            id: lineIcon
            visible: root.lineIconName.length > 0 && lineIcon.available
            anchors.left: parent.left
            anchors.leftMargin: root.touchUi ? 14 : 12
            anchors.top: parent.top
            anchors.topMargin: root.touchUi ? 14 : 11
            name: root.lineIconName
            size: root.touchUi ? 20 : 16
            color: Theme.iconTint
        }

        IconImage {
            id: icon
            visible: root.lineIconName.length === 0 || !lineIcon.available
            anchors.left: parent.left
            anchors.leftMargin: root.touchUi ? 14 : 12
            anchors.top: parent.top
            anchors.topMargin: root.touchUi ? 14 : 11
            implicitSize: root.touchUi ? 20 : 16
            source: root.iconSource
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.iconTint
            }
        }

        Text {
            id: title
            anchors.left: lineIcon.visible ? lineIcon.right : icon.right
            anchors.leftMargin: 8
            anchors.right: percentText.left
            anchors.rightMargin: 8
            anchors.verticalCenter: icon.verticalCenter
            text: root.label
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 14 : 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        IconImage {
            id: chevron
            visible: root.expandable
            anchors.right: parent.right
            anchors.rightMargin: root.touchUi ? 13 : 10
            anchors.verticalCenter: icon.verticalCenter
            implicitSize: root.touchUi ? 18 : 14
            source: root.chevronSource
            rotation: root.expanded ? 180 : 0
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.iconTint
            }

            Behavior on rotation {
                NumberAnimation { duration: Theme.durFast; easing.type: Easing.OutQuart }
            }
        }

        Text {
            id: percentText
            anchors.right: root.expandable ? chevron.left : parent.right
            anchors.rightMargin: root.expandable ? 6 : 12
            anchors.verticalCenter: icon.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: root.available ? root.percent + " %" : root.unavailableText
            color: root.protectionLimited ? Theme.m3Error : Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: root.touchUi ? 12 : 11
        }

        Rectangle {
            id: track
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: root.touchUi ? 14 : 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.touchUi ? 16 : 11
            height: root.touchUi ? 18 : 12
            radius: height / 2
            color: Theme.hairline

            // Relleno normal: hasta el 100 %.
            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                radius: height / 2
                width: Math.max(0, Math.min(root.shownValue, root.normalMaximum))
                    / root.maximum * parent.width
                color: Theme.m3Primary

                Behavior on width {
                    enabled: !root.dragging
                    NumberAnimation {
                        duration: Theme.durFast
                        easing.type: Easing.OutQuart
                    }
                }
            }

            // Tramo de exceso (100–150 %): más oscuro, como en el chip de audio.
            // Sólo tiene sentido cuando el tope supera el 100 % (volumen).
            Rectangle {
                visible: root.maximum > root.normalMaximum
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                radius: height / 2
                x: root.normalMaximum / root.maximum * parent.width
                width: Math.max(0, root.shownValue - root.normalMaximum)
                    / root.maximum * parent.width
                color: Qt.darker(Theme.m3Primary, 1.6)

                Behavior on width {
                    enabled: !root.dragging
                    NumberAnimation {
                        duration: Theme.durFast
                        easing.type: Easing.OutQuart
                    }
                }
            }

            // Asa: marca la posición actual.
            Rectangle {
                width: root.touchUi ? 22 : 16
                height: width
                radius: width / 2
                color: Theme.m3Primary
                border.width: 2
                border.color: Theme.surface
                visible: root.available
                x: Math.max(0, Math.min(parent.width - width,
                    root.shownValue / root.maximum * parent.width - width / 2))
                y: (parent.height - height) / 2
            }

            // Marca del 100 %: va sobre el asa para que no la tape. Sólo se
            // muestra si hay tramo de exceso (volumen hasta 150 %); en micro
            // y brillo caería justo en el borde de la barra y sobra.
            Rectangle {
                visible: root.maximum > root.normalMaximum
                anchors.verticalCenter: parent.verticalCenter
                x: root.normalMaximum / root.maximum * parent.width - 1
                width: 2
                height: parent.height + (root.touchUi ? 8 : 6)
                color: Theme.text
            }
        }

        MouseArea {
            id: input
            anchors.fill: parent
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            // En táctil el Flickable del panel no debe robar el arrastre
            // mientras se arrastra de verdad el deslizador; pulsar el título
            // o el porcentaje deja que el panel siga desplazándose.
            preventStealing: root.dragging
            // Parámetro formal: QML 6 ya no inyecta `mouse` en el manejador.
            onPressed: function(mouse) {
                root.forceActiveFocus();
                const local = track.mapFromItem(root, mouse.x, mouse.y);
                const pad = root.touchUi ? 14 : 10;
                if (local.x < -pad || local.x > track.width + pad
                        || local.y < -pad || local.y > track.height + pad) {
                    root.dragging = false;
                    return;
                }
                root.dragging = true;
                root.dragValue = root.clampProtected(
                    root.shownValue, root.valueAt(mouse.x));
                root.moved(root.dragValue);
            }
            onPositionChanged: function(mouse) {
                if (!input.pressed || !root.dragging)
                    return;
                root.dragValue = root.clampProtected(
                    root.dragValue, root.valueAt(mouse.x));
                root.moved(root.dragValue);
            }
            onReleased: root.dragging = false
            onCanceled: root.dragging = false
            onWheel: function(wheel) {
                if (!root.available || wheel.angleDelta.y === 0)
                    return;
                const direction = wheel.angleDelta.y > 0 ? 1 : -1;
                const step = root.normalMaximum * 0.05;
                const base = root.shownValue;
                const next = root.clampProtected(base, base + direction * step);
                if (next !== base)
                    root.moved(next);
                wheel.accepted = true;
            }
        }

        MouseArea {
            anchors.fill: chevron
            // Área táctil de ~36 px centrada en el chevron.
            anchors.margins: -11
            visible: root.expandable
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggled()
        }

        // Va después de `input` para quedar encima: el clic en el icono no
        // debe mover el slider. Sólo cubre la fila del título para no robar
        // el inicio de arrastre en el extremo izquierdo de la barra.
        MouseArea {
            id: iconButton
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.right: icon.right
            anchors.rightMargin: 6
            anchors.top: parent.top
            anchors.topMargin: 3
            height: 36
            enabled: root.available
            cursorShape: Qt.PointingHandCursor
            property bool longPressHandled: false
            onPressed: iconButton.longPressHandled = false
            onPressAndHold: {
                if (!root.expandable)
                    return;
                iconButton.longPressHandled = true;
                root.toggled();
            }
            onClicked: {
                if (iconButton.longPressHandled) {
                    iconButton.longPressHandled = false;
                    return;
                }
                root.iconActivated();
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.m3Primary
        visible: root.activeFocus
        z: 20
    }
}
