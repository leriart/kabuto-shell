package wallpaper

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"
)

const (
	maxWallpapers  = 500
	maxSourceBytes = 512 * 1024 * 1024
	ffmpegTimeout  = 25 * time.Second
	matugenTimeout = 30 * time.Second
)

var extensionKinds = map[string]string{
	".jpg":  "image",
	".jpeg": "image",
	".png":  "image",
	".webp": "image",
	".bmp":  "image",
	".tif":  "image",
	".tiff": "image",
	".svg":  "image",
	".avif": "image",
	".gif":  "animated",
	".mp4":  "video",
	".webm": "video",
	".mov":  "video",
	".avi":  "video",
	".mkv":  "video",
	".m4v":  "video",
}

var schemePattern = regexp.MustCompile(`^[a-z][a-z0-9-]*$`)

type wallpaperEntry struct {
	Path   string `json:"path"`
	Name   string `json:"name"`
	Kind   string `json:"kind"`
	Thumb  string `json:"thumb"`
	Folder string `json:"folder"`
}

type scanResponse struct {
	Wallpapers []wallpaperEntry `json:"wallpapers"`
	Folders    []string         `json:"folders"`
}

type FrameResult struct {
	Ok     bool   `json:"ok"`
	Source string `json:"source"`
	Path   string `json:"path"`
	Kind   string `json:"kind"`
	Cached bool   `json:"cached"`
}

type extractResponse struct {
	Ok       bool     `json:"ok"`
	Source   string   `json:"source"`
	Scheme   string   `json:"scheme"`
	Palette  Palette  `json:"palette"`
	Swatches []string `json:"swatches"`
	Files    []string `json:"files"`
}

// paletteCache es el archivo atómico que consume MatugenPalette.qml para
// pintar degradados y efectos con la paleta rica del fondo.
type paletteCache struct {
	Source    string   `json:"source"`
	Scheme    string   `json:"scheme"`
	Swatches  []string `json:"swatches"`
	Version   int      `json:"version"`
	Timestamp string   `json:"timestamp"`
}

type fileMeta struct {
	Source  string `json:"source"`
	MtimeNs int64  `json:"mtime_ns"`
	Size    int64  `json:"size"`
}

type frameMeta struct {
	Source  string `json:"source"`
	MtimeNs int64  `json:"mtime_ns"`
	Size    int64  `json:"size"`
	Frame   string `json:"frame"`
}

func defaultScanDirs() []string {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		home = "."
	}
	return []string{
		filepath.Join(home, "Pictures", "Wallpapers"),
		filepath.Join(home, "Pictures"),
		filepath.Join(home, ".local", "share", "wallpapers"),
	}
}

func collectScanDirs(rawDirs []string) []string {
	candidates := defaultScanDirs()
	if len(rawDirs) > 0 {
		candidates = make([]string, 0, len(rawDirs))
		for _, item := range rawDirs {
			candidates = append(candidates, ExpandUser(item))
		}
	}
	folders := []string{}
	seen := map[string]bool{}
	for _, candidate := range candidates {
		if !isDir(candidate) {
			continue
		}
		real, err := filepath.EvalSymlinks(candidate)
		if err != nil {
			continue
		}
		if abs, err := filepath.Abs(real); err == nil {
			real = abs
		}
		if seen[real] {
			continue
		}
		seen[real] = true
		abs := candidate
		if value, err := filepath.Abs(candidate); err == nil {
			abs = value
		}
		folders = append(folders, abs)
	}
	return folders
}

func thumbnailCacheValid(metaPath, thumbPath, source string, mtimeNs, size int64) bool {
	if !isFile(thumbPath) {
		return false
	}
	raw, err := os.ReadFile(metaPath)
	if err != nil {
		return false
	}
	var meta fileMeta
	if err := json.Unmarshal(raw, &meta); err != nil {
		return false
	}
	return meta.Source == source && meta.MtimeNs == mtimeNs && meta.Size == size
}

