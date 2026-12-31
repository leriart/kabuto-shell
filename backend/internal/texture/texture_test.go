package texture

import (
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/gif"
	"image/jpeg"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func writePNGFile(t *testing.T, path string, img image.Image) {
	t.Helper()
	var buffer bytes.Buffer
	if err := png.Encode(&buffer, img); err != nil {
		t.Fatalf("no se pudo codificar PNG de prueba: %v", err)
	}
	if err := os.WriteFile(path, buffer.Bytes(), 0o644); err != nil {
		t.Fatalf("no se pudo escribir PNG de prueba: %v", err)
	}
}

func decodeCachePNG(t *testing.T, path string) image.Image {
	t.Helper()
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("no se pudo leer PNG cacheado %s: %v", path, err)
	}
	img, err := png.Decode(bytes.NewReader(raw))
	if err != nil {
		t.Fatalf("PNG cacheado inválido %s: %v", path, err)
	}
	return img
}

func writeAnimatedGIF(t *testing.T, path string, frames []*image.Paletted, delays []int, disposal []byte) {
	t.Helper()
	anim := &gif.GIF{
		Image:    frames,
		Delay:    delays,
		Disposal: disposal,
		Config:   image.Config{ColorModel: frames[0].Palette, Width: frames[0].Bounds().Dx(), Height: frames[0].Bounds().Dy()},
	}
	var buffer bytes.Buffer
	if err := gif.EncodeAll(&buffer, anim); err != nil {
		t.Fatalf("no se pudo codificar GIF de prueba: %v", err)
	}
	if err := os.WriteFile(path, buffer.Bytes(), 0o644); err != nil {
		t.Fatalf("no se pudo escribir GIF de prueba: %v", err)
	}
}

func assertNoTempEntries(t *testing.T, root string) {
	t.Helper()
	_ = filepath.Walk(root, func(path string, info os.FileInfo, err error) error {
		if err != nil || info == nil || path == root {
			return nil
		}
		name := info.Name()
		if strings.HasPrefix(name, ".") || strings.Contains(name, ".tmp") {
			t.Fatalf("quedó un temporal tras la operación: %s", path)
		}
		return nil
	})
}

func TestParseCLI(t *testing.T) {
	args, err := parseCLI([]string{
		"prepare", "/tmp/textura.png", "--cache", "/tmp/cache",
		"--max-tile", "256", "--max-image=2048", "--fps", "12",
		"--max-frames=30", "--ffmpeg", "/tmp/ffmpeg",
	})
	if err != nil {
		t.Fatalf("parseCLI falló: %v", err)
	}
	if args.command != "prepare" || args.source != "/tmp/textura.png" ||
		args.cache != "/tmp/cache" || args.maxTile != 256 ||
		args.maxImage != 2048 || args.fps != 12 || args.maxFrames != 30 ||
		args.ffmpeg != "/tmp/ffmpeg" {
		t.Fatalf("argumentos inesperados: %+v", args)
	}

	defaults, err := parseCLI([]string{"prepare", "/tmp/a.png"})
	if err != nil {
		t.Fatalf("parseCLI por defecto falló: %v", err)
	}
	if defaults.maxTile != defaultMaxTile || defaults.maxImage != defaultMaxImage ||
		defaults.fps != defaultFPS || defaults.maxFrames != defaultMaxFrames {
		t.Fatalf("valores por defecto inesperados: %+v", defaults)
	}

	for _, argv := range [][]string{
		{},
		{"otro", "a.png"},
		{"prepare"},
		{"prepare", "a.png", "b.png"},
		{"prepare", "a.png", "--max-tile", "mucho"},
		{"prepare", "a.png", "--max-image=x"},
		{"prepare", "a.png", "--fps"},
		{"prepare", "a.png", "--desconocido", "1"},
	} {
		if _, err := parseCLI(argv); err == nil {
			t.Fatalf("debía fallar: %v", argv)
		}
	}
}

func TestPreparePNGImageResizeAlphaAndCache(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "foto.png")
	img := image.NewNRGBA(image.Rect(0, 0, 1200, 600))
	for y := 0; y < 600; y++ {
		for x := 0; x < 1200; x++ {
			img.SetNRGBA(x, y, color.NRGBA{R: 40, G: 120, B: 200, A: 255})
		}
	}
	// Una esquina transparente amplia para comprobar que se conserva el
	// alfa tras el escalado bilineal (un solo píxel se promediaría fuera).
	for y := 0; y < 100; y++ {
		for x := 0; x < 100; x++ {
			img.SetNRGBA(x, y, color.NRGBA{R: 0, G: 0, B: 0, A: 0})
		}
	}
	writePNGFile(t, source, img)
	cache := filepath.Join(dir, "cache")

	first, err := Prepare(source, Options{CacheRoot: cache, MaxImage: 300})
	if err != nil {
		t.Fatalf("Prepare PNG falló: %v", err)
	}
	if !first.Ok || first.Kind != "image" || first.Cached || first.Atlas ||
		first.Frames != 1 || first.FPS != 0 || first.Columns != 1 || first.Rows != 1 ||
		first.Width != 300 || first.Height != 150 || !first.HasAlpha ||
		first.Recipe != "v4" || !first.Optimized {
		t.Fatalf("resultado PNG inesperado: %+v", first)
	}
	if !strings.HasPrefix(first.Path, filepath.Join(cache, "textures")+string(os.PathSeparator)) ||
		filepath.Base(first.Path) != "image.png" {
		t.Fatalf("ruta cacheada inesperada: %s", first.Path)
	}
	if _, err := os.Stat(filepath.Join(filepath.Dir(first.Path), "meta.json")); err != nil {
		t.Fatalf("falta meta.json en la caché: %v", err)
	}
	cachedImg := decodeCachePNG(t, first.Path)
	if cachedImg.Bounds().Dx() != 300 || cachedImg.Bounds().Dy() != 150 {
		t.Fatalf("dimensiones cacheadas inesperadas: %v", cachedImg.Bounds())
	}
	_, _, _, alpha := cachedImg.At(0, 0).RGBA()
	if alpha != 0 {
		t.Fatalf("la transparencia no se conservó: alpha=%d", alpha)
	}
	_, _, _, alphaOpaque := cachedImg.At(290, 140).RGBA()
	if alphaOpaque != 0xffff {
		t.Fatalf("el píxel opaco perdió su alfa: %d", alphaOpaque)
	}
	assertNoTempEntries(t, filepath.Join(cache, "textures"))

	second, err := Prepare(source, Options{CacheRoot: cache, MaxImage: 300})
	if err != nil {
		t.Fatalf("segunda llamada PNG falló: %v", err)
	}
	if !second.Cached || second.Path != first.Path || second.Width != 300 {
		t.Fatalf("debió reutilizar la caché: %+v", second)
	}
	// Otra opción usa otra clave de caché.
	other, err := Prepare(source, Options{CacheRoot: cache, MaxImage: 400})
	if err != nil {
		t.Fatalf("opción distinta falló: %v", err)
	}
	if other.Cached || other.Path == first.Path || other.Width != 400 || other.Height != 200 {
		t.Fatalf("las opciones distintas debían invalidar la caché: %+v", other)
	}
	// Cambiar el archivo (tamaño/mtime) invalida la entrada original.
	if err := os.WriteFile(source, append(mustRead(t, source), 0), 0o644); err != nil {
		t.Fatal(err)
	}
	stamp := time.Now().Add(2 * time.Second)
	_ = os.Chtimes(source, stamp, stamp)
	third, err := Prepare(source, Options{CacheRoot: cache, MaxImage: 300})
	if err != nil {
		t.Fatalf("tercera llamada PNG falló: %v", err)
	}
	if third.Cached {
		t.Fatalf("al cambiar el original no debió reutilizar la caché: %+v", third)
	}
}

