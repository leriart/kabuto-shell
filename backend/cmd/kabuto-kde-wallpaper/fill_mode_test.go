package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestNormalizeFillModeAny(t *testing.T) {
	cases := []struct {
		value any
		want  int
	}{
		{"crop", 2},
		{"fit", 1},
		{"stretch", 0},
		{"tile", 3},
		{"pad", 4},
		{"Cover", 2},
		{"preserveaspectfit", 1},
		{"3", 3},
		{float64(1), 1},
		{float64(9), 2},
		{"raro", 2},
		{nil, 2},
	}
	for _, tc := range cases {
		if got := normalizeFillModeAny(tc.value, defaultFillMode); got != tc.want {
			t.Fatalf("normalizeFillModeAny(%#v) = %d, quiero %d", tc.value, got, tc.want)
		}
	}
}

func TestFillModeReadsConfigAndFlag(t *testing.T) {
	dir := t.TempDir()
	home := filepath.Join(dir, "home")
	configDir := filepath.Join(home, ".config", "kabuto")
	if err := os.MkdirAll(configDir, 0o755); err != nil {
		t.Fatal(err)
	}
	image := filepath.Join(dir, "fondo.png")
	if err := os.WriteFile(image, []byte("png"), 0o644); err != nil {
		t.Fatal(err)
	}
	config := `{"enabled":true,"current":"` + image + `","fillMode":"fit"}`
	if err := os.WriteFile(filepath.Join(configDir, "wallpaper.json"), []byte(config), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(home, ".config"))
	t.Setenv("XDG_CURRENT_DESKTOP", "KDE")
	t.Setenv("KABUTO_NO_KDE_WALLPAPER", "")

	req, code := resolveRequest(options{})
	if req == nil || code != 0 {
		t.Fatalf("resolveRequest sin flags = (%v, %d)", req, code)
	}
	if req.fillMode != 1 {
		t.Fatalf("fillMode del config = %d, quiero 1", req.fillMode)
	}

	flag, err := parseArgs([]string{"--fill-mode", "pad"})
	if err != nil {
		t.Fatal(err)
	}
	if !flag.fillModeSet {
		t.Fatal("--fill-mode debe marcar fillModeSet")
	}
	req, code = resolveRequest(flag)
	if req == nil || code != 0 {
		t.Fatalf("resolveRequest con flag = (%v, %d)", req, code)
	}
	if req.fillMode != 4 {
		t.Fatalf("fillMode del flag = %d, quiero 4", req.fillMode)
	}
}
