package wallpaper

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func writeFakeOptimizeFFmpeg(t *testing.T, dir string, fail bool) (string, string) {
	t.Helper()
	logPath := filepath.Join(dir, "ffmpeg.log")
	script := filepath.Join(dir, "ffmpeg")
	body := "#!/bin/sh\nprintf '%s\\n' \"$*\" >> " + logPath + "\n"
	if fail {
		body += "exit 7\n"
	} else {
		body += "for last; do :; done\nprintf 'fake-mp4' > \"$last\"\nexit 0\n"
	}
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatalf("no se pudo crear ffmpeg falso: %v", err)
	}
	return script, logPath
}

func TestOptimizeTranscodesVideoAndReusesCache(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "clip.mp4")
	if err := os.WriteFile(source, []byte("video-original"), 0o644); err != nil {
		t.Fatal(err)
	}
	ffmpeg, logPath := writeFakeOptimizeFFmpeg(t, dir, false)
	cache := filepath.Join(dir, "cache")

	first, err := Optimize(source, cache, ffmpeg, 1280, 24)
	if err != nil {
		t.Fatalf("Optimize falló: %v", err)
	}
	if !first.Ok || !first.Optimized || first.Cached || first.Kind != "video" {
		t.Fatalf("resultado inesperado: %+v", first)
	}
	if first.Width != 1280 || first.Fps != 24 {
		t.Fatalf("ajustes inesperados: %+v", first)
	}
	if !strings.HasPrefix(first.Path, filepath.Join(cache, "wallpapers", "live")) ||
		!strings.HasSuffix(first.Path, "-1280x24.mp4") {
		t.Fatalf("ruta de caché inesperada: %s", first.Path)
	}
	if _, err := os.Stat(first.Path); err != nil {
		t.Fatalf("no se creó la copia ligera: %v", err)
	}
	rawLog, err := os.ReadFile(logPath)
	if err != nil {
		t.Fatal(err)
	}
	log := string(rawLog)
	if strings.Count(log, "\n") != 1 {
		t.Fatalf("ffmpeg debió ejecutarse una vez: %q", log)
	}
	for _, want := range []string{
		"-i " + source,
		"-an",
		"scale='min(1280,iw)':-2:flags=lanczos",
		"fps='min(source_fps,24)'",
		"-c:v libx264",
		"-pix_fmt yuv420p",
		"-f mp4",
	} {
		if !strings.Contains(log, want) {
			t.Fatalf("faltó %q en los argumentos de ffmpeg: %s", want, log)
		}
	}

	second, err := Optimize(source, cache, ffmpeg, 1280, 24)
	if err != nil {
		t.Fatalf("segunda llamada falló: %v", err)
	}
	if !second.Cached || !second.Optimized || second.Path != first.Path {
		t.Fatalf("la segunda llamada debió usar la caché: %+v", second)
	}
	afterLog, _ := os.ReadFile(logPath)
	if strings.Count(string(afterLog), "\n") != 1 {
		t.Fatalf("la caché válida no debe volver a llamar a ffmpeg: %q", afterLog)
	}

	// Cambiar mtime/tamaño invalida la copia y lanza otra pasada.
	if err := os.WriteFile(source, []byte("video-original-mas-largo"), 0o644); err != nil {
		t.Fatal(err)
	}
	stamp := time.Now().Add(2 * time.Second)
	if err := os.Chtimes(source, stamp, stamp); err != nil {
		t.Fatal(err)
	}
	third, err := Optimize(source, cache, ffmpeg, 1280, 24)
	if err != nil {
		t.Fatalf("tercera llamada falló: %v", err)
	}
	if third.Cached {
		t.Fatalf("tras cambiar el original no debió reutilizar la caché: %+v", third)
	}
	finalLog, _ := os.ReadFile(logPath)
	if strings.Count(string(finalLog), "\n") != 2 {
		t.Fatalf("debió repetir la transcodificación: %q", finalLog)
	}
}

func TestOptimizeGIFAndClampsOptions(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "loop.gif")
	if err := os.WriteFile(source, []byte("gif-falso"), 0o644); err != nil {
		t.Fatal(err)
	}
	ffmpeg, _ := writeFakeOptimizeFFmpeg(t, dir, false)

	result, err := Optimize(source, filepath.Join(dir, "cache"), ffmpeg, 0, 999)
	if err != nil {
		t.Fatalf("Optimize GIF falló: %v", err)
	}
	if result.Kind != "animated" || !result.Optimized {
		t.Fatalf("resultado GIF inesperado: %+v", result)
	}
	if result.Width != defaultOptimizeWidth || result.Fps != maxOptimizeFps {
		t.Fatalf("no se ajustaron ancho/fps: %+v", result)
	}
	if !strings.HasSuffix(result.Path, "-1920x60.mp4") {
		t.Fatalf("ruta GIF inesperada: %s", result.Path)
	}
}

func TestOptimizeImageReturnsOriginalAndFailuresAreClean(t *testing.T) {
	dir := t.TempDir()
	image := filepath.Join(dir, "still.png")
	if err := os.WriteFile(image, []byte("png"), 0o644); err != nil {
		t.Fatal(err)
	}
	ffmpeg, logPath := writeFakeOptimizeFFmpeg(t, dir, false)
	result, err := Optimize(image, filepath.Join(dir, "cache"), ffmpeg, 1920, 30)
	if err != nil {
		t.Fatalf("imagen fija no debe fallar: %v", err)
	}
	if result.Optimized || result.Kind != "image" || result.Path != image {
		t.Fatalf("resultado de imagen inesperado: %+v", result)
	}
	if _, err := os.Stat(logPath); err == nil {
		t.Fatal("una imagen fija no debe llamar a ffmpeg")
	}

	video := filepath.Join(dir, "roto.mp4")
	if err := os.WriteFile(video, []byte("roto"), 0o644); err != nil {
		t.Fatal(err)
	}
	failFFmpeg, _ := writeFakeOptimizeFFmpeg(t, dir, true)
	cache := filepath.Join(dir, "cache-fail")
	if _, err := Optimize(video, cache, failFFmpeg, 1920, 30); err == nil {
		t.Fatal("un ffmpeg que falla debe devolver error para que QML use el original")
	}
	liveDir := filepath.Join(cache, "wallpapers", "live")
	entries, _ := os.ReadDir(liveDir)
	for _, entry := range entries {
		if filepath.Ext(entry.Name()) == ".mp4" {
			t.Fatalf("quedó un MP4 temporal tras el fallo: %s", entry.Name())
		}
	}
}

func TestParseCLIOptimizeOptions(t *testing.T) {
	args, err := parseCLI([]string{
		"optimize", "/tmp/fondo.mp4", "--cache", "/tmp/cache",
		"--width", "1280", "--fps=24", "--ffmpeg", "/tmp/ffmpeg",
	})
	if err != nil {
		t.Fatalf("parseCLI falló: %v", err)
	}
	if args.command != "optimize" || args.width != 1280 || args.fps != 24 ||
		args.cache != "/tmp/cache" || args.ffmpeg != "/tmp/ffmpeg" ||
		len(args.positionals) != 1 {
		t.Fatalf("argumentos inesperados: %+v", args)
	}
	for _, argv := range [][]string{
		{"optimize"},
		{"optimize", "a.mp4", "--width", "mucho"},
		{"optimize", "a.mp4", "--fps", "x"},
		{"frame", "a.mp4", "--width", "1280"},
	} {
		if _, err := parseCLI(argv); err == nil {
			t.Fatalf("debía fallar: %v", argv)
		}
	}
}