func mustRead(t *testing.T, path string) []byte {
	t.Helper()
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return raw
}

func TestPrepareJPEGKeepsOpaqueFlag(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "foto.jpg")
	raw, err := os.ReadFile(source)
	_ = raw
	if err != nil {
		// El JPEG se genera codificando una imagen con la stdlib.
	}
	img := image.NewRGBA(image.Rect(0, 0, 80, 40))
	for y := 0; y < 40; y++ {
		for x := 0; x < 80; x++ {
			img.SetRGBA(x, y, color.RGBA{R: 180, G: 90, B: 30, A: 255})
		}
	}
	var buffer bytes.Buffer
	if err := jpeg.Encode(&buffer, img, nil); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(source, buffer.Bytes(), 0o644); err != nil {
		t.Fatal(err)
	}
	result, err := Prepare(source, Options{CacheRoot: filepath.Join(dir, "cache"), MaxImage: 64})
	if err != nil {
		t.Fatalf("Prepare JPEG falló: %v", err)
	}
	if result.Kind != "image" || result.HasAlpha || result.Atlas || result.Frames != 1 ||
		result.Width != 64 || result.Height != 32 {
		t.Fatalf("resultado JPEG inesperado: %+v", result)
	}
}

func TestPrepareAnimatedGIFWithoutFFmpeg(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "anim.gif")
	palette := color.Palette{
		color.RGBA{R: 0, G: 0, B: 0, A: 255},
		color.RGBA{R: 255, G: 0, B: 0, A: 255},
		color.RGBA{R: 0, G: 255, B: 0, A: 255},
		color.RGBA{R: 0, G: 0, B: 255, A: 255},
	}
	frames := make([]*image.Paletted, 3)
	for index, paletteIndex := range []uint8{1, 2, 3} {
		frame := image.NewPaletted(image.Rect(0, 0, 4, 3), palette)
		for y := 0; y < 3; y++ {
			for x := 0; x < 4; x++ {
				frame.SetColorIndex(x, y, paletteIndex)
			}
		}
		frames[index] = frame
	}
	writeAnimatedGIF(t, source, frames, []int{10, 10, 10}, []byte{gif.DisposalNone, gif.DisposalNone, gif.DisposalNone})
	cache := filepath.Join(dir, "cache")

	result, err := Prepare(source, Options{
		CacheRoot: cache,
		FFmpeg:    filepath.Join(dir, "ffmpeg-inexistente"),
	})
	if err != nil {
		t.Fatalf("Prepare GIF falló sin ffmpeg: %v", err)
	}
	if !result.Ok || result.Kind != "animated" || !result.Atlas || result.Cached ||
		result.Frames != 3 || result.FPS != 10 || result.Width != 4 || result.Height != 3 ||
		result.Columns != 2 || result.Rows != 2 || result.HasAlpha {
		t.Fatalf("resultado GIF inesperado: %+v", result)
	}
	if filepath.Base(result.Path) != "atlas.png" {
		t.Fatalf("el atlas GIF debe llamarse atlas.png: %s", result.Path)
	}
	atlas := decodeCachePNG(t, result.Path)
	if atlas.Bounds().Dx() != 8 || atlas.Bounds().Dy() != 6 {
		t.Fatalf("tamaño de atlas inesperado: %v", atlas.Bounds())
	}
	expectCell := func(cell int, want color.RGBA) {
		t.Helper()
		col := cell % result.Columns
		row := cell / result.Columns
		r, g, b, a := atlas.At(col*4+1, row*3+1).RGBA()
		got := color.RGBA{R: uint8(r >> 8), G: uint8(g >> 8), B: uint8(b >> 8), A: uint8(a >> 8)}
		if got != want {
			t.Fatalf("celda %d inesperada: got=%+v want=%+v", cell, got, want)
		}
	}
	expectCell(0, color.RGBA{R: 255, G: 0, B: 0, A: 255})
	expectCell(1, color.RGBA{R: 0, G: 255, B: 0, A: 255})
	expectCell(2, color.RGBA{R: 0, G: 0, B: 255, A: 255})
	// La celda sobrante del atlas es transparente.
	_, _, _, paddingAlpha := atlas.At(4+1, 3+1).RGBA()
	if paddingAlpha != 0 {
		t.Fatalf("la celda de relleno del atlas debe ser transparente: %d", paddingAlpha)
	}
	assertNoTempEntries(t, filepath.Join(cache, "textures"))

	repeat, err := Prepare(source, Options{
		CacheRoot: cache,
		FFmpeg:    filepath.Join(dir, "ffmpeg-inexistente"),
	})
	if err != nil {
		t.Fatal(err)
	}
	if !repeat.Cached || repeat.Path != result.Path || repeat.Frames != 3 {
		t.Fatalf("el GIF debió reutilizar la caché: %+v", repeat)
	}
}

