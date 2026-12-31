// Índice de iconos en streaming para IconResolver.
//
// Antes el QML lanzaba dos procesos bash con find: uno para los temas de app
// (find -maxdepth 3 con el grupo de tema prefijado) y otro para los iconos de
// usuario + temas del compositor (find -maxdepth 2/4 con deep:). Esta única
// traversal en Go reproduce ambas búsquedas con registros etiquetados y los
// emite en streaming (una línea por archivo, flush inmediato), sin JSON
// gigante ni doble find. QML reparte cada registro en su índice con la misma
// prioridad que antes: en app manda (grupo de tema, rank) y en usuario manda
// el primero salvo en niri, donde manda el mayor iconRank.
//
// Formato de salida (TSV, un registro por línea, sin escapar: se asume que
// ninguna ruta de disco contiene '\t' ni '\n', igual que el find anterior):
//
//	U\t<path>                índice de usuario (userIcons)
//	A\t<group>\t<path>       índice de app (appIconIndex)
//
// Los límites reproducen el find anterior: el índice de app baja como mucho
// 3 niveles por debajo de la raíz de tema (maxdepth 3) y el de usuario 2
// (4 en temas deep: del compositor). Como find sin -L, la raíz misma no se
// sigue si es un symlink a un directorio ni se descienden symlink a
// directorios; los symlink a archivos sí (con destino existente) y los
// rotos no. Las raíces inexistentes se ignoran en silencio.
//
// Es un único proceso con un único plan, pero cada raíz se recorre una vez
// por rol (U depth 2/4, A depth 3): fusionar pasadas que comparten árbol
// cambiaría el orden de llegada y por tanto el primer ganador del índice
// de usuario y el desempate por rank del de app. La equivalencia con los
// dos find antiguos se cubre con fixtures en icon_index_test.go y en
// tests/test_icon_index_flow.py.
package main

import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// iconKindStream etiqueta qué índice alimenta cada registro emitido.
type iconKindStream int

const (
	iconStreamUser iconKindStream = iota // U: índice de usuario (userIcons)
	iconStreamApp                        // A: índice de app (appIconIndex)
)

// iconRoot es una raíz a recorrer con su profundidad máxima y, para el
// índice de app, el grupo de tema (orden en appIconThemeOrder).
type iconRoot struct {
	path  string
	depth int
	group int // sólo iconStreamApp; -1 en usuario
}

// iconIndexSpec es el plan completo de una traversal: las raíces de usuario
// (depth 2) y de tema deep (depth 4) para el índice U, y las raíces de tema
// de app (depth 3) para el A. Se construye desde la CLI en modo --build o
// desde argv en modo --roots (para fixtures).
type iconIndexSpec struct {
	userRoots     []string // depth 2
	deepRoots     []string // depth 4 (temas del compositor)
	appRoots      []iconRoot
	maxDepthApp   int // 3 (find -maxdepth 3)
	maxDepthUser  int // 2 (find -maxdepth 2)
	maxDepthDeep  int // 4 (find -maxdepth 4)
	themeOrder    []string
	appThemeOrder []string
}

var defaultAppThemeOrder = []string{
	"Papirus-Dark", "Papirus", "breeze-dark", "breeze",
	"Adwaita", "oxygen", "hicolor",
}

// iconRankVar replica IconNames.iconRank(path, []) sin el término de tema:
// tamaño de carpeta (última carpeta válida) con scalable=100, 128x128=90,
// 96x96=85, 72x72=80, 64x64=75, 48x48=70, 32x32=60, 24x24=50, 22x22=45,
// 16x16=30, 8x8=10, 4x4=5, cualquier otra carpeta de tamaño = 55, sin carpeta
// de tamaño = 55, y +10 si termina en .svg (insensible a mayúsculas).
var iconSizeRanks = map[string]int{
	"scalable": 100,
	"128x128":  90,
	"96x96":    85,
	"72x72":    80,
	"64x64":    75,
	"48x48":    70,
	"32x32":    60,
	"24x24":    50,
	"22x22":    45,
	"16x16":    30,
	"8x8":      10,
	"4x4":      5,
}

const iconDefaultRank = 55

