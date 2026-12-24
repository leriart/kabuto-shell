"""El motor de fondos necesita el módulo QML QtMultimedia instalado."""

from __future__ import annotations

import sys
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPOSITORY_ROOT / "packaging"))
import deps  # noqa: E402


def test_qtmultimedia_is_a_declared_required_dependency() -> None:
    assert "qml6-module-qtmultimedia" in deps.REQUIRED_PACKAGES
    assert "qml6-module-qtmultimedia" in deps.PACKAGE_MAP
    package_map = deps.PACKAGE_MAP["qml6-module-qtmultimedia"]
    assert package_map["debian"] == "qml6-module-qtmultimedia"
    assert package_map["arch"] == "qt6-multimedia"
    assert package_map["fedora"] == "qt6-qtmultimedia"

    installer = (REPOSITORY_ROOT / "packaging" / "install-deps.sh").read_text(
        encoding="utf-8"
    )
    assert "qml6-module-qtmultimedia" in installer
    assert "_qml_top_ok Multimedia" in installer
    for package in package_map.values():
        if package is not None:
            assert package in installer
