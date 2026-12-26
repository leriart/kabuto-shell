pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "StyleProfiles.js" as StyleProfiles

/*
  Estilo de color y perfil visual activos de la shell.

  Se guarda en ~/.config/kabuto/style.json como
  {"style":"oled","auto":false,"profile":"kabuto","paletteSource":"accent",
  "shapeBar":"auto","shapeDock":"auto","shapeCorners":"auto",
  "shapeNotch":"auto","screenCorners":true} y
  se escribe de forma atómica (a un .tmp y renombrando). MatugenPalette lee
  la paleta que corresponde al estilo y la fuente activa (los colores del
  sistema o los extraídos de un wallpaper) y Theme resuelve las superficies
  con el perfil.

  Con "auto" activo el estilo lo elige la hora: mañana Perla, tarde Material
  y noche OLED. El reloj revisa cada medio minuto y reaplica al cruzar una
  franja; al apagarlo se queda el estilo que estuviera puesto.

  El perfil visual (StyleProfiles.js) es independiente del estilo de color:
  setProfile() cambia sólo el perfil y applyProfile() aplica además la paleta
  recomendada por el perfil cuando existe (salvo en "kabuto" o perfiles que
  fijan sus propios colores).

  La fuente de paleta es "accent" (colors*.json de siempre) o "wallpaper"
  (colors-wallpaper-<style>.json publicados por kabuto-wallpaper). Un
  style.json antiguo sin paletteSource cae a "accent" sin reescribirse.
*/
Item {
    id: root
    visible: false

    readonly property var styles: [
        "material", "oled", "perla", "ghost", "mamba-negra"
    ]
    readonly property string configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        const base = (xdg && xdg.length > 0)
            ? xdg : Quickshell.env("HOME") + "/.config";
        return base + "/kabuto";
    }
    readonly property string configPath: configDir + "/style.json"

    readonly property string paletteCacheDir: {
        const xdg = Quickshell.env("XDG_CACHE_HOME")
        const base = (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.cache"
        return base + "/kabuto"
    }

    readonly property var paletteSources: ["accent", "wallpaper"]

    property string style: "material"
    property bool autoStyle: false
    property string profile: "kabuto"
    property string paletteSource: "accent"
    // Forma independiente del perfil: "auto" respeta la forma del estilo;
    // los demás valores la sobrescriben sin cambiar paleta ni estilo.
    readonly property var shapeBarOptions: ["auto", "lip", "contained", "pill"]
    readonly property var shapeDockOptions: ["auto", "default", "floating", "integrated"]
    readonly property var shapeCornerOptions: ["auto", "round", "square", "cut"]
    readonly property var shapeNotchOptions: ["auto", "lip", "contained", "pill"]
    property string shapeBar: "auto"
    property string shapeDock: "auto"
    property string shapeCorners: "auto"
    // Forma del notch lateral de modo touch/handheld: mismas siluetas que la
    // barra (labio, contenida o píldora) y "auto" sigue a la barra activa.
    property string shapeNotch: "auto"
    // Esquinas redondeadas de pantalla (capas overlay en las cuatro
    // esquinas del monitor, como enableCorners de Ambxst).
    property bool screenCorners: true
    property bool loaded: false
    property bool syncing: false

    readonly property var profiles: StyleProfiles.ids()

    readonly property string paletteFile: {
        if (root.paletteSource === "wallpaper")
            return "colors-wallpaper-" + root.style + ".json";
        if (root.style === "oled")
            return "colors-oled.json";
        if (root.style === "perla")
            return "colors-perla.json";
        if (root.style === "ghost")
            return "colors-ghost.json";
        if (root.style === "mamba-negra")
            return "colors-mamba-negra.json";
        return "colors.json";
    }

    function palettePathFor(name, source) {
        const mode = source === "wallpaper" ? "wallpaper" : "accent";
        const safeName = root.styles.indexOf(name) >= 0 ? name : "material";
        if (mode === "wallpaper")
            return root.paletteCacheDir + "/colors-wallpaper-" + safeName + ".json";
        if (safeName === "oled")
            return root.paletteCacheDir + "/colors-oled.json";
        if (safeName === "perla")
            return root.paletteCacheDir + "/colors-perla.json";
        if (safeName === "ghost")
            return root.paletteCacheDir + "/colors-ghost.json";
        if (safeName === "mamba-negra")
            return root.paletteCacheDir + "/colors-mamba-negra.json";
        return root.paletteCacheDir + "/colors.json";
    }

    function wallpaperPalettePathFor(name) {
        return root.palettePathFor(name, "wallpaper");
    }

    function setStyle(value) {
        if (root.styles.indexOf(value) === -1)
            return;
        if (root.style === value)
            return;

        root.style = value;
    }

    function setPaletteSource(value) {
        if (root.paletteSources.indexOf(value) === -1)
            return false;
        if (root.paletteSource === value)
            return true;
        root.paletteSource = value;
        return true;
    }

    function setProfile(value) {
        if (!StyleProfiles.isValidId(value))
            return false;
        const normalized = StyleProfiles.normalizeId(value);
        if (root.profile === normalized)
            return true;
        root.profile = normalized;
        return true;
    }

    function setShapeBar(value) {
        if (root.shapeBarOptions.indexOf(value) === -1)
            return false;
        if (root.shapeBar === value)
            return true;
        root.shapeBar = value;
        return true;
    }

    function setShapeDock(value) {
        if (value === "island")
            value = "floating";
        if (root.shapeDockOptions.indexOf(value) === -1)
            return false;
        if (root.shapeDock === value)
            return true;
        root.shapeDock = value;
        return true;
    }

    function setShapeCorners(value) {
        if (root.shapeCornerOptions.indexOf(value) === -1)
            return false;
        if (root.shapeCorners === value)
            return true;
        root.shapeCorners = value;
        return true;
    }

    function setShapeNotch(value) {
        if (root.shapeNotchOptions.indexOf(value) === -1)
            return false;
        if (root.shapeNotch === value)
            return true;
        root.shapeNotch = value;
        return true;
    }

    function setScreenCorners(value) {
        const wanted = value === true;
        if (root.screenCorners === wanted)
            return false;
        root.screenCorners = wanted;
        return true;
    }

    function setShape(bar, dock, corners) {
        if (dock === "island")
            dock = "floating";
        if (root.shapeBarOptions.indexOf(bar) === -1
                || root.shapeDockOptions.indexOf(dock) === -1
                || root.shapeCornerOptions.indexOf(corners) === -1)
            return false;
        if (root.shapeBar === bar && root.shapeDock === dock
                && root.shapeCorners === corners)
            return true;
        root.syncing = true;
        root.shapeBar = bar;
        root.shapeDock = dock;
        root.shapeCorners = corners;
        root.syncing = false;
        root.save();
        return true;
    }

    function applyProfile(value) {
        if (!StyleProfiles.isValidId(value))
            return false;
        const normalized = StyleProfiles.normalizeId(value);
        const info = StyleProfiles.profile(normalized);
        const paletteStyle = info ? info.palette : null;
        const nextStyle = (normalized !== "kabuto" && paletteStyle
            && root.styles.indexOf(paletteStyle) >= 0)
            ? paletteStyle : null;

        root.syncing = true;
        root.profile = normalized;
        if (nextStyle)
            root.setStyle(nextStyle);
        root.syncing = false;
        root.save();
        return true;
    }

    function styleForHour(hour) {
        if (hour >= 6 && hour < 12)
            return "perla";
        if (hour >= 12 && hour < 19)
            return "material";
        return "oled";
    }

    function applyAutoStyle() {
        if (!root.autoStyle)
            return;
        root.setStyle(root.styleForHour(new Date().getHours()));
    }

    function setAutoStyle(value) {
        if (root.autoStyle === value)
            return;
        root.autoStyle = value;
        root.applyAutoStyle();
    }

    function save() {
        if (!root.loaded)
            return;

        writer.command = [
            "bash", "-c",
            "printf '%s\\n' \"$1\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"",
            "bash",
            "{\"style\":\"" + root.style + "\",\"auto\":"
                + (root.autoStyle ? "true" : "false")
                + ",\"profile\":\"" + root.profile
                + "\",\"paletteSource\":\"" + root.paletteSource
                + "\",\"shapeBar\":\"" + root.shapeBar
                + "\",\"shapeDock\":\"" + root.shapeDock
                + "\",\"shapeCorners\":\"" + root.shapeCorners
                + "\",\"shapeNotch\":\"" + root.shapeNotch
                + "\",\"screenCorners\":" + (root.screenCorners ? "true" : "false")
                + "}",
            root.configPath
        ];
        writer.running = true;
    }

    onStyleChanged: if (!root.syncing) root.save()
    onAutoStyleChanged: if (!root.syncing) root.save()
    onProfileChanged: if (!root.syncing) root.save()
    onPaletteSourceChanged: if (!root.syncing) root.save()
    onShapeBarChanged: if (!root.syncing) root.save()
    onShapeDockChanged: if (!root.syncing) root.save()
    onShapeCornersChanged: if (!root.syncing) root.save()
    onShapeNotchChanged: if (!root.syncing) root.save()
    onScreenCornersChanged: if (!root.syncing) root.save()

    Timer {
        interval: 30000
        repeat: true
        running: root.autoStyle
        onTriggered: root.applyAutoStyle()
    }

    Process {
        id: ensureFile
        running: true
        command: [
            "bash", "-c",
            "mkdir -p \"$1\"; [ -f \"$2\" ] || printf '%s\\n' '{\"style\":\"material\",\"profile\":\"kabuto\",\"paletteSource\":\"accent\"}' > \"$2\"",
            "bash",
            root.configDir,
            root.configPath
        ]
        onExited: file.reload()
    }

    Process {
        id: writer
    }

    FileView {
        id: file
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property string style: "material"
            property bool auto: false
            property string profile: "kabuto"
            property string paletteSource: "accent"
            property string shapeBar: "auto"
            property string shapeDock: "auto"
            property string shapeCorners: "auto"
            property string shapeNotch: "auto"
            property bool screenCorners: true
        }
    }

    Connections {
        target: file
        function onLoaded() {
            // Se aplica en cada recarga, no sólo la primera vez: así los
            // cambios externos (CLI kabuto, edición de style.json) se ven en
            // caliente sin reiniciar y los guardados propios no generan bucles
            // porque asignan los mismos valores.
            root.syncing = true;
            root.style = root.styles.indexOf(adapter.style) === -1
                ? "material"
                : adapter.style;
            root.autoStyle = adapter.auto === true;
            root.profile = StyleProfiles.isValidId(adapter.profile)
                ? StyleProfiles.normalizeId(adapter.profile)
                : "kabuto";
            root.paletteSource = root.paletteSources.indexOf(adapter.paletteSource) === -1
                ? "accent"
                : adapter.paletteSource;
            root.shapeBar = root.shapeBarOptions.indexOf(adapter.shapeBar) === -1
                ? "auto" : adapter.shapeBar;
            const adapterDock = adapter.shapeDock === "island"
                ? "floating" : adapter.shapeDock;
            root.shapeDock = root.shapeDockOptions.indexOf(adapterDock) === -1
                ? "auto" : adapterDock;
            root.shapeCorners = root.shapeCornerOptions.indexOf(adapter.shapeCorners) === -1
                ? "auto" : adapter.shapeCorners;
            root.shapeNotch = root.shapeNotchOptions.indexOf(adapter.shapeNotch) === -1
                ? "auto" : adapter.shapeNotch;
            root.screenCorners = adapter.screenCorners !== false;
            root.syncing = false;
            root.loaded = true;
            if (root.autoStyle)
                root.applyAutoStyle();
        }
    }
}
