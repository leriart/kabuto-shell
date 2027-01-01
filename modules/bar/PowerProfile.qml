import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../icons"
import "../icons/BarIcons.js" as BarIcons
import "../../theme"
import "../../components"

// Selector compacto del perfil de energía. La rueda del mouse cambia entre
// ahorro, equilibrado y rendimiento sin abrir ningún menú.
Item {
    id: root

    property string displayProfile: ""
    property var choices: []
    property string backend: ""
    // Servicio global de recursos: trae el perfil energético ya sondeado y
    // permite reflejar cambios hechos fuera de este chip (Configs, GameMode).
    property var resources: null
    property bool wantsVisible: root.supported
    // Generación del perfil: una consulta iniciada antes de un cambio no
    // puede aplicar su resultado viejo al llegar tarde.
    property int profileGeneration: 0
    property int queryGeneration: 0

    // El motor decide qué perfiles existen: power-profiles-daemon no ofrece
    // "performance" en todo el hardware, así que la lista viene del CLI.
    readonly property bool supported: root.choices.length > 0

    // 0 = fondo actual, 1 = estilo de énfasis. Balanced queda en medio.
    readonly property real tone: root.displayProfile === "performance" ? 1.0
        : root.displayProfile === "balanced" ? 0.5
        : 0.0
    // Superficie de control por estado: rendimiento usa el acento primario,
    // equilibrio el foco y ahorro el chip base (con foco al pasar el ratón).
    // Sin motor de perfiles el control está deshabilitado y no reacciona al
    // hover.
    readonly property string surfaceVariant: root.tone >= 1.0
        ? (hover.hovered && root.supported ? "primaryFocus" : "primary")
        : (root.tone >= 0.5 ? "focus"
            : (hover.hovered && root.supported ? "focus" : "chip"))
    // En rendimiento el acento llena el círculo y pide la tinta del perfil
    // para primary. En ahorro y equilibrio el icono conserva el tinte de
    // icono del tema (ya se adapta a superficies claras y oscuras).
    readonly property color iconColor: root.tone >= 1.0
        ? Theme.surfaceItemColor("primary")
        : Theme.iconTint
    // El icono lineal es el preferido en todos los perfiles: ahorro,
    // equilibrado y rendimiento usan siempre su velocímetro (saver.svg,
    // balanced.svg y performance.svg con la aguja en distinta posición), sin
    // depender del tema de iconos activo. La cadena de tema de BarIcons.js
    // sólo es respaldo.
    readonly property string lineIconName:
        BarIcons.powerProfileLineName(root.displayProfile)

    implicitWidth: 28
    implicitHeight: 26
    opacity: root.supported ? 1.0 : 0.4

    function applyState(doc) {
        if (!doc || typeof doc !== "object")
            return;
        if (Array.isArray(doc.choices))
            root.choices = doc.choices;
        if (typeof doc.backend === "string" && doc.backend !== root.backend) {
            root.backend = doc.backend;
            if (doc.backend === "none")
                console.log("kabuto: sin motor de perfil energético disponible");
        }
        // Manda lo que dice el motor: si rechazó el perfil, el chip vuelve.
        if (typeof doc.profile === "string" && doc.profile.length > 0)
            root.displayProfile = doc.profile;
    }

    function applyProfile(next) {
        if (!next || next === root.displayProfile || !root.supported)
            return;
        root.displayProfile = next;
        root.profileGeneration += 1;
        // Una lectura en marcha traería el perfil anterior.
        refresh.stop();
        query.running = false;
        setter.running = false;
        setter.command = ["kabuto-wm", "power-profile", "--set", next];
        setter.running = true;
    }

    function cycle(step) {
        if (!root.supported)
            return;
        let index = root.choices.indexOf(root.displayProfile);
        if (index < 0)
            index = 0;

        const next = root.choices[
            (index + step + root.choices.length) % root.choices.length
        ];
        root.applyProfile(next);
    }

    // Se lee al terminar el cambio: leer es más rápido que cambiar.
    Process {
        id: setter
        onExited: {
            if (!setter.running)
                refresh.restart();
        }
    }

    Process {
        id: query
        command: ["kabuto-wm", "power-profile"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Mientras hay un cambio en vuelo, o si la consulta es de
                // una generación anterior, no puede revertir el perfil
                // optimista.
                if (setter.running
                        || root.queryGeneration !== root.profileGeneration)
                    return;
                try {
                    root.applyState(JSON.parse(text));
                } catch (e) {
                    console.log("kabuto: fallo al parsear el perfil energético:", e);
                }
            }
        }
    }

    Timer {
        id: refresh
        interval: 250
        onTriggered: {
            root.queryGeneration = root.profileGeneration;
            query.running = false;
            query.running = true;
        }
    }

    Connections {
        target: root.resources
        function onPowerProfileChanged() {
            const profile = root.resources
                ? String(root.resources.powerProfile || "") : "";
            if (profile.length > 0 && root.choices.indexOf(profile) !== -1
                    && profile !== root.displayProfile)
                root.displayProfile = profile;
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.visible
        onTriggered: refresh.restart()
    }

    Component.onCompleted: {
        if (!query.running) {
            root.queryGeneration = root.profileGeneration;
            query.running = true;
        }
    }

    // Mismo círculo de fondo que el resto de indicadores de estado.
    StyledSurface {
        anchors.centerIn: parent
        width: 26
        height: 26
        variant: root.surfaceVariant
        radius: width / 2
        showBorder: false
    }

    HoverHandler {
        enabled: !HandheldMode.enabled && root.supported
        id: hover
        cursorShape: root.supported
            ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    LineIcon {
        id: lineIcon
        anchors.centerIn: parent
        name: root.lineIconName
        size: 16
        color: root.iconColor
    }

    // Respaldo temático si algún día falta el SVG lineal.
    IconImage {
        anchors.centerIn: parent
        implicitSize: 16
        source: IconResolver.firstOf(BarIcons.powerProfileNames(root.displayProfile))
        visible: !lineIcon.available
        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: root.iconColor
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        enabled: root.supported
        cursorShape: root.supported
            ? Qt.PointingHandCursor : Qt.ArrowCursor
        property bool longPressHandled: false

        onPressed: longPressHandled = false
        // Pulsación larga en touch: mismo efecto que el clic derecho
        // (retroceder de perfil) sin abrir un menú aparte.
        onPressAndHold: {
            if (!HandheldMode.enabled)
                return;
            longPressHandled = true;
            root.cycle(-1);
        }
        // Toque/clic: pasa al siguiente perfil (ahorro → equilibrado →
        // rendimiento). Antes este botón sólo reaccionaba a la rueda, así
        // que en la ROG Ally no hacía nada.
        onClicked: function(mouse) {
            if (longPressHandled) {
                longPressHandled = false;
                return;
            }
            root.cycle(mouse.button === Qt.RightButton ? -1 : 1);
        }
        onWheel: function(wheel) {
            if (wheel.angleDelta.y > 0)
                root.cycle(1);
            else if (wheel.angleDelta.y < 0)
                root.cycle(-1);
        }
    }

    IconTooltip {
        targetItem: root
        text: !root.supported
            ? "Sin perfil energético disponible"
            : (root.displayProfile === "performance"
                ? "Energía: Rendimiento"
                : (root.displayProfile === "power-saver"
                        || root.displayProfile === "low-power"
                    ? "Energía: Ahorro"
                    : "Energía: Equilibrado"))
        hovered: hover.hovered && root.supported
        placement: ShellLayout.effectiveBarPosition
    }
}
