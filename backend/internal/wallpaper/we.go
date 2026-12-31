package wallpaper

// Integración de Wallpaper Engine para KDE Plasma Wayland.
//
// Catálogo y validación propios en Go (inspirados en el descubrimiento de
// bibliotecas Steam/VDF de Ryoku, GPL-3.0), sin ejecutar contenido durante el
// escaneo: los vídeos WE se reproducen con el motor QML nativo y las escenas
// o webs se delegan a un motor KDE opcional (linux-wallpaperengine-kde)
// mediante `we-render`; si falta, se usa la vista previa estática.

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const (
	weAppID          = "431960"
	weMaxProjectLen  = 16 * 1024 * 1024
	weMaxPresetDepth = 32
)

var weLibraryPathRe = regexp.MustCompile(`(?m)"path"\s+"([^"]+)"`)

type weEntry struct {
	Path        string `json:"path"`
	Name        string `json:"name"`
	Kind        string `json:"kind"`
	Thumb       string `json:"thumb"`
	Folder      string `json:"folder"`
	WeType      string `json:"weType,omitempty"`
	WorkshopID  string `json:"workshopId,omitempty"`
	ItemPath    string `json:"itemPath,omitempty"`
	Preview     string `json:"preview,omitempty"`
	Video       string `json:"video,omitempty"`
	File        string `json:"file,omitempty"`
	SchemeColor string `json:"schemeColor,omitempty"`
}

type weScanResponse struct {
	Wallpapers      []weEntry `json:"wallpapers"`
	Workshops       []string  `json:"workshops"`
	Engine          string    `json:"engine,omitempty"`
	EngineAvailable bool      `json:"engineAvailable"`
}

type weProject struct {
	Title      string                 `json:"title"`
	Type       string                 `json:"type"`
	File       string                 `json:"file"`
	Preview    string                 `json:"preview"`
	Dependency string                 `json:"dependency"`
	Preset     map[string]interface{} `json:"preset"`
	General    struct {
		Properties map[string]json.RawMessage `json:"properties"`
	} `json:"general"`
}

type WeResolved struct {
	ItemDir string
	Type    string
	Preview string
	Video   string
	File    string
}

func envHomeDir() string {
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		return home
	}
	return os.Getenv("HOME")
}

func weStatExecutable(path string) bool {
	info, err := os.Stat(path)
	return err == nil && info.Mode().IsRegular() && info.Mode()&0o111 != 0
}

func parseWeCLI(result *cliArgs, rest []string) error {
	for i := 0; i < len(rest); i++ {
		arg := rest[i]
		name, value, hasValue := cutOption(arg)
		if !strings.HasPrefix(arg, "-") {
			result.positionals = append(result.positionals, arg)
			continue
		}
		if name == "--no-fullscreen-pause" {
			result.pauseFullscreen = false
			continue
		}
		next := func() (string, error) {
			if hasValue {
				return value, nil
			}
			if i+1 >= len(rest) {
				return "", NewError("falta el valor de "+name, 2)
			}
			i++
			return rest[i], nil
		}
		switch name {
		case "--workshop":
			v, err := next()
			if err != nil {
				return err
			}
			result.workshop = v
		case "--cache":
			v, err := next()
			if err != nil {
				return err
			}
			result.cache = v
		case "--ffmpeg":
			v, err := next()
			if err != nil {
				return err
			}
			result.ffmpeg = v
		case "--item":
			v, err := next()
			if err != nil {
				return err
			}
			result.item = v
		case "--screen":
			v, err := next()
			if err != nil {
				return err
			}
			result.screens = append(result.screens, v)
		case "--scaling":
			v, err := next()
			if err != nil {
				return err
			}
			result.scaling = v
		case "--fps":
			v, err := next()
			if err != nil {
				return err
			}
			fps, convErr := strconv.Atoi(strings.TrimSpace(v))
			if convErr != nil || fps <= 0 {
				return NewError("fps inválido: "+v, 2)
			}
			result.fps = fps
		case "--engine":
			v, err := next()
			if err != nil {
				return err
			}
			result.engine = v
		case "--assets":
			v, err := next()
			if err != nil {
				return err
			}
			result.assets = v
		default:
			return NewError("argumento no reconocido: "+arg, 2)
		}
	}
	if result.command == "we-render" && strings.TrimSpace(result.item) == "" {
		return NewError("falta --item para we-render", 2)
	}
	return nil
}