func iconRankNoTheme(path string) int {
	rank := iconDefaultRank
	// Última carpeta válida gana: se recorre el path y se queda el último
	// segmento (sin @<digits>x) que sea "scalable" o <digits>x<digits>.
	cleaned := strings.TrimSpace(path)
	parts := strings.Split(cleaned, "/")
	for i := 0; i < len(parts)-1; i++ {
		folder := parts[i]
		if idx := strings.LastIndex(folder, "@"); idx >= 0 {
			suffix := folder[idx+1:]
			if strings.HasSuffix(suffix, "x") && allDigits(suffix[:len(suffix)-1]) {
				folder = folder[:idx]
			}
		}
		if folder != "scalable" && !isSizeFolder(folder) {
			continue
		}
		if value, ok := iconSizeRanks[folder]; ok {
			rank = value
		} else {
			rank = iconDefaultRank
		}
	}
	if strings.HasSuffix(strings.ToLower(cleaned), ".svg") {
		rank += 10
	}
	return rank
}

func allDigits(s string) bool {
	if s == "" {
		return false
	}
	for _, c := range s {
		if c < '0' || c > '9' {
			return false
		}
	}
	return true
}

func isSizeFolder(s string) bool {
	x := strings.Index(s, "x")
	if x <= 0 || x >= len(s)-1 {
		return false
	}
	return allDigits(s[:x]) && allDigits(s[x+1:])
}

// iconStem replica IconNames.stem(): quita sólo extensiones de imagen
// (.png/.svg/.xpm/.jpg/.jpeg/.webp, insensible a mayúsculas) si hay algo
// antes del punto.
var iconImageExts = map[string]bool{
	".png": true, ".svg": true, ".xpm": true,
	".jpg": true, ".jpeg": true, ".webp": true,
}

func iconStem(fileName string) string {
	raw := fileName
	if q := strings.Index(raw, "?"); q != -1 {
		raw = strings.TrimSpace(raw[:q])
	} else {
		raw = strings.TrimSpace(raw)
	}
	dot := strings.LastIndex(raw, ".")
	if dot <= 0 {
		return raw
	}
	if !iconImageExts[strings.ToLower(raw[dot:])] {
		return raw
	}
	return raw[:dot]
}

// iconIndexWalk recorre root hasta maxDepth niveles por debajo (como
// find -maxdepth N: la raíz es profundidad 0 y no se sigue si es un symlink
// a directorio). Emite cada archivo regular y cada symlink con destino
// regular (find -type f -o -xtype f). No sigue symlink a directorios.
// Devuelve el primer error de escritura; los errores de lectura de
// directorios se ignoran como el find anterior (2>/dev/null).
func iconIndexWalk(root string, maxDepth int, emit func(path string) error) error {
	// Como el `[ -d "$d" ]` de bash y find sin -L: sólo se recorre una
	// raíz que sea un directorio real. Una raíz ausente, un archivo o un
	// symlink (aunque apunte a un directorio) no produce registros.
	if info, err := os.Lstat(root); err != nil || !info.IsDir() {
		return nil
	}
	return filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			if d != nil && d.IsDir() {
				return filepath.SkipDir
			}
			return nil
		}
		rel, rerr := filepath.Rel(root, path)
		if rerr != nil {
			return nil
		}
		depth := 0
		if rel != "." {
			depth = strings.Count(rel, string(os.PathSeparator)) + 1
		}
		if mathDepthExceeded(depth, maxDepth) {
			if d.IsDir() {
				return filepath.SkipDir
			}
			return nil
		}
		if d.IsDir() {
			// No seguir symlink a directorios: WalkDir no sigue symlinks
			// por defecto (d.IsDir() es false para un symlink), así que
			// aquí sólo llegan directorios reales.
			if depth >= maxDepth && path != root {
				return filepath.SkipDir
			}
			return nil
		}
		// Archivo regular o symlink: find incluía -type f y -xtype f.
		if d.Type().IsRegular() {
			return emit(path)
		}
		if d.Type()&os.ModeSymlink != 0 {
			if info, serr := os.Stat(path); serr == nil && info.Mode().IsRegular() {
				return emit(path)
			}
		}
		return nil
	})
}

func mathDepthExceeded(depth, maxDepth int) bool {
	return depth > maxDepth
}

