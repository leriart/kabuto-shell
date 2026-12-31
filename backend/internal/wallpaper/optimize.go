package wallpaper

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const (
	// La transcodificación es una operación puntual en segundo plano; se le da
	// más margen que a las miniaturas para clips largos en equipos lentos.
	optimizeTimeout      = 180 * time.Second
	defaultOptimizeWidth = 1920
	defaultOptimizeFps   = 30
	minOptimizeWidth     = 320
	maxOptimizeWidth     = 3840
	minOptimizeFps       = 1
	maxOptimizeFps       = 60
)

type optimizeMeta struct {
	Source  string `json:"source"`
	MtimeNs int64  `json:"mtime_ns"`
	Size    int64  `json:"size"`
	Width   int    `json:"width"`
	Fps     int    `json:"fps"`
	Path    string `json:"path"`
}

// OptimizeResult describe la copia ligera de un fondo animado. Si el fondo es
// una imagen fija se devuelve la propia ruta con Optimized=false y el motor
// QML lo trata como una imagen normal.
type OptimizeResult struct {
	Ok        bool   `json:"ok"`
	Source    string `json:"source"`
	Path      string `json:"path"`
	Kind      string `json:"kind"`
	Cached    bool   `json:"cached"`
	Optimized bool   `json:"optimized"`
	Width     int    `json:"width,omitempty"`
	Fps       int    `json:"fps,omitempty"`
}

func clampOptimizeWidth(value int) int {
	if value <= 0 {
		return defaultOptimizeWidth
	}
	if value < minOptimizeWidth {
		return minOptimizeWidth
	}
	if value > maxOptimizeWidth {
		return maxOptimizeWidth
	}
	return value
}

func clampOptimizeFps(value int) int {
	if value <= 0 {
		return defaultOptimizeFps
	}
	if value < minOptimizeFps {
		return minOptimizeFps
	}
	if value > maxOptimizeFps {
		return maxOptimizeFps
	}
	return value
}

func optimizeCacheValid(metaPath, target, source string, mtimeNs, size int64, width, fps int) bool {
	if !isFile(target) {
		return false
	}
	raw, err := os.ReadFile(metaPath)
	if err != nil {
		return false
	}
	var meta optimizeMeta
	if err := json.Unmarshal(raw, &meta); err != nil {
		return false
	}
	return meta.Source == source && meta.MtimeNs == mtimeNs &&
		meta.Size == size && meta.Width == width && meta.Fps == fps &&
		meta.Path == target
}

