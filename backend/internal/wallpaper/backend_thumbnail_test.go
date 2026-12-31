package wallpaper

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func writeFakeThumbnailFFmpeg(t *testing.T, dir, body string) string {
	t.Helper()
	path := filepath.Join(dir, "ffmpeg")
	script := "#!/bin/sh\n" + body + "\n"
	if err := os.WriteFile(path, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestGenerateThumbnailWritesAtomically(t *testing.T) {
	root := t.TempDir()
	source := filepath.Join(root, "clip.mp4")
	if err := os.WriteFile(source, []byte("video-falso"), 0o644); err != nil {
		t.Fatal(err)
	}
	log := filepath.Join(root, "args.log")
	bin := filepath.Join(root, "bin")
	if err := os.MkdirAll(bin, 0o755); err != nil {
		t.Fatal(err)
	}
	ffmpeg := writeFakeThumbnailFFmpeg(t, bin,
		`printf '%s\n' "$*" >> "`+log+`"
for last; do :; done
printf 'miniatura' > "$last"`)
	cache := filepath.Join(root, "cache")
	target := generateThumbnail(source, cache, ffmpeg)
	if target == "" {
		t.Fatal("no generó la miniatura")
	}
	thumbsDir := filepath.Join(cache, "wallpapers", "thumbs")
	if filepath.Dir(target) != thumbsDir {
		t.Fatalf("miniatura fuera de thumbs: %s", target)
	}
	raw, err := os.ReadFile(target)
	if err != nil || string(raw) != "miniatura" {
		t.Fatalf("contenido de miniatura inesperado: %v %q", err, raw)
	}
	if _, err := os.Stat(filepath.Join(thumbsDir, strings.TrimSuffix(filepath.Base(target), ".jpg")+".json")); err != nil {
		t.Fatalf("falta metadatos de miniatura: %v", err)
	}
	calls, err := os.ReadFile(log)
	if err != nil || len(strings.TrimSpace(string(calls))) == 0 {
		t.Fatalf("no se llamó a ffmpeg: %v %q", err, calls)
	}
	out := strings.Fields(strings.TrimSpace(string(calls)))[len(strings.Fields(strings.TrimSpace(string(calls))))-1]
	if out == target {
		t.Fatal("ffmpeg escribió directamente sobre el destino en vez de un temporal")
	}
	if filepath.Dir(out) != thumbsDir {
		t.Fatalf("temporal fuera de thumbs: %s", out)
	}
	entries, err := os.ReadDir(thumbsDir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 2 {
		names := []string{}
		for _, entry := range entries {
			names = append(names, entry.Name())
		}
		t.Fatalf("quedaron temporales o archivos extra: %v", names)
	}
}

func TestGenerateThumbnailRejectsEmptyOutputAndCleansTemporaries(t *testing.T) {
	root := t.TempDir()
	source := filepath.Join(root, "clip.webm")
	if err := os.WriteFile(source, []byte("video-falso"), 0o644); err != nil {
		t.Fatal(err)
	}
	bin := filepath.Join(root, "bin")
	if err := os.MkdirAll(bin, 0o755); err != nil {
		t.Fatal(err)
	}
	ffmpeg := writeFakeThumbnailFFmpeg(t, bin,
		`for last; do :; done
: > "$last"
exit 0`)
	cache := filepath.Join(root, "cache")
	target := generateThumbnail(source, cache, ffmpeg)
	if target != "" {
		t.Fatalf("aceptó una miniatura vacía: %s", target)
	}
	thumbsDir := filepath.Join(cache, "wallpapers", "thumbs")
	entries, err := os.ReadDir(thumbsDir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 0 {
		names := []string{}
		for _, entry := range entries {
			names = append(names, entry.Name())
		}
		t.Fatalf("quedaron archivos tras fallo: %v", names)
	}
}

func TestGenerateThumbnailFailureLeavesNoTemporaries(t *testing.T) {
	root := t.TempDir()
	source := filepath.Join(root, "clip.gif")
	if err := os.WriteFile(source, []byte("gif-falso"), 0o644); err != nil {
		t.Fatal(err)
	}
	bin := filepath.Join(root, "bin")
	if err := os.MkdirAll(bin, 0o755); err != nil {
		t.Fatal(err)
	}
	ffmpeg := writeFakeThumbnailFFmpeg(t, bin, `exit 1`)
	cache := filepath.Join(root, "cache")
	if target := generateThumbnail(source, cache, ffmpeg); target != "" {
		t.Fatalf("debería fallar: %s", target)
	}
	thumbsDir := filepath.Join(cache, "wallpapers", "thumbs")
	entries, err := os.ReadDir(thumbsDir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 0 {
		names := []string{}
		for _, entry := range entries {
			names = append(names, entry.Name())
		}
		t.Fatalf("quedaron archivos tras fallo: %v", names)
	}
}