func TestGIFSamplingTransparencyAndDisposal(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "sample.gif")
	palette := make(color.Palette, 0, 32)
	for value := 0; value < 32; value++ {
		palette = append(palette, color.RGBA{R: uint8(value * 8), G: uint8(value * 8), B: uint8(value * 8), A: 255})
	}
	frames := make([]*image.Paletted, 20)
	for index := range frames {
		frame := image.NewPaletted(image.Rect(0, 0, 2, 2), palette)
		for y := 0; y < 2; y++ {
			for x := 0; x < 2; x++ {
				frame.SetColorIndex(x, y, uint8(index))
			}
		}
		frames[index] = frame
	}
	writeAnimatedGIF(t, source, frames, make([]int, 20), make([]byte, 20))
	cache := filepath.Join(dir, "cache")
	result, err := Prepare(source, Options{CacheRoot: cache, MaxFrames: 5, FPS: 10})
	if err != nil {
		t.Fatalf("Prepare GIF muestreado falló: %v", err)
	}
	if result.Frames != 5 || result.Columns != 3 || result.Rows != 2 || result.Kind != "animated" {
		t.Fatalf("muestreo GIF inesperado: %+v", result)
	}
	if result.FPS != 3 { // round(5 / 2.0s) = 3 (metadato; manda durationMs)
		t.Fatalf("fps efectivo inesperado: %d", result.FPS)
	}
	if result.DurationMs != 2000 {
		t.Fatalf("durationMs del muestreo debe ser la duración entera (2000): %d", result.DurationMs)
	}
	atlas := decodeCachePNG(t, result.Path)
	// Muestreo temporal uniforme por centros de intervalo (20 fotogramas,
	// 5 celdas): centros en 2, 6, 10, 14, 18 -> índices 2, 6, 10, 14, 18.
	wantIndices := []int{2, 6, 10, 14, 18}
	for cell, wantIndex := range wantIndices {
		col := cell % result.Columns
		row := cell / result.Columns
		r, _, _, _ := atlas.At(col*2, row*2).RGBA()
		got := int(r>>8) / 8
		if got != wantIndex {
			t.Fatalf("celda %d: got índice %d want %d", cell, got, wantIndex)
		}
	}

	// GIF transparente y con disposal anterior.
	transSource := filepath.Join(dir, "transparente.gif")
	transPalette := color.Palette{
		color.RGBA{R: 255, G: 0, B: 0, A: 255},
		color.RGBA{R: 0, G: 0, B: 0, A: 0},
	}
	base := image.NewPaletted(image.Rect(0, 0, 3, 3), transPalette)
	for y := 0; y < 3; y++ {
		for x := 0; x < 3; x++ {
			base.SetColorIndex(x, y, 0)
		}
		// El decodificador Go trata el índice transparente como alfa 0.
	}
	base.SetColorIndex(1, 1, 1)
	second := image.NewPaletted(image.Rect(0, 0, 3, 3), transPalette)
	for y := 0; y < 3; y++ {
		for x := 0; x < 3; x++ {
			second.SetColorIndex(x, y, 1)
		}
	}
	second.SetColorIndex(0, 0, 0)
	writeAnimatedGIF(t, transSource, []*image.Paletted{base, second}, []int{10, 10},
		[]byte{gif.DisposalNone, gif.DisposalNone})
	transResult, err := Prepare(transSource, Options{CacheRoot: cache})
	if err != nil {
		t.Fatalf("Prepare GIF transparente falló: %v", err)
	}
	if !transResult.HasAlpha || transResult.Frames != 2 {
		t.Fatalf("GIF transparente inesperado: %+v", transResult)
	}
	transAtlas := decodeCachePNG(t, transResult.Path)
	// En el segundo fotograma el (1,1) sigue transparente: allí ambos
	// fotogramas usan el índice transparente y no hay nada debajo.
	_, _, _, a0 := transAtlas.At(transResult.Width+1, 1).RGBA()
	if a0 != 0 {
		t.Fatalf("el segundo fotograma debió conservar transparencia: %d", a0)
	}
}

func TestOptionsClampAndAtlasLimits(t *testing.T) {
	opts := normalizeOptions(Options{MaxTile: 1, MaxImage: 999999, FPS: -3, MaxFrames: 9999})
	if opts.MaxTile != minMaxTile || opts.MaxImage != maxMaxImage ||
		opts.FPS != defaultFPS || opts.MaxFrames != maxMaxFrames {
		t.Fatalf("clamps inesperados: %+v", opts)
	}
	opts = normalizeOptions(Options{})
	if opts.MaxTile != defaultMaxTile || opts.MaxImage != defaultMaxImage ||
		opts.FPS != defaultFPS || opts.MaxFrames != defaultMaxFrames {
		t.Fatalf("defaults inesperados: %+v", opts)
	}
	if limit := atlasFrameLimit(1024, 1024, 120); limit != 64 {
		t.Fatalf("límite de atlas 1024px inesperado: %d", limit)
	}
	if limit := atlasFrameLimit(384, 384, 120); limit != 120 {
		t.Fatalf("límite de atlas 384px inesperado: %d", limit)
	}
	cases := map[int][2]int{
		1: {1, 1}, 2: {2, 1}, 3: {2, 2}, 4: {2, 2}, 5: {3, 2}, 24: {5, 5},
	}
	for frames, want := range cases {
		cols, rows := atlasLayout(frames)
		if cols != want[0] || rows != want[1] {
			t.Fatalf("atlasLayout(%d)=(%d,%d), want %v", frames, cols, rows, want)
		}
	}

	// Un GIF grande con maxTile al máximo queda limitado por el atlas.
	dir := t.TempDir()
	source := filepath.Join(dir, "muchos.gif")
	palette := color.Palette{color.Black, color.White}
	frames := make([]*image.Paletted, 80)
	for index := range frames {
		frame := image.NewPaletted(image.Rect(0, 0, 8, 8), palette)
		frame.SetColorIndex(index%2, 0, uint8(index%2))
		frames[index] = frame
	}
	writeAnimatedGIF(t, source, frames, make([]int, 80), make([]byte, 80))
	result, err := Prepare(source, Options{CacheRoot: filepath.Join(dir, "cache"), MaxTile: 1024, MaxFrames: 120})
	if err != nil {
		t.Fatalf("Prepare GIF grande falló: %v", err)
	}
	// Las celdas reales son 8x8, caben 80; las opciones se respetan.
	if result.Frames != 80 || result.Width != 8 || result.Height != 8 {
		t.Fatalf("GIF pequeño con opciones grandes inesperado: %+v", result)
	}

	// Imagen pequeña con maxTile mínimo: se escala a 16 px de lado mayor.
	tall := filepath.Join(dir, "tall.png")
	img := image.NewRGBA(image.Rect(0, 0, 40, 20))
	writePNGFile(t, tall, img)
	if _, err := Prepare(tall, Options{CacheRoot: filepath.Join(dir, "cache"), MaxImage: 16}); err != nil {
		t.Fatalf("Prepare imagen pequeña falló: %v", err)
	}
}

