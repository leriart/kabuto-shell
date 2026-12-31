pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    visible: false

    readonly property string cacheDir: {
        const xdg = Quickshell.env("XDG_CACHE_HOME")
        return (xdg && xdg.length > 0) ? xdg : Quickshell.env("HOME") + "/.cache"
    }

    readonly property color surface: adapter.surface
    readonly property color surfaceContainerLowest: adapter.surfaceContainerLowest
    readonly property color surfaceContainerLow: adapter.surfaceContainerLow
    readonly property color surfaceContainer: adapter.surfaceContainer
    readonly property color surfaceContainerHigh: adapter.surfaceContainerHigh
    readonly property color surfaceContainerHighest: adapter.surfaceContainerHighest
    readonly property color fgSurface: adapter.fgSurface
    readonly property color fgSurfaceVariant: adapter.fgSurfaceVariant
    readonly property color outline: adapter.outline
    readonly property color outlineVariant: adapter.outlineVariant
    readonly property color primary: adapter.primary
    readonly property color fgPrimary: adapter.fgPrimary
    readonly property color secondary: adapter.secondary
    readonly property color tertiary: adapter.tertiary
    readonly property color error: adapter.error
    readonly property color errorContainer: adapter.errorContainer
    readonly property color fgErrorContainer: adapter.fgErrorContainer

    // Misma paleta M3 de 17 roles pero leída de colors-wallpaper-<style>.json
    // (la que extrae el fondo con la fuente "wallpaper" activa). Se usa
    // cuando un perfil elige paletteMode "wallpaper"; si el archivo no existe
    // hasWallpaperColors queda false y Theme cae a la paleta activa.
    property bool hasWallpaperColors: false
    readonly property var wallpaperBasePalette: ({
        surface: wallpaperAdapter.surface,
        surfaceContainerLowest: wallpaperAdapter.surfaceContainerLowest,
        surfaceContainerLow: wallpaperAdapter.surfaceContainerLow,
        surfaceContainer: wallpaperAdapter.surfaceContainer,
        surfaceContainerHigh: wallpaperAdapter.surfaceContainerHigh,
        surfaceContainerHighest: wallpaperAdapter.surfaceContainerHighest,
        fgSurface: wallpaperAdapter.fgSurface,
        fgSurfaceVariant: wallpaperAdapter.fgSurfaceVariant,
        outline: wallpaperAdapter.outline,
        outlineVariant: wallpaperAdapter.outlineVariant,
        primary: wallpaperAdapter.primary,
        fgPrimary: wallpaperAdapter.fgPrimary,
        secondary: wallpaperAdapter.secondary,
        tertiary: wallpaperAdapter.tertiary,
        error: wallpaperAdapter.error,
        errorContainer: wallpaperAdapter.errorContainer,
        fgErrorContainer: wallpaperAdapter.fgErrorContainer
    })

    // Paleta rica extraída del fondo (wallpaper-palette.json). Si todavía no
    // existe, los degradados caen a los tres acentos del tema.
    property int paletteRevision: 0
    // Firma de los últimos swatches leídos: el temporizador de seguridad
    // relee los archivos cada 60 s, pero sólo se notifica a los bindings
    // cuando el contenido cambia de verdad.
    property var paletteSignature: "[]"
    function syncPaletteRevision() {
        const signature = JSON.stringify(paletteAdapter.swatches || []);
        if (signature === root.paletteSignature)
            return;
        root.paletteSignature = signature;
        root.paletteRevision += 1;
    }
    readonly property bool hasWallpaperPalette:
        root.paletteFileSwatches.length > 0
    readonly property var themeFallbackSwatches: [
        String(adapter.primary),
        String(adapter.secondary),
        String(adapter.tertiary)
    ]
    readonly property var paletteFileSwatches: {
        root.paletteRevision;
        const raw = paletteAdapter.swatches || [];
        const out = [];
        for (let i = 0; i < raw.length; ++i) {
            const value = String(raw[i] === undefined || raw[i] === null
                ? "" : raw[i]).trim().toLowerCase();
            if (/^#[0-9a-f]{6}$/.test(value) && out.indexOf(value) < 0)
                out.push(value);
            if (out.length >= 8)
                break;
        }
        return out;
    }
    readonly property var wallpaperSwatches: root.hasWallpaperPalette
        ? root.paletteFileSwatches : root.themeFallbackSwatches
    readonly property var wallpaperGradient: {
        const swatches = root.wallpaperSwatches || [];
        if (swatches.length >= 5)
            return [swatches[0], swatches[2], swatches[4]];
        if (swatches.length === 4)
            return [swatches[0], swatches[2], swatches[3]];
        if (swatches.length === 3)
            return [swatches[0], swatches[1], swatches[2]];
        if (swatches.length === 2)
            return [swatches[0], swatches[1], swatches[0]];
        if (swatches.length === 1)
            return [swatches[0], swatches[0], swatches[0]];
        return root.themeFallbackSwatches.slice();
    }

    // Fuerza una relectura tras publicar una paleta nueva (p. ej. la extraída
    // de un wallpaper) aunque el vigilante de archivo no haya reaccionado.
    function reload() {
        colorsFile.reload();
        wallpaperColorsFile.reload();
        paletteFile.reload();
        root.paletteRevision += 1;
    }

    FileView {
        id: colorsFile
        path: root.cacheDir + "/kabuto/" + ThemeStyle.paletteFile
        watchChanges: true
        printErrors: true
        onPathChanged: colorsFile.reload()
        onFileChanged: colorsFile.reload()

        JsonAdapter {
            id: adapter
            property string surface: "#141218"
            property string surfaceContainerLowest: "#0f0d13"
            property string surfaceContainerLow: "#1d1b20"
            property string surfaceContainer: "#211f26"
            property string surfaceContainerHigh: "#2b2930"
            property string surfaceContainerHighest: "#36343b"
            property string fgSurface: "#e6e0e9"
            property string fgSurfaceVariant: "#cac4d0"
            property string outline: "#938f99"
            property string outlineVariant: "#49454f"
            property string primary: "#d0bcff"
            property string fgPrimary: "#381e72"
            property string secondary: "#ccc2dc"
            property string tertiary: "#efb8c8"
            property string error: "#f2b8b5"
            property string errorContainer: "#8c1d18"
            property string fgErrorContainer: "#f9dedc"
        }
    }

    FileView {
        id: wallpaperColorsFile
        path: ThemeStyle.wallpaperPalettePathFor(ThemeStyle.style)
        watchChanges: true
        printErrors: false
        onPathChanged: {
            root.hasWallpaperColors = false;
            wallpaperColorsFile.reload();
        }
        onFileChanged: wallpaperColorsFile.reload()
        onLoaded: root.hasWallpaperColors = true
        onLoadFailed: root.hasWallpaperColors = false

        JsonAdapter {
            id: wallpaperAdapter
            property string surface: "#141218"
            property string surfaceContainerLowest: "#0f0d13"
            property string surfaceContainerLow: "#1d1b20"
            property string surfaceContainer: "#211f26"
            property string surfaceContainerHigh: "#2b2930"
            property string surfaceContainerHighest: "#36343b"
            property string fgSurface: "#e6e0e9"
            property string fgSurfaceVariant: "#cac4d0"
            property string outline: "#938f99"
            property string outlineVariant: "#49454f"
            property string primary: "#d0bcff"
            property string fgPrimary: "#381e72"
            property string secondary: "#ccc2dc"
            property string tertiary: "#efb8c8"
            property string error: "#f2b8b5"
            property string errorContainer: "#8c1d18"
            property string fgErrorContainer: "#f9dedc"
        }
    }

    FileView {
        id: paletteFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.cacheDir + "/kabuto/wallpaper-palette.json"
        watchChanges: true
        printErrors: false
        onPathChanged: paletteFile.reload()
        onFileChanged: paletteFile.reload()
        onLoaded: root.syncPaletteRevision()
        onLoadFailed: root.syncPaletteRevision()

        JsonAdapter {
            id: paletteAdapter
            // Sólo se leen los swatches; source/scheme del JSON no se usan.
            property list<string> swatches: []
        }
    }

    // Red de seguridad: si el watcher de archivo se pierde, el temporizador
    // vuelve a leer colors.json y wallpaper-palette.json cada sesenta
    // segundos. El motor publica ambos de forma atómica y `watchChanges`
    // avisa en cuanto cambian; este temporizador es solo una red de
    // seguridad, no el camino principal.
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: {
            colorsFile.reload();
            wallpaperColorsFile.reload();
            paletteFile.reload();
        }
    }
}
