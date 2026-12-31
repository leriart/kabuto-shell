package main

import (
	"os"
	"path/filepath"
	"reflect"
	"testing"
)

func writeTestFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatalf("mkdir %s: %v", path, err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatalf("write %s: %v", path, err)
	}
}

func TestResolveActivePaletteFollowsCandidateOrder(t *testing.T) {
	cases := []struct {
		name        string
		style       string
		source      string
		files       map[string]string
		wantFile    string
		wantPrimary string
	}{
		{
			name:   "oled wallpaper usa primero la paleta de fondo del estilo",
			style:  "oled",
			source: "wallpaper",
			files: map[string]string{
				"colors-wallpaper-oled.json":     `{"primary":"#d0bcff"}`,
				"colors-oled.json":               `{"primary":"#6750a4"}`,
				"colors-wallpaper-material.json": `{"primary":"#f2b8b5"}`,
				"colors.json":                    `{"primary":"#7d5260"}`,
			},
			wantFile:    "colors-wallpaper-oled.json",
			wantPrimary: "#d0bcff",
		},
		{
			name:   "oled wallpaper cae a colors-oled antes que a material",
			style:  "oled",
			source: "wallpaper",
			files: map[string]string{
				"colors-oled.json":               `{"primary":"#6750a4"}`,
				"colors-wallpaper-material.json": `{"primary":"#f2b8b5"}`,
				"colors.json":                    `{"primary":"#7d5260"}`,
			},
			wantFile:    "colors-oled.json",
			wantPrimary: "#6750a4",
		},
		{
			name:   "oled wallpaper cae a wallpaper-material antes que colors.json",
			style:  "oled",
			source: "wallpaper",
			files: map[string]string{
				"colors-wallpaper-material.json": `{"primary":"#f2b8b5"}`,
				"colors.json":                    `{"primary":"#7d5260"}`,
			},
			wantFile:    "colors-wallpaper-material.json",
			wantPrimary: "#f2b8b5",
		},
		{
			name:   "oled wallpaper cae a colors.json",
			style:  "oled",
			source: "wallpaper",
			files: map[string]string{
				"colors.json": `{"primary":"#7d5260"}`,
			},
			wantFile:    "colors.json",
			wantPrimary: "#7d5260",
		},
		{
			name:   "material wallpaper no duplica y prefiere wallpaper-material",
			style:  "material",
			source: "wallpaper",
			files: map[string]string{
				"colors-wallpaper-material.json": `{"primary":"#f2b8b5"}`,
				"colors.json":                    `{"primary":"#7d5260"}`,
			},
			wantFile:    "colors-wallpaper-material.json",
			wantPrimary: "#f2b8b5",
		},
		{
			name:   "accent oled usa colors-oled",
			style:  "oled",
			source: "accent",
			files: map[string]string{
				"colors-oled.json":               `{"primary":"#6750a4"}`,
				"colors-wallpaper-material.json": `{"primary":"#f2b8b5"}`,
				"colors.json":                    `{"primary":"#7d5260"}`,
			},
			wantFile:    "colors-oled.json",
			wantPrimary: "#6750a4",
		},
		{
			name:   "un candidato inválido se omite",
			style:  "oled",
			source: "wallpaper",
			files: map[string]string{
				"colors-wallpaper-oled.json": "no-json",
				"colors-oled.json":           `{"primary":"#6750a4"}`,
			},
			wantFile:    "colors-oled.json",
			wantPrimary: "#6750a4",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			root := t.TempDir()
			env := map[string]string{
				"HOME":            filepath.Join(root, "home"),
				"XDG_CONFIG_HOME": filepath.Join(root, "config"),
				"XDG_CACHE_HOME":  filepath.Join(root, "cache"),
			}
			writeTestFile(t, filepath.Join(env["XDG_CONFIG_HOME"], "kabuto", "style.json"),
				`{"style":"`+tc.style+`","paletteSource":"`+tc.source+`"}`)
			cacheDir := filepath.Join(env["XDG_CACHE_HOME"], "kabuto")
			for name, content := range tc.files {
				writeTestFile(t, filepath.Join(cacheDir, name), content)
			}
			palette, path, err := resolveActivePalette(env, "", "", "", "kabuto")
			if err != nil {
				t.Fatalf("resolveActivePalette: %v", err)
			}
			wantPath := filepath.Join(cacheDir, tc.wantFile)
			if path != wantPath {
				t.Fatalf("paleta = %s, quiero %s", path, wantPath)
			}
			if palette["primary"] != tc.wantPrimary {
				t.Fatalf("primary = %s, quiero %s", palette["primary"], tc.wantPrimary)
			}
		})
	}
}

func TestResolveActivePaletteDoesNotReadHomeWhenXDGIsSet(t *testing.T) {
	root := t.TempDir()
	home := filepath.Join(root, "home")
	configHome := filepath.Join(root, "config")
	cacheHome := filepath.Join(root, "cache")
	env := map[string]string{
		"HOME":            home,
		"XDG_CONFIG_HOME": configHome,
		"XDG_CACHE_HOME":  cacheHome,
	}
	// style.json y paletas en ~/.config y ~/.cache del HOME no deben leerse
	// cuando XDG_CONFIG_HOME/XDG_CACHE_HOME están definidos.
	writeTestFile(t, filepath.Join(home, ".config", "kabuto", "style.json"),
		`{"style":"oled","paletteSource":"wallpaper"}`)
	writeTestFile(t, filepath.Join(home, ".cache", "kabuto", "colors-wallpaper-oled.json"),
		`{"primary":"#ccc2dc"}`)
	palette, path, err := resolveActivePalette(env, "", "", "", "kabuto")
	if err != nil {
		t.Fatalf("resolveActivePalette: %v", err)
	}
	if path != "" {
		t.Fatalf("se leyó una paleta del HOME del host: %s", path)
	}
	if palette["primary"] != baseDark["primary"] {
		t.Fatalf("primary = %s, quiero el fallback %s", palette["primary"], baseDark["primary"])
	}
}

func TestEnvCacheHomesRespectsXDGCacheHome(t *testing.T) {
	got := envCacheHomes(map[string]string{
		"HOME":           "/home/persona",
		"XDG_CACHE_HOME": "/xdg/cache",
	})
	if !reflect.DeepEqual(got, []string{"/xdg/cache"}) {
		t.Fatalf("envCacheHomes con XDG = %v", got)
	}
	got = envCacheHomes(map[string]string{"HOME": "/home/persona"})
	if !reflect.DeepEqual(got, []string{"/home/persona/.cache"}) {
		t.Fatalf("envCacheHomes sin XDG = %v", got)
	}
}
