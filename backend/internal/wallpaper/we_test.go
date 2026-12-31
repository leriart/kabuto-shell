package wallpaper

import (
	"os"
	"path/filepath"
	"testing"
)

func writeWeItem(t *testing.T, workshop, id, project string, files map[string]string) string {
	t.Helper()
	dir := filepath.Join(workshop, id)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "project.json"), []byte(project), 0o644); err != nil {
		t.Fatal(err)
	}
	for name, content := range files {
		target := filepath.Join(dir, name)
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(target, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return dir
}

func TestWeScanDiscoversValidatesAndResolvesItems(t *testing.T) {
	root := t.TempDir()
	workshop := filepath.Join(root, "steamapps", "workshop", "content", "431960")
	cache := filepath.Join(root, "cache")
	videoDir := writeWeItem(t, workshop, "1001",
		`{"title":"Clip WE","type":"video","file":"video.mp4","preview":"preview.jpg","general":{"properties":{"schemecolor":{"value":"0.5 0.25 1.0"}}}}`,
		map[string]string{"video.mp4": "fake", "preview.jpg": "jpg"})
	sceneDir := writeWeItem(t, workshop, "1002",
		`{"title":"Escena WE","type":"scene","file":"scene.json","preview":"preview.png"}`,
		map[string]string{"scene.pkg": "pkg", "preview.png": "png"})
	webDir := writeWeItem(t, workshop, "1003",
		`{"title":"Web WE","type":"web","file":"index.html","preview":"preview.jpg"}`,
		map[string]string{"index.html": "<html></html>", "preview.jpg": "jpg"})
	writeWeItem(t, workshop, "1004",
		`{"title":"Mala","type":"video","file":"../escape.mp4","preview":"preview.jpg"}`,
		map[string]string{"preview.jpg": "jpg"})
	writeWeItem(t, workshop, "1005",
		`{"title":"App","type":"application","file":"x.exe","preview":"preview.jpg"}`,
		map[string]string{"preview.jpg": "jpg"})
	writeWeItem(t, workshop, "foo",
		`{"title":"No id","type":"video","file":"v.mp4"}`, nil)

	resp := WeScan(workshop, cache, "")
	if len(resp.Workshops) != 1 || resp.Workshops[0] != workshop {
		t.Fatalf("workshops = %#v", resp.Workshops)
	}
	if len(resp.Wallpapers) != 3 {
		t.Fatalf("esperaba 3 entradas válidas, got %#v", resp.Wallpapers)
	}
	byID := map[string]weEntry{}
	for _, entry := range resp.Wallpapers {
		byID[entry.WorkshopID] = entry
	}
	video, ok := byID["1001"]
	if !ok || video.Kind != "video" || video.WeType != "video" {
		t.Fatalf("vídeo WE inválido: %#v", video)
	}
	if video.Path != filepath.Join(videoDir, "video.mp4") {
		t.Fatalf("path vídeo = %q", video.Path)
	}
	if video.Thumb != filepath.Join(videoDir, "preview.jpg") {
		t.Fatalf("thumb vídeo = %q", video.Thumb)
	}
	if video.SchemeColor != "#8040ff" {
		t.Fatalf("schemeColor = %q", video.SchemeColor)
	}
	scene := byID["1002"]
	if scene.Kind != "we-scene" || scene.WeType != "scene" ||
		scene.Path != sceneDir || scene.Preview == "" {
		t.Fatalf("escena WE inválida: %#v", scene)
	}
	web := byID["1003"]
	if web.Kind != "we-web" || web.WeType != "web" ||
		web.Path != webDir || web.File == "" {
		t.Fatalf("web WE inválida: %#v", web)
	}

	if got := ResolveWeMediaSource(sceneDir); got != filepath.Join(sceneDir, "preview.png") {
		t.Fatalf("ResolveWeMediaSource(scene) = %q", got)
	}
	if got := ResolveWeMediaSource(videoDir); got != filepath.Join(videoDir, "preview.jpg") {
		t.Fatalf("ResolveWeMediaSource(video) = %q", got)
	}
	if got := ResolveWeMediaSource("/tmp/normal.png"); got != "/tmp/normal.png" {
		t.Fatalf("ResolveWeMediaSource normal = %q", got)
	}
}

func TestWeEnginePathFindsExecutableAndParsesPresets(t *testing.T) {
	root := t.TempDir()
	engine := filepath.Join(root, "linux-wallpaperengine")
	if err := os.WriteFile(engine, []byte("#!/bin/sh\nexit 0\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("KABUTO_WE_ENGINE", engine)
	if got := WeEnginePath(""); got != engine {
		t.Fatalf("WeEnginePath = %q", got)
	}
	workshop := filepath.Join(root, "431960")
	writeWeItem(t, workshop, "2001",
		`{"title":"Base","type":"scene","file":"scene.json","preview":"preview.png"}`,
		map[string]string{"scene.pkg": "pkg", "preview.png": "png"})
	writeWeItem(t, workshop, "2002",
		`{"title":"Preset","dependency":"2001","preview":"preview.png"}`,
		map[string]string{"scene.json": "{}", "preview.png": "png"})
	resp := WeScan(workshop, filepath.Join(root, "cache"), "")
	presetFound := false
	for _, entry := range resp.Wallpapers {
		if entry.WorkshopID == "2002" && entry.Kind == "we-scene" {
			presetFound = true
		}
	}
	if !presetFound {
		t.Fatalf("el preset no heredó el tipo de su dependencia: %#v", resp.Wallpapers)
	}
}

func TestWeRenderRejectsMissingEngineAndScreens(t *testing.T) {
	root := t.TempDir()
	t.Setenv("KABUTO_WE_ENGINE", "")
	t.Setenv("HOME", root)
	err := WeRender(root, []string{"DP-1"}, root, "fill", 30, true, "", "")
	if err == nil {
		t.Fatal("esperaba error sin motor de Wallpaper Engine")
	}
}