// iconIndexEmit escribe los registros U y A en orden: primero la pasada de
// usuario (userRoots depth 2, luego deepRoots depth 4 si hay tema del
// compositor) y después la de app (appRoots depth 3). El orden dentro de
// cada pasada reproduce el orden de raíces del find anterior; el de archivos
// dentro de una raíz es el de WalkDir (lexicográfico por directorio), que
// difiere del de find pero no cambia el resultado porque la prioridad final
// la deciden grupo/rank o el primer ganador por raíz.
func iconIndexEmit(w io.Writer, spec iconIndexSpec) error {
	bw := bufio.NewWriter(w)
	writeErr := func(kind string, group int, path string) error {
		var err error
		if kind == "A" {
			_, err = fmt.Fprintf(bw, "A\t%d\t%s\n", group, path)
		} else {
			_, err = fmt.Fprintf(bw, "%s\t%s\n", kind, path)
		}
		if err != nil {
			return err
		}
		return bw.Flush()
	}
	maxU := spec.maxDepthUser
	if maxU == 0 {
		maxU = 2
	}
	maxDeep := spec.maxDepthDeep
	if maxDeep == 0 {
		maxDeep = 4
	}
	maxApp := spec.maxDepthApp
	if maxApp == 0 {
		maxApp = 3
	}
	for _, root := range spec.userRoots {
		if err := iconIndexWalk(root, maxU, func(path string) error {
			return writeErr("U", -1, path)
		}); err != nil {
			return err
		}
	}
	for _, root := range spec.deepRoots {
		if err := iconIndexWalk(root, maxDeep, func(path string) error {
			return writeErr("U", -1, path)
		}); err != nil {
			return err
		}
	}
	for _, ar := range spec.appRoots {
		group := ar.group
		depth := ar.depth
		if depth == 0 {
			depth = maxApp
		}
		if err := iconIndexWalk(ar.path, depth, func(path string) error {
			return writeErr("A", group, path)
		}); err != nil {
			return err
		}
	}
	if err := bw.Flush(); err != nil {
		return err
	}
	return nil
}

// --- construcción del plan desde el entorno (modo --build) ------------------

// iconIndexSpecFromEnv reproduce userIconRoots / themeIconRoots /
// appIconRoots / appIconThemeRoots de IconResolver.qml usando HOME/XDG y el
// compositor/tema pasados por QML (que a su vez los lee de kabuto-wm).
func iconIndexSpecFromEnv(niri bool, themeSearchOrder []string) iconIndexSpec {
	home := os.Getenv("HOME")
	dataHome := os.Getenv("XDG_DATA_HOME")
	data := dataHome
	if data == "" {
		data = filepath.Join(home, ".local", "share")
	}
	userRoots := []string{
		filepath.Join(data, "applications"),
		filepath.Join(data, "icons"),
		filepath.Join(data, "pixmaps"),
		filepath.Join(home, ".icons"),
		filepath.Join(data, "flatpak", "exports", "share", "applications"),
		filepath.Join(data, "flatpak", "exports", "share", "icons"),
	}

	var deepRoots []string
	if niri {
		systemDirs := splitDataDirs(os.Getenv("XDG_DATA_DIRS"))
		themes := themeSearchOrder
		if len(themes) == 0 {
			themes = []string{"hicolor"}
		}
		for _, theme := range themes {
			if theme == "" {
				continue
			}
			deepRoots = append(deepRoots,
				filepath.Join(data, "icons", theme),
				filepath.Join(home, ".icons", theme))
			for _, dir := range systemDirs {
				deepRoots = append(deepRoots, filepath.Join(dir, "icons", theme))
			}
		}
	}

	// appIconRoots: iconDirs = [data/icons, ~/.icons, <XDG_DATA_DIRS>/icons…]
	// y dentro de cada uno, cada tema de appIconThemeOrder. Después los
	// exports Flatpak hicolor sin duplicar.
	systemDirs := splitDataDirs(os.Getenv("XDG_DATA_DIRS"))
	iconDirs := []string{filepath.Join(data, "icons"), filepath.Join(home, ".icons")}
	for _, dir := range systemDirs {
		if dir != "" {
			iconDirs = append(iconDirs, filepath.Join(dir, "icons"))
		}
	}
	order := defaultAppThemeOrder
	var appRoots []iconRoot
	seen := map[string]bool{}
	addRoot := func(path string, group int) {
		if path == "" || seen[path] {
			return
		}
		seen[path] = true
		appRoots = append(appRoots, iconRoot{path: path, depth: 3, group: group})
	}
	for gi, theme := range order {
		for _, iconDir := range iconDirs {
			addRoot(filepath.Join(iconDir, theme), gi)
		}
	}
	addFlatpak := func(path string) {
		if seen[path] {
			return
		}
		seen[path] = true
		group := themeIndexOf(order, "hicolor")
		appRoots = append(appRoots, iconRoot{path: path, depth: 3, group: group})
	}
	addFlatpak(filepath.Join(data, "flatpak", "exports", "share", "icons", "hicolor"))
	addFlatpak("/var/lib/flatpak/exports/share/icons/hicolor")

	return iconIndexSpec{
		userRoots:     userRoots,
		deepRoots:     deepRoots,
		appRoots:      appRoots,
		maxDepthApp:   3,
		maxDepthUser:  2,
		maxDepthDeep:  4,
		themeOrder:    themeSearchOrder,
		appThemeOrder: order,
	}
}

