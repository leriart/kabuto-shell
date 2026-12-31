import re

from tests.test_kabuto_wm import REPOSITORY_ROOT


def test_app_theme_template_and_descriptor_files_exist() -> None:
    root = REPOSITORY_ROOT / "integration" / "theme" / "app-theme"
    for name in (
        "gtk3-colors.css.tmpl",
        "gtk4-colors.css.tmpl",
        "qt5ct-colors.conf.tmpl",
        "qt6ct-colors.conf.tmpl",
        "kvantum.kvconfig.tmpl",
        "kvantum.svg.tmpl",
    ):
        assert (root / "templates" / name).is_file()
    for name in (
        "kabuto-app-gtk3.toml",
        "kabuto-app-gtk4.toml",
        "kabuto-app-qt5ct.toml",
        "kabuto-app-qt6ct.toml",
        "kabuto-app-kvantum-config.toml",
        "kabuto-app-kvantum-svg.toml",
    ):
        assert (root / "templates.d" / name).is_file()


def test_app_theme_descriptors_match_expected_outputs() -> None:
    descriptors = (
        REPOSITORY_ROOT / "integration" / "theme" / "app-theme" / "templates.d"
    ).glob("*.toml")
    parsed: dict[str, str] = {}
    for path in descriptors:
        values: dict[str, str] = {}
        for line in path.read_text(encoding="utf-8").splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                values[key.strip()] = value.strip()
        parsed[values["name"].strip(' "')] = values["output_path"].strip(' "')
    assert parsed == {
        "kabuto-app-gtk3": "~/.config/gtk-3.0/colors.css",
        "kabuto-app-gtk4": "~/.config/gtk-4.0/colors.css",
        "kabuto-app-qt5ct": "~/.config/qt5ct/colors/matugen.conf",
        "kabuto-app-qt6ct": "~/.config/qt6ct/colors/matugen.conf",
        "kabuto-app-kvantum-config": (
            "~/.config/Kvantum/matugen/matugen.kvconfig"
        ),
        "kabuto-app-kvantum-svg": "~/.config/Kvantum/matugen/matugen.svg",
    }


def test_app_theme_templates_use_placeholders() -> None:
    root = REPOSITORY_ROOT / "integration" / "theme" / "app-theme" / "templates"
    for template in root.glob("*.tmpl"):
        text = template.read_text(encoding="utf-8")
        assert re.search(r"\{\{colors\.[a-z_]+\.dark\.hex\}\}", text)
        assert re.search(r"#[0-9a-fA-F]{6}", text) is None


def test_kvantum_tooltip_uses_surface_contrasting_with_its_text() -> None:
    """El tooltip de Kvantum no debe salir con acento claro y texto claro."""
    svg = (
        REPOSITORY_ROOT
        / "integration"
        / "theme"
        / "app-theme"
        / "templates"
        / "kvantum.svg.tmpl"
    ).read_text(encoding="utf-8")
    cfg = (
        REPOSITORY_ROOT
        / "integration"
        / "theme"
        / "app-theme"
        / "templates"
        / "kvantum.kvconfig.tmpl"
    ).read_text(encoding="utf-8")
    tooltip = svg.split('id="tooltip-normal"', 1)[1].split(
        'id="tooltip-shadow-top"', 1
    )[0]
    assert "{{colors.surface_container_high.dark.hex}}" in tooltip
    assert "{{colors.tertiary" not in tooltip
    assert "tooltip.text.color={{colors.on_surface.dark.hex}}" in cfg


def test_readme_is_kde_only_and_keeps_project_credits_at_the_bottom() -> None:
    english = (REPOSITORY_ROOT / "README.md").read_text(encoding="utf-8")
    spanish = (REPOSITORY_ROOT / "README.es.md").read_text(encoding="utf-8")
    # Kabuto Shell is KDE Plasma 6 only: no other compositor integration.
    for text in (english, spanish):
        assert "kde plasma 6" in text.lower()
        assert "niri" not in text.lower()
    en_body, en_credits = english.split("## License and credits", 1)
    es_body, es_credits = spanish.split("## Licencia y créditos", 1)
    projects = (
        "Ambxst", "Ryoku", "Quickshell", "Colloid", "Caparazón Shell",
        "accent-theme",
    )
    for project in projects:
        assert project not in en_body, f"{project} must stay in credits"
        assert project in en_credits, f"{project} missing from English credits"
        assert project not in es_body, f"{project} no debe aparecer fuera de créditos"
        assert project in es_credits, f"falta {project} en créditos"
    for removed in ("Ax-Less", "NothingLess", "Matugen"):
        assert removed not in en_credits
        assert removed not in es_credits


def test_readme_documents_cli_contract() -> None:
    for name in ("README.md", "README.es.md"):
        text = (REPOSITORY_ROOT / name).read_text(encoding="utf-8")
        assert "kabuto status" in text
        assert "kabuto wallpaper set" in text
        assert "kabuto-wm windows" in text


def test_readme_documents_the_kde_theme_sync() -> None:
    english = (REPOSITORY_ROOT / "README.md").read_text(encoding="utf-8").lower()
    assert "kde global theme" in english
    assert "palette" in english
    assert "splash" in english
    spanish = (REPOSITORY_ROOT / "README.es.md").read_text(encoding="utf-8")
    assert "tema global de KDE" in spanish
    assert "paleta" in spanish
    assert "splash" in spanish


def test_readme_documents_the_curl_installer() -> None:
    for name in ("README.md", "README.es.md"):
        text = (REPOSITORY_ROOT / name).read_text(encoding="utf-8")
        assert "raw.githubusercontent.com/leriart/kabuto-shell/main/install-curl.sh" in text
        assert "curl -fsSL" in text
        for family in (
            "Debian", "Ubuntu", "Arch", "Fedora", "openSUSE", "Gentoo",
            "Void", "Alpine", "SteamOS", "Bazzite", "NixOS",
        ):
            assert family in text, (name, family)
