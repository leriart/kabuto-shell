import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../../theme"
import "../../components"

// Pager de escritorios virtuales. El estado y el cambio de escritorio
// pasan por kabuto-wm (kwin o niri); este módulo sólo pinta y delega.
Grid {
    id: root

    // Vertical: los escritorios se apilan en columna.
    property bool vertical: false
    // La barra puede plegar el pager cuando no hay hueco.
    property bool allowed: true

    property bool wantsVisible: root.allowed
    visible: root.wantsVisible
    // Todos en una fila en horizontal; uno por fila en vertical. Grid se
    // dimensiona solo, sin atar width a implicitWidth (eso rompía la fila).
    columns: root.vertical ? 1 : Math.max(1, root.desks ? root.desks.length : 0)
    flow: Grid.LeftToRight
    columnSpacing: 4
    rowSpacing: 4

    property var service: null
    property string screenName: ""

    readonly property var desks: service
        ? service.desksForScreen(root.screenName) : []
    readonly property var occupiedIds: service ? service.occupiedIds(root.screenName) : []
    readonly property bool occupancyKnown: service ? service.occupancyKnown : false
    readonly property string screenCurrentId: service ? service.screenCurrentId(root.screenName) : ""
    readonly property bool screenFocused: service ? service.screenFocused(root.screenName) : true

    // Números en kanji (1-99): 1 → 一, 10 → 十, 21 → 二十一.
    function kanji(n) {
        const d = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"];
        if (n <= 0 || n > 99)
            return String(n);
        if (n < 10)
            return d[n];
        const tens = Math.floor(n / 10);
        const ones = n % 10;
        return (tens === 1 ? "" : d[tens]) + "十" + (ones ? d[ones] : "");
    }

    function switchTo(target) {
        if (!isFinite(target) || target < 1 || target > root.desks.length)
            return;
        if (root.service
                && typeof root.service.noteOptimisticTarget === "function")
            root.service.noteOptimisticTarget(root.screenName, target);
        const command = [
            "kabuto-wm", "workspace-switch",
            String(target)
        ];
        if (root.screenName.length > 0)
            command.push(root.screenName);
        Quickshell.execDetached(command);
    }

    Repeater {
        model: root.desks

        delegate: Item {
            id: pill
            required property var modelData

            readonly property bool active: modelData.id === root.screenCurrentId
            readonly property bool hasApps: root.occupancyKnown
                && root.occupiedIds.indexOf(modelData.id) !== -1

            width: 26
            height: 26

            // Mismo círculo de fondo que el resto de iconos de la barra, con
            // las superficies de control del perfil.
            StyledSurface {
                anchors.fill: parent
                variant: pill.active && root.screenFocused
                    ? (pillHover.hovered ? "primaryFocus" : "primary")
                    : (pillHover.hovered ? "focus" : "chip")
                radius: width / 2
                showBorder: false
            }

            HoverHandler {
                enabled: !HandheldMode.enabled
                id: pillHover
                cursorShape: Qt.PointingHandCursor
            }

            // Halo activo: degradado radial dentro del círculo, sin desbordar.
            Shape {
                anchors.fill: parent
                visible: pill.active && root.screenFocused
                antialiasing: true
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    strokeColor: "transparent"
                    fillGradient: RadialGradient {
                        centerX: 13
                        centerY: 13
                        centerRadius: 0
                        focalX: 13
                        focalY: 13
                        focalRadius: 13

                        GradientStop {
                            position: 0.0
                            color: Qt.alpha(Theme.glowColor, 0.55)
                        }
                        GradientStop {
                            position: 0.55
                            color: Qt.alpha(Theme.glowColor, 0.18)
                        }
                        GradientStop {
                            position: 1.0
                            color: Qt.alpha(Theme.glowColor, 0.0)
                        }
                    }

                    startX: 13
                    startY: 0

                    PathAngleArc {
                        centerX: 13
                        centerY: 13
                        radiusX: 13
                        radiusY: 13
                        startAngle: 0
                        sweepAngle: 360
                    }
                }
            }

            // Número nítido.
            Text {
                id: num
                anchors.centerIn: parent
                text: root.kanji(pill.modelData.pos + 1)
                color: pill.active
                    ? (root.screenFocused
                        ? Theme.surfaceItemColor("primary")
                        : Theme.text)
                    : (root.occupancyKnown && !pill.hasApps
                        ? Theme.m3Outline
                        : Theme.textDim)
                font.family: Theme.fontJP
                // Los kanji de dos/tres glifos (hasta 99) se reducen para no
                // desbordar la píldora de 26 px.
                font.pixelSize: text.length >= 3 ? 10
                    : (text.length === 2 ? 11 : 15)
                font.weight: Font.Bold
                font.hintingPreference: Font.PreferFullHinting
            }

            Accessible.role: Accessible.Button
            Accessible.name: "Escritorio " + (pill.modelData.pos + 1)
                + (pill.active ? ", activo" : "")
            Accessible.focusable: true

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.switchTo(pill.modelData.pos + 1)
                onWheel: function(wheel) {
                    // Rueda vertical sobre el pager: escritorio anterior/siguiente.
                    if (wheel.angleDelta.y === 0)
                        return;
                    const step = wheel.angleDelta.y < 0 ? 1 : -1;
                    root.switchTo(pill.modelData.pos + 1 + step);
                    wheel.accepted = true;
                }
            }
        }
    }
}
