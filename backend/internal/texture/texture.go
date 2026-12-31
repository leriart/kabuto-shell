package texture

import (
	"bytes"
	"encoding/json"
	"fmt"
	"image"
	stddraw "image/draw"
	"image/jpeg"
	"image/png"
	"math"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const (
	recipeVersion = "v4"

	defaultMaxTile  = 384
	defaultMaxImage = 1024
	defaultFPS      = 10
	// Presupuesto suficiente para reproducir clips habituales a la cadencia
	// elegida. Con sólo 24 celdas, un vídeo de 20 s se veía a 1,17 fps aunque
	// el atlas y el temporizador fuesen correctos.
	defaultMaxFrames = 240

	minMaxTile = 16
	maxMaxTile = 1024

	minMaxImage = 64
	maxMaxImage = 8192

	minFPS = 1
	maxFPS = 60

	minMaxFrames = 1
	maxMaxFrames = 240

	maxAtlasSide   = 8192
	maxAtlasPixels = 64 * 1024 * 1024

	maxCacheEntries = 32
	maxCacheBytes   = 128 * 1024 * 1024

	ffmpegTimeout = 120 * time.Second
)

// gifFFmpegFirstBytes es el umbral de tamaño a partir del cual un GIF se
// intenta primero con ffmpeg; por debajo se decodifica siempre en Go puro.
// Es variable (no constante) para poder rebajarlo en tests.
var gifFFmpegFirstBytes int64 = 8 << 20

// Options agrupa las opciones de preparación de una textura.
type Options struct {
	CacheRoot string
	MaxTile   int
	MaxImage  int
	FPS       int
	MaxFrames int
	FFmpeg    string
}

// Result es la línea JSON que consume el QML de la apariencia Textura.
type Result struct {
	Ok        bool   `json:"ok"`
	Source    string `json:"source"`
	Kind      string `json:"kind"`
	Cached    bool   `json:"cached"`
	Path      string `json:"path"`
	Atlas     bool   `json:"atlas"`
	Width     int    `json:"width"`
	Height    int    `json:"height"`
	Frames    int    `json:"frames"`
	FPS       int    `json:"fps"`
	Columns   int    `json:"columns"`
	Rows      int    `json:"rows"`
	HasAlpha  bool   `json:"hasAlpha"`
	Recipe    string `json:"recipe"`
	Optimized bool   `json:"optimized"`
	// Poster es la ruta del primer fotograma (poster.png), si existe. Es
	// informativo y retrocompatible: puede faltar en respuestas antiguas.
	Poster string `json:"poster,omitempty"`
	// DurationMs es la duración estimada de la animación en milisegundos
	// (0 si no aplica o si el cálculo no está disponible).
	DurationMs int `json:"durationMs,omitempty"`
}

type cliArgs struct {
	command   string
	source    string
	cache     string
	ffmpeg    string
	maxTile   int
	maxImage  int
	fps       int
	maxFrames int
	check     bool
}

func normalizeOptions(opts Options) Options {
	opts.MaxTile = clampOption(opts.MaxTile, defaultMaxTile, minMaxTile, maxMaxTile)
	opts.MaxImage = clampOption(opts.MaxImage, defaultMaxImage, minMaxImage, maxMaxImage)
	opts.FPS = clampOption(opts.FPS, defaultFPS, minFPS, maxFPS)
	opts.MaxFrames = clampOption(opts.MaxFrames, defaultMaxFrames, minMaxFrames, maxMaxFrames)
	return opts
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
	*index++
	return rest[*index], nil
}

func parseCLI(argv []string) (cliArgs, error) {
	if len(argv) == 0 {
		return cliArgs{}, NewError("falta el subcomando (prepare|poster)", 2)
	}
	commands := map[string]bool{"prepare": true, "poster": true}
	if !commands[argv[0]] {
		return cliArgs{}, NewError(fmt.Sprintf("Subcomando desconocido: %s", argv[0]), 2)
	}
	parsed := cliArgs{
		command:   argv[0],
		maxTile:   defaultMaxTile,
		maxImage:  defaultMaxImage,
		fps:       defaultFPS,
		maxFrames: defaultMaxFrames,
	}
	rest := argv[1:]
	for i := 0; i < len(rest); i++ {
		arg := rest[i]
		if arg == "--check" {
			// Sólo tiene sentido en prepare; en poster se ignora para que
			// la sintaxis sea uniforme.
			parsed.check = true
			continue
		}
		if strings.HasPrefix(arg, "--") {
			name, value, hasValue := cutOption(arg)
			if name == "--check" {
				// Forma --check=valor: se acepta como bandera presente.
				parsed.check = true
				continue
			}
			value, err := cliOptionValue(rest, &i, name, value, hasValue)
			if err != nil {
				return cliArgs{}, err
			}
			switch name {
			case "--cache":
				parsed.cache = value
			case "--ffmpeg":
				parsed.ffmpeg = value
			case "--max-tile", "--max-image", "--fps", "--max-frames":
				if strings.TrimSpace(value) == "" {
					return cliArgs{}, NewError(fmt.Sprintf("valor inválido para %s: %s", name, value), 2)
				}
				number, convErr := strconv.Atoi(strings.TrimSpace(value))
				if convErr != nil {
					return cliArgs{}, NewError(fmt.Sprintf("valor inválido para %s: %s", name, value), 2)
				}
				switch name {
				case "--max-tile":
					parsed.maxTile = number
				case "--max-image":
					parsed.maxImage = number
				case "--fps":
					parsed.fps = number
				case "--max-frames":
					parsed.maxFrames = number
				}
			default:
				return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
			}
			continue
		}
		if strings.TrimSpace(parsed.source) != "" {
			return cliArgs{}, NewError(fmt.Sprintf("argumento no reconocido: %s", arg), 2)
		}
		parsed.source = arg
	}
	if strings.TrimSpace(parsed.source) == "" {
		return cliArgs{}, NewError("falta la ruta de la textura", 2)
	}
	return parsed, nil
}

// RunCLI ejecuta el CLI y devuelve el código de salida.
func RunCLI(argv []string) int {
	args, err := parseCLI(argv)
	if err != nil {
		if controlled, ok := err.(*Error); ok {
			EmitError(controlled.Message)
			return controlled.Code
		}
		EmitError(err.Error())
		return 2
	}
	opts := Options{
		CacheRoot: args.cache,
		MaxTile:   args.maxTile,
		MaxImage:  args.maxImage,
		FPS:       args.fps,
		MaxFrames: args.maxFrames,
		FFmpeg:    args.ffmpeg,
	}
	var result Result
	if args.command == "poster" {
		result, err = Poster(args.source, opts)
	} else if args.check {
		result, err = CheckCached(args.source, opts)
	} else {
		result, err = Prepare(args.source, opts)
	}
	if err != nil {
		if controlled, ok := err.(*Error); ok {
			EmitError(controlled.Message)
			return controlled.Code
		}
		EmitError("Error inesperado: " + err.Error())
		return 1
	}
	EmitJSON(os.Stdout, result)
	return 0
}

func rejectRemote(raw string) error {
	lower := strings.ToLower(strings.TrimSpace(raw))
	if strings.HasPrefix(lower, "data:") || strings.Contains(lower, "://") || strings.HasPrefix(lower, "//") {
		return NewError(fmt.Sprintf("Solo se admiten archivos locales regulares, no URL: %s", raw), 1)
	}
	return nil
}

type sourceInfo struct {
	path    string
	info    os.FileInfo
	mtimeNs int64
	size    int64
}

func inspectSource(raw string) (sourceInfo, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return sourceInfo{}, NewError("falta la ruta de la textura", 2)
	}
	if err := rejectRemote(trimmed); err != nil {
		return sourceInfo{}, err
	}
	expanded := ExpandUser(trimmed)
	info, err := os.Stat(expanded)
	if err != nil {
		return sourceInfo{}, NewError(fmt.Sprintf("La textura no existe: %s", trimmed), 1)
	}
	if info.IsDir() {
		return sourceInfo{}, NewError(fmt.Sprintf("La textura no es un archivo regular: %s", trimmed), 1)
	}
	if !info.Mode().IsRegular() {
		return sourceInfo{}, NewError(fmt.Sprintf("La textura no es un archivo regular: %s", trimmed), 1)
	}
	resolved := realPath(expanded)
	return sourceInfo{
		path:    resolved,
		info:    info,
		mtimeNs: info.ModTime().UnixNano(),
		size:    info.Size(),
	}, nil
}