func TestExtractStillWithFFmpegScalesBeforeDecode(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "clip.webm")
	if err := os.WriteFile(source, []byte("\x1a\x45\xdf\xa3video"), 0o644); err != nil {
		t.Fatal(err)
	}
	framePath := filepath.Join(dir, "frame.png")
	img := image.NewRGBA(image.Rect(0, 0, 8, 4))
	writePNGFile(t, framePath, img)
	logPath := filepath.Join(dir, "ffmpeg.log")
	script := filepath.Join(dir, "ffmpeg-poster")
	body := "#!/bin/sh\n" +
		"printf '%s\\n' \"$*\" >> " + logPath + "\n" +
		"for last; do :; done\n" +
		"cp " + framePath + " \"$last\"\n" +
		"exit 0\n"
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	decoded, err := extractStillWithFFmpeg(source, script, Options{MaxTile: 384})
	if err != nil || decoded == nil || decoded.Bounds().Dx() != 8 {
		t.Fatalf("extracción de póster inesperada: decoded=%v err=%v", decoded, err)
	}
	rawLog, err := os.ReadFile(logPath)
	if err != nil {
		t.Fatal(err)
	}
	log := string(rawLog)
	for _, want := range []string{"-threads 2", "scale='min(384,iw)':-2:flags=lanczos"} {
		if !strings.Contains(log, want) {
			t.Fatalf("el póster debe escalar dentro de ffmpeg (%q): %q", want, log)
		}
	}
}

func TestVideoRequiresFFmpegAndFailureCleansTemps(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "clip.mp4")
	if err := os.WriteFile(source, []byte("\x00\x00\x00\x18ftypisom\x00\x00\x02\x00isomiso2"), 0o644); err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(dir, "cache")

	if _, err := Prepare(source, Options{CacheRoot: cache, FFmpeg: "/no/existe/ffmpeg"}); err == nil {
		t.Fatal("un vídeo sin ffmpeg debe devolver error controlado")
	}

	script := filepath.Join(dir, "ffmpeg-falla")
	body := "#!/bin/sh\necho \"$*\" >> " + filepath.Join(dir, "ffmpeg.log") + "\nexit 7\n"
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	if _, err := Prepare(source, Options{CacheRoot: cache, FFmpeg: script}); err == nil {
		t.Fatal("un ffmpeg que falla debe devolver error controlado para vídeo")
	}
	texturesDir := filepath.Join(cache, "textures")
	assertNoTempEntries(t, texturesDir)
	rawLog, err := os.ReadFile(filepath.Join(dir, "ffmpeg.log"))
	if err != nil {
		t.Fatal(err)
	}
	log := string(rawLog)
	for _, want := range []string{"-an", "-sn", "-dn", "-threads 2", "-filter_threads 2", "fps='min(source_fps,10)'", "scale='min(384,iw)':-2:flags=lanczos", "-frames:v 240"} {
		if !strings.Contains(log, want) {
			t.Fatalf("faltó %q en los argumentos de ffmpeg: %s", want, log)
		}
	}
}

func TestVideoFakeFFmpegBuildsAtlasAndCaches(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "clip.webm")
	if err := os.WriteFile(source, []byte("\x1a\x45\xdf\xa3video"), 0o644); err != nil {
		t.Fatal(err)
	}
	framePath := filepath.Join(dir, "frame.png")
	frameImg := image.NewNRGBA(image.Rect(0, 0, 6, 4))
	for y := 0; y < 4; y++ {
		for x := 0; x < 6; x++ {
			frameImg.SetNRGBA(x, y, color.NRGBA{R: 200, G: 50, B: 20, A: 255})
		}
	}
	writePNGFile(t, framePath, frameImg)
	logPath := filepath.Join(dir, "ffmpeg.log")
	script := filepath.Join(dir, "ffmpeg-ok")
	body := `#!/bin/sh
printf '%s\n' "$*" >> ` + logPath + `
for last; do :; done
dir=$(dirname "$last")
base=$(basename "$last")
for n in 0001 0002 0003; do
  out="$dir/$(printf '%s' "$base" | sed "s/%04d/$n/")"
  cp ` + framePath + ` "$out"
done
exit 0
`
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(dir, "cache")
	opts := Options{CacheRoot: cache, MaxTile: 384, FPS: 10, MaxFrames: 24, FFmpeg: script}
	first, err := Prepare(source, opts)
	if err != nil {
		t.Fatalf("Prepare vídeo con ffmpeg falso falló: %v", err)
	}
	if first.Kind != "video" || !first.Atlas || first.Cached || first.Frames != 3 ||
		first.FPS != 10 || first.Width != 6 || first.Height != 4 ||
		first.Columns != 2 || first.Rows != 2 || first.HasAlpha {
		t.Fatalf("resultado de vídeo inesperado: %+v", first)
	}
	atlas := decodeCachePNG(t, first.Path)
	if atlas.Bounds().Dx() != 12 || atlas.Bounds().Dy() != 8 {
		t.Fatalf("atlas de vídeo con tamaño inesperado: %v", atlas.Bounds())
	}
	assertNoTempEntries(t, filepath.Join(cache, "textures"))

	second, err := Prepare(source, opts)
	if err != nil {
		t.Fatal(err)
	}
	if !second.Cached || second.Path != first.Path {
		t.Fatalf("el vídeo debió cachearse: %+v", second)
	}
	rawLog, _ := os.ReadFile(logPath)
	if strings.Count(string(rawLog), "\n") != 1 {
		t.Fatalf("la caché válida no debió repetir ffmpeg: %q", rawLog)
	}
}