func generateThumbnail(source, cache, ffmpeg string) string {
	if ffmpeg == "" {
		return ""
	}
	info, err := os.Stat(source)
	if err != nil {
		return ""
	}
	key := sha1Hex(realPath(source))
	thumbsDir := filepath.Join(cache, "wallpapers", "thumbs")
	target := filepath.Join(thumbsDir, key+".jpg")
	meta := filepath.Join(thumbsDir, key+".json")
	mtimeNs := info.ModTime().UnixNano()
	size := info.Size()
	if thumbnailCacheValid(meta, target, source, mtimeNs, size) {
		return target
	}
	if err := os.MkdirAll(thumbsDir, 0o755); err != nil {
		return ""
	}
	generated := false
	for _, withSeek := range []bool{true, false} {
		tmpFile, err := os.CreateTemp(thumbsDir, "."+key+"-*.jpg")
		if err != nil {
			_ = os.Remove(target)
			_ = os.Remove(meta)
			return ""
		}
		tmpPath := tmpFile.Name()
		if err := tmpFile.Close(); err != nil {
			_ = os.Remove(tmpPath)
			_ = os.Remove(target)
			_ = os.Remove(meta)
			return ""
		}
		command := []string{ffmpeg, "-y"}
		if withSeek {
			command = append(command, "-ss", "1")
		}
		command = append(command,
			"-i", source,
			"-frames:v", "1",
			"-vf", "scale=320:-1",
			"-q:v", "4",
			tmpPath,
		)
		result := runCommand(command, ffmpegTimeout)
		if result == nil || result.returncode != 0 {
			_ = os.Remove(tmpPath)
			continue
		}
		info, err := os.Stat(tmpPath)
		if err != nil || !info.Mode().IsRegular() || info.Size() <= 0 {
			_ = os.Remove(tmpPath)
			continue
		}
		if err := os.Chmod(tmpPath, 0o644); err != nil {
			_ = os.Remove(tmpPath)
			continue
		}
		if err := os.Rename(tmpPath, target); err != nil {
			_ = os.Remove(tmpPath)
			continue
		}
		generated = true
		break
	}
	if !generated {
		_ = os.Remove(target)
		_ = os.Remove(meta)
		return ""
	}
	_ = AtomicWriteJSON(meta, fileMeta{Source: source, MtimeNs: mtimeNs, Size: size})
	return target
}

type scanState struct {
	cache      string
	ffmpeg     string
	wallpapers []wallpaperEntry
	seenFiles  map[string]bool
}

func (state *scanState) walk(root string, folder string) {
	if len(state.wallpapers) >= maxWallpapers {
		return
	}
	entries, err := os.ReadDir(folder)
	if err != nil {
		return
	}
	// ReadDir ya devuelve orden alfabético por nombre.
	dirs := []os.DirEntry{}
	for _, entry := range entries {
		name := entry.Name()
		if strings.HasPrefix(name, ".") {
			continue
		}
		if entry.Type()&os.ModeSymlink != 0 {
			continue
		}
		full := filepath.Join(folder, name)
		if entry.IsDir() {
			dirs = append(dirs, entry)
			continue
		}
		if len(state.wallpapers) >= maxWallpapers {
			break
		}
		kind, ok := extensionKinds[strings.ToLower(pythonSuffix(name))]
		if !ok {
			continue
		}
		info, err := os.Stat(full)
		if err != nil || !info.Mode().IsRegular() {
			continue
		}
		real := realPath(full)
		if state.seenFiles[real] {
			continue
		}
		if _, err := os.Stat(real); err != nil {
			continue
		}
		state.seenFiles[real] = true
		thumb := real
		if kind != "image" {
			thumb = generateThumbnail(real, state.cache, state.ffmpeg)
		}
		nameValue := pythonStem(real)
		if nameValue == "" {
			nameValue = filepath.Base(real)
		}
		state.wallpapers = append(state.wallpapers, wallpaperEntry{
			Path:   real,
			Name:   nameValue,
			Kind:   kind,
			Thumb:  thumb,
			Folder: filepath.Dir(real),
		})
	}
	for _, entry := range dirs {
		if len(state.wallpapers) >= maxWallpapers {
			return
		}
		full := filepath.Join(folder, entry.Name())
		info, err := os.Stat(full)
		if err != nil || !info.IsDir() {
			continue
		}
		state.walk(root, full)
	}
}

func scanWallpapers(dirs []string, cache string) scanResponse {
	folders := collectScanDirs(dirs)
	ffmpeg := resolveTool("", "ffmpeg")
	state := &scanState{
		cache:     cache,
		ffmpeg:    ffmpeg,
		seenFiles: map[string]bool{},
	}
	for _, folder := range folders {
		if len(state.wallpapers) >= maxWallpapers {
			break
		}
		state.walk(folder, folder)
	}
	wallpapers := state.wallpapers
	if wallpapers == nil {
		wallpapers = []wallpaperEntry{}
	}
	sort.SliceStable(wallpapers, func(i, j int) bool {
		left := wallpapers[i]
		right := wallpapers[j]
		leftFold := caseFold(left.Name)
		rightFold := caseFold(right.Name)
		if leftFold != rightFold {
			return leftFold < rightFold
		}
		if left.Name != right.Name {
			return left.Name < right.Name
		}
		return left.Path < right.Path
	})
	return scanResponse{Wallpapers: wallpapers, Folders: folders}
}