type formatInfo struct {
	class string // png, jpeg, gif, video, unsupported
	label string
}

func sniffFormat(path string) formatInfo {
	file, err := os.Open(path)
	if err != nil {
		return formatInfo{class: "unknown"}
	}
	defer file.Close()
	head := make([]byte, 48)
	n, _ := file.Read(head)
	data := head[:n]

	if len(data) >= 8 && bytes.Equal(data[:8], []byte{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a}) {
		return formatInfo{class: "png", label: "png"}
	}
	if len(data) >= 3 && data[0] == 0xff && data[1] == 0xd8 && data[2] == 0xff {
		return formatInfo{class: "jpeg", label: "jpeg"}
	}
	if len(data) >= 6 && (bytes.HasPrefix(data, []byte("GIF87a")) || bytes.HasPrefix(data, []byte("GIF89a"))) {
		return formatInfo{class: "gif", label: "gif"}
	}
	if len(data) >= 12 && bytes.HasPrefix(data, []byte("RIFF")) {
		sub := string(data[8:12])
		switch sub {
		case "WEBP":
			return formatInfo{class: "unsupported", label: "webp"}
		case "AVI ":
			return formatInfo{class: "video", label: "avi"}
		}
	}
	if len(data) >= 12 && bytes.Equal(data[4:8], []byte("ftyp")) {
		brands := make([]string, 0, 4)
		brands = append(brands, string(data[8:12]))
		for offset := 16; offset+4 <= len(data); offset += 4 {
			brands = append(brands, string(data[offset:offset+4]))
		}
		imageBrand := false
		for _, brand := range brands {
			switch brand {
			case "avif", "avis", "heic", "heix", "mif1", "msf1", "av01":
				imageBrand = true
			}
		}
		if imageBrand {
			return formatInfo{class: "unsupported", label: "avif"}
		}
		return formatInfo{class: "video", label: "mp4"}
	}
	if len(data) >= 4 && bytes.Equal(data[:4], []byte{0x1a, 0x45, 0xdf, 0xa3}) {
		return formatInfo{class: "video", label: "matroska"}
	}
	if len(data) >= 6 && (bytes.HasPrefix(data, []byte("II*\x00")) || bytes.HasPrefix(data, []byte("MM\x00*"))) {
		return formatInfo{class: "unsupported", label: "tiff"}
	}
	if len(data) >= 2 && data[0] == 'B' && data[1] == 'M' {
		return formatInfo{class: "unsupported", label: "bmp"}
	}
	if len(data) >= 4 && bytes.Equal(data[:4], []byte("OggS")) {
		if extension(path) == ".ogv" {
			return formatInfo{class: "video", label: "ogv"}
		}
	}

	ext := extension(path)
	switch ext {
	case ".png":
		return formatInfo{class: "png", label: "png"}
	case ".jpg", ".jpeg":
		return formatInfo{class: "jpeg", label: "jpeg"}
	case ".gif":
		return formatInfo{class: "gif", label: "gif"}
	case ".mp4", ".m4v", ".mov", ".webm", ".mkv", ".avi", ".ogv", ".mpg", ".mpeg", ".ts", ".3gp", ".flv", ".wmv":
		return formatInfo{class: "video", label: strings.TrimPrefix(ext, ".")}
	case ".webp", ".avif", ".bmp", ".tif", ".tiff", ".heic", ".ico", ".svg":
		return formatInfo{class: "unsupported", label: strings.TrimPrefix(ext, ".")}
	default:
		return formatInfo{class: "unknown", label: ext}
	}
}

func fallbackOriginal(source sourceInfo, kind string) Result {
	if kind == "" {
		kind = "image"
	}
	return Result{
		Ok:        true,
		Source:    source.path,
		Kind:      kind,
		Cached:    false,
		Path:      source.path,
		Atlas:     false,
		Width:     0,
		Height:    0,
		Frames:    1,
		FPS:       0,
		Columns:   1,
		Rows:      1,
		HasAlpha:  false,
		Recipe:    recipeVersion,
		Optimized: false,
	}
}

type cacheMeta struct {
	Recipe    string `json:"recipe"`
	Source    string `json:"source"`
	MtimeNs   int64  `json:"mtime_ns"`
	Size      int64  `json:"size"`
	MaxTile   int    `json:"max_tile"`
	MaxImage  int    `json:"max_image"`
	FPSOption int    `json:"fps_option"`
	MaxFrames int    `json:"max_frames"`
	Kind      string `json:"kind"`
	File      string `json:"file"`
	Atlas     bool   `json:"atlas"`
	Width     int    `json:"width"`
	Height    int    `json:"height"`
	Frames    int    `json:"frames"`
	FPS       int    `json:"fps"`
	Columns   int    `json:"columns"`
	Rows      int    `json:"rows"`
	HasAlpha  bool   `json:"has_alpha"`
	Optimized bool   `json:"optimized"`
	// PosterFile y DurationMs son aditivos y opcionales: su ausencia en un
	// meta.json antiguo no invalida la entrada.
	PosterFile string `json:"poster_file,omitempty"`
	DurationMs int    `json:"duration_ms,omitempty"`
}