func themeIndexOf(order []string, name string) int {
	for i, t := range order {
		if t == name {
			return i
		}
	}
	return len(order) - 1
}

func splitDataDirs(raw string) []string {
	if raw == "" {
		raw = "/usr/local/share:/usr/share"
	}
	var out []string
	for _, entry := range strings.Split(raw, ":") {
		if entry != "" {
			out = append(out, entry)
		}
	}
	if len(out) == 0 {
		out = []string{"/usr/local/share", "/usr/share"}
	}
	return out
}

// --- CLI --------------------------------------------------------------------

// iconIndexCommand implementa `kabuto-wm icon-index`.
//   - sin args o con --build: plan desde el entorno (--niri, --themes a,b,c).
//   - con --roots: plan explícito para fixtures/tests:
//     --user-root <path> (repetible), --deep-root <path> (repetible),
//     --app-root <group>:<path> (repetible).
func iconIndexCommand(args []string) int {
	if len(args) == 0 {
		return iconIndexBuild(nil)
	}
	switch args[0] {
	case "--build":
		return iconIndexBuild(args[1:])
	case "--roots":
		return iconIndexRootsCLI(args[1:])
	default:
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm icon-index [--build [--niri] [--themes t1,t2,…]] | --roots [--user-root <ruta>]… [--deep-root <ruta>]… [--app-root <grupo>:<ruta>]…")
		return 2
	}
}

func iconIndexBuild(args []string) int {
	niri := false
	var themes []string
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--niri":
			niri = true
		case "--themes":
			if i+1 >= len(args) {
				fmt.Fprintln(os.Stderr, "icon-index: --themes necesita una lista separada por comas")
				return 2
			}
			i++
			for _, part := range strings.Split(args[i], ",") {
				if part != "" {
					themes = append(themes, part)
				}
			}
		default:
			fmt.Fprintf(os.Stderr, "icon-index: opción desconocida: %s\n", args[i])
			return 2
		}
	}
	spec := iconIndexSpecFromEnv(niri, themes)
	if err := iconIndexEmit(os.Stdout, spec); err != nil {
		if errors.Is(err, os.ErrClosed) || isBrokenPipe(err) {
			return 0
		}
		fmt.Fprintf(os.Stderr, "icon-index: %v\n", err)
		return 1
	}
	return 0
}

func isBrokenPipe(err error) bool {
	return err != nil && strings.Contains(err.Error(), "broken pipe")
}

func iconIndexRootsCLI(args []string) int {
	var spec iconIndexSpec
	spec.maxDepthApp = 3
	spec.maxDepthUser = 2
	spec.maxDepthDeep = 4
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--user-root":
			if i+1 >= len(args) {
				fmt.Fprintln(os.Stderr, "icon-index: --user-root necesita una ruta")
				return 2
			}
			i++
			spec.userRoots = append(spec.userRoots, args[i])
		case "--deep-root":
			if i+1 >= len(args) {
				fmt.Fprintln(os.Stderr, "icon-index: --deep-root necesita una ruta")
				return 2
			}
			i++
			spec.deepRoots = append(spec.deepRoots, args[i])
		case "--app-root":
			if i+1 >= len(args) {
				fmt.Fprintln(os.Stderr, "icon-index: --app-root necesita grupo:ruta")
				return 2
			}
			i++
			groupStr, path, found := strings.Cut(args[i], ":")
			if !found || path == "" {
				fmt.Fprintln(os.Stderr, "icon-index: --app-root necesita grupo:ruta")
				return 2
			}
			group, err := strconv.Atoi(groupStr)
			if err != nil || group < 0 {
				fmt.Fprintln(os.Stderr, "icon-index: grupo inválido en --app-root")
				return 2
			}
			spec.appRoots = append(spec.appRoots, iconRoot{path: path, depth: 3, group: group})
		default:
			fmt.Fprintf(os.Stderr, "icon-index: opción desconocida: %s\n", args[i])
			return 2
		}
	}
	if err := iconIndexEmit(os.Stdout, spec); err != nil {
		fmt.Fprintf(os.Stderr, "icon-index: %v\n", err)
		return 1
	}
	return 0
}
