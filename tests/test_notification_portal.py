"""Contrato: install.sh enruta las notificaciones Flatpak al portal GTK.

En Plasma 6.7/SteamOS, plasmanotify.portal apunta a un backend D-Bus que no
existe; las notificaciones de apps Flatpak fallan con "The name is not
activatable". El instalador escribe una preferencia de usuario en
``$XDG_CONFIG_HOME/xdg-desktop-portal/portals.conf`` sin tocar ``/usr``.
"""

from __future__ import annotations

import subprocess
from pathlib import Path

import pytest

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
INSTALLER = REPOSITORY_ROOT / "install.sh"
KEY = "org.freedesktop.impl.portal.Notification"
KEY_LINE = f"{KEY}=gtk"


def make_portal_dir(tmp_path: Path, *, gtk: bool = True) -> Path:
    portal_dir = tmp_path / "portals"
    portal_dir.mkdir(exist_ok=True)
    if gtk:
        (portal_dir / "gtk.portal").write_text(
            "[portal]\nDBusName=org.freedesktop.impl.portal.desktop.gtk\n",
            encoding="utf-8",
        )
    return portal_dir


def run_functions(
    tmp_path: Path,
    calls: str,
    *,
    portal_dir: Path,
    config_home: Path | None = None,
) -> subprocess.CompletedProcess[str]:
    """Ejecuta funciones sueltas del instalador con HOME/XDG aislados."""
    source = INSTALLER.read_text(encoding="utf-8")
    functions = source[: source.index('\nCOMMAND="instalar"')]
    script = tmp_path / "funciones.sh"
    script.write_text(f"{functions}\n{calls}\n", encoding="utf-8")
    for name, target in (
        ("distro-detect.sh", REPOSITORY_ROOT / "distro-detect.sh"),
        ("packaging", REPOSITORY_ROOT / "packaging"),
    ):
        link = tmp_path / name
        if not link.exists():
            link.symlink_to(target)
    home = tmp_path / "home"
    home.mkdir(exist_ok=True)
    env = {
        "HOME": str(home),
        "PATH": "/usr/bin:/bin",
        "XDG_CONFIG_HOME": str(config_home or (home / ".config")),
        "XDG_CACHE_HOME": str(tmp_path / "cache"),
        "XDG_DATA_HOME": str(tmp_path / "data"),
        "XDG_RUNTIME_DIR": str(tmp_path / "runtime"),
        "KABUTO_COMPOSITOR": "kde",
        "KABUTO_PORTAL_DIR": str(portal_dir),
        "NO_COLOR": "1",
    }
    return subprocess.run(  # noqa: S603
        ["bash", str(script)],  # noqa: S607
        env=env,
        capture_output=True,
        text=True,
        check=False,
        timeout=30,
    )


def portal_conf(tmp_path: Path, config_home: Path | None = None) -> Path:
    base = config_home or (tmp_path / "home" / ".config")
    return base / "xdg-desktop-portal" / "portals.conf"


def test_creates_portals_conf_with_preferred_gtk(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    conf = portal_conf(tmp_path)
    assert conf.is_file()
    assert conf.read_text(encoding="utf-8") == f"[preferred]\n{KEY_LINE}\n"
    combined = result.stdout + result.stderr
    assert "GTK" in combined
    assert "Reinicia la sesión" in result.stdout


def test_is_idempotent_and_does_not_duplicate_the_key(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)

    first = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)
    assert first.returncode == 0, first.stderr
    conf = portal_conf(tmp_path)
    before = conf.read_text(encoding="utf-8")

    second = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert second.returncode == 0, second.stderr
    assert conf.read_text(encoding="utf-8") == before
    assert before.splitlines().count(KEY_LINE) == 1
    assert "ya está enrutado a GTK" in second.stdout