// posterMeta es el metadato del primer fotograma cacheado por Poster.
// No sustituye a meta.json: convive con él en la misma entrada.
type posterMeta struct {
	Source  string `json:"source"`
	MtimeNs int64  `json:"mtime_ns"`
	Size    int64  `json:"size"`
	MaxTile int    `json:"max_tile"`
	Recipe  string `json:"recipe"`
}

type produced struct {
	file       string
	data       []byte
	kind       string
	atlas      bool
	width      int
	height     int
	frames     int
	fps        int
	columns    int
	rows       int
	hasAlpha   bool
	optimized  bool
	durationMs int
}

func cacheKey(source sourceInfo, opts Options) string {
	payload := fmt.Sprintf("%s|%s|%d|%d|tile=%d|image=%d|fps=%d|frames=%d",
		recipeVersion, source.path, source.mtimeNs, source.size,
		opts.MaxTile, opts.MaxImage, opts.FPS, opts.MaxFrames)
	return sha1Hex(payload)
}

func loadCached(entryDir, metaPath string, source sourceInfo, opts Options) (Result, bool) {
	if !isFile(metaPath) {
		return Result{}, false
	}
	raw, err := os.ReadFile(metaPath)
	if err != nil {
		return Result{}, false
	}
	var meta cacheMeta
	if err := json.Unmarshal(raw, &meta); err != nil {
		return Result{}, false
	}
	if meta.Recipe != recipeVersion || meta.Source != source.path ||
		meta.MtimeNs != source.mtimeNs || meta.Size != source.size ||
		meta.MaxTile != opts.MaxTile || meta.MaxImage != opts.MaxImage ||
		meta.FPSOption != opts.FPS || meta.MaxFrames != opts.MaxFrames {
		return Result{}, false
	}
	if meta.File == "" || filepath.Base(meta.File) != meta.File {
		return Result{}, false
	}
	target := filepath.Join(entryDir, meta.File)
	if !isFile(target) {
		return Result{}, false
	}
	// Renovar el mtime del meta para la poda LRU.
	now := time.Now()
	_ = os.Chtimes(metaPath, now, now)
	return Result{
		Ok:         true,
		Source:     source.path,
		Kind:       meta.Kind,
		Cached:     true,
		Path:       target,
		Atlas:      meta.Atlas,
		Width:      meta.Width,
		Height:     meta.Height,
		Frames:     meta.Frames,
		FPS:        meta.FPS,
		Columns:    meta.Columns,
		Rows:       meta.Rows,
		HasAlpha:   meta.HasAlpha,
		Recipe:     recipeVersion,
		Optimized:  meta.Optimized,
		Poster:     posterPathFor(entryDir, meta.PosterFile),
		DurationMs: meta.DurationMs,
	}, true
}

// posterPathFor resuelve el poster dentro de una entrada: primero el nombre
// registrado en meta.json (poster_file) y, si no, el poster.png canónico.
// Devuelve "" si no hay poster; nunca invalida la entrada por su ausencia.
func posterPathFor(entryDir, metaPoster string) string {
	if metaPoster != "" && filepath.Base(metaPoster) == metaPoster {
		candidate := filepath.Join(entryDir, metaPoster)
		if isFile(candidate) {
			return candidate
		}
	}
	candidate := filepath.Join(entryDir, "poster.png")
	if isFile(candidate) {
		return candidate
	}
	return ""
}

func acquireDirLock(dir string) (*os.File, error) {
	handle, err := os.Open(dir)
	if err != nil {
		return nil, err
	}
	if err := syscall.Flock(int(handle.Fd()), syscall.LOCK_EX); err != nil {
		_ = handle.Close()
		return nil, err
	}
	return handle, nil
}

func releaseDirLock(handle *os.File) {
	if handle == nil {
		return
	}
	_ = syscall.Flock(int(handle.Fd()), syscall.LOCK_UN)
	_ = handle.Close()
}

