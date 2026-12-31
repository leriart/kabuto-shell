package main

import (
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
)

// writeIconFile crea un archivo de icono (vacío basta: el índice es por ruta).
func writeIconFile(t *testing.T, path string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
}

// collectIndex ejecuta iconIndexEmit y devuelve todas las líneas
// ("U\t<path>" / "A\t<grupo>\t<path>") para comparar sin depender del
// orden de WalkDir.
func collectIndex(t *testing.T, spec iconIndexSpec) []string {
	t.Helper()
	var sb strings.Builder
	if err := iconIndexEmit(&sb, spec); err != nil {
		t.Fatal(err)
	}
	var lines []string
	for _, line := range strings.Split(sb.String(), "\n") {
		if line != "" {
			lines = append(lines, line)
		}
	}
	return lines
}

func linesSorted(lines []string) []string {
	out := append([]string(nil), lines...)
	sort.Strings(out)
	return out
}

func joinLines(lines []string) string { return strings.Join(lines, "\n") }

// Fixture: profundidades 2/4 (usuario/deep) y 3 (app), symlink a archivo sí,
// symlink roto no, symlink a directorio no seguido, raíz symlink no seguida.
func TestIconIndexDepthsAndSymlinks(t *testing.T) {
	root := t.TempDir()
	// Usuario: depth 2 -> a/b/c.png está a profundidad 3, fuera.
	writeIconFile(t, filepath.Join(root, "user", "top.png"))
	writeIconFile(t, filepath.Join(root, "user", "sub", "mid.png"))
	writeIconFile(t, filepath.Join(root, "user", "sub", "deep", "low.png"))
	// Deep: depth 4 -> entra a/b/c/d.png (profundidad 4).
	writeIconFile(t, filepath.Join(root, "deep", "a", "b", "c", "d.png"))
	writeIconFile(t, filepath.Join(root, "deep", "a", "b", "c", "e", "f.png"))
	// App: depth 3 -> entra a/b/c.png (3), no a/b/c/d.png (4).
	writeIconFile(t, filepath.Join(root, "app", "a", "b", "c.png"))
	writeIconFile(t, filepath.Join(root, "app", "a", "b", "c", "d.png"))
	// Symlink a archivo válido y roto dentro de app.
	if err := os.Symlink(filepath.Join(root, "app", "a", "b", "c.png"), filepath.Join(root, "app", "linkfile.png")); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(filepath.Join(root, "nope.png"), filepath.Join(root, "app", "broken.png")); err != nil {
		t.Fatal(err)
	}
	// Symlink a directorio: no se desciende.
	if err := os.Symlink(filepath.Join(root, "app", "a"), filepath.Join(root, "app", "linkdir")); err != nil {
		t.Fatal(err)
	}
	// Raíz symlink a directorio: find sin -L no desciende (devuelve vacío).
	linkRoot := filepath.Join(root, "linkroot")
	if err := os.Symlink(filepath.Join(root, "app"), linkRoot); err != nil {
		t.Fatal(err)
	}

	spec := iconIndexSpec{
		userRoots:    []string{filepath.Join(root, "user")},
		deepRoots:    []string{filepath.Join(root, "deep")},
		appRoots:     []iconRoot{{path: filepath.Join(root, "app"), depth: 3, group: 2}},
		maxDepthApp:  3,
		maxDepthUser: 2,
		maxDepthDeep: 4,
	}
	users := collectIndex(t, spec)
	got := joinLines(linesSorted(users))
	mustContain := []string{
		"U\t" + filepath.Join(root, "user", "top.png"),
		"U\t" + filepath.Join(root, "user", "sub", "mid.png"),
		"U\t" + filepath.Join(root, "deep", "a", "b", "c", "d.png"),
		"A\t2\t" + filepath.Join(root, "app", "a", "b", "c.png"),
		"A\t2\t" + filepath.Join(root, "app", "linkfile.png"),
	}
	for _, want := range mustContain {
		if !strings.Contains(got, want) {
			t.Errorf("falta %q en:\n%s", want, got)
		}
	}
	mustNotContain := []string{
		filepath.Join(root, "user", "sub", "deep", "low.png"),    // depth 3 > 2
		filepath.Join(root, "deep", "a", "b", "c", "e", "f.png"), // depth 5 > 4
		filepath.Join(root, "app", "a", "b", "c", "d.png"),       // depth 4 > 3
		"broken.png", // symlink roto
		"linkdir",    // symlink a dir no seguido
	}
	for _, bad := range mustNotContain {
		if strings.Contains(got, bad) {
			t.Errorf("no debería aparecer %q en:\n%s", bad, got)
		}
	}

	// Raíz symlink: sin registros.
	specSym := iconIndexSpec{
		appRoots:    []iconRoot{{path: linkRoot, depth: 3, group: 0}},
		maxDepthApp: 3,
	}
	usersSym := collectIndex(t, specSym)
	if len(usersSym) != 0 {
		t.Errorf("raíz symlink debería dar vacío, dio %v", usersSym)
	}
}

