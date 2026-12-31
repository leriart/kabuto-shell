pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../components"
import "../icons"
import "../appmenu"
import "../../theme/StyleProfiles.js" as StyleProfiles

/*
  Editor de temas y rices de Kabuto Shell.

  Reúne todas las opciones visuales del perfil activo en secciones internas
  (Perfil, Colores, Superficies, Estilo e Interfaz) con sub-pestañas para no
  mostrar un muro de controles de una vez: identidad (nombre, kanji,
  descripción), colores M3 y propios, acentos ReCore, superficies completas
  (sólido, degradado lineal/radial o trama halftone con paradas, borde y
  tinta), forma, sombras, tipografía, iconos (global auto/line/pixel y del
  perfil), barra, dock y medios.

  Cualquier perfil integrado se edita directamente: los cambios se guardan
  como override con el MISMO id mediante ThemeStyle.saveProfileOverride() y
  se puede restablecer campo a campo o el tema completo al original de
  fábrica. Sólo «Duplicar como rice» crea un rice copia. Los rices propios se
  guardan con ThemeStyle.saveRice(), se restablecen desde su perfil base y se
  eliminan con doble confirmación.

  El borrador local (draft) se sincroniza con StyleProfiles.profile() sólo al
  cambiar de perfil activo o ante una revisión externa, para no perder el foco
  ni el cursor mientras se edita. Los deslizadores previsualizan en onMoved y
  confirman en onCommitted; si se cancela el arrastre, SettingSlider emite
  canceled y el editor restaura el borrador al último valor confirmado sin
  persistirlo. Las escrituras se agrupan en disco.
*/
ColumnLayout {
    id: themeEditorPanel

    height: implicitHeight
    spacing: 8

    readonly property bool touchUi: HandheldMode.enabled

    property var draft: null
    property int draftRevision: 0
    property string loadedProfile: ""
    property int loadedRevision: -1
    property bool applyingOwnSave: false
    property bool ignoreOwnRevision: false
    property string selectedVariant: "popup"
    property bool deleteArmed: false
    property bool extraColorsExpanded: false
    property string notice: ""
    property string saveState: ""
    // La escritura de rices.json es asíncrona (debounce + kabuto-state): el
    // editor muestra «Guardando…» y sólo confirma el texto de éxito cuando
    // ThemeStyle.reportSaveResult avisa de un exitCode 0 real.
    property bool awaitingSave: false
    property string pendingSaveSuccess: "Guardado"
    // Navegación interna del editor: una sección visible cada vez para no
    // convertir el panel en un muro de controles.
    property string editorSection: "perfil"
    property string styleSection: "forma"
    property string interfaceSection: "barra"
    onEditorSectionChanged: themeEditorPanel.scrollToTop()
    onStyleSectionChanged: themeEditorPanel.scrollToTop()
    onInterfaceSectionChanged: themeEditorPanel.scrollToTop()

    readonly property var surfaceVariants:
        (StyleProfiles.SURFACE_VARIANTS && StyleProfiles.SURFACE_VARIANTS.length > 0)
            ? StyleProfiles.SURFACE_VARIANTS
            : ["bg", "popup", "bar", "dock", "rail", "card", "chip", "pane",
               "common", "focus", "primary", "primaryFocus", "internalbg"]

    readonly property var m3TokenList:
        (StyleProfiles.M3_TOKENS && StyleProfiles.M3_TOKENS.length > 0)
            ? StyleProfiles.M3_TOKENS
            : ["surface", "surfaceContainerLowest", "surfaceContainerLow",
               "surfaceContainer", "surfaceContainerHigh",
               "surfaceContainerHighest", "fgSurface", "fgSurfaceVariant",
               "outline", "outlineVariant", "primary", "fgPrimary",
               "secondary", "tertiary", "error", "errorContainer",
               "fgErrorContainer"]

    readonly property var fontFamilies: [
        "Noto Sans Display",
        "Noto Serif",
        "Noto Sans CJK JP",
        "Noto Sans Mono",
        "Pixel Operator",
        "Pixel Operator Mono",
        "Inter",
        "monospace"
    ]

    // Selector global (style.json): Automático sigue al perfil. El ajuste del
    // perfil/override se elige aparte con iconOptions.
    readonly property var globalIconOptions: [
        { key: "auto", label: "Automático" },
        { key: "line", label: "Lineales" },
        { key: "pixel", label: "Pixel" }
    ]

    readonly property var iconOptions: [
        { key: "line", label: "Lineales" },
        { key: "pixel", label: "Pixel ReCord" }
    ]

    readonly property var paletteModeOptions: [
        { key: "profile", label: "Propia" },
        { key: "active", label: "Activa" },
        { key: "wallpaper", label: "Fondo" }
    ]

    readonly property var editorSectionOptions: [
        { key: "perfil", label: "Perfil" },
        { key: "colores", label: "Colores" },
        { key: "superficies", label: "Superficies" },
        { key: "estilo", label: "Estilo" },
        { key: "interfaz", label: "Interfaz" }
    ]

    readonly property var styleSectionOptions: [
        { key: "forma", label: "Forma" },
        { key: "sombras", label: "Sombras" },
        { key: "tipografia", label: "Tipografía" },
        { key: "iconos", label: "Iconos" }
    ]

    readonly property var interfaceSectionOptions: [
        { key: "barra", label: "Barra" },
        { key: "dock", label: "Dock" },
        { key: "medios", label: "Medios" }
    ]

    readonly property var surfaceKindOptions: [
        { key: "solid", label: "Sólido" },
        { key: "linear", label: "Lineal" },
        { key: "radial", label: "Radial" },
        { key: "halftone", label: "Trama" }
    ]

    readonly property var cornerOptions: [
        { key: "round", label: "Redondeadas" },
        { key: "cut", label: "Chaflán 45°" }
    ]

    readonly property var barShapeOptions: [
        { key: "lip", label: "Labio" },
        { key: "contained", label: "Contenida" },
        { key: "pill", label: "Píldora" },
        { key: "island", label: "Isla" },
        { key: "bezel", label: "Bisel" }
    ]

    readonly property var dockVariantOptions: [
        { key: "default", label: "Labio" },
        { key: "floating", label: "Isla" },
        { key: "integrated", label: "Integrado" },
        { key: "pill", label: "Píldora" },
        { key: "bezel", label: "Banda" }
    ]

    readonly property var profileOptions: themeEditorPanel.buildProfileOptions()
    readonly property var recoreAccents: themeEditorPanel.buildRecoreAccents()
    readonly property var surfaceVariantOptions: themeEditorPanel.buildSurfaceVariantOptions()

    readonly property bool isCustomDraft: {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.draft;
        if (!current)
            return false;
        return ThemeStyle.isCustomProfile(current.id);
    }

    readonly property bool hasDraftOverride: {
        const rev = themeEditorPanel.draftRevision;
        const profileRev = ThemeStyle.profileRevision;
        const current = themeEditorPanel.draft;
        if (!current || themeEditorPanel.isCustomDraft)
            return false;
        return ThemeStyle.hasProfileOverride(current.id);
    }

    readonly property string profileStateLabel: themeEditorPanel.isCustomDraft
        ? "Rice personalizado · guardado automático"
        : (themeEditorPanel.hasDraftOverride
            ? "Perfil integrado · modificado (guardado automático)"
            : "Perfil integrado · de fábrica")

    readonly property string profileKindLabel: themeEditorPanel.isCustomDraft
        ? "Rice" : (themeEditorPanel.hasDraftOverride ? "Integrado · modificado" : "Integrado")

    readonly property bool isRecoreProfile: {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.draft;
        if (!current)
            return false;
        const ids = [current.id, current.baseProfile, current.palette];
        for (let i = 0; i < ids.length; ++i) {
            const value = String(ids[i] || "").toLowerCase();
            if (value === "recore" || value === "recore-paper"
                    || value.indexOf("recore") === 0)
                return true;
        }
        return false;
    }

    readonly property string draftIcons: {
        const rev = themeEditorPanel.draftRevision;
        const raw = themeEditorPanel.draft
            ? (themeEditorPanel.draft.icons || "line") : "line";
        return String(raw) === "pixel" ? "pixel" : "line";
    }

    readonly property string draftPaletteMode: {
        const rev = themeEditorPanel.draftRevision;
        if (!themeEditorPanel.draft)
            return "profile";
        if (typeof StyleProfiles.paletteModeOf !== "function")
            return "profile";
        const mode = String(
            StyleProfiles.paletteModeOf(themeEditorPanel.draft) || "profile");
        return mode === "active" || mode === "wallpaper" ? mode : "profile";
    }

    readonly property bool draftUsesOwnColors:
        themeEditorPanel.draftPaletteMode === "profile"

    readonly property string iconStyleLabel:
        Theme.iconStyle === "pixel" ? "Pixel ReCord" : "Lineales"

    readonly property string globalIconStyleLabel: {
        const pref = String(ThemeStyle.iconStyle || "auto");
        if (pref === "line")
            return "Lineales";
        if (pref === "pixel")
            return "Pixel";
        return "Automático (" + (Theme.profileIconStyle === "pixel"
            ? "Pixel ReCord" : "Lineales") + ")";
    }

    readonly property var currentStops: themeEditorPanel.buildStops()

    readonly property string surfaceKind: themeEditorPanel.surfaceKindValue()

    readonly property var currentResolvedPalette: {
        const rev = themeEditorPanel.draftRevision;
        const draftProfile = themeEditorPanel.draft;
        if (!draftProfile)
            return Theme.m3Colors || ({});
        return StyleProfiles.resolvePalette(
            draftProfile, Theme.basePaletteFor(draftProfile)) || ({});
    }

    readonly property var baseResolvedPalette: {
        const rev = themeEditorPanel.draftRevision;
        const base = themeEditorPanel.baseProfileForDraft();
        if (!base)
            return themeEditorPanel.currentResolvedPalette || ({});
        return StyleProfiles.resolvePalette(
            base, Theme.basePaletteFor(base)) || ({});
    }

    readonly property var extraColorKeys: {
        const rev = themeEditorPanel.draftRevision;
        const palette = themeEditorPanel.currentResolvedPalette || ({});
        const tokens = themeEditorPanel.m3TokenList || [];
        const keys = Object.keys(palette);
        const out = [];
        for (let i = 0; i < keys.length; ++i) {
            if (tokens.indexOf(keys[i]) === -1)
                out.push(keys[i]);
        }
        return out;
    }

    // ── Componentes internos de la vista ────────────────────────────────
    component SectionTitle: Text {
        Layout.fillWidth: true
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: themeEditorPanel.touchUi ? 14 : 13
        font.weight: Font.DemiBold
        topPadding: 4
        elide: Text.ElideRight
    }

    component SubTitle: Text {
        Layout.fillWidth: true
        color: Theme.text
        font.family: Theme.fontUI
        font.pixelSize: themeEditorPanel.touchUi ? 12 : 11
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    component HintText: Text {
        Layout.fillWidth: true
        color: Theme.textDim
        font.family: Theme.fontUI
        font.pixelSize: themeEditorPanel.touchUi ? 11 : 10
        wrapMode: Text.WordWrap
    }

    component EditorTextField: StyledSurface {
        id: textField

        property string label: ""
        property string fieldValue: ""
        property string placeholder: ""
        property int maxLength: 0
        property bool rejectEmpty: false
        property int watchRevision: 0
        property string watchProfile: ""

        signal committed(string text)

        implicitHeight: themeEditorPanel.touchUi ? 44 : 32
        radius: themeEditorPanel.touchUi ? 11 : 9
        variant: "internalbg"
        showBorder: true
        borderWidth: 1
        borderColor: input.activeFocus
            ? Theme.m3Primary : Theme.m3OutlineVariant

        // Último texto volcado en el campo: los cambios externos (restablecer
        // un campo, cambiar de perfil) se reflejan aunque el campo conserve el
        // foco si el usuario no ha divergido de lo que se le mostró.
        property string syncedText: ""

        function syncText(force) {
            if (!input)
                return;
            const editing = input.activeFocus && input.text !== textField.syncedText;
            if (force === true || !editing) {
                input.text = textField.fieldValue;
                textField.syncedText = textField.fieldValue;
            }
        }

        onFieldValueChanged: textField.syncText()
        onWatchRevisionChanged: textField.syncText()
        onWatchProfileChanged: textField.syncText()
        Component.onCompleted: textField.syncText(true)

        Text {
            id: fieldLabel

            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
                leftMargin: themeEditorPanel.touchUi ? 12 : 9
            }
            width: themeEditorPanel.touchUi ? 92 : 74
            text: textField.label
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: themeEditorPanel.touchUi ? 13 : 11
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            anchors {
                left: fieldLabel.right
                right: parent.right
                leftMargin: 6
                rightMargin: themeEditorPanel.touchUi ? 10 : 8
                verticalCenter: parent.verticalCenter
            }
            visible: input.text.length === 0 && !input.activeFocus
            text: textField.placeholder
            color: Theme.textDim
            font.family: Theme.fontUI
            font.pixelSize: themeEditorPanel.touchUi ? 13 : 11
            elide: Text.ElideRight
        }

        TextInput {
            id: input

            anchors {
                left: fieldLabel.right
                right: parent.right
                leftMargin: 6
                rightMargin: themeEditorPanel.touchUi ? 10 : 8
                verticalCenter: parent.verticalCenter
            }
            color: Theme.text
            selectionColor: Theme.m3Primary
            selectedTextColor: Theme.surfaceItemColor("primary")
            font.family: Theme.fontUI
            font.pixelSize: themeEditorPanel.touchUi ? 13 : 11
            selectByMouse: true
            activeFocusOnPress: true
            inputMethodHints: Qt.ImhNoPredictiveText
            maximumLength: textField.maxLength > 0 ? textField.maxLength : 32767
            clip: true
            onEditingFinished: {
                let next = String(text || "").trim();
                if (textField.rejectEmpty && next.length === 0) {
                    input.text = textField.fieldValue;
                    textField.syncedText = textField.fieldValue;
                    return;
                }
                if (textField.maxLength > 0 && next.length > textField.maxLength)
                    next = next.slice(0, textField.maxLength);
                input.text = next;
                textField.syncedText = next;
                if (next !== textField.fieldValue)
                    textField.committed(next);
            }
            onActiveFocusChanged: {
                if (activeFocus)
                    VirtualKeyboard.fieldFocused(input);
                else
                    VirtualKeyboard.fieldBlurred(input);
            }
        }
    }

    component SelectRow: RowLayout {
        id: selectRow

        property string label: ""
        property var options: []
        property string value: ""
        property bool compact: false
        signal picked(string key)

        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.preferredWidth: themeEditorPanel.touchUi ? 124 : 106
            text: selectRow.label
            color: Theme.text
            font.family: Theme.fontUI
            font.pixelSize: themeEditorPanel.touchUi ? 13 : 11
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        DropdownChoice {
            Layout.fillWidth: true
            compact: selectRow.compact
            options: selectRow.options
            value: selectRow.value
            onPicked: (key) => selectRow.picked(key)
        }
    }

    component ResetButton: StyledSurface {
        id: resetButton

        property string fieldLabel: ""
        signal activated()

        implicitWidth: themeEditorPanel.touchUi ? 34 : 26
        implicitHeight: implicitWidth
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: implicitHeight
        Layout.alignment: Qt.AlignVCenter
        radius: themeEditorPanel.touchUi ? 9 : 8
        variant: resetHover.hovered ? "focus" : "chip"
        showBorder: false

        LineIcon {
            anchors.centerIn: parent
            name: "refresh"
            size: themeEditorPanel.touchUi ? 16 : 13
            color: Theme.iconTintMuted
        }

        HoverHandler {
            id: resetHover
            enabled: !HandheldMode.enabled
            cursorShape: Qt.PointingHandCursor
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                // Suelta el foco de un campo de texto antes de restablecer:
                // si no, su texto viejo se confirma al perder el foco después.
                resetButton.forceActiveFocus();
                resetButton.activated();
            }
        }

        Accessible.role: Accessible.Button
        Accessible.name: "Restablecer " + resetButton.fieldLabel
    }

    // ── Utilidades del borrador ─────────────────────────────────────────
    function readPath(source, path, fallback) {
        if (!source)
            return fallback;
        let node = source;
        const parts = String(path).split(".");
        for (let i = 0; i < parts.length; ++i) {
            if (node === null || node === undefined || typeof node !== "object")
                return fallback;
            node = node[parts[i]];
        }
        return node === undefined || node === null ? fallback : node;
    }

    function setPath(target, path, value) {
        if (!target)
            return;
        const parts = String(path).split(".");
        let node = target;
        for (let i = 0; i < parts.length - 1; ++i) {
            const key = parts[i];
            if (!node[key] || typeof node[key] !== "object"
                    || Array.isArray(node[key]))
                node[key] = {};
            node = node[key];
        }
        node[parts[parts.length - 1]] = value;
    }

    function draftGet(path, fallback) {
        const rev = themeEditorPanel.draftRevision;
        return themeEditorPanel.readPath(themeEditorPanel.draft, path, fallback);
    }

    function draftNum(path, fallback) {
        const value = Number(themeEditorPanel.draftGet(path, fallback));
        return isFinite(value) ? value : fallback;
    }

    function draftInt(path, fallback) {
        return Math.round(themeEditorPanel.draftNum(path, fallback));
    }

    function draftStr(path, fallback) {
        const value = themeEditorPanel.draftGet(path, fallback);
        return value === undefined || value === null ? String(fallback) : String(value);
    }

    function draftBool(path, fallback) {
        return themeEditorPanel.draftGet(path, fallback) === true;
    }

    function baseProfileForDraft() {
        const current = themeEditorPanel.draft;
        if (!current)
            return null;
        const custom = ThemeStyle.isCustomProfile(current.id);
        if (custom) {
            const baseId = String(current.baseProfile || "kabuto");
            return StyleProfiles.profile(baseId);
        }
        // Para un perfil integrado (con o sin override) el restablecer de
        // campo siempre vuelve al original de fábrica, no al override actual.
        return StyleProfiles.factoryProfile(String(current.id || "kabuto"));
    }

    function isFieldModified(path) {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.draft;
        if (!current)
            return false;
        const base = themeEditorPanel.baseProfileForDraft();
        if (!base)
            return false;
        const now = themeEditorPanel.readPath(current, path, undefined);
        const original = themeEditorPanel.readPath(base, path, undefined);
        return JSON.stringify(now) !== JSON.stringify(original);
    }

    function isAnyPathModified(paths) {
        const rev = themeEditorPanel.draftRevision;
        const list = paths || [];
        for (let i = 0; i < list.length; ++i) {
            if (themeEditorPanel.isFieldModified(String(list[i])))
                return true;
        }
        return false;
    }

    function resetPaths(paths) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return false;
        const base = themeEditorPanel.baseProfileForDraft();
        if (!base)
            return false;
        const list = paths || [];
        let applied = false;
        for (let i = 0; i < list.length; ++i) {
            const path = String(list[i]);
            const value = themeEditorPanel.readPath(base, path, undefined);
            if (value === undefined)
                continue;
            const copy = value !== null && typeof value === "object"
                ? JSON.parse(JSON.stringify(value)) : value;
            themeEditorPanel.setPath(editable, path, copy);
            applied = true;
        }
        if (!applied)
            return false;
        const touchedScreenCorners = list.indexOf("screenCorners") !== -1;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
        // Las esquinas de pantalla son a la vez campo del perfil y ajuste
        // global de ThemeStyle: restablecer el bloque de esquinas debe dejar
        // ambos en el mismo valor.
        if (touchedScreenCorners)
            ThemeStyle.setScreenCorners(
                themeEditorPanel.draftBool("screenCorners", false));
        return true;
    }

    function resetField(path) {
        return themeEditorPanel.resetPaths([path]);
    }

    function baseDraftValue(path, fallback) {
        const rev = themeEditorPanel.draftRevision;
        return themeEditorPanel.readPath(
            themeEditorPanel.baseProfileForDraft(), path, fallback);
    }

    function baseColorFor(role) {
        const palette = themeEditorPanel.baseResolvedPalette || ({});
        const value = palette[role];
        return value === undefined || value === null ? "" : String(value);
    }

    function currentColorFor(role) {
        const palette = themeEditorPanel.currentResolvedPalette || ({});
        const value = palette[role];
        return value === undefined || value === null ? "" : String(value);
    }

    function buildProfileOptions() {
        // Dependencias explícitas: cualquier cambio en rices refresca la lista.
        const revision = ThemeStyle.profileRevision;
        const customs = ThemeStyle.customProfiles || [];
        const list = StyleProfiles.profiles() || [];
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (!item || !item.id)
                continue;
            const custom = ThemeStyle.isCustomProfile(item.id)
                || customs.indexOf(item.id) !== -1;
            const overridden = !custom && ThemeStyle.hasProfileOverride(item.id);
            const prefix = item.kanji ? String(item.kanji) + " " : "";
            out.push({
                key: String(item.id),
                label: prefix + String(item.name || item.id)
                    + (custom ? " · rice" : (overridden ? " · modificado" : ""))
            });
        }
        if (revision < 0)
            return [];
        return out;
    }

    function buildRecoreAccents() {
        const raw = StyleProfiles.RECORE_ACCENTS;
        if (!raw)
            return [];
        const entries = [];
        if (Array.isArray(raw)) {
            for (let i = 0; i < raw.length; ++i) {
                const item = raw[i];
                if (typeof item === "string") {
                    entries.push({ name: item, hex: item });
                } else if (item && typeof item === "object") {
                    const hex = item.hex || item.color || item.value || item.accent || "";
                    const name = item.name || item.label || item.id || hex;
                    if (String(hex).length > 0)
                        entries.push({ name: String(name), hex: String(hex) });
                }
            }
        } else if (typeof raw === "object") {
            const keys = Object.keys(raw);
            for (let j = 0; j < keys.length; ++j) {
                const value = raw[keys[j]];
                if (typeof value === "string") {
                    entries.push({ name: keys[j], hex: value });
                } else if (value && typeof value === "object") {
                    const hex = value.hex || value.color || value.value || "";
                    if (String(hex).length > 0) {
                        entries.push({
                            name: String(value.label || value.name || keys[j]),
                            hex: String(hex)
                        });
                    }
                }
            }
        }
        return entries;
    }

    function buildSurfaceVariantOptions() {
        const keys = themeEditorPanel.surfaceVariants || [];
        const labels = {
            bg: "Fondo",
            popup: "Menú emergente",
            bar: "Barra",
            dock: "Dock",
            rail: "Raíl",
            card: "Tarjeta",
            chip: "Chip",
            pane: "Panel",
            common: "Común",
            focus: "Foco",
            primary: "Acento",
            primaryFocus: "Acento foco",
            internalbg: "Interior"
        };
        const out = [];
        for (let i = 0; i < keys.length; ++i) {
            out.push({
                key: String(keys[i]),
                label: labels[keys[i]] || String(keys[i])
            });
        }
        return out;
    }

    function fontOptionsFor(path) {
        const rev = themeEditorPanel.draftRevision;
        const current = String(themeEditorPanel.draftGet(path, "") || "");
        const out = [];
        const families = themeEditorPanel.fontFamilies;
        for (let i = 0; i < families.length; ++i)
            out.push({ key: families[i], label: families[i] });
        if (current.length > 0 && families.indexOf(current) === -1)
            out.push({ key: current, label: current });
        return out;
    }

    // ── Sincronización con ThemeStyle ───────────────────────────────────
    function syncFromTheme() {
        const id = String(ThemeStyle.profile || "kabuto");
        const profile = StyleProfiles.profile(ThemeStyle.profile || "kabuto");
        if (!profile)
            return;
        themeEditorPanel.draft = profile;
        themeEditorPanel.loadedProfile = id;
        themeEditorPanel.loadedRevision = ThemeStyle.profileRevision;
        themeEditorPanel.deleteArmed = false;
        const variants = themeEditorPanel.surfaceVariants || [];
        if (!profile.surfaces
                || variants.indexOf(themeEditorPanel.selectedVariant) === -1
                || !profile.surfaces[themeEditorPanel.selectedVariant]) {
            themeEditorPanel.selectedVariant =
                variants.indexOf(themeEditorPanel.selectedVariant) >= 0
                    ? themeEditorPanel.selectedVariant : "popup";
        }
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.notice = "";
        themeEditorPanel.saveState = "";
        themeEditorPanel.awaitingSave = false;
        themeEditorPanel.pendingSaveSuccess = "Guardado";
    }

    // El scroll vive en el Flickable del panel padre (ShellConfigPanel): al
    // cambiar de sección el contenido nuevo debe empezar arriba.
    function scrollToTop() {
        let host = themeEditorPanel.parent;
        for (let depth = 0; host && depth < 32; ++depth) {
            if (typeof host.contentY === "number"
                    && typeof host.contentHeight === "number"
                    && typeof host.height === "number") {
                host.contentY = 0;
                return true;
            }
            host = host.parent;
        }
        return false;
    }

    function beginOwnChange() {
        themeEditorPanel.applyingOwnSave = true;
        themeEditorPanel.ignoreOwnRevision = true;
        return ThemeStyle.profileRevision;
    }

    function finishOwnChange(beforeRevision, profileMaybeChanged) {
        themeEditorPanel.applyingOwnSave = false;
        themeEditorPanel.ignoreOwnRevision = false;
        const nowRevision = ThemeStyle.profileRevision;
        if (nowRevision !== beforeRevision)
            themeEditorPanel.loadedRevision = nowRevision;
        if (profileMaybeChanged)
            themeEditorPanel.loadedProfile = String(ThemeStyle.profile || "");
    }

    function saveErrorLabel(detail) {
        const clean = String(detail === undefined || detail === null
            ? "" : detail).trim();
        return clean.length > 0 ? "Error al guardar: " + clean : "Error al guardar";
    }

    function beginPendingSave(successText) {
        themeEditorPanel.awaitingSave = true;
        themeEditorPanel.pendingSaveSuccess = String(successText || "Guardado");
        themeEditorPanel.saveState = "Guardando…";
    }

    function settleImmediateSave(successText) {
        themeEditorPanel.awaitingSave = false;
        themeEditorPanel.pendingSaveSuccess = "Guardado";
        themeEditorPanel.saveState = String(successText || "Guardado");
    }

    function handleRicesSaveResult(ok, error) {
        if (!themeEditorPanel.awaitingSave)
            return;
        if (ok) {
            // Si quedó otro payload en cola, seguimos guardando; el siguiente
            // onSaveRevisionChanged confirmará el éxito definitivo.
            if (ThemeStyle.ricesSaving) {
                themeEditorPanel.saveState = "Guardando…";
                return;
            }
            const successText = themeEditorPanel.pendingSaveSuccess.length > 0
                ? themeEditorPanel.pendingSaveSuccess : "Guardado";
            themeEditorPanel.awaitingSave = false;
            themeEditorPanel.pendingSaveSuccess = "Guardado";
            themeEditorPanel.saveState = successText;
            return;
        }
        // El error se muestra aunque ThemeStyle reintente en segundo plano; si
        // el reintento termina bien, el siguiente aviso lo cambia a Guardado.
        themeEditorPanel.saveState = themeEditorPanel.saveErrorLabel(error);
    }

    function ensureEditable() {
        if (!themeEditorPanel.draft)
            themeEditorPanel.syncFromTheme();
        if (!themeEditorPanel.draft)
            return null;
        // Tanto un rice como un perfil integrado se editan directamente: los
        // integrados guardan un override con su mismo id, sin copiarse a rice.
        return themeEditorPanel.draft;
    }

    function persistDraft() {
        if (!themeEditorPanel.draft)
            return false;
        const before = themeEditorPanel.beginOwnChange();
        const custom = ThemeStyle.isCustomProfile(themeEditorPanel.draft.id);
        const ok = custom
            ? ThemeStyle.saveRice(themeEditorPanel.draft)
            : ThemeStyle.saveProfileOverride(themeEditorPanel.draft);
        themeEditorPanel.finishOwnChange(before, false);
        if (ok) {
            themeEditorPanel.loadedProfile =
                String(ThemeStyle.profile || themeEditorPanel.draft.id);
            if (ThemeStyle.ricesSaving) {
                themeEditorPanel.beginPendingSave("Guardado");
            } else {
                themeEditorPanel.settleImmediateSave("Guardado");
            }
        } else {
            themeEditorPanel.ignoreOwnRevision = false;
            themeEditorPanel.awaitingSave = false;
            themeEditorPanel.saveState =
                themeEditorPanel.saveErrorLabel("el perfil no es válido");
        }
        return ok === true;
    }

    function previewField(path, value) {
        if (!themeEditorPanel.draft)
            return;
        themeEditorPanel.setPath(themeEditorPanel.draft, path, value);
        themeEditorPanel.draftRevision += 1;
    }

    function editField(path, value) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        themeEditorPanel.setPath(editable, path, value);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function paletteModeLabel(mode) {
        const key = String(mode || "profile");
        const options = themeEditorPanel.paletteModeOptions || [];
        for (let i = 0; i < options.length; ++i) {
            if (options[i].key === key)
                return String(options[i].label);
        }
        return "Propia";
    }

    function paletteModeNote(mode) {
        const key = String(mode || "profile");
        if (key === "active")
            return "Sigue la paleta elegida en Apariencia → Paleta (con la fuente global de acento o fondo).";
        if (key === "wallpaper") {
            return Theme.wallpaperPaletteAvailable
                ? "Usa la paleta extraída del fondo de pantalla."
                : "Aún no hay paleta del fondo extraída; se usará la paleta activa.";
        }
        return "Usa los colores propios del perfil; si no define ninguno, sigue la paleta activa.";
    }

    function setPaletteMode(mode) {
        const raw = String(mode || "");
        const modes = StyleProfiles.PALETTE_MODES || [];
        let valid = false;
        if (Array.isArray(modes)) {
            for (let i = 0; i < modes.length; ++i) {
                const entry = modes[i];
                const key = entry && typeof entry === "object"
                    ? String(entry.key || "") : String(entry);
                if (key === raw) {
                    valid = true;
                    break;
                }
            }
        } else if (modes && typeof modes === "object") {
            valid = Object.prototype.hasOwnProperty.call(modes, raw);
        }
        if (!valid)
            return false;
        const normalized = typeof StyleProfiles.normalizePaletteMode === "function"
            ? StyleProfiles.normalizePaletteMode(raw, "profile")
            : raw;
        if (normalized !== raw)
            return false;
        themeEditorPanel.editField("paletteMode", normalized);
        themeEditorPanel.notice = "";
        return true;
    }

    // ── Identidad y gestión de rices ────────────────────────────────────
    function commitIdentity(field, text) {
        let value = String(text === undefined || text === null ? "" : text).trim();
        if (field === "name") {
            if (value.length === 0)
                return false;
        } else if (field === "kanji") {
            if (value.length === 0)
                return false;
            if (value.length > 2)
                value = value.slice(0, 2);
        }
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return false;
        editable[field] = value;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
        return true;
    }

    function duplicateCurrent() {
        if (!themeEditorPanel.draft)
            return;
        const baseId = String(ThemeStyle.profile || themeEditorPanel.draft.id || "kabuto");
        const baseName = String(themeEditorPanel.draft.name || Theme.profileName || "Perfil");
        const baseKanji = String(themeEditorPanel.draft.kanji || Theme.profileKanji || "兜");
        const before = themeEditorPanel.beginOwnChange();
        const newId = ThemeStyle.createRice(baseId, baseName + " Rice", baseKanji,
            "Rice personalizado basado en " + baseName);
        themeEditorPanel.finishOwnChange(before, true);
        if (!newId) {
            themeEditorPanel.ignoreOwnRevision = false;
            themeEditorPanel.awaitingSave = false;
            themeEditorPanel.saveState = "No se pudo duplicar el perfil";
            return;
        }
        themeEditorPanel.syncFromTheme();
        if (ThemeStyle.ricesSaving)
            themeEditorPanel.beginPendingSave("Copia creada");
        else
            themeEditorPanel.settleImmediateSave("Copia creada");
    }

    function requestDelete() {
        if (!themeEditorPanel.isCustomDraft || !themeEditorPanel.draft)
            return;
        if (!themeEditorPanel.deleteArmed) {
            themeEditorPanel.deleteArmed = true;
            deleteTimer.restart();
            themeEditorPanel.notice = "Pulsa otra vez para eliminar este rice.";
            return;
        }
        themeEditorPanel.deleteArmed = false;
        deleteTimer.stop();
        const id = String(themeEditorPanel.draft.id);
        const before = themeEditorPanel.beginOwnChange();
        const ok = ThemeStyle.deleteRice(id);
        themeEditorPanel.finishOwnChange(before, true);
        if (ok) {
            themeEditorPanel.syncFromTheme();
            if (ThemeStyle.ricesSaving)
                themeEditorPanel.beginPendingSave("Rice eliminado");
            else
                themeEditorPanel.settleImmediateSave("Rice eliminado");
        } else {
            themeEditorPanel.ignoreOwnRevision = false;
            themeEditorPanel.awaitingSave = false;
            themeEditorPanel.saveState = "No se pudo eliminar el rice";
        }
    }

    function resetCurrent() {
        if (!themeEditorPanel.draft)
            return;
        if (themeEditorPanel.isCustomDraft) {
            const before = themeEditorPanel.beginOwnChange();
            const ok = ThemeStyle.resetRice(String(themeEditorPanel.draft.id));
            themeEditorPanel.finishOwnChange(before, false);
            if (ok) {
                themeEditorPanel.syncFromTheme();
                if (ThemeStyle.ricesSaving)
                    themeEditorPanel.beginPendingSave("Rice restablecido");
                else
                    themeEditorPanel.settleImmediateSave("Rice restablecido");
            } else {
                themeEditorPanel.ignoreOwnRevision = false;
                themeEditorPanel.awaitingSave = false;
                themeEditorPanel.saveState = "No se pudo restablecer el rice";
            }
            return;
        }
        if (!ThemeStyle.hasProfileOverride(String(themeEditorPanel.draft.id))) {
            themeEditorPanel.notice =
                "Perfil integrado sin cambios: ya es el original de fábrica.";
            return;
        }
        const before = themeEditorPanel.beginOwnChange();
        const ok = ThemeStyle.resetProfileOverride(
            String(themeEditorPanel.draft.id));
        themeEditorPanel.finishOwnChange(before, false);
        if (ok) {
            themeEditorPanel.syncFromTheme();
            if (ThemeStyle.ricesSaving)
                themeEditorPanel.beginPendingSave("Tema restablecido al original");
            else
                themeEditorPanel.settleImmediateSave(
                    "Tema restablecido al original");
        } else {
            themeEditorPanel.ignoreOwnRevision = false;
            themeEditorPanel.awaitingSave = false;
            themeEditorPanel.saveState = "No se pudo restablecer el tema";
        }
    }

    // ── Colores ─────────────────────────────────────────────────────────
    function setColorRole(role, hex) {
        if (themeEditorPanel.draftPaletteMode !== "profile") {
            themeEditorPanel.notice =
                "Cambia la fuente de paleta a Propia para editar colores.";
            return;
        }
        const token = String(role || "").trim();
        const requested = String(hex === undefined || hex === null ? "" : hex).trim();
        if (!token || !StyleProfiles.isColorRole(token, themeEditorPanel.draft)
                || !StyleProfiles.isHexColor(requested))
            return;
        // En ReCore el acento y primary son el mismo eje: recolorear uno
        // actualiza también sus derivados (signal*, hover, link, tinta).
        if (themeEditorPanel.isRecoreProfile
                && (token === "primary" || token === "accent")) {
            themeEditorPanel.applyAccent(requested);
            return;
        }
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const updated = {};
        updated[token] = requested;
        editable.colors = Object.assign({}, editable.colors || {}, updated);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetColorRole(role) {
        const current = themeEditorPanel.draft;
        if (!current)
            return;
        const token = String(role || "").trim();
        if (!StyleProfiles.isColorRole(token, current))
            return;
        if (themeEditorPanel.isRecoreProfile
                && (token === "primary" || token === "accent")) {
            themeEditorPanel.resetAccent();
            return;
        }
        const base = themeEditorPanel.baseProfileForDraft();
        const baseColors = base && base.colors && typeof base.colors === "object"
            ? base.colors : null;
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const colors = Object.assign({}, editable.colors || {});
        if (baseColors && baseColors[token] !== undefined) {
            if (String(colors[token] || "").toLowerCase()
                    === String(baseColors[token] || "").toLowerCase())
                return;
            colors[token] = baseColors[token];
        } else if (Object.prototype.hasOwnProperty.call(colors, token)) {
            delete colors[token];
        } else {
            return;
        }
        editable.colors = Object.keys(colors).length > 0 ? colors : null;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetAllColors() {
        if (!themeEditorPanel.draft)
            return;
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const base = themeEditorPanel.baseProfileForDraft();
        const baseColors = base && base.colors && typeof base.colors === "object"
            ? base.colors : null;
        if (JSON.stringify(editable.colors || null)
                === JSON.stringify(baseColors || null)) {
            themeEditorPanel.notice = "Los colores ya son los originales.";
            return;
        }
        editable.colors = baseColors ? JSON.parse(JSON.stringify(baseColors)) : null;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function applyAccent(hex) {
        if (themeEditorPanel.draftPaletteMode !== "profile") {
            themeEditorPanel.notice =
                "Cambia la fuente de paleta a Propia para editar colores.";
            return;
        }
        const requested = String(hex === undefined || hex === null ? "" : hex).trim();
        if (!StyleProfiles.isHexColor(requested))
            return;
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        // withAccent sólo recolorea los roles de acento/derivados y conserva
        // intactas las superficies, forma, fuentes y el resto del borrador.
        const next = StyleProfiles.withAccent(editable, requested);
        if (!next)
            return;
        themeEditorPanel.draft = next;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetAccent() {
        const base = themeEditorPanel.baseProfileForDraft();
        if (!base)
            return;
        const colors = base.colors && typeof base.colors === "object"
            ? base.colors : {};
        const hex = StyleProfiles.isHexColor(colors.accent)
            ? String(colors.accent)
            : (StyleProfiles.isHexColor(colors.primary) ? String(colors.primary) : "");
        if (!hex) {
            themeEditorPanel.notice = "El perfil no declara un acento fijo.";
            return;
        }
        themeEditorPanel.applyAccent(hex);
    }

    // ── Superficies ─────────────────────────────────────────────────────
    function selectedSurface() {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.draft;
        if (!current || !current.surfaces)
            return null;
        return current.surfaces[themeEditorPanel.selectedVariant] || null;
    }

    function defaultSurfaceRecipe() {
        return {
            kind: "solid",
            opacity: 1,
            angle: 0,
            centerX: 0.5,
            centerY: 0.5,
            stops: [["surfaceContainer", 0]],
            halftone: null,
            border: { color: "outlineVariant", width: 0 },
            itemColor: "fgSurface"
        };
    }

    function ensureSurface(target) {
        if (!target)
            return null;
        if (!target.surfaces || typeof target.surfaces !== "object")
            target.surfaces = {};
        let surface = target.surfaces[themeEditorPanel.selectedVariant];
        if (!surface || typeof surface !== "object") {
            surface = themeEditorPanel.defaultSurfaceRecipe();
            target.surfaces[themeEditorPanel.selectedVariant] = surface;
        }
        if (!Array.isArray(surface.stops) || surface.stops.length === 0)
            surface.stops = [["surfaceContainer", 0]];
        if (!surface.border || typeof surface.border !== "object")
            surface.border = { color: "outlineVariant", width: 0 };
        if (surface.kind === undefined)
            surface.kind = "solid";
        if (surface.opacity === undefined)
            surface.opacity = 1;
        if (surface.angle === undefined)
            surface.angle = 0;
        if (surface.centerX === undefined)
            surface.centerX = 0.5;
        if (surface.centerY === undefined)
            surface.centerY = 0.5;
        if (surface.itemColor === undefined)
            surface.itemColor = "fgSurface";
        return surface;
    }

    function ensureHalftone(surface) {
        if (!surface)
            return null;
        if (!surface.halftone || typeof surface.halftone !== "object") {
            surface.halftone = {
                dotMin: 0,
                dotMax: 2,
                start: 0,
                end: 1,
                dotColor: "primary",
                backgroundColor: "surface"
            };
        }
        return surface.halftone;
    }

    function baseSurfaceRecipe() {
        const rev = themeEditorPanel.draftRevision;
        const base = themeEditorPanel.baseProfileForDraft();
        if (!base || !base.surfaces)
            return null;
        const variant = themeEditorPanel.selectedVariant;
        return base.surfaces[variant] || base.surfaces.common || null;
    }

    function surfaceKindValue() {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || typeof surface.kind !== "string")
            return "solid";
        return ["solid", "linear", "radial", "halftone"].indexOf(surface.kind) >= 0
            ? surface.kind : "solid";
    }

    function surfaceNumberValue(key, fallback) {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || surface[key] === undefined || surface[key] === null)
            return fallback;
        const value = Number(surface[key]);
        return isFinite(value) ? value : fallback;
    }

    function surfaceStringValue(key, fallback) {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || surface[key] === undefined || surface[key] === null)
            return fallback;
        return String(surface[key]);
    }

    function surfaceBorderNumber(key, fallback) {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || !surface.border || surface.border[key] === undefined
                || surface.border[key] === null)
            return fallback;
        const value = Number(surface.border[key]);
        return isFinite(value) ? value : fallback;
    }

    function surfaceBorderString(key, fallback) {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || !surface.border || surface.border[key] === undefined
                || surface.border[key] === null)
            return fallback;
        return String(surface.border[key]);
    }

    function baseSurfaceBorderColor() {
        const base = themeEditorPanel.baseSurfaceRecipe();
        const border = base && base.border ? base.border : null;
        return border && border.color ? String(border.color) : "";
    }

    function baseSurfaceItemColor() {
        const base = themeEditorPanel.baseSurfaceRecipe();
        return base && base.itemColor ? String(base.itemColor) : "";
    }

    function baseHalftoneColor(field) {
        const base = themeEditorPanel.baseSurfaceRecipe();
        const ht = base && base.halftone ? base.halftone : null;
        return ht && ht[field] ? String(ht[field]) : "";
    }

    function halftoneNumberValue(key, fallback) {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || !surface.halftone || surface.halftone[key] === undefined
                || surface.halftone[key] === null)
            return fallback;
        const value = Number(surface.halftone[key]);
        return isFinite(value) ? value : fallback;
    }

    function halftoneStringValue(key, fallback) {
        const surface = themeEditorPanel.selectedSurface();
        if (!surface || !surface.halftone || surface.halftone[key] === undefined
                || surface.halftone[key] === null)
            return fallback;
        return String(surface.halftone[key]);
    }

    function halftoneDotUi(key) {
        const raw = themeEditorPanel.halftoneNumberValue(key, 0);
        return Math.max(0, Math.min(100, Math.round(raw * 50)));
    }

    function halftoneUnitUi(key) {
        const raw = themeEditorPanel.halftoneNumberValue(key, 0);
        return Math.max(0, Math.min(100, Math.round(raw * 100)));
    }

    function buildStops() {
        const rev = themeEditorPanel.draftRevision;
        const surface = themeEditorPanel.selectedSurface();
        const stops = surface && Array.isArray(surface.stops) ? surface.stops : [];
        const out = [];
        for (let i = 0; i < stops.length; ++i) {
            const stop = stops[i];
            let color = "surfaceContainer";
            let position = 0;
            if (Array.isArray(stop)) {
                color = stop[0] === undefined ? color : String(stop[0]);
                position = Number(stop[1]);
            } else if (typeof stop === "string") {
                color = stop;
            } else if (stop && typeof stop === "object") {
                color = String(stop.color || color);
                position = Number(stop.position);
            }
            if (!isFinite(position))
                position = 0;
            out.push({
                index: i,
                color: color,
                position: Math.max(0, Math.min(1, position))
            });
        }
        return out;
    }

    function baseStopColorFor(index) {
        const base = themeEditorPanel.baseSurfaceRecipe();
        const stops = base && Array.isArray(base.stops) ? base.stops : [];
        if (index < 0 || index >= stops.length)
            return "";
        const stop = stops[index];
        if (Array.isArray(stop))
            return stop[0] === undefined ? "" : String(stop[0]);
        if (typeof stop === "string")
            return stop;
        if (stop && stop.color)
            return String(stop.color);
        return "";
    }

    function setSurfaceKind(kind) {
        if (["solid", "linear", "radial", "halftone"].indexOf(kind) === -1)
            return;
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        surface.kind = kind;
        if (kind === "halftone")
            themeEditorPanel.ensureHalftone(surface);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function setSurfaceField(field, value) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        surface[field] = value;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function previewSurfaceField(field, value) {
        if (!themeEditorPanel.draft)
            return;
        const surface = themeEditorPanel.ensureSurface(themeEditorPanel.draft);
        surface[field] = value;
        themeEditorPanel.draftRevision += 1;
    }

    function setSurfaceBorder(field, value) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        surface.border[field] = value;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function previewSurfaceBorder(field, value) {
        if (!themeEditorPanel.draft)
            return;
        const surface = themeEditorPanel.ensureSurface(themeEditorPanel.draft);
        surface.border[field] = value;
        themeEditorPanel.draftRevision += 1;
    }

    function resetSurfaceBorderColor() {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        const base = themeEditorPanel.baseSurfaceRecipe();
        const border = base && base.border ? base.border : null;
        surface.border.color = border && border.color
            ? String(border.color) : "outline";
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function setSurfaceItemColor(color) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        surface.itemColor = color;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetSurfaceItemColor() {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        const base = themeEditorPanel.baseSurfaceRecipe();
        surface.itemColor = base && base.itemColor
            ? String(base.itemColor) : "fgSurface";
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function setStopColor(index, color) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        if (!Array.isArray(surface.stops) || index < 0
                || index >= surface.stops.length)
            return;
        const previous = surface.stops[index];
        let position = 0;
        if (Array.isArray(previous))
            position = Number(previous[1]);
        else if (previous && typeof previous === "object")
            position = Number(previous.position);
        if (!isFinite(position))
            position = 0;
        surface.stops[index] = [String(color), position];
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetStopColor(index) {
        const baseColor = themeEditorPanel.baseStopColorFor(index);
        themeEditorPanel.setStopColor(index, baseColor.length > 0
            ? baseColor : "surfaceContainer");
    }

    function setStopPosition(index, percent) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        if (!Array.isArray(surface.stops) || index < 0
                || index >= surface.stops.length)
            return;
        const previous = surface.stops[index];
        let color = "surfaceContainer";
        if (Array.isArray(previous)) {
            color = previous[0] === undefined ? color : String(previous[0]);
        } else if (typeof previous === "string") {
            color = previous;
        } else if (previous && previous.color) {
            color = String(previous.color);
        }
        const raw = Number(percent);
        const position = isFinite(raw)
            ? Math.max(0, Math.min(1, raw / 100)) : 0;
        surface.stops[index] = [color, position];
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function addStop() {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        if (!Array.isArray(surface.stops))
            surface.stops = [];
        if (surface.stops.length >= 6)
            return;
        let lastColor = "primary";
        let lastPosition = 0;
        if (surface.stops.length > 0) {
            const last = surface.stops[surface.stops.length - 1];
            if (Array.isArray(last)) {
                lastColor = last[0] === undefined ? lastColor : String(last[0]);
                lastPosition = Number(last[1]);
            } else if (typeof last === "string") {
                lastColor = last;
            } else if (last && typeof last === "object") {
                lastColor = String(last.color || lastColor);
                lastPosition = Number(last.position);
            }
        }
        if (!isFinite(lastPosition))
            lastPosition = 0;
        let nextPosition = lastPosition >= 1
            ? 1 : Math.min(1, lastPosition + 0.25);
        if (nextPosition <= lastPosition && lastPosition < 1)
            nextPosition = 1;
        surface.stops.push([lastColor, nextPosition]);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function removeStop(index) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        if (!Array.isArray(surface.stops) || surface.stops.length <= 1)
            return;
        if (index < 0 || index >= surface.stops.length)
            return;
        surface.stops.splice(index, 1);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function setHalftoneField(field, value) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        const ht = themeEditorPanel.ensureHalftone(surface);
        ht[field] = value;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function previewHalftoneField(field, value) {
        if (!themeEditorPanel.draft)
            return;
        const surface = themeEditorPanel.ensureSurface(themeEditorPanel.draft);
        const ht = themeEditorPanel.ensureHalftone(surface);
        ht[field] = value;
        themeEditorPanel.draftRevision += 1;
    }

    function halftoneBaseValue(field) {
        const base = themeEditorPanel.baseSurfaceRecipe();
        const baseHt = base && base.halftone ? base.halftone : null;
        if (baseHt && baseHt[field] !== undefined && baseHt[field] !== null)
            return baseHt[field];
        const defaults = {
            dotMin: 0,
            dotMax: 2,
            start: 0,
            end: 1,
            dotColor: "primary",
            backgroundColor: "surface"
        };
        return defaults[field];
    }

    function resetHalftoneField(field) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        const ht = themeEditorPanel.ensureHalftone(surface);
        ht[field] = themeEditorPanel.halftoneBaseValue(field);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetSurface() {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const base = themeEditorPanel.baseSurfaceRecipe();
        if (!base)
            return;
        if (!editable.surfaces || typeof editable.surfaces !== "object")
            editable.surfaces = {};
        editable.surfaces[themeEditorPanel.selectedVariant] =
            JSON.parse(JSON.stringify(base));
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function surfaceFieldModified(field) {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.selectedSurface();
        const base = themeEditorPanel.baseSurfaceRecipe();
        if (!current || !base)
            return false;
        return JSON.stringify(current[field]) !== JSON.stringify(base[field]);
    }

    function surfaceBorderModified(field) {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.selectedSurface();
        const base = themeEditorPanel.baseSurfaceRecipe();
        if (!current || !current.border || !base || !base.border)
            return false;
        return JSON.stringify(current.border[field])
            !== JSON.stringify(base.border[field]);
    }

    function resetSurfaceField(field) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        const base = themeEditorPanel.baseSurfaceRecipe() || ({});
        const value = base[field];
        if (value === undefined)
            return;
        surface[field] = value !== null && typeof value === "object"
            ? JSON.parse(JSON.stringify(value)) : value;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function resetSurfaceBorderWidth() {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const surface = themeEditorPanel.ensureSurface(editable);
        const base = themeEditorPanel.baseSurfaceRecipe();
        const border = base && base.border ? base.border : null;
        surface.border.width = border && border.width !== undefined
            ? Number(border.width) : 0;
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    function halftoneFieldModified(field) {
        const rev = themeEditorPanel.draftRevision;
        const current = themeEditorPanel.selectedSurface();
        const currentHt = current && current.halftone ? current.halftone : null;
        if (!currentHt)
            return false;
        const original = themeEditorPanel.halftoneBaseValue(field);
        return JSON.stringify(currentHt[field]) !== JSON.stringify(original);
    }

    function resetShadowColor() {
        const base = themeEditorPanel.baseDraftValue("shadows.color", "");
        if (String(base) !== "")
            themeEditorPanel.editField("shadows.color", String(base));
    }

    function resetMediaTintColor() {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        const base = themeEditorPanel.baseProfileForDraft();
        if (!base)
            return;
        if (!editable.media || typeof editable.media !== "object")
            editable.media = {};
        const value = base.media && base.media.tintColor !== undefined
            ? base.media.tintColor : null;
        editable.media.tintColor = value === null ? null : String(value);
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
    }

    // Las esquinas de pantalla las pinta ScreenCorners.qml desde el ajuste
    // global ThemeStyle.screenCorners: el control del editor escribe ahí
    // (fuente efectiva) y mantiene sincronizado el campo del perfil/rice
    // para no perder compatibilidad con el modelo y los overrides.
    function setScreenCorners(value) {
        const wanted = value === true;
        ThemeStyle.setScreenCorners(wanted);
        if (themeEditorPanel.draftBool("screenCorners", false) !== wanted)
            themeEditorPanel.editField("screenCorners", wanted);
    }

    function resetScreenCorners() {
        const base = themeEditorPanel.baseDraftValue("screenCorners", false) === true;
        themeEditorPanel.resetField("screenCorners");
        ThemeStyle.setScreenCorners(base);
    }

    function isScreenCornersModified() {
        const rev = themeEditorPanel.draftRevision;
        const base = themeEditorPanel.baseDraftValue("screenCorners", false) === true;
        return themeEditorPanel.isFieldModified("screenCorners")
            || ThemeStyle.screenCorners !== base;
    }

    function setCorners(key) {
        const editable = themeEditorPanel.ensureEditable();
        if (!editable)
            return;
        editable.corners = key === "cut" ? "cut" : "round";
        if (editable.corners === "cut") {
            editable.roundness = 0;
            editable.screenCorners = false;
            if (!editable.chamfer || Number(editable.chamfer) <= 0)
                editable.chamfer = 8;
        } else {
            editable.chamfer = 0;
            if (!(Number(editable.roundness) > 0))
                editable.roundness = 16;
        }
        themeEditorPanel.draftRevision += 1;
        themeEditorPanel.persistDraft();
        if (editable.corners === "cut")
            ThemeStyle.setScreenCorners(false);
    }

    Timer {
        id: deleteTimer
        interval: 4000
        repeat: false
        onTriggered: themeEditorPanel.deleteArmed = false
    }

    Component.onCompleted: themeEditorPanel.syncFromTheme()

    Connections {
        target: ThemeStyle

        function onProfileChanged() {
            if (themeEditorPanel.applyingOwnSave)
                return;
            if (String(ThemeStyle.profile) !== themeEditorPanel.loadedProfile)
                themeEditorPanel.syncFromTheme();
        }

        function onProfileRevisionChanged() {
            if (themeEditorPanel.applyingOwnSave)
                return;
            if (themeEditorPanel.ignoreOwnRevision) {
                themeEditorPanel.ignoreOwnRevision = false;
                themeEditorPanel.loadedRevision = ThemeStyle.profileRevision;
                if (String(ThemeStyle.profile) !== themeEditorPanel.loadedProfile)
                    themeEditorPanel.syncFromTheme();
                return;
            }
            if (String(ThemeStyle.profile) !== themeEditorPanel.loadedProfile
                    || ThemeStyle.profileRevision !== themeEditorPanel.loadedRevision)
                themeEditorPanel.syncFromTheme();
        }

        function onSaveRevisionChanged() {
            if (ThemeStyle.lastSaveTarget === "rices") {
                themeEditorPanel.handleRicesSaveResult(
                    ThemeStyle.lastRicesSaveOk,
                    ThemeStyle.lastRicesSaveError);
                return;
            }
            if (ThemeStyle.lastSaveTarget === "style"
                    && !ThemeStyle.lastStyleSaveOk) {
                themeEditorPanel.saveState = themeEditorPanel.saveErrorLabel(
                    ThemeStyle.lastStyleSaveError);
            }
        }
    }

    // ── Cabecera compacta: perfil, estado y acciones ────────────────────
    SectionTitle {
        text: "Editor de temas y rices"
    }

    SelectRow {
        label: "Perfil o rice"
        options: themeEditorPanel.profileOptions
        value: String(ThemeStyle.profile || "")
        compact: true
        onPicked: (key) => ThemeStyle.setProfile(key)
    }

    HintText {
        text: themeEditorPanel.profileStateLabel
    }

    HintText {
        text: "Iconos activos: " + themeEditorPanel.iconStyleLabel
    }

    HintText {
        visible: StyleProfiles.usesTexture(ThemeStyle.profile)
        text: "La imagen, GIF, vídeo o enlace de la textura se elige en Apariencia → Estilo visual."
    }

    HintText {
        visible: themeEditorPanel.isCustomDraft || themeEditorPanel.hasDraftOverride
        text: "Se guarda en rices.json"
    }

    Flow {
        Layout.fillWidth: true
        Layout.preferredHeight: childrenRect.height
        spacing: 6

        PillButton {
            label: themeEditorPanel.isCustomDraft
                ? "Guardar copia" : "Duplicar como rice"
            icon: "copy"
            primary: true
            onActivated: themeEditorPanel.duplicateCurrent()
        }

        PillButton {
            visible: themeEditorPanel.isCustomDraft
            label: themeEditorPanel.deleteArmed
                ? "Confirmar borrado" : "Eliminar rice"
            icon: "trash"
            onActivated: themeEditorPanel.requestDelete()
        }

        PillButton {
            label: "Restablecer perfil"
            icon: "refresh"
            onActivated: themeEditorPanel.resetCurrent()
        }
    }

    HintText {
        visible: themeEditorPanel.notice.length > 0
        text: themeEditorPanel.notice
    }

    HintText {
        visible: themeEditorPanel.saveState.length > 0
        text: themeEditorPanel.saveState
    }

    // Navegación interna del editor: una sección visible cada vez.
    SegmentedChoice {
        Layout.fillWidth: true
        compact: true
        options: themeEditorPanel.editorSectionOptions
        value: themeEditorPanel.editorSection
        onPicked: (key) => themeEditorPanel.editorSection = key
    }

    // ── Sección: Perfil ─────────────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: themeEditorPanel.editorSection === "perfil"

        SectionTitle {
            text: "Perfil"
        }

        StyledSurface {
            id: profilePreview

            Layout.fillWidth: true
            Layout.preferredHeight: themeEditorPanel.touchUi ? 66 : 54
            radius: Theme.radiusSmall
            variant: "primary"
            showBorder: false

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                Text {
                    text: themeEditorPanel.draftStr("kanji", "")
                    color: Theme.surfaceItemColor("primary")
                    font.family: Theme.fontJP
                    font.pixelSize: themeEditorPanel.touchUi ? 20 : 18
                    font.weight: Font.DemiBold
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: themeEditorPanel.draftStr("name", "")
                        color: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: themeEditorPanel.touchUi ? 14 : 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: themeEditorPanel.profileKindLabel
                        color: Theme.surfaceItemColor("primary")
                        font.family: Theme.fontUI
                        font.pixelSize: themeEditorPanel.touchUi ? 11 : 10
                        elide: Text.ElideRight
                    }
                }

            }
        }

        HintText {
            text: "Paleta: " + themeEditorPanel.paletteModeLabel(
                themeEditorPanel.draftPaletteMode)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            EditorTextField {
                Layout.fillWidth: true
                label: "Nombre"
                fieldValue: themeEditorPanel.draftStr("name", "")
                placeholder: "Nombre del tema o rice"
                rejectEmpty: true
                watchRevision: themeEditorPanel.draftRevision
                watchProfile: themeEditorPanel.loadedProfile
                onCommitted: (text) => themeEditorPanel.commitIdentity("name", text)
            }

            ResetButton {
                fieldLabel: "nombre"
                visible: themeEditorPanel.isFieldModified("name")
                onActivated: themeEditorPanel.resetField("name")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            EditorTextField {
                Layout.fillWidth: true
                label: "Kanji"
                fieldValue: themeEditorPanel.draftStr("kanji", "")
                placeholder: "1 o 2 caracteres"
                maxLength: 2
                rejectEmpty: true
                watchRevision: themeEditorPanel.draftRevision
                watchProfile: themeEditorPanel.loadedProfile
                onCommitted: (text) => themeEditorPanel.commitIdentity("kanji", text)
            }

            ResetButton {
                fieldLabel: "kanji"
                visible: themeEditorPanel.isFieldModified("kanji")
                onActivated: themeEditorPanel.resetField("kanji")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            EditorTextField {
                Layout.fillWidth: true
                label: "Descripción"
                fieldValue: themeEditorPanel.draftStr("description", "")
                placeholder: "Descripción breve del estilo"
                watchRevision: themeEditorPanel.draftRevision
                watchProfile: themeEditorPanel.loadedProfile
                onCommitted: (text) => themeEditorPanel.commitIdentity("description", text)
            }

            ResetButton {
                fieldLabel: "descripción"
                visible: themeEditorPanel.isFieldModified("description")
                onActivated: themeEditorPanel.resetField("description")
            }
        }
    }

    // ── Sección: Colores ────────────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: themeEditorPanel.editorSection === "colores"

        SectionTitle {
            text: "Colores"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.preferredWidth: themeEditorPanel.touchUi ? 124 : 106
                text: "Fuente de paleta"
                color: Theme.text
                font.family: Theme.fontUI
                font.pixelSize: themeEditorPanel.touchUi ? 13 : 11
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            SegmentedChoice {
                Layout.fillWidth: true
                compact: true
                options: themeEditorPanel.paletteModeOptions
                value: themeEditorPanel.draftPaletteMode
                onPicked: (key) => themeEditorPanel.setPaletteMode(key)
            }

            ResetButton {
                fieldLabel: "fuente de paleta"
                visible: themeEditorPanel.isFieldModified("paletteMode")
                onActivated: themeEditorPanel.resetField("paletteMode")
            }
        }

        HintText {
            text: themeEditorPanel.paletteModeNote(
                themeEditorPanel.draftPaletteMode)
        }

        HintText {
            visible: !themeEditorPanel.draftUsesOwnColors
            text: "Con la paleta activa o del fondo se usan esos colores. Cambia a Propia para editar los colores del perfil."
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            enabled: themeEditorPanel.draftUsesOwnColors
            opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5

            PillButton {
                label: "Restablecer colores"
                icon: "refresh"
                onActivated: themeEditorPanel.resetAllColors()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: themeEditorPanel.isRecoreProfile
            enabled: themeEditorPanel.draftUsesOwnColors
            opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5

            SubTitle {
                text: "Acentos ReCore"
            }

            Flow {
                Layout.fillWidth: true
                Layout.preferredHeight: childrenRect.height
                spacing: 6
                visible: themeEditorPanel.recoreAccents.length > 0

                Repeater {
                    model: themeEditorPanel.recoreAccents

                    delegate: Item {
                        id: accentSwatch

                        required property var modelData

                        width: themeEditorPanel.touchUi ? 38 : 30
                        height: width

                        Rectangle {
                            anchors.centerIn: parent
                            width: themeEditorPanel.touchUi ? 30 : 24
                            height: width
                            radius: width / 2
                            color: accentSwatch.modelData.hex
                            border.width: 1
                            border.color: Theme.m3OutlineVariant
                        }

                        HoverHandler {
                            enabled: !HandheldMode.enabled
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: themeEditorPanel.applyAccent(
                                accentSwatch.modelData.hex)
                        }

                        Accessible.role: Accessible.Button
                        Accessible.name: String(accentSwatch.modelData.name || "")
                    }
                }
            }

            HintText {
                visible: themeEditorPanel.recoreAccents.length === 0
                text: "Sin acentos predefinidos para este perfil."
            }

            ThemeColorField {
                Layout.fillWidth: true
                label: "Acento ReCore"
                value: themeEditorPanel.currentColorFor("accent")
                fallback: themeEditorPanel.baseColorFor("accent")
                compact: !themeEditorPanel.touchUi
                onEdited: (hex) => themeEditorPanel.applyAccent(hex)
                onResetRequested: themeEditorPanel.resetAccent()
            }
        }

        SubTitle {
            text: "Colores Material 3"
        }

        GridLayout {
            Layout.fillWidth: true
            columns: themeEditorPanel.touchUi ? 1 : 2
            columnSpacing: 8
            rowSpacing: 6
            enabled: themeEditorPanel.draftUsesOwnColors
            opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5

            Repeater {
                model: themeEditorPanel.m3TokenList

                delegate: ThemeColorField {
                    required property var modelData

                    Layout.fillWidth: true
                    label: String(modelData)
                    value: themeEditorPanel.currentColorFor(String(modelData))
                    fallback: themeEditorPanel.baseColorFor(String(modelData))
                    labelWidth: themeEditorPanel.touchUi ? 138 : 118
                    compact: !themeEditorPanel.touchUi
                    onEdited: (hex) => themeEditorPanel.setColorRole(
                        String(modelData), hex)
                    onResetRequested: themeEditorPanel.resetColorRole(
                        String(modelData))
                }
            }
        }

        StyledSurface {
            Layout.fillWidth: true
            implicitHeight: themeEditorPanel.touchUi ? 40 : 30
            radius: height / 2
            variant: extraColorsHover.hovered ? "focus" : "chip"
            showBorder: false
            enabled: themeEditorPanel.draftUsesOwnColors
            opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Más colores" + " ("
                        + themeEditorPanel.extraColorKeys.length + ")"
                    color: Theme.text
                    font.family: Theme.fontUI
                    font.pixelSize: themeEditorPanel.touchUi ? 12 : 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                LineIcon {
                    name: themeEditorPanel.extraColorsExpanded
                        ? "chevron-up" : "chevron-down"
                    size: themeEditorPanel.touchUi ? 17 : 15
                    color: Theme.iconTintMuted
                }
            }

            HoverHandler {
                id: extraColorsHover
                enabled: !HandheldMode.enabled
                cursorShape: Qt.PointingHandCursor
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: themeEditorPanel.extraColorsExpanded =
                    !themeEditorPanel.extraColorsExpanded
            }
        }

        ExpandableBlock {
            Layout.fillWidth: true
            expanded: themeEditorPanel.extraColorsExpanded
            enabled: themeEditorPanel.draftUsesOwnColors
            opacity: themeEditorPanel.draftUsesOwnColors ? 1 : 0.5

            Column {
                width: parent.width
                spacing: 6

                Text {
                    width: parent.width
                    text: "Roles adicionales de la paleta del perfil."
                    color: Theme.textDim
                    font.family: Theme.fontUI
                    font.pixelSize: themeEditorPanel.touchUi ? 11 : 10
                    wrapMode: Text.WordWrap
                }

                GridLayout {
                    width: parent.width
                    columns: themeEditorPanel.touchUi ? 1 : 2
                    columnSpacing: 8
                    rowSpacing: 6

                    Repeater {
                        model: themeEditorPanel.extraColorKeys

                        delegate: ThemeColorField {
                            required property var modelData

                            Layout.fillWidth: true
                            label: String(modelData)
                            value: themeEditorPanel.currentColorFor(String(modelData))
                            fallback: themeEditorPanel.baseColorFor(String(modelData))
                            labelWidth: themeEditorPanel.touchUi ? 138 : 118
                            compact: !themeEditorPanel.touchUi
                            onEdited: (hex) => themeEditorPanel.setColorRole(
                                String(modelData), hex)
                            onResetRequested: themeEditorPanel.resetColorRole(
                                String(modelData))
                        }
                    }
                }
            }
        }
    }

    // ── Sección: Superficies ────────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: themeEditorPanel.editorSection === "superficies"

        SectionTitle {
            text: "Superficies"
        }

        SelectRow {
            label: "Variante"
            options: themeEditorPanel.surfaceVariantOptions
            value: themeEditorPanel.selectedVariant
            compact: true
            onPicked: (key) => themeEditorPanel.selectedVariant = key
        }

        StyledSurface {
            id: surfacePreview

            Layout.fillWidth: true
            Layout.preferredHeight: themeEditorPanel.touchUi ? 92 : 72
            variant: themeEditorPanel.selectedVariant
            radius: -1
            showBorder: true

            Text {
                anchors.centerIn: parent
                width: parent.width - 20
                horizontalAlignment: Text.AlignHCenter
                text: themeEditorPanel.selectedVariant + " · "
                    + themeEditorPanel.draftStr("name", "")
                color: surfacePreview.itemColor
                font.family: Theme.fontUI
                font.pixelSize: themeEditorPanel.touchUi ? 12 : 11
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }

        SegmentedChoice {
            Layout.fillWidth: true
            compact: true
            options: themeEditorPanel.surfaceKindOptions
            value: themeEditorPanel.surfaceKind
            onPicked: (key) => themeEditorPanel.setSurfaceKind(key)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            SettingSlider {
                Layout.fillWidth: true
                label: "Opacidad"
                labelWidth: 104
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.round(
                    themeEditorPanel.surfaceNumberValue("opacity", 1) * 100)
                onMoved: (value) => themeEditorPanel.previewSurfaceField(
                    "opacity", value / 100)
                onCommitted: (value) => themeEditorPanel.setSurfaceField(
                    "opacity", value / 100)
                onCanceled: (value) => themeEditorPanel.previewSurfaceField(
                    "opacity", value / 100)
            }

            ResetButton {
                fieldLabel: "opacidad"
                visible: themeEditorPanel.surfaceFieldModified("opacity")
                onActivated: themeEditorPanel.resetSurfaceField("opacity")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            SettingSlider {
                Layout.fillWidth: true
                label: "Borde"
                labelWidth: 104
                from: 0
                to: 4
                step: 1
                suffix: " px"
                value: Math.round(
                    themeEditorPanel.surfaceBorderNumber("width", 0))
                onMoved: (value) => themeEditorPanel.previewSurfaceBorder(
                    "width", value)
                onCommitted: (value) => themeEditorPanel.setSurfaceBorder(
                    "width", value)
                onCanceled: (value) => themeEditorPanel.previewSurfaceBorder(
                    "width", value)
            }

            ResetButton {
                fieldLabel: "borde"
                visible: themeEditorPanel.surfaceBorderModified("width")
                onActivated: themeEditorPanel.resetSurfaceBorderWidth()
            }
        }

        ThemeColorField {
            Layout.fillWidth: true
            label: "Color de borde"
            value: themeEditorPanel.surfaceBorderString("color", "outline")
            fallback: themeEditorPanel.baseSurfaceBorderColor()
            allowRole: true
            onEdited: (hex) => themeEditorPanel.setSurfaceBorder("color", hex)
            onResetRequested: themeEditorPanel.resetSurfaceBorderColor()
        }

        ThemeColorField {
            Layout.fillWidth: true
            label: "Tinta"
            value: themeEditorPanel.surfaceStringValue("itemColor", "fgSurface")
            fallback: themeEditorPanel.baseSurfaceItemColor()
            allowRole: true
            onEdited: (hex) => themeEditorPanel.setSurfaceItemColor(hex)
            onResetRequested: themeEditorPanel.resetSurfaceItemColor()
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: themeEditorPanel.surfaceKind === "linear"

            SettingSlider {
                Layout.fillWidth: true
                label: "Ángulo"
                labelWidth: 104
                from: 0
                to: 360
                step: 1
                suffix: "°"
                value: Math.round(
                    themeEditorPanel.surfaceNumberValue("angle", 0))
                onMoved: (value) => themeEditorPanel.previewSurfaceField(
                    "angle", value)
                onCommitted: (value) => themeEditorPanel.setSurfaceField(
                    "angle", value)
                onCanceled: (value) => themeEditorPanel.previewSurfaceField(
                    "angle", value)
            }

            ResetButton {
                fieldLabel: "ángulo"
                visible: themeEditorPanel.surfaceFieldModified("angle")
                onActivated: themeEditorPanel.resetSurfaceField("angle")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: themeEditorPanel.surfaceKind === "radial"

            SettingSlider {
                Layout.fillWidth: true
                label: "Centro X"
                labelWidth: 104
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.max(0, Math.min(100, Math.round(
                    themeEditorPanel.surfaceNumberValue("centerX", 0.5) * 100)))
                onMoved: (value) => themeEditorPanel.previewSurfaceField(
                    "centerX", value / 100)
                onCommitted: (value) => themeEditorPanel.setSurfaceField(
                    "centerX", value / 100)
                onCanceled: (value) => themeEditorPanel.previewSurfaceField(
                    "centerX", value / 100)
            }

            ResetButton {
                fieldLabel: "centro X"
                visible: themeEditorPanel.surfaceFieldModified("centerX")
                onActivated: themeEditorPanel.resetSurfaceField("centerX")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: themeEditorPanel.surfaceKind === "radial"

            SettingSlider {
                Layout.fillWidth: true
                label: "Centro Y"
                labelWidth: 104
                from: 0
                to: 100
                step: 1
                suffix: " %"
                value: Math.max(0, Math.min(100, Math.round(
                    themeEditorPanel.surfaceNumberValue("centerY", 0.5) * 100)))
                onMoved: (value) => themeEditorPanel.previewSurfaceField(
                    "centerY", value / 100)
                onCommitted: (value) => themeEditorPanel.setSurfaceField(
                    "centerY", value / 100)
                onCanceled: (value) => themeEditorPanel.previewSurfaceField(
                    "centerY", value / 100)
            }

            ResetButton {
                fieldLabel: "centro Y"
                visible: themeEditorPanel.surfaceFieldModified("centerY")
                onActivated: themeEditorPanel.resetSurfaceField("centerY")
            }
        }

        SubTitle {
            text: themeEditorPanel.surfaceKind === "solid"
                ? "Color de la superficie" : "Paradas"
        }

        Repeater {
            model: themeEditorPanel.currentStops

            delegate: ColumnLayout {
                id: stopRow

                required property var modelData

                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    ThemeColorField {
                        Layout.fillWidth: true
                        label: themeEditorPanel.surfaceKind === "solid"
                            ? "Color" : "Parada " + (stopRow.modelData.index + 1)
                        value: String(stopRow.modelData.color)
                        fallback: themeEditorPanel.baseStopColorFor(
                            stopRow.modelData.index)
                        allowRole: true
                        compact: !themeEditorPanel.touchUi
                        onEdited: (hex) => themeEditorPanel.setStopColor(
                            stopRow.modelData.index, hex)
                        onResetRequested: themeEditorPanel.resetStopColor(
                            stopRow.modelData.index)
                    }

                    Item {
                        visible: themeEditorPanel.surfaceKind !== "solid"
                            && themeEditorPanel.currentStops.length > 1
                        implicitWidth: themeEditorPanel.touchUi ? 36 : 28
                        implicitHeight: implicitWidth

                        StyledSurface {
                            anchors.fill: parent
                            radius: 8
                            variant: removeStopHover.hovered ? "focus" : "chip"
                            showBorder: false
                        }

                        LineIcon {
                            anchors.centerIn: parent
                            name: "minus"
                            size: 14
                            color: Theme.iconTintMuted
                        }

                        HoverHandler {
                            id: removeStopHover
                            enabled: !HandheldMode.enabled
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: themeEditorPanel.removeStop(
                                stopRow.modelData.index)
                        }

                        Accessible.role: Accessible.Button
                        Accessible.name: "Quitar parada"
                    }
                }

                SettingSlider {
                    Layout.fillWidth: true
                    visible: themeEditorPanel.surfaceKind !== "solid"
                    compact: true
                    label: "Posición"
                    labelWidth: 64
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: Math.round(stopRow.modelData.position * 100)
                    onCommitted: (value) => themeEditorPanel.setStopPosition(
                        stopRow.modelData.index, value)
                }
            }
        }

        PillButton {
            Layout.alignment: Qt.AlignLeft
            visible: themeEditorPanel.surfaceKind !== "solid"
                && themeEditorPanel.currentStops.length < 6
            label: "Añadir parada"
            icon: "plus"
            onActivated: themeEditorPanel.addStop()
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: themeEditorPanel.surfaceKind === "halftone"

            HintText {
                text: "Trama: el radio de punto va de 0 a 100 % (100 % equivale a 2 px); inicio y fin marcan el recorrido del degradado."
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Punto mínimo"
                    labelWidth: 116
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: themeEditorPanel.halftoneDotUi("dotMin")
                    onMoved: (value) => themeEditorPanel.previewHalftoneField(
                        "dotMin", value / 50)
                    onCommitted: (value) => themeEditorPanel.setHalftoneField(
                        "dotMin", value / 50)
                    onCanceled: (value) => themeEditorPanel.previewHalftoneField(
                        "dotMin", value / 50)
                }

                ResetButton {
                    fieldLabel: "punto mínimo"
                    visible: themeEditorPanel.halftoneFieldModified("dotMin")
                    onActivated: themeEditorPanel.resetHalftoneField("dotMin")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Punto máximo"
                    labelWidth: 116
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: themeEditorPanel.halftoneDotUi("dotMax")
                    onMoved: (value) => themeEditorPanel.previewHalftoneField(
                        "dotMax", value / 50)
                    onCommitted: (value) => themeEditorPanel.setHalftoneField(
                        "dotMax", value / 50)
                    onCanceled: (value) => themeEditorPanel.previewHalftoneField(
                        "dotMax", value / 50)
                }

                ResetButton {
                    fieldLabel: "punto máximo"
                    visible: themeEditorPanel.halftoneFieldModified("dotMax")
                    onActivated: themeEditorPanel.resetHalftoneField("dotMax")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Inicio"
                    labelWidth: 116
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: themeEditorPanel.halftoneUnitUi("start")
                    onMoved: (value) => themeEditorPanel.previewHalftoneField(
                        "start", value / 100)
                    onCommitted: (value) => themeEditorPanel.setHalftoneField(
                        "start", value / 100)
                    onCanceled: (value) => themeEditorPanel.previewHalftoneField(
                        "start", value / 100)
                }

                ResetButton {
                    fieldLabel: "inicio"
                    visible: themeEditorPanel.halftoneFieldModified("start")
                    onActivated: themeEditorPanel.resetHalftoneField("start")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Fin"
                    labelWidth: 116
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: themeEditorPanel.halftoneUnitUi("end")
                    onMoved: (value) => themeEditorPanel.previewHalftoneField(
                        "end", value / 100)
                    onCommitted: (value) => themeEditorPanel.setHalftoneField(
                        "end", value / 100)
                    onCanceled: (value) => themeEditorPanel.previewHalftoneField(
                        "end", value / 100)
                }

                ResetButton {
                    fieldLabel: "fin"
                    visible: themeEditorPanel.halftoneFieldModified("end")
                    onActivated: themeEditorPanel.resetHalftoneField("end")
                }
            }

            ThemeColorField {
                Layout.fillWidth: true
                label: "Color del punto"
                value: themeEditorPanel.halftoneStringValue(
                    "dotColor", "primary")
                fallback: themeEditorPanel.baseHalftoneColor("dotColor")
                allowRole: true
                onEdited: (hex) => themeEditorPanel.setHalftoneField(
                    "dotColor", hex)
                onResetRequested: themeEditorPanel.resetHalftoneField(
                    "dotColor")
            }

            ThemeColorField {
                Layout.fillWidth: true
                label: "Fondo de trama"
                value: themeEditorPanel.halftoneStringValue(
                    "backgroundColor", "surface")
                fallback: themeEditorPanel.baseHalftoneColor("backgroundColor")
                allowRole: true
                onEdited: (hex) => themeEditorPanel.setHalftoneField(
                    "backgroundColor", hex)
                onResetRequested: themeEditorPanel.resetHalftoneField(
                    "backgroundColor")
            }
        }

        PillButton {
            Layout.alignment: Qt.AlignLeft
            label: "Restablecer superficie"
            icon: "refresh"
            onActivated: themeEditorPanel.resetSurface()
        }
    }

    // ── Sección: Estilo (forma, sombras, tipografía e iconos) ──────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: themeEditorPanel.editorSection === "estilo"

        SectionTitle {
            text: "Estilo"
        }

        SegmentedChoice {
            Layout.fillWidth: true
            compact: true
            options: themeEditorPanel.styleSectionOptions
            value: themeEditorPanel.styleSection
            onPicked: (key) => themeEditorPanel.styleSection = key
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.styleSection === "forma"

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Redondeo"
                    labelWidth: 116
                    from: 0
                    to: 32
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt("roundness", 16)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "roundness", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "roundness", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "roundness", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "redondeo"
                    visible: themeEditorPanel.isFieldModified("roundness")
                    onActivated: themeEditorPanel.resetField("roundness")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SegmentedChoice {
                    Layout.fillWidth: true
                    compact: true
                    options: themeEditorPanel.cornerOptions
                    value: themeEditorPanel.draftStr("corners", "round")
                    onPicked: (key) => themeEditorPanel.setCorners(key)
                }

                ResetButton {
                    fieldLabel: "esquinas"
                    visible: themeEditorPanel.isAnyPathModified(
                        ["roundness", "corners", "chamfer", "screenCorners"])
                    onActivated: themeEditorPanel.resetPaths(
                        ["roundness", "corners", "chamfer", "screenCorners"])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Chaflán"
                    labelWidth: 116
                    available: themeEditorPanel.draftStr("corners", "round")
                        === "cut"
                    from: 0
                    to: 32
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt("chamfer", 0)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "chamfer", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "chamfer", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "chamfer", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "chaflán"
                    visible: themeEditorPanel.isFieldModified("chamfer")
                    onActivated: themeEditorPanel.resetField("chamfer")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSwitch {
                    Layout.fillWidth: true
                    label: "Esquinas de pantalla"
                    note: "Cuñas redondeadas en las esquinas del monitor (ajuste global de Apariencia → Forma)."
                    available: themeEditorPanel.draftStr("corners", "round")
                        !== "cut"
                        && themeEditorPanel.draftInt("roundness", 16) > 0
                    value: ThemeStyle.screenCorners
                    onToggled: themeEditorPanel.setScreenCorners(
                        !ThemeStyle.screenCorners)
                }

                ResetButton {
                    fieldLabel: "esquinas de pantalla"
                    visible: themeEditorPanel.isScreenCornersModified()
                    onActivated: themeEditorPanel.resetScreenCorners()
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.styleSection === "sombras"

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Opacidad"
                    labelWidth: 116
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: Math.round(
                        themeEditorPanel.draftNum("shadows.opacity", 0.3) * 100)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "shadows.opacity", value / 100)
                    onCommitted: (value) => themeEditorPanel.editField(
                        "shadows.opacity", value / 100)
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "shadows.opacity", value / 100)
                }

                ResetButton {
                    fieldLabel: "opacidad de sombra"
                    visible: themeEditorPanel.isFieldModified(
                        "shadows.opacity")
                    onActivated: themeEditorPanel.resetField(
                        "shadows.opacity")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Difuminado"
                    labelWidth: 116
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: Math.round(
                        themeEditorPanel.draftNum("shadows.blur", 0.45) * 100)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "shadows.blur", value / 100)
                    onCommitted: (value) => themeEditorPanel.editField(
                        "shadows.blur", value / 100)
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "shadows.blur", value / 100)
                }

                ResetButton {
                    fieldLabel: "difuminado"
                    visible: themeEditorPanel.isFieldModified("shadows.blur")
                    onActivated: themeEditorPanel.resetField("shadows.blur")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Desplazamiento X"
                    labelWidth: 116
                    from: -12
                    to: 12
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt("shadows.offsetX", 0)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "shadows.offsetX", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "shadows.offsetX", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "shadows.offsetX", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "desplazamiento X"
                    visible: themeEditorPanel.isFieldModified(
                        "shadows.offsetX")
                    onActivated: themeEditorPanel.resetField(
                        "shadows.offsetX")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Desplazamiento Y"
                    labelWidth: 116
                    from: -12
                    to: 12
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt("shadows.offsetY", 2)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "shadows.offsetY", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "shadows.offsetY", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "shadows.offsetY", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "desplazamiento Y"
                    visible: themeEditorPanel.isFieldModified(
                        "shadows.offsetY")
                    onActivated: themeEditorPanel.resetField(
                        "shadows.offsetY")
                }
            }

            ThemeColorField {
                Layout.fillWidth: true
                label: "Color de sombra"
                value: themeEditorPanel.draftStr("shadows.color", "")
                fallback: themeEditorPanel.baseDraftValue("shadows.color", "")
                onEdited: (hex) => themeEditorPanel.editField(
                    "shadows.color", hex)
                onResetRequested: themeEditorPanel.resetShadowColor()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.styleSection === "tipografia"

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SelectRow {
                    label: "Familia UI"
                    options: themeEditorPanel.fontOptionsFor("fonts.family")
                    value: themeEditorPanel.draftStr("fonts.family",
                        "Noto Sans Display")
                    compact: true
                    onPicked: (key) => themeEditorPanel.editField(
                        "fonts.family", key)
                }

                ResetButton {
                    fieldLabel: "familia UI"
                    visible: themeEditorPanel.isFieldModified("fonts.family")
                    onActivated: themeEditorPanel.resetField("fonts.family")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SelectRow {
                    label: "Serif"
                    options: themeEditorPanel.fontOptionsFor("fonts.serif")
                    value: themeEditorPanel.draftStr("fonts.serif",
                        "Noto Serif")
                    compact: true
                    onPicked: (key) => themeEditorPanel.editField(
                        "fonts.serif", key)
                }

                ResetButton {
                    fieldLabel: "serif"
                    visible: themeEditorPanel.isFieldModified("fonts.serif")
                    onActivated: themeEditorPanel.resetField("fonts.serif")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SelectRow {
                    label: "CJK / JP"
                    options: themeEditorPanel.fontOptionsFor("fonts.jp")
                    value: themeEditorPanel.draftStr("fonts.jp",
                        "Noto Sans CJK JP")
                    compact: true
                    onPicked: (key) => themeEditorPanel.editField(
                        "fonts.jp", key)
                }

                ResetButton {
                    fieldLabel: "fuente CJK"
                    visible: themeEditorPanel.isFieldModified("fonts.jp")
                    onActivated: themeEditorPanel.resetField("fonts.jp")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SelectRow {
                    label: "Monoespaciada"
                    options: themeEditorPanel.fontOptionsFor("fonts.mono")
                    value: themeEditorPanel.draftStr("fonts.mono",
                        "Noto Sans Mono")
                    compact: true
                    onPicked: (key) => themeEditorPanel.editField(
                        "fonts.mono", key)
                }

                ResetButton {
                    fieldLabel: "monoespaciada"
                    visible: themeEditorPanel.isFieldModified("fonts.mono")
                    onActivated: themeEditorPanel.resetField("fonts.mono")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Tamaño"
                    labelWidth: 116
                    from: 11
                    to: 20
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt("fonts.size", 13)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "fonts.size", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "fonts.size", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "fonts.size", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "tamaño de fuente"
                    visible: themeEditorPanel.isFieldModified("fonts.size")
                    onActivated: themeEditorPanel.resetField("fonts.size")
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.styleSection === "iconos"

            SubTitle {
                text: "Iconos"
            }

            HintText {
                text: "Iconos: Automático / Lineales / Pixel"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SegmentedChoice {
                    Layout.fillWidth: true
                    compact: true
                    options: themeEditorPanel.globalIconOptions
                    value: String(ThemeStyle.iconStyle || "auto")
                    onPicked: (key) => ThemeStyle.setIconStyle(key)
                }

                ResetButton {
                    fieldLabel: "iconos globales"
                    visible: String(ThemeStyle.iconStyle || "auto") !== "auto"
                    onActivated: ThemeStyle.setIconStyle("auto")
                }
            }

            HintText {
                text: "Global: " + themeEditorPanel.globalIconStyleLabel
            }

            SubTitle {
                text: "Iconos del perfil"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SegmentedChoice {
                    Layout.fillWidth: true
                    compact: true
                    options: themeEditorPanel.iconOptions
                    value: themeEditorPanel.draftIcons
                    onPicked: (key) => themeEditorPanel.editField("icons", key)
                }

                ResetButton {
                    fieldLabel: "iconos del perfil"
                    visible: themeEditorPanel.isFieldModified("icons")
                    onActivated: themeEditorPanel.resetField("icons")
                }
            }

            HintText {
                text: themeEditorPanel.draftIcons === "pixel"
                    ? "Iconos de píxel estilo ReCore/ReCord para barra, menús y controles."
                    : "Iconos lineales-kanji propios de Kabuto Shell."
            }

            HintText {
                text: "Iconos activos: " + themeEditorPanel.iconStyleLabel
            }
        }
    }

    // ── Sección: Interfaz (barra, dock y medios) ────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: themeEditorPanel.editorSection === "interfaz"

        SectionTitle {
            text: "Interfaz"
        }

        SegmentedChoice {
            Layout.fillWidth: true
            compact: true
            options: themeEditorPanel.interfaceSectionOptions
            value: themeEditorPanel.interfaceSection
            onPicked: (key) => themeEditorPanel.interfaceSection = key
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.interfaceSection === "barra"

            SubTitle {
                text: "Barra"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SelectRow {
                    label: "Forma"
                    options: themeEditorPanel.barShapeOptions
                    value: themeEditorPanel.draftStr("bar.shape", "lip")
                    compact: true
                    onPicked: (key) => themeEditorPanel.editField(
                        "bar.shape", key)
                }

                ResetButton {
                    fieldLabel: "forma de barra"
                    visible: themeEditorPanel.isFieldModified("bar.shape")
                    onActivated: themeEditorPanel.resetField("bar.shape")
                }
            }

            HintText {
                text: "La posición, el ancho y la separación viva de barra y dock se ajustan en Apariencia → Forma y en el panel Barra y dock."
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Grosor del marco"
                    labelWidth: 116
                    from: 0
                    to: 4
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt(
                        "bar.frameThickness", 0)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "bar.frameThickness", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "bar.frameThickness", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "bar.frameThickness", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "grosor del marco"
                    visible: themeEditorPanel.isFieldModified(
                        "bar.frameThickness")
                    onActivated: themeEditorPanel.resetField(
                        "bar.frameThickness")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSwitch {
                    Layout.fillWidth: true
                    label: "Marco"
                    note: "Marco alrededor de la barra."
                    value: themeEditorPanel.draftBool("bar.frame", false)
                    onToggled: themeEditorPanel.editField("bar.frame",
                        !themeEditorPanel.draftBool("bar.frame", false))
                }

                ResetButton {
                    fieldLabel: "marco"
                    visible: themeEditorPanel.isFieldModified("bar.frame")
                    onActivated: themeEditorPanel.resetField("bar.frame")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSwitch {
                    Layout.fillWidth: true
                    label: "Borde"
                    note: "Borde de la superficie de la barra."
                    value: themeEditorPanel.draftBool("bar.showBorder", false)
                    onToggled: themeEditorPanel.editField("bar.showBorder",
                        !themeEditorPanel.draftBool("bar.showBorder", false))
                }

                ResetButton {
                    fieldLabel: "borde de barra"
                    visible: themeEditorPanel.isFieldModified(
                        "bar.showBorder")
                    onActivated: themeEditorPanel.resetField(
                        "bar.showBorder")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSwitch {
                    Layout.fillWidth: true
                    label: "Sombra"
                    note: "Sombra de la barra según el perfil."
                    value: themeEditorPanel.draftBool("bar.showShadow", true)
                    onToggled: themeEditorPanel.editField("bar.showShadow",
                        !themeEditorPanel.draftBool("bar.showShadow", true))
                }

                ResetButton {
                    fieldLabel: "sombra de barra"
                    visible: themeEditorPanel.isFieldModified(
                        "bar.showShadow")
                    onActivated: themeEditorPanel.resetField(
                        "bar.showShadow")
                }
            }

        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.interfaceSection === "dock"

            SubTitle {
                text: "Dock"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SelectRow {
                    label: "Variante"
                    options: themeEditorPanel.dockVariantOptions
                    value: themeEditorPanel.draftStr(
                        "dock.variant", "default")
                    compact: true
                    onPicked: (key) => themeEditorPanel.editField(
                        "dock.variant", key)
                }

                ResetButton {
                    fieldLabel: "variante del dock"
                    visible: themeEditorPanel.isFieldModified("dock.variant")
                    onActivated: themeEditorPanel.resetField("dock.variant")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Margen"
                    labelWidth: 116
                    from: 0
                    to: 24
                    step: 1
                    suffix: " px"
                    value: themeEditorPanel.draftInt("dock.margin", 4)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "dock.margin", Math.round(value))
                    onCommitted: (value) => themeEditorPanel.editField(
                        "dock.margin", Math.round(value))
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "dock.margin", Math.round(value))
                }

                ResetButton {
                    fieldLabel: "margen del dock"
                    visible: themeEditorPanel.isFieldModified("dock.margin")
                    onActivated: themeEditorPanel.resetField("dock.margin")
                }
            }

        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: themeEditorPanel.interfaceSection === "medios"

            SubTitle {
                text: "Interfaz y medios"
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Opacidad de imagen"
                    labelWidth: 132
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: Math.round(
                        themeEditorPanel.draftNum("media.imageOpacity",
                            0.95) * 100)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "media.imageOpacity", value / 100)
                    onCommitted: (value) => themeEditorPanel.editField(
                        "media.imageOpacity", value / 100)
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "media.imageOpacity", value / 100)
                }

                ResetButton {
                    fieldLabel: "opacidad de imagen"
                    visible: themeEditorPanel.isFieldModified(
                        "media.imageOpacity")
                    onActivated: themeEditorPanel.resetField(
                        "media.imageOpacity")
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                SettingSlider {
                    Layout.fillWidth: true
                    label: "Intensidad de tinte"
                    labelWidth: 132
                    from: 0
                    to: 100
                    step: 1
                    suffix: " %"
                    value: Math.round(
                        themeEditorPanel.draftNum("media.tintOpacity",
                            0.34) * 100)
                    onMoved: (value) => themeEditorPanel.previewField(
                        "media.tintOpacity", value / 100)
                    onCommitted: (value) => themeEditorPanel.editField(
                        "media.tintOpacity", value / 100)
                    onCanceled: (value) => themeEditorPanel.previewField(
                        "media.tintOpacity", value / 100)
                }

                ResetButton {
                    fieldLabel: "intensidad de tinte"
                    visible: themeEditorPanel.isFieldModified(
                        "media.tintOpacity")
                    onActivated: themeEditorPanel.resetField(
                        "media.tintOpacity")
                }
            }

            ThemeColorField {
                Layout.fillWidth: true
                label: "Color de tinte"
                value: themeEditorPanel.draftStr("media.tintColor", "")
                fallback: themeEditorPanel.baseDraftValue(
                    "media.tintColor", "")
                allowRole: true
                onEdited: (hex) => themeEditorPanel.editField(
                    "media.tintColor", hex)
                onResetRequested: themeEditorPanel.resetMediaTintColor()
            }

            HintText {
                text: "El efecto CRT y sus ajustes se editan en la pestaña Efectos."
            }
        }
    }

    PillButton {
        Layout.alignment: Qt.AlignLeft
        label: "Restablecer perfil"
        icon: "refresh"
        onActivated: themeEditorPanel.resetCurrent()
    }
}