// Prepare genera o reutiliza la textura cacheada para source.
func Prepare(sourceArg string, rawOpts Options) (Result, error) {
	source, err := inspectSource(sourceArg)
	if err != nil {
		return Result{}, err
	}
	opts := normalizeOptions(rawOpts)
	format := sniffFormat(source.path)
	ffmpeg := resolveTool(opts.FFmpeg, "ffmpeg")

	switch format.class {
	case "unknown":
		label := format.label
		if label == "" {
			label = "(sin extensión)"
		}
		return Result{}, NewError(fmt.Sprintf("Formato no soportado para textura: %s", label), 1)
	case "video":
		if ffmpeg == "" {
			return Result{}, NewError("Se necesita ffmpeg para preparar texturas de vídeo", 1)
		}
	case "unsupported":
		if ffmpeg == "" {
			return fallbackOriginal(source, "image"), nil
		}
	}

	cacheRoot := CacheDirFor(opts.CacheRoot)
	texturesDir := filepath.Join(cacheRoot, "textures")
	entryDir := filepath.Join(texturesDir, cacheKey(source, opts))
	if err := os.MkdirAll(entryDir, 0o755); err != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo crear la caché de texturas: %v", err), 1)
	}
	lock, err := acquireDirLock(entryDir)
	if err != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo bloquear la caché de texturas: %v", err), 1)
	}
	defer releaseDirLock(lock)

	metaPath := filepath.Join(entryDir, "meta.json")
	if cached, ok := loadCached(entryDir, metaPath, source, opts); ok {
		pruneCache(texturesDir, entryDir)
		return cached, nil
	}

	var item produced
	switch format.class {
	case "png", "jpeg":
		item, err = processStillFile(source.path, opts)
		if err != nil {
			// Una imagen corrupta no rompe la shell: se usa el original.
			return fallbackOriginal(source, "image"), nil
		}
	case "gif":
		item, err = processGIFFile(source.path, opts, ffmpeg, entryDir)
		if err != nil {
			if controlled, ok := err.(*Error); ok {
				return Result{}, controlled
			}
			return Result{}, NewError(fmt.Sprintf("No se pudo preparar el GIF %s: %v", filepath.Base(source.path), err), 1)
		}
	case "unsupported":
		img, convErr := extractStillWithFFmpeg(source.path, ffmpeg, opts)
		if convErr != nil || img == nil {
			return fallbackOriginal(source, "image"), nil
		}
		item, err = processStillImage(img, opts)
		if err != nil {
			return fallbackOriginal(source, "image"), nil
		}
	case "video":
		item, err = processVideoFile(source.path, ffmpeg, opts, entryDir)
		if err != nil {
			return Result{}, NewError(fmt.Sprintf("No se pudo preparar la textura de vídeo %s con ffmpeg", filepath.Base(source.path)), 1)
		}
	default:
		return Result{}, NewError(fmt.Sprintf("Formato no soportado para textura: %s", format.label), 1)
	}

	target := filepath.Join(entryDir, item.file)
	if err := writeFileAtomic(target, item.data); err != nil {
		_ = os.Remove(metaPath)
		return Result{}, NewError(fmt.Sprintf("No se pudo guardar la textura en caché: %v", err), 1)
	}
	meta := cacheMeta{
		Recipe:     recipeVersion,
		Source:     source.path,
		MtimeNs:    source.mtimeNs,
		Size:       source.size,
		MaxTile:    opts.MaxTile,
		MaxImage:   opts.MaxImage,
		FPSOption:  opts.FPS,
		MaxFrames:  opts.MaxFrames,
		Kind:       item.kind,
		File:       item.file,
		Atlas:      item.atlas,
		Width:      item.width,
		Height:     item.height,
		Frames:     item.frames,
		FPS:        item.fps,
		Columns:    item.columns,
		Rows:       item.rows,
		HasAlpha:   item.hasAlpha,
		Optimized:  item.optimized,
		DurationMs: item.durationMs,
	}
	if poster := filepath.Join(entryDir, "poster.png"); isFile(poster) {
		meta.PosterFile = "poster.png"
	}
	if err := AtomicWriteJSON(metaPath, meta); err != nil {
		_ = os.Remove(target)
		_ = os.Remove(metaPath)
		return Result{}, NewError(fmt.Sprintf("No se pudo guardar los metadatos de la textura: %v", err), 1)
	}
	pruneCache(texturesDir, entryDir)
	return Result{
		Ok:         true,
		Source:     source.path,
		Kind:       item.kind,
		Cached:     false,
		Path:       target,
		Atlas:      item.atlas,
		Width:      item.width,
		Height:     item.height,
		Frames:     item.frames,
		FPS:        item.fps,
		Columns:    item.columns,
		Rows:       item.rows,
		HasAlpha:   item.hasAlpha,
		Recipe:     recipeVersion,
		Optimized:  item.optimized,
		Poster:     posterPathFor(entryDir, meta.PosterFile),
		DurationMs: item.durationMs,
	}, nil
}

// CheckCached devuelve el resultado cacheado sin decodificar nada. Si no
// hay hit devuelve un error controlado (exit 1).
func CheckCached(sourceArg string, rawOpts Options) (Result, error) {
	source, err := inspectSource(sourceArg)
	if err != nil {
		return Result{}, err
	}
	opts := normalizeOptions(rawOpts)
	cacheRoot := CacheDirFor(opts.CacheRoot)
	entryDir := filepath.Join(cacheRoot, "textures", cacheKey(source, opts))
	if !isFile(filepath.Join(entryDir, "meta.json")) {
		return Result{}, NewError("sin caché", 1)
	}
	// Lock compartido en el propio directorio de la entrada: espera a que
	// termine una preparación en curso pero no decodifica.
	lock, err := acquireDirLock(entryDir)
	if err != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo bloquear la caché de texturas: %v", err), 1)
	}
	defer releaseDirLock(lock)
	if cached, ok := loadCached(entryDir, filepath.Join(entryDir, "meta.json"), source, opts); ok {
		return cached, nil
	}
	return Result{}, NewError("sin caché", 1)
}

// Poster genera (o reutiliza) el primer fotograma reducido de la textura.
// Usa la misma entrada de caché que Prepare (misma clave y directorio) pero
// escribe poster.png/poster.json sin pisar meta.json.
func Poster(sourceArg string, rawOpts Options) (Result, error) {
	source, err := inspectSource(sourceArg)
	if err != nil {
		return Result{}, err
	}
	opts := normalizeOptions(rawOpts)
	format := sniffFormat(source.path)
	ffmpeg := resolveTool(opts.FFmpeg, "ffmpeg")

	switch format.class {
	case "unknown":
		label := format.label
		if label == "" {
			label = "(sin extensión)"
		}
		return Result{}, NewError(fmt.Sprintf("Formato no soportado para textura: %s", label), 1)
	case "video":
		if ffmpeg == "" {
			return Result{}, NewError("Se necesita ffmpeg para preparar texturas de vídeo", 1)
		}
	}

	cacheRoot := CacheDirFor(opts.CacheRoot)
	texturesDir := filepath.Join(cacheRoot, "textures")
	entryDir := filepath.Join(texturesDir, cacheKey(source, opts))
	if err := os.MkdirAll(entryDir, 0o755); err != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo crear la caché de texturas: %v", err), 1)
	}
	lock, err := acquireDirLock(entryDir)
	if err != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo bloquear la caché de texturas: %v", err), 1)
	}
	defer releaseDirLock(lock)

	posterPath := filepath.Join(entryDir, "poster.png")
	posterMetaPath := filepath.Join(entryDir, "poster.json")
	if posterHit(entryDir, source, opts) {
		now := time.Now()
		_ = os.Chtimes(posterMetaPath, now, now)
		pruneCache(texturesDir, entryDir)
		return Result{
			Ok:         true,
			Source:     source.path,
			Kind:       "image",
			Cached:     true,
			Path:       posterPath,
			Atlas:      false,
			Frames:     1,
			FPS:        0,
			Columns:    1,
			Rows:       1,
			Recipe:     recipeVersion,
			Optimized:  false,
			Poster:     posterPath,
			DurationMs: 0,
		}, nil
	}

	// El primer fotograma compuesto/reducido, escalado a MaxTile.
	img, convErr := posterFirstFrame(source, format.class, ffmpeg, opts)
	if convErr != nil || img == nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo extraer el primer fotograma de %s", filepath.Base(source.path)), 1)
	}
	tileWidth, tileHeight := scaleDims(img.Bounds().Dx(), img.Bounds().Dy(), opts.MaxTile)
	if tileWidth != img.Bounds().Dx() || tileHeight != img.Bounds().Dy() {
		img = resizeRGBA(img, tileWidth, tileHeight)
	}
	data, encErr := encodePNG(img)
	if encErr != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo codificar el poster de %s: %v", filepath.Base(source.path), encErr), 1)
	}
	if err := writeFileAtomic(posterPath, data); err != nil {
		return Result{}, NewError(fmt.Sprintf("No se pudo guardar el poster en caché: %v", err), 1)
	}
	meta := posterMeta{
		Source:  source.path,
		MtimeNs: source.mtimeNs,
		Size:    source.size,
		MaxTile: opts.MaxTile,
		Recipe:  recipeVersion,
	}
	if err := AtomicWriteJSON(posterMetaPath, meta); err != nil {
		_ = os.Remove(posterPath)
		return Result{}, NewError(fmt.Sprintf("No se pudo guardar los metadatos del poster: %v", err), 1)
	}
	pruneCache(texturesDir, entryDir)
	return Result{
		Ok:         true,
		Source:     source.path,
		Kind:       "image",
		Cached:     false,
		Path:       posterPath,
		Atlas:      false,
		Frames:     1,
		FPS:        0,
		Columns:    1,
		Rows:       1,
		Recipe:     recipeVersion,
		Optimized:  false,
		Poster:     posterPath,
		DurationMs: 0,
	}, nil
}

