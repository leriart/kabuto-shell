import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"

/*
  Forma del shell: barra, dock y esquinas se eligen por separado del estilo
  visual y de la paleta de colores. "Del estilo" (auto) respeta la forma que
  trae el perfil activo; cualquier otra opción la sobrescribe y se guarda en
  style.json (shapeBar, shapeDock, shapeCorners) sin tocar el perfil ni la
  paleta.

  Cada forma tiene una tarjeta con su dibujo real (labio, contenida, píldora,
  isla o bisel para la barra; labio, isla, integrado, píldora o banda para el
  dock; labio, contenida, píldora, pestaña o isla para el notch) para elegir
  cada elemento de forma independiente: por ejemplo, barra con labio y dock
  con isla.
*/
ColumnLayout {
    id: shapePanel

    height: implicitHeight
    spacing: 10

    readonly property bool touchLayout: HandheldMode.enabled

    // Dock y notch se pliegan para que la pestaña Forma no sea un muro de
    // tarjetas; la barra y las opciones generales quedan siempre a la vista.
    property bool dockExpanded: false
    property bool notchExpanded: false

    readonly property var barOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta la forma de barra del perfil visual." },
        { key: "lip", label: "Labio", note: "Barra nacida del borde con labio cóncavo." },
        { key: "contained", label: "Contenida", note: "Barra a ancho completo separada del filo, con marco opcional." },
        { key: "pill", label: "Píldora", note: "Barra flotante a ancho completo con extremos redondeados." },
        { key: "island", label: "Isla", note: "Cápsula flotante más compacta y centrada, separada del filo y de los lados." },
        { key: "bezel", label: "Bisel", note: "Banda a ancho completo pegada al filo, con lado exterior recto y esquinas interiores suaves." }
    ]

    readonly property var dockOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta la forma de dock del perfil visual." },
        { key: "default", label: "Labio", note: "Dock unido al borde de la pantalla con labio cóncavo." },
        { key: "floating", label: "Isla", note: "Dock flotante en forma de isla, separado del borde y de los lados." },
        { key: "integrated", label: "Integrado", note: "Dock pegado al borde, sin labio ni margen flotante." },
        { key: "pill", label: "Píldora", note: "Dock flotante con radio de cápsula y mayor separación del filo." },
        { key: "bezel", label: "Banda", note: "Banda a ancho completo pegada al filo, con bisel y esquinas interiores propias." }
    ]

    readonly property var notchOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta la forma de la barra activa: labio, contenida, píldora, pestaña o isla." },
        { key: "lip", label: "Labio", note: "Notch pegado al borde con labio cóncavo en los extremos y esquinas interiores redondeadas." },
        { key: "contained", label: "Contenida", note: "Notch separado del filo, con superficie y esquinas suaves." },
        { key: "pill", label: "Píldora", note: "Notch flotante con forma de cápsula totalmente redondeada." },
        { key: "tab", label: "Pestaña", note: "Notch pegado al borde con lado exterior recto y esquinas interiores redondeadas." },
        { key: "island", label: "Isla", note: "Notch flotante más separado del filo, con cápsula redondeada y mayor aire." }
    ]

    readonly property var cornerOptions: [
        { key: "auto", label: "Del estilo", note: "Respeta las esquinas del perfil visual." },
        { key: "round", label: "Redondeadas", note: "Esquinas redondeadas con el radio del perfil." },
        { key: "square", label: "Rectas", note: "Esquinas a 90° sin redondeo." },
        { key: "cut", label: "Chaflán 45°", note: "Corte recto a 45° en las esquinas." }
    ]

    readonly property var shellOutlineWidthRows:
        ThemeStyle.shellOutlineWidthOptions.map(function(width) {
            return { key: String(width), label: String(width) };
        })

    readonly property bool hasOverride:
        ThemeStyle.shapeBar !== "auto"
            || ThemeStyle.shapeDock !== "auto"
            || ThemeStyle.shapeCorners !== "auto"
            || ThemeStyle.shapeNotch !== "auto"

    // Rejilla adaptativa: como mucho tres columnas para que las seis formas
    // queden en dos filas equilibradas sin desbordar el ancho del panel.
    readonly property int previewColumns: Math.max(1,
        Math.min(3, Math.floor((shapePanel.width + 8) / 96)))

    readonly property real shapeCardWidth: Math.max(64,
        (shapePanel.width - (shapePanel.previewColumns - 1) * 8)
            / shapePanel.previewColumns)

    function labelFor(rows, key) {
        for (let i = 0; i < rows.length; ++i) {
            if (rows[i].key === key)
                return rows[i].label;
        }
        return "";
    }

    function noteFor(rows, key) {
        for (let i = 0; i < rows.length; ++i) {
            if (rows[i].key === key)
                return rows[i].note;
        }
        return "";
    }

    function pickBar(key) {
        ThemeStyle.setShapeBar(key);
    }

    function pickDock(key) {
        ThemeStyle.setShapeDock(key);
    }

    function pickCorners(key) {
        ThemeStyle.setShapeCorners(key);
    }

    function pickNotch(key) {
        ThemeStyle.setShapeNotch(key);
    }

    // ── Dibujo de las vistas previas (Canvas, sin imágenes externas) ────
    function roundedPath(ctx, x, y, w, h, r) {
        const rr = Math.max(0, Math.min(r, Math.min(w, h) / 2));
        ctx.beginPath();
        if (rr <= 0.01) {
            ctx.rect(x, y, w, h);
            return;
        }
        ctx.moveTo(x + rr, y);
        ctx.lineTo(x + w - rr, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
        ctx.lineTo(x + w, y + h - rr);
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
        ctx.lineTo(x + rr, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
        ctx.lineTo(x, y + rr);
        ctx.quadraticCurveTo(x, y, x + rr, y);
        ctx.closePath();
    }

    // Mismo trazado que StyledSurface.lipPath: el borde pegado al filo
    // (top/bottom/left/right) sobresale en los extremos y las cuñas cóncavas
    // llevan al cuerpo interior con las esquinas opuestas redondeadas. Las
    // vistas previas de barra, dock y notch comparten esta función para no
    // dibujar una silueta distinta de la real.
    function shellLipPath(ctx, x, y, w, h, radius, side) {
        const vertical = side === "left" || side === "right";
        const len = vertical ? h : w;
        const thick = vertical ? w : h;
        const rb = Math.max(0, Math.min(radius, thick / 2));
        const rt = radius > 0 ? Math.max(0, Math.min(radius + 2, thick / 2)) : 0;

        function map(u, v) {
            if (side === "bottom")
                return [x + u, y + h - v];
            if (side === "left")
                return [x + v, y + h - u];
            if (side === "right")
                return [x + w - v, y + u];
            return [x + u, y + v];
        }
        function addLine(px, py) {
            const point = map(px, py);
            ctx.lineTo(point[0], point[1]);
        }
        function addArc(cx, cy, r, start, end) {
            if (r <= 0) {
                addLine(cx, cy);
                return;
            }
            const steps = Math.max(6, Math.ceil(r / 2));
            for (let i = 0; i <= steps; ++i) {
                const angle = start + (end - start) * (i / steps);
                addLine(cx + Math.cos(angle) * r, cy + Math.sin(angle) * r);
            }
        }

        ctx.beginPath();
        const startPoint = map(0, 0);
        ctx.moveTo(startPoint[0], startPoint[1]);
        addLine(len, 0);
        addArc(len, rt, rt, -Math.PI / 2, -Math.PI);
        addLine(len - rt, thick - rb);
        addArc(len - rt - rb, thick - rb, rb, 0, Math.PI / 2);
        addLine(rt + rb, thick);
        addArc(rt + rb, thick - rb, rb, Math.PI / 2, Math.PI);
        addLine(rt, rt);
        addArc(0, rt, rt, 0, -Math.PI / 2);
        ctx.closePath();
    }

    // Bisel de la barra: lado exterior recto pegado al filo y esquinas
    // interiores redondeadas.
    function barBezelPath(ctx, x, y, w, h, r) {
        const rr = Math.max(0, Math.min(r, Math.min(w, h) / 2));
        ctx.beginPath();
        ctx.moveTo(x, y);
        ctx.lineTo(x + w, y);
        ctx.lineTo(x + w, y + h - rr);
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
        ctx.lineTo(x + rr, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
        ctx.closePath();
    }

    // Banda del dock: pegada al filo inferior y con esquinas superiores
    // redondeadas.
    function dockBezelPath(ctx, x, y, w, h, r) {
        const rr = Math.max(0, Math.min(r, Math.min(w, h) / 2));
        ctx.beginPath();
        ctx.moveTo(x, y + h);
        ctx.lineTo(x, y + rr);
        ctx.quadraticCurveTo(x, y, x + rr, y);
        ctx.lineTo(x + w - rr, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
        ctx.lineTo(x + w, y + h);
        ctx.closePath();
    }

    function drawBarShape(ctx, w, h, key, ink, edge) {
        const effective = key === "auto" ? Theme.barShape : key;
        ctx.save();
        ctx.strokeStyle = edge;
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(2, 1);
        ctx.lineTo(w - 2, 1);
        ctx.stroke();

        ctx.fillStyle = ink;
        if (effective === "contained") {
            ctx.globalAlpha = 0.28;
            rootRoundedFill(ctx, 3, 5, w - 6, 22, 6);
            ctx.globalAlpha = 0.9;
            rootRoundedFill(ctx, 7, 9, w - 14, 14, 4);
        } else if (effective === "island") {
            ctx.globalAlpha = 0.92;
            rootRoundedFill(ctx, Math.round(w * 0.18), 10,
                Math.round(w * 0.64), 14, 7);
        } else if (effective === "bezel") {
            ctx.globalAlpha = 0.92;
            barBezelPath(ctx, 2, 1, w - 4, 24, 6);
            ctx.fill();
        } else if (effective === "pill") {
            ctx.globalAlpha = 0.92;
            rootRoundedFill(ctx, 10, 7, w - 20, 17, 8.5);
        } else {
            ctx.globalAlpha = 0.92;
            shellLipPath(ctx, 8, 4, w - 16, 24, 6, "top");
            ctx.fill();
        }
        ctx.restore();
    }

    function drawDockShape(ctx, w, h, key, ink, edge) {
        const effective = key === "auto" ? Theme.dockVariant : key;
        ctx.save();
        ctx.strokeStyle = edge;
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(2, h - 1);
        ctx.lineTo(w - 2, h - 1);
        ctx.stroke();

        ctx.fillStyle = ink;
        if (effective === "floating") {
            ctx.globalAlpha = 0.92;
            rootRoundedFill(ctx, 11, h - 23, w - 22, 16, 8);
        } else if (effective === "pill") {
            ctx.globalAlpha = 0.92;
            rootRoundedFill(ctx, 13, h - 26, w - 26, 14, 7);
        } else if (effective === "bezel") {
            ctx.globalAlpha = 0.92;
            dockBezelPath(ctx, 2, h - 25, w - 4, 24, 6);
            ctx.fill();
        } else if (effective === "integrated") {
            ctx.globalAlpha = 0.22;
            rootRoundedFill(ctx, 3, h - 24, w - 6, 22, 7);
            ctx.globalAlpha = 0.9;
            ctx.beginPath();
            ctx.moveTo(7, h - 2);
            ctx.lineTo(7, h - 18);
            ctx.quadraticCurveTo(7, h - 23, 12, h - 23);
            ctx.lineTo(w - 12, h - 23);
            ctx.quadraticCurveTo(w - 7, h - 23, w - 7, h - 18);
            ctx.lineTo(w - 7, h - 2);
            ctx.closePath();
            ctx.fill();
        } else {
            ctx.globalAlpha = 0.92;
            shellLipPath(ctx, 8, h - 26, w - 16, 24, 6, "bottom");
            ctx.fill();
        }
        ctx.restore();
    }

    // Rellena un rectángulo redondeado reutilizando roundedPath.
    function rootRoundedFill(ctx, x, y, w, h, r) {
        roundedPath(ctx, x, y, w, h, r);
        ctx.fill();
    }

    // Pestaña del notch: lado exterior recto pegado al filo y esquinas
    // interiores redondeadas.
    function notchTabPath(ctx, x, y, w, h, r) {
        const rr = Math.max(0, Math.min(r, Math.min(w, h) / 2));
        ctx.beginPath();
        ctx.moveTo(x + w, y);
        ctx.lineTo(x + w, y + h);
        ctx.lineTo(x + rr, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
        ctx.lineTo(x, y + rr);
        ctx.quadraticCurveTo(x, y, x + rr, y);
        ctx.closePath();
    }

    // El notch vive en el borde derecho en la vista previa: labio con cuñas
    // cóncavas, contenida separada con esquinas suaves, píldora como cápsula,
    // pestaña pegada al filo e isla flotante más separada.
    function drawNotchShape(ctx, w, h, key, ink, edge) {
        const effective = key === "auto" ? Theme.notchShape : key;
        ctx.save();
        ctx.strokeStyle = edge;
        ctx.lineWidth = 1;
        ctx.beginPath();
        ctx.moveTo(w - 2, 2);
        ctx.lineTo(w - 2, h - 2);
        ctx.stroke();

        ctx.fillStyle = ink;
        if (effective === "contained") {
            ctx.globalAlpha = 0.3;
            rootRoundedFill(ctx, w - 26, 8, 14, h - 16, 5);
            ctx.globalAlpha = 0.9;
            rootRoundedFill(ctx, w - 23, 11, 10, h - 22, 4);
        } else if (effective === "tab") {
            ctx.globalAlpha = 0.92;
            notchTabPath(ctx, w - 16, 5, 14, h - 10, 4.5);
            ctx.fill();
        } else if (effective === "island") {
            ctx.globalAlpha = 0.92;
            rootRoundedFill(ctx, w - 27, 10, 10, h - 20, 4);
        } else if (effective === "pill") {
            ctx.globalAlpha = 0.92;
            rootRoundedFill(ctx, w - 25, 8, 11, h - 16, 5.5);
        } else {
            ctx.globalAlpha = 0.92;
            shellLipPath(ctx, w - 18, 5, 14, h - 10, 4.5, "right");
            ctx.fill();
        }
        ctx.restore();
    }

    function paintPreview(ctx, w, h, kind, key, ink, edge) {
        ctx.clearRect(0, 0, w, h);
        if (kind === "dock")
            drawDockShape(ctx, w, h, key, ink, edge);
        else if (kind === "notch")
            drawNotchShape(ctx, w, h, key, ink, edge);
        else
            drawBarShape(ctx, w, h, key, ink, edge);
    }

    readonly property string currentCornersLabel: Theme.cutCorners
        ? "Chaflán 45°"
        : (Theme.roundness === 0 ? "Rectas" : "Redondeadas")

    component FoldHeader: StyledSurface {
        id: foldHeader

        property bool open: false

        readonly property bool touchUi: HandheldMode.enabled

        default property alias headerItems: headerRow.data

        signal toggled()

        Layout.fillWidth: true
        implicitHeight: foldHeader.touchUi ? 42 : 32
        radius: foldHeader.touchUi ? 12 : 9
        variant: foldHover.hovered ? "focus" : "chip"
        showBorder: false

        RowLayout {
            id: headerRow

            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 30
            }
            spacing: 6
        }

        LineIcon {
            anchors {
                right: parent.right
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            name: foldHeader.open ? "chevron-up" : "chevron-down"
            size: 15
            color: Theme.iconTint
        }

        HoverHandler {
            id: foldHover
            enabled: !HandheldMode.enabled
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: foldHeader.toggled()
        }
    }

    component ShapePreviewCard: StyledSurface {
        id: card

        required property var optionData
        required property string kind
        required property bool selected
        property bool hovered: false
        readonly property string optionKey: card.optionData
            ? String(card.optionData.key || "") : ""
        readonly property string optionLabel: card.optionData
            ? String(card.optionData.label || "") : ""
        readonly property color ink: card.selected
            ? Theme.surfaceItemColor("primary") : Theme.text
        // En la tarjeta seleccionada el filo usa la misma tinta legible del
        // perfil (sin un alfa inventado); en reposo, el borde del tema.
        readonly property color edge: card.selected
            ? card.ink
            : Theme.m3OutlineVariant
        // La tarjeta "Del estilo" dibuja la forma efectiva del perfil: se
        // repinta si el perfil cambia de barra o de dock.
        readonly property string previewBarShape: Theme.barShape
        readonly property string previewDockVariant: Theme.dockVariant
        readonly property string previewNotchShape: Theme.notchShape

        signal picked(string key)

        readonly property int cardRadius:
            (Theme.roundness === 0 || Theme.cutCorners) ? 0 : 12
        implicitHeight: shapePanel.touchLayout ? 88 : 74
        radius: card.cardRadius
        variant: card.selected ? "primary" : "chip"
        showBorder: false
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: card.optionLabel
        Accessible.description: card.optionData
            ? String(card.optionData.note || "") : ""
        Accessible.focusable: true
        Accessible.onPressAction: card.picked(card.optionKey)

        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat)
                    card.picked(card.optionKey);
                event.accepted = true;
            }
        }

        // Hover en dos capas por opacidad: base chip y capa focus del perfil
        // (sin tintes ni opacidades inventadas).
        StyledSurface {
            anchors.fill: parent
            radius: card.cardRadius
            variant: "focus"
            showBorder: false
            opacity: card.hovered && !card.selected ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durFast
                    easing.type: Easing.OutQuart
                }
            }
        }

        Canvas {
            id: preview

            x: 8
            y: 6
            width: Math.max(0, card.width - 16)
            height: shapePanel.touchLayout ? 46 : 38
            antialiasing: true
            onPaint: shapePanel.paintPreview(getContext("2d"), width, height,
                card.kind, card.optionKey, card.ink, card.edge)
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            width: Math.max(0, parent.width - 10)
            horizontalAlignment: Text.AlignHCenter
            text: card.optionLabel
            color: card.ink
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            font.weight: card.selected ? Font.DemiBold : Font.Medium
            elide: Text.ElideRight
        }

        onSelectedChanged: preview.requestPaint()
        onInkChanged: preview.requestPaint()
        onEdgeChanged: preview.requestPaint()
        onOptionKeyChanged: preview.requestPaint()
        onPreviewBarShapeChanged: preview.requestPaint()
        onPreviewDockVariantChanged: preview.requestPaint()
        onPreviewNotchShapeChanged: preview.requestPaint()

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: cardHover
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: card.hovered = hovered
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                card.forceActiveFocus();
                card.picked(card.optionKey);
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: card.cardRadius
            color: "transparent"
            border.width: 1
            border.color: Theme.m3Primary
            visible: card.activeFocus
            z: 6
        }
    }

    Text {
        Layout.fillWidth: true
        text: "Ahora: barra " + shapePanel.labelFor(shapePanel.barOptions, ThemeStyle.shapeBar).toLowerCase()
            + " · dock " + shapePanel.labelFor(shapePanel.dockOptions, ThemeStyle.shapeDock).toLowerCase()
            + " · notch " + shapePanel.labelFor(shapePanel.notchOptions, ThemeStyle.shapeNotch).toLowerCase()
            + " · esquinas " + shapePanel.currentCornersLabel.toLowerCase()
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: shapePanel.touchLayout ? 11 : 10
        wrapMode: Text.WordWrap
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            text: "Barra"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 13 : 12
            font.weight: Font.DemiBold
        }

        GridLayout {
            Layout.fillWidth: true
            columns: shapePanel.previewColumns
            columnSpacing: 8
            rowSpacing: 8

            Repeater {
                model: shapePanel.barOptions

                delegate: ShapePreviewCard {
                    required property var modelData

                    Layout.preferredWidth: shapePanel.shapeCardWidth
                    Layout.preferredHeight: shapePanel.touchLayout ? 88 : 74
                    optionData: modelData
                    kind: "bar"
                    selected: ThemeStyle.shapeBar === modelData.key
                    onPicked: (key) => shapePanel.pickBar(key)
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: shapePanel.noteFor(shapePanel.barOptions, ThemeStyle.shapeBar)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    FoldHeader {
        Layout.fillWidth: true
        open: shapePanel.dockExpanded
        onToggled: shapePanel.dockExpanded = !shapePanel.dockExpanded

        Text {
            Layout.fillWidth: true
            text: "Dock"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 13 : 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            text: shapePanel.labelFor(shapePanel.dockOptions, ThemeStyle.shapeDock)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            elide: Text.ElideRight
        }
    }

    ExpandableBlock {
        id: dockBlock

        Layout.fillWidth: true
        expanded: shapePanel.dockExpanded

        // Las vistas de dock/notch no existen hasta abrir su pliegue: son 12
        // Canvas y tarjetas que no se ven al entrar en Configs.
        Loader {
            width: parent.width
            // Sin height explícito: el Loader adopta la altura intrínseca de
            // la raíz cargada y sigue sus cambios al plegar/desplegar.
            active: shapePanel.dockExpanded || dockBlock.progress > 0.01

            sourceComponent: Component {
                ColumnLayout {
                    width: parent ? parent.width : 0
                    height: implicitHeight
                    spacing: 4

                    GridLayout {
                        Layout.fillWidth: true
                        columns: shapePanel.previewColumns
                        columnSpacing: 8
                        rowSpacing: 8

                        Repeater {
                            model: shapePanel.dockOptions

                            delegate: ShapePreviewCard {
                                required property var modelData

                                Layout.preferredWidth: shapePanel.shapeCardWidth
                                Layout.preferredHeight: shapePanel.touchLayout ? 88 : 74
                                optionData: modelData
                                kind: "dock"
                                selected: ThemeStyle.shapeDock === modelData.key
                                onPicked: (key) => shapePanel.pickDock(key)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: shapePanel.noteFor(shapePanel.dockOptions, ThemeStyle.shapeDock)
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: shapePanel.touchLayout ? 11 : 10
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    FoldHeader {
        Layout.fillWidth: true
        open: shapePanel.notchExpanded
        onToggled: shapePanel.notchExpanded = !shapePanel.notchExpanded

        Text {
            Layout.fillWidth: true
            text: "Notch táctil"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 13 : 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            text: shapePanel.labelFor(shapePanel.notchOptions, ThemeStyle.shapeNotch)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            elide: Text.ElideRight
        }
    }

    ExpandableBlock {
        id: notchBlock

        Layout.fillWidth: true
        expanded: shapePanel.notchExpanded

        Loader {
            width: parent.width
            active: shapePanel.notchExpanded || notchBlock.progress > 0.01

            sourceComponent: Component {
                ColumnLayout {
                    width: parent ? parent.width : 0
                    height: implicitHeight
                    spacing: 4

                    GridLayout {
                        Layout.fillWidth: true
                        columns: shapePanel.previewColumns
                        columnSpacing: 8
                        rowSpacing: 8

                        Repeater {
                            model: shapePanel.notchOptions

                            delegate: ShapePreviewCard {
                                required property var modelData

                                Layout.preferredWidth: shapePanel.shapeCardWidth
                                Layout.preferredHeight: shapePanel.touchLayout ? 88 : 74
                                optionData: modelData
                                kind: "notch"
                                selected: ThemeStyle.shapeNotch === modelData.key
                                onPicked: (key) => shapePanel.pickNotch(key)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: shapePanel.noteFor(shapePanel.notchOptions, ThemeStyle.shapeNotch)
                        color: Theme.textDim
                        font.family: Theme.fontUI
                        font.pixelSize: shapePanel.touchLayout ? 11 : 10
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        Text {
            text: "Esquinas"
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 13 : 12
            font.weight: Font.DemiBold
        }

        SegmentedChoice {
            Layout.fillWidth: true
            options: shapePanel.cornerOptions
            value: ThemeStyle.shapeCorners
            onPicked: (key) => shapePanel.pickCorners(key)
        }

        Text {
            Layout.fillWidth: true
            text: shapePanel.noteFor(shapePanel.cornerOptions, ThemeStyle.shapeCorners)
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    SettingSwitch {
        Layout.fillWidth: true
        label: "Esquinas de pantalla"
        note: "Cuñas redondeadas en las esquinas del monitor, también en pantalla completa."
        value: ThemeStyle.screenCorners
        available: Theme.roundness > 0 && !Theme.cutCorners
        onToggled: ThemeStyle.setScreenCorners(!ThemeStyle.screenCorners)
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        SettingSlider {
            Layout.fillWidth: true
            label: "Opacidad del fondo"
            labelWidth: 140
            from: 40
            to: 100
            step: 5
            suffix: " %"
            value: Math.round(Theme.shellOpacity * 100)
            onCommitted: (value) => ThemeStyle.setShellOpacity(value / 100)
        }

        Text {
            Layout.fillWidth: true
            text: "Ajusta el fondo de la barra, el dock y el notch; los iconos y textos siguen opacos. Al 100 % se respeta la opacidad propia del perfil."
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        SettingSwitch {
            Layout.fillWidth: true
            label: "Filo de énfasis"
            note: Theme.profileUsesShader
                ? "No disponible en perfiles con shader de máscara."
                : "Trazo de acento alrededor de barra, dock, menú y tarjeta principal."
            value: Theme.shellOutlinePreference
            available: !Theme.profileUsesShader
            onToggled: ThemeStyle.setShellOutline(!Theme.shellOutlinePreference)
        }

        SegmentedChoice {
            Layout.fillWidth: true
            compact: true
            visible: Theme.shellOutlineActive
            options: shapePanel.shellOutlineWidthRows
            value: String(Theme.shellOutlineWidth)
            onPicked: (key) => ThemeStyle.setShellOutlineWidth(parseFloat(key))
        }

        ThemeColorField {
            Layout.fillWidth: true
            visible: Theme.shellOutlineActive
            label: "Color del filo"
            value: ThemeStyle.shellOutlineColor
            fallback: ""
            compact: true
            onEdited: (hex) => ThemeStyle.setShellOutlineColor(hex)
            onResetRequested: ThemeStyle.setShellOutlineColor("")
        }

        Text {
            Layout.fillWidth: true
            visible: Theme.shellOutlineActive
            text: "Vacío usa el acento primario de la paleta activa."
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
        }
    }

    StyledSurface {
        Layout.fillWidth: true
        Layout.preferredHeight: shapePanel.touchLayout ? 44 : 36
        visible: shapePanel.hasOverride
        radius: Theme.roundness === 0 || Theme.cutCorners ? 0 : 12
        showBorder: false
        variant: resetHover.hovered ? "focus" : "chip"

        Text {
            anchors.centerIn: parent
            text: "Restablecer forma del estilo"
            color: Theme.surfaceItemColor("chip")
            font.family: Theme.fontUI
            font.pixelSize: shapePanel.touchLayout ? 12 : 11
            font.weight: Font.DemiBold
        }

        HoverHandler {
            enabled: !HandheldMode.enabled
            id: resetHover
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                ThemeStyle.setShape("auto", "auto", "auto");
                ThemeStyle.setShapeNotch("auto");
            }
        }
    }
}
