pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick
import "StyleProfiles.js" as StyleProfiles
import "TextureMedia.js" as TextureMedia

/*
  Estilo de color y perfil visual activos de la shell.

  Se guarda en ~/.config/kabuto/style.json como
  {"style":"oled","auto":false,"profile":"kabuto","paletteSource":"accent",
  "shapeBar":"auto","shapeDock":"auto","shapeCorners":"auto",
  "shapeNotch":"auto","screenCorners":true,"shellOpacity":1.0,
  "textureSource":"","textureOpacity":0.68} y
  kabuto-state lo escribe con fusión y rename atómico. MatugenPalette lee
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

  Los perfiles integrados se editan directamente con overrides persistentes
  en rices.json (clave "overrides"): conservan su id y builtin, nunca crean un
  rice salvo que el usuario duplique. Los rices propios siguen en "rices".
  El selector global de iconos (iconStyle: auto|line|pixel) vive en style.json
  y sólo sustituye la elección del perfil cuando no es "auto".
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
    readonly property string homeDir: Quickshell.env("HOME") || ""

    readonly property var paletteSources: ["accent", "wallpaper"]

    property string style: "material"
    property bool autoStyle: false
    property string profile: "kabuto"
    property string paletteSource: "accent"
    // Selector global de iconos: "auto" sigue al perfil; "line"/"pixel" lo
    // sobrescriben sin modificar el perfil. Se persiste en style.json.
    readonly property var iconStyleOptions: ["auto", "line", "pixel"]
    property string iconStyle: "auto"
    // Textura multimedia de la apariencia «Textura»: ruta local, URL http(s)
    // o file:// de imagen, GIF o vídeo. Se guarda el texto tal cual lo
    // escribió el usuario; resolvedTextureSource lo normaliza para QML.
    property string textureSource: ""
    property real textureOpacity: 0.68
    property string texturePickError: ""
    readonly property string resolvedTextureSource:
        TextureMedia.normalizeSource(root.textureSource, root.homeDir)
    readonly property string textureMediaKind:
        TextureMedia.kindFor(root.resolvedTextureSource)
    // Medio de textura preparado por kabuto-texture: imagen fija cacheada o
    // atlas PNG con todos los fotogramas (sin decodificadores por superficie).
    // El póster (primer fotograma cacheado) se pide antes que la preparación
    // para pintar algo mientras tanto sin arrancar decodificadores directos.
    // Son estados efímeros: no se persisten en style.json.
    property string textureCachedPath: ""
    property string textureCachedKind: ""
    property bool textureCachedAtlas: false
    property int textureCachedFrames: 1
    property int textureCachedFps: 0
    property int textureCachedColumns: 1
    property int textureCachedRows: 1
    property int textureCachedTileWidth: 0
    property int textureCachedTileHeight: 0
    property int textureCachedDurationMs: 0
    // Instante (epoch ms) en que se aplicó la última preparación de textura:
    // todas las superficies derivan su fotograma de esta fase común, así
    // barra/dock/popups repiten en el mismo instante sin deriva entre ellas.
    property real textureAtlasEpochMs: 0
    property string texturePosterPath: ""
    property bool textureCachePreparing: false
    property string textureCacheError: ""
    property string textureCacheDoneKey: ""
    // Forma independiente del perfil: "auto" respeta la forma del estilo;
    // los demás valores la sobrescriben sin cambiar paleta ni estilo.
    // Barra: isla flotante compacta y bisel a ancho completo pegado al filo.
    // Dock: píldora flotante y banda/bisel a ancho completo pegada al filo.
    // Notch: pestaña pegada al borde y isla flotante más separada.
    readonly property var shapeBarOptions: ["auto", "lip", "contained", "pill", "island", "bezel"]
    readonly property var shapeDockOptions: ["auto", "default", "floating", "integrated", "pill", "bezel"]
    readonly property var shapeCornerOptions: ["auto", "round", "square", "cut"]
    readonly property var shapeNotchOptions: ["auto", "lip", "contained", "pill", "tab", "island"]
    property string shapeBar: "auto"
    property string shapeDock: "auto"
    property string shapeCorners: "auto"
    // Forma del notch lateral de modo touch/handheld: mismas siluetas que la
    // barra (labio, contenida, píldora, pestaña o isla) y "auto" sigue a la
    // barra activa.
    property string shapeNotch: "auto"
    // Esquinas redondeadas de pantalla (capas overlay en las cuatro
    // esquinas del monitor, como enableCorners de Ambxst).
    property bool screenCorners: true
    // Opacidad del fondo de la barra, el dock y el notch (0.4..1.0). Los
    // iconos y textos de encima permanecen opacos.
    property real shellOpacity: 1.0
    // Filo de énfasis global: trazo de acento alrededor de las superficies
    // exteriores (barra, dock, menú y tarjeta principal). Vacío = acento
    // primario de la paleta activa.
    readonly property var shellOutlineWidthOptions: [1, 1.5, 2, 2.5, 3, 3.5, 4]
    property bool shellOutline: false
    property real shellOutlineWidth: 1.5
    property string shellOutlineColor: ""
    property bool loaded: false
    property bool syncing: false
    // Cola de escritura de style.json: si cambia otra propiedad mientras el
    // proceso anterior sigue vivo, se guarda el último payload y se lanza al
    // terminar; así dos cambios seguidos no se pisan.
    property bool savePending: false
    property string pendingSavePayload: ""
    // Resultado real del último guardado (style.json o rices.json) para que
    // la UI pueda mostrar «Guardando…» y confirmar «Guardado» sólo cuando
    // kabuto-state termina con éxito, o el error con su detalle.
    property bool lastSaveOk: true
    property string lastSaveError: ""
    property string lastSaveTarget: ""
    property int saveRevision: 0
    property bool lastRicesSaveOk: true
    property string lastRicesSaveError: ""
    property bool lastStyleSaveOk: true
    property string lastStyleSaveError: ""

    // Rices personalizados (~/.config/kabuto/rices.json). profileRevision se
    // incrementa al cargar/guardar/borrar/actualizar rices para que Theme y
    // el editor se refresquen en caliente sin reiniciar la shell.
    readonly property string ricesPath: root.configDir + "/rices.json"
    property var customProfiles: []
    // Overrides de perfiles integrados (id builtin -> perfil saneado). Se
    // guardan en rices.json junto a rices y se aplican al catálogo en caliente.
    property var builtinOverrides: ({})
    property int profileRevision: 0
    property bool ricesLoaded: false
    property bool ricesCorrupt: false
    property bool ricesDirty: false
    property bool ricesWriting: false
    property var ricesExtra: ({})
    property string lastRicesPayload: ""
    property string inflightRicesPayload: ""
    readonly property bool ricesSaving: root.ricesDirty || root.ricesWriting
        || ricesWriter.running || ricesSaveTimer.running || ricesRetryTimer.running
    readonly property bool saving: root.savePending || writer.running
        || root.ricesSaving

    readonly property var profiles: {
        const revision = root.profileRevision;
        const own = root.customProfiles;
        return StyleProfiles.ids();
    }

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

    // Fuente de paleta del perfil activo: "profile" usa los colores del
    // propio perfil, "active" deriva de la paleta activa de la shell y
    // "wallpaper" de la paleta extraída del fondo (con caída a la activa).
    // Se persiste en el override del integrado o en el rice, sin tocar
    // style.json ni la fuente global accent/wallpaper.
    function setProfilePaletteMode(value) {
        const mode = String(value === undefined || value === null ? "" : value)
            .trim().toLowerCase();
        if (StyleProfiles.PALETTE_MODES.indexOf(mode) === -1)
            return false;
        if (!StyleProfiles.isValidId(root.profile))
            return false;
        const activeId = StyleProfiles.normalizeId(root.profile);
        if (StyleProfiles.isBuiltinId(activeId))
            return root.saveProfileOverride({
                id: activeId,
                paletteMode: mode
            });
        if (StyleProfiles.isCustomId(activeId))
            return root.saveRice({
                id: activeId,
                paletteMode: mode
            });
        return false;
    }

    function normalizeIconStyle(value) {
        const key = String(value === undefined || value === null ? "" : value)
            .trim().toLowerCase();
        return root.iconStyleOptions.indexOf(key) === -1 ? "auto" : key;
    }

    function normalizeTextureOpacity(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return 0.68;
        return Math.round(Math.max(0.05, Math.min(1.0, number)) * 100) / 100;
    }

    function setTextureSource(value) {
        const next = TextureMedia.cleanText(value);
        root.texturePickError = "";
        if (root.textureSource === next)
            return true;
        root.textureSource = next;
        return true;
    }

    function clearTextureSource() {
        return root.setTextureSource("");
    }

    function setTextureOpacity(value) {
        const next = root.normalizeTextureOpacity(value);
        if (Math.abs(root.textureOpacity - next) < 0.001)
            return true;
        root.textureOpacity = next;
        return true;
    }

    // Abre el selector nativo de archivos (kdialog en Plasma, zenity como
    // respaldo) para elegir una imagen, GIF o vídeo local como textura.
    // Antes de lanzar el diálogo se cierran los overlays/menús de la shell
    // con kabuto-shell-ipc: sus superficies layer-shell (Top/Overlay) quedan
    // por encima del diálogo nativo y le robarían el foco. Cerrar Configs
    // descarga el panel, pero ThemeStyle es singleton y su Process sigue
    // vivo: al volver del diálogo la textura se aplica y persiste aunque el
    // panel haya quedado cerrado.
    function chooseTextureFile() {
        if (texturePicker.running)
            return false;
        root.texturePickError = "";
        const start = root.homeDir || "/";
        texturePicker.command = [
            "bash", "-c",
            // Best-effort y secuencial: si kabuto-shell-ipc falta o falla, el
            // selector se abre igual; la espera deja que KWin desmapee los
            // overlays antes de que el diálogo pida el foco.
            'if command -v kabuto-shell-ipc >/dev/null 2>&1; then kabuto-shell-ipc overlays close >/dev/null 2>&1 || true; sleep 0.25; fi; ' +
            'if command -v kdialog >/dev/null 2>&1; then exec kdialog --title "Elegir textura" --getopenfilename "$1" "Imágenes y vídeos (*.png *.jpg *.jpeg *.webp *.gif *.svg *.avif *.mp4 *.webm *.mkv *.mov *.m4v *.avi *.ogv *.mpg *.mpeg);;Todos los archivos (*)"; fi; ' +
            'if command -v zenity >/dev/null 2>&1; then exec zenity --file-selection --title="Elegir textura" --filename="$1/"; fi; ' +
            'exit 127',
            "bash",
            start
        ];
        texturePicker.running = true;
        return true;
    }

    function handleTexturePicked(exitCode, output) {
        if (exitCode === 0) {
            const chosen = TextureMedia.cleanText(output);
            if (chosen.length > 0)
                root.setTextureSource(chosen);
        } else if (exitCode === 127) {
            root.texturePickError =
                "No hay selector de archivos disponible (kdialog o zenity).";
        }
    }

    // ── Preparación cacheada de la textura (kabuto-texture) ──────────────
    // Sólo se preparan fuentes locales; los enlaces remotos, data: y las
    // fuentes vacías siguen con el fallback directo de TextureMedia. El
    // debounce lanza primero `poster` (primer fotograma) y, al terminar,
    // `prepare` (imagen fija o atlas); un póster ausente o un binario que
    // aún no existe (exit 127) nunca bloquean la preparación posterior.
    function resetTextureCacheFields() {
        root.textureCachedPath = "";
        root.textureCachedKind = "";
        root.textureCachedAtlas = false;
        root.textureCachedFrames = 1;
        root.textureCachedFps = 0;
        root.textureCachedColumns = 1;
        root.textureCachedRows = 1;
        root.textureCachedTileWidth = 0;
        root.textureCachedTileHeight = 0;
        root.textureCachedDurationMs = 0;
        root.texturePosterPath = "";
    }

    function handleTextureSourceChanged() {
        root.resetTextureCacheFields();
        root.textureCacheDoneKey = "";
        root.textureCacheError = "";
        texturePrepTimer.stop();
        if (!texturePrep.running && !texturePoster.running)
            root.textureCachePreparing = false;
        const local = TextureMedia.localPath(root.resolvedTextureSource);
        if (local.length === 0)
            return;
        texturePrepTimer.restart();
    }

    // Lanza el póster de la fuente local actual. Devuelve false si ya hay
    // un póster o una preparación en marcha para esta fuente.
    function prepareTexturePosterNow() {
        const source = root.resolvedTextureSource;
        const local = TextureMedia.localPath(source);
        if (local.length === 0) {
            root.resetTextureCacheFields();
            root.textureCacheDoneKey = "";
            if (!texturePrep.running && !texturePoster.running)
                root.textureCachePreparing = false;
            return false;
        }
        if (root.textureCacheDoneKey === source
                || texturePoster.running || texturePrep.running)
            return false;
        root.textureCachePreparing = true;
        texturePoster.requestKey = source;
        texturePoster.output = "";
        texturePoster.command = [
            "kabuto-texture", "poster", local,
            "--cache", root.paletteCacheDir
        ];
        texturePoster.running = true;
        return true;
    }

    function prepareTextureNow() {
        const source = root.resolvedTextureSource;
        const local = TextureMedia.localPath(source);
        if (local.length === 0) {
            root.resetTextureCacheFields();
            root.textureCacheDoneKey = "";
            if (!texturePrep.running && !texturePoster.running)
                root.textureCachePreparing = false;
            return;
        }
        if (root.textureCacheDoneKey === source || texturePrep.running)
            return;
        root.textureCacheError = "";
        root.textureCachePreparing = true;
        texturePrep.requestKey = source;
        texturePrep.output = "";
        texturePrep.command = [
            "kabuto-texture", "prepare", local,
            "--cache", root.paletteCacheDir
        ];
        texturePrep.running = true;
    }

    function parseTexturePrepareOutput(output) {
        const text = String(output === undefined || output === null
            ? "" : output).trim();
        if (text.length === 0)
            return null;
        try {
            return JSON.parse(text);
        } catch (firstError) {
            const lines = text.split(/\r?\n/);
            for (let i = lines.length - 1; i >= 0; --i) {
                const line = lines[i].trim();
                if (line.length === 0 || line.charAt(0) !== "{")
                    continue;
                try {
                    return JSON.parse(line);
                } catch (lineError) {
                    // sigue con la línea anterior
                }
            }
            return null;
        }
    }

    function applyTexturePoster(exitCode, output, requestKey) {
        const currentSource = root.resolvedTextureSource;
        if (requestKey === currentSource && exitCode === 0) {
            const parsed = root.parseTexturePrepareOutput(output);
            // `poster` devuelve su PNG en `path` (y también en `poster`); se
            // acepta el campo dedicado primero y se conserva `path` como
            // respaldo retrocompatible con respuestas antiguas.
            let posterValue = "";
            if (parsed && parsed.ok === true) {
                if (typeof parsed.poster === "string"
                        && parsed.poster.length > 0)
                    posterValue = parsed.poster;
                else if (typeof parsed.path === "string"
                        && parsed.path.length > 0)
                    posterValue = parsed.path;
            }
            const url = TextureMedia.fileUrl(posterValue);
            if (url.length > 0)
                root.texturePosterPath = url;
        }
        // En cuanto el póster termina (haya salido bien, mal o con 127 por
        // binario ausente) se lanza la preparación si la fuente sigue siendo
        // la actual; si cambió, sólo se relanza la nueva (póster primero).
        if (requestKey === currentSource) {
            if (!texturePrep.running
                    && root.textureCacheDoneKey !== currentSource)
                root.prepareTextureNow();
        } else {
            const nextLocal = TextureMedia.localPath(root.resolvedTextureSource);
            if (nextLocal.length > 0
                    && root.textureCacheDoneKey !== root.resolvedTextureSource
                    && !texturePoster.running && !texturePrep.running)
                root.prepareTexturePosterNow();
        }
        const nextLocal = TextureMedia.localPath(root.resolvedTextureSource);
        if (nextLocal.length === 0
                && !texturePrep.running && !texturePoster.running)
            root.textureCachePreparing = false;
    }

    function applyTexturePreparation(exitCode, output, requestKey) {
        const currentSource = root.resolvedTextureSource;
        root.textureCachePreparing = false;
        let parsed = null;
        if (requestKey === currentSource && exitCode === 0) {
            parsed = root.parseTexturePrepareOutput(output);
            const url = parsed && parsed.ok === true
                && typeof parsed.path === "string"
                ? TextureMedia.fileUrl(parsed.path) : "";
            if (url.length > 0) {
                root.textureCachedPath = url;
                root.textureCachedKind = typeof parsed.kind === "string"
                    ? parsed.kind : "";
                root.textureCachedAtlas = parsed.atlas === true;
                root.textureCachedFrames = Math.max(1,
                    Math.floor(Number(parsed.frames) || 1));
                root.textureCachedFps = Math.max(0, Number(parsed.fps) || 0);
                root.textureCachedColumns = Math.max(1,
                    Math.floor(Number(parsed.columns) || 1));
                root.textureCachedRows = Math.max(1,
                    Math.floor(Number(parsed.rows) || 1));
                root.textureCachedTileWidth = Math.max(0,
                    Math.floor(Number(parsed.width) || 0));
                root.textureCachedTileHeight = Math.max(0,
                    Math.floor(Number(parsed.height) || 0));
                root.textureCachedDurationMs = Math.max(0,
                    Math.floor(Number(parsed.durationMs) || 0));
                root.textureAtlasEpochMs = Date.now();
                // `prepare` también expone el póster ya cacheado; se aplica
                // si el paso previo de `poster` no llegó a traerlo.
                if (root.texturePosterPath.length === 0
                        && parsed && typeof parsed.poster === "string"
                        && parsed.poster.length > 0) {
                    const posterUrl = TextureMedia.fileUrl(parsed.poster);
                    if (posterUrl.length > 0)
                        root.texturePosterPath = posterUrl;
                }
                root.textureCacheError = "";
                root.textureCacheDoneKey = currentSource;
            } else {
                // Sin atlas utilizable el póster deja de servir: vuelve el
                // decodificador directo del original, como anuncia el error.
                root.resetTextureCacheFields();
                root.textureCacheError =
                    "No se pudo preparar la textura; se usa el original.";
                root.textureCacheDoneKey = currentSource;
            }
        } else if (requestKey === currentSource) {
            root.resetTextureCacheFields();
            if (exitCode !== 127)
                root.textureCacheError =
                    "No se pudo preparar la textura; se usa el original.";
            root.textureCacheDoneKey = currentSource;
        }
        // Si la fuente cambió mientras el proceso estaba en marcha, se
        // relanza la nueva al terminar (los resultados obsoletos se ignoran):
        // primero su póster y después su preparación.
        const nextLocal = TextureMedia.localPath(root.resolvedTextureSource);
        if (nextLocal.length > 0
                && root.textureCacheDoneKey !== root.resolvedTextureSource) {
            if (!texturePoster.running && !texturePrep.running)
                root.prepareTexturePosterNow();
            else
                texturePrepTimer.restart();
        } else if (nextLocal.length === 0 && !texturePrep.running
                && !texturePoster.running) {
            root.textureCachePreparing = false;
        }
    }

    function setIconStyle(value) {
        const key = String(value === undefined || value === null ? "" : value)
            .trim().toLowerCase();
        if (root.iconStyleOptions.indexOf(key) === -1)
            return false;
        if (root.iconStyle === key)
            return true;
        root.iconStyle = key;
        return true;
    }

    // ── Rices personalizados ─────────────────────────────────────────────
    // Los datos de rices.json/estilo son objetos JS planos; estas copias y
    // fusiones evitan tocar las referencias internas de StyleProfiles y
    // descartan claves de prototipo.
    function copyPlain(value) {
        if (value === null || typeof value !== "object")
            return value;
        if (Array.isArray(value)) {
            const list = [];
            for (let i = 0; i < value.length; ++i)
                list.push(root.copyPlain(value[i]));
            return list;
        }
        const out = {};
        const keys = Object.keys(value);
        for (let k = 0; k < keys.length; ++k) {
            const key = keys[k];
            if (key === "__proto__" || key === "constructor"
                    || key === "prototype")
                continue;
            out[key] = root.copyPlain(value[key]);
        }
        return out;
    }

    function mergePartial(base, patch) {
        if (patch === null || typeof patch !== "object" || Array.isArray(patch))
            return root.copyPlain(patch);
        const out = base !== null && typeof base === "object"
            && !Array.isArray(base) ? root.copyPlain(base) : {};
        const keys = Object.keys(patch);
        for (let i = 0; i < keys.length; ++i) {
            const key = keys[i];
            if (key === "__proto__" || key === "constructor"
                    || key === "prototype")
                continue;
            const value = patch[key];
            if (value !== null && typeof value === "object"
                    && !Array.isArray(value)
                    && out[key] !== null && typeof out[key] === "object"
                    && !Array.isArray(out[key]))
                out[key] = root.mergePartial(out[key], value);
            else
                out[key] = root.copyPlain(value);
        }
        return out;
    }

    function isCustomProfile(id) {
        return StyleProfiles.isCustomId(id);
    }

    function hasProfileOverride(id) {
        if (typeof id !== "string")
            return false;
        const key = id.trim().toLowerCase();
        if (!StyleProfiles.isBuiltinId(key))
            return false;
        const normalized = StyleProfiles.normalizeId(key);
        const map = root.builtinOverrides;
        if (map === null || typeof map !== "object")
            return false;
        return Object.prototype.hasOwnProperty.call(map, normalized)
            && map[normalized] !== null
            && typeof map[normalized] === "object";
    }

    function valuesEqual(first, second) {
        if (first === second)
            return true;
        if (first === null || second === null
                || typeof first !== "object" || typeof second !== "object")
            return false;
        const firstArray = Array.isArray(first);
        const secondArray = Array.isArray(second);
        if (firstArray !== secondArray)
            return false;
        if (firstArray) {
            if (first.length !== second.length)
                return false;
            for (let i = 0; i < first.length; ++i) {
                if (!root.valuesEqual(first[i], second[i]))
                    return false;
            }
            return true;
        }
        const firstKeys = Object.keys(first);
        const secondKeys = Object.keys(second);
        if (firstKeys.length !== secondKeys.length)
            return false;
        for (let k = 0; k < firstKeys.length; ++k) {
            const key = firstKeys[k];
            if (!Object.prototype.hasOwnProperty.call(second, key)
                    || !root.valuesEqual(first[key], second[key]))
                return false;
        }
        return true;
    }

    function customProfileById(id) {
        const key = typeof id === "string" ? id.trim().toLowerCase() : "";
        const list = root.customProfiles || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === key)
                return list[i];
        }
        return null;
    }

    function applyCustomList(list, bump) {
        StyleProfiles.setCustomProfiles(list);
        root.customProfiles = StyleProfiles.customProfiles();
        if (bump)
            root.profileRevision = root.profileRevision + 1;
    }

    function applyBuiltinOverrideMap(map, bump) {
        StyleProfiles.setBuiltinOverrides(map || {});
        root.builtinOverrides = StyleProfiles.builtinOverrides();
        if (bump)
            root.profileRevision = root.profileRevision + 1;
    }

    function reconcileProfile(baseHint) {
        if (!root.loaded || !root.ricesLoaded)
            return false;
        const current = typeof root.profile === "string"
            ? root.profile.trim().toLowerCase() : "";
        if (StyleProfiles.isValidId(current)) {
            const normalized = StyleProfiles.normalizeId(current);
            if (root.profile !== normalized) {
                root.syncing = true;
                root.profile = normalized;
                root.syncing = false;
            }
            return true;
        }
        const wasRice = StyleProfiles.isRiceId(current);
        let fallback = "kabuto";
        if (typeof baseHint === "string"
                && StyleProfiles.isBuiltinId(baseHint))
            fallback = StyleProfiles.normalizeId(baseHint);
        root.syncing = true;
        root.profile = fallback;
        root.syncing = false;
        if (wasRice)
            root.save();
        return false;
    }

    function ricesPayload() {
        const out = {};
        const extra = root.ricesExtra !== null
            && typeof root.ricesExtra === "object"
            && !Array.isArray(root.ricesExtra) ? root.ricesExtra : {};
        const keys = Object.keys(extra);
        for (let i = 0; i < keys.length; ++i) {
            const key = keys[i];
            if (key === "version" || key === "rices" || key === "overrides"
                    || key === "__proto__" || key === "constructor"
                    || key === "prototype")
                continue;
            out[key] = extra[key];
        }
        out.version = 1;
        out.rices = root.customProfiles;
        const overrides = root.builtinOverrides !== null
            && typeof root.builtinOverrides === "object"
            && !Array.isArray(root.builtinOverrides)
            ? root.builtinOverrides : {};
        if (Object.keys(overrides).length > 0)
            out.overrides = overrides;
        return JSON.stringify(out);
    }

    // Forma canónica para detectar el eco de nuestra propia escritura:
    // kabuto-state reemplaza el fichero re-codificando el JSON (claves de
    // mapa en orden alfabético), así que el texto en disco nunca es el
    // `JSON.stringify` de JS. Se compara siempre JSON parseado y
    // re-serializado con claves ordenadas (los arrays conservan su orden).
    // Si el texto no parsea devuelve "" y nunca casa con un payload guardado.
    function canonicalRicesValue(value) {
        if (Array.isArray(value)) {
            const items = [];
            for (let i = 0; i < value.length; ++i)
                items.push(root.canonicalRicesValue(value[i]));
            return items;
        }
        if (value !== null && typeof value === "object") {
            const out = {};
            const keys = Object.keys(value).sort();
            for (let i = 0; i < keys.length; ++i)
                out[keys[i]] = root.canonicalRicesValue(value[keys[i]]);
            return out;
        }
        return value;
    }

    function canonicalRicesText(text) {
        const raw = String(text === undefined || text === null ? "" : text).trim();
        if (raw.length === 0)
            return "";
        try {
            return JSON.stringify(root.canonicalRicesValue(JSON.parse(raw)));
        } catch (error) {
            return "";
        }
    }

    function scheduleRicesSave() {
        if (!root.ricesLoaded)
            return;
        root.ricesDirty = true;
        ricesSaveTimer.restart();
    }

    function flushRices() {
        if (!root.ricesLoaded || !root.ricesDirty)
            return;
        if (ricesWriter.running) {
            root.ricesWriting = true;
            return;
        }
        const payload = root.ricesPayload();
        const canonical = root.canonicalRicesText(payload);
        if (root.lastRicesPayload.length > 0
                && canonical.length > 0
                && canonical === root.lastRicesPayload) {
            root.ricesDirty = false;
            return;
        }
        root.ricesDirty = false;
        root.ricesWriting = true;
        root.inflightRicesPayload = canonical;
        ricesWriter.command = [
            "kabuto-state", "replace", root.ricesPath
        ];
        ricesWriter.ricesStdinPayload = payload;
        ricesWriter.stdinEnabled = true;
        ricesWriter.running = true;
    }

    function markRicesMissing() {
        if (!root.ricesLoaded) {
            StyleProfiles.setCustomProfiles([]);
            StyleProfiles.setBuiltinOverrides({});
            root.customProfiles = [];
            root.builtinOverrides = ({});
            root.ricesExtra = ({});
            root.ricesLoaded = true;
            root.ricesCorrupt = false;
            root.profileRevision = root.profileRevision + 1;
        }
        root.reconcileProfile();
    }

    function applyRicesText(text) {
        const raw = String(text === undefined || text === null ? "" : text);
        const trimmed = raw.trim();
        // Comparación canónica: kabuto-state re-codifica al escribir, así que
        // el eco se detecta parseando y ordenando claves, no por texto.
        const canonical = root.canonicalRicesText(trimmed);
        if (root.ricesWriting && canonical.length > 0
                && canonical === root.inflightRicesPayload) {
            root.ricesLoaded = true;
            root.reconcileProfile();
            return;
        }
        if (root.lastRicesPayload.length > 0
                && canonical.length > 0
                && canonical === root.lastRicesPayload) {
            root.ricesLoaded = true;
            root.reconcileProfile();
            return;
        }
        if (root.ricesDirty) {
            root.ricesLoaded = true;
            root.reconcileProfile();
            return;
        }
        let parsed;
        try {
            parsed = trimmed.length > 0 ? JSON.parse(trimmed) : undefined;
        } catch (error) {
            parsed = undefined;
        }
        let validShape = false;
        let list = [];
        let overrideInput = {};
        let extra = {};
        if (Array.isArray(parsed)) {
            validShape = true;
            list = parsed;
        } else if (parsed !== null && typeof parsed === "object") {
            const overridesValue = parsed.overrides;
            const overridesValid = overridesValue === undefined
                || (overridesValue !== null && typeof overridesValue === "object"
                    && !Array.isArray(overridesValue));
            if ((parsed.rices === undefined || Array.isArray(parsed.rices))
                    && overridesValid) {
                validShape = true;
                list = Array.isArray(parsed.rices) ? parsed.rices : [];
                overrideInput = overridesValid && overridesValue !== undefined
                    && overridesValue !== null ? overridesValue : {};
                const keys = Object.keys(parsed);
                for (let i = 0; i < keys.length; ++i) {
                    const key = keys[i];
                    if (key === "version" || key === "rices"
                            || key === "overrides" || key === "__proto__"
                            || key === "constructor" || key === "prototype")
                        continue;
                    extra[key] = parsed[key];
                }
            }
        }
        if (!validShape) {
            root.ricesCorrupt = true;
            if (!root.ricesLoaded) {
                StyleProfiles.setCustomProfiles([]);
                StyleProfiles.setBuiltinOverrides({});
                root.customProfiles = [];
                root.builtinOverrides = ({});
                root.ricesExtra = ({});
                root.ricesLoaded = true;
                root.profileRevision = root.profileRevision + 1;
            }
            root.reconcileProfile();
            return;
        }
        const wasLoaded = root.ricesLoaded;
        // Si el rice activo desaparece del archivo externo, recordamos su
        // baseProfile para caer a un perfil válido en vez de a kabuto a ciegas.
        let removedBase = "";
        const activeId = typeof root.profile === "string"
            ? root.profile.trim().toLowerCase() : "";
        if (StyleProfiles.isCustomId(activeId)) {
            const activeInfo = StyleProfiles.profile(activeId);
            if (activeInfo && typeof activeInfo.baseProfile === "string"
                    && StyleProfiles.isBuiltinId(activeInfo.baseProfile))
                removedBase = StyleProfiles.normalizeId(activeInfo.baseProfile);
        }
        StyleProfiles.setCustomProfiles(list);
        StyleProfiles.setBuiltinOverrides(overrideInput);
        const next = StyleProfiles.customProfiles();
        const nextOverrides = StyleProfiles.builtinOverrides();
        const changed = JSON.stringify(next) !== JSON.stringify(root.customProfiles)
            || JSON.stringify(nextOverrides)
                !== JSON.stringify(root.builtinOverrides || {});
        root.customProfiles = next;
        root.builtinOverrides = nextOverrides;
        root.ricesExtra = extra;
        root.ricesCorrupt = false;
        root.ricesLoaded = true;
        root.lastRicesPayload = canonical;
        if (!wasLoaded || changed)
            root.profileRevision = root.profileRevision + 1;
        root.reconcileProfile(removedBase);
    }

    function createRice(baseId, name, kanji, description) {
        const requested = typeof baseId === "string" ? baseId : "kabuto";
        const sourceId = StyleProfiles.isValidId(requested)
            ? StyleProfiles.normalizeId(requested) : "kabuto";
        const sourceInfo = StyleProfiles.profile(sourceId);
        let baseKey = sourceId;
        let fields = {};
        if (!StyleProfiles.isBuiltinId(sourceId)) {
            baseKey = typeof sourceInfo.baseProfile === "string"
                && StyleProfiles.isBuiltinId(sourceInfo.baseProfile)
                ? StyleProfiles.normalizeId(sourceInfo.baseProfile) : "kabuto";
            fields = root.copyPlain(sourceInfo);
        }
        const id = StyleProfiles.nextRiceId(baseKey);
        fields.id = id;
        fields.baseProfile = baseKey;
        fields.name = typeof name === "string" && name.trim().length > 0
            ? name : (sourceInfo.name + " Rice");
        fields.kanji = typeof kanji === "string" && kanji.trim().length > 0
            ? kanji : sourceInfo.kanji;
        fields.description = typeof description === "string"
            && description.trim().length > 0
            ? description : ("Copia personalizada de " + sourceInfo.name + ".");
        const created = StyleProfiles.createRiceProfile(baseKey, id, fields);
        if (!created)
            return "";
        const list = root.copyPlain(root.customProfiles || []);
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === created.id) {
                list[i] = created;
                root.applyCustomList(list, true);
                root.setProfile(created.id);
                root.scheduleRicesSave();
                return created.id;
            }
        }
        list.push(created);
        root.applyCustomList(list, true);
        root.setProfile(created.id);
        root.scheduleRicesSave();
        return created.id;
    }

    // Guarda un override de un perfil integrado conservando su mismo id y sin
    // crear un rice ni cambiar el perfil activo. Acepta un perfil completo o
    // un parche parcial ({ id, crt }, { id, colors }, ...): se fusiona con el
    // override existente (o con el original de fábrica) antes de sanear.
    function saveProfileOverride(profile) {
        if (profile === null || typeof profile !== "object"
                || Array.isArray(profile))
            return false;
        if (typeof profile.id !== "string")
            return false;
        const key = profile.id.trim().toLowerCase();
        if (!StyleProfiles.isBuiltinId(key))
            return false;
        const id = StyleProfiles.normalizeId(key);
        const existing = root.hasProfileOverride(id)
            ? (root.builtinOverrides || {})[id] : null;
        const base = existing !== null && existing !== undefined
            ? existing : StyleProfiles.factoryProfile(id);
        if (!base)
            return false;
        const merged = root.mergePartial(base, profile);
        merged.id = id;
        const sanitized = StyleProfiles.sanitizeBuiltinOverride(merged, id);
        if (!sanitized)
            return false;
        const factory = StyleProfiles.factoryProfile(id);
        const normalizedFactory = factory
            ? StyleProfiles.sanitizeBuiltinOverride(factory, id) : null;
        const map = root.copyPlain(root.builtinOverrides || {});
        if (normalizedFactory && root.valuesEqual(sanitized, normalizedFactory))
            delete map[id];
        else
            map[id] = sanitized;
        const previous = root.builtinOverrides || {};
        if (root.valuesEqual(previous, map))
            return true;
        root.applyBuiltinOverrideMap(map, true);
        root.scheduleRicesSave();
        return true;
    }

    function resetProfileOverride(id) {
        if (typeof id !== "string")
            return false;
        const key = id.trim().toLowerCase();
        if (!StyleProfiles.isBuiltinId(key))
            return false;
        const normalized = StyleProfiles.normalizeId(key);
        if (!root.hasProfileOverride(normalized))
            return false;
        const map = root.copyPlain(root.builtinOverrides || {});
        delete map[normalized];
        root.applyBuiltinOverrideMap(map, true);
        root.scheduleRicesSave();
        return true;
    }

    function saveRice(profile) {
        if (profile === null || typeof profile !== "object"
                || Array.isArray(profile))
            return false;
        if (typeof profile.id !== "string")
            return false;
        const id = profile.id.trim().toLowerCase();
        if (StyleProfiles.isBuiltinId(id))
            return root.saveProfileOverride(profile);
        if (!StyleProfiles.isRiceId(id) || StyleProfiles.isBuiltinId(id))
            return false;
        const existing = root.customProfileById(id);
        let candidate;
        if (existing) {
            candidate = root.mergePartial(existing, profile);
            candidate.id = id;
            if (typeof candidate.baseProfile !== "string")
                candidate.baseProfile = existing.baseProfile || "kabuto";
        } else {
            candidate = root.copyPlain(profile);
            candidate.id = id;
            if (typeof candidate.baseProfile !== "string"
                    || !StyleProfiles.isBuiltinId(candidate.baseProfile))
                candidate.baseProfile = "kabuto";
        }
        const sanitized = StyleProfiles.sanitizeCustomProfile(candidate,
            candidate.baseProfile || "kabuto");
        if (!sanitized || sanitized.id !== id)
            return false;
        const list = root.copyPlain(root.customProfiles || []);
        let replaced = false;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === id) {
                list[i] = sanitized;
                replaced = true;
                break;
            }
        }
        if (!replaced)
            list.push(sanitized);
        root.applyCustomList(list, true);
        root.scheduleRicesSave();
        return true;
    }

    function deleteRice(id) {
        if (typeof id !== "string")
            return false;
        const key = id.trim().toLowerCase();
        if (!StyleProfiles.isCustomId(key))
            return false;
        const info = StyleProfiles.profile(key);
        const active = root.profile === key;
        let fallback = "kabuto";
        if (info && typeof info.baseProfile === "string"
                && StyleProfiles.isBuiltinId(info.baseProfile))
            fallback = StyleProfiles.normalizeId(info.baseProfile);
        const list = [];
        const current = root.customProfiles || [];
        for (let i = 0; i < current.length; ++i) {
            if (current[i] && current[i].id !== key)
                list.push(root.copyPlain(current[i]));
        }
        root.syncing = true;
        if (active)
            root.profile = fallback;
        root.applyCustomList(list, true);
        root.syncing = false;
        if (active)
            root.save();
        root.scheduleRicesSave();
        return true;
    }

    function resetRice(id) {
        if (typeof id !== "string")
            return false;
        const key = id.trim().toLowerCase();
        if (StyleProfiles.isBuiltinId(key))
            return root.resetProfileOverride(key);
        if (!StyleProfiles.isCustomId(key))
            return false;
        const current = root.customProfileById(key);
        if (!current)
            return false;
        let baseKey = "kabuto";
        if (typeof current.baseProfile === "string"
                && StyleProfiles.isBuiltinId(current.baseProfile))
            baseKey = StyleProfiles.normalizeId(current.baseProfile);
        // Restablecer un rice parte del perfil de fábrica, no del override
        // activo del integrado base: así no hereda ediciones ajenas.
        const baseFactory = StyleProfiles.factoryProfile(baseKey);
        if (!baseFactory)
            return false;
        const fresh = StyleProfiles.sanitizeCustomProfile({
            id: key,
            name: current.name,
            kanji: current.kanji,
            description: current.description,
            baseProfile: baseKey
        }, baseKey, baseFactory);
        if (!fresh)
            return false;
        const list = root.copyPlain(root.customProfiles || []);
        let replaced = false;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === key) {
                list[i] = fresh;
                replaced = true;
                break;
            }
        }
        if (!replaced)
            return false;
        root.applyCustomList(list, true);
        root.scheduleRicesSave();
        return true;
    }

    function setCrtOption(key, value) {
        if (StyleProfiles.CRT_KEYS.indexOf(key) === -1)
            return false;
        if (!StyleProfiles.isValidId(root.profile))
            return false;
        const activeId = StyleProfiles.normalizeId(root.profile);
        const info = StyleProfiles.profile(activeId);
        if (!info)
            return false;
        const currentCrt = StyleProfiles.crtOf(info);
        const patch = {};
        patch[key] = value;
        const nextCrt = StyleProfiles.normalizeCrt(
            root.mergePartial(currentCrt, patch), currentCrt);
        if (!StyleProfiles.isCustomId(activeId)) {
            if (!StyleProfiles.isBuiltinId(activeId))
                return false;
            return root.saveProfileOverride({
                id: activeId,
                crt: nextCrt
            });
        }
        const customBase = typeof info.baseProfile === "string"
            && StyleProfiles.isBuiltinId(info.baseProfile)
            ? StyleProfiles.factoryProfile(StyleProfiles.normalizeId(info.baseProfile))
            : null;
        const updated = StyleProfiles.sanitizeCustomProfile(
            root.mergePartial(info, { crt: nextCrt }),
            info.baseProfile || "kabuto",
            customBase || undefined);
        if (!updated)
            return false;
        const list = root.copyPlain(root.customProfiles || []);
        let replaced = false;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === activeId) {
                list[i] = updated;
                replaced = true;
                break;
            }
        }
        if (!replaced)
            list.push(updated);
        root.applyCustomList(list, true);
        root.scheduleRicesSave();
        return true;
    }

    function resetCrt() {
        if (!StyleProfiles.isValidId(root.profile))
            return false;
        const activeId = StyleProfiles.normalizeId(root.profile);
        if (StyleProfiles.isBuiltinId(activeId)) {
            if (!root.hasProfileOverride(activeId))
                return false;
            const factory = StyleProfiles.factoryProfile(activeId);
            if (!factory)
                return false;
            const factoryCrt = StyleProfiles.crtOf(factory);
            return root.saveProfileOverride({
                id: activeId,
                crt: factoryCrt
            });
        }
        if (!StyleProfiles.isCustomId(activeId))
            return false;
        const info = StyleProfiles.profile(activeId);
        if (!info)
            return false;
        let baseKey = "kabuto";
        if (typeof info.baseProfile === "string"
                && StyleProfiles.isBuiltinId(info.baseProfile))
            baseKey = StyleProfiles.normalizeId(info.baseProfile);
        // El CRT de fábrica del base, no el del override activo.
        const baseFactory = StyleProfiles.factoryProfile(baseKey);
        if (!baseFactory)
            return false;
        const baseCrt = StyleProfiles.crtOf(baseFactory);
        const updated = StyleProfiles.sanitizeCustomProfile(
            root.mergePartial(info, { crt: baseCrt }), baseKey,
            baseFactory);
        if (!updated)
            return false;
        const list = root.copyPlain(root.customProfiles || []);
        let replaced = false;
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].id === activeId) {
                list[i] = updated;
                replaced = true;
                break;
            }
        }
        if (!replaced)
            return false;
        root.applyCustomList(list, true);
        root.scheduleRicesSave();
        return true;
    }

    function normalizeShapeBar(value) {
        if (value === "band")
            return "bezel";
        if (value === "capsule")
            return "island";
        return value;
    }

    function normalizeShapeDock(value) {
        if (value === "island")
            return "floating";
        if (value === "capsule")
            return "pill";
        if (value === "band")
            return "bezel";
        return value;
    }

    function normalizeShapeNotch(value) {
        if (value === "band")
            return "tab";
        if (value === "capsule")
            return "island";
        return value;
    }

    function setShapeBar(value) {
        if (value === "band")
            value = "bezel";
        if (value === "capsule")
            value = "island";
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
        if (value === "capsule")
            value = "pill";
        if (value === "band")
            value = "bezel";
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
        if (value === "band")
            value = "tab";
        if (value === "capsule")
            value = "island";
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

    function normalizeShellOpacity(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return 1.0;
        return Math.round(Math.max(0.4, Math.min(1.0, number)) * 100) / 100;
    }

    function setShellOpacity(value) {
        const wanted = root.normalizeShellOpacity(value);
        if (Math.abs(root.shellOpacity - wanted) < 0.001)
            return true;
        root.shellOpacity = wanted;
        return true;
    }

    function normalizeShellOutlineWidth(value) {
        const number = typeof value === "number" ? value : Number(value);
        if (value === null || value === undefined || value === ""
                || !isFinite(number))
            return 1.5;
        return Math.round(Math.max(1.0, Math.min(4.0, number)) * 2) / 2;
    }

    function normalizeShellOutlineColor(value) {
        if (typeof value !== "string")
            return "";
        const text = value.trim().toLowerCase();
        return /^#[0-9a-f]{6}$/.test(text) ? text : "";
    }

    function setShellOutline(value) {
        const next = value === true;
        if (root.shellOutline === next)
            return true;
        root.shellOutline = next;
        return true;
    }

    function setShellOutlineWidth(value) {
        const next = root.normalizeShellOutlineWidth(value);
        if (Math.abs(root.shellOutlineWidth - next) < 0.001)
            return true;
        root.shellOutlineWidth = next;
        return true;
    }

    function setShellOutlineColor(value) {
        const next = root.normalizeShellOutlineColor(value);
        if (root.shellOutlineColor === next)
            return true;
        root.shellOutlineColor = next;
        return true;
    }

    function setShape(bar, dock, corners) {
        if (bar === "band")
            bar = "bezel";
        if (bar === "capsule")
            bar = "island";
        if (dock === "island")
            dock = "floating";
        if (dock === "capsule")
            dock = "pill";
        if (dock === "band")
            dock = "bezel";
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
        root.syncing = true;
        root.autoStyle = value;
        if (value)
            root.applyAutoStyle();
        root.syncing = false;
        root.save();
    }

    // Centraliza el resultado de ambos writers: sólo un exitCode 0 confirma el
    // guardado; si falla se conserva el stderr (o un mensaje con el código).
    function reportSaveResult(target, exitCode, detail) {
        const ok = exitCode === 0;
        const clean = String(detail === undefined || detail === null
            ? "" : detail).trim();
        const message = ok ? "" : (clean.length > 0 ? clean
            : "kabuto-state terminó con código " + exitCode);
        root.lastSaveTarget = target;
        root.lastSaveOk = ok;
        root.lastSaveError = message;
        if (target === "rices") {
            root.lastRicesSaveOk = ok;
            root.lastRicesSaveError = message;
        } else {
            root.lastStyleSaveOk = ok;
            root.lastStyleSaveError = message;
        }
        root.saveRevision += 1;
    }

    function finishSave() {
        if (writer.running || !root.savePending)
            return;
        const payload = root.pendingSavePayload || "";
        root.savePending = false;
        root.pendingSavePayload = "";
        if (payload.length === 0) {
            root.save();
            return;
        }
        writer.command = [
            "kabuto-state", "merge", root.configPath, payload
        ];
        writer.running = true;
    }

    function save() {
        if (!root.loaded)
            return;

        const opacity = typeof root.shellOpacity === "number"
            && isFinite(root.shellOpacity)
            ? Math.round(Math.max(0.4, Math.min(1.0, root.shellOpacity)) * 100) / 100
            : 1.0;
        const iconStyle = (root.iconStyle === "line" || root.iconStyle === "pixel")
            ? root.iconStyle : "auto";
        const payload = "{\"style\":\"" + root.style + "\",\"auto\":"
            + (root.autoStyle ? "true" : "false")
            + ",\"profile\":\"" + root.profile
            + "\",\"paletteSource\":\"" + root.paletteSource
            + "\",\"iconStyle\":\"" + iconStyle
            + "\",\"shapeBar\":\"" + root.shapeBar
            + "\",\"shapeDock\":\"" + root.shapeDock
            + "\",\"shapeCorners\":\"" + root.shapeCorners
            + "\",\"shapeNotch\":\"" + root.shapeNotch
            + "\",\"screenCorners\":" + (root.screenCorners ? "true" : "false")
            + ",\"shellOpacity\":" + opacity.toFixed(2)
            + ",\"shellOutline\":" + (root.shellOutline ? "true" : "false")
            + ",\"shellOutlineWidth\":"
            + root.normalizeShellOutlineWidth(root.shellOutlineWidth)
            + ",\"shellOutlineColor\":"
            + JSON.stringify(root.shellOutlineColor || "")
            + ",\"textureSource\":" + JSON.stringify(root.textureSource || "")
            + ",\"textureOpacity\":"
            + root.normalizeTextureOpacity(root.textureOpacity).toFixed(2)
            + "}";
        if (writer.running) {
            root.savePending = true;
            root.pendingSavePayload = payload;
            return;
        }
        root.savePending = false;
        root.pendingSavePayload = "";
        writer.command = [
            "kabuto-state", "merge", root.configPath, payload
        ];
        writer.running = true;
    }

    onStyleChanged: if (!root.syncing) root.save()
    onAutoStyleChanged: if (!root.syncing) root.save()
    onProfileChanged: if (!root.syncing) root.save()
    onPaletteSourceChanged: if (!root.syncing) root.save()
    onIconStyleChanged: if (!root.syncing) root.save()
    onShapeBarChanged: if (!root.syncing) root.save()
    onShapeDockChanged: if (!root.syncing) root.save()
    onShapeCornersChanged: if (!root.syncing) root.save()
    onShapeNotchChanged: if (!root.syncing) root.save()
    onScreenCornersChanged: if (!root.syncing) root.save()
    onShellOpacityChanged: if (!root.syncing) root.save()
    onShellOutlineChanged: if (!root.syncing) root.save()
    onShellOutlineWidthChanged: if (!root.syncing) root.save()
    onShellOutlineColorChanged: if (!root.syncing) root.save()
    onTextureSourceChanged: if (!root.syncing) root.save()
    onTextureOpacityChanged: if (!root.syncing) root.save()
    onResolvedTextureSourceChanged: root.handleTextureSourceChanged()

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
            "kabuto-state", "ensure", root.configPath,
            '{"style":"material","profile":"kabuto","paletteSource":"accent"}'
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
            root.reportSaveResult("style", exitCode, detail);
            root.finishSave();
        }
    }

    Process {
        id: texturePicker
        property string output: ""
        stdout: StdioCollector {
            onStreamFinished: texturePicker.output = String(text || "")
        }
        onExited: (exitCode) => {
            root.handleTexturePicked(exitCode, texturePicker.output);
            texturePicker.output = "";
        }
    }

    Timer {
        id: texturePrepTimer
        interval: 180
        repeat: false
        onTriggered: {
            // Si un póster anterior sigue en marcha se espera a su fin: su
            // onExited relanza el póster de la fuente actual antes que nada.
            if (!root.prepareTexturePosterNow() && !texturePoster.running)
                root.prepareTextureNow();
        }
    }

    Process {
        id: texturePoster
        property string output: ""
        property string requestKey: ""
        stdout: StdioCollector {
            onStreamFinished: texturePoster.output = String(text || "")
        }
        onExited: (exitCode) => {
            const key = texturePoster.requestKey;
            const output = texturePoster.output;
            texturePoster.output = "";
            texturePoster.requestKey = "";
            root.applyTexturePoster(exitCode, output, key);
        }
    }

    Process {
        id: texturePrep
        property string output: ""
        property string requestKey: ""
        stdout: StdioCollector {
            onStreamFinished: texturePrep.output = String(text || "")
        }
        onExited: (exitCode) => {
            const key = texturePrep.requestKey;
            const output = texturePrep.output;
            texturePrep.output = "";
            texturePrep.requestKey = "";
            root.applyTexturePreparation(exitCode, output, key);
        }
    }

    FileView {
        id: file
        path: root.configPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        // Inline: bajo Kani la señal loaded puede llegar antes de que un
        // Connections hermano conecte y loaded quedaba false para siempre.
        onLoaded: root.onLoaded()

        JsonAdapter {
            id: adapter
            property string style: "material"
            property bool auto: false
            property string profile: "kabuto"
            property string paletteSource: "accent"
            property string iconStyle: "auto"
            property string shapeBar: "auto"
            property string shapeDock: "auto"
            property string shapeCorners: "auto"
            property string shapeNotch: "auto"
            property bool screenCorners: true
            property real shellOpacity: 1.0
            property bool shellOutline: false
            property real shellOutlineWidth: 1.5
            property string shellOutlineColor: ""
            property string textureSource: ""
            property real textureOpacity: 0.68
        }
    }

    function onLoaded() {
            // Mientras hay una escritura propia en vuelo o en cola, la
            // recarga puede traer el contenido anterior: no pisar el estado
            // optimista ni el payload pendiente.
            if (writer.running || root.savePending)
                return;
            // Se aplica en cada recarga, no sólo la primera vez: así los
            // cambios externos (CLI kabuto, edición de style.json) se ven en
            // caliente sin reiniciar y los guardados propios no generan bucles
            // porque asignan los mismos valores.
            root.syncing = true;
            root.style = root.styles.indexOf(adapter.style) === -1
                ? "material"
                : adapter.style;
            root.autoStyle = adapter.auto === true;
            const requestedProfile = typeof adapter.profile === "string"
                ? adapter.profile.trim().toLowerCase() : "";
            if (StyleProfiles.isValidId(adapter.profile)) {
                root.profile = StyleProfiles.normalizeId(adapter.profile);
            } else if (typeof StyleProfiles.isRiceId === "function"
                    && StyleProfiles.isRiceId(adapter.profile)) {
                // Un rice guardado puede cargar después de style.json. Se
                // conserva el id sin pisarlo con kabuto; cuando carguen
                // rices.json, reconcileProfile() lo valida o cae a kabuto.
                root.profile = requestedProfile;
            } else {
                root.profile = "kabuto";
            }
            root.paletteSource = root.paletteSources.indexOf(adapter.paletteSource) === -1
                ? "accent"
                : adapter.paletteSource;
            root.iconStyle = (adapter.iconStyle === "line"
                || adapter.iconStyle === "pixel"
                || adapter.iconStyle === "auto") ? adapter.iconStyle : "auto";
            const adapterBar = root.normalizeShapeBar(adapter.shapeBar);
            root.shapeBar = root.shapeBarOptions.indexOf(adapterBar) === -1
                ? "auto" : adapterBar;
            const adapterDock = adapter.shapeDock === "island"
                ? "floating"
                : (adapter.shapeDock === "capsule" ? "pill"
                    : (adapter.shapeDock === "band"
                        ? "bezel" : adapter.shapeDock));
            root.shapeDock = root.shapeDockOptions.indexOf(adapterDock) === -1
                ? "auto" : adapterDock;
            root.shapeCorners = root.shapeCornerOptions.indexOf(adapter.shapeCorners) === -1
                ? "auto" : adapter.shapeCorners;
            const adapterNotch = root.normalizeShapeNotch(adapter.shapeNotch);
            root.shapeNotch = root.shapeNotchOptions.indexOf(adapterNotch) === -1
                ? "auto" : adapterNotch;
            root.screenCorners = adapter.screenCorners !== false;
            root.shellOpacity = root.normalizeShellOpacity(adapter.shellOpacity);
            root.shellOutline = adapter.shellOutline === true;
            root.shellOutlineWidth =
                root.normalizeShellOutlineWidth(adapter.shellOutlineWidth);
            root.shellOutlineColor =
                root.normalizeShellOutlineColor(adapter.shellOutlineColor);
            root.textureSource = TextureMedia.cleanText(adapter.textureSource);
            root.textureOpacity =
                root.normalizeTextureOpacity(adapter.textureOpacity);
            root.syncing = false;
            root.loaded = true;
            if (root.autoStyle)
                root.applyAutoStyle();
            if (typeof root.reconcileProfile === "function"
                    && root.ricesLoaded === true)
                root.reconcileProfile();
    }

    // rices.json se lee como texto para tolerar ausencia, JSON corrupto o
    // claves futuras sin romper la shell. El parser sólo reemplaza el
    // registro cuando el contenido es válido; si está corrupto se conserva
    // lo último bueno y no se sobrescribe el archivo.
    FileView {
        id: ricesFile
        preload: false
        blockAllReads: true
        blockWrites: true
        Component.onCompleted: data()
        path: root.ricesPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyRicesText(ricesFile.text())
        onLoadFailed: root.markRicesMissing()
    }

    Timer {
        id: ricesSaveTimer
        interval: 90
        repeat: false
        onTriggered: root.flushRices()
    }

    Timer {
        id: ricesRetryTimer
        interval: 600
        repeat: false
        onTriggered: {
            if (root.ricesDirty && !ricesWriter.running)
                root.flushRices();
        }
    }

    // El payload completo va por stdin (sin límite de argv): kabuto-state
    // reemplaza rices.json entero bajo flock, así una clave omitida (p. ej.
    // «overrides» vacío tras restablecer un perfil) desaparece de verdad en
    // vez de sobrevivir como fantasma con un merge parcial.
    Process {
        id: ricesWriter
        property string ricesStdinPayload: ""
        property string errorText: ""
        stdinEnabled: false
        stderr: StdioCollector {
            onStreamFinished: ricesWriter.errorText = String(text || "").trim()
        }
        onStarted: {
            ricesWriter.write(ricesWriter.ricesStdinPayload);
            ricesWriter.ricesStdinPayload = "";
            ricesWriter.stdinEnabled = false;
        }
        onExited: (exitCode) => {
            const detail = ricesWriter.errorText;
            ricesWriter.errorText = "";
            root.ricesWriting = false;
            if (exitCode === 0) {
                root.lastRicesPayload = root.inflightRicesPayload;
                root.ricesCorrupt = false;
                if (root.ricesDirty)
                    root.flushRices();
            } else {
                root.ricesDirty = true;
                ricesRetryTimer.restart();
            }
            root.reportSaveResult("rices", exitCode, detail);
        }
    }
}