func posterHit(entryDir string, source sourceInfo, opts Options) bool {
	posterPath := filepath.Join(entryDir, "poster.png")
	posterMetaPath := filepath.Join(entryDir, "poster.json")
	if !isFile(posterPath) || !isFile(posterMetaPath) {
		return false
	}
	raw, err := os.ReadFile(posterMetaPath)
	if err != nil {
		return false
	}
	var meta posterMeta
	if err := json.Unmarshal(raw, &meta); err != nil {
		return false
	}
	return meta.Recipe == recipeVersion && meta.Source == source.path &&
		meta.MtimeNs == source.mtimeNs && meta.Size == source.size &&
		meta.MaxTile == opts.MaxTile
}

// posterFirstFrame obtiene el primer fotograma ya listo para escalar a
// MaxTile: GIF compuesto en Go puro; PNG/JPEG decodificados; vídeo e
// imagen no soportada con un único fotograma de ffmpeg.
func posterFirstFrame(source sourceInfo, class, ffmpeg string, opts Options) (*image.RGBA, error) {
	switch class {
	case "png", "jpeg":
		data, err := os.ReadFile(source.path)
		if err != nil {
			return nil, err
		}
		img, err := decodePNGBytes(data)
		if err != nil {
			img, err = decodeJPEGBytes(data)
		}
		if err != nil || img == nil {
			return nil, fmt.Errorf("imagen no decodificable")
		}
		return img, nil
	case "gif":
		return posterFromGIF(source.path)
	case "video", "unsupported":
		if ffmpeg == "" {
			return nil, fmt.Errorf("se necesita ffmpeg para el poster de %s", class)
		}
		return extractStillWithFFmpeg(source.path, ffmpeg, opts)
	default:
		return nil, fmt.Errorf("formato sin poster: %s", class)
	}
}

// pruneCache elimina entradas antiguas para respetar los límites LRU simples.
func pruneCache(texturesDir, current string) {
	entries, err := os.ReadDir(texturesDir)
	if err != nil {
		return
	}
	type cacheEntry struct {
		path    string
		size    int64
		modTime time.Time
	}
	items := make([]cacheEntry, 0, len(entries))
	totalSize := int64(0)
	for _, entry := range entries {
		if !entry.IsDir() || strings.HasPrefix(entry.Name(), ".") {
			continue
		}
		dir := filepath.Join(texturesDir, entry.Name())
		size := int64(0)
		newest := time.Time{}
		_ = filepath.Walk(dir, func(path string, info os.FileInfo, walkErr error) error {
			if walkErr != nil || info == nil {
				return nil
			}
			if !info.IsDir() {
				size += info.Size()
				if info.ModTime().After(newest) {
					newest = info.ModTime()
				}
			}
			return nil
		})
		if newest.IsZero() {
			if info, statErr := entry.Info(); statErr == nil {
				newest = info.ModTime()
			}
		}
		items = append(items, cacheEntry{path: dir, size: size, modTime: newest})
		totalSize += size
	}
	if len(items) <= maxCacheEntries && totalSize <= maxCacheBytes {
		return
	}
	sort.Slice(items, func(i, j int) bool {
		return items[i].modTime.Before(items[j].modTime)
	})
	count := len(items)
	for _, item := range items {
		if count <= maxCacheEntries && totalSize <= maxCacheBytes {
			break
		}
		if item.path == current {
			continue
		}
		if removeEntryLocked(item.path) {
			count--
			totalSize -= item.size
		}
	}
}