def test_preserves_comments_other_keys_and_sections(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    original = (
        "# comentario de usuario\n"
        "[preferred]\n"
        "org.freedesktop.impl.portal.Access=gtk\n"
        "# otra nota\n"
        "org.freedesktop.impl.portal.FileChooser=kde\n"
        "\n"
        "[UseIn]\n"
        "org.freedesktop.impl.portal.Notification=plasmanotify\n"
    )
    conf.write_text(original, encoding="utf-8")

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == (
        "# comentario de usuario\n"
        "[preferred]\n"
        "org.freedesktop.impl.portal.Access=gtk\n"
        "# otra nota\n"
        "org.freedesktop.impl.portal.FileChooser=kde\n"
        f"{KEY_LINE}\n"
        "\n"
        "[UseIn]\n"
        "org.freedesktop.impl.portal.Notification=plasmanotify\n"
    )


def test_adds_preferred_section_when_missing_and_file_lacks_final_newline(
    tmp_path: Path,
) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    conf.write_text(
        "# solo comentario\n"
        "[UseIn]\n"
        "org.freedesktop.impl.portal.Notification=kde",
        encoding="utf-8",
    )

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == (
        "# solo comentario\n"
        "[UseIn]\n"
        "org.freedesktop.impl.portal.Notification=kde\n"
        "\n"
        "[preferred]\n"
        f"{KEY_LINE}\n"
    )


def test_does_not_write_when_gtk_portal_is_missing(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path, gtk=False)

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert not portal_conf(tmp_path).exists()
    combined = result.stdout + result.stderr
    assert "AVISO" in combined
    assert "GTK" in combined


def test_leaves_existing_conf_untouched_when_gtk_portal_is_missing(
    tmp_path: Path,
) -> None:
    portal_dir = make_portal_dir(tmp_path, gtk=False)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    original = "[preferred]\norg.freedesktop.impl.portal.Access=gtk\n"
    conf.write_text(original, encoding="utf-8")

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == original


def test_respects_xdg_config_home(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)
    custom_config = tmp_path / "xdg-config"

    result = run_functions(
        tmp_path,
        "install_notification_portal",
        portal_dir=portal_dir,
        config_home=custom_config,
    )

    assert result.returncode == 0, result.stderr
    conf = portal_conf(tmp_path, custom_config)
    assert conf.is_file()
    assert conf.read_text(encoding="utf-8") == f"[preferred]\n{KEY_LINE}\n"
    assert not portal_conf(tmp_path).exists()


@pytest.mark.parametrize("existing", [KEY_LINE, f"{KEY} = gtk"])
def test_existing_gtk_preference_is_left_untouched(
    tmp_path: Path, existing: str
) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    original = f"# usuario\n[preferred]\n{existing}\n"
    conf.write_text(original, encoding="utf-8")

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == original


@pytest.mark.parametrize(
    "broken",
    ["plasmanotify", "org.freedesktop.impl.portal.desktop.plasmanotify"],
)
def test_replaces_broken_plasmanotify_preference(tmp_path: Path, broken: str) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    conf.write_text(
        "# usuario\n"
        "[preferred]\n"
        "org.freedesktop.impl.portal.Access=gtk\n"
        f"{KEY}={broken}\n"
        "\n"
        "[UseIn]\n"
        "foo=bar\n",
        encoding="utf-8",
    )

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    text = conf.read_text(encoding="utf-8")
    assert text == (
        "# usuario\n"
        "[preferred]\n"
        "org.freedesktop.impl.portal.Access=gtk\n"
        f"{KEY_LINE}\n"
        "\n"
        "[UseIn]\n"
        "foo=bar\n"
    )
    assert text.splitlines().count(KEY_LINE) == 1


def test_respects_an_existing_custom_preference(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    original = f"[preferred]\n{KEY}=gnome\n"
    conf.write_text(original, encoding="utf-8")

    result = run_functions(tmp_path, "install_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == original
    assert "se respeta tu preferencia" in result.stderr


def test_uninstall_removes_file_and_directory_when_we_created_them(
    tmp_path: Path,
) -> None:
    portal_dir = make_portal_dir(tmp_path)
    assert (
        run_functions(
            tmp_path, "install_notification_portal", portal_dir=portal_dir
        ).returncode
        == 0
    )
    conf = portal_conf(tmp_path)
    assert conf.is_file()

    result = run_functions(tmp_path, "remove_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert not conf.exists()
    assert not conf.parent.exists()


def test_uninstall_removes_only_gtk_key_and_keeps_rest(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    conf.write_text(
        "# comentario\n"
        "[preferred]\n"
        f"{KEY_LINE}\n"
        "org.freedesktop.impl.portal.Access=gtk\n"
        "\n"
        "[UseIn]\n"
        "foo=bar\n",
        encoding="utf-8",
    )

    result = run_functions(tmp_path, "remove_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.is_file()
    assert conf.read_text(encoding="utf-8") == (
        "# comentario\n"
        "[preferred]\n"
        "org.freedesktop.impl.portal.Access=gtk\n"
        "\n"
        "[UseIn]\n"
        "foo=bar\n"
    )


def test_uninstall_drops_empty_preferred_section_but_keeps_other_sections(
    tmp_path: Path,
) -> None:
    portal_dir = make_portal_dir(tmp_path)
    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    conf.write_text(
        f"[preferred]\n{KEY_LINE}\n[UseIn]\nfoo=bar\n",
        encoding="utf-8",
    )

    result = run_functions(tmp_path, "remove_notification_portal", portal_dir=portal_dir)

    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == "[UseIn]\nfoo=bar\n"


def test_uninstall_respects_a_custom_value_and_missing_file(tmp_path: Path) -> None:
    portal_dir = make_portal_dir(tmp_path)

    missing = run_functions(tmp_path, "remove_notification_portal", portal_dir=portal_dir)
    assert missing.returncode == 0, missing.stderr

    conf = portal_conf(tmp_path)
    conf.parent.mkdir(parents=True)
    original = f"[preferred]\n{KEY}=gnome\n"
    conf.write_text(original, encoding="utf-8")

    result = run_functions(tmp_path, "remove_notification_portal", portal_dir=portal_dir)
    assert result.returncode == 0, result.stderr
    assert conf.read_text(encoding="utf-8") == original


def test_installer_wires_portal_setup_before_the_service() -> None:
    contents = INSTALLER.read_text(encoding="utf-8")

    assert "install_notification_portal() {" in contents
    assert "remove_notification_portal() {" in contents
    assert "KABUTO_PORTAL_DIR" in contents
    assert "/usr/share/xdg-desktop-portal/portals" in contents
    assert "xdg-desktop-portal/portals.conf" in contents
    assert KEY in contents
    install_case = contents[
        contents.index("    instalar)") : contents.index("    desinstalar)")
    ]
    assert "install_notification_portal\n" in install_case
    assert install_case.index("install_notification_portal") < install_case.index(
        "install_shell_service"
    )
    assert 'NOTIFICATION_PORTAL_CONFIGURED:-0' in install_case
    assert "Reinicia la sesión" in install_case
    uninstall_function = contents[
        contents.index("uninstall() {") : contents.index('COMMAND="instalar"')
    ]
    assert "remove_notification_portal\n" in uninstall_function
