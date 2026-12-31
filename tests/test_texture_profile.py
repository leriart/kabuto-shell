"""Contrato de la apariencia «Textura» y su medio editable.

La apariencia Textura (perfil integrado ``texture``) pinta una imagen, GIF,
vídeo o enlace directo elegido por el usuario bajo el velo tonal del tema.
El medio se normaliza y clasifica en Theme/TextureMedia.js, se guarda en
style.json desde ThemeStyle y StyledSurface sólo instancia TextureMedia en
las superficies exteriores cuando el perfil Textura está activo.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
TEXTURE_MEDIA_JS = REPOSITORY_ROOT / "theme" / "TextureMedia.js"
TEXTURE_COMPONENT = REPOSITORY_ROOT / "components" / "TextureMedia.qml"
STYLED_SURFACE = REPOSITORY_ROOT / "components" / "StyledSurface.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
THEME_STYLE = REPOSITORY_ROOT / "theme" / "ThemeStyle.qml"
STYLE_PANEL = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "StyleProfilesPanel.qml"
)
EDITOR_PANEL = (
    REPOSITORY_ROOT / "modules" / "secondmenu" / "ThemeEditorPanel.qml"
)
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
STYLE_LOADER = (
    REPOSITORY_ROOT / "tests" / "support" / "style_profiles_loader.js"
)

HEX_LITERAL = re.compile(r"#[0-9a-fA-F]{3,8}\b")


def contents(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _node() -> str:
    node = shutil.which("node")
    if node is None:
        pytest.skip("node no disponible")
    return node


def _run_node(script: str) -> dict:
    result = subprocess.run(  # noqa: S603
        [_node(), "-e", script],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return json.loads(result.stdout)


def test_texture_media_normalizes_sources_and_detects_kind() -> None:
    script = (
        "const T = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(TEXTURE_MEDIA_JS)) + ");"
        "process.stdout.write(JSON.stringify({"
        "empty: T.normalizeSource('', '/home/deck'),"
        "tilde: T.normalizeSource('  ~/Pictures/fondo.png  ', '/home/deck'),"
        "absolute: T.normalizeSource('/tmp/mi foto.gif', '/home/deck'),"
        "relative: T.normalizeSource('Pictures/a.png', '/home/deck'),"
        "remote: T.normalizeSource('https://example.com/a.mp4?x=1', '/home/deck'),"
        "file: T.normalizeSource('file:///tmp/a.webp', '/home/deck'),"
        "data: T.normalizeSource('data:image/png;base64,abc', '/home/deck'),"
        "kinds: {"
        "jpg: T.kindFor('foto.JPG'),"
        "gif: T.kindFor('https://x.test/anim.gif?cache=1'),"
        "mp4: T.kindFor('/tmp/clip.MP4?x=1'),"
        "webm: T.kindFor('https://x.test/clip.webm#t=1'),"
        "svg: T.kindFor('icono.svg'),"
        "noext: T.kindFor('https://x.test/imagen?id=3')"
        "},"
        "labels: [T.kindLabel('video'), T.kindLabel('animated'),"
        "         T.kindLabel('image')],"
        "name: T.displayName('https://x.test/a%20b.png?x=1'),"
        "summaryLocal: T.sourceSummary('/tmp/foto.jpg', '/home/deck'),"
        "summaryRemote: T.sourceSummary('https://x.test/v.mp4', '/home/deck'),"
        "summaryEmpty: T.sourceSummary('', '/home/deck'),"
        "clean: T.cleanText('  uno\\n dos\\t ')"
        "}));"
    )
    data = _run_node(script)

    assert data["empty"] == ""
    assert data["tilde"] == "file:///home/deck/Pictures/fondo.png"
    assert data["absolute"] == "file:///tmp/mi%20foto.gif"
    assert data["relative"] == "file:///home/deck/Pictures/a.png"
    assert data["remote"] == "https://example.com/a.mp4?x=1"
    assert data["file"] == "file:///tmp/a.webp"
    assert data["data"] == "data:image/png;base64,abc"
    assert data["kinds"] == {
        "jpg": "image",
        "gif": "animated",
        "mp4": "video",
        "webm": "video",
        "svg": "image",
        "noext": "image",
    }
    assert data["labels"] == ["Vídeo", "GIF animado", "Imagen"]
    assert data["name"] == "a b.png"
    assert data["summaryLocal"] == "Imagen local · foto.jpg"
    assert data["summaryRemote"] == "Vídeo remoto · v.mp4"
    assert data["summaryEmpty"].startswith("Sin textura")
    assert data["clean"] == "uno  dos"


def test_texture_media_file_url_and_local_path_round_trip() -> None:
    script = (
        "const T = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(TEXTURE_MEDIA_JS)) + ");"
        "process.stdout.write(JSON.stringify({"
        "urlSpace: T.fileUrl('/tmp/mi foto.png'),"
        "urlUtf8: T.fileUrl('/tmp/año/é.gif'),"
        "urlAlready: T.fileUrl('file:///tmp/x.png'),"
        "urlRelative: T.fileUrl('Pictures/x.png'),"
        "urlEmpty: T.fileUrl(''),"
        "localSpace: T.localPath('file:///tmp/mi%20foto.png'),"
        "localUtf8: T.localPath('file:///tmp/a%C3%B1o.gif'),"
        "localQuery: T.localPath('file:///tmp/a.png?x=1'),"
        "localHost: T.localPath('file://localhost/tmp/x.png'),"
        "localAbsolute: T.localPath('/tmp/sin espacios.png'),"
        "localRemote: T.localPath('https://x.test/a.png'),"
        "localData: T.localPath('data:image/png;base64,abc'),"
        "localQrc: T.localPath('qrc:/a.png'),"
        "localImage: T.localPath('image://icon/a'),"
        "localRelative: T.localPath('Pictures/a.png'),"
        "localEmpty: T.localPath('')"
        "}));"
    )
    data = _run_node(script)

    assert data["urlSpace"] == "file:///tmp/mi%20foto.png"
    assert data["urlUtf8"] == "file:///tmp/a%C3%B1o/%C3%A9.gif"
    assert data["urlAlready"] == "file:///tmp/x.png"
    assert data["urlRelative"] == ""
    assert data["urlEmpty"] == ""
    assert data["localSpace"] == "/tmp/mi foto.png"
    assert data["localUtf8"] == "/tmp/año.gif"
    assert data["localQuery"] == "/tmp/a.png"
    assert data["localHost"] == "/tmp/x.png"
    assert data["localAbsolute"] == "/tmp/sin espacios.png"
    assert data["localRemote"] == ""
    assert data["localData"] == ""
    assert data["localQrc"] == ""
    assert data["localImage"] == ""
    assert data["localRelative"] == ""
    assert data["localEmpty"] == ""


def test_texture_profile_is_registered_and_inherited_by_rices() -> None:
    script = (
        "const S = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(STYLE_PROFILES)) + ");"
        "const p = S.profile('texture');"
        "const baseCount = S.profiles().length;"
        "const rice = S.createRice('texture', 'rice-fondo', 'Fondo', '紋',"
        "  'Rice con textura propia para probar la herencia.');"
        "S.setCustomProfiles([rice]);"
        "process.stdout.write(JSON.stringify({"
        "ids: S.ids(),"
        "count: baseCount,"
        "riceBase: rice.baseProfile,"
        "id: p.id,"
        "name: p.name,"
        "kanji: p.kanji,"
        "description: p.description,"
        "palette: p.palette,"
        "colors: p.colors,"
        "icons: p.icons,"
        "crtEnabled: p.crt.enabled,"
        "kinds: Array.from(new Set(Object.values(p.surfaces).map((s) => s.kind))),"
        "opacities: Object.fromEntries(Object.entries(p.surfaces).map(([k, v]) => [k, v.opacity])),"
        "usesTexture: S.usesTexture('texture'),"
        "usesTextureObject: S.usesTexture(p),"
        "usesTextureRice: S.usesTexture('rice-fondo'),"
        "usesTextureRiceObject: S.usesTexture(rice || { id: 'rice-x', baseProfile: 'texture' }),"
        "plainUses: S.usesTexture('kabuto'),"
        "shader: S.shaderOf('texture'),"
        "high: S.isHighConsumption('texture'),"
        "unknownUses: S.usesTexture('no-existe')"
        "}));"
    )
    data = _run_node(script)

    assert "texture" in data["ids"]
    assert data["count"] == 44
    assert data["id"] == "texture"
    assert data["name"] == "Textura"
    assert data["kanji"] == "紋"
    for token in ("imagen", "GIF", "vídeo", "enlace"):
        assert token in data["description"]
    assert data["palette"] is None
    assert data["colors"] is None
    assert data["icons"] == "line"
    assert data["crtEnabled"] is False
    assert data["kinds"] == ["linear"]
    assert all(value <= 1 for value in data["opacities"].values())
    for variant in ("popup", "bar", "dock", "rail", "card", "chip",
                    "pane", "common", "focus", "internalbg"):
        assert 0.5 <= data["opacities"][variant] < 1, variant
    assert data["riceBase"] == "texture"
    assert data["usesTexture"] is True
    assert data["usesTextureObject"] is True
    assert data["usesTextureRice"] is True
    assert data["usesTextureRiceObject"] is True
    assert data["plainUses"] is False
    assert data["shader"] == ""
    assert data["high"] is False
    assert data["unknownUses"] is False


def test_theme_style_persists_texture_and_opens_native_picker() -> None:
    style = contents(THEME_STYLE)

    for token in (
        'import "TextureMedia.js" as TextureMedia',
        "property string textureSource: \"\"",
        "property real textureOpacity: 0.68",
        "property string texturePickError: \"\"",
        "readonly property string resolvedTextureSource:",
        "TextureMedia.normalizeSource(root.textureSource, root.homeDir)",
        "readonly property string textureMediaKind:",
        "TextureMedia.kindFor(root.resolvedTextureSource)",
        "function normalizeTextureOpacity(value)",
        "function setTextureSource(value)",
        "function clearTextureSource()",
        "function setTextureOpacity(value)",
        "function chooseTextureFile()",
        "function handleTexturePicked(exitCode, output)",
        'kdialog --title "Elegir textura" --getopenfilename',
        'zenity --file-selection --title="Elegir textura"',
        "onTextureSourceChanged: if (!root.syncing) root.save()",
        "onTextureOpacityChanged: if (!root.syncing) root.save()",
        "property string textureSource: \"\"",
        "property real textureOpacity: 0.68",
        "root.textureSource = TextureMedia.cleanText(adapter.textureSource)",
        "root.textureOpacity =",
        "root.normalizeTextureOpacity(adapter.textureOpacity)",
    ):
        assert token in style, token
    assert '\\"textureSource\\":' in style
    assert '\\"textureOpacity\\":' in style
    for token in (
        "property string textureCachedPath: \"\"",
        "property string textureCachedKind: \"\"",
        "property bool textureCachedAtlas: false",
        "property int textureCachedFrames: 1",
        "property int textureCachedFps: 0",
        "property int textureCachedColumns: 1",
        "property int textureCachedRows: 1",
        "property int textureCachedTileWidth: 0",
        "property int textureCachedTileHeight: 0",
        "property int textureCachedDurationMs: 0",
        "property real textureAtlasEpochMs: 0",
        "property bool textureCachePreparing: false",
        "property string textureCacheError: \"\"",
        "property string texturePosterPath: \"\"",
        '"kabuto-texture", "prepare", local,',
        '"kabuto-texture", "poster", local,',
        '"--cache", root.paletteCacheDir',
        "onResolvedTextureSourceChanged: root.handleTextureSourceChanged()",
        "interval: 180",
        "id: texturePrep",
        "id: texturePoster",
        "function prepareTexturePosterNow()",
        "function applyTexturePoster(exitCode, output, requestKey)",
        "root.texturePosterPath = url",
        "exitCode === 127",
        "if (!root.prepareTexturePosterNow() && !texturePoster.running)",
        "root.prepareTextureNow();",
        "TextureMedia.fileUrl(parsed.poster)",
        "TextureMedia.fileUrl(posterValue)",
        "stdout: StdioCollector {",
        "JSON.parse(",
        "TextureMedia.fileUrl(parsed.path)",
        "TextureMedia.localPath(root.resolvedTextureSource)",
        "if (requestKey === currentSource && exitCode === 0)",
        "if (exitCode !== 127)",
    ):
        assert token in style, token
    assert "QtQuick.Controls" not in style
    assert "sudo" not in style


def _extract_function(source: str, name: str) -> str:
    marker = f"function {name}("
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 0
    quote: str | None = None
    escaped = False
    for index in range(opening, len(source)):
        char = source[index]
        if quote is not None:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in {'"', "'"}:
            quote = char
            continue
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError(f"función sin cerrar en ThemeStyle.qml: {name}")


def test_theme_style_texture_functions_clamp_and_update_source() -> None:
    source = contents(THEME_STYLE)
    functions = "\n".join(
        _extract_function(source, name)
        for name in (
            "normalizeTextureOpacity", "setTextureSource",
            "clearTextureSource", "setTextureOpacity", "handleTexturePicked",
        )
    )
    script = (
        "const TextureMedia = require(" + json.dumps(str(STYLE_LOADER)) + ")("
        + json.dumps(str(TEXTURE_MEDIA_JS)) + ");"
        "const root = { textureSource: '', textureOpacity: 0.68,"
        " texturePickError: '' };"
        + functions + "\n"
        "root.normalizeTextureOpacity = normalizeTextureOpacity;"
        "root.setTextureSource = setTextureSource;"
        "root.clearTextureSource = clearTextureSource;"
        "root.setTextureOpacity = setTextureOpacity;"
        "root.handleTexturePicked = handleTexturePicked;"
        "const out = {"
        " defaultNull: normalizeTextureOpacity(null),"
        " defaultText: normalizeTextureOpacity(''),"
        " low: normalizeTextureOpacity(0.01),"
        " high: normalizeTextureOpacity(9),"
        " rounded: normalizeTextureOpacity(0.676),"
        " setSource: setTextureSource('  ~/foto.png\\n '),"
        " source: root.textureSource,"
        " setIdempotent: setTextureSource('~/foto.png'),"
        " setOpacity: setTextureOpacity(0.5),"
        " opacity: root.textureOpacity,"
        " picked: (function() {"
        "   root.handleTexturePicked(0, ' /tmp/video.mp4 ');"
        "   return [root.textureSource]; })(),"
        " missing: (function() {"
        "   root.handleTexturePicked(127, '');"
        "   return root.texturePickError; })(),"
        " cancelKeeps: (function() {"
        "   root.handleTexturePicked(1, '');"
        "   return root.textureSource; })(),"
        " clear: (function() {"
        "   root.clearTextureSource();"
        "   return [root.textureSource, root.texturePickError]; })()"
        "};"
        "process.stdout.write(JSON.stringify(out));"
    )
    data = _run_node(script)

    assert data["defaultNull"] == 0.68
    assert data["defaultText"] == 0.68
    assert data["low"] == 0.05
    assert data["high"] == 1.0
    assert data["rounded"] == 0.68
    assert data["setSource"] is True
    assert data["source"] == "~/foto.png"
    assert data["setIdempotent"] is True
    assert data["setOpacity"] is True
    assert data["opacity"] == 0.5
    assert data["picked"] == ["/tmp/video.mp4"]
    assert "selector de archivos" in data["missing"]
    assert data["cancelKeeps"] == "/tmp/video.mp4"
    assert data["clear"] == ["", ""]


def test_theme_exposes_texture_tokens_for_qml() -> None:
    theme = contents(THEME)

    for token in (
        "readonly property bool profileUsesTexture:",
        "StyleProfiles.usesTexture(theme.styleProfile)",
        "readonly property string textureSourcePreference:",
        "readonly property string textureSource:",
        "readonly property string textureSourceUrl:",
        "ThemeStyle.resolvedTextureSource",
        "readonly property string textureMediaKind:",
        "ThemeStyle.textureMediaKind",
        "readonly property real textureOpacity:",
        "readonly property bool textureActive:",
        "theme.profileUsesTexture && theme.textureSourceUrl !== \"\"",
        "readonly property string texturePreparedImageUrl:",
        "ThemeStyle.textureCachedKind === \"image\"",
        "readonly property string texturePosterUrl:",
        "ThemeStyle.texturePosterPath",
        "readonly property string textureAtlasUrl:",
        "ThemeStyle.textureCachedAtlas === true",
        "readonly property bool textureAtlasReady:",
        "theme.textureAtlasUrl !== \"\"",
        ">= Number(ThemeStyle.textureCachedFrames)",
        "readonly property int textureAtlasFrames:",
        "readonly property int textureAtlasFps:",
        "readonly property int textureAtlasColumns:",
        "readonly property int textureAtlasRows:",
        "readonly property int textureAtlasTileWidth:",
        "readonly property int textureAtlasTileHeight:",
        "readonly property int textureAtlasDurationMs:",
        "readonly property real textureAtlasEpochMs:",
    ):
        assert token in theme, token


def test_styled_surface_renders_texture_only_on_outer_surfaces() -> None:
    surface = contents(STYLED_SURFACE)

    for token in (
        "readonly property bool textureOuter:",
        "root.variant === \"bar\"",
        "root.variant === \"dock\"",
        "root.variant === \"popup\"",
        "root.variant === \"bg\"",
        "readonly property bool textureSurface: !root.previewProfile",
        "Theme.profileUsesTexture && Theme.textureSourceUrl !== \"\"",
        "readonly property bool textureMediaActive:",
        "readonly property bool textureOverlayActive:",
        "textureLoader.item.errorText.length > 0",
        "readonly property real textureLayerOpacity:",
        "Theme.textureOpacity",
        "id: textureLoader",
        "active: root.textureMediaActive",
        "sourceComponent: Component {",
        "TextureMedia {",
        "source: Theme.textureSourceUrl",
        "kind: Theme.textureMediaKind",
        "preparedImageSource: Theme.texturePreparedImageUrl",
        "posterSource: Theme.texturePosterUrl",
        "atlasPath: Theme.textureAtlasUrl",
        "atlasFrames: Theme.textureAtlasFrames",
        "atlasFps: Theme.textureAtlasFps",
        "atlasColumns: Theme.textureAtlasColumns",
        "atlasRows: Theme.textureAtlasRows",
        "atlasTileWidth: Theme.textureAtlasTileWidth",
        "atlasTileHeight: Theme.textureAtlasTileHeight",
        "atlasDurationMs: Theme.textureAtlasDurationMs",
        "atlasEpochMs: Theme.textureAtlasEpochMs",
        "visible: root.visible && root.opacity > 0",
        "fillOpacity: root.textureLayerOpacity",
        "playing: root.visible && root.opacity > 0 && !GameMode.active",
        "outlinePath: function(ctx, w, h)",
        "root.outlinePath(ctx, 0, 0, w, h",
        "&& !root.textureSurface",
        "&& !root.textureOverlayActive",
        "const paintedOpacity = root.textureOverlayActive",
        "root.textureOverlayActive\n            ? opacity * Math.max(0.28, 1 - 0.58 * textureStrength)",
        "const textureStrength = root.textureOverlayActive",
    ):
        assert token in surface, token
    assert "ShaderEffectSource" not in surface
    assert "QtQuick.Controls" not in surface
    assert not HEX_LITERAL.search(surface)


def test_texture_atlas_frame_cadence_lives_with_its_consumers() -> None:
    media = contents(TEXTURE_COMPONENT)
    viewport_start = media.index("id: atlasViewport")
    viewport_end = media.index("id: atlasTimer")
    viewport = media[viewport_start:viewport_end]
    assert "readonly property int frameMs:" in viewport
    assert "readonly property int frameMs:" not in media[viewport_end:]
    assert media.count("readonly property int frameMs:") == 1
    assert "interval: Math.max(16, atlasViewport.frameMs)" in media
    assert "const frameMs = Math.max(1, atlasViewport.frameMs);" in media


def test_texture_media_component_supports_image_gif_video_and_mask() -> None:
    media = contents(TEXTURE_COMPONENT)

    for token in (
        "import QtMultimedia",
        "import QtQuick.Effects",
        "import \"../theme\"",
        "property string source: \"\"",
        "property string kind: \"image\"",
        "property bool playing: true",
        "property string preparedImageSource: \"\"",
        "property string posterSource: \"\"",
        "property string atlasPath: \"\"",
        "property int atlasFrames: 1",
        "property int atlasFps: 10",
        "property int atlasColumns: 1",
        "property int atlasRows: 1",
        "property int atlasTileWidth: 0",
        "property int atlasTileHeight: 0",
        "property int atlasDurationMs: 0",
        "property real atlasEpochMs: 0",
        "property int frameIndex: 0",
        "readonly property bool useAtlas:",
        "root.atlasPath !== \"\" && root.atlasFrames > 1",
        "root.atlasColumns * root.atlasRows >= root.atlasFrames",
        "property bool atlasFailed: false",
        "readonly property bool posterActive:",
        "&& !root.atlasFailed\n        && root.posterSource.length > 0",
        "property real fillOpacity: 1",
        "opacity: root.fillOpacity",
        "property var outlinePath: null",
        "property string shapeKey: \"\"",
        "property color maskColor: Theme.m3OnSurface",
        "onVisibleChanged: {",
        "onMaskColorChanged: maskCanvas.requestPaint()",
        "Image {",
        "AnimatedImage {",
        "VideoOutput {",
        "MediaPlayer {",
        "fillMode: Image.PreserveAspectCrop",
        "id: posterImage",
        "visible: root.posterActive",
        "root.posterSource.length > 0",
        "asynchronous: true",
        "cache: true",
        "!root.useAtlas\n                && !root.posterActive",
        "!root.posterActive ? root.source : \"\"",
        "!root.posterActive && root.playing",
        "videoOutput: videoOutput",
        "audioOutput: null",
        "loops: MediaPlayer.Infinite",
        "autoPlay: root.isVideo && !root.useAtlas",
        "|| root.posterActive)",
        "player.pause()",
        "Canvas {",
        "ShaderEffectSource {",
        "hideSource: true",
        "live: false",
        "maskEnabled: true",
        "maskSource: maskTexture",
        "root.outlinePath(ctx, w, h)",
        "root.maskColor",
        "function reportFailure(message)",
        "id: atlasViewport",
        "clip: true",
        "visible: root.useAtlas",
        "id: atlasImage",
        "source: root.useAtlas ? root.atlasPath : \"\"",
        "cache: true",
        "asynchronous: true",
        "id: atlasTimer",
        "readonly property int frameMs: root.atlasDurationMs > 0",
        "interval: Math.max(16, atlasViewport.frameMs)",
        "triggeredOnStart: true",
        "root.atlasFailed = true;",
        "const elapsed = Math.max(0, Date.now() - root.atlasEpochMs);",
        "root.frameIndex = Math.floor(elapsed / frameMs) % total;",
        "running: root.playing && root.visible && root.useAtlas",
        "root.preparedImageSource.length > 0",
        "cache: root.preparedImageSource.length > 0",
        "root.isAnimated && !root.useAtlas",
        "root.isVideo && !root.useAtlas",
        "onAtlasPathChanged: {",
    ):
        assert token in media, token
    assert "Image.Stretch" in media
    assert "atlasViewport.atlasScale" in media
    assert "No se pudo cargar la textura animada; se usa el original." in media
    # Sin Connections dentro del Loader para no repetir el fallo de Qt 6.7.
    assert "Connections {" not in media
    assert "QtQuick.Controls" not in media
    assert not HEX_LITERAL.search(media)
    assert "Theme.textDim" not in media


def test_texture_media_bounds_still_and_poster_without_touching_atlas() -> None:
    """Póster/imagen acotados al tamaño físico para no retener la textura
    a resolución de origen en cada superficie exterior.

    El atlas conserva la rejilla completa (todas las celdas deben estar en
    memoria) y sin cota: acotarlo por superficie rompería los fotogramas
    lejanos. El `sourceSize` derivado sólo cambia con la geometría o la
    escala de sesión; cambiarlo por fotograma recargaría la imagen
    (documentación Qt). Sin cadena mipmap en lo ya acotado: pagaría
    ~+33 % de VRAM por superficie y excluiría la textura del atlas.
    """
    media = contents(TEXTURE_COMPONENT)

    assert "ShellLayout.shellScale" in media
    assert "readonly property int boundedWidth:" in media
    assert "readonly property int boundedHeight:" in media
    assert "root.boundedWidth" in media
    assert "root.boundedHeight" in media
    assert media.count("sourceSize.width: root.boundedWidth") == 2
    assert media.count("sourceSize.height: root.boundedHeight") == 2
    assert "mipmap: false" in media
    assert "mipmap: true" not in media
    # El atlas sigue completo y compartido, sin cota por superficie.
    assert "source: root.useAtlas ? root.atlasPath : \"\"" in media
    assert "cache: true" in media
    atlas = media.split("id: atlasImage", 1)[1].split("}", 1)[0]
    assert "sourceSize" not in atlas
    # Sin recargas por fotograma: ningún binding de sourceSize lee frameIndex.
    bounded = media.split("id: posterImage", 1)[1]
    assert "frameIndex" not in bounded.split("id: animatedLayer", 1)[0]


def test_style_panel_configures_texture_with_theme_controls() -> None:
    panel = contents(STYLE_PANEL)

    for token in (
        'import "../../theme/TextureMedia.js" as TextureMedia',
        'text: "Textura de la apariencia"',
        "Theme.profileUsesTexture",
        "id: textureInput",
        "ThemeStyle.setTextureSource(value)",
        "ThemeStyle.chooseTextureFile()",
        "ThemeStyle.clearTextureSource()",
        "ThemeStyle.setTextureOpacity(",
        "ThemeStyle.textureSource",
        "ThemeStyle.textureOpacity",
        "ThemeStyle.texturePickError",
        "TextureMedia.sourceSummary(ThemeStyle.textureSource,",
        "textureInput.syncSource()",
        "SettingSlider {",
        "onCommitted: (value) => ThemeStyle.setTextureOpacity(",
        'icon: "folder"',
        'icon: "trash"',
        "VirtualKeyboard.fieldFocused(textureInput)",
        "VirtualKeyboard.fieldBlurred(textureInput)",
    ):
        assert token in panel, token
    assert "QtQuick.Controls" not in panel
    assert not HEX_LITERAL.search(panel)
    editor = contents(EDITOR_PANEL)
    assert "StyleProfiles.usesTexture(ThemeStyle.profile)" in editor
    assert "Apariencia → Estilo visual" in editor