func removeEntryLocked(dir string) bool {
	handle, err := os.Open(dir)
	if err != nil {
		return false
	}
	defer handle.Close()
	if err := syscall.Flock(int(handle.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		return false
	}
	defer func() { _ = syscall.Flock(int(handle.Fd()), syscall.LOCK_UN) }()
	if err := os.RemoveAll(dir); err != nil {
		return false
	}
	return true
}

// scaleDims calcula el tamaño escalado sin ampliar ni superar limit.
func scaleDims(width, height, limit int) (int, int) {
	if width <= 0 || height <= 0 || limit <= 0 {
		return width, height
	}
	maxSide := width
	if height > maxSide {
		maxSide = height
	}
	if maxSide <= limit {
		return width, height
	}
	scale := float64(limit) / float64(maxSide)
	newWidth := int(math.Round(float64(width) * scale))
	newHeight := int(math.Round(float64(height) * scale))
	if newWidth < 1 {
		newWidth = 1
	}
	if newHeight < 1 {
		newHeight = 1
	}
	return newWidth, newHeight
}

func pixelHasAlpha(rgba *image.RGBA) bool {
	if rgba == nil {
		return false
	}
	for y := 0; y < rgba.Bounds().Dy(); y++ {
		row := rgba.Pix[y*rgba.Stride:]
		for x := 0; x < rgba.Bounds().Dx(); x++ {
			if row[x*4+3] < 255 {
				return true
			}
		}
	}
	return false
}

func toRGBA(src image.Image) *image.RGBA {
	if src == nil {
		return nil
	}
	bounds := src.Bounds()
	dst := image.NewRGBA(image.Rect(0, 0, bounds.Dx(), bounds.Dy()))
	stddraw.Draw(dst, dst.Bounds(), src, bounds.Min, stddraw.Src)
	return dst
}

func resizeRGBA(src *image.RGBA, dstWidth, dstHeight int) *image.RGBA {
	if src == nil {
		return nil
	}
	sw := src.Bounds().Dx()
	sh := src.Bounds().Dy()
	if sw == dstWidth && sh == dstHeight {
		return src
	}
	dst := image.NewRGBA(image.Rect(0, 0, dstWidth, dstHeight))
	if sw <= 0 || sh <= 0 || dstWidth <= 0 || dstHeight <= 0 {
		return dst
	}
	for y := 0; y < dstHeight; y++ {
		sy := (float64(y)+0.5)*float64(sh)/float64(dstHeight) - 0.5
		y0 := int(math.Floor(sy))
		ty := sy - float64(y0)
		if y0 < 0 {
			y0 = 0
			ty = 0
		}
		y1 := y0 + 1
		if y1 >= sh {
			y1 = sh - 1
		}
		for x := 0; x < dstWidth; x++ {
			sx := (float64(x)+0.5)*float64(sw)/float64(dstWidth) - 0.5
			x0 := int(math.Floor(sx))
			tx := sx - float64(x0)
			if x0 < 0 {
				x0 = 0
				tx = 0
			}
			x1 := x0 + 1
			if x1 >= sw {
				x1 = sw - 1
			}
			c00 := src.RGBAAt(x0, y0)
			c10 := src.RGBAAt(x1, y0)
			c01 := src.RGBAAt(x0, y1)
			c11 := src.RGBAAt(x1, y1)
			w00 := (1 - tx) * (1 - ty)
			w10 := tx * (1 - ty)
			w01 := (1 - tx) * ty
			w11 := tx * ty
			r := float64(c00.R)*w00 + float64(c10.R)*w10 + float64(c01.R)*w01 + float64(c11.R)*w11
			g := float64(c00.G)*w00 + float64(c10.G)*w10 + float64(c01.G)*w01 + float64(c11.G)*w11
			b := float64(c00.B)*w00 + float64(c10.B)*w10 + float64(c01.B)*w01 + float64(c11.B)*w11
			a := float64(c00.A)*w00 + float64(c10.A)*w10 + float64(c01.A)*w01 + float64(c11.A)*w11
			offset := y*dst.Stride + x*4
			dst.Pix[offset] = clampByte(r)
			dst.Pix[offset+1] = clampByte(g)
			dst.Pix[offset+2] = clampByte(b)
			dst.Pix[offset+3] = clampByte(a)
		}
	}
	return dst
}

func clampByte(value float64) uint8 {
	if value <= 0 {
		return 0
	}
	if value >= 255 {
		return 255
	}
	return uint8(math.Round(value))
}

func encodePNG(rgba *image.RGBA) ([]byte, error) {
	var buffer bytes.Buffer
	if err := png.Encode(&buffer, rgba); err != nil {
		return nil, err
	}
	return buffer.Bytes(), nil
}

func decodePNGBytes(data []byte) (*image.RGBA, error) {
	img, err := png.Decode(bytes.NewReader(data))
	if err != nil {
		return nil, err
	}
	return toRGBA(img), nil
}

func decodeJPEGBytes(data []byte) (*image.RGBA, error) {
	img, err := jpeg.Decode(bytes.NewReader(data))
	if err != nil {
		return nil, err
	}
	return toRGBA(img), nil
}

func processStillFile(path string, opts Options) (produced, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return produced{}, err
	}
	ext := extension(path)
	var img *image.RGBA
	switch ext {
	case ".jpg", ".jpeg":
		img, err = decodeJPEGBytes(data)
		if err != nil {
			img, err = decodePNGBytes(data)
		}
	default:
		// El sniff de magic decide entre PNG/JPEG; probar ambos sin depender
		// de la extensión real.
		img, err = decodePNGBytes(data)
		if err != nil {
			img, err = decodeJPEGBytes(data)
		}
	}
	if err != nil || img == nil {
		return produced{}, fmt.Errorf("imagen no decodificable")
	}
	return processStillImage(img, opts)
}

func processStillImage(img *image.RGBA, opts Options) (produced, error) {
	if img == nil || img.Bounds().Dx() <= 0 || img.Bounds().Dy() <= 0 {
		return produced{}, fmt.Errorf("imagen vacía")
	}
	hasAlpha := pixelHasAlpha(img)
	w, h := img.Bounds().Dx(), img.Bounds().Dy()
	dw, dh := scaleDims(w, h, opts.MaxImage)
	if dw != w || dh != h {
		img = resizeRGBA(img, dw, dh)
	}
	data, err := encodePNG(img)
	if err != nil {
		return produced{}, err
	}
	return produced{
		file:      "image.png",
		data:      data,
		kind:      "image",
		atlas:     false,
		width:     dw,
		height:    dh,
		frames:    1,
		fps:       0,
		columns:   1,
		rows:      1,
		hasAlpha:  hasAlpha,
		optimized: true,
	}, nil
}

func extractStillWithFFmpeg(source, ffmpeg string, opts Options) (*image.RGBA, error) {
	tempDir, err := os.MkdirTemp("", "kabuto-texture-still-*")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(tempDir)
	target := filepath.Join(tempDir, "frame.png")
	// El póster es sólo una vista previa reducida: escalar dentro de ffmpeg
	// evita decodificar y subir un fotograma 4K/8K completo para descartarlo.
	// En imágenes aún no se conoce MaxImage aquí, así que MaxTile (384) es el
	// límite seguro también para ese primer fotograma.
	filter := fmt.Sprintf("scale='min(%d,iw)':-2:flags=lanczos", maxInt(opts.MaxTile, 64))
	command := []string{
		ffmpeg,
		"-y",
		"-hide_banner",
		"-loglevel", "error",
		"-threads", "2",
		"-i", source,
		"-an",
		"-sn",
		"-dn",
		"-vf", filter,
		"-frames:v", "1",
		"-threads", "2",
		"-f", "image2",
		target,
	}
	result := runCommand(command, ffmpegTimeout)
	if result == nil || result.returncode != 0 || !isFile(target) {
		return nil, fmt.Errorf("ffmpeg no pudo convertir la imagen")
	}
	raw, err := os.ReadFile(target)
	if err != nil {
		return nil, err
	}
	return decodePNGBytes(raw)
}

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func atlasLayout(frames int) (int, int) {
	if frames < 1 {
		frames = 1
	}
	columns := int(math.Ceil(math.Sqrt(float64(frames))))
	if columns < 1 {
		columns = 1
	}
	rows := (frames + columns - 1) / columns
	return columns, rows
}