func TestDefaultVideoSamplingKeepsUsefulPlaybackCadence(t *testing.T) {
	opts := normalizeOptions(Options{})
	frames, filter := videoSampling(20467, opts)
	if frames != 204 || filter != "fps=204000/20467" {
		t.Fatalf("un clip de 20,467 s debe conservar ~10 fps: frames=%d filter=%q", frames, filter)
	}
	frameMs := effectiveLoopDurationMs(20467, frames, opts.FPS) / frames
	if frameMs < 95 || frameMs > 105 {
		t.Fatalf("la cadencia por defecto debe rondar 100 ms, no parecer estática: %d ms", frameMs)
	}

	// El tope sigue acotando fuentes largas sin volver al mínimo de 24 celdas.
	frames, filter = videoSampling(60000, opts)
	if frames != defaultMaxFrames || filter != "fps=240000/60000" {
		t.Fatalf("el presupuesto de un minuto debe quedar acotado: frames=%d filter=%q", frames, filter)
	}
}

func TestVideoKnownDurationSamplesWholeLoop(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "largo.webm")
	if err := os.WriteFile(source, []byte("\x1a\x45\xdf\xa3video"), 0o644); err != nil {
		t.Fatal(err)
	}
	frames := make([]*image.RGBA, 3)
	for cell := 0; cell < 3; cell++ {
		img := image.NewRGBA(image.Rect(0, 0, 4, 3))
		red := uint8(40 + cell*80)
		for y := 0; y < 3; y++ {
			for x := 0; x < 4; x++ {
				img.SetRGBA(x, y, color.RGBA{R: red, A: 255})
			}
		}
		frames[cell] = img
	}
	framePaths := make([]string, 0, len(frames))
	for i, img := range frames {
		p := filepath.Join(dir, "frame-src-"+string(rune('0'+i))+".png")
		writePNGFile(t, p, img)
		framePaths = append(framePaths, p)
	}
	ffmpegLog := filepath.Join(dir, "ffmpeg.log")
	probeLog := filepath.Join(dir, "ffprobe.log")
	script := filepath.Join(dir, "ffmpeg")
	body := "#!/bin/sh\n" +
		"printf '%s\\n' \"$*\" >> " + ffmpegLog + "\n" +
		"for last; do :; done\n" +
		"dir=$(dirname \"$last\")\n" +
		"base=$(basename \"$last\")\n" +
		"for spec in 0001:" + framePaths[0] + " 0002:" + framePaths[1] + " 0003:" + framePaths[2] + "; do\n" +
		"  n=${spec%%:*}; src=${spec#*:}; out=\"$dir/$(printf '%s' \"$base\" | sed \"s/%04d/$n/\")\"; cp \"$src\" \"$out\"\n" +
		"done\nexit 0\n"
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	probe := filepath.Join(dir, "ffprobe")
	probeBody := "#!/bin/sh\n" +
		"printf '%s\\n' \"$*\" >> " + probeLog + "\n" +
		"printf '%s\\n' '{\"streams\":[{\"duration\":\"20.466667\"}],\"format\":{\"duration\":\"20.466667\"}}'\n"
	if err := os.WriteFile(probe, []byte(probeBody), 0o755); err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(dir, "cache")
	opts := Options{CacheRoot: cache, MaxTile: 384, FPS: 10, MaxFrames: 24, FFmpeg: script}
	result, err := Prepare(source, opts)
	if err != nil {
		t.Fatalf("Prepare vídeo largo falló: %v", err)
	}
	if result.Frames != 3 || result.DurationMs != 20467 {
		t.Fatalf("el bucle debe conservar la duración entera: %+v", result)
	}
	rawLog, err := os.ReadFile(ffmpegLog)
	if err != nil {
		t.Fatal(err)
	}
	log := string(rawLog)
	if !strings.Contains(log, "fps=24000/20467") || !strings.Contains(log, "-frames:v 24") {
		t.Fatalf("ffmpeg debe repartir por tiempo sobre todo el vídeo: %q", log)
	}
	rawProbe, err := os.ReadFile(probeLog)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(rawProbe), "ffprobe") && !strings.Contains(string(rawProbe), "-show_entries") {
		t.Fatalf("ffprobe debió consultar la duración: %q", string(rawProbe))
	}
	atlas := decodeCachePNG(t, result.Path)
	for cell, wantRed := range []uint8{40, 120, 200} {
		col := cell % result.Columns
		row := cell / result.Columns
		r, _, _, a := atlas.At(col*result.Width, row*result.Height).RGBA()
		if uint8(r>>8) != wantRed || uint8(a>>8) != 255 {
			t.Fatalf("celda %d inesperada: r=%d a=%d want r=%d", cell, r>>8, a>>8, wantRed)
		}
	}
}