func tryMatugenWithSwatches(binary, colorSource, scheme string) (map[string]Palette, []string) {
	if binary == "" {
		return nil, nil
	}
	command := []string{
		binary,
		"image",
		colorSource,
		"--dry-run",
		"-j", "hex",
		"-t", scheme,
		"-m", "dark",
		"--prefer", "saturation",
	}
	result := runCommand(command, matugenTimeout)
	if result == nil || result.returncode != 0 {
		return nil, nil
	}
	parsed := parseMatugenOutput(string(result.stdout))
	if parsed == nil {
		return nil, nil
	}
	palettes, err := buildPalettesFromMatugen(parsed)
	if err != nil {
		return nil, nil
	}
	swatches := []string(nil)
	if root, ok := parsed.(map[string]any); ok {
		if colors, ok := root["colors"].(map[string]any); ok {
			swatches = swatchesFromMatugen(colors, palettes["material"])
		}
	}
	if len(swatches) == 0 {
		swatches = swatchesFromPalette(palettes["material"])
	}
	return palettes, swatches
}

func tryMatugen(binary, colorSource, scheme string) map[string]Palette {
	palettes, _ := tryMatugenWithSwatches(binary, colorSource, scheme)
	return palettes
}

func extractFrame(ffmpeg, source, frame string) error {
	command := []string{
		ffmpeg,
		"-y",
		"-i", source,
		"-frames:v", "1",
		"-vf", "scale=256:-1",
		frame,
	}
	result := runCommand(command, ffmpegTimeout)
	if result == nil {
		return NewError("No se pudo ejecutar ffmpeg para extraer un fotograma del wallpaper", 1)
	}
	if result.returncode != 0 || !isFile(frame) {
		return NewError("No se pudo extraer un fotograma del wallpaper con ffmpeg", 1)
	}
	return nil
}

func fallbackFromFFmpeg(ffmpeg, colorSource string) (map[string]Palette, error) {
	if ffmpeg == "" {
		return nil, NewError("No se pudo extraer la paleta: matugen no está disponible o falló y ffmpeg no está instalado", 1)
	}
	command := []string{
		ffmpeg,
		"-y",
		"-i", colorSource,
		"-frames:v", "1",
		"-vf", "scale=32:32",
		"-f", "rawvideo",
		"-pix_fmt", "rgb24",
		"-",
	}
	result := runCommand(command, ffmpegTimeout)
	if result == nil {
		return nil, NewError("No se pudo ejecutar ffmpeg para extraer los colores del wallpaper", 1)
	}
	if result.returncode != 0 {
		return nil, NewError("No se pudo extraer la paleta del wallpaper con ffmpeg", 1)
	}
	if len(result.stdout) < 3 {
		return nil, NewError("ffmpeg no devolvió píxeles RGB para calcular la paleta", 1)
	}
	palettes, err := buildFallbackPalettes(result.stdout)
	if err != nil {
		return nil, NewError(fmt.Sprintf("Píxeles RGB inválidos: %v", err), 1)
	}
	return palettes, nil
}

func writePaletteFiles(cache string, palettes map[string]Palette) ([]string, error) {
	if err := os.MkdirAll(cache, 0o755); err != nil {
		return nil, NewError(fmt.Sprintf("No se pudo preparar la caché: %v", err), 1)
	}
	files := []string{}
	for _, style := range styles {
		target := filepath.Join(cache, "colors-wallpaper-"+style+".json")
		if err := AtomicWriteJSON(target, palettes[style]); err != nil {
			return nil, NewError(fmt.Sprintf("No se pudo escribir la paleta %s: %v", filepath.Base(target), err), 1)
		}
		files = append(files, target)
	}
	return files, nil
}

func writePaletteCache(cache, source, scheme string, swatches []string) (string, error) {
	if len(swatches) == 0 {
		return "", NewError("No se pudo escribir la paleta del fondo: faltan colores dominantes", 1)
	}
	target := filepath.Join(cache, "wallpaper-palette.json")
	payload := paletteCache{
		Source:    source,
		Scheme:    scheme,
		Swatches:  swatches,
		Version:   1,
		Timestamp: time.Now().UTC().Format(time.RFC3339),
	}
	if err := AtomicWriteJSON(target, payload); err != nil {
		return "", NewError(fmt.Sprintf("No se pudo escribir la paleta del fondo %s: %v", filepath.Base(target), err), 1)
	}
	return target, nil
}

