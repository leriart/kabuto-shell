pragma Singleton
import Quickshell
import QtQuick

/*
  Estado del OSD breve de Kabuto (toasts de acciones propias: No molestar,
  Mantener despierto, luz nocturna, perfil, grabación...).

  No sustituye al OSD de volumen/brillo de Plasma ni toca el servidor de
  notificaciones: es una superficie aparte que se monta sólo mientras está
  visible (Loader perezoso en shell.qml), en capa Top y sin foco ni entrada.
  El temporizador de cierre se encarga de desmontarla tras el fundido.
*/
Item {
    id: root
    visible: false

    property bool active: false
    property bool closing: false
    property string icon: "info"
    property string label: ""
    // -1 = sin barra de progreso; 0..1 = barra opcional (volumen, brillo...).
    property real value: -1
    property int duration: 1700
    property var defaultScreen: null
    property var targetScreen: null

    readonly property bool hasValue: root.value >= 0 && root.value <= 1

    function sameScreen(left, right) {
        if (!left || !right)
            return false;
        if (left === right)
            return true;
        const leftName = String(left.name || "").trim().toLowerCase();
        const rightName = String(right.name || "").trim().toLowerCase();
        return leftName.length > 0 && leftName === rightName;
    }

    function screenHealthy(screen) {
        if (!screen)
            return false;
        const screens = Quickshell.screens || [];
        for (let i = 0; i < screens.length; ++i) {
            if (root.sameScreen(screens[i], screen))
                return true;
        }
        return false;
    }

    function targets(screen) {
        if (root.targetScreen !== null
                && root.sameScreen(root.targetScreen, screen))
            return true;
        return !root.screenHealthy(root.targetScreen)
            && root.sameScreen(root.resolvedScreen(null), screen);
    }

    function resolvedScreen(screen) {
        if (root.screenHealthy(screen))
            return screen;
        if (root.screenHealthy(root.defaultScreen))
            return root.defaultScreen;
        const screens = Quickshell.screens || [];
        return screens.length > 0 ? screens[0] : null;
    }

    function show(iconName, text, value, showDuration, screen) {
        const screens = Quickshell.screens || [];
        if (screens.length === 0)
            return false;
        root.icon = String(iconName || "info");
        root.label = String(text || "");
        const numeric = typeof value === "number" ? value : Number(value);
        root.value = value !== undefined && value !== null
            && isFinite(numeric)
            ? Math.max(0, Math.min(1, numeric)) : -1;
        root.targetScreen = root.resolvedScreen(screen);
        const ms = Number(showDuration);
        root.duration = isFinite(ms) && ms >= 400 ? Math.round(ms) : 1700;
        root.closing = false;
        root.active = true;
        hideTimer.restart();
        closeTimer.stop();
        return true;
    }

    function beginHide() {
        if (!root.active)
            return;
        hideTimer.stop();
        root.active = false;
        root.closing = true;
        closeTimer.restart();
    }

    function dismiss() {
        hideTimer.stop();
        closeTimer.stop();
        root.active = false;
        root.closing = false;
    }

    Timer {
        id: hideTimer
        interval: root.duration
        repeat: false
        onTriggered: root.beginHide()
    }

    Timer {
        id: closeTimer
        interval: Theme.dur + 20
        repeat: false
        onTriggered: root.closing = false
    }
}
