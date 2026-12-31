import QtQuick
import "../theme"
import "../theme/StyleProfiles.js" as StyleProfiles

/*
  Superficie temática reutilizable para integrar los perfiles visuales en
  barra, dock, menús, tarjetas, chips y vistas previas del selector.

  Uso básico:
    StyledSurface {
        variant: "card"          // bg, popup, bar, dock, rail, card, chip, pane, common,
                                 // focus, primary, primaryFocus, internalbg
        radius: -1               // -1 usa el radio del perfil activo (o de profileId)
        anchors.fill: parent
        // color: Theme.m3Primary  // opcional: sustituye el relleno del perfil
        Column { ... }           // los hijos entran por la propiedad por defecto
    }

  Para previsualizar un perfil distinto del activo sin cambiar el tema:
    StyledSurface {
        variant: "card"
        profileId: "liquid-glass" // vacío = perfil activo de Theme
        anchors.fill: parent
    }

  El fondo se dibuja en un Canvas con la superficie resuelta: sólido,
  degradado lineal/radial multitono o trama halftone, con borde y opacidad
  propios del perfil. Las superficies sólidas simples (opacas, sin corte,
  labio, lado pegado ni color propio, con borde de hasta 1 px) usan una ruta
  rápida con Rectangle nativo para no rasterizar un Canvas por cada widget.
  El Canvas, la textura y la máscara de shader viven tras Loader perezosos:
  en el perfil kabuto (sólido, sin shader ni textura) la instancia queda
  como un Rectangle con color/borde/radio más el contenedor de contenido; el
  resto de nodos sólo existe cuando el perfil activo los necesita.
  La opacidad se aplica sólo al fondo: el contenido hijo nunca se atenúa. La
  sombra y el glow no viven aquí; siguen usando los MultiEffect existentes
  con los tokens de elevación de Theme
  (shadowColor/shadowOpacity/shadowBlur/shadowOffset).

  Geometría: si el perfil activo o el de vista previa tiene corners === "cut"
  (Lithic), la silueta es siempre un CutRect con chaflanes a 45° de `chamfer`
  px (chamferPath), y el radio se ignora —también un radius explícito o el 0 de
  los perfiles rectos— para que barra, dock, tarjetas y vistas previas
  compartan el mismo corte. Con `lip: true` (barra con forma Labio) se dibuja
  la silueta cóncava clásica en el borde indicado por `lipSide`; el resto de
  perfiles y tarjetas usa el radio de siempre (roundedPath).
*/
Item {
    id: root

    property string variant: "card"
    // Vacío = perfil activo; un id válido de StyleProfiles = vista previa de
    // ese perfil usando la paleta base actual para los perfiles dinámicos.
    property string profileId: ""
    // -1 delega en Theme.radius (o en StyleProfiles.radiusOf(profileId));
    // 0 deja la superficie recta en Dotsquared/Retro.
    property int radius: -1
    // Si tiene alfa > 0, pinta un relleno sólido en lugar del del perfil.
    property color color: "transparent"
    property bool showBorder: true
    // Opacidad del fondo para la barra, el dock y el notch (los hijos no se
    // atenúan). 1 = opacidad completa; por debajo usa el Canvas con alfa real
    // en vez de la ruta rápida Rectangle.
    property real backgroundOpacity: 1
    // Override opcional de borde (p. ej. foco m3Primary en desplegables).
    // -1 = usar el borde del perfil; >0 o color con alfa lo sustituyen.
    property int borderWidth: -1
    property color borderColor: "transparent"
    // Silueta clásica de barra "labio" (borde cóncavo) para las superficies
    // que no usan GlassPath (degradados/halftones). lipSide: top/bottom/left/right.
    property bool lip: false
    property string lipSide: "top"
    // Lado pegado a la pantalla con esquinas rectas y sólo las interiores
    // redondeadas (notch lateral). "left"/"right"; vacío = las cuatro iguales.
    property string flushSide: ""
    // Receta continua compartida por barra y dock cuando comparten borde.
    property bool fused: false
    property real fusedX: 0
    property real fusedY: 0
    property real fusedWidth: 0
    property real fusedHeight: 0
    // Token que fuerza un repintado cuando la superficie vuelve a mapearse
    // (p. ej. el notch se oculta con los menús y el perfil cambió mientras
    // tanto): un requestPaint mientras está oculta puede no llegar a pintar.
    property int repaintToken: 0

    default property alias content: contentItem.data

    readonly property bool previewProfile: StyleProfiles.isValidId(root.profileId)
    readonly property var previewData: root.previewProfile
        ? StyleProfiles.profile(root.profileId)
        : null
    // La paleta del perfil de vista previa se resuelve una sola vez y se
    // reutiliza entre sus superficies; el catálogo activo ya vive en Theme.
    readonly property var previewPalette: root.previewProfile && root.previewData
        ? StyleProfiles.resolvePalette(root.previewData,
            Theme.basePaletteFor(root.previewData))
        : null
    readonly property var profileSurfaces: {
        if (!root.previewProfile || !root.previewData)
            return null;
        return StyleProfiles.resolveSurfaces(
            root.previewData, root.previewPalette);
    }
    readonly property int resolvedRadius: root.radius >= 0
        ? root.radius
        : (root.previewProfile
            ? StyleProfiles.radiusOf(root.profileId)
            : Theme.radius)
    // Chaflán a 45°: manda sobre resolvedRadius cuando el perfil es "cut".
    readonly property bool cutCorners: root.previewProfile
        ? StyleProfiles.cornersOf(root.previewData) === "cut"
        : Theme.corners === "cut"
    readonly property int chamferSize: root.previewProfile
        ? StyleProfiles.chamferOf(root.previewData)
        : Theme.chamfer
    readonly property var surface: {
        const list = root.previewProfile ? root.profileSurfaces : Theme.surfaces;
        if (list && list[root.variant])
            return list[root.variant];
        return list ? list.common : null;
    }
    readonly property bool customColor: root.color.a > 0
    readonly property string surfaceKind: {
        const current = root.surface;
        return current && current.kind ? String(current.kind) : "solid";
    }
    readonly property real surfaceOpacity: {
        const current = root.surface;
        return current && current.opacity !== undefined
            ? Number(current.opacity) : 1;
    }
    readonly property color surfaceFill: {
        const current = root.surface;
        const stops = current && current.stops ? current.stops : [];
        return root.stopColor(stops[0]);
    }
    // Filo de énfasis global: sustituye el borde de las superficies
    // exteriores (barra, dock, menú y fondo) sin tocar tarjetas interiores.
    readonly property bool shellOutlineSurface: Theme.shellOutlineActive
        && !root.previewProfile && !root.shaderSurface
        && (root.variant === "bar" || root.variant === "dock"
            || root.variant === "popup" || root.variant === "bg")
    readonly property bool effectiveShowBorder:
        root.showBorder || root.shellOutlineSurface
    readonly property real effectiveBorderWidth: {
        if (root.shellOutlineSurface)
            return Theme.shellOutlineWidth;
        const current = root.surface;
        const border = current && current.border ? current.border : ({});
        return root.borderWidth >= 0
            ? root.borderWidth : (Number(border.width) || 0);
    }
    readonly property color effectiveBorderColor: {
        if (root.shellOutlineSurface)
            return Theme.shellOutlineColor;
        if (root.borderColor.a > 0)
            return root.borderColor;
        const current = root.surface;
        const border = current && current.border ? current.border : ({});
        return border.color || Theme.m3OutlineVariant;
    }
    // Estilos de Kabuto con shader de máscara: la silueta de la superficie
    // se pinta en blanco y el ShaderEffect la viste con el lenguaje del perfil
    // (Cómic, Pixel, Acuarela, CRT y Neón).
    readonly property string shaderProfileKey: {
        if (root.previewProfile && root.previewData)
            return String(root.previewData.baseProfile
                || root.previewData.id || "");
        return String(Theme.profileBaseId || Theme.profileId || "");
    }
    readonly property string shaderKind: StyleProfiles.shaderOf(
        root.previewProfile && root.previewData
            ? root.previewData : Theme.styleProfile)
    readonly property bool shaderSurface: root.shaderKind !== ""
    // Apariencia «Textura»: el medio elegido (imagen, GIF, vídeo o enlace) se
    // pinta en las superficies exteriores y queda debajo del velo del tema.
    // Las vistas previas del selector y las capas hijas no instancian medios.
    readonly property bool textureOuter: root.variant === "bar"
        || root.variant === "dock" || root.variant === "popup"
        || root.variant === "bg"
    readonly property bool textureSurface: !root.previewProfile
        && Theme.profileUsesTexture && Theme.textureSourceUrl !== ""
    readonly property bool textureMediaActive: root.textureSurface
        && root.textureOuter
    // Si el medio exterior falla (ruta o enlace roto), su superficie vuelve
    // al velo opaco del perfil en vez de quedar translúcida sin fondo.
    readonly property bool textureOverlayActive: root.textureSurface
        && !(root.textureMediaActive && textureLoader.item
            && textureLoader.item.errorText.length > 0)
    readonly property real textureLayerOpacity: {
        // Sin superficie de textura (perfil kabuto y resto): no engancharse
        // a textureOpacity/backgroundOpacity, que cambian a menudo.
        if (!root.textureSurface)
            return 1;
        const strength = Math.max(0.05, Math.min(1.0,
            Number(Theme.textureOpacity) || 0.68));
        const background = Number(root.backgroundOpacity);
        const bg = isFinite(background)
            ? Math.max(0, Math.min(1, background)) : 1;
        return strength * bg;
    }
    readonly property string textureShapeKey: [
        root.resolvedRadius, root.cutCorners, root.chamferSize,
        root.lip, root.lipSide, root.flushSide
    ].join("|")
    // En Modo Gaming los shaders de máscara dejan de pintarse; la superficie
    // cae a su relleno tonal del Canvas sin crear capas GPU.
    readonly property bool shaderRenderActive: root.shaderSurface
        && !GameMode.active
    // Sólo se instancia el Canvas+ShaderEffect activo cuando la superficie
    // puede verse; las capas ocultas o a opacidad 0 no crean capas GPU.
    readonly property bool shaderActive: root.shaderRenderActive && root.visible
        && root.opacity > 0 && root.width > 0 && root.height > 0
    readonly property bool shaderBoostAccent:
        root.shaderProfileKey === "pixel-mamba"
        || root.shaderProfileKey === "acuarela-mamba"
        || root.shaderProfileKey === "tinta-mamba"
        || root.shaderProfileKey === "mamba-anime"
    readonly property bool shaderAnimeGlass: root.shaderKind === "anime-glass"
    // Sin superficie con shader ni textura: la paleta de shader no se evalúa
    // (perfil kabuto y perfiles sólidos). Los tests fijan el literal
    // `root.previewPalette : Theme.m3Colors` en el binding activo.
    readonly property var shaderPalette: {
        if (!root.shaderSurface && !root.textureSurface)
            return null;
        return root.previewProfile
            ? root.previewPalette : Theme.m3Colors;
    }
    // Theme.surface de Kabuto es surfaceContainer: base común para el relleno
    // de Cómic, Pixel y Acuarela.
    readonly property color shaderSurfaceColor: root.shaderSurface
        && root.shaderPalette && root.shaderPalette.surfaceContainer
            ? root.shaderPalette.surfaceContainer : Theme.surface
    // El cristal de Neón usa m3Surface (no el alias surface).
    readonly property color shaderGlassSurfaceColor: root.shaderSurface
        && root.shaderPalette && root.shaderPalette.surface
            ? root.shaderPalette.surface : Theme.m3Surface
    function boostedAccent(color) {
        if (!color)
            return color;
        const lum = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b;
        const factor = 1.35;
        function channel(value) {
            return Math.max(0, Math.min(1, lum + (value - lum) * factor));
        }
        return Qt.rgba(channel(color.r), channel(color.g),
            channel(color.b), 1);
    }
    readonly property color shaderPrimaryColor: {
        if (!root.shaderSurface && !root.textureSurface)
            return Theme.m3Primary;
        const base = root.shaderPalette && root.shaderPalette.primary
            ? root.shaderPalette.primary : Theme.m3Primary;
        return root.shaderBoostAccent ? root.boostedAccent(base) : base;
    }
    readonly property color shaderSecondaryColor: root.shaderSurface
        && root.shaderPalette && root.shaderPalette.secondary
            ? root.shaderPalette.secondary : Theme.m3Secondary
    readonly property color shaderTertiaryColor: root.shaderSurface
        && root.shaderPalette && root.shaderPalette.tertiary
            ? root.shaderPalette.tertiary : Theme.m3Tertiary
    readonly property color shaderBlack: root.shaderSurface
        && root.shaderPalette && root.shaderPalette.shadow
            ? root.shaderPalette.shadow : Theme.m3Shadow
    readonly property color shaderInnerFill: root.shaderSurface
        && root.shaderPalette && root.shaderPalette.surfaceContainerHigh
            ? root.shaderPalette.surfaceContainerHigh : Theme.chip
    // Niveles de Kabuto: las superficies exteriores (barra, dock, menú y
    // submenú) llevan el shader completo con el acento oscurecido de relleno;
    // las tarjetas interiores usan el shader suave de GlassCard.
    readonly property bool shaderOuter: root.variant === "bar"
        || root.variant === "dock" || root.variant === "popup"
        || root.variant === "bg"
    readonly property bool shaderPopup: root.variant === "popup"
        || root.variant === "bg"
    readonly property bool shaderAccentVariant: root.variant === "primary"
        || root.variant === "primaryFocus"
    readonly property color shaderComicFill: !root.shaderSurface
            ? Theme.surface : (root.shaderAccentVariant
        ? root.shaderPrimaryColor
        : (root.shaderOuter
            ? Qt.darker(root.shaderPrimaryColor,
                root.shaderPopup ? 2.3 : 1.9)
            : root.shaderInnerFill))
    readonly property real shaderComicOutline: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 2
        : (root.shaderOuter ? (root.shaderPopup ? 3.5 : 3) : 2))
    readonly property real shaderComicDots: !root.shaderSurface ? 0
        : (root.shaderOuter
        ? (root.shaderPopup ? 0.4 : 0.9)
        : (root.shaderAccentVariant ? 0.4 : 0.16))
    readonly property real shaderComicShine: !root.shaderSurface ? 0
        : (root.shaderOuter
        || root.shaderAccentVariant ? 0.35 : 0.08)
    readonly property real shaderComicTint: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 0
        : (root.shaderOuter ? 0.15 : 0.04))

    readonly property color shaderPixelFill: !root.shaderSurface
            ? Theme.surface : (root.shaderAccentVariant
        ? root.shaderPrimaryColor
        : (root.shaderOuter
            ? Qt.darker(root.shaderPrimaryColor,
                root.shaderPopup ? 2.3 : 1.9)
            : root.shaderInnerFill))
    readonly property real shaderPixelOutline: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 2
        : (root.shaderOuter ? (root.shaderPopup ? 3.5 : 3) : 2))
    readonly property real shaderPixelDither: !root.shaderSurface ? 0
        : (root.shaderOuter
        ? (root.shaderPopup ? 0.55 : 0.85)
        : (root.shaderAccentVariant ? 0.55 : 0.45))
    readonly property real shaderPixelSize: !root.shaderSurface ? 0
        : (root.shaderOuter ? 4 : 3)
    readonly property real shaderPixelTint: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 0
        : (root.shaderOuter ? 0.12 : 0.04))

    readonly property color shaderWashFill: !root.shaderSurface
            ? Theme.surface : (root.shaderAccentVariant
        ? root.shaderPrimaryColor
        : (root.shaderOuter
            ? Qt.darker(root.shaderPrimaryColor,
                root.shaderPopup ? 2.3 : 2.0)
            : root.shaderInnerFill))
    readonly property real shaderWashOutline: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 2
        : (root.shaderOuter ? (root.shaderPopup ? 3.5 : 3) : 2))
    readonly property real shaderWashAmount: !root.shaderSurface ? 0
        : (root.shaderOuter
        ? (root.shaderPopup ? 0.65 : 0.85)
        : (root.shaderAccentVariant ? 0.65 : 0.45))
    readonly property real shaderWashGrain: !root.shaderSurface ? 0
        : (root.shaderOuter ? 0.5 : 0.35)
    readonly property real shaderWashTint: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 0
        : (root.shaderOuter ? 0.18 : 0.05))

    readonly property color shaderCrtFill: !root.shaderSurface
            ? Theme.surface : (root.shaderAccentVariant
        ? Qt.darker(root.shaderPrimaryColor, 3.2) : root.shaderBlack)
    readonly property real shaderCrtOutline: !root.shaderSurface ? 0
        : (root.shaderOuter ? 2.5 : 1.5)
    readonly property real shaderCrtScan: !root.shaderSurface ? 0
        : (root.shaderOuter
        ? (root.shaderPopup ? 0.7 : 0.85)
        : (root.shaderAccentVariant ? 0.9 : 0.55))
    readonly property real shaderCrtGrille: !root.shaderSurface ? 0
        : (root.shaderOuter
        ? (root.shaderPopup ? 0.55 : 0.7)
        : (root.shaderAccentVariant ? 0.75 : 0.45))
    readonly property real shaderCrtGlow: !root.shaderSurface ? 0
        : (root.shaderOuter
        || root.shaderAccentVariant ? 0.85 : 0.5)
    readonly property real shaderCrtTint: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 0.6
        : (root.shaderOuter ? 0.35 : 0.25))

    readonly property real shaderGlassAlpha: !root.shaderSurface ? 0
        : (root.shaderOuter
        ? (root.shaderPopup ? 0.68 : 0.62) : 0.97)
    readonly property real shaderGlassVeil: !root.shaderSurface ? 0
        : (root.shaderOuter ? 0.80 : 0.90)
    readonly property real shaderGlassTint: !root.shaderSurface ? 0
        : (root.shaderOuter ? 0.18 : 0.32)
    readonly property real shaderGlassRim: !root.shaderSurface ? 0
        : (root.shaderAnimeGlass
        ? 0.55 : (root.shaderOuter ? 0.34 : 0.34))
    readonly property real shaderGlassGloss: !root.shaderSurface ? 0
        : (root.shaderAnimeGlass ? 1.5 : 1.0)
    readonly property real shaderGlassCorner: !root.shaderSurface ? 0
        : (root.shaderAnimeGlass ? 1.0 : 0.6)
    readonly property real shaderGlassGrain: !root.shaderSurface ? 0
        : (root.shaderAnimeGlass ? 0.0 : 0.028)
    readonly property real shaderGlassAccentFill: !root.shaderSurface ? 0
        : (root.shaderAccentVariant ? 1.0 : 0.0)

    // Ruta rápida para superficies sólidas simples (kabuto y los perfiles
    // sólidos): un Rectangle nativo evita rasterizar un Canvas por superficie.
    // Degradados, halftones, opacidad, cortes, labios, lados pegados, color
    // propio y bordes de más de 1 px siguen usando el Canvas.
    readonly property bool fastSolid:
        !root.previewProfile
        && !root.cutCorners
        && !root.lip
        && root.flushSide === ""
        && !root.customColor
        && !root.shaderSurface
        && !root.textureSurface
        && root.surfaceKind === "solid"
        && root.surfaceOpacity >= 0.999
        && root.backgroundOpacity >= 0.999
        && root.effectiveBorderWidth <= 1
    // Color de texto/icono que el tema resolvió para esta superficie
    // (itemColor de Ambxst: overPrimary, primaryFixed, white…).
    readonly property color shaderOnDarkColor:
        root.shaderPalette && root.shaderPalette.white
            ? root.shaderPalette.white : Theme.m3OnSurface
    // Los shaders de Cómic/Pixel/Acuarela/CRT pintan de oscuro el exterior
    // (acento oscurecido o negro de tubo) y el control activo CRT: la tinta
    // debe ser clara aunque la paleta activa sea clara.
    readonly property bool shaderDarkChrome: root.shaderKind === "comic"
        || root.shaderKind === "pixel" || root.shaderKind === "acuarela"
        || root.shaderKind === "crt"
    readonly property bool shaderDarkInk: root.shaderSurface
        && root.shaderDarkChrome
        && (root.shaderOuter
            || (root.shaderKind === "crt" && root.shaderAccentVariant))
    readonly property color itemColor: root.shaderDarkInk
        ? root.shaderOnDarkColor
        : (root.surface && root.surface.itemColor
            ? root.surface.itemColor : Theme.m3OnSurface)

    // El Canvas sólo se pinta cuando la superficie realmente lo necesita:
    // ruta no sólida, visible, con opacidad > 0 y tamaño válido. Las capas
    // ocultas (hover/focus con opacity 0) no deben rasterizar halftones ni
    // degradados al abrir menús o paneles. `paintDirty` guarda el primer
    // pintado pendiente hasta que la superficie sea visible/opaca y
    // `paintScheduled` evita peticiones duplicadas en el mismo fotograma.
    property bool paintDirty: true
    property bool paintScheduled: false
    // Mientras la máscara asíncrona aún no ha pintado, el relleno sólido
    // queda debajo como respaldo: cambiar de perfil no abre un hueco.
    property bool shaderMaskPainted: false
    readonly property bool paintVisible: !root.fastSolid
        && !root.shaderRenderActive
        && root.visible && root.opacity > 0
        && root.width > 0 && root.height > 0
    // El Canvas de fondo sólo existe si la superficie no usa la ruta rápida
    // sólida ni la máscara de shader; en kabuto el Loader queda inactivo.
    readonly property bool surfaceCanvas: !root.fastSolid
        && !root.shaderRenderActive
    // Referencia segura al Canvas cargado: mientras el Loader está inactivo
    // es un no-op para que `canvas.requestPaint()` de los handlers nunca
    // falle; al cargar, onLoaded fuerza el primer pintado.
    readonly property var canvas: surfaceCanvasLoader.item
        ? surfaceCanvasLoader.item : ({ requestPaint: function() {} })

    // La única máscara que puede existir es shaderLoader.item: el Loader
    // sólo instancia el Component del shaderKind activo. Sin shader activo
    // (kabuto/fastSolid) o mientras carga de forma asíncrona devuelve null y
    // el repintado se difiere a onLoaded/onShaderActiveChanged. Nunca se
    // accede a ids internos de los Component cargados (fuera de ámbito).
    function activeShaderMask() {
        if (!root.shaderActive || root.shaderKind === "")
            return null;
        return shaderLoader.item ? shaderLoader.item : null;
    }

    function repaintShaderMask() {
        // Sin shader activo (perfil sólido, superficie oculta o a opacidad 0,
        // o Modo Gaming) la máscara no puede pintarse: no pagar ni el cambio
        // de máscara activa. Al volver el shader, onShaderActiveChanged repinta.
        if (!root.shaderActive)
            return;
        const mask = root.activeShaderMask();
        if (mask && typeof mask.requestPaint === "function")
            mask.requestPaint();
    }

    function paintShaderMask(maskItem) {
        const ctx = maskItem.getContext("2d");
        if (!ctx)
            return;
        const w = maskItem.width;
        const h = maskItem.height;
        ctx.clearRect(0, 0, w, h);
        if (w <= 0 || h <= 0)
            return;
        // El shader sólo lee el alfa de la máscara; el color es un token
        // opaco del tema para no introducir hex en QML de UI.
        ctx.fillStyle = root.shaderPrimaryColor;
        root.outlinePath(ctx, 0, 0, w, h,
            root.resolvedRadius, root.chamferSize);
        ctx.fill();
        root.shaderMaskPainted = true;
    }

    function scheduleSurfacePaint() {
        if (root.paintScheduled || !root.paintDirty || !root.paintVisible)
            return;
        root.paintScheduled = true;
        canvas.requestPaint();
    }

    function requestSurfacePaint() {
        root.paintDirty = true;
        root.scheduleSurfacePaint();
    }

    onVariantChanged: root.requestSurfacePaint()
    onProfileIdChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onRadiusChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onResolvedRadiusChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onCutCornersChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onChamferSizeChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onShaderKindChanged: {
        // Cambio de perfil entre dos kinds con shader: shaderActive
        // no cambia; onLoaded cubre el repintado y el sólido tapa la carga.
        root.shaderMaskPainted = false;
        root.repaintShaderMask();
    }
    onShaderSurfaceChanged: if (root.shaderSurface) root.repaintShaderMask()
    onColorChanged: root.requestSurfacePaint()
    onSurfaceChanged: {
        // Un cambio de perfil/paleta debe repintar también cuando el Canvas
        // acaba de salir de la ruta rápida; si no, barra/dock/notch quedan
        // transparentes hasta el siguiente repintado.
        if (!root.fastSolid)
            root.requestSurfacePaint();
    }
    onBackgroundOpacityChanged: root.requestSurfacePaint()
    onShowBorderChanged: root.requestSurfacePaint()
    onBorderWidthChanged: root.requestSurfacePaint()
    onBorderColorChanged: root.requestSurfacePaint()
    onLipChanged: canvas.requestPaint()
    onLipSideChanged: canvas.requestPaint()
    onFlushSideChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onFusedChanged: root.requestSurfacePaint()
    onFusedXChanged: root.requestSurfacePaint()
    onFusedYChanged: root.requestSurfacePaint()
    onFusedWidthChanged: root.requestSurfacePaint()
    onFusedHeightChanged: root.requestSurfacePaint()
    onWidthChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onHeightChanged: { root.requestSurfacePaint(); root.repaintShaderMask(); }
    onRepaintTokenChanged: canvas.requestPaint()
    onFastSolidChanged: root.requestSurfacePaint()
    onVisibleChanged: {
        if (root.visible) {
            root.requestSurfacePaint();
            root.repaintShaderMask();
        }
    }
    // La opacidad del Item compone el Canvas ya rasterizado: un cambio de
    // opacidad no debe marcar la superficie como sucia ni repintarla. Sólo
    // despacha el primer pintado si quedó pendiente por estar a opacity 0.
    onOpacityChanged: root.scheduleSurfacePaint()
    onShaderActiveChanged: {
        if (root.shaderActive)
            root.repaintShaderMask();
        else
            root.shaderMaskPainted = false;
    }
    Component.onCompleted: root.requestSurfacePaint()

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

    // CutRect: octógono con las cuatro esquinas cortadas a 45° en `cut` px
    // sobre cada lado. Sustituye a roundedPath cuando el perfil es "cut".
    function chamferPath(ctx, x, y, w, h, cut) {
        const c = Math.max(0, Math.min(Number(cut) || 0,
            Math.min(w, h) / 2));
        ctx.beginPath();
        if (c <= 0.01) {
            ctx.rect(x, y, w, h);
            return;
        }
        ctx.moveTo(x + c, y);
        ctx.lineTo(x + w - c, y);
        ctx.lineTo(x + w, y + c);
        ctx.lineTo(x + w, y + h - c);
        ctx.lineTo(x + w - c, y + h);
        ctx.lineTo(x + c, y + h);
        ctx.lineTo(x, y + h - c);
        ctx.lineTo(x, y + c);
        ctx.closePath();
    }

    // Silueta "labio" (GlassPath): borde pegado al filo con esquinas
    // cóncavas y el lado interior redondeado. Se genera en coordenadas
    // canónicas (filo arriba) y se mapea a top/bottom/left/right para que la
    // barra horizontal o vertical comparta el mismo trazado.
    function lipPath(ctx, x, y, w, h, radius) {
        const side = String(root.lipSide || "top");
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
        const start = map(0, 0);
        ctx.moveTo(start[0], start[1]);
        addLine(len, 0);
        // Cuña cóncava del filo: centro en el extremo del filo (len, rt),
        // no en (len - rt, 0). Así el arco es tangente al borde y a la pared
        // y vacía la esquina hacia dentro igual que GlassPath.
        addArc(len, rt, rt, -Math.PI / 2, -Math.PI);
        addLine(len - rt, thick - rb);
        // Esquinas interiores convexas (mismo sentido que GlassPath).
        addArc(len - rt - rb, thick - rb, rb, 0, Math.PI / 2);
        addLine(rt + rb, thick);
        addArc(rt + rb, thick - rb, rb, Math.PI / 2, Math.PI);
        addLine(rt, rt);
        // Segunda cuña cóncava del filo, espejo de la primera.
        addArc(0, rt, rt, 0, -Math.PI / 2);
        ctx.closePath();
    }

    // Rectángulo con un lado recto pegado al filo (notch lateral): las dos
    // esquinas de ese lado quedan a 90° y las del lado interior redondeadas.
    function flushPath(ctx, x, y, w, h, radius, side) {
        const rr = Math.max(0, Math.min(radius, Math.min(w, h) / 2));
        const tl = side === "left" ? 0 : rr;
        const bl = side === "left" ? 0 : rr;
        const tr = side === "right" ? 0 : rr;
        const br = side === "right" ? 0 : rr;
        ctx.beginPath();
        ctx.moveTo(x + tl, y);
        ctx.lineTo(x + w - tr, y);
        if (tr > 0.01)
            ctx.quadraticCurveTo(x + w, y, x + w, y + tr);
        ctx.lineTo(x + w, y + h - br);
        if (br > 0.01)
            ctx.quadraticCurveTo(x + w, y + h, x + w - br, y + h);
        ctx.lineTo(x + bl, y + h);
        if (bl > 0.01)
            ctx.quadraticCurveTo(x, y + h, x, y + h - bl);
        ctx.lineTo(x, y + tl);
        if (tl > 0.01)
            ctx.quadraticCurveTo(x, y, x + tl, y);
        ctx.closePath();
    }

    function outlinePath(ctx, x, y, w, h, radius, cut) {
        if (root.cutCorners)
            root.chamferPath(ctx, x, y, w, h, cut);
        else if (root.lip)
            root.lipPath(ctx, x, y, w, h, radius);
        else if (root.flushSide === "left" || root.flushSide === "right")
            root.flushPath(ctx, x, y, w, h, radius, root.flushSide);
        else
            root.roundedPath(ctx, x, y, w, h, radius);
    }

    function stopColor(stop) {
        if (!stop)
            return Theme.surface;
        if (typeof stop === "string")
            return stop;
        if (Array.isArray(stop))
            return stop[0] || Theme.surface;
        return stop.color || Theme.surface;
    }

    function stopPosition(stop) {
        if (Array.isArray(stop))
            return Number(stop[1]) || 0;
        return stop && stop.position !== undefined ? Number(stop.position) : 0;
    }

    function distance(ax, ay, bx, by) {
        const dx = ax - bx;
        const dy = ay - by;
        return Math.sqrt(dx * dx + dy * dy);
    }

    function fillGradient(ctx, gradient, stops) {
        for (let i = 0; i < stops.length; ++i) {
            gradient.addColorStop(
                Math.max(0, Math.min(1, root.stopPosition(stops[i]))),
                root.stopColor(stops[i]));
        }
        ctx.fillStyle = gradient;
        ctx.fillRect(0, 0, canvas.width, canvas.height);
    }

    // Radio de un punto halftone según la proyección del gradiente.
    // Devuelve un valor <= 0.01 cuando el punto cae fuera del área activa.
    function halftoneDotRadius(projection, activeStart, activeEnd, activeRange,
                               dotMin, dotMax) {
        let dotRadius;
        if (projection < activeStart) {
            const growth = (activeStart - projection) / activeRange;
            dotRadius = dotMax * (1 + growth);
        } else if (projection > activeEnd) {
            return 0;
        } else {
            const t = (projection - activeStart) / activeRange;
            dotRadius = dotMax + (dotMin - dotMax) * t;
        }
        return dotRadius;
    }

    // Camino rápido para ángulos rectos (0/90/180/270): en estos ejes la
    // proyección del gradiente —y por tanto el radio del punto— depende sólo
    // de la fila de la rejilla girada, nunca de la columna. Se calcula un
    // radio por fila (sin trigonometría ni proyecciones por punto), se
    // recortan los extremos fuera del Canvas y se agrupan todos los `arc()`
    // de la fila en una única ruta con un solo `fill()`. El resultado visual
    // es idéntico al bucle genérico, pero pasa de miles de `fill()` a uno por
    // fila.
    function paintAlignedHalftone(ctx, w, h, fullW, fullH, offX, offY,
                                  normAngle, cellSize, ixMin, ixMax,
                                  iyMin, iyMax, centerX, centerY,
                                  activeStart, activeEnd, activeRange,
                                  dotMin, dotMax) {
        const opaque = ctx.globalAlpha >= 0.999;
        const xVaries = normAngle === 0 || normAngle === 180;
        const projectionSign = normAngle === 0 || normAngle === 180 ? 1 : -1;
        const step = normAngle === 0 || normAngle === 90
            ? cellSize : -cellSize;
        const base = xVaries ? (centerX - offX) : (centerY - offY);
        const limit = xVaries ? w : h;
        for (let iy = iyMin; iy <= iyMax; ++iy) {
            const gy = iy * cellSize;
            const projection = projectionSign * gy;
            const dotRadius = root.halftoneDotRadius(projection, activeStart,
                activeEnd, activeRange, dotMin, dotMax);
            if (dotRadius <= 0.01)
                continue;
            let fixed;
            if (normAngle === 0)
                fixed = centerY + gy - offY;
            else if (normAngle === 180)
                fixed = centerY - gy - offY;
            else if (normAngle === 90)
                fixed = centerX - gy - offX;
            else
                fixed = centerX + gy - offX;
            if (xVaries) {
                if (fixed + dotRadius < 0 || fixed - dotRadius > h)
                    continue;
            } else if (fixed + dotRadius < 0 || fixed - dotRadius > w) {
                continue;
            }
            let startIx = ixMin;
            let endIx = ixMax;
            while (startIx <= endIx) {
                const coord = base + startIx * step;
                if (coord + dotRadius < 0 || coord - dotRadius > limit)
                    ++startIx;
                else
                    break;
            }
            while (endIx >= startIx) {
                const coord = base + endIx * step;
                if (coord + dotRadius < 0 || coord - dotRadius > limit)
                    --endIx;
                else
                    break;
            }
            if (startIx > endIx)
                continue;
            // Varios círculos en una ruta se rellenan de una vez. Si la
            // opacidad es translúcida y los puntos pueden solaparse (radio
            // mayor que media celda en la zona de crecimiento), se conserva
            // el relleno individual para mantener la mezcla de alfa exacta.
            const batch = opaque || dotRadius <= cellSize * 0.5;
            if (batch) {
                ctx.beginPath();
                if (xVaries) {
                    for (let ix = startIx; ix <= endIx; ++ix) {
                        const px = base + ix * step;
                        ctx.moveTo(px + dotRadius, fixed);
                        ctx.arc(px, fixed, dotRadius, 0, Math.PI * 2);
                    }
                } else {
                    for (let ix = startIx; ix <= endIx; ++ix) {
                        const py = base + ix * step;
                        ctx.moveTo(fixed + dotRadius, py);
                        ctx.arc(fixed, py, dotRadius, 0, Math.PI * 2);
                    }
                }
                ctx.fill();
            } else {
                for (let ix = startIx; ix <= endIx; ++ix) {
                    const coord = base + ix * step;
                    const px = xVaries ? coord : fixed;
                    const py = xVaries ? fixed : coord;
                    ctx.beginPath();
                    ctx.arc(px, py, dotRadius, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
        }
    }

    function paintHalftone(ctx, surface, stops, w, h, fullW, fullH,
                           offX, offY) {
        // Mismo muestreo que el shader halftone de Ambxst: rejilla de
        // celdas de 2 × dotMax, puntos centrados en la rejilla y radio
        // que interpola de dotMax a dotMin según la proyección del
        // gradiente (dotMin 0 / dotMax 2 = trama que se desvanece).
        const ht = surface.halftone || ({});
        ctx.fillStyle = ht.backgroundColor || root.stopColor(stops[0]);
        ctx.fillRect(0, 0, w, h);

        const dotMin = Number(ht.dotMin) || 0;
        const dotMax = Number(ht.dotMax) || 0;
        const start = ht.start === undefined ? 0 : Number(ht.start);
        const end = ht.end === undefined ? 1 : Number(ht.end);
        const rawAngle = Number(surface.angle) || 0;
        const normAngle = ((rawAngle % 360) + 360) % 360;
        let cos;
        let sin;
        if (normAngle === 0) {
            cos = 1;
            sin = 0;
        } else if (normAngle === 90) {
            cos = 0;
            sin = 1;
        } else if (normAngle === 180) {
            cos = -1;
            sin = 0;
        } else if (normAngle === 270) {
            cos = 0;
            sin = -1;
        } else {
            const angle = rawAngle * Math.PI / 180;
            cos = Math.cos(angle);
            sin = Math.sin(angle);
        }
        const aligned = normAngle === 0 || normAngle === 90
            || normAngle === 180 || normAngle === 270;
        const centerX = fullW / 2;
        const centerY = fullH / 2;
        const corners = [
            [-centerX, -centerY],
            [fullW - centerX, -centerY],
            [-centerX, fullH - centerY],
            [fullW - centerX, fullH - centerY]
        ];
        let minGx = Infinity;
        let maxGx = -Infinity;
        let minGy = Infinity;
        let maxGy = -Infinity;
        let minProj = Infinity;
        let maxProj = -Infinity;
        for (let c = 0; c < corners.length; ++c) {
            const rx = corners[c][0];
            const ry = corners[c][1];
            const gx = cos * rx + sin * ry;
            const gy = -sin * rx + cos * ry;
            if (gx < minGx) minGx = gx;
            if (gx > maxGx) maxGx = gx;
            if (gy < minGy) minGy = gy;
            if (gy > maxGy) maxGy = gy;
            const projection = rx * sin + ry * cos;
            if (projection < minProj) minProj = projection;
            if (projection > maxProj) maxProj = projection;
        }
        const cellSize = Math.max(1, dotMax * 2);
        const range = Math.max(maxProj - minProj, 0.001);
        const activeStart = minProj + start * range;
        const activeEnd = minProj + end * range;
        const activeRange = Math.max(activeEnd - activeStart, 0.001);
        const ixMin = Math.floor(minGx / cellSize) - 1;
        const ixMax = Math.ceil(maxGx / cellSize) + 1;
        const iyMin = Math.floor(minGy / cellSize) - 1;
        const iyMax = Math.ceil(maxGy / cellSize) + 1;
        ctx.fillStyle = ht.dotColor || Theme.m3Primary;
        if (aligned) {
            root.paintAlignedHalftone(ctx, w, h, fullW, fullH, offX, offY,
                normAngle, cellSize, ixMin, ixMax, iyMin, iyMax,
                centerX, centerY, activeStart, activeEnd, activeRange,
                dotMin, dotMax);
            return;
        }
        // Ángulos generales: se conserva exactamente la fórmula original de
        // proyección y radio; cuando el relleno es opaco se agrupan los
        // puntos de cada fila en una ruta para reducir los `fill()`.
        const opaque = ctx.globalAlpha >= 0.999;
        for (let iy = iyMin; iy <= iyMax; ++iy) {
            const gy = iy * cellSize;
            if (opaque)
                ctx.beginPath();
            let rowHasPath = false;
            for (let ix = ixMin; ix <= ixMax; ++ix) {
                const gx = ix * cellSize;
                const relX = cos * gx - sin * gy;
                const relY = sin * gx + cos * gy;
                const px = centerX + relX - offX;
                const py = centerY + relY - offY;
                const projection = relX * sin + relY * cos;
                const dotRadius = root.halftoneDotRadius(projection,
                    activeStart, activeEnd, activeRange, dotMin, dotMax);
                if (dotRadius <= 0.01)
                    continue;
                if (px + dotRadius < 0 || px - dotRadius > w
                        || py + dotRadius < 0 || py - dotRadius > h)
                    continue;
                if (opaque) {
                    ctx.moveTo(px + dotRadius, py);
                    ctx.arc(px, py, dotRadius, 0, Math.PI * 2);
                    rowHasPath = true;
                } else {
                    ctx.beginPath();
                    ctx.arc(px, py, dotRadius, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
            if (opaque && rowHasPath)
                ctx.fill();
        }
    }

    function paintSurface() {
        root.paintScheduled = false;
        if (!root.paintVisible) {
            // Un requestPaint directo (p. ej. lip/repaintToken) mientras la
            // superficie está oculta o a opacidad 0 no debe perder el
            // cambio: queda pendiente para cuando vuelva a ser pintable.
            root.paintDirty = true;
            return;
        }
        const ctx = root.canvas.getContext("2d");
        if (!ctx)
            return;
        root.paintDirty = false;
        const w = root.canvas.width;
        const h = root.canvas.height;
        ctx.clearRect(0, 0, w, h);
        if (w <= 0 || h <= 0)
            return;

        const surface = root.surface || ({});
        const kind = surface.kind || "solid";
        const stops = surface.stops || [];
        const profileOpacity = surface.opacity === undefined ? 1 : surface.opacity;
        const rawBackgroundOpacity = Number(root.backgroundOpacity);
        const backgroundOpacity = isFinite(rawBackgroundOpacity)
            ? Math.max(0, Math.min(1, rawBackgroundOpacity)) : 1;
        // Con textura de fondo el degradado del perfil actúa como velo tonal:
        // su alfa baja según la fuerza de la textura para dejar ver el medio
        // sin perder contraste en textos e iconos.
        const opacity = profileOpacity * backgroundOpacity;
        const textureStrength = root.textureOverlayActive
            ? Math.max(0.05, Math.min(1.0, Number(root.textureOpacity) || 0.68))
            : 0;
        const paintedOpacity = root.textureOverlayActive
            ? opacity * Math.max(0.28, 1 - 0.58 * textureStrength)
            : opacity;
        const fusedOpaque = root.fused && profileOpacity > 0.01
            && profileOpacity < 0.99;
        const fullW = root.fused && root.fusedWidth > 0 ? root.fusedWidth : w;
        const fullH = root.fused && root.fusedHeight > 0 ? root.fusedHeight : h;
        const offX = root.fused ? root.fusedX : 0;
        const offY = root.fused ? root.fusedY : 0;

        ctx.save();
        root.outlinePath(ctx, 0, 0, w, h, root.resolvedRadius, root.chamferSize);
        ctx.clip();
        // Cristal sin compositor que desenfoque detrás (p. ej. Liquid Glass
        // en Plasma/KWin): una base del primer color del cristal al 55 %
        // mantiene legible el texto sobre ventanas y deja traslucir el fondo.
        // Los perfiles opacos (opacidad 1) o transparentes (0) no la llevan.
        // La base también se escala con `backgroundOpacity` para que bajar
        // el deslizador no dé un salto de transparencia en los perfiles con
        // opacidad propia (Liquid Glass, Frutiger, Aurora...).
        if (!root.customColor && !root.textureOverlayActive
                && profileOpacity > 0.01 && profileOpacity < 0.99) {
            ctx.globalAlpha = (fusedOpaque ? 1 : 0.55) * backgroundOpacity;
            ctx.fillStyle = root.stopColor(stops[0]);
            ctx.fillRect(0, 0, w, h);
        }
        ctx.globalAlpha = root.customColor ? backgroundOpacity : paintedOpacity;

        if (root.customColor) {
            ctx.fillStyle = root.color;
            ctx.fillRect(0, 0, w, h);
        } else if (kind === "linear" && stops.length > 1) {
            const angle = (Number(surface.angle) || 0) * Math.PI / 180;
            const dx = Math.sin(angle);
            const dy = Math.cos(angle);
            const half = 0.5 * (Math.abs(dx) * fullW + Math.abs(dy) * fullH);
            const cx = fullW / 2 - offX;
            const cy = fullH / 2 - offY;
            const gradient = ctx.createLinearGradient(
                cx - dx * half, cy - dy * half,
                cx + dx * half, cy + dy * half);
            root.fillGradient(ctx, gradient, stops);
        } else if (kind === "radial" && stops.length > 0) {
            // Ambxst mide el radio radial en coordenadas normalizadas
            // (qt_TexCoord0, 0..1): 0.5 llega al borde y 1 al máximo. El
            // Canvas trabaja en píxeles; se dibuja en un cuadrado unidad
            // escalado para conservar el mismo centro y las mismas paradas.
            const cx = surface.centerX === undefined ? 0.5 : surface.centerX;
            const cy = surface.centerY === undefined ? 0.5 : surface.centerY;
            ctx.save();
            if (root.fused) {
                ctx.scale(fullW, fullH);
                ctx.translate(-offX / fullW, -offY / fullH);
            } else {
                ctx.scale(w, h);
            }
            const gradient = ctx.createRadialGradient(cx, cy, 0, cx, cy, 1);
            for (let i = 0; i < stops.length; ++i) {
                gradient.addColorStop(
                    Math.max(0, Math.min(1, root.stopPosition(stops[i]))),
                    root.stopColor(stops[i]));
            }
            ctx.fillStyle = gradient;
            ctx.fillRect(0, 0, 1, 1);
            ctx.restore();
        } else if (kind === "halftone") {
            root.paintHalftone(ctx, surface, stops, w, h, fullW, fullH,
                offX, offY);
        } else {
            ctx.fillStyle = root.stopColor(stops[0]);
            ctx.fillRect(0, 0, w, h);
        }
        ctx.restore();

        const border = surface.border || ({});
        const borderWidth = root.effectiveBorderWidth;
        if (root.effectiveShowBorder && borderWidth > 0) {
            const strokeColor = root.effectiveBorderColor;
            ctx.save();
            ctx.strokeStyle = strokeColor;
            if (root.lip && !root.cutCorners) {
                // El labio tiene esquinas cóncavas: encoger el radio no las
                // desplaza igual que las convexas. Se recorta a la silueta
                // exacta y se traza el contorno con el doble de grosor para
                // que el borde interior siga el filo sin cruzarlo.
                ctx.lineWidth = borderWidth * 2;
                root.lipPath(ctx, 0, 0, w, h, root.resolvedRadius);
                ctx.clip();
                ctx.stroke();
            } else {
                ctx.lineWidth = borderWidth;
                const half = borderWidth / 2;
                // En un chaflán el borde interior se encoge media línea menos
                // que un radio: el corte baja 0,586 × half para seguir a 45°.
                const innerCut = Math.max(0, root.chamferSize - half * 0.5858);
                root.outlinePath(
                    ctx, half, half,
                    Math.max(0, w - borderWidth), Math.max(0, h - borderWidth),
                    Math.max(0, root.resolvedRadius - half), innerCut);
                ctx.stroke();
            }
            ctx.restore();
        }
    }

    // Textura multimedia de la apariencia «Textura». El Loader sólo se activa
    // en superficies exteriores con perfil Textura y fuente elegida; así el
    // resto de estilos y superficies no crean reproductores ni capas de
    // máscara. Va debajo del fondo y del Canvas para que el velo del tema
    // quede encima y el borde se dibuje nítido. Las fuentes preparadas por
    // kabuto-texture usan imagen cacheada o un único atlas PNG animado; en
    // Modo Gaming se mantiene visible pero pausada (Timer detenido).
    Loader {
        id: textureLoader
        anchors.fill: parent
        active: root.textureMediaActive
        visible: root.textureMediaActive && root.visible
            && root.opacity > 0 && root.width > 0 && root.height > 0
        sourceComponent: Component {
            TextureMedia {
                anchors.fill: parent
                source: Theme.textureSourceUrl
                kind: Theme.textureMediaKind
                preparedImageSource: Theme.texturePreparedImageUrl
                posterSource: Theme.texturePosterUrl
                atlasPath: Theme.textureAtlasUrl
                atlasFrames: Theme.textureAtlasFrames
                atlasFps: Theme.textureAtlasFps
                atlasColumns: Theme.textureAtlasColumns
                atlasRows: Theme.textureAtlasRows
                atlasTileWidth: Theme.textureAtlasTileWidth
                atlasTileHeight: Theme.textureAtlasTileHeight
                atlasDurationMs: Theme.textureAtlasDurationMs
                atlasEpochMs: Theme.textureAtlasEpochMs
                visible: root.visible && root.opacity > 0
                fillOpacity: root.textureLayerOpacity
                playing: root.visible && root.opacity > 0 && !GameMode.active
                shapeKey: root.textureShapeKey
                maskColor: root.shaderPrimaryColor
                outlinePath: function(ctx, w, h) {
                    root.outlinePath(ctx, 0, 0, w, h,
                        root.resolvedRadius, root.chamferSize);
                }
            }
        }
    }

    // Fondo nativo de la ruta rápida: mismo relleno sólido, radio y borde
    // interior de 1 px que dibujaría el Canvas, sin coste de rasterizado.
    Rectangle {
        id: solidBackground
        anchors.fill: parent
        visible: root.fastSolid
            || (root.shaderActive && !root.shaderMaskPainted)
        antialiasing: true
        color: root.surfaceFill
        radius: root.resolvedRadius
        border.width: root.effectiveShowBorder && root.effectiveBorderWidth > 0
            ? root.effectiveBorderWidth : 0
        border.color: root.effectiveBorderColor
    }

    // Canvas perezoso: sólo se instancia cuando la superficie necesita el
    // rasterizado (fuera de la ruta rápida sólida y de la máscara shader).
    Loader {
        id: surfaceCanvasLoader
        anchors.fill: parent
        active: root.surfaceCanvas
        sourceComponent: Component {
            Canvas {
                anchors.fill: parent
                antialiasing: true
                // Oculto para superficies sólidas y para capas que aún no
                // pueden pintar (opacidad 0, tamaño 0 o item oculto); una
                // vez pintado se conserva visible aunque la opacidad baje a
                // 0 para no repintar al volver a mostrarla.
                visible: !root.fastSolid && !root.shaderRenderActive
                    && (!root.paintDirty || (root.visible && root.opacity > 0))
                // Al salir de fastSolid (cambio de estilo sólido -> degradado
                // o halftone) el Canvas pasa de oculto a visible: un
                // requestPaint emitido antes de ser visible se pierde y la
                // superficie quedaba sin fondo. Se pide el repintado en
                // cuanto se hace visible.
                onVisibleChanged: if (visible) requestPaint()
                onPaint: root.paintSurface()
            }
        }
        onLoaded: if (item) item.requestPaint()
    }

    // Máscara alfa perezosa: un único Loader diferido instancia sólo el
    // Canvas + ShaderEffect del shaderKind activo cuando la superficie
    // puede verse. En kabuto/fastSolid (shaderKind === "" o shaderActive
    // falso: oculta, opacidad 0, tamaño 0 o Modo Gaming) el Loader está
    // inactivo y no crea ningún Canvas ni shader dormido.
    //
    // Crash de Qt 6.7 (f255494): el Loader anterior creaba el efecto
    // dentro de un handler de pulsación y Qt fallaba al conectar
    // Connections. Este árbol cargado no contiene ningún Connections
    // (toda la lógica vive en la raíz: handlers on...Changed, onLoaded
    // y onPaint), el Loader asíncrono reparte la creación entre fotogramas
    // en vez de completarla dentro del handler, y activeShaderMask()/
    // repaintShaderMask() usan shaderLoader.item con guardas. onLoaded repinta.
    Loader {
        id: shaderLoader
        anchors.fill: parent
        asynchronous: true
        active: root.shaderActive && root.shaderKind !== ""
        visible: active
        opacity: root.backgroundOpacity
        sourceComponent: {
            switch (root.shaderKind) {
            case "comic": return comicShader;
            case "pixel": return pixelShader;
            case "acuarela": return acuarelaShader;
            case "crt": return crtShader;
            case "neon-glass":
            case "anime-glass": return neonShader;
            case "ukiyo": return ukiyoShader;
            case "musgo": return musgoShader;
            case "yume": return yumeShader;
            case "tetsu": return tetsuShader;
            case "duelo": return dueloShader;
            case "orbital": return orbitalShader;
            case "nacar": return nacarShader;
            case "cauce": return cauceShader;
            default: return null;
            }
        }
        onLoaded: if (item) item.requestPaint()
    }

    Component {
        id: comicShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: ComicSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.shaderComicFill
                outline: root.shaderComicOutline
                dotAmount: root.shaderComicDots
                shine: root.shaderComicShine
                tint: root.shaderComicTint
                surfaceColor: root.shaderSurfaceColor
                primaryColor: root.shaderPrimaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: pixelShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: PixelSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.shaderPixelFill
                outline: root.shaderPixelOutline
                pixelSize: root.shaderPixelSize
                dither: root.shaderPixelDither
                tint: root.shaderPixelTint
                surfaceColor: root.shaderSurfaceColor
                primaryColor: root.shaderPrimaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: acuarelaShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: AcuarelaSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.shaderWashFill
                outline: root.shaderWashOutline
                wash: root.shaderWashAmount
                grain: root.shaderWashGrain
                tint: root.shaderWashTint
                surfaceColor: root.shaderSurfaceColor
                primaryColor: root.shaderPrimaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: crtShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: CrtSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.shaderCrtFill
                outline: root.shaderCrtOutline
                scan: root.shaderCrtScan
                grille: root.shaderCrtGrille
                glow: root.shaderCrtGlow
                tint: root.shaderCrtTint
                primaryColor: root.shaderPrimaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: neonShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: NeonGlass {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                glassAlpha: root.shaderGlassAlpha
                veil: root.shaderGlassVeil
                tint: root.shaderGlassTint
                rim: root.shaderGlassRim
                gloss: root.shaderGlassGloss
                corner: root.shaderGlassCorner
                grain: root.shaderGlassGrain
                accentFill: root.shaderGlassAccentFill
                borderStrength: 0.0
                neonAmount: root.shaderAnimeGlass ? 0.0 : 1.0
                animeAmount: root.shaderAnimeGlass ? 1.0 : 0.0
                surfaceColor: root.shaderGlassSurfaceColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: ukiyoShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: UkiyoSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: musgoShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: MusgoSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: yumeShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: YumeSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: tetsuShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: TetsuSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: dueloShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: DueloSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: orbitalShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: OrbitalSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: nacarShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: NacarSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }

    Component {
        id: cauceShader
        Canvas {
            id: maskCanvas
            anchors.fill: parent
            antialiasing: true
            layer.enabled: true
            layer.effect: CauceSurface {
                uW: Math.max(1, root.width)
                uH: Math.max(1, root.height)
                fill: root.surfaceFill
                ink: root.itemColor
                primaryColor: root.shaderPrimaryColor
                secondaryColor: root.shaderSecondaryColor
                tertiaryColor: root.shaderTertiaryColor
            }
            onPaint: root.paintShaderMask(maskCanvas)
        }
    }
    Connections {
        target: root
        function onLipChanged() { root.repaintShaderMask() }
        function onLipSideChanged() { root.repaintShaderMask() }
        function onRepaintTokenChanged() { root.repaintShaderMask() }
    }

    Item {
        id: contentItem
        anchors.fill: parent
        // Los ActionButton hijos leen parent.radius para el anillo de foco;
        // sin este alias resolvían undefined (warning de QML) al quedar su
        // padre visual en el contenedor de contenido y no en la superficie.
        readonly property real radius: root.resolvedRadius
    }
}