func TestUnsupportedImageFallbackAndRemoteRejection(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "imagen.webp")
	if err := os.WriteFile(source, []byte("RIFF\x20\x00\x00\x00WEBPVP8 "), 0o644); err != nil {
		t.Fatal(err)
	}
	result, err := Prepare(source, Options{CacheRoot: filepath.Join(dir, "cache"), FFmpeg: filepath.Join(dir, "sin-ffmpeg")})
	if err != nil {
		t.Fatalf("formato no soportado sin ffmpeg no debe fallar: %v", err)
	}
	if !result.Ok || result.Kind != "image" || result.Cached || result.Optimized ||
		result.Path != realPath(source) || result.Atlas || result.Frames != 1 ||
		result.FPS != 0 || result.Columns != 1 || result.Rows != 1 || result.Recipe != "v4" {
		t.Fatalf("fallback de formato no soportado inesperado: %+v", result)
	}

	failScript := filepath.Join(dir, "ffmpeg-falla")
	if err := os.WriteFile(failScript, []byte("#!/bin/sh\nexit 3\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	failedFallback, err := Prepare(source, Options{CacheRoot: filepath.Join(dir, "cache2"), FFmpeg: failScript})
	if err != nil {
		t.Fatalf("si ffmpeg falla en imagen no soportada se devuelve el original: %v", err)
	}
	if failedFallback.Cached || failedFallback.Optimized || failedFallback.Path != realPath(source) || !failedFallback.Ok {
		t.Fatalf("fallback con ffmpeg fallido inesperado: %+v", failedFallback)
	}

	for _, bad := range []string{
		"https://ejemplo.invalid/fondo.png",
		"data:image/png;base64,AAAA",
		"file:///tmp/fondo.png",
	} {
		if _, err := Prepare(bad, Options{CacheRoot: filepath.Join(dir, "cache3")}); err == nil {
			t.Fatalf("debió rechazar URL remota/data: %s", bad)
		}
	}

	staticGIF := filepath.Join(dir, "estatico.gif")
	palette := color.Palette{color.Black, color.White}
	frame := image.NewPaletted(image.Rect(0, 0, 2, 2), palette)
	frame.SetColorIndex(1, 1, 1)
	writeAnimatedGIF(t, staticGIF, []*image.Paletted{frame}, []int{10}, []byte{gif.DisposalNone})
	staticResult, err := Prepare(staticGIF, Options{CacheRoot: filepath.Join(dir, "cache4")})
	if err != nil {
		t.Fatalf("GIF estático falló: %v", err)
	}
	if staticResult.Kind != "image" || staticResult.Atlas || staticResult.Frames != 1 {
		t.Fatalf("un GIF de un fotograma debe tratarse como imagen: %+v", staticResult)
	}
}

func TestPruneCacheEntriesAndBytes(t *testing.T) {
	dir := t.TempDir()
	now := time.Now()
	for index := 0; index < 40; index++ {
		entry := filepath.Join(dir, "entry-"+string(rune('a'+index/26))+string(rune('a'+index%26)))
		if err := os.MkdirAll(entry, 0o755); err != nil {
			t.Fatal(err)
		}
		meta := filepath.Join(entry, "meta.json")
		if err := os.WriteFile(meta, []byte("{}"), 0o644); err != nil {
			t.Fatal(err)
		}
		stamp := now.Add(time.Duration(index) * time.Second)
		_ = os.Chtimes(meta, stamp, stamp)
	}
	keep := filepath.Join(dir, "entry-aa")
	pruneCache(dir, keep)
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) > maxCacheEntries {
		t.Fatalf("la poda dejó demasiadas entradas: %d", len(entries))
	}
	if _, err := os.Stat(keep); err != nil {
		t.Fatalf("la poda no debe borrar la entrada actual: %v", err)
	}
	if _, err := os.Stat(filepath.Join(dir, "entry-ab")); err == nil {
		t.Fatal("la poda debió eliminar la entrada más antigua")
	}

	// Límite de bytes: un archivo disperso enorme debe expulsarse.
	bigDir := t.TempDir()
	bigEntry := filepath.Join(bigDir, "grande")
	smallEntry := filepath.Join(bigDir, "pequena")
	for _, entry := range []string{bigEntry, smallEntry} {
		if err := os.MkdirAll(entry, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	bigFile, err := os.Create(filepath.Join(bigEntry, "atlas.png"))
	if err != nil {
		t.Fatal(err)
	}
	if err := bigFile.Truncate(maxCacheBytes + 4096); err != nil {
		t.Fatal(err)
	}
	_ = bigFile.Close()
	old := now.Add(-time.Hour)
	_ = os.Chtimes(bigEntry, old, old)
	_ = os.Chtimes(filepath.Join(bigEntry, "atlas.png"), old, old)
	if err := os.WriteFile(filepath.Join(smallEntry, "meta.json"), []byte("{}"), 0o644); err != nil {
		t.Fatal(err)
	}
	pruneCache(bigDir, smallEntry)
	if _, err := os.Stat(bigEntry); err == nil {
		t.Fatal("la poda por bytes debió eliminar la entrada enorme")
	}
	if _, err := os.Stat(smallEntry); err != nil {
		t.Fatalf("la poda no debe borrar la entrada actual pequeña: %v", err)
	}
}

func writeSolidGIF(t *testing.T, path string, width, height int, palette color.Palette, indices []uint8, delays []int) {
	t.Helper()
	frames := make([]*image.Paletted, len(indices))
	for index, paletteIndex := range indices {
		frame := image.NewPaletted(image.Rect(0, 0, width, height), palette)
		for y := 0; y < height; y++ {
			for x := 0; x < width; x++ {
				frame.SetColorIndex(x, y, paletteIndex)
			}
		}
		frames[index] = frame
	}
	disposal := make([]byte, len(indices))
	writeAnimatedGIF(t, path, frames, delays, disposal)
}

func TestPosterGIFWithoutFFmpeg(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "poster.gif")
	palette := color.Palette{
		color.RGBA{R: 255, G: 0, B: 0, A: 255},
		color.RGBA{R: 0, G: 255, B: 0, A: 255},
		color.RGBA{R: 0, G: 0, B: 255, A: 255},
	}
	writeSolidGIF(t, source, 4, 3, palette, []uint8{0, 1, 2}, []int{10, 10, 10})
	cache := filepath.Join(dir, "cache")
	opts := Options{CacheRoot: cache, FFmpeg: filepath.Join(dir, "ffmpeg-inexistente")}

	first, err := Poster(source, opts)
	if err != nil {
		t.Fatalf("Poster GIF sin ffmpeg falló: %v", err)
	}
	if !first.Ok || first.Kind != "image" || first.Cached || first.Atlas ||
		first.Frames != 1 || filepath.Base(first.Path) != "poster.png" ||
		first.Poster != first.Path {
		t.Fatalf("resultado poster GIF inesperado: %+v", first)
	}
	posterImg := decodeCachePNG(t, first.Path)
	if posterImg.Bounds().Dx() != 4 || posterImg.Bounds().Dy() != 3 {
		t.Fatalf("dimensiones del poster GIF inesperadas: %v", posterImg.Bounds())
	}
	r, g, b, a := posterImg.At(1, 1).RGBA()
	if r>>8 != 255 || g>>8 != 0 || b>>8 != 0 || a>>8 != 255 {
		t.Fatalf("el poster debe ser el primer fotograma (rojo): r=%d g=%d b=%d a=%d", r>>8, g>>8, b>>8, a>>8)
	}
	entryDir := filepath.Dir(first.Path)
	if _, err := os.Stat(filepath.Join(entryDir, "poster.json")); err != nil {
		t.Fatalf("falta poster.json: %v", err)
	}
	if _, err := os.Stat(filepath.Join(entryDir, "meta.json")); err == nil {
		t.Fatal("Poster no debe crear meta.json")
	}
	rawMeta, err := os.ReadFile(filepath.Join(entryDir, "poster.json"))
	if err != nil {
		t.Fatal(err)
	}
	var meta posterMeta
	if err := json.Unmarshal(rawMeta, &meta); err != nil {
		t.Fatalf("poster.json inválido: %v", err)
	}
	if meta.Recipe != recipeVersion || meta.MaxTile != defaultMaxTile || meta.Source == "" {
		t.Fatalf("poster.json inesperado: %+v", meta)
	}
	assertNoTempEntries(t, filepath.Join(cache, "textures"))

	second, err := Poster(source, opts)
	if err != nil {
		t.Fatal(err)
	}
	if !second.Cached || second.Path != first.Path {
		t.Fatalf("el segundo Poster debió reutilizar la caché: %+v", second)
	}
	// Prepare tras Poster expone Poster en la misma entrada.
	prepared, err := Prepare(source, opts)
	if err != nil {
		t.Fatalf("Prepare tras Poster falló: %v", err)
	}
	if prepared.Cached || prepared.Path == first.Path || prepared.Poster != first.Path {
		t.Fatalf("Prepare tras Poster debe exponer el poster ya creado: %+v", prepared)
	}
	if prepared.DurationMs != 300 {
		t.Fatalf("durationMs del GIF debe ser suma de delays*10 (300): %d", prepared.DurationMs)
	}
	// La segunda preparación reutiliza meta.json (poster_file persistido).
	repeated, err := Prepare(source, opts)
	if err != nil {
		t.Fatal(err)
	}
	if !repeated.Cached || repeated.Poster != first.Path || repeated.DurationMs != 300 {
		t.Fatalf("la caché debe conservar poster y duración: %+v", repeated)
	}
}

func TestPosterPNGScalesToTile(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "foto.png")
	img := image.NewNRGBA(image.Rect(0, 0, 1200, 600))
	for y := 0; y < 600; y++ {
		for x := 0; x < 1200; x++ {
			img.SetNRGBA(x, y, color.NRGBA{R: 40, G: 120, B: 200, A: 255})
		}
	}
	writePNGFile(t, source, img)
	cache := filepath.Join(dir, "cache")
	opts := Options{CacheRoot: cache, MaxTile: 200}

	first, err := Poster(source, opts)
	if err != nil {
		t.Fatalf("Poster PNG falló: %v", err)
	}
	if first.Cached || filepath.Base(first.Path) != "poster.png" {
		t.Fatalf("poster PNG inesperado: %+v", first)
	}
	posterImg := decodeCachePNG(t, first.Path)
	if posterImg.Bounds().Dx() != 200 || posterImg.Bounds().Dy() != 100 {
		t.Fatalf("el poster PNG debe escalar al tile: %v", posterImg.Bounds())
	}
	second, err := Poster(source, opts)
	if err != nil {
		t.Fatal(err)
	}
	if !second.Cached || second.Path != first.Path {
		t.Fatalf("el segundo Poster PNG debió ser cached: %+v", second)
	}
	// Un MaxTile distinto usa otra entrada/clave.
	other, err := Poster(source, Options{CacheRoot: cache, MaxTile: 100})
	if err != nil {
		t.Fatal(err)
	}
	if other.Cached || other.Path == first.Path {
		t.Fatalf("otro MaxTile debe generar otro poster: %+v", other)
	}
}