func extractWallpaper(
	sourceArg string,
	extra []string,
	cache, scheme, matugenArg, ffmpegArg string,
) (extractResponse, error) {
	sourceArg = ResolveWeMediaSource(sourceArg)
	expanded := ExpandUser(sourceArg)
	source := expanded
	if abs, err := filepath.Abs(expanded); err == nil {
		source = abs
	}
	info, err := os.Stat(source)
	if err != nil {
		if os.IsNotExist(err) {
			return extractResponse{}, NewError(fmt.Sprintf("El archivo no existe: %s", source), 1)
		}
		return extractResponse{}, NewError(fmt.Sprintf("No se pudo leer el archivo: %v", err), 1)
	}
	if info.IsDir() || !info.Mode().IsRegular() {
		return extractResponse{}, NewError(fmt.Sprintf("La ruta no es un archivo: %s", source), 1)
	}
	suffix := strings.ToLower(pythonSuffix(source))
	kind, ok := extensionKinds[suffix]
	if !ok {
		label := suffix
		if label == "" {
			label = "(sin extensión)"
		}
		return extractResponse{}, NewError(fmt.Sprintf("Formato no soportado para extraer color: %s", label), 1)
	}
	if info.Size() > maxSourceBytes {
		return extractResponse{}, NewError(fmt.Sprintf("El archivo es demasiado grande (%d bytes)", info.Size()), 1)
	}
	if !schemePattern.MatchString(scheme) {
		return extractResponse{}, NewError(fmt.Sprintf("Esquema de matugen inválido: %s", scheme), 1)
	}
	if exists(cache) && !isDir(cache) {
		return extractResponse{}, NewError(fmt.Sprintf("La caché no es un directorio: %s", cache), 1)
	}
	ffmpeg := resolveTool(ffmpegArg, "ffmpeg")
	matugen := resolveTool(matugenArg, "matugen")

	temps := []string{}
	defer func() {
		for _, temp := range temps {
			_ = os.Remove(temp)
		}
	}()

	colorSource := source
	if kind == "animated" || kind == "video" {
		if ffmpeg == "" {
			return extractResponse{}, NewError(fmt.Sprintf("Se necesita ffmpeg para extraer un fotograma de %s", filepath.Base(source)), 1)
		}
		if err := os.MkdirAll(cache, 0o755); err != nil {
			return extractResponse{}, NewError(fmt.Sprintf("No se pudo crear la caché: %v", err), 1)
		}
		tmp, err := os.CreateTemp(cache, ".wallpaper-frame-*.png")
		if err != nil {
			return extractResponse{}, NewError(fmt.Sprintf("No se pudo crear la caché: %v", err), 1)
		}
		temps = append(temps, tmp.Name())
		framePath := tmp.Name()
		_ = tmp.Close()
		_ = os.Remove(framePath)
		if err := extractFrame(ffmpeg, source, framePath); err != nil {
			return extractResponse{}, err
		}
		colorSource = framePath
	}

	// Fusión de paletas: con fuentes extra (--with), cada vídeo/GIF extra se
	// resuelve a su fotograma fijo y todas las imágenes se componen en un
	// mosaico; matugen (o el fallback ffmpeg) extrae los colores dominantes
	// del conjunto, así la paleta del shell fusiona los mejores colores de
	// todos los fondos elegidos. Las fuentes irreconocibles se ignoran con
	// aviso, nunca tumban la extracción del fondo global.
	paletteKey := source
	colorSources := []string{colorSource}
	if len(extra) > 0 {
		if err := os.MkdirAll(cache, 0o755); err != nil {
			return extractResponse{}, NewError(fmt.Sprintf("No se pudo crear la caché: %v", err), 1)
		}
		keyParts := []string{sourceArg}
		for _, item := range extra {
			resolved := ResolveWeMediaSource(item)
			expanded := ExpandUser(resolved)
			abs := expanded
			if a, err := filepath.Abs(expanded); err == nil {
				abs = a
			}
			info, statErr := os.Stat(abs)
			if statErr != nil || info.IsDir() || !info.Mode().IsRegular() {
				fmt.Fprintf(os.Stderr, "wallpaper: --with ignorado (%s): no es un archivo\n", item)
				continue
			}
			if info.Size() > maxSourceBytes {
				fmt.Fprintf(os.Stderr, "wallpaper: --with ignorado (%s): excede el tamaño máximo\n", item)
				continue
			}
			extraKind, ok := extensionKinds[strings.ToLower(pythonSuffix(abs))]
			if !ok {
				fmt.Fprintf(os.Stderr, "wallpaper: --with ignorado (%s): formato no soportado\n", item)
				continue
			}
			img := abs
			if extraKind == "animated" || extraKind == "video" {
				if ffmpeg == "" {
					fmt.Fprintf(os.Stderr, "wallpaper: --with ignorado (%s): se necesita ffmpeg para su fotograma\n", item)
					continue
				}
				tmp, tmpErr := os.CreateTemp(cache, ".palette-frame-*.png")
				if tmpErr != nil {
					fmt.Fprintf(os.Stderr, "wallpaper: --with ignorado (%s): %v\n", item, tmpErr)
					continue
				}
				temps = append(temps, tmp.Name())
				_ = tmp.Close()
				_ = os.Remove(tmp.Name())
				if err := extractFrame(ffmpeg, abs, tmp.Name()); err != nil {
					fmt.Fprintf(os.Stderr, "wallpaper: --with ignorado (%s): %v\n", item, err)
					continue
				}
				img = tmp.Name()
			}
			colorSources = append(colorSources, img)
			keyParts = append(keyParts, item)
		}
		if len(colorSources) > 1 {
			paletteKey = strings.Join(keyParts, "|")
		}
		if len(colorSources) > 1 && ffmpeg != "" {
			mosaic, mosaicErr := os.CreateTemp(cache, ".palette-mosaic-*.png")
			if mosaicErr == nil {
				mosaicName := mosaic.Name()
				_ = mosaic.Close()
				_ = os.Remove(mosaicName)
				if err := composeMosaic(ffmpeg, colorSources, mosaicName); err == nil {
					temps = append(temps, mosaicName)
					colorSource = mosaicName
				} else {
					fmt.Fprintf(os.Stderr, "wallpaper: no se pudo componer el mosaico de la paleta, se usa sólo el fondo global: %v\n", err)
				}
			}
		}
	}

	palettes, swatches := tryMatugenWithSwatches(matugen, colorSource, scheme)
	if palettes == nil {
		palettes, err = fallbackFromFFmpeg(ffmpeg, colorSource)
		if err != nil {
			return extractResponse{}, err
		}
		swatches = swatchesFromPalette(palettes["material"])
	}
	if len(swatches) == 0 {
		swatches = swatchesFromPalette(palettes["material"])
	}
	files, err := writePaletteFiles(cache, palettes)
	if err != nil {
		return extractResponse{}, err
	}
	if _, err := writePaletteCache(cache, paletteKey, scheme, swatches); err != nil {
		return extractResponse{}, err
	}
	return extractResponse{
		Ok:       true,
		Source:   paletteKey,
		Scheme:   scheme,
		Palette:  palettes["material"],
		Swatches: swatches,
		Files:    files,
	}, nil
}

