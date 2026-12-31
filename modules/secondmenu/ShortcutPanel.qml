import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import "../../theme"
import "../../components"
import "../icons"
import "ShortcutsData.js" as ShortcutsData

/*
  Categoría «Atajos y gestos» del menú secundario: chuleta de teclado y
  táctil de Kabuto y de KDE Plasma, con buscador. Vive dentro del Flickable
  único del panel y usa los tokens y las superficies del perfil activo.
*/
Flickable {
    id: root

    clip: true
    contentWidth: width
    // Holgura inferior: el último elemento no queda pegado al borde
    // redondeado de la tarjeta al desplazar hasta el final.
    contentHeight: body.implicitHeight + 10
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    property string query: ""
    readonly property bool touchLayout: HandheldMode.enabled

    readonly property var sections: ShortcutsData.filterSections(root.query)
    readonly property bool empty: root.sections.length === 0
    readonly property int gridColumns: root.width < 460 ? 1 : 2
    readonly property int gridSpacing: 10
    readonly property real cardWidth: Math.max(0, Math.floor(
        (root.width - (root.gridColumns - 1) * root.gridSpacing)
        / root.gridColumns))

    Column {
        id: body

        width: root.width
        spacing: 14

        Column {
            width: parent.width
            spacing: 3

            Text {
                width: parent.width
                text: "Atajos y gestos"
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: root.touchLayout ? 20 : 17
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: "Consulta rápida de atajos de Kabuto, gestos táctiles y KDE Plasma."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchLayout ? 12 : 11
                wrapMode: Text.WordWrap
            }
        }

        StyledSurface {
            id: searchBox

            width: parent.width
            height: root.touchLayout ? 56 : 44
            variant: "chip"
            radius: Theme.roundness === 0 ? 0 : height / 2
            showBorder: searchInput.activeFocus
            borderWidth: 1
            borderColor: Theme.m3Primary

            Item {
                id: searchIcon

                anchors {
                    left: parent.left
                    leftMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                width: root.touchLayout ? 22 : 18
                height: width

                LineIcon {
                    id: searchLineIcon

                    anchors.centerIn: parent
                    name: "search"
                    size: root.touchLayout ? 20 : 16
                    color: Theme.iconTintMuted
                }

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: root.touchLayout ? 20 : 16
                    visible: !searchLineIcon.available
                    source: IconResolver.firstOf(["edit-find", "system-search"])
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.iconTintMuted
                    }
                }
            }

            Text {
                id: searchPlaceholder

                anchors {
                    left: searchIcon.right
                    right: parent.right
                    leftMargin: 10
                    rightMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                visible: searchInput.text.length === 0
                text: "Buscar atajo o gesto…"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchLayout ? 15 : 13
                elide: Text.ElideRight
            }

            TextInput {
                id: searchInput

                anchors {
                    left: searchIcon.right
                    right: parent.right
                    leftMargin: 10
                    rightMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                height: root.touchLayout ? 40 : 32
                clip: true
                color: Theme.text
                selectionColor: Theme.m3Primary
                selectedTextColor: Theme.surfaceItemColor("primary")
                font.family: Theme.fontUI
                font.pixelSize: root.touchLayout ? 15 : 13
                verticalAlignment: TextInput.AlignVCenter
                activeFocusOnPress: true
                inputMethodHints: Qt.ImhNoPredictiveText
                selectByMouse: true
                onActiveFocusChanged: {
                    if (activeFocus)
                        VirtualKeyboard.fieldFocused(searchInput);
                    else
                        VirtualKeyboard.fieldBlurred(searchInput);
                }
                onTextChanged: root.query = text
            }
        }

        Repeater {
            model: root.sections

            delegate: Column {
                id: sectionColumn

                required property var modelData

                width: body.width
                spacing: 8

                Row {
                    spacing: root.touchLayout ? 10 : 8
                    height: root.touchLayout ? 28 : 22

                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.touchLayout ? 22 : 18
                        height: width

                        LineIcon {
                            id: sectionLineIcon

                            anchors.centerIn: parent
                            name: sectionColumn.modelData.icon
                            size: root.touchLayout ? 22 : 18
                            color: Theme.iconTint
                        }

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: root.touchLayout ? 22 : 18
                            visible: !sectionLineIcon.available
                            source: IconResolver.firstOf([
                                sectionColumn.modelData.themeIcon,
                                "preferences-desktop-keyboard"
                            ])
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.iconTint
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - x)
                        text: sectionColumn.modelData.title
                        color: Theme.text
                        font.family: Theme.fontUI
                        font.pixelSize: root.touchLayout ? 15 : 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                Grid {
                    id: cardGrid

                    width: parent.width
                    columns: root.gridColumns
                    spacing: root.gridSpacing

                    Repeater {
                        model: sectionColumn.modelData.items

                        delegate: StyledSurface {
                            id: shortcutCard

                            required property var modelData

                            width: root.cardWidth
                            implicitHeight: cardColumn.implicitHeight
                                + (root.touchLayout ? 28 : 20)
                            height: implicitHeight
                            variant: "card"
                            radius: Theme.radiusCard
                            showBorder: false

                            Column {
                                id: cardColumn

                                x: root.touchLayout ? 14 : 12
                                y: root.touchLayout ? 12 : 10
                                width: shortcutCard.width - x * 2
                                spacing: root.touchLayout ? 10 : 8

                                Flow {
                                    id: keyFlow

                                    width: parent.width
                                    height: childrenRect.height
                                    spacing: 6

                                    Repeater {
                                        model: shortcutCard.modelData.keys

                                        delegate: StyledSurface {
                                            id: keyChip

                                            required property string modelData

                                            width: keyText.implicitWidth
                                                + (root.touchLayout ? 18 : 14)
                                            height: root.touchLayout ? 32 : 24
                                            variant: "chip"
                                            radius: Theme.roundness === 0 ? 0 : 7
                                            showBorder: false

                                            Text {
                                                id: keyText

                                                anchors.centerIn: parent
                                                text: keyChip.modelData
                                                color: Theme.text
                                                font.family: Theme.fontUI
                                                font.pixelSize: root.touchLayout ? 12 : 10
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: shortcutCard.modelData.label
                                    color: Theme.text
                                    font.family: Theme.fontUI
                                    font.pixelSize: root.touchLayout ? 13 : 11
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                }
            }
        }

        StyledSurface {
            id: emptyState

            visible: root.empty
            width: parent.width
            height: emptyState.visible ? emptyText.implicitHeight + 28 : 0
            variant: "card"
            radius: Theme.radiusCard
            showBorder: false

            Text {
                id: emptyText

                anchors {
                    left: parent.left
                    right: parent.right
                    leftMargin: 14
                    rightMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                text: "Sin atajos que coincidan"
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

        StyledSurface {
            id: footerNote

            width: parent.width
            height: footerText.implicitHeight + 22
            variant: "chip"
            radius: Theme.radiusCard
            showBorder: false

            Text {
                id: footerText

                anchors {
                    left: parent.left
                    right: parent.right
                    leftMargin: 14
                    rightMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                text: "Los atajos de KDE Plasma se editan en Configuración del sistema → Teclado → Atajos."
                color: Theme.textDim
                font.family: Theme.fontUI
                font.pixelSize: root.touchLayout ? 11 : 10
                wrapMode: Text.WordWrap
            }
        }
    }
}