// WeEnginePath localiza el motor KDE opcional en espacio de usuario.
func WeEnginePath(override string) string {
	for _, candidate := range []string{
		strings.TrimSpace(override),
		strings.TrimSpace(os.Getenv("KABUTO_WE_ENGINE")),
	} {
		if candidate != "" {
			expanded := ExpandUser(candidate)
			if weStatExecutable(expanded) {
				return expanded
			}
		}
	}
	home := envHomeDir()
	base := filepath.Join(home, ".local", "opt", "linux-wallpaperengine-kde")
	candidates := []string{
		filepath.Join(base, "linux-wallpaperengine"),
		filepath.Join(base, "linux-wallpaperengine-kde"),
		filepath.Join(base, "bin", "linux-wallpaperengine"),
		filepath.Join(home, ".local", "bin", "linux-wallpaperengine-kde"),
		filepath.Join(home, ".local", "bin", "linux-wallpaperengine"),
	}
	for _, candidate := range candidates {
		if weStatExecutable(candidate) {
			return candidate
		}
	}
	if resolved, err := exec.LookPath("linux-wallpaperengine-kde"); err == nil {
		return resolved
	}
	if resolved, err := exec.LookPath("linux-wallpaperengine"); err == nil {
		return resolved
	}
	return ""
}

func weAssetsDir(workshops []string) string {
	for _, candidate := range []string{
		strings.TrimSpace(os.Getenv("KABUTO_WE_ASSETS")),
	} {
		if candidate != "" && isDir(ExpandUser(candidate)) {
			return ExpandUser(candidate)
		}
	}
	home := envHomeDir()
	seen := map[string]bool{}
	roots := append([]string{}, weSteamRoots()...)
	for _, workshop := range workshops {
		// <lib>/steamapps/workshop/content/431960 -> <lib>
		root := filepath.Dir(filepath.Dir(filepath.Dir(filepath.Dir(workshop))))
		roots = append(roots, root)
	}
	for _, root := range roots {
		assets := filepath.Join(root, "steamapps", "common", "wallpaper_engine", "assets")
		if !seen[assets] && isDir(assets) {
			seen[assets] = true
			return assets
		}
	}
	_ = home
	return ""
}