// composeMosaic compone N imágenes en un mosaico 1×2 / 2×2 (cada celda
// escalada a 256 px de ancho) para que la extracción de color vea todos los
// fondos elegidos a la vez. Requiere ffmpeg.
func composeMosaic(ffmpeg string, images []string, target string) error {
	if len(images) > 4 {
		// Más de 4 celdas no mejora la paleta y complica el xstack.
		images = images[:4]
	}
	if len(images) < 2 {
		return nil
	}
	command := []string{ffmpeg, "-y"}
	for _, img := range images {
		command = append(command, "-loop", "1", "-t", "1", "-i", img)
	}
	parts := make([]string, 0, len(images))
	labels := make([]string, 0, len(images))
	for i := range images {
		parts = append(parts, fmt.Sprintf("[%d:v]scale=256:-2[m%d]", i, i))
		labels = append(labels, fmt.Sprintf("[m%d]", i))
	}
	stack := "hstack=inputs=2"
	switch len(images) {
	case 3:
		stack = "xstack=inputs=3:layout=0_0|w0_0|0_h0"
	case 4:
		stack = "xstack=inputs=4:layout=0_0|w0_0|0_h0|w0_h0"
	}
	filter := strings.Join(parts, ";") + ";" + strings.Join(labels, "") + stack + "[out]"
	command = append(command, "-filter_complex", filter, "-map", "[out]", "-frames:v", "1", target)
	result := runCommand(command, matugenTimeout)
	if result == nil {
		return fmt.Errorf("ffmpeg no disponible")
	}
	if result.returncode != 0 {
		message := strings.TrimSpace(string(result.stderr))
		if message == "" {
			message = "ffmpeg falló sin diagnóstico"
		}
		return fmt.Errorf("%s", message)
	}
	return nil
}

func frameCacheValid(metaPath, framePath, source string, mtimeNs, size int64) bool {
	info, err := os.Stat(framePath)
	if err != nil || !info.Mode().IsRegular() || info.Size() <= 0 {
		return false
	}
	raw, err := os.ReadFile(metaPath)
	if err != nil {
		return false
	}
	var meta frameMeta
	if err := json.Unmarshal(raw, &meta); err != nil {
		return false
	}
	return meta.Source == source && meta.MtimeNs == mtimeNs && meta.Size == size
}