func TestCheckCachedHitAndMiss(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "foto.png")
	img := image.NewRGBA(image.Rect(0, 0, 40, 20))
	writePNGFile(t, source, img)
	cache := filepath.Join(dir, "cache")
	opts := Options{CacheRoot: cache, MaxImage: 64}

	if _, err := CheckCached(source, opts); err == nil {
		t.Fatal("--check sin caché debe fallar")
	} else if controlled, ok := err.(*Error); !ok || controlled.Code != 1 ||
		!strings.Contains(controlled.Message, "sin caché") {
		t.Fatalf("error de --check inesperado: %v", err)
	}

	prepared, err := Prepare(source, opts)
	if err != nil {
		t.Fatalf("Prepare falló: %v", err)
	}
	hit, err := CheckCached(source, opts)
	if err != nil {
		t.Fatalf("--check con caché falló: %v", err)
	}
	if !hit.Cached || hit.Path != prepared.Path || !hit.Ok {
		t.Fatalf("--check debe devolver cached:true: %+v", hit)
	}
	// Otra opción distinta no tiene hit.
	if _, err := CheckCached(source, Options{CacheRoot: cache, MaxImage: 128}); err == nil {
		t.Fatal("--check con otras opciones debe fallar")
	}
}

func TestGIFLargeGateUsesFFmpegFirst(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "grande.gif")
	palette := color.Palette{
		color.RGBA{R: 255, G: 0, B: 0, A: 255},
		color.RGBA{R: 0, G: 255, B: 0, A: 255},
	}
	writeSolidGIF(t, source, 4, 3, palette, []uint8{0, 1}, []int{10, 10})
	cache := filepath.Join(dir, "cache")

	framePath := filepath.Join(dir, "frame.png")
	frameImg := image.NewRGBA(image.Rect(0, 0, 4, 3))
	for y := 0; y < 3; y++ {
		for x := 0; x < 4; x++ {
			frameImg.SetRGBA(x, y, color.RGBA{R: 10, G: 20, B: 30, A: 255})
		}
	}
	writePNGFile(t, framePath, frameImg)
	logPath := filepath.Join(dir, "ffmpeg.log")
	script := filepath.Join(dir, "ffmpeg-ok")
	body := "#!/bin/sh\n" +
		"printf '%s\\n' \"$*\" >> " + logPath + "\n" +
		"for last; do :; done\n" +
		"dir=$(dirname \"$last\")\n" +
		"base=$(basename \"$last\")\n" +
		"for n in 0001 0002; do\n" +
		"  out=\"$dir/$(printf '%s' \"$base\" | sed \"s/%04d/$n/\")\"\n" +
		"  cp " + framePath + " \"$out\"\n" +
		"done\n" +
		"exit 0\n"
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}

	origThreshold := gifFFmpegFirstBytes
	gifFFmpegFirstBytes = 1
	defer func() { gifFFmpegFirstBytes = origThreshold }()

	result, err := Prepare(source, Options{CacheRoot: cache, FFmpeg: script})
	if err != nil {
		t.Fatalf("Prepare GIF grande con ffmpeg falló: %v", err)
	}
	if result.Kind != "animated" || result.Frames != 2 {
		t.Fatalf("resultado del gate inesperado: %+v", result)
	}
	rawLog, err := os.ReadFile(logPath)
	if err != nil {
		t.Fatalf("el gate debió llamar a ffmpeg: %v", err)
	}
	if !strings.Contains(string(rawLog), "frame-%04d.png") {
		t.Fatalf("la ruta ffmpeg debió extraer frame-%%04d.png: %q", rawLog)
	}

	// GIF pequeño: no se llama a ffmpeg (rutas Go puras).
	gifFFmpegFirstBytes = origThreshold
	smallSource := filepath.Join(dir, "pequeno.gif")
	writeSolidGIF(t, smallSource, 4, 3, palette, []uint8{0, 1}, []int{10, 10})
	failLog := filepath.Join(dir, "ffmpeg-pequeno.log")
	failScript := filepath.Join(dir, "ffmpeg-falla-reg")
	failBody := "#!/bin/sh\n" +
		"printf '%s\\n' \"$*\" >> " + failLog + "\n" +
		"exit 9\n"
	if err := os.WriteFile(failScript, []byte(failBody), 0o755); err != nil {
		t.Fatal(err)
	}
	smallResult, err := Prepare(smallSource, Options{CacheRoot: filepath.Join(dir, "cache2"), FFmpeg: failScript})
	if err != nil {
		t.Fatalf("GIF pequeño sin ffmpeg válido falló: %v", err)
	}
	if smallResult.Kind != "animated" || smallResult.Frames != 2 {
		t.Fatalf("resultado GIF pequeño inesperado: %+v", smallResult)
	}
	if _, err := os.Stat(failLog); err == nil {
		t.Fatal("un GIF pequeño no debe llamar a ffmpeg")
	}
}

