package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestInstalledIconAndCursorThemesFollowSymlinkedDirs(t *testing.T) {
	root := t.TempDir()
	home := filepath.Join(root, "home")
	dataHome := filepath.Join(root, "data")
	dataDirs := filepath.Join(root, "xdg-data")
	for _, path := range []string{home, dataHome, dataDirs} {
		if err := os.MkdirAll(path, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	t.Setenv("HOME", home)
	t.Setenv("XDG_DATA_HOME", dataHome)
	t.Setenv("XDG_DATA_DIRS", dataDirs)

	realIcon := filepath.Join(root, "store", "Papirus-Dark")
	if err := os.MkdirAll(realIcon, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(realIcon, "index.theme"), []byte("[Icon Theme]\nName=Papirus Dark\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	iconLink := filepath.Join(dataHome, "icons", "Papirus-Dark")
	if err := os.MkdirAll(filepath.Dir(iconLink), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(realIcon, iconLink); err != nil {
		t.Fatal(err)
	}

	realCursor := filepath.Join(root, "store", "breeze_cursors")
	if err := os.MkdirAll(filepath.Join(realCursor, "cursors"), 0o755); err != nil {
		t.Fatal(err)
	}
	cursorLink := filepath.Join(dataHome, "icons", "breeze_cursors")
	if err := os.Symlink(realCursor, cursorLink); err != nil {
		t.Fatal(err)
	}

	if !contains(installedIconThemes(), "Papirus-Dark") {
		t.Fatalf("icon themes = %v, falta Papirus-Dark enlazado", installedIconThemes())
	}
	if !contains(installedCursorThemes(), "breeze_cursors") {
		t.Fatalf("cursor themes = %v, falta breeze_cursors enlazado", installedCursorThemes())
	}
}

func TestFindVirtualKeyboardDesktopHonoursXDGDataDirs(t *testing.T) {
	root := t.TempDir()
	home := filepath.Join(root, "home")
	dataHome := filepath.Join(root, "data")
	dataDirs := filepath.Join(root, "xdg-data")
	for _, path := range []string{home, dataHome, dataDirs} {
		if err := os.MkdirAll(path, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	t.Setenv("HOME", home)
	t.Setenv("XDG_DATA_HOME", dataHome)
	t.Setenv("XDG_DATA_DIRS", dataDirs)
	apps := filepath.Join(dataDirs, "applications")
	if err := os.MkdirAll(apps, 0o755); err != nil {
		t.Fatal(err)
	}
	desktop := filepath.Join(apps, "org.kde.plasma.keyboard.desktop")
	if err := os.WriteFile(desktop, []byte("[Desktop Entry]\nName=Plasma Keyboard\nX-KDE-Wayland-VirtualKeyboard=true\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	got := findVirtualKeyboardDesktop()
	if filepath.Clean(got) != filepath.Clean(desktop) {
		t.Fatalf("findVirtualKeyboardDesktop = %q, quiero %q", got, desktop)
	}
}