// FrameTargetFor devuelve la ruta donde Frame guarda el primer fotograma
// fijo de un GIF o vídeo, sin ejecutar ffmpeg ni escribir la caché. Para
// imágenes devuelve la propia ruta. Útil para --dry-run/--print-script.
func FrameTargetFor(sourceArg, cacheArg string) string {
	raw := strings.TrimSpace(sourceArg)
	if raw == "" {
		return ""
	}
	expanded := ExpandUser(raw)
	source := expanded
	if abs, err := filepath.Abs(expanded); err == nil {
		source = abs
	}
	kind, ok := extensionKinds[strings.ToLower(pythonSuffix(source))]
	if !ok {
		return ""
	}
	if kind == "image" {
		return source
	}
	cache := CacheDirFor(cacheArg)
	key := sha1Hex(realPath(source))
	ext := ".jpg"
	if kind == "animated" {
		ext = ".png"
	}
	return filepath.Join(cache, "wallpapers", "frames", key+ext)
}

// Frame devuelve una imagen fija con el primer fotograma de un GIF o vídeo.
// cacheArg acepta la caché literal como --cache (se resuelve igual que en CLI).
func Frame(sourceArg string, cacheArg string, ffmpegArg string) (FrameResult, error) {
	raw := strings.TrimSpace(sourceArg)
	if raw == "" {
		return FrameResult{}, NewError("Falta la ruta del wallpaper.", 2)
	}
	raw = ResolveWeMediaSource(raw)
	expanded := ExpandUser(raw)
	source := expanded
	if abs, err := filepath.Abs(expanded); err == nil {
		source = abs
	}
	info, err := os.Stat(source)
	if err != nil {
		return FrameResult{}, NewError(fmt.Sprintf("No se puede leer el wallpaper %s: %v", source, err), 1)
	}
	if info.IsDir() || !info.Mode().IsRegular() {
		return FrameResult{}, NewError(fmt.Sprintf("No es un archivo válido: %s", source), 1)
	}
	kind, ok := extensionKinds[strings.ToLower(pythonSuffix(source))]
	if !ok {
		suffix := pythonSuffix(source)
		if suffix == "" {
			suffix = filepath.Base(source)
		}
		return FrameResult{}, NewError(fmt.Sprintf("Formato de wallpaper no reconocido: %s", suffix), 1)
	}
	if kind == "image" {
		return FrameResult{
			Ok:     true,
			Source: source,
			Path:   source,
			Kind:   "image",
			Cached: false,
		}, nil
	}

	cache := CacheDirFor(cacheArg)
	realSource := realPath(source)
	key := sha1Hex(realSource)
	framesDir := filepath.Join(cache, "wallpapers", "frames")
	ext := ".jpg"
	if kind == "animated" {
		ext = ".png"
	}
	target := filepath.Join(framesDir, key+ext)
	meta := filepath.Join(framesDir, key+".json")
	mtimeNs := info.ModTime().UnixNano()
	size := info.Size()
	if frameCacheValid(meta, target, realSource, mtimeNs, size) {
		return FrameResult{
			Ok:     true,
			Source: source,
			Path:   target,
			Kind:   "image",
			Cached: true,
		}, nil
	}

	ffmpeg := resolveTool(ffmpegArg, "ffmpeg")
	if ffmpeg == "" {
		return FrameResult{}, NewError(fmt.Sprintf("Se necesita ffmpeg para extraer el primer fotograma de %s.", filepath.Base(source)), 1)
	}
	if err := os.MkdirAll(framesDir, 0o755); err != nil {
		return FrameResult{}, NewError(fmt.Sprintf("No se pudo preparar la caché de fotogramas: %v", err), 1)
	}
	tmp, err := os.CreateTemp(framesDir, "."+key+"-*"+ext)
	if err != nil {
		return FrameResult{}, NewError(fmt.Sprintf("No se pudo preparar la caché de fotogramas: %v", err), 1)
	}
	tmpPath := tmp.Name()
	_ = tmp.Close()
	defer func() { _ = os.Remove(tmpPath) }()

	command := []string{ffmpeg, "-y", "-i", source, "-frames:v", "1"}
	if kind == "video" {
		command = append(command, "-q:v", "2")
	}
	command = append(command, tmpPath)
	result := runCommand(command, ffmpegTimeout)
	tmpInfo, statErr := os.Stat(tmpPath)
	if result == nil || result.returncode != 0 || statErr != nil || tmpInfo.Size() <= 0 {
		return FrameResult{}, NewError(fmt.Sprintf("No se pudo extraer el primer fotograma del wallpaper %s con ffmpeg.", filepath.Base(source)), 1)
	}
	if err := os.Rename(tmpPath, target); err != nil {
		return FrameResult{}, NewError(fmt.Sprintf("No se pudo guardar el fotograma del wallpaper: %v", err), 1)
	}
	_ = AtomicWriteJSON(meta, frameMeta{
		Source:  realSource,
		MtimeNs: mtimeNs,
		Size:    size,
		Frame:   filepath.Base(target),
	})
	return FrameResult{
		Ok:     true,
		Source: source,
		Path:   target,
		Kind:   "image",
		Cached: false,
	}, nil
}

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------