func TestProcessGIFLargeFallsBackToGoAfterFFmpegFailure(t *testing.T) {
	dir := t.TempDir()
	source := filepath.Join(dir, "grande.gif")
	palette := color.Palette{
		color.RGBA{R: 255, G: 0, B: 0, A: 255},
		color.RGBA{R: 0, G: 255, B: 0, A: 255},
	}
	writeSolidGIF(t, source, 4, 3, palette, []uint8{0, 1}, []int{10, 10})
	logPath := filepath.Join(dir, "ffmpeg.log")
	script := filepath.Join(dir, "ffmpeg-falla")
	body := "#!/bin/sh\n" +
		"printf '%s\\n' \"$*\" >> " + logPath + "\n" +
		"exit 9\n"
	if err := os.WriteFile(script, []byte(body), 0o755); err != nil {
		t.Fatal(err)
	}
	origThreshold := gifFFmpegFirstBytes
	gifFFmpegFirstBytes = 1
	defer func() { gifFFmpegFirstBytes = origThreshold }()

	result, err := Prepare(source, Options{CacheRoot: filepath.Join(dir, "cache"), FFmpeg: script})
	if err != nil {
		t.Fatalf("un GIF grande debe caer a Go si ffmpeg falla: %v", err)
	}
	if result.Kind != "animated" || result.Frames != 2 {
		t.Fatalf("resultado de respaldo inesperado: %+v", result)
	}
	if _, err := os.Stat(logPath); err != nil {
		t.Fatalf("ffmpeg debió intentarse antes que Go: %v", err)
	}
}

func TestParseCLIPosterAndCheck(t *testing.T) {
	poster, err := parseCLI([]string{"poster", "/tmp/a.gif", "--cache", "/tmp/c", "--max-tile=128"})
	if err != nil {
		t.Fatalf("parseCLI poster falló: %v", err)
	}
	if poster.command != "poster" || poster.maxTile != 128 || poster.check {
		t.Fatalf("args poster inesperados: %+v", poster)
	}
	checkArgs, err := parseCLI([]string{"prepare", "--check", "/tmp/a.png"})
	if err != nil {
		t.Fatalf("parseCLI --check falló: %v", err)
	}
	if checkArgs.command != "prepare" || !checkArgs.check {
		t.Fatalf("args --check inesperados: %+v", checkArgs)
	}
	if _, err := parseCLI([]string{"poster"}); err == nil {
		t.Fatal("poster sin fuente debe fallar")
	}
}
