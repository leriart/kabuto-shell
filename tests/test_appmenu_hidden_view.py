"""Vista persistente, acceso táctil a apps ocultas y galería → panel Fondos."""

from __future__ import annotations

from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
APP_MENU = REPOSITORY_ROOT / "modules" / "appmenu" / "AppMenu.qml"
BAR = REPOSITORY_ROOT / "modules" / "bar" / "Bar.qml"


def test_the_apps_view_persists_between_openings() -> None:
    contents = APP_MENU.read_text(encoding="utf-8")

    assert "property string appsView: \"grid\"" in contents
    assert '{\\"launches\\":[],\\"appsView\\":\\"grid\\"}' in contents
    assert "property string appsView: \"grid\"" in contents
    assert "function setAppsView(value)" in contents
    assert "usageAdapter.appsView = next;" in contents
    assert "usageFile.writeAdapter();" in contents
    assert "root.appsView = usageAdapter.appsView === \"list\" ? \"list\" : \"grid\";" in contents
    assert 'root.setAppsView(root.appsView === "grid" ? "list" : "grid");' in contents


def test_hidden_apps_have_a_visible_touch_toggle() -> None:
    contents = APP_MENU.read_text(encoding="utf-8")

    assert "id: hiddenToggle" in contents
    assert "root.hiddenApps.length > 0" in contents
    assert "height: 36" in contents
    assert 'name: root.showHidden ? "eye-off" : "eye"' in contents
    assert '? "Ocultar"' in contents
    assert 'root.hiddenApps.length + " ocultas"' in contents
    assert "onClicked: root.toggleHidden()" in contents


def test_wallpaper_gallery_requests_the_fondos_category() -> None:
    menu = APP_MENU.read_text(encoding="utf-8")
    bar = BAR.read_text(encoding="utf-8")

    assert "signal wallpaperSettingsRequested()" in menu
    assert "onSettingsRequested: root.wallpaperSettingsRequested()" in menu
    assert 'onWallpaperSettingsRequested: bar.openSecondMenu("fondos")' in bar
    open_second = bar[
        bar.index("function openSecondMenu(category)"):
        bar.index("function openPowerMenu()")
    ]
    assert "if (appMenuState && appMenuState.opened)" in open_second
    assert "appMenuState.close();" in open_second