type cliArgs struct {
	command     string
	positionals []string
	dirs        []string
	cache       string
	scheme      string
	matugen     string
	ffmpeg      string
	width       int
	fps         int
	// extract: fuentes extra (--with) para fusionar la paleta de colores.
	with []string

	// Opciones de online-search / online-download.
	source     string
	query      string
	dir        string
	sorting    string
	atleast    string
	ratios     string
	colors     string
	categories string
	purity     string
	apiKey     string
	page       int
	id         string
	url        string
	title      string
	quality    string

	// Opciones de Wallpaper Engine.
	workshop        string
	item            string
	screens         []string
	scaling         string
	engine          string
	assets          string
	pauseFullscreen bool
}

func parseCLI(argv []string) (cliArgs, error) {
	if len(argv) == 0 {
		return cliArgs{}, NewError("Se requiere un subcomando: scan, extract, frame, optimize, online-search o online-download.", 2)
	}
	result := cliArgs{command: argv[0], scheme: "scheme-tonal-spot", page: 1, quality: "best", pauseFullscreen: true, scaling: "fill", fps: 30}
	rest := argv[1:]
	switch result.command {
	case "online-search", "online-download":
		if err := parseOnlineCLI(&result, rest); err != nil {
			return cliArgs{}, err
		}
	case "we-scan", "we-render":
		if err := parseWeCLI(&result, rest); err != nil {
			return cliArgs{}, err
		}
	case "scan":
		for i := 0; i < len(rest); i++ {
			arg := rest[i]
			name, value, hasValue := cutOption(arg)
			switch name {
			case "--dir":
				if !hasValue {
					if i+1 >= len(rest) {
						return cliArgs{}, NewError("falta el valor de --dir", 2)
					}
					i++
					value = rest[i]
				}
				result.dirs = append(result.dirs, value)
			case "--cache":
				if !hasValue {
					if i+1 >= len(rest) {
						return cliArgs{}, NewError("falta el valor de --cache", 2)
					}
					i++
					value = rest[i]
				}
				result.cache = value
			default:
				return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
			}
		}
	case "extract", "frame", "optimize":
		for i := 0; i < len(rest); i++ {
			arg := rest[i]
			name, value, hasValue := cutOption(arg)
			if !strings.HasPrefix(arg, "-") {
				result.positionals = append(result.positionals, arg)
				continue
			}
			if name == "--cache" || name == "--scheme" || name == "--matugen" || name == "--ffmpeg" || name == "--width" || name == "--fps" || name == "--with" {
				if !hasValue {
					if i+1 >= len(rest) {
						return cliArgs{}, NewError(fmt.Sprintf("falta el valor de %s", name), 2)
					}
					i++
					value = rest[i]
				}
				switch name {
				case "--cache":
					result.cache = value
				case "--scheme":
					if result.command == "extract" {
						result.scheme = value
					} else {
						return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
					}
				case "--matugen":
					if result.command == "extract" {
						result.matugen = value
					} else {
						return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
					}
				case "--with":
					if result.command == "extract" {
						result.with = append(result.with, value)
					} else {
						return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
					}
				case "--ffmpeg":
					result.ffmpeg = value
				case "--width":
					if result.command != "optimize" {
						return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
					}
					width, convErr := strconv.Atoi(strings.TrimSpace(value))
					if convErr != nil {
						return cliArgs{}, NewError(fmt.Sprintf("ancho inválido: %s", value), 2)
					}
					result.width = width
				case "--fps":
					if result.command != "optimize" {
						return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
					}
					fps, convErr := strconv.Atoi(strings.TrimSpace(value))
					if convErr != nil {
						return cliArgs{}, NewError(fmt.Sprintf("fps inválido: %s", value), 2)
					}
					result.fps = fps
				}
				continue
			}
			return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
		}
		if len(result.positionals) == 0 {
			return cliArgs{}, NewError("falta el argumento source", 2)
		}
		if len(result.positionals) > 1 {
			return cliArgs{}, NewError("demasiados argumentos posicionales", 2)
		}
	default:
		return cliArgs{}, NewError(fmt.Sprintf("Subcomando desconocido: %s", result.command), 2)
	}
	return result, nil
}

