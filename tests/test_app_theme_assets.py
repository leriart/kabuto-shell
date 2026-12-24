import re

from tests.test_caparazon_wm import REPOSITORY_ROOT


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
        "caparazon-app-gtk3.toml",
        "caparazon-app-gtk4.toml",
        "caparazon-app-qt5ct.toml",
        "caparazon-app-qt6ct.toml",
        "caparazon-app-kvantum-config.toml",
        "caparazon-app-kvantum-svg.toml",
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
        "caparazon-app-gtk3": "~/.config/gtk-3.0/colors.css",
        "caparazon-app-gtk4": "~/.config/gtk-4.0/colors.css",
        "caparazon-app-qt5ct": "~/.config/qt5ct/colors/matugen.conf",
        "caparazon-app-qt6ct": "~/.config/qt6ct/colors/matugen.conf",
        "caparazon-app-kvantum-config": (
            "~/.config/Kvantum/matugen/matugen.kvconfig"
        ),
        "caparazon-app-kvantum-svg": "~/.config/Kvantum/matugen/matugen.svg",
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
    text = (REPOSITORY_ROOT / "README.md").read_text(encoding="utf-8")
    lowered = text.lower()
    # Kabuto Shell es sólo para KDE Plasma 6: sin integración ni dotfiles de niri.
    assert "kde plasma 6" in lowered
    assert "niri" not in lowered
    credits_at = text.index("## Licencia y créditos")
    body = text[:credits_at]
    credits = text[credits_at:]
    # Las referencias a otros proyectos viven únicamente en créditos.
    for project in (
        "Ambxst", "Ryoku", "Ax-Less", "NothingLess", "Matugen",
        "Quickshell", "Colloid", "Caparazón Shell", "accent-theme",
    ):
        assert project not in body, f"{project} no debe aparecer fuera de créditos"
        assert project in credits, f"falta {project} en créditos"
    # Inglés coherente con la misma separación.
    english = (REPOSITORY_ROOT / "README.en.md").read_text(encoding="utf-8")
    assert "niri" not in english.lower()
    en_body, en_credits = english.split("## License and credits", 1)
    for project in ("Ambxst", "Ryoku", "Quickshell", "Colloid", "Caparazón Shell"):
        assert project not in en_body
        assert project in en_credits


def test_readme_documents_cli_contract() -> None:
    text = (REPOSITORY_ROOT / "README.md").read_text(encoding="utf-8")
    assert "kabuto status" in text
    assert "kabuto wallpaper set" in text
    assert "caparazon-wm windows" in text


def test_readme_documents_the_kde_theme_sync() -> None:
    text = (REPOSITORY_ROOT / "README.md").read_text(encoding="utf-8")
    assert "tema global de KDE" in text
    assert "paleta" in text
    assert "splash" in text
