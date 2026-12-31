package wallpaper

import (
	"encoding/json"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
	"time"
)

var testHexPattern = regexp.MustCompile(`^#[0-9a-f]{6}$`)

func assertValidSwatches(t *testing.T, swatches []string) {
	t.Helper()
	if len(swatches) != 6 {
		t.Fatalf("se esperaban 6 swatches, llegaron %d: %v", len(swatches), swatches)
	}
	seen := map[string]bool{}
	for _, swatch := range swatches {
		if !testHexPattern.MatchString(swatch) {
			t.Fatalf("swatch inválido: %q", swatch)
		}
		if seen[swatch] {
			t.Fatalf("swatch repetido: %q (%v)", swatch, swatches)
		}
		seen[swatch] = true
	}
}

func TestSwatchesFromPaletteAreSixValidHexAndStable(t *testing.T) {
	palette := Palette{
		Primary:   "#d0bcff",
		Secondary: "#ccc2dc",
		Tertiary:  "#efb8c8",
	}
	first := swatchesFromPalette(palette)
	second := swatchesFromPalette(palette)
	assertValidSwatches(t, first)
	if strings.Join(first, ",") != strings.Join(second, ",") {
		t.Fatalf("swatches no deterministas: %v vs %v", first, second)
	}
	if first[0] != palette.Primary || first[2] != palette.Secondary || first[4] != palette.Tertiary {
		t.Fatalf("orden de acentos inesperado: %v", first)
	}
}

func TestSwatchesFromMatugenUsesContainerRoles(t *testing.T) {
	colors := map[string]any{
		"primary":             map[string]any{"dark": map[string]any{"color": "#AA1100"}},
		"primary_container":   map[string]any{"dark": map[string]any{"color": "#441100"}},
		"secondary":           map[string]any{"dark": map[string]any{"color": "#11AA00"}},
		"secondary_container": map[string]any{"dark": map[string]any{"color": "#114400"}},
		"tertiary":            map[string]any{"dark": map[string]any{"color": "#0011AA"}},
		"tertiary_container":  map[string]any{"dark": map[string]any{"color": "#000C44"}},
	}
	fallback := Palette{Primary: "#ffffff", Secondary: "#ffffff", Tertiary: "#ffffff"}
	swatches := swatchesFromMatugen(colors, fallback)
	want := []string{"#aa1100", "#441100", "#11aa00", "#114400", "#0011aa", "#000c44"}
	if strings.Join(swatches, ",") != strings.Join(want, ",") {
		t.Fatalf("swatches matugen = %v, quiero %v", swatches, want)
	}
}

func TestFallbackSwatchesFromRGBAccents(t *testing.T) {
	red := map[string]string{
		"primary":   "#c62828",
		"secondary": "#b85c5c",
		"tertiary":  "#9c4a72",
	}
	swatches := swatchesFromAccents(red["primary"], red["secondary"], red["tertiary"], nil)
	assertValidSwatches(t, swatches)
	if swatches[0] != "#c62828" {
		t.Fatalf("swatch primario = %q", swatches[0])
	}
}

func TestWritePaletteCacheAtomic(t *testing.T) {
	cache := t.TempDir()
	swatches := []string{
		"#d0bcff", "#6e4d9c", "#ccc2dc", "#6d5e80", "#efb8c8", "#8f5c6d",
	}
	target, err := writePaletteCache(cache, "/tmp/fondo.png", "scheme-vibrant", swatches)
	if err != nil {
		t.Fatalf("writePaletteCache: %v", err)
	}
	if filepath.Base(target) != "wallpaper-palette.json" || filepath.Dir(target) != cache {
		t.Fatalf("ruta inesperada: %s", target)
	}
	raw, err := os.ReadFile(target)
	if err != nil {
		t.Fatalf("leer caché: %v", err)
	}
	var payload paletteCache
	if err := json.Unmarshal(raw, &payload); err != nil {
		t.Fatalf("json inválido: %v", err)
	}
	if payload.Source != "/tmp/fondo.png" || payload.Scheme != "scheme-vibrant" {
		t.Fatalf("metadatos inesperados: %+v", payload)
	}
	if payload.Version != 1 {
		t.Fatalf("version = %d", payload.Version)
	}
	if _, err := time.Parse(time.RFC3339, payload.Timestamp); err != nil {
		t.Fatalf("timestamp inválido %q: %v", payload.Timestamp, err)
	}
	if strings.Join(payload.Swatches, ",") != strings.Join(swatches, ",") {
		t.Fatalf("swatches = %v", payload.Swatches)
	}
	entries, err := os.ReadDir(cache)
	if err != nil {
		t.Fatal(err)
	}
	for _, entry := range entries {
		if strings.HasPrefix(entry.Name(), ".") {
			t.Fatalf("quedó un temporal en la caché: %s", entry.Name())
		}
	}
}

func TestWritePaletteCacheReportsClearError(t *testing.T) {
	cache := t.TempDir()
	if err := os.Mkdir(filepath.Join(cache, "wallpaper-palette.json"), 0o755); err != nil {
		t.Fatal(err)
	}
	_, err := writePaletteCache(cache, "/tmp/fondo.png", "scheme-tonal-spot", []string{"#112233"})
	if err == nil {
		t.Fatal("se esperaba error al no poder renombrar sobre un directorio")
	}
	if !strings.Contains(strings.ToLower(err.Error()), "paleta del fondo") {
		t.Fatalf("error poco claro: %v", err)
	}
}