func cutOption(arg string) (string, string, bool) {
	if !strings.HasPrefix(arg, "--") {
		return arg, "", false
	}
	if index := strings.Index(arg, "="); index >= 0 {
		return arg[:index], arg[index+1:], true
	}
	return arg, "", false
}

func cliOptionValue(rest []string, index *int, name, value string, hasValue bool) (string, error) {
	if hasValue {
		return value, nil
	}
	if *index+1 >= len(rest) {
		return "", NewError(fmt.Sprintf("falta el valor de %s", name), 2)
	}
	(*index)++
	return rest[*index], nil
}

func parseOnlineCLI(result *cliArgs, rest []string) error {
	search := result.command == "online-search"
	for i := 0; i < len(rest); i++ {
		arg := rest[i]
		if !strings.HasPrefix(arg, "--") {
			return NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
		}
		name, value, hasValue := cutOption(arg)
		value, err := cliOptionValue(rest, &i, name, value, hasValue)
		if err != nil {
			return err
		}
		if search {
			switch name {
			case "--source":
				result.source = value
			case "--query":
				result.query = value
			case "--page":
				page, convErr := strconv.Atoi(strings.TrimSpace(value))
				if convErr != nil || page < 1 {
					return NewError(fmt.Sprintf("página inválida: %s", value), 2)
				}
				result.page = page
			case "--dir":
				result.dir = value
			case "--sorting":
				result.sorting = value
			case "--atleast":
				result.atleast = value
			case "--ratios":
				result.ratios = value
			case "--colors":
				result.colors = value
			case "--categories":
				result.categories = value
			case "--purity":
				result.purity = value
			case "--api-key":
				result.apiKey = value
			default:
				return NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
			}
		} else {
			switch name {
			case "--source":
				result.source = value
			case "--id":
				result.id = value
			case "--url":
				result.url = value
			case "--title":
				result.title = value
			case "--dir":
				result.dir = value
			case "--quality":
				quality := strings.ToLower(strings.TrimSpace(value))
				if quality != "best" && quality != "light" {
					return NewError(fmt.Sprintf("calidad inválida: %s", value), 2)
				}
				result.quality = quality
			default:
				return NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
			}
		}
	}
	if strings.TrimSpace(result.source) == "" {
		return NewError("falta --source (wallhaven o motionbgs)", 2)
	}
	if !search && strings.TrimSpace(result.id) == "" {
		return NewError("falta --id para descargar", 2)
	}
	return nil
}

// RunCLI ejecuta el CLI y devuelve el código de salida.
func RunCLI(argv []string) int {
	args, err := parseCLI(argv)
	if err != nil {
		EmitError(err.Error())
		return err.(*Error).Code
	}
	var payload any
	var runErr error
	switch args.command {
	case "scan":
		cache := CacheDirFor(args.cache)
		payload = scanWallpapers(args.dirs, cache)
	case "extract":
		cache := CacheDirFor(args.cache)
		var response extractResponse
		response, runErr = extractWallpaper(
			args.positionals[0],
			args.with,
			cache,
			args.scheme,
			args.matugen,
			args.ffmpeg,
		)
		payload = response
	case "frame":
		var response FrameResult
		response, runErr = Frame(args.positionals[0], args.cache, args.ffmpeg)
		payload = response
	case "optimize":
		var response OptimizeResult
		response, runErr = Optimize(args.positionals[0], args.cache, args.ffmpeg, args.width, args.fps)
		payload = response
	case "online-search":
		var response onlineSearchResponse
		response, runErr = searchOnline(onlineOptions{
			Source:     args.source,
			Query:      args.query,
			Dir:        args.dir,
			Sorting:    args.sorting,
			AtLeast:    args.atleast,
			Ratios:     args.ratios,
			Colors:     args.colors,
			Categories: args.categories,
			Purity:     args.purity,
			APIKey:     args.apiKey,
			Page:       args.page,
		})
		payload = response
	case "online-download":
		var response onlineDownloadResponse
		response, runErr = downloadOnline(onlineOptions{
			Source:  args.source,
			ID:      args.id,
			URL:     args.url,
			Title:   args.title,
			Dir:     args.dir,
			Quality: args.quality,
		})
		payload = response
	case "we-scan":
		payload = WeScan(args.workshop, args.cache, args.ffmpeg)
	case "we-render":
		runErr = WeRender(args.item, args.screens, args.cache,
			args.scaling, args.fps, args.pauseFullscreen,
			args.engine, args.assets)
		payload = map[string]interface{}{"ok": true}
	}
	if runErr != nil {
		if controlled, ok := runErr.(*Error); ok {
			EmitError(controlled.Message)
			return controlled.Code
		}
		EmitError("Error inesperado: " + runErr.Error())
		return 1
	}
	EmitJSON(os.Stdout, payload)
	return 0
}
