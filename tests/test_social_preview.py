"""Vista previa social de GitHub y limpieza de la tarjeta de enlace del README."""

from __future__ import annotations

import struct
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
PREVIEW = REPOSITORY_ROOT / "docs" / "social-preview.png"
PREVIEW_SVG = REPOSITORY_ROOT / "docs" / "social-preview.svg"
OLD_CARD = REPOSITORY_ROOT / "docs" / "github-card.svg"
READMES = (
    REPOSITORY_ROOT / "README.md",
    REPOSITORY_ROOT / "README.es.md",
)


def test_social_preview_is_a_github_sized_png() -> None:
    assert PREVIEW.is_file()
    data = PREVIEW.read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n")
    width, height = struct.unpack(">II", data[16:24])
    assert (width, height) == (1280, 640)
    # GitHub admite como máximo 1 MB para la vista previa social.
    assert len(data) <= 1_000_000

    svg = PREVIEW_SVG.read_text(encoding="utf-8")
    assert 'viewBox="0 0 1280 640"' in svg
    assert 'href="screenshots/03-escritorio-visualizador.png"' in svg
    # La captura de ejemplo va a color; el marco y la tipografía siguen en
    # blanco sobre negro con Pixel Operator de ReCore.
    assert "saturate" not in svg
    assert "kabuto-shot-mono" not in svg
    assert "Pixel Operator" in svg
    assert "Pixel Operator Mono" in svg
    assert "#000000" in svg and "#ffffff" in svg
    assert "#e94221" not in svg
    # El sello vectorial del kanji 兜 sigue siendo el mismo del logo.
    assert "M132.7 141.6V187.7" in svg


def test_readme_uses_social_preview_and_removes_the_old_link_card() -> None:
    assert not OLD_CARD.exists()
    spanish, english = (path.read_text(encoding="utf-8") for path in READMES)
    for text in (spanish, english):
        assert "github-card" not in text
        assert "docs/social-preview" in text

    # Ambos README reflejan el catálogo visual actual y las apariencias nuevas.
    for text in (spanish, english):
        for term in ("44", "29", "Nothing", "Waybar", "Tablero", "Breeze", "Kani"):
            assert term in text, term