// atlasFrameLimit calcula cuántas celdas caben en los límites del atlas.
func atlasFrameLimit(tileWidth, tileHeight, framesCap int) int {
	if framesCap < 1 {
		framesCap = 1
	}
	if tileWidth <= 0 || tileHeight <= 0 {
		return 1
	}
	for frames := framesCap; frames >= 1; frames-- {
		columns, rows := atlasLayout(frames)
		if int64(columns)*int64(tileWidth) > maxAtlasSide ||
			int64(rows)*int64(tileHeight) > maxAtlasSide {
			continue
		}
		pixels := int64(columns) * int64(rows) * int64(tileWidth) * int64(tileHeight)
		if pixels > maxAtlasPixels {
			continue
		}
		return frames
	}
	return 1
}

func buildAtlas(frames []*image.RGBA, width, height int) (*image.RGBA, int, int, error) {
	if len(frames) == 0 || width <= 0 || height <= 0 {
		return nil, 0, 0, fmt.Errorf("atlas vacío")
	}
	columns, rows := atlasLayout(len(frames))
	atlas := image.NewRGBA(image.Rect(0, 0, columns*width, rows*height))
	for index, frame := range frames {
		column := index % columns
		row := index / columns
		rect := image.Rect(column*width, row*height, (column+1)*width, (row+1)*height)
		copyRGBA(atlas, rect.Min, frame)
	}
	return atlas, columns, rows, nil
}

func copyRGBA(dst *image.RGBA, at image.Point, src *image.RGBA) {
	sb := src.Bounds()
	for y := 0; y < sb.Dy(); y++ {
		srcRow := src.Pix[y*src.Stride : y*src.Stride+sb.Dx()*4]
		dstOffset := (at.Y+y)*dst.Stride + at.X*4
		copy(dst.Pix[dstOffset:dstOffset+sb.Dx()*4], srcRow)
	}
}

func processGIFFile(path string, opts Options, ffmpeg, entryDir string) (produced, error) {
	isLargeGIF := false
	if info, statErr := os.Stat(path); statErr == nil {
		isLargeGIF = info.Size() > gifFFmpegFirstBytes
	}
	if isLargeGIF && ffmpeg != "" {
		if item, err := processGIFFFmpeg(path, opts, ffmpeg, entryDir); err == nil {
			return item, nil
		}
	}
	item, goErr := processGIFGo(path, opts)
	if goErr == nil {
		// Un GIF grande también llega a Go si ffmpeg falló: se conserva el
		// resultado correcto aunque la ruta preferida no haya funcionado.
		return item, nil
	}
	if ffmpeg != "" && !isLargeGIF {
		if ffmpegItem, ffmpegErr := processGIFFFmpeg(path, opts, ffmpeg, entryDir); ffmpegErr == nil {
			return ffmpegItem, nil
		}
	}
	return produced{}, NewError(fmt.Sprintf("No se pudo decodificar el GIF %s", filepath.Base(path)), 1)
}

func processGIFFFmpeg(path string, opts Options, ffmpeg, entryDir string) (produced, error) {
	tempDir, tempErr := os.MkdirTemp(entryDir, ".frames-*")
	if tempErr != nil {
		return produced{}, tempErr
	}
	defer os.RemoveAll(tempDir)
	files, durationMs, extractErr := extractVideoFrames(path, ffmpeg, tempDir, opts)
	if extractErr != nil || len(files) == 0 {
		return produced{}, fmt.Errorf("ffmpeg no extrajo fotogramas del GIF")
	}
	return processExtractedFrames(files, "animated", opts, opts.FPS, durationMs)
}

func processVideoFile(path, ffmpeg string, opts Options, entryDir string) (produced, error) {
	tempDir, err := os.MkdirTemp(entryDir, ".frames-*")
	if err != nil {
		return produced{}, err
	}
	defer os.RemoveAll(tempDir)
	files, durationMs, err := extractVideoFrames(path, ffmpeg, tempDir, opts)
	if err != nil || len(files) == 0 {
		return produced{}, fmt.Errorf("ffmpeg no extrajo fotogramas")
	}
	return processExtractedFrames(files, "video", opts, opts.FPS, durationMs)
}

// probeVideoDurationMs lee la duración del primer stream de vídeo con
// ffprobe (JSON). Devuelve 0 si ffprobe no está, falla o no reporta una
// duración válida. ffprobe se busca junto a ffmpeg (mismo directorio) o en
// el PATH; nunca se inventa una duración.
func probeVideoDurationMs(source, ffmpeg string) int {
	probe := ""
	if ffmpeg != "" {
		dir := filepath.Dir(ffmpeg)
		candidate := filepath.Join(dir, "ffprobe")
		if isFile(candidate) {
			probe = candidate
		}
	}
	if probe == "" {
		probe = resolveTool("", "ffprobe")
	}
	if probe == "" {
		return 0
	}
	command := []string{
		probe,
		"-v", "error",
		"-select_streams", "v:0",
		"-show_entries", "stream=duration",
		"-show_entries", "format=duration",
		"-of", "json",
		source,
	}
	result := runCommand(command, 15*time.Second)
	if result == nil || result.returncode != 0 {
		return 0
	}
	var payload struct {
		Streams []struct {
			Duration string `json:"duration"`
		} `json:"streams"`
		Format struct {
			Duration string `json:"duration"`
		} `json:"format"`
	}
	if err := json.Unmarshal(result.stdout, &payload); err != nil {
		return 0
	}
	parse := func(text string) int {
		seconds, err := strconv.ParseFloat(strings.TrimSpace(text), 64)
		if err != nil || !(seconds > 0) || math.IsNaN(seconds) || math.IsInf(seconds, 0) {
			return 0
		}
		ms := int(math.Round(seconds * 1000))
		if ms < 1 {
			return 0
		}
		return ms
	}
	if len(payload.Streams) > 0 {
		if ms := parse(payload.Streams[0].Duration); ms > 0 {
			return ms
		}
	}
	return parse(payload.Format.Duration)
}

// effectiveLoopDurationMs devuelve la duración del bucle tal como quedará
// horneada en el atlas: si hay duración de fuente conocida se conserva
// entera (aunque supere frames/fps, porque el muestreo se reparte sobre
// todo el vídeo); si no, cae a frames*1000/fps de la opción.
func effectiveLoopDurationMs(sourceDurationMs, frames, fps int) int {
	if sourceDurationMs > 0 {
		return sourceDurationMs
	}
	if frames > 0 && fps > 0 {
		return frames * 1000 / fps
	}
	return 0
}

