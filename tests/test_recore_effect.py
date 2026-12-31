"""Contrato de las fuentes ReCore y de la capa CRT opcional de Kabuto Shell.

- Pixel Operator / Pixel Operator Mono (CC0 1.0) se cargan con FontLoader
  desde components/ReCoreFonts.qml, sin depender del sistema y una sola vez
  desde shell.qml, solo con un perfil recore* activo (o un rice derivado).
- components/ReCoreCrt.qml es una PanelWindow transparente, sin foco, con
  scope "utility", capa Top y máscara 0. Ya NO es exclusiva de ReCore/ReCore
  Paper: está desactivada por defecto en todos los perfiles mediante
  Theme.crtEnabled y se vuelve visible en cualquier perfil cuando se activa.
- Todos los parámetros (scanlines, grano, viñeta, marco, brillo, haz,
  parpadeo, paso, esquina y duración) salen de los tokens Theme.crt*.
- El Canvas dibuja scanlines, grano determinista, viñeta, marco y brillo; el
  haz y el parpadeo son animaciones opcionales condicionadas a sus tokens.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
COMPONENTS = REPOSITORY_ROOT / "components"
FONTS = COMPONENTS / "ReCoreFonts.qml"
CRT = COMPONENTS / "ReCoreCrt.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
ASSETS_FONTS = REPOSITORY_ROOT / "assets" / "fonts"
LICENSE = ASSETS_FONTS / "LICENSE-PixelOperator.txt"

FONT_FILES = (
    "PixelOperator.ttf",
    "PixelOperator-Bold.ttf",
    "PixelOperatorMono.ttf",
    "PixelOperatorMono-Bold.ttf",
)

EXPECTED_CRT_TOKENS = {
    "crtEnabled",
    "crtScanlines",
    "crtGrain",
    "crtVignette",
    "crtFrame",
    "crtBeam",
    "crtBeamOpacity",
    "crtBeamDuration",
    "crtFlicker",
    "crtScanlineStep",
    "crtCornerArm",
    "crtGlow",
}

TOKEN_USE = re.compile(r"(?<![\w.])Theme\.([A-Za-z_][A-Za-z0-9_]*)")
TOKEN_DECLARED = re.compile(
    r"^\s*(?:readonly\s+)?property\s+\w+\s+([A-Za-z_][A-Za-z0-9_]*)\s*:",
    re.MULTILINE,
)
FUNCTION_DECLARED = re.compile(
    r"^\s*function\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(",
    re.MULTILINE,
)
HEX_COLOR = re.compile(r"#[0-9a-fA-F]{3,8}\b")
QT_RGBA_CONSTANT = re.compile(r"Qt\.rgba\(\s*(?:0\.|1(?:\.0*)?\s*,)")


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def strip_comments(source: str) -> str:
    source = re.sub(r"/\*.*?\*/", " ", source, flags=re.DOTALL)
    return re.sub(r"//[^\n]*", " ", source)


def compact(source: Path | str) -> str:
    text = read(source) if isinstance(source, Path) else source
    return re.sub(r"\s+", " ", strip_comments(text)).strip()


def declared_theme_tokens() -> set[str]:
    contents = read(THEME)
    return set(TOKEN_DECLARED.findall(contents)) | set(
        FUNCTION_DECLARED.findall(contents)
    )


def font_loader_blocks() -> list[str]:
    return re.findall(r"FontLoader\s*\{(.*?)\}", read(FONTS), re.DOTALL)


def test_pixel_operator_fonts_and_cc0_license_exist() -> None:
    for name in FONT_FILES:
        path = ASSETS_FONTS / name
        assert path.is_file(), f"falta la fuente {name}"
        data = path.read_bytes()
        assert len(data) > 1024, f"{name} está vacía o truncada"
        assert data[:4] in {b"\x00\x01\x00\x00", b"OTTO", b"ttcf"}, name

    assert LICENSE.is_file()
    license_text = read(LICENSE)
    assert "CC0 1.0 Universal" in license_text


def test_recore_fonts_registers_the_four_faces_with_fontloader() -> None:
    source = read(FONTS)
    assert "import QtQuick" in source
    assert "FontLoader" in source

    blocks = font_loader_blocks()
    assert len(blocks) == 4, "deben registrarse las cuatro variantes"

    sources: list[str] = []
    for block in blocks:
        match = re.search(
            r'source:\s*Qt\.resolvedUrl\(\s*"([^"]+)"\s*\)', block
        )
        assert match is not None, f"FontLoader sin Qt.resolvedUrl: {block}"
        sources.append(match.group(1))

    expected = {f"../assets/fonts/{name}" for name in FONT_FILES}
    assert set(sources) == expected

    # Las rutas se resuelven desde components/ hacia assets/fonts/.
    for relative in sources:
        assert (COMPONENTS / relative).resolve().is_file(), relative

    # Familias que usan los perfiles (UI/serif y mono).
    assert "Pixel Operator" in source
    assert "Pixel Operator Mono" in source
    assert "PixelOperator.ttf" in source
    assert "PixelOperatorMono.ttf" in source


def test_recore_fonts_is_static_without_own_profile_gate() -> None:
    source = strip_comments(read(FONTS))
    assert "Timer" not in source
    assert "Animation" not in source
    # La puerta por perfil vive en shell.qml (Loader), no en el componente.
    assert "ThemeStyle.profile" not in source
    assert "visible: Theme" not in source


def test_shell_mounts_recore_fonts_once_and_crt_per_screen() -> None:
    shell = read(SHELL)
    assert 'import "components"' in shell
    assert len(re.findall(r"\bReCoreFonts\s*\{", shell)) == 1
    # Las fuentes solo se registran con un perfil recore* activo (o un rice
    # derivado vía baseProfile), sin instanciarse incondicionalmente.
    assert re.search(
        r"Loader\s*\{\s*id:\s*recoreFontsLoader\s*active:\s*"
        r'Theme\.profileBaseId === "recore"\s*'
        r'\|\|\s*Theme\.profileBaseId === "recore-paper"\s*'
        r"sourceComponent:\s*ReCoreFonts\s*\{\}\s*\}",
        shell,
    ), "ReCoreFonts debe montarse tras un Loader activo solo en recore*"

    assert re.search(
        r"Variants\s*\{\s*model:\s*Quickshell\.screens\s*"
        r"delegate:\s*Loader\s*\{.*?active:\s*Theme\.crtEnabled && ThemeStyle\.loaded"
        r".*?sourceComponent:\s*ReCoreCrt\s*\{.*?"
        r"screen:\s*crtLoader\.modelData",
        shell,
        re.S,
    ), "shell.qml debe montar ReCoreCrt por pantalla mediante un Loader activo"


def test_recore_crt_is_a_transparent_top_layer_surface() -> None:
    source = read(CRT)
    flat = compact(CRT)

    assert len(re.findall(r"\bPanelWindow\s*\{", source)) == 1
    assert "import Quickshell" in source
    assert "import Quickshell.Wayland" in source
    assert 'import "../theme"' in source
    assert "required property var modelData" in source

    assert 'color: "transparent"' in flat
    assert "exclusiveZone: -2" in flat
    assert "focusable: false" in flat
    assert "WlrLayershell.layer: WlrLayer.Top" in flat
    assert "WlrLayershell.layer: WlrLayer.Overlay" not in flat
    assert 'WlrLayershell.namespace: "utility"' in flat
    assert "WlrLayershell.keyboardFocus: WlrKeyboardFocus.None" in flat
    assert "mask: Region { x: 0 y: 0 width: 0 height: 0 }" in flat
    assert "QtQuick.Controls" not in source
    assert "PopupWindow" not in source


def test_recore_crt_is_disabled_by_default_and_available_to_every_profile() -> None:
    source = read(CRT)
    flat = compact(CRT)

    assert "visible: Theme.crtEnabled && ThemeStyle.loaded" in flat
    # Ya no está atada a ReCore/ReCore Paper ni se fuerza visible.
    assert "ThemeStyle.profile" not in strip_comments(source)
    assert 'profile === "recore' not in strip_comments(source)
    assert "visible: true" not in flat

    theme_source = read(THEME)
    assert (
        "readonly property bool crtEnabled: theme.crtConfig.enabled === true"
        in theme_source
    )
    styles_source = read(REPOSITORY_ROOT / "theme" / "StyleProfiles.js")
    defaults = re.search(r"var DEFAULT_CRT = \{(.*?)\};", styles_source, re.S)
    assert defaults is not None
    assert re.search(r"enabled:\s*false", defaults.group(1))
    # Los perfiles de fábrica (ReCore incluidos) nunca activan el CRT.
    assert "entry.crt.enabled = false;" in styles_source


def test_recore_crt_uses_all_crt_tokens_from_theme() -> None:
    code = strip_comments(read(CRT))
    used = set(TOKEN_USE.findall(code))
    assert EXPECTED_CRT_TOKENS <= used, sorted(EXPECTED_CRT_TOKENS - used)

    declared = declared_theme_tokens()
    # Los tokens crt* los añade Theme.qml (ThemeStyle); este contrato fija
    # que la capa los consume todos y no inventa otros tokens inexistentes.
    unknown = sorted(used - declared - EXPECTED_CRT_TOKENS)
    assert unknown == [], f"tokens Theme.* inexistentes: {unknown}"


def test_recore_crt_has_no_hardcoded_colors() -> None:
    for path in (CRT, FONTS):
        code = strip_comments(read(path))
        assert not HEX_COLOR.search(code), path.name
        assert not QT_RGBA_CONSTANT.search(code), path.name
        assert not re.search(r'["\']rgba?\(', code), path.name
        assert not re.search(r'color\s*:\s*"(?:white|black)"', code), path.name


def test_recore_crt_draws_scanlines_grain_vignette_frame_and_glow() -> None:
    source = read(CRT)
    for function in (
        "function paintCrt",
        "function drawScanlines",
        "function drawGrain",
        "function drawCornerFrame",
        "function drawVignette",
        "function drawGlow",
        "function grainHash",
    ):
        assert function in source, function

    # Scanlines con paso y opacidad de los tokens Theme.crt*.
    assert "ctx.fillRect(0, y, w, 1)" in source
    assert "ctx.globalAlpha = root.scanlineAlpha" in source
    assert "Theme.crtScanlineStep" in source
    # Grano determinista por hash de coordenadas, sin Math.random.
    assert "grainHash(x, y)" in source
    assert "Math.random" not in source
    assert "ctx.fillRect(x, y, mote, mote)" in source
    assert "root.grainAlpha" in source
    # En fondos oscuros una segunda pasada clara mantiene las scanlines
    # visibles (las líneas oscuras desaparecen sobre negro OLED).
    assert "scanlineHighlightAlpha" in source
    assert "ctx.fillStyle = root.scanlineHighlightColor" in source
    assert "root.scanlineAlpha * 0.35" in source
    # Marco de esquinas con trazo en el color de señal y longitud tokenizada.
    assert "ctx.strokeStyle = root.signalColor" in source
    assert "ctx.globalAlpha = root.frameAlpha" in source
    assert "Theme.crtCornerArm" in source
    # Viñeta y brillo con gradientes radiales derivados de tokens.
    assert "createRadialGradient" in source
    assert "Qt.alpha(root.vignetteColor" in source
    assert "Qt.alpha(root.glowColor" in source
    assert "Theme.crtVignette" in source
    assert "Theme.crtGlow" in source


def test_recore_crt_optional_beam_and_flicker_are_token_gated() -> None:
    source = read(CRT)
    code = strip_comments(source)

    assert "Canvas {" in code
    assert "onPaint:" in code
    assert "requestPaint()" in code
    assert "Qt.callLater" in code
    assert "Timer" not in code
    assert "MultiEffect" not in code
    assert "ShaderEffect" not in code
    assert "blur" not in code.lower()

    # Las animaciones existen pero sólo corren con su token activo y visible.
    assert "SequentialAnimation {" in code
    assert "NumberAnimation {" in code
    assert "running: root.visible && root.flicker && !GameMode.active" in code
    assert "running: root.visible && root.beam && root.beamAlpha > 0 && !GameMode.active" in code
    assert "Theme.crtBeam" in code
    assert "Theme.crtBeamOpacity" in code
    assert "Theme.crtBeamDuration" in code
    assert "Theme.crtFlicker" in code
    # Sin parpadeo/haz apagados no debe quedar opacidad residual: al parar en
    # Modo Gaming la opacidad vuelve a 1 (no queda el valle 0.93 del flicker).
    assert "flickerLayer.opacity = 1.0" in code
    assert "if (!running)" in code
    assert "onStopped: flickerLayer.opacity = 1.0" in code


def test_recore_crt_greys_early_handlers_and_reaches_vignette_at_corners() -> None:
    source = read(CRT)

    # Los handlers de tokens no deben tocar ids hijos antes de completarse.
    assert "property bool ready: false" in source
    assert "onScanlinesChanged: if (root.ready) canvas.requestPaint()" in source
    assert "onVisibleChanged: {\n        if (!root.ready)" in source
    assert "root.ready = true;" in source
    # La viñeta alcanza su alfa configurado en las esquinas reales (16:9).
    assert "const outer = Math.hypot(w * 0.5, h * 0.5);" in source


def test_recore_crt_adapts_to_light_surfaces() -> None:
    flat = compact(CRT)

    assert "lightSurface: Theme.lightSurface" in flat
    assert (
        "vignetteColor: root.lightSurface ? Theme.m3OnSurfaceVariant : "
        "Theme.m3SurfaceContainerLowest"
    ) in flat
    assert "surfaceDamp: root.lightSurface ? 0.55 : 1.0" in flat
    for token in ("m3Primary", "m3OnSurfaceVariant"):
        assert token in flat
    # ReCore no usa teal inventado en la capa CRT: el brillo es señal.
    assert "m3Tertiary" not in flat
    assert "glowColor: Theme.m3Primary" in flat
