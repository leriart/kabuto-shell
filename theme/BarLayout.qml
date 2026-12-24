pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "../modules/bar/BarConfig.js" as BarConfig

// Disposición configurable de los módulos de la barra. Se guarda en
// ~/.config/caparazon/bar.json y se comparte entre todas las pantallas y el
// editor de Barra y dock. Si el archivo no existe o está incompleto, se usan
// los valores por defecto de BarConfig.js.
Item {
    id: root
    visible: false

    property var leftModules: BarConfig.defaults().left
    property var centerModules: BarConfig.defaults().center
    property var rightModules: BarConfig.defaults().right
    property var statusModules: BarConfig.defaults().status
    property bool loaded: false
    property bool syncing: false

    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/caparazon";
    }
    readonly property string configPath: root.configDir + "/bar.json"

    function layout() {
        return {
            left: root.leftModules || [],
            center: root.centerModules || [],
            right: root.rightModules || [],
            status: root.statusModules || []
        };
    }

    function apply(next) {
        const normalized = BarConfig.normalize(next);
        root.syncing = true;
        root.leftModules = normalized.left;
        root.centerModules = normalized.center;
        root.rightModules = normalized.right;
        root.statusModules = normalized.status;
        root.syncing = false;
        root.save();
    }

    function isVisible(id) {
        return BarConfig.isVisible(root.layout(), id);
    }

    function moveModule(lane, id, delta) {
        root.apply(BarConfig.move(root.layout(), lane, id, delta));
    }

    function hideModule(lane, id) {
        root.apply(BarConfig.remove(root.layout(), lane, id));
    }

    function showModule(id) {
        root.apply(BarConfig.add(root.layout(), BarConfig.defaultLane(id), id));
    }

    function toggleModule(id) {
        root.apply(BarConfig.toggle(root.layout(), id));
    }

    function reset() {
        root.apply(BarConfig.reset());
    }

    function save() {
        if (!root.loaded)
            return;
        writer.command = [
            "bash", "-c",
            "mkdir -p \"$1\"; printf '%s\\n' \"$2\" > \"$3.tmp\" && mv \"$3.tmp\" \"$3\"",
            "bash",
            root.configDir,
            JSON.stringify(root.layout()),
            root.configPath
        ];
        writer.running = true;
    }

    onLeftModulesChanged: if (!root.syncing) root.save()
    onCenterModulesChanged: if (!root.syncing) root.save()
    onRightModulesChanged: if (!root.syncing) root.save()
    onStatusModulesChanged: if (!root.syncing) root.save()

    Process {
        id: writer
    }

    Process {
        id: ensureFile
        running: true
        command: [
            "bash", "-c",
            "mkdir -p \"$1\"; [ -f \"$2\" ] || printf '%s\\n' \"$3\" > \"$2\"",
            "bash",
            root.configDir,
            root.configPath,
            BarConfig.serialize(BarConfig.defaults())
        ]
        onExited: file.reload()
    }

    FileView {
        id: file
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property var left: BarConfig.defaults().left
            property var center: BarConfig.defaults().center
            property var right: BarConfig.defaults().right
            property var status: BarConfig.defaults().status
        }
    }

    Connections {
        target: file

        function onLoaded() {
            const normalized = BarConfig.normalize({
                left: adapter.left,
                center: adapter.center,
                right: adapter.right,
                status: adapter.status
            });
            root.syncing = true;
            root.leftModules = normalized.left;
            root.centerModules = normalized.center;
            root.rightModules = normalized.right;
            root.statusModules = normalized.status;
            root.syncing = false;
            root.loaded = true;
        }
    }
}
