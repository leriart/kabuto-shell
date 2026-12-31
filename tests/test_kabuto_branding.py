"""Marca kabuto-* en el puente de escritorios y su caché."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]


def test_bridge_uses_kabuto_brand_and_cache_directory() -> None:
    daemon = REPOSITORY_ROOT / "backend" / "cmd" / "kabuto-desktops-daemon"
    bridge = (
        REPOSITORY_ROOT
        / "integration"
        / "kwin"
        / "kabutodesktops"
        / "contents"
        / "code"
        / "main.js"
    )
    bootstrap = (
        REPOSITORY_ROOT / "integration" / "bin" / "kabuto-desktops-bootstrap.sh"
    )
    autostart = (
        REPOSITORY_ROOT
        / "integration"
        / "autostart"
        / "kabuto-desktops-bridge.desktop.in"
    )

    assert (daemon / "main.go").is_file()
    assert bridge.is_file()
    assert bootstrap.is_file()
    assert autostart.is_file()

    assert "org.kabuto.Desktops" in bridge.read_text(encoding="utf-8")
    daemon_source = (daemon / "main.go").read_text(encoding="utf-8")
    assert "org.kabuto.Desktops" in daemon_source
    assert '"kabuto"' in daemon_source and '"desktops.json"' in daemon_source
    bootstrap_source = bootstrap.read_text(encoding="utf-8")
    assert "kabuto-desktops-daemon" in bootstrap_source
    assert "kabutodesktops" in bootstrap_source
    assert "kabuto-desktops-bootstrap.sh" in autostart.read_text(encoding="utf-8")
    workspaces = (
        REPOSITORY_ROOT / "modules" / "bar" / "WorkspacesService.qml"
    ).read_text(encoding="utf-8")
    assert '"/kabuto/desktops.json"' in workspaces
    system_go = (
        REPOSITORY_ROOT / "backend" / "cmd" / "kabuto" / "system.go"
    ).read_text(encoding="utf-8")
    assert "kabuto-desktops-daemon" in system_go
    assert "kabutodesktops" in system_go
