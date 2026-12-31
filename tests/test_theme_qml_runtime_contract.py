"""Contratos de ejecución QML que los tests estáticos no veían.

- Los singletons/objetos QML llaman a funciones de StyleProfiles.js por su
  nombre de función de nivel superior (QML expone esas funciones, no las
  claves del objeto module.exports). `roundness` era una clave del objeto y
  provocaba un TypeError al arrancar; debe llamarse `roundnessOf`.
- WallpaperLayer se instancia bajo Variants: necesita declarar
  `required property var modelData` para que el modelo inyecte la pantalla.
"""

from __future__ import annotations

import re
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
THEME = REPOSITORY_ROOT / "theme" / "Theme.qml"
STYLE_PROFILES = REPOSITORY_ROOT / "theme" / "StyleProfiles.js"
LAYER = REPOSITORY_ROOT / "modules" / "wallpaper" / "WallpaperLayer.qml"
SHELL = REPOSITORY_ROOT / "shell.qml"


def test_style_profiles_is_a_shared_pragma_library() -> None:
    """Todos los QML deben compartir el registro de overrides y rices.

    Sin `.pragma library`, cada archivo QML que importa StyleProfiles.js
    recibe una copia aislada del estado del módulo: ThemeStyle guardaba el
    cambio (por ejemplo el interruptor CRT) y Theme/StyledSurface seguían
    viendo el perfil de fábrica.
    """
    lines = STYLE_PROFILES.read_text(encoding="utf-8").splitlines()
    assert lines and lines[0].strip() == ".pragma library"


def test_theme_uses_a_top_level_styleprofiles_function() -> None:
    theme = THEME.read_text(encoding="utf-8")
    js = STYLE_PROFILES.read_text(encoding="utf-8")

    assert "StyleProfiles.roundnessOf(theme.styleProfile)" in theme
    assert "StyleProfiles.roundness(" not in theme
    assert "function roundnessOf(" in js


def test_every_qml_styleprofiles_call_exists_as_a_top_level_function() -> None:
    js = STYLE_PROFILES.read_text(encoding="utf-8")
    top_level = set(re.findall(r"^function\s+([A-Za-z_]\w*)\s*\(", js, re.M))
    assert top_level

    calls: set[str] = set()
    for path in list((REPOSITORY_ROOT / "modules").rglob("*.qml")) + [
        THEME,
        REPOSITORY_ROOT / "components" / "StyledSurface.qml",
    ]:
        text = path.read_text(encoding="utf-8")
        # Los comentarios mencionan "StyleProfiles.js (...)" y no son llamadas.
        text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
        text = re.sub(r"//[^\n]*", " ", text)
        calls.update(re.findall(r"StyleProfiles\.([A-Za-z_]\w*)\s*\(", text))

    missing = sorted(calls - top_level)
    assert not missing, f" funciones StyleProfiles sin función QML: {missing}"


def test_wallpaper_layer_declares_model_data_for_variants() -> None:
    layer = LAYER.read_text(encoding="utf-8")
    shell = SHELL.read_text(encoding="utf-8")

    assert "required property var modelData" in layer
    assert re.search(
        r"delegate:\s*WallpaperLayer\s*\{[^}]*screen:\s*modelData",
        shell,
        re.S,
    )
