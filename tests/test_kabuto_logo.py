"""Contrato del logo de Kabuto Shell: sello de tinta con el kanji 兜 blanco."""

from __future__ import annotations

import shutil
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
LOGO = REPOSITORY_ROOT / "assets" / "kabuto-logo.svg"
SVG_NS = "{http://www.w3.org/2000/svg}"


def _parse_logo() -> ET.Element:
    return ET.fromstring(LOGO.read_text(encoding="utf-8"))


def test_kabuto_logo_is_valid_svg_with_expected_viewbox() -> None:
    root = _parse_logo()

    assert root.tag == f"{SVG_NS}svg"
    assert root.attrib.get("viewBox") == "0 0 256 256"
    assert root.attrib.get("width") == "256"
    assert root.attrib.get("height") == "256"


def test_kabuto_logo_has_spanish_title_and_desc_with_kanji() -> None:
    root = _parse_logo()

    title = root.find(f"{SVG_NS}title")
    desc = root.find(f"{SVG_NS}desc")
    assert title is not None and title.text
    assert desc is not None and desc.text
    assert "Kabuto Shell" in title.text
    assert "兜" in desc.text
    assert "kabuto" in desc.text.lower()
    assert "casco samurái" in desc.text.lower()


def test_kabuto_logo_is_white_vector_kanji_on_dark_seal() -> None:
    raw = LOGO.read_text(encoding="utf-8")
    root = _parse_logo()

    # Sin fuentes exteriores ni imágenes: el kanji va como path vectorial.
    assert root.find(f"{SVG_NS}text") is None
    assert root.find(f"{SVG_NS}image") is None
    assert root.find(f"{SVG_NS}script") is None

    paths = root.findall(f".//{SVG_NS}path")
    white_paths = [
        path
        for path in paths
        if path.attrib.get("fill", "").lower() == "#ffffff"
        and len(path.attrib.get("d", "")) > 100
    ]
    assert white_paths, "falta el path blanco #ffffff del kanji 兜"

    rects = root.findall(f".//{SVG_NS}rect")
    dark_rects = [
        rect for rect in rects if rect.attrib.get("fill", "").lower() == "#111318"
    ]
    assert dark_rects, "falta la placa/sello oscuro integrado"
    assert "#ffffff" in raw.lower()
    assert "兜" in raw


def test_kabuto_logo_renders_to_png(tmp_path: Path) -> None:
    rsvg = shutil.which("rsvg-convert")
    if rsvg is None:
        import pytest

        pytest.skip("rsvg-convert no está disponible en este entorno")

    output = tmp_path / "kabuto-logo.png"
    result = subprocess.run(  # noqa: S603
        [rsvg, "-w", "256", "-h", "256", str(LOGO), "-o", str(output)],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    data = output.read_bytes()
    assert data.startswith(b"\x89PNG\r\n\x1a\n")
    assert output.stat().st_size > 1000