func matugenPayload() map[string]any {
	roles := map[string]string{
		"surface":                   "#141218",
		"surface_container_lowest":  "#0f0d13",
		"surface_container_low":     "#1d1b20",
		"surface_container":         "#211f26",
		"surface_container_high":    "#2b2930",
		"surface_container_highest": "#36343b",
		"on_surface":                "#e6e0e9",
		"on_surface_variant":        "#cac4d0",
		"outline":                   "#938f99",
		"outline_variant":           "#49454f",
		"primary":                   "#d0bcff",
		"on_primary":                "#381e72",
		"primary_container":         "#4f378b",
		"secondary":                 "#ccc2dc",
		"secondary_container":       "#4a4458",
		"tertiary":                  "#efb8c8",
		"tertiary_container":        "#633b48",
		"error":                     "#f2b8b5",
		"error_container":           "#8c1d18",
		"on_error_container":        "#f9dedc",
	}
	colors := map[string]any{}
	for role, value := range roles {
		colors[role] = map[string]any{
			"dark":  map[string]any{"color": value},
			"light": map[string]any{"color": value},
		}
	}
	return map[string]any{"colors": colors}
}

func writeFakeMatugen(t *testing.T, dir string, payload map[string]any) string {
	t.Helper()
	data, err := json.Marshal(payload)
	if err != nil {
		t.Fatal(err)
	}
	payloadPath := filepath.Join(dir, "matugen-payload.json")
	if err := os.WriteFile(payloadPath, data, 0o644); err != nil {
		t.Fatal(err)
	}
	scriptPath := filepath.Join(dir, "fake-matugen.sh")
	script := "#!/bin/sh\ncat '" + payloadPath + "'\n"
	if err := os.WriteFile(scriptPath, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	return scriptPath
}

func TestExtractWallpaperWithMatugenWritesSwatchesAndPaletteCache(t *testing.T) {
	tmp := t.TempDir()
	source := filepath.Join(tmp, "fondo.png")
	if err := os.WriteFile(source, []byte("png-falso"), 0o644); err != nil {
		t.Fatal(err)
	}
	matugenScript := writeFakeMatugen(t, tmp, matugenPayload())
	cache := filepath.Join(tmp, "cache")

	response, err := extractWallpaper(source, nil, cache, "scheme-vibrant", matugenScript, "")
	if err != nil {
		t.Fatalf("extractWallpaper: %v", err)
	}
	if !response.Ok || response.Source != source || response.Scheme != "scheme-vibrant" {
		t.Fatalf("respuesta inesperada: %+v", response)
	}
	assertValidSwatches(t, response.Swatches)
	want := []string{"#d0bcff", "#4f378b", "#ccc2dc", "#4a4458", "#efb8c8", "#633b48"}
	if strings.Join(response.Swatches, ",") != strings.Join(want, ",") {
		t.Fatalf("swatches = %v, quiero %v", response.Swatches, want)
	}
	if len(response.Files) != 5 {
		t.Fatalf("archivos de paleta = %d", len(response.Files))
	}
	for _, name := range []string{
		"colors-wallpaper-material.json",
		"colors-wallpaper-oled.json",
		"colors-wallpaper-perla.json",
		"colors-wallpaper-ghost.json",
		"colors-wallpaper-mamba-negra.json",
	} {
		if !isFile(filepath.Join(cache, name)) {
			t.Fatalf("falta %s", name)
		}
	}
	raw, err := os.ReadFile(filepath.Join(cache, "wallpaper-palette.json"))
	if err != nil {
		t.Fatalf("falta wallpaper-palette.json: %v", err)
	}
	var cached paletteCache
	if err := json.Unmarshal(raw, &cached); err != nil {
		t.Fatalf("caché inválida: %v", err)
	}
	if cached.Source != source || cached.Scheme != "scheme-vibrant" || cached.Version != 1 {
		t.Fatalf("caché inesperada: %+v", cached)
	}
	if strings.Join(cached.Swatches, ",") != strings.Join(response.Swatches, ",") {
		t.Fatalf("swatches en caché = %v", cached.Swatches)
	}
	if _, err := time.Parse(time.RFC3339, cached.Timestamp); err != nil {
		t.Fatalf("timestamp inválido: %v", err)
	}
}

func TestExtractWallpaperFallbackWritesSwatches(t *testing.T) {
	tmp := t.TempDir()
	source := filepath.Join(tmp, "fallback.png")
	if err := os.WriteFile(source, []byte("png-falso"), 0o644); err != nil {
		t.Fatal(err)
	}
	ffmpegScript := filepath.Join(tmp, "fake-ffmpeg.sh")
	if err := os.WriteFile(ffmpegScript, []byte("#!/bin/sh\nprintf '\\377\\020\\020'\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(tmp, "cache")
	response, err := extractWallpaper(source, nil, cache, "scheme-tonal-spot", "", ffmpegScript)
	if err != nil {
		t.Fatalf("extractWallpaper fallback: %v", err)
	}
	assertValidSwatches(t, response.Swatches)
	raw, err := os.ReadFile(filepath.Join(cache, "wallpaper-palette.json"))
	if err != nil {
		t.Fatalf("falta wallpaper-palette.json: %v", err)
	}
	var cached paletteCache
	if err := json.Unmarshal(raw, &cached); err != nil {
		t.Fatal(err)
	}
	if strings.Join(cached.Swatches, ",") != strings.Join(response.Swatches, ",") {
		t.Fatalf("swatches fallback no coinciden: %v vs %v", cached.Swatches, response.Swatches)
	}
	if len(cached.Swatches) < 1 || !strings.HasPrefix(cached.Swatches[0], "#") {
		t.Fatalf("swatches fallback inválidos: %v", cached.Swatches)
	}
}