// Optimize prepara una copia H.264 ligera y cacheada de un vídeo o GIF.
//
// Sigue la idea del motor de Ryoku: el clip original puede ser 4K a 60 fps y
// decodificarse entero en cada monitor; una única pasada de ffmpeg reduce
// ancho (sin ampliar clips pequeños) y fps máximos, y a partir de ahí todas
// las pantallas y reinicios leen el MP4 pequeño de ~/.cache/kabuto. Los GIF
// también pasan a MP4 para evitar que AnimatedImage mantenga todos los
// fotogramas en RAM. Si ffmpeg falla o no está, el QML conserva el original.
func Optimize(sourceArg, cacheArg, ffmpegArg string, width, fps int) (OptimizeResult, error) {
	raw := strings.TrimSpace(sourceArg)
	if raw == "" {
		return OptimizeResult{}, NewError("falta la ruta del fondo a optimizar", 2)
	}
	info, err := os.Stat(ExpandUser(raw))
	if err != nil || info.IsDir() {
		return OptimizeResult{}, NewError(fmt.Sprintf("El fondo no existe: %s", raw), 1)
	}
	if !info.Mode().IsRegular() {
		return OptimizeResult{}, NewError(fmt.Sprintf("El fondo no es un archivo regular: %s", raw), 1)
	}
	source := realPath(ExpandUser(raw))
	kind, ok := extensionKinds[strings.ToLower(pythonSuffix(source))]
	if !ok {
		label := pythonSuffix(source)
		if label == "" {
			label = "(sin extensión)"
		}
		return OptimizeResult{}, NewError(fmt.Sprintf("Formato no soportado para optimizar: %s", label), 1)
	}
	if kind == "image" {
		return OptimizeResult{
			Ok:        true,
			Source:    source,
			Path:      source,
			Kind:      kind,
			Cached:    false,
			Optimized: false,
		}, nil
	}

	width = clampOptimizeWidth(width)
	fps = clampOptimizeFps(fps)
	ffmpeg := resolveTool(ffmpegArg, "ffmpeg")
	if ffmpeg == "" {
		return OptimizeResult{}, NewError("Se necesita ffmpeg para preparar la copia ligera del fondo", 1)
	}

	cache := CacheDirFor(cacheArg)
	liveDir := filepath.Join(cache, "wallpapers", "live")
	if err := os.MkdirAll(liveDir, 0o755); err != nil {
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo crear la caché de fondos animados: %v", err), 1)
	}
	key := sha1Hex(source)
	target := filepath.Join(liveDir, fmt.Sprintf("%s-%dx%d.mp4", key, width, fps))
	metaPath := strings.TrimSuffix(target, ".mp4") + ".json"
	mtimeNs := info.ModTime().UnixNano()
	size := info.Size()
	if optimizeCacheValid(metaPath, target, source, mtimeNs, size, width, fps) {
		return OptimizeResult{
			Ok:        true,
			Source:    source,
			Path:      target,
			Kind:      kind,
			Cached:    true,
			Optimized: true,
			Width:     width,
			Fps:       fps,
		}, nil
	}

	tmpFile, err := os.CreateTemp(liveDir, "."+key+"-*.mp4")
	if err != nil {
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo crear un temporal para la copia ligera: %v", err), 1)
	}
	tmpPath := tmpFile.Name()
	if err := tmpFile.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo preparar el temporal de la copia ligera: %v", err), 1)
	}
	// ffmpeg reescribe el archivo con -y; se deja la ruta reservada única y se
	// limpia si la pasada falla para no ensuciar la caché.
	filter := fmt.Sprintf("scale='min(%d,iw)':-2:flags=lanczos,fps='min(source_fps,%d)'", width, fps)
	command := []string{
		ffmpeg,
		"-y",
		"-hide_banner",
		"-loglevel", "error",
		"-i", source,
		"-an",
		"-sn",
		"-dn",
		"-vf", filter,
		"-c:v", "libx264",
		"-preset", "veryfast",
		"-crf", "21",
		"-pix_fmt", "yuv420p",
		"-movflags", "+faststart",
		"-f", "mp4",
		tmpPath,
	}
	result := runCommand(command, optimizeTimeout)
	if result == nil || result.returncode != 0 {
		_ = os.Remove(tmpPath)
		_ = os.Remove(target)
		_ = os.Remove(metaPath)
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo optimizar el fondo %s con ffmpeg", filepath.Base(source)), 1)
	}
	generatedInfo, err := os.Stat(tmpPath)
	if err != nil || !generatedInfo.Mode().IsRegular() || generatedInfo.Size() <= 0 {
		_ = os.Remove(tmpPath)
		_ = os.Remove(target)
		_ = os.Remove(metaPath)
		return OptimizeResult{}, NewError(fmt.Sprintf("ffmpeg no generó una copia ligera válida para %s", filepath.Base(source)), 1)
	}
	if err := os.Chmod(tmpPath, 0o644); err != nil {
		_ = os.Remove(tmpPath)
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo ajustar la copia ligera de %s: %v", filepath.Base(source), err), 1)
	}
	if err := os.Rename(tmpPath, target); err != nil {
		_ = os.Remove(tmpPath)
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo guardar la copia ligera de %s: %v", filepath.Base(source), err), 1)
	}
	if err := AtomicWriteJSON(metaPath, optimizeMeta{
		Source:  source,
		MtimeNs: mtimeNs,
		Size:    size,
		Width:   width,
		Fps:     fps,
		Path:    target,
	}); err != nil {
		_ = os.Remove(target)
		_ = os.Remove(metaPath)
		return OptimizeResult{}, NewError(fmt.Sprintf("No se pudo guardar los metadatos de la copia ligera: %v", err), 1)
	}
	return OptimizeResult{
		Ok:        true,
		Source:    source,
		Path:      target,
		Kind:      kind,
		Cached:    false,
		Optimized: true,
		Width:     width,
		Fps:       fps,
	}, nil
}