// videoSampling decide cuántas celdas necesita el bucle y la cadencia exacta
// de ffmpeg. Mientras quepa en MaxFrames conserva FPS fotogramas por segundo;
// sólo los vídeos más largos reducen esa cadencia para respetar el presupuesto.
func videoSampling(durationMs int, opts Options) (int, string) {
	targetFrames := opts.MaxFrames
	fpsFilter := fmt.Sprintf("fps='min(source_fps,%d)'", opts.FPS)
	if durationMs > 0 && opts.FPS > 0 {
		byDuration := int(math.Floor(float64(opts.FPS) * float64(durationMs) / 1000.0))
		if byDuration < targetFrames {
			targetFrames = byDuration
		}
		if targetFrames < 1 {
			targetFrames = 1
		}
		// Cadencia del reparto: targetFrames fotogramas en durationMs
		// (frames*1000/durationMs fps, en fracción exacta).
		fpsFilter = fmt.Sprintf("fps=%d/%d", targetFrames*1000, durationMs)
	}
	return targetFrames, fpsFilter
}

// extractVideoFrames extrae como mucho MaxFrames fotogramas repartidos
// uniformemente sobre TODA la duración de la fuente (no sólo el inicio).
// Con duración conocida usa `fps=<frames>/<segundos>` (cadencia exacta del
// reparto temporal; verificado con ffmpeg real: entrega targetFrames sobre
// todo el vídeo). Nada de `select` por tiempo: con timestamps racionales
// `mod(t,…)` casi nunca es cero y la expresión degenera. Devuelve también
// la duración del bucle en ms (0 si ffprobe no la reportó). Sin duración
// conocida se conserva el comportamiento anterior (fps acotado por
// MaxFrames desde el inicio), porque no hay forma fiable de repartir.
func extractVideoFrames(source, ffmpeg, tempDir string, opts Options) ([]string, int, error) {
	durationMs := probeVideoDurationMs(source, ffmpeg)
	targetFrames, fpsFilter := videoSampling(durationMs, opts)
	filter := fmt.Sprintf("%s,scale='min(%d,iw)':-2:flags=lanczos", fpsFilter, opts.MaxTile)
	pattern := filepath.Join(tempDir, "frame-%04d.png")
	command := []string{
		ffmpeg,
		"-y",
		"-hide_banner",
		"-loglevel", "error",
		// Un 4K con hilos automáticos llegó a reservar >500 MiB durante el
		// muestreo. Dos hilos mantienen el horneado acotado; se hace una sola
		// vez por fuente y no afecta a la reproducción posterior del atlas.
		"-threads", "2",
		"-i", source,
		"-an",
		"-sn",
		"-dn",
		"-filter_threads", "2",
		"-vf", filter,
		"-frames:v", strconv.Itoa(targetFrames),
		"-threads", "2",
		"-f", "image2",
		pattern,
	}
	result := runCommand(command, ffmpegTimeout)
	if result == nil || result.returncode != 0 {
		return nil, 0, fmt.Errorf("ffmpeg falló al extraer fotogramas")
	}
	files, err := filepath.Glob(filepath.Join(tempDir, "frame-*.png"))
	if err != nil {
		return nil, 0, err
	}
	sort.Strings(files)
	if len(files) > targetFrames {
		files = files[:targetFrames]
	}
	return files, durationMs, nil
}

func processExtractedFrames(files []string, kind string, opts Options, fps int, sourceDurationMs int) (produced, error) {
	if len(files) == 0 {
		return produced{}, fmt.Errorf("sin fotogramas")
	}
	// Sólo se lee la cabecera para dimensionar el atlas. Los PNG completos se
	// decodifican uno a uno más abajo: conservar cientos de RGBA a la vez
	// multiplicaba el pico de RAM sin mejorar el resultado.
	first, err := os.Open(files[0])
	if err != nil {
		return produced{}, err
	}
	config, configErr := png.DecodeConfig(first)
	closeErr := first.Close()
	if configErr != nil {
		return produced{}, fmt.Errorf("fotograma inválido: %s", filepath.Base(files[0]))
	}
	if closeErr != nil {
		return produced{}, closeErr
	}
	tileWidth, tileHeight := scaleDims(config.Width, config.Height, opts.MaxTile)

	allowed := atlasFrameLimit(tileWidth, tileHeight, opts.MaxFrames)
	frameCount := len(files)
	if frameCount > allowed {
		frameCount = allowed
		// La cadencia real la manda durationMs (fuente entera cuando se
		// conoce); fps queda sólo como metadato heredado redondeado.
		if fps > 0 && sourceDurationMs <= 0 {
			fps = int(math.Round(float64(fps) * float64(frameCount) / float64(len(files))))
			if fps < 1 {
				fps = 1
			}
		}
	}
	columns, rows := atlasLayout(frameCount)
	atlas := image.NewRGBA(image.Rect(0, 0, columns*tileWidth, rows*tileHeight))
	hasAlpha := false
	for cell := 0; cell < frameCount; cell++ {
		sourceIndex := cell
		if len(files) > frameCount {
			// Diezmado temporal uniforme por centros de intervalo; no incluye
			// el extremo final, que equivaldría al primer fotograma del bucle.
			position := (float64(cell) + 0.5) * float64(len(files)) / float64(frameCount)
			sourceIndex = int(math.Floor(position))
			if sourceIndex >= len(files) {
				sourceIndex = len(files) - 1
			}
		}
		file := files[sourceIndex]
		raw, readErr := os.ReadFile(file)
		if readErr != nil {
			return produced{}, readErr
		}
		frame, decodeErr := decodePNGBytes(raw)
		if decodeErr != nil || frame == nil {
			return produced{}, fmt.Errorf("fotograma inválido: %s", filepath.Base(file))
		}
		if pixelHasAlpha(frame) {
			hasAlpha = true
		}
		if frame.Bounds().Dx() != tileWidth || frame.Bounds().Dy() != tileHeight {
			frame = resizeRGBA(frame, tileWidth, tileHeight)
		}
		copyRGBA(atlas, image.Point{
			X: (cell % columns) * tileWidth,
			Y: (cell / columns) * tileHeight,
		}, frame)
	}
	data, err := encodePNG(atlas)
	if err != nil {
		return produced{}, err
	}
	durationMs := effectiveLoopDurationMs(sourceDurationMs, frameCount, fps)
	return produced{
		file:       "atlas.png",
		data:       data,
		kind:       kind,
		atlas:      true,
		width:      tileWidth,
		height:     tileHeight,
		frames:     frameCount,
		fps:        fps,
		columns:    columns,
		rows:       rows,
		hasAlpha:   hasAlpha,
		optimized:  true,
		durationMs: durationMs,
	}, nil
}