func TestIconIndexSpecFromEnvRoots(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("XDG_DATA_HOME", filepath.Join(home, ".local", "share"))
	t.Setenv("XDG_DATA_DIRS", "/sys/a:/sys/b")

	spec := iconIndexSpecFromEnv(false, nil)
	// userRoots: las 6 de IconResolver.qml, en orden.
	wantUser := []string{
		filepath.Join(home, ".local", "share", "applications"),
		filepath.Join(home, ".local", "share", "icons"),
		filepath.Join(home, ".local", "share", "pixmaps"),
		filepath.Join(home, ".icons"),
		filepath.Join(home, ".local", "share", "flatpak", "exports", "share", "applications"),
		filepath.Join(home, ".local", "share", "flatpak", "exports", "share", "icons"),
	}
	if joinLines(spec.userRoots) != joinLines(wantUser) {
		t.Errorf("userRoots = %v, want %v", spec.userRoots, wantUser)
	}
	if len(spec.deepRoots) != 0 {
		t.Errorf("sin niri no hay deepRoots: %v", spec.deepRoots)
	}
	// appRoots: grupo 0 (Papirus-Dark) primero en cada iconDir, luego 1…
	if len(spec.appRoots) == 0 || spec.appRoots[0].group != 0 {
		t.Fatalf("primer appRoot debería ser grupo 0: %+v", spec.appRoots)
	}
	wantFirst := filepath.Join(home, ".local", "share", "icons", "Papirus-Dark")
	if spec.appRoots[0].path != wantFirst {
		t.Errorf("primer appRoot = %s, want %s", spec.appRoots[0].path, wantFirst)
	}
	// Flatpak hicolor al final con grupo de hicolor (6).
	last := spec.appRoots[len(spec.appRoots)-1]
	if last.path != "/var/lib/flatpak/exports/share/icons/hicolor" || last.group != 6 {
		t.Errorf("último appRoot = %+v, want /var/lib/flatpak/.../hicolor grupo 6", last)
	}
	// Sin duplicados.
	seen := map[string]bool{}
	for _, r := range spec.appRoots {
		if seen[r.path] {
			t.Errorf("appRoot duplicado: %s", r.path)
		}
		seen[r.path] = true
		if r.depth != 3 {
			t.Errorf("depth appRoot = %d, want 3", r.depth)
		}
	}

	// Con niri y temas: deepRoots por tema en data, ~/.icons y XDG_DATA_DIRS.
	specNiri := iconIndexSpecFromEnv(true, []string{"Tela-dark", "hicolor"})
	if len(specNiri.deepRoots) != 2*(2+2) {
		t.Errorf("deepRoots niri = %v", specNiri.deepRoots)
	}
	wantDeep0 := filepath.Join(home, ".local", "share", "icons", "Tela-dark")
	if specNiri.deepRoots[0] != wantDeep0 {
		t.Errorf("deepRoots[0] = %s, want %s", specNiri.deepRoots[0], wantDeep0)
	}
	if specNiri.deepRoots[2] != "/sys/a/icons/Tela-dark" {
		t.Errorf("deepRoots[2] = %s", specNiri.deepRoots[2])
	}
	if specNiri.deepRoots[4] != filepath.Join(home, ".local", "share", "icons", "hicolor") {
		t.Errorf("deepRoots[4] = %s", specNiri.deepRoots[4])
	}
}

func TestIconRankNoThemeMatchesJS(t *testing.T) {
	cases := map[string]int{
		"/icons/Theme/scalable/apps/x.svg":       110, // 100+10
		"/icons/Theme/scalable/apps/x.png":       100,
		"/icons/Theme/128x128/apps/x.png":        90,
		"/icons/Theme/96x96/apps/x.png":          85,
		"/icons/Theme/72x72/apps/x.png":          80,
		"/icons/Theme/64x64/apps/x.png":          75,
		"/icons/Theme/48x48/apps/x.png":          70,
		"/icons/Theme/32x32/apps/x.png":          60,
		"/icons/Theme/24x24/apps/x.png":          50,
		"/icons/Theme/22x22/apps/x.png":          45,
		"/icons/Theme/16x16/apps/x.png":          30,
		"/icons/Theme/8x8/apps/x.png":            10,
		"/icons/Theme/4x4/apps/x.png":            5,
		"/icons/Theme/512x512/apps/x.png":        55, // tamaño sin rank
		"/icons/Theme/apps/x.png":                55, // sin carpeta de tamaño
		"/icons/Theme/256x256@2x/apps/x.png":     55, // @2x quitado, sin rank
		"/icons/Theme/48x48@2x/apps/x.png":       70,
		"/icons/Theme/48x48/apps/x.SVG":          80,  // svg insensible: 70+10
		"/icons/Theme/scalable/apps/x.png/extra": 100, // scalable manda aunque "extra" cierre
	}
	for path, want := range cases {
		if got := iconRankNoTheme(path); got != want {
			t.Errorf("iconRankNoTheme(%q) = %d, want %d", path, got, want)
		}
	}
	// La última carpeta válida gana sobre las anteriores.
	if got := iconRankNoTheme("/icons/Theme/scalable/16x16/apps/x.png"); got != 30 {
		t.Errorf("última carpeta debería mandar: %d", got)
	}
	if got := iconRankNoTheme("/icons/Theme/16x16/scalable/apps/x.svg"); got != 110 {
		t.Errorf("scalable tardío debería mandar: %d", got)
	}
}

func TestIconStemMatchesJS(t *testing.T) {
	cases := map[string]string{
		"firefox.png":    "firefox",
		"firefox.svg":    "firefox",
		"firefox.PNG":    "firefox",
		"firefox":        "firefox",
		".hidden.png":    ".hidden",
		".png":           ".png",
		"archive.tar.gz": "archive.tar.gz",
		"icon.jpeg":      "icon",
		"icon.webp":      "icon",
		"icon.xpm":       "icon",
		"icon.txt":       "icon.txt",
		"icon.png?x=1":   "icon",
	}
	for in, want := range cases {
		if got := iconStem(in); got != want {
			t.Errorf("iconStem(%q) = %q, want %q", in, got, want)
		}
	}
}