func weSteamRoots() []string {
	home := envHomeDir()
	raw := []string{
		filepath.Join(home, ".local", "share", "Steam"),
		filepath.Join(home, ".steam", "steam"),
		filepath.Join(home, ".steam", "debian-installation"),
		filepath.Join(home, ".var", "app", "com.valvesoftware.Steam", ".local", "share", "Steam"),
		filepath.Join(home, "snap", "steam", "common", ".local", "share", "Steam"),
	}
	var roots []string
	seen := map[string]bool{}
	add := func(root string) {
		if root == "" || !isDir(root) {
			return
		}
		if abs, err := filepath.Abs(root); err == nil {
			root = abs
		}
		if real, err := filepath.EvalSymlinks(root); err == nil {
			root = real
		}
		if !seen[root] {
			seen[root] = true
			roots = append(roots, root)
		}
	}
	for _, root := range raw {
		add(root)
	}
	for _, root := range raw {
		for _, vdf := range []string{
			filepath.Join(root, "steamapps", "libraryfolders.vdf"),
			filepath.Join(root, "config", "libraryfolders.vdf"),
		} {
			data, err := os.ReadFile(vdf)
			if err != nil {
				continue
			}
			matches := weLibraryPathRe.FindAllStringSubmatch(string(data), -1)
			for _, match := range matches {
				if len(match) < 2 {
					continue
				}
				path := strings.ReplaceAll(match[1], `\\`, `\`)
				path = strings.ReplaceAll(path, `\/`, `/`)
				add(ExpandUser(path))
			}
		}
	}
	return roots
}

// WeWorkshopDirs devuelve los directorios steamapps/workshop/content/431960
// de todas las bibliotecas detectadas (o el override de entorno).
func WeWorkshopDirs(extra string) []string {
	var dirs []string
	seen := map[string]bool{}
	add := func(path string) {
		path = strings.TrimSpace(ExpandUser(path))
		if path == "" || !isDir(path) {
			return
		}
		if abs, err := filepath.Abs(path); err == nil {
			path = abs
		}
		if real, err := filepath.EvalSymlinks(path); err == nil {
			path = real
		}
		if !seen[path] {
			seen[path] = true
			dirs = append(dirs, path)
		}
	}
	if extra != "" {
		add(extra)
	}
	for _, envName := range []string{"KABUTO_WE_WORKSHOP", "KABUTO_STEAM_WORKSHOP"} {
		for _, item := range strings.Split(os.Getenv(envName), string(os.PathListSeparator)) {
			add(item)
		}
	}
	for _, root := range weSteamRoots() {
		add(filepath.Join(root, "steamapps", "workshop", "content", weAppID))
	}
	sort.Strings(dirs)
	return dirs
}

func weReadProject(itemDir string) (*weProject, error) {
	path := filepath.Join(itemDir, "project.json")
	info, err := os.Stat(path)
	if err != nil || !info.Mode().IsRegular() {
		return nil, errors.New("project.json ausente")
	}
	if info.Size() > weMaxProjectLen {
		return nil, errors.New("project.json demasiado grande")
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	raw = []byte(strings.TrimPrefix(string(raw), "\ufeff"))
	var project weProject
	if err := json.Unmarshal(raw, &project); err != nil {
		return nil, err
	}
	project.Type = strings.ToLower(strings.TrimSpace(project.Type))
	return &project, nil
}

func weSafeRelative(base, rel string) (string, bool) {
	rel = strings.TrimSpace(strings.ReplaceAll(rel, "\\", "/"))
	if rel == "" {
		return "", false
	}
	clean := filepath.Clean(rel)
	if filepath.IsAbs(clean) || clean == ".." ||
		strings.HasPrefix(clean, ".."+string(os.PathSeparator)) {
		return "", false
	}
	realBase, err := filepath.EvalSymlinks(base)
	if err != nil {
		return "", false
	}
	joined := filepath.Join(realBase, clean)
	realPath, err := filepath.EvalSymlinks(joined)
	if err != nil {
		return "", false
	}
	if realPath != realBase &&
		!strings.HasPrefix(realPath, realBase+string(os.PathSeparator)) {
		return "", false
	}
	info, err := os.Stat(realPath)
	if err != nil || !info.Mode().IsRegular() {
		return "", false
	}
	return realPath, true
}

func weResolveProject(itemDir string, all map[string]*weProject, seen map[string]bool, depth int) (*weProject, error) {
	abs, err := filepath.Abs(itemDir)
	if err != nil {
		return nil, err
	}
	if seen[abs] || depth > weMaxPresetDepth {
		return nil, errors.New("dependencia circular")
	}
	project, err := weReadProject(abs)
	if err != nil {
		return nil, err
	}
	if project.Dependency == "" {
		return project, nil
	}
	depID := strings.TrimSpace(project.Dependency)
	if depID == "" {
		return project, nil
	}
	seen[abs] = true
	defer delete(seen, abs)
	var parent *weProject
	if existing, ok := all[depID]; ok {
		parent = existing
	} else {
		// Buscar en el mismo contenedor de workshop.
		workshopDir := filepath.Dir(abs)
		depDir := filepath.Join(workshopDir, depID)
		if isDir(depDir) {
			parent, err = weResolveProject(depDir, all, seen, depth+1)
			if err != nil {
				parent = nil
			}
		}
	}
	if parent == nil {
		return project, nil
	}
	merged := *project
	if merged.Type == "" {
		merged.Type = parent.Type
	}
	if merged.File == "" {
		merged.File = parent.File
	}
	if merged.Preview == "" {
		merged.Preview = parent.Preview
	}
	if merged.Title == "" {
		merged.Title = parent.Title
	}
	if merged.General.Properties == nil {
		merged.General.Properties = parent.General.Properties
	}
	return &merged, nil
}

func wePreviewPath(itemDir, declared string) string {
	if path, ok := weSafeRelative(itemDir, declared); ok {
		return path
	}
	for _, name := range []string{
		"preview.jpg", "preview.jpeg", "preview.png", "preview.webp",
		"preview.gif", "preview.PNG", "preview.JPG",
	} {
		if path, ok := weSafeRelative(itemDir, name); ok {
			return path
		}
	}
	return ""
}

func weSchemeColor(project *weProject) string {
	raw, ok := project.General.Properties["schemecolor"]
	if !ok {
		return ""
	}
	var prop struct {
		Value interface{} `json:"value"`
	}
	if err := json.Unmarshal(raw, &prop); err != nil {
		return ""
	}
	text := ""
	switch value := prop.Value.(type) {
	case string:
		text = value
	case []interface{}:
		parts := make([]string, 0, len(value))
		for _, item := range value {
			if number, ok := item.(float64); ok {
				parts = append(parts, strconv.FormatFloat(number, 'f', 4, 64))
			}
		}
		text = strings.Join(parts, " ")
	}
	fields := strings.Fields(strings.ReplaceAll(text, ",", " "))
	if len(fields) < 3 {
		return ""
	}
	channels := make([]int, 3)
	for i := 0; i < 3; i++ {
		value, err := strconv.ParseFloat(fields[i], 64)
		if err != nil {
			return ""
		}
		if value < 0 {
			value = 0
		}
		if value > 1 {
			value = 1
		}
		channels[i] = int(value*255 + 0.5)
	}
	return fmt.Sprintf("#%02x%02x%02x", channels[0], channels[1], channels[2])
}

func weEntryForItem(itemDir string, project *weProject, workshopDir, cache, ffmpeg string) (weEntry, bool) {
	itemAbs, err := filepath.Abs(itemDir)
	if err != nil {
		return weEntry{}, false
	}
	name := strings.TrimSpace(project.Title)
	if name == "" {
		name = filepath.Base(itemAbs)
	}
	workshopID := filepath.Base(itemAbs)
	preview := wePreviewPath(itemAbs, project.Preview)
	thumb := ""
	if preview != "" {
		ext := strings.ToLower(filepath.Ext(preview))
		if ext == ".gif" || ext == ".mp4" || ext == ".webm" {
			if cached := generateThumbnail(preview, cache, ffmpeg); cached != "" {
				thumb = cached
			} else {
				thumb = preview
			}
		} else {
			thumb = preview
		}
	}
	entry := weEntry{
		Name:        name,
		Thumb:       thumb,
		Folder:      workshopDir,
		WorkshopID:  workshopID,
		ItemPath:    itemAbs,
		Preview:     preview,
		SchemeColor: weSchemeColor(project),
	}
	switch project.Type {
	case "video":
		file, ok := weSafeRelative(itemAbs, project.File)
		if !ok {
			return weEntry{}, false
		}
		ext := strings.ToLower(filepath.Ext(file))
		if extensionKinds[ext] != "video" {
			return weEntry{}, false
		}
		entry.Path = file
		entry.Kind = "video"
		entry.WeType = "video"
		entry.Video = file
		return entry, true
	case "scene":
		hasScene := false
		for _, candidate := range []string{"scene.pkg", "gifscene.pkg"} {
			if path, ok := weSafeRelative(itemAbs, candidate); ok && path != "" {
				hasScene = true
				break
			}
		}
		if !hasScene {
			if _, ok := weSafeRelative(itemAbs, project.File); !ok {
				return weEntry{}, false
			}
		}
		if preview == "" {
			return weEntry{}, false
		}
		entry.Path = itemAbs
		entry.Kind = "we-scene"
		entry.WeType = "scene"
		return entry, true
	case "web":
		file, ok := weSafeRelative(itemAbs, project.File)
		if !ok {
			return weEntry{}, false
		}
		if preview == "" {
			return weEntry{}, false
		}
		entry.Path = itemAbs
		entry.Kind = "we-web"
		entry.WeType = "web"
		entry.Video = ""
		entry.File = file
		return entry, true
	default:
		return weEntry{}, false
	}
}

// WeScan recorre los talleres de Wallpaper Engine y devuelve el catálogo
// validado con miniaturas; nunca ejecuta escenas ni webs.
func WeScan(extraWorkshop, cacheArg, ffmpegArg string) weScanResponse {
	workshops := WeWorkshopDirs(extraWorkshop)
	cache := CacheDirFor(cacheArg)
	ffmpeg := resolveTool(ffmpegArg, "ffmpeg")
	response := weScanResponse{
		Wallpapers:      []weEntry{},
		Workshops:       workshops,
		Engine:          WeEnginePath(""),
		EngineAvailable: WeEnginePath("") != "",
	}
	seen := map[string]bool{}
	for _, workshop := range workshops {
		entries, err := os.ReadDir(workshop)
		if err != nil {
			continue
		}
		// Pre-cargar proyectos del taller para resolver presets/dependencias.
		all := map[string]*weProject{}
		for _, entry := range entries {
			if !entry.IsDir() || strings.HasPrefix(entry.Name(), ".") {
				continue
			}
			if _, err := strconv.Atoi(entry.Name()); err != nil {
				continue
			}
			dir := filepath.Join(workshop, entry.Name())
			if project, err := weReadProject(dir); err == nil {
				all[entry.Name()] = project
			}
		}
		for _, entry := range entries {
			if !entry.IsDir() || strings.HasPrefix(entry.Name(), ".") {
				continue
			}
			if _, err := strconv.Atoi(entry.Name()); err != nil {
				continue
			}
			itemDir := filepath.Join(workshop, entry.Name())
			project, err := weResolveProject(itemDir, all, map[string]bool{}, 0)
			if err != nil {
				continue
			}
			item, ok := weEntryForItem(itemDir, project, workshop, cache, ffmpeg)
			if !ok {
				continue
			}
			key := item.Path
			if item.ItemPath != "" {
				key = item.ItemPath
			}
			if seen[key] {
				continue
			}
			seen[key] = true
			response.Wallpapers = append(response.Wallpapers, item)
			if len(response.Wallpapers) >= maxWallpapers {
				break
			}
		}
	}
	sort.SliceStable(response.Wallpapers, func(i, j int) bool {
		left := strings.ToLower(response.Wallpapers[i].Name)
		right := strings.ToLower(response.Wallpapers[j].Name)
		if left == right {
			return response.Wallpapers[i].Path < response.Wallpapers[j].Path
		}
		return left < right
	})
	return response
}

// ResolveWePreview resuelve un ítem WE (directorio o project.json) a una
// imagen/fotograma estático para Plasma, pantalla de bloqueo y paletas.
func WeResolvePreview(sourceArg string) (WeResolved, error) {
	expanded := ExpandUser(strings.TrimSpace(sourceArg))
	info, err := os.Stat(expanded)
	if err != nil || !info.IsDir() {
		return WeResolved{}, errors.New("no es un proyecto Wallpaper Engine")
	}
	itemAbs, err := filepath.Abs(expanded)
	if err != nil {
		return WeResolved{}, err
	}
	project, err := weReadProject(itemAbs)
	if err != nil {
		return WeResolved{}, err
	}
	resolved := WeResolved{ItemDir: itemAbs, Type: project.Type}
	resolved.Preview = wePreviewPath(itemAbs, project.Preview)
	if project.Type == "video" {
		if file, ok := weSafeRelative(itemAbs, project.File); ok {
			resolved.Video = file
		}
	}
	if project.Type == "web" || project.Type == "scene" {
		if file, ok := weSafeRelative(itemAbs, project.File); ok {
			resolved.File = file
		}
	}
	if resolved.Preview == "" && resolved.Video == "" {
		return WeResolved{}, errors.New("el ítem no tiene vista previa")
	}
	return resolved, nil
}

// ResolveWeMediaSource devuelve la fuente multimedia real de un ítem WE
// (vídeo para type=video, preview para escena/web) manteniendo archivos
// normales tal cual. Se usa en Frame/extract/kabuto-kde-wallpaper.
func ResolveWeMediaSource(sourceArg string) string {
	expanded := ExpandUser(strings.TrimSpace(sourceArg))
	info, err := os.Stat(expanded)
	if err != nil || !info.IsDir() {
		return expanded
	}
	resolved, err := WeResolvePreview(expanded)
	if err != nil {
		return expanded
	}
	if resolved.Preview != "" {
		return resolved.Preview
	}
	if resolved.Video != "" {
		return resolved.Video
	}
	return expanded
}

// WeRender lanza el motor KDE opcional en primer plano, reenviando señales.
func WeRender(itemArg string, screens []string, cacheArg, scaling string, fps int, pauseFullscreen bool, engineArg, assetsArg string) error {
	item := ExpandUser(strings.TrimSpace(itemArg))
	if item == "" || !isDir(item) {
		return NewError("el ítem de Wallpaper Engine no existe", 1)
	}
	if len(screens) == 0 {
		return NewError("faltan pantallas para el motor de Wallpaper Engine", 2)
	}
	engine := WeEnginePath(engineArg)
	if engine == "" {
		return NewError("no está instalado el motor KDE de Wallpaper Engine (linux-wallpaperengine-kde)", 1)
	}
	workshops := WeWorkshopDirs("")
	assets := assetsArg
	if strings.TrimSpace(assets) == "" {
		assets = weAssetsDir(workshops)
	}
	if fps <= 0 {
		fps = 30
	}
	scale := strings.ToLower(strings.TrimSpace(scaling))
	if scale == "" {
		scale = "fill"
	}
	args := []string{"--silent", "--fps", strconv.Itoa(fps), "--disable-mouse"}
	if assets != "" {
		args = append(args, "--assets-dir", ExpandUser(assets))
	}
	if !pauseFullscreen {
		args = append(args, "--no-fullscreen-pause")
	}
	for _, screen := range screens {
		name := strings.TrimSpace(screen)
		if name == "" {
			continue
		}
		args = append(args, "--scaling", scale, "--screen-root", name, "--bg", item)
	}
	cmd := exec.Command(engine, args...)
	cmd.Stdout = os.Stderr
	cmd.Stderr = os.Stderr
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	if err := cmd.Start(); err != nil {
		return NewError(fmt.Sprintf("no se pudo iniciar el motor de Wallpaper Engine: %v", err), 1)
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	signals := make(chan os.Signal, 1)
	signal.Notify(signals, syscall.SIGTERM, syscall.SIGINT)
	defer signal.Stop(signals)
	for {
		select {
		case err := <-done:
			if err != nil {
				return NewError(fmt.Sprintf("el motor de Wallpaper Engine terminó: %v", err), 1)
			}
			return nil
		case sig := <-signals:
			if cmd.Process != nil {
				_ = syscall.Kill(-cmd.Process.Pid, sig.(syscall.Signal))
			}
			select {
			case <-done:
			case <-time.After(3 * time.Second):
				if cmd.Process != nil {
					_ = syscall.Kill(-cmd.Process.Pid, syscall.SIGKILL)
				}
				<-done
			}
			return nil
		}
	}
}
