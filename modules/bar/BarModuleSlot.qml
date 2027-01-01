import QtQuick
import "../../theme"

// Slot genérico de un módulo de la barra horizontal. Mide el ancho real del
// módulo cargado, lo registra en la barra (para colocar la notificación sin
// tapar nada) y, en modo edición, permite arrastrarlo a otro carril o
// reordenarlo dentro del suyo.
Item {
    id: root

    property var host: null
    property string moduleId: ""
    property string lane: ""
    property Component source: null
    property bool editing: false
    property bool dragging: false
    property real contentWidth: 0
    readonly property alias loaded: loader.item

    // Un módulo oculto (sin batería, sin Bluetooth, sin micrófono...) no
    // debe reservar su hueco ni el spacing del carril; en edición sí se
    // mantiene accesible para poder arrastrarlo. El módulo expone su
    // intención en `wantsVisible`: leer `item.visible` desde aquí encerraba
    // un ciclo (al ocultar el slot, Qt marca visible=false en el hijo y el
    // binding ya nunca podía volver a true) y Tray/Bluetooth/Batería no
    // aparecían al arrancar aunque el servicio sí llegara.
    readonly property bool moduleHidden: loader.item !== null
        && loader.item.wantsVisible === false

    width: contentWidth
    height: Theme.barHeight
    visible: root.editing || !root.moduleHidden

    function syncWidth() {
        const item = loader.item;
        const shown = item !== null && (root.editing || !root.moduleHidden);
        let widthValue = shown
            ? Math.max(Number(item.implicitWidth) || 0,
                Number(item.width) || 0)
            : 0;
        // En edición un módulo sin datos (oculto) necesita un blanco mínimo
        // pulsable para poder arrastrarlo a otro carril.
        if (root.editing && root.moduleHidden)
            widthValue = Math.max(widthValue, 26);
        contentWidth = Math.max(0, widthValue);
        if (root.host && root.host.moduleLayoutChanged)
            root.host.moduleLayoutChanged();
    }

    onModuleHiddenChanged: root.syncWidth()
    onWidthChanged: if (root.host && root.host.moduleLayoutChanged)
        root.host.moduleLayoutChanged()

    onXChanged: if (root.host && root.host.moduleLayoutChanged)
        root.host.moduleLayoutChanged()
    onEditingChanged: {
        root.syncWidth();
        if (!root.editing) {
            root.dragging = false;
            // Si el panel se cierra a mitad de un arrastre, no debe quedar
            // el fantasma ni el marco redondeado colgando en la barra.
            if (root.host && root.host.cancelModuleDrag)
                root.host.cancelModuleDrag();
        }
    }

    Loader {
        id: loader
        y: Math.round((root.height - height) / 2)
        sourceComponent: root.source
        onLoaded: {
            root.syncWidth();
            if (root.host && root.host.registerSlot)
                root.host.registerSlot(root);
        }
        // Descarga/cambio de componente: sin esto el slot conserva el ancho
        // viejo (hueco fantasma) y sigue registrado. Simetrico a onLoaded.
        onItemChanged: {
            root.syncWidth();
            if (!loader.item && root.host && root.host.unregisterSlot)
                root.host.unregisterSlot(root);
        }
    }

    Connections {
        target: loader.item

        function onImplicitWidthChanged() { root.syncWidth(); }
        function onWidthChanged() { root.syncWidth(); }
        function onVisibleChanged() { root.syncWidth(); }
    }

    Component.onDestruction: {
        if (root.host && root.host.unregisterSlot)
            root.host.unregisterSlot(root);
    }

    // Marco sutil en modo edición para indicar que el módulo es arrastrable.
    Rectangle {
        visible: root.editing
        anchors.fill: parent
        anchors.margins: 1
        radius: 10
        color: "transparent"
        border.width: root.dragging ? 2 : 1
        border.color: root.dragging
            ? Theme.m3Primary : Theme.m3OutlineVariant
        z: 20
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.editing
        visible: root.editing
        z: 21
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        cursorShape: root.dragging
            ? Qt.ClosedHandCursor : Qt.OpenHandCursor

        onPressed: function(mouse) {
            root.dragging = true;
            if (root.host && root.host.startModuleDrag)
                root.host.startModuleDrag(
                    root, mapToItem(root.host, mouse.x, mouse.y));
        }
        onPositionChanged: function(mouse) {
            if (!root.dragging || !(mouse.buttons & Qt.LeftButton))
                return;
            if (root.host && root.host.updateModuleDrag)
                root.host.updateModuleDrag(
                    mapToItem(root.host, mouse.x, mouse.y));
        }
        onReleased: function(mouse) {
            if (!root.dragging)
                return;
            root.dragging = false;
            if (root.host && root.host.finishModuleDrag)
                root.host.finishModuleDrag(
                    mapToItem(root.host, mouse.x, mouse.y));
        }
        onCanceled: {
            root.dragging = false;
            if (root.host && root.host.cancelModuleDrag)
                root.host.cancelModuleDrag();
        }
    }
}
