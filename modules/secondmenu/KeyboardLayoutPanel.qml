import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"

/*
  Tarjeta de Teclado del escritorio KDE.

  Los chips cambian de distribución con un clic; el desplegable elige la
  variante de esa distribución. Como el cambio escribe kxkbrc y avisa a
  Plasma, se guarda con el botón Aplicar llamando a
  `kabuto-wm keyboard-layout`.
*/
Item {
    id: root

    property var languages: []
    property string layout: ""
    property string variant: ""
    property string label: ""
    property string pendingLayout: ""
    property string pendingVariant: ""
    property string pendingLabel: ""
    property string errorMessage: ""
    property string noticeMessage: ""
    property bool applying: false

    // Tres filas de tres chips con todo el catálogo habitual del CLI. Cada
    // fila se centra por separado en la columna del tablero.
    readonly property var quickRows: [
        [
            { layout: "es", variant: "", label: "Español" },
            { layout: "latam", variant: "", label: "Latinoamérica" },
            { layout: "pt", variant: "", label: "Portugués" }
        ],
        [
            { layout: "us", variant: "", label: "English (US)" },
            { layout: "gb", variant: "", label: "English (UK)" },
            { layout: "fr", variant: "", label: "Français" }
        ],
        [
            { layout: "de", variant: "", label: "Deutsch" },
            { layout: "it", variant: "", label: "Italiano" },
            { layout: "jp", variant: "", label: "Japonés" }
        ]
    ]

    implicitWidth: 300
    implicitHeight: card.implicitHeight
    height: implicitHeight
    // El desplegable flota sobre la tarjeta de abajo.
    z: variantDropdown.open ? 30 : 0

    Component.onCompleted: Qt.callLater(function() { load.running = true })

    function applyState(payload) {
        let data = null;
        try {
            data = JSON.parse(String(payload || ""));
        } catch (error) {
            root.errorMessage = "No se pudo leer el idioma de teclado";
            return;
        }
        if (!data)
            return;
        root.languages = Array.isArray(data.languages) ? data.languages : [];
        root.layout = data.layout || "";
        root.variant = data.variant || "";
        root.label = data.label || "";
        root.pendingLayout = root.layout;
        root.pendingVariant = root.variant;
        root.pendingLabel = root.label;
        root.errorMessage = "";
    }

    function fullLabel(layout, variant) {
        for (let i = 0; i < root.languages.length; i++) {
            const language = root.languages[i];
            const options = language ? language.options : null;
            if (!language || !Array.isArray(options))
                continue;
            for (let j = 0; j < options.length; j++) {
                const option = options[j];
                if (!option)
                    continue;
                if (option.layout === layout
                        && option.variant === variant)
                    return String(language.label || "") + " · "
                        + String(option.label || option.layout);
            }
        }
        return variant.length > 0
            ? "Personalizada: " + layout + "/" + variant
            : "Personalizada: " + layout;
    }

    function variantName(variant) {
        if (!variant || variant.length === 0)
            return "Predeterminada";
        if (variant === "intl")
            return "Internacional";
        if (variant === "ca")
            return "Canadá";
        return variant;
    }

    function variantOptions() {
        const result = [];
        for (let i = 0; i < root.languages.length; i++) {
            const language = root.languages[i];
            const options = language ? language.options : null;
            if (!Array.isArray(options))
                continue;
            for (let j = 0; j < options.length; j++) {
                const option = options[j];
                if (!option || option.layout !== root.pendingLayout)
                    continue;
                let seen = false;
                for (let k = 0; k < result.length; k++) {
                    if (result[k].key === option.variant)
                        seen = true;
                }
                if (!seen)
                    result.push({
                        key: option.variant,
                        label: root.variantName(option.variant)
                    });
            }
        }
        if (result.length === 0)
            result.push({ key: "", label: "Predeterminada" });
        let currentThere = false;
        for (let i = 0; i < result.length; i++) {
            if (result[i].key === root.pendingVariant)
                currentThere = true;
        }
        if (!currentThere) {
            result.push({
                key: root.pendingVariant,
                label: root.variantName(root.pendingVariant)
            });
        }
        return result;
    }

    function isQuickSelected(chip) {
        return root.pendingLayout === chip.layout
            && root.pendingVariant === chip.variant;
    }

    function chooseQuick(chip) {
        if (root.applying)
            return;
        root.errorMessage = "";
        root.noticeMessage = "";
        root.pendingLayout = chip.layout;
        root.pendingVariant = chip.variant;
        root.pendingLabel = root.fullLabel(chip.layout, chip.variant);
    }

    function chooseVariant(key) {
        if (root.applying)
            return;
        root.errorMessage = "";
        root.noticeMessage = "";
        root.pendingVariant = key;
        root.pendingLabel = root.fullLabel(root.pendingLayout, key);
    }

    function hasPendingChange() {
        return root.pendingLayout !== root.layout
            || root.pendingVariant !== root.variant;
    }

    function applyKeyboard() {
        if (root.applying || !root.hasPendingChange())
            return;
        root.pendingLabel = root.fullLabel(root.pendingLayout, root.pendingVariant);
        root.errorMessage = "";
        root.noticeMessage = "";
        root.applying = true;
        const args = ["kabuto-wm", "keyboard-layout", "--set", root.pendingLayout];
        if (root.pendingVariant.length > 0)
            args.push(root.pendingVariant);
        apply.command = args;
        apply.running = true;
    }

    ConfigCard {
        id: card

        width: parent.width
        height: parent.height
        title: "Teclado"
        iconKind: "keyboard"
        contentSpacing: 6

        // Las tres filas de chips, el desplegable y el botón se reparten el
        // alto útil con Layout.fillHeight, sin huecos muertos ni bloque
        // apelotonado en el centro.
        ColumnLayout {
            id: quickRows

            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 5

            Repeater {
                model: root.quickRows

                delegate: Row {
                    id: chipRow

                    required property var modelData

                    // El ancho lo decide el contenido (dos chips naturales) y
                    // la fila se centra en la columna; los chips se miden con
                    // valores explícitos, sin depender de maquetación interna.
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillHeight: true
                    spacing: 5

                    Repeater {
                        model: chipRow.modelData

                        delegate: StyledSurface {
                            id: chip

                            required property var modelData

                            readonly property bool selected:
                                root.isQuickSelected(modelData)

                            width: chipText.implicitWidth + 16
                                + (HandheldMode.enabled ? 8 : 0)
                            height: 28 + (HandheldMode.enabled ? 10 : 0)
                            radius: 9
                            variant: selected ? "primary" : "chip"
                            showBorder: false

                            Text {
                                id: chipText

                                anchors.centerIn: parent
                                text: chip.modelData.label
                                color: chip.selected
                                    ? Theme.surfaceItemColor("primary")
                                    : Theme.text
                                font.family: Theme.fontUI
                                font.pixelSize: 11 + (HandheldMode.enabled ? 2 : 0)
                                font.weight: chip.selected
                                    ? Font.DemiBold
                                    : Font.Normal
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: !root.applying
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.chooseQuick(chip.modelData)
                            }
                        }
                    }
                }
            }
        }

        DropdownChoice {
            id: variantDropdown

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: HandheldMode.enabled ? 36 : 26
            Layout.preferredHeight: HandheldMode.enabled ? 44 : 32
            Layout.maximumHeight: HandheldMode.enabled ? 52 : 40
            compact: true
            options: root.variantOptions()
            value: root.pendingVariant
            placeholder: "Predeterminada"
            available: !root.applying
            onPicked: (key) => root.chooseVariant(key)
        }

        StyledSurface {
            id: applyButton

            readonly property bool canApply:
                !root.applying && root.hasPendingChange()

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: HandheldMode.enabled ? 36 : 26
            Layout.preferredHeight: HandheldMode.enabled ? 44 : 32
            Layout.maximumHeight: HandheldMode.enabled ? 52 : 40
            radius: HandheldMode.enabled ? 12 : 9
            variant: applyButton.canApply ? "primary" : "chip"
            showBorder: false
            opacity: applyButton.canApply ? 1 : 0.5

            Text {
                anchors.centerIn: parent
                text: root.applying ? "Aplicando…" : "Aplicar"
                color: applyButton.canApply
                    ? Theme.surfaceItemColor("primary")
                    : Theme.text
                font.family: Theme.fontUI
                font.pixelSize: HandheldMode.enabled ? 13 : 11
                font.weight: Font.DemiBold
            }

            MouseArea {
                anchors.fill: parent
                enabled: applyButton.canApply
                cursorShape: applyButton.canApply
                    ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.applyKeyboard()
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.errorMessage.length > 0 || root.noticeMessage.length > 0
            text: root.errorMessage.length > 0
                ? root.errorMessage
                : root.noticeMessage
            color: root.errorMessage.length > 0 ? Theme.m3Error : Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: HandheldMode.enabled ? 11 : 10
            wrapMode: Text.WordWrap
            elide: Text.ElideRight
            maximumLineCount: 2
        }
    }

    Process {
        id: load

        command: ["kabuto-wm", "keyboard-layout"]

        stdout: StdioCollector {
            onStreamFinished: root.applyState(text)
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.errorMessage = message;
            }
        }

        onExited: (exitCode) => {
            if (exitCode !== 0 && root.errorMessage.length === 0)
                root.errorMessage = "No se pudo leer el teclado";
        }
    }

    Process {
        id: apply

        command: ["kabuto-wm", "keyboard-layout", "--set"]

        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim();
                if (message.length > 0)
                    root.errorMessage = message;
            }
        }

        onExited: (exitCode) => {
            root.applying = false;
            if (exitCode === 0) {
                root.layout = root.pendingLayout;
                root.variant = root.pendingVariant;
                root.label = root.pendingLabel;
                root.noticeMessage = "Teclado aplicado.";
                load.running = true;
            } else if (root.errorMessage.length === 0) {
                root.errorMessage = "No se pudo aplicar el teclado";
            }
        }
    }
}
