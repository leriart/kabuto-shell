pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "PopupOffset.js" as PopupOffset

// Dónde vive la shell: qué monitores llevan barra y dock, y en qué borde
// de la pantalla se anclan ("barra arriba/abajo", "dock abajo/arriba").
// Todo se guarda en ~/.config/kabuto/display.json.
//
// El monitor principal lo resuelve kabuto-wm (misma prioridad KDE que
// Plasma), no el primero de la lista.
Item {
    id: root
    visible: false

    property bool barOnPrimary: true
    property bool barOnSecondary: true
    property bool dockOnPrimary: true
    property bool dockOnSecondary: true
    // Borde de la pantalla donde se ancla cada elemento. La barra nace
    // pegada al borde: "top" (curva cóncava arriba) o "bottom" (espejada).
    // El dock admite además "left" y "right" (columna vertical).
    property string barPosition: "top"
    property string dockPosition: "bottom"
    // Barra anclada (siempre visible y reservando franja) o dinámica
    // (oculta hasta que el ratón toca el borde), como el dock.
    property bool barAnchored: true
    // Formato del reloj en la barra: false = 12 h (AM/PM), true = 24 h.
    property bool clock24h: false
    // Categorías sin clic en el menú de aplicaciones: basta señalar el raíl.
    property bool appMenuHover: false
    // Esquina inferior izquierda activa el lanzador tras una breve pausa.
    // Apagada por defecto para no abrir menús accidentales.
    property bool hotCorner: false

    // ── Modo Marea ───────────────────────────────────────────────────────
    // Barra arriba a todo el ancho, anclada (nunca dinámica) y el
    // visualizador Marea como fondo de la barra. El dock sigue siendo del
    // usuario: puede ir a cualquier borde menos al de la barra (arriba).
    // Guarda las posiciones y anchos previos para restaurarlos al
    // desactivarlo; todo se persiste en display.json para que sobreviva a
    // un reinicio de la shell.
    property bool mareaActive: false
    property string savedBarPosition: "top"
    property string savedDockPosition: "bottom"
    property real savedBarWidth: 0.88
    // Ancho normal de la barra como fracción del monitor; el Modo Marea lo
    // guarda y lo restaura al salir.
    property real barWidth: 0.88
    // Mientras true, barra y dock se repliegan antes de cambiar de borde;
    // así el salto no se ve y el cambio se siente como una transición.
    property bool mareaSwitching: false
    property bool pendingMareaActive: false

    // Posiciones y ancho efectivos que consumen Bar.qml y Dock.qml.
    readonly property string effectiveBarPosition:
        root.mareaActive ? "top" : root.barPosition
    // En Modo Marea el dock conserva su borde, salvo que estuviera arriba
    // (la barra vive ahí): en ese caso se queda abajo. El borde superior
    // no se puede elegir mientras dura el modo.
    readonly property string effectiveDockPosition:
        root.mareaActive && root.dockPosition === "top"
            ? "bottom"
            : root.dockPosition
    // El Modo Marea exige la barra anclada: una barra dinámica se
    // escondería y el visualizador quedaría huérfano. La preferencia del
    // usuario no se toca; al salir del modo se restaura.
    readonly property bool effectiveBarAnchored:
        root.mareaActive ? true : root.barAnchored
    // En Modo Marea la barra ocupa todo el ancho del monitor; al salir
    // vuelve a su fracción guardada.
    readonly property real effectiveBarWidth:
        root.mareaActive ? 1.0 : root.barWidth
    // Estado visible del interruptor: refleja el destino durante la
    // transición para que el chip responda al instante.
    readonly property bool mareaOn: root.mareaSwitching
        ? root.pendingMareaActive : root.mareaActive

    function validEdge(value) {
        return value === "top" || value === "bottom"
            || value === "left" || value === "right";
    }

    function setMareaActive(value) {
        const target = value === true;
        if (target === root.mareaOn)
            return;
        root.pendingMareaActive = target;
        root.mareaSwitching = true;
        mareaApply.restart();
    }

    function toggleMarea() {
        root.setMareaActive(!root.mareaOn);
    }

    function applyMareaSwitch() {
        const target = root.pendingMareaActive === true;
        // Si el interruptor volvió a su estado original durante la espera,
        // se cancela la transición sin restaurar instantáneas antiguas ni
        // tocar las posiciones actuales del usuario.
        if (target === root.mareaActive) {
            root.mareaSwitching = false;
            return;
        }
        root.syncing = true;
        if (target) {
            root.savedBarPosition = root.barPosition;
            root.savedDockPosition = root.dockPosition;
            root.savedBarWidth = root.barWidth;
        } else {
            // Restaura las posiciones y el ancho previos a la entrada.
            root.barPosition = root.savedBarPosition;
            root.dockPosition = root.savedDockPosition;
            root.barWidth = root.savedBarWidth;
        }
        root.mareaActive = target;
        root.syncing = false;
        root.mareaSwitching = false;
        root.save();
    }

    Timer {
        id: mareaApply
        interval: 240
        repeat: false
        onTriggered: root.applyMareaSwitch()
    }
    // Escala de la shell (Configs), la que recibe Qt al arrancar. No cuenta
    // QT_SCREEN_SCALE_FACTORS ni QT_FONT_DPI, que nada del repo define: con
    // ellos el globo vuelve a correrse en los monitores que no empiezan en 0.
    readonly property real shellScale: Number(Quickshell.env("QT_SCALE_FACTOR")) || 1

    // Corrimiento del ancla de un globo sobre `item`: ver PopupOffset.js.
    function popupShiftX(item) {
        return item ? PopupOffset.shift(item.Screen.virtualX, root.shellScale) : 0;
    }

    function popupShiftY(item) {
        return item ? PopupOffset.shift(item.Screen.virtualY, root.shellScale) : 0;
    }

    property bool loaded: false
    property bool syncing: false
    property bool savePending: false
    // Resultado real del último guardado de display.json.
    property bool lastSaveOk: true
    property string lastSaveError: ""
    property int saveRevision: 0
    readonly property bool saving: root.savePending || writer.running
        || saveTimer.running

    // Conector principal según KDE; vacío hasta la primera consulta.
    property string primaryName: ""

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string configPath: root.configDir + "/display.json"

    readonly property var screens: Quickshell.screens

    // Identidad estable de salida: Qt (QScreen.name) y KWin (Output.name)
    // deben coincidir aunque difieran en espacios o mayúsculas; si una pantalla
    // llega sin nombre se usa su geometría virtual para no confundir monitores.
    function normalizeScreenName(value) {
        if (value === undefined || value === null)
            return "";
        return String(value).trim().toLowerCase();
    }

    function sameScreenName(left, right) {
        const a = root.normalizeScreenName(left);
        const b = root.normalizeScreenName(right);
        return a.length > 0 && a === b;
    }

    function screenKey(screen) {
        if (!screen)
            return "";
        const name = root.normalizeScreenName(screen.name);
        if (name.length > 0)
            return "name:" + name;
        return "geom:" + Number(screen.x || 0) + ","
            + Number(screen.y || 0) + ","
            + Number(screen.width || 0) + ","
            + Number(screen.height || 0);
    }

    function sameScreen(left, right) {
        if (!left || !right)
            return false;
        if (left === right)
            return true;
        const leftName = root.normalizeScreenName(left.name);
        const rightName = root.normalizeScreenName(right.name);
        if (leftName.length > 0 && rightName.length > 0)
            return leftName === rightName;
        return root.screenKey(left) === root.screenKey(right);
    }

    readonly property var primaryScreen: {
        const list = root.screens;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && root.sameScreenName(list[i].name, root.primaryName))
                return list[i];
        }
        // Sin respuesta de primary-output todavía: la primera pantalla.
        return list.length > 0 ? list[0] : null;
    }

    readonly property bool hasSecondaryScreen: root.screens.length > 1

    // Apagar la barra en el principal sólo se permite si otra pantalla se
    // queda con ella: es la única vía de acceso a los menús. El dock no
    // necesita la salvaguarda (el panel sigue disponible en la barra).
    readonly property bool barPrimaryCanTurnOff:
        root.hasSecondaryScreen && root.barOnSecondary

    function screensFor(onPrimary, onSecondary) {
        const list = root.screens;
        const primary = root.primaryScreen;
        const result = [];
        for (let i = 0; i < list.length; i++) {
            const screen = list[i];
            if (!screen)
                continue;
            const isPrimary = primary !== null && root.sameScreen(screen, primary);
            if (isPrimary ? onPrimary : onSecondary)
                result.push(screen);
        }
        return result;
    }

    // La barra no se destruye en las pantallas donde está apagada: se oculta
    // (la ventana y sus menús tienen que seguir vivos para el dock y los
    // atajos). Devuelve si debe verse en esa pantalla.
    function barShownFor(screen) {
        if (!screen)
            return false;
        const primary = root.primaryScreen;
        const isPrimary = primary !== null && root.sameScreen(screen, primary);
        if (!isPrimary)
            return root.barOnSecondary;
        if (root.barOnPrimary)
            return true;
        // Config a mano sin ninguna barra: se deja en el principal para no
        // perder el acceso al panel.
        return !root.hasSecondaryScreen || !root.barOnSecondary;
    }

    readonly property var dockScreens:
        root.screensFor(root.dockOnPrimary, root.dockOnSecondary)

    function dockShownFor(screen) {
        if (!screen)
            return false;
        const primary = root.primaryScreen;
        const isPrimary = primary !== null && root.sameScreen(screen, primary);
        return isPrimary ? root.dockOnPrimary : root.dockOnSecondary;
    }

    // La barra unificada existe cuando barra y dock están visibles en el
    // mismo monitor y comparten borde; el dock se dibuja dentro de la barra.
    function barAndDockFused(screen) {
        return !root.mareaActive
            && root.effectiveBarPosition === root.effectiveDockPosition
            && root.barShownFor(screen)
            && root.dockShownFor(screen);
    }

    function setBarAnchored(value) {
        if (root.barAnchored === value)
            return;
        root.barAnchored = value;
    }

    function setClock24h(value) {
        const target = value === true;
        if (root.clock24h === target)
            return;
        root.clock24h = target;
    }

    function setAppMenuHover(value) {
        const target = value === true;
        if (root.appMenuHover === target)
            return;
        root.appMenuHover = target;
    }

    function setHotCorner(value) {
        const target = value === true;
        if (root.hotCorner === target)
            return;
        root.hotCorner = target;
    }

    function setBarOnPrimary(value) {
        if (root.barOnPrimary === value)
            return;
        if (!value && !root.barPrimaryCanTurnOff)
            return;
        root.barOnPrimary = value;
    }

    function setBarOnSecondary(value) {
        if (root.barOnSecondary === value)
            return;
        root.barOnSecondary = value;
    }

    function setDockOnPrimary(value) {
        if (root.dockOnPrimary === value)
            return;
        root.dockOnPrimary = value;
    }

    function setDockOnSecondary(value) {
        if (root.dockOnSecondary === value)
            return;
        root.dockOnSecondary = value;
    }

    // La barra admite los cuatro bordes: dos horizontales y dos verticales.
    function setBarPosition(value) {
        if (value !== "top" && value !== "bottom"
                && value !== "left" && value !== "right")
            return;
        if (root.barPosition === value)
            return;
        root.barPosition = value;
    }

    function setDockPosition(value) {
        if (value !== "top" && value !== "bottom"
                && value !== "left" && value !== "right")
            return;
        // En Modo Marea el borde superior es de la barra: el dock no
        // puede pedirlo hasta salir del modo, tampoco durante la transición.
        if (root.mareaActive && value === "top")
            return;
        if (root.mareaOn && value === "top")
            return;
        if (root.dockPosition === value)
            return;
        root.dockPosition = value;
    }

    function refreshPrimary() {
        probe.running = true;
    }

    // Al leer el archivo no se reescribe; al cambiarlo desde el panel sí.
    onBarOnPrimaryChanged: if (!root.syncing) root.save()
    onBarOnSecondaryChanged: if (!root.syncing) root.save()
    onDockOnPrimaryChanged: if (!root.syncing) root.save()
    onDockOnSecondaryChanged: if (!root.syncing) root.save()
    onBarPositionChanged: if (!root.syncing) root.save()
    onBarAnchoredChanged: if (!root.syncing) root.save()
    onClock24hChanged: if (!root.syncing) root.save()
    onAppMenuHoverChanged: if (!root.syncing) root.save()
    onHotCornerChanged: if (!root.syncing) root.save()
    onDockPositionChanged: if (!root.syncing) root.save()
    onBarWidthChanged: if (!root.syncing) root.save()
    onMareaActiveChanged: if (!root.syncing) root.save()

    function save() {
        if (!root.loaded)
            return;
        saveTimer.restart();
    }

    function flushSave() {
        if (!root.loaded)
            return;
        if (writer.running) {
            root.savePending = true;
            return;
        }
        root.savePending = false;
        writer.command = [
            "kabuto-state", "merge", root.configPath,
            "{\"barPrimary\":" + (root.barOnPrimary ? "true" : "false")
                + ",\"barSecondary\":" + (root.barOnSecondary ? "true" : "false")
                + ",\"dockPrimary\":" + (root.dockOnPrimary ? "true" : "false")
                + ",\"dockSecondary\":" + (root.dockOnSecondary ? "true" : "false")
                + ",\"barPosition\":\"" + root.barPosition + "\""
                + ",\"dockPosition\":\"" + root.dockPosition + "\""
                + ",\"barAnchored\":" + (root.barAnchored ? "true" : "false")
                + ",\"clock24h\":" + (root.clock24h ? "true" : "false")
                + ",\"appMenuHover\":" + (root.appMenuHover ? "true" : "false")
                + ",\"hotCorner\":" + (root.hotCorner ? "true" : "false")
                + ",\"barWidth\":" + root.barWidth
                + ",\"mareaActive\":" + (root.mareaActive ? "true" : "false")
                + ",\"savedBarPosition\":\"" + root.savedBarPosition + "\""
                + ",\"savedDockPosition\":\"" + root.savedDockPosition + "\""
                + ",\"savedBarWidth\":" + root.savedBarWidth + "}"
        ];
        writer.running = true;
    }

    Timer {
        id: saveTimer
        interval: 80
        repeat: false
        onTriggered: root.flushSave()
    }

    Component.onCompleted: probe.running = true

    // Otra pantalla conectada o desconectada: se vuelve a preguntar. Si ya
    // hay una consulta en vuelo, se encola otra para no perder el cambio.
    property bool probePending: false
    onScreensChanged: {
        if (probe.running) {
            root.probePending = true;
        } else {
            probe.running = true;
        }
    }

    Process {
        id: probe
        command: ["kabuto-wm", "primary-output"]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = String(text || "").trim();
                if (name.length > 0)
                    root.primaryName = name;
            }
        }
        onExited: {
            if (root.probePending) {
                root.probePending = false;
                probe.running = true;
            }
        }
    }

    Process {
        id: ensureFile
        running: true
        command: [
            "kabuto-state", "ensure", root.configPath,
            '{"barPrimary":true,"barSecondary":true,'
                + '"dockPrimary":true,"dockSecondary":true,'
                + '"barPosition":"top","dockPosition":"bottom",'
                + '"clock24h":false,"appMenuHover":false,'
                + '"hotCorner":false,'
                + '"barWidth":0.88,"mareaActive":false,'
                + '"savedBarPosition":"top","savedDockPosition":"bottom",'
                + '"savedBarWidth":0.88}'
        ]
        onExited: file.reload()
    }

    Process {
        id: writer
        property string errorText: ""
        stderr: StdioCollector {
            onStreamFinished: writer.errorText = String(text || "").trim()
        }
        onExited: (exitCode) => {
            const detail = writer.errorText;
            writer.errorText = "";
            root.lastSaveOk = exitCode === 0;
            root.lastSaveError = exitCode === 0 ? "" : (detail.length > 0
                ? detail : "kabuto-state terminó con código " + exitCode);
            root.saveRevision += 1;
            if (root.savePending)
                root.flushSave();
        }
    }

    FileView {
        id: file
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: root.loaded = true
        // Inline en vez de Connections (mismo motivo que MusicSettings: bajo
        // Kani la señal loaded puede llegar antes de que el Connections
        // hermano conecte y loaded quedaba false para siempre).
        onLoaded: {
            // No pisar cambios locales mientras hay una escritura propia en
            // vuelo o un guardado en cola (la recarga puede traer lo anterior).
            if (writer.running || root.savePending || saveTimer.running)
                return;
            // También se aplica si el archivo cambia desde fuera.
            root.syncing = true;
            root.barOnPrimary = adapter.barPrimary !== false;
            root.barOnSecondary = adapter.barSecondary !== false;
            root.dockOnPrimary = adapter.dockPrimary !== false;
            root.dockOnSecondary = adapter.dockSecondary !== false;
            // Valores desconocidos (archivo editado a mano) caen al borde
            // por defecto en vez de dejar la ventana sin anclaje.
            root.barPosition = adapter.barPosition === "bottom"
                || adapter.barPosition === "left"
                || adapter.barPosition === "right"
                ? adapter.barPosition : "top";
            root.dockPosition = ["top", "left", "right"].indexOf(adapter.dockPosition) >= 0
                ? adapter.dockPosition : "bottom";
            root.barAnchored = adapter.barAnchored !== false;
            root.clock24h = adapter.clock24h === true;
            root.appMenuHover = adapter.appMenuHover === true;
            root.hotCorner = adapter.hotCorner === true;
            root.barWidth = (typeof adapter.barWidth === "number"
                && adapter.barWidth >= 0.4 && adapter.barWidth <= 1.0)
                ? adapter.barWidth : 0.88;
            root.savedBarWidth = (typeof adapter.savedBarWidth === "number"
                && adapter.savedBarWidth >= 0.4 && adapter.savedBarWidth <= 1.0)
                ? adapter.savedBarWidth : 0.88;
            root.savedBarPosition = root.validEdge(adapter.savedBarPosition)
                ? adapter.savedBarPosition : root.barPosition;
            root.savedDockPosition = root.validEdge(adapter.savedDockPosition)
                ? adapter.savedDockPosition : root.dockPosition;
            root.mareaActive = adapter.mareaActive === true;
            root.pendingMareaActive = root.mareaActive;
            root.syncing = false;
            root.loaded = true;
        }

        JsonAdapter {
            id: adapter
            property bool barPrimary: true
            property bool barSecondary: true
            property bool dockPrimary: true
            property bool dockSecondary: true
            property string barPosition: "top"
            property string dockPosition: "bottom"
            // false = barra dinámica (se oculta y sale al borde).
            property bool barAnchored: true
            property bool clock24h: false
            property bool appMenuHover: false
            property bool hotCorner: false
            property real barWidth: 0.88
            property bool mareaActive: false
            property string savedBarPosition: "top"
            property string savedDockPosition: "bottom"
            property real savedBarWidth: 0.88
        }
    }

    // Sin Connections: la carga va por el handler inline onLoaded del FileView.
}
