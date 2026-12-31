package wallpaper

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func minimalJPEG() []byte {
	var buf bytes.Buffer
	buf.Write([]byte{0xFF, 0xD8})
	app0 := []byte{'J', 'F', 'I', 'F', 0, 1, 1, 0, 0, 1, 0, 1, 0, 0}
	buf.Write([]byte{0xFF, 0xE0, 0x00, 0x10})
	buf.Write(app0)
	sof0 := []byte{8, 0x01, 0xE0, 0x02, 0x80, 1, 1, 0x11, 0}
	buf.Write([]byte{0xFF, 0xC0, 0x00, 11})
	buf.Write(sof0)
	buf.Write([]byte{0xFF, 0xDB, 0x00, 0x04, 0x00, 0x00})
	sos := []byte{1, 1, 0x00, 0, 63, 0}
	buf.Write([]byte{0xFF, 0xDA, 0x00, 8})
	buf.Write(sos)
	buf.Write(bytes.Repeat([]byte{0x01}, 32))
	buf.Write([]byte{0xFF, 0xD9})
	return buf.Bytes()
}

func minimalPNG() []byte {
	data := []byte{
		0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n',
		0, 0, 0, 13, 'I', 'H', 'D', 'R',
		0, 0, 0, 1, 0, 0, 0, 1,
		8, 2, 0, 0, 0, 0, 0, 0, 0,
	}
	return data
}

func minimalGIF() []byte {
	return []byte{'G', 'I', 'F', '8', '9', 'a', 1, 0, 1, 0, 0, 0, 0, 0x3B}
}

func minimalWebP() []byte {
	var buf bytes.Buffer
	buf.WriteString("RIFF")
	_ = binary.Write(&buf, binary.LittleEndian, uint32(16))
	buf.WriteString("WEBPVP8 ")
	_ = binary.Write(&buf, binary.LittleEndian, uint32(4))
	buf.Write([]byte{0, 0, 0, 0})
	return buf.Bytes()
}

func minimalBMP() []byte {
	buf := make([]byte, 54)
	copy(buf[:2], "BM")
	binary.LittleEndian.PutUint32(buf[2:6], 54)
	binary.LittleEndian.PutUint32(buf[10:14], 54)
	binary.LittleEndian.PutUint32(buf[14:18], 40)
	binary.LittleEndian.PutUint32(buf[18:22], 1)
	binary.LittleEndian.PutUint32(buf[22:26], 1)
	binary.LittleEndian.PutUint16(buf[26:28], 1)
	binary.LittleEndian.PutUint16(buf[28:30], 24)
	return buf
}

func minimalTIFF() []byte {
	buf := make([]byte, 26)
	copy(buf[:4], "II*\x00")
	binary.LittleEndian.PutUint32(buf[4:8], 8)
	binary.LittleEndian.PutUint16(buf[8:10], 1)
	return buf
}

func minimalSVG() []byte {
	return []byte(`<svg xmlns="http://www.w3.org/2000/svg"></svg>`)
}

func minimalAVIF() []byte {
	var buf bytes.Buffer
	buf.Write([]byte{0, 0, 0, 20})
	buf.WriteString("ftypavif")
	buf.Write([]byte{0, 0, 0, 0})
	buf.WriteString("mif1")
	return buf.Bytes()
}

func minimalMP4() []byte {
	var buf bytes.Buffer
	buf.Write([]byte{0, 0, 0, 20})
	buf.WriteString("ftypisom")
	buf.Write([]byte{0, 0, 0, 0})
	buf.WriteString("mp42")
	buf.Write([]byte{0, 0, 0, 8})
	buf.WriteString("moov")
	return buf.Bytes()
}

func minimalEBML(docType string) []byte {
	var body bytes.Buffer
	body.Write([]byte{0x42, 0x82, byte(0x80 | len(docType))})
	body.WriteString(docType)
	payload := body.Bytes()
	out := []byte{0x1A, 0x45, 0xDF, 0xA3, byte(0x80 | len(payload))}
	out = append(out, payload...)
	out = append(out, 0x18, 0x53, 0x80, 0x67, 0x80)
	return out
}

func minimalAVI() []byte {
	var buf bytes.Buffer
	buf.WriteString("RIFF")
	_ = binary.Write(&buf, binary.LittleEndian, uint32(12))
	buf.WriteString("AVI ")
	buf.WriteString("LIST")
	buf.Write([]byte{0, 0, 0, 0})
	return buf.Bytes()
}

func TestOnlineSourceAliasesAndHostAllowlist(t *testing.T) {
	if source, ok := normalizeOnlineSource(" wallhaven "); !ok || source != onlineWallhaven {
		t.Fatalf("wallhaven no normalizado: %q %v", source, ok)
	}
	if source, ok := normalizeOnlineSource("motionsbg"); !ok || source != onlineMotionBGs {
		t.Fatalf("alias motionsbg no aceptado: %q %v", source, ok)
	}
	if _, ok := normalizeOnlineSource("unsplash"); ok {
		t.Fatal("unsplash no debería estar soportado")
	}
	if err := validateOnlineURL(onlineWallhaven, "https://w.wallhaven.cc/full/ab/wallhaven-abcd12.jpg"); err != nil {
		t.Fatalf("URL válida de Wallhaven rechazada: %v", err)
	}
	if err := validateOnlineURL(onlineWallhaven, "https://motionbgs.com/dl/4k/1/"); err == nil {
		t.Fatal("Wallhaven no debe aceptar hosts de MotionBGs")
	}
	if err := validateOnlineURL(onlineMotionBGs, "https://motionbgs.com/dl/hd/1/"); err != nil {
		t.Fatalf("URL válida de MotionBGs rechazada: %v", err)
	}
	if err := validateOnlineURL(onlineMotionBGs, "http://127.0.0.1/x"); err == nil {
		t.Fatal("loopback debe bloquearse")
	}
	if err := validateOnlineURL(onlineWallhaven, "file:///etc/passwd"); err == nil {
		t.Fatal("file:// debe bloquearse")
	}
}

func TestParseWallhavenSearchAndDownloadedFlag(t *testing.T) {
	body := `{"data":[{"id":"abc123","path":"https://w.wallhaven.cc/full/ab/wallhaven-abc123.jpg","resolution":"3840x2160","file_size":12345,"purity":"sfw","category":"general","thumbs":{"large":"https://th.wallhaven.cc/lg/abc123.jpg","small":"https://th.wallhaven.cc/sm/abc123.jpg"}}],"meta":{"current_page":2,"last_page":7}}`
	page, err := parseWallhavenSearch(body, onlineWallhaven)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	if !page.Ok || page.Page != 2 || page.LastPage != 7 || len(page.Results) != 1 {
		t.Fatalf("respuesta inesperada: %+v", page)
	}
	item := page.Results[0]
	if item.ID != "abc123" || item.ThumbURL != "https://th.wallhaven.cc/lg/abc123.jpg" ||
		item.FullURL != "https://w.wallhaven.cc/full/ab/wallhaven-abc123.jpg" ||
		item.Resolution != "3840x2160" || item.Source != onlineWallhaven {
		t.Fatalf("item inesperado: %+v", item)
	}
}

func TestMotionbgsPathAndHTMLParsing(t *testing.T) {
	cases := []struct {
		query string
		page  int
		want  string
	}{
		{"", 1, "/"},
		{"", 3, "/3/"},
		{"Space  Wallpaper", 1, "/tag:space-wallpaper/"},
		{"space wallpaper", 2, "/tag:space-wallpaper/2/"},
	}
	for _, c := range cases {
		if got := motionbgsPath(c.query, c.page); got != c.want {
			t.Errorf("motionbgsPath(%q,%d) = %q, quiero %q", c.query, c.page, got, c.want)
		}
	}
	html := `<article><a title="Celestial Veil Live Wallpaper" href=/celestial-veil><span class=ttl>Celestial Veil</span><img src="/i/c/546x308/media/8626/celestial-veil.3840x2160.jpg"><span class=frm>4K</span></a></article>`
	results := parseMotionbgsHTML(html)
	if len(results) != 1 {
		t.Fatalf("resultados = %d, quiero 1", len(results))
	}
	r := results[0]
	if r.ID != "8626" || r.Title != "Celestial Veil" || r.Resolution != "3840x2160" {
		t.Fatalf("item motionbgs inesperado: %+v", r)
	}
	if r.ThumbURL != "https://motionbgs.com/i/c/546x308/media/8626/celestial-veil.3840x2160.jpg" {
		t.Fatalf("thumb = %q", r.ThumbURL)
	}
	if r.FullURL != "https://motionbgs.com/media/8626/celestial-veil.960x540.mp4" {
		t.Fatalf("fullUrl = %q", r.FullURL)
	}
}

func TestWallhavenSearchBuildsQueryAndMarksDownloaded(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		values, _ := url.ParseQuery(r.URL.RawQuery)
		if values.Get("q") != "cyberpunk" || values.Get("sorting") != "relevance" ||
			values.Get("atleast") != "1920x1080" || values.Get("categories") != "111" ||
			values.Get("purity") != "100" || values.Get("page") != "2" {
			t.Errorf("query inesperada: %s", r.URL.RawQuery)
		}
		_, _ = w.Write([]byte(`{"data":[{"id":"abc123","path":"https://w.wallhaven.cc/full/ab/wallhaven-abc123.jpg","resolution":"1920x1080","thumbs":{"large":"https://th.wallhaven.cc/lg/abc123.jpg"}}],"meta":{"current_page":2,"last_page":3}}`))
	}))
	defer server.Close()
	oldBase := wallhavenAPIBase
	wallhavenAPIBase = server.URL
	defer func() { wallhavenAPIBase = oldBase }()

	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "wallhaven-abc123.jpg"), []byte("ya"), 0o644); err != nil {
		t.Fatal(err)
	}
	resp, err := searchOnline(onlineOptions{
		Source: onlineWallhaven, Query: "cyberpunk", Page: 2, Dir: dir,
	})
	if err != nil {
		t.Fatalf("searchOnline: %v", err)
	}
	if len(resp.Results) != 1 || !resp.Results[0].Downloaded {
		t.Fatalf("respuesta inesperada: %+v", resp)
	}
}

func TestOnlineDownloadMotionbgsFallsBackToHDAndReusesExisting(t *testing.T) {
	hits := map[string]int{}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits[r.URL.Path]++
		switch r.URL.Path {
		case "/dl/4k/42/":
			http.Error(w, "sin 4k", http.StatusInternalServerError)
		case "/dl/hd/42/":
			w.Header().Set("Content-Type", "video/mp4")
			_, _ = w.Write(minimalMP4())
		default:
			http.NotFound(w, r)
		}
	}))
	defer server.Close()
	oldBase := motionbgsBase
	oldValidate := onlineValidateURL
	motionbgsBase = server.URL
	onlineValidateURL = func(string, string) error { return nil }
	defer func() {
		motionbgsBase = oldBase
		onlineValidateURL = oldValidate
	}()

	dir := t.TempDir()
	resp, err := downloadOnline(onlineOptions{
		Source: onlineMotionBGs, ID: "42", Title: "Demo", Dir: dir, Quality: "best",
	})
	if err != nil {
		t.Fatalf("downloadOnline: %v", err)
	}
	if resp.Path != filepath.Join(dir, "motionbgs-42.mp4") || resp.Kind != "video" || resp.Existed {
		t.Fatalf("respuesta inesperada: %+v", resp)
	}
	data, err := os.ReadFile(resp.Path)
	if err != nil || !strings.Contains(string(data), "ftyp") {
		t.Fatalf("archivo descargado inválido: %v %q", err, data)
	}
	if hits["/dl/4k/42/"] != 1 || hits["/dl/hd/42/"] != 1 {
		t.Fatalf("fallback no esperado: %+v", hits)
	}
	again, err := downloadOnline(onlineOptions{
		Source: onlineMotionBGs, ID: "42", Dir: dir, Quality: "best",
	})
	if err != nil || !again.Existed {
		t.Fatalf("segunda descarga debería reutilizar el archivo: %+v %v", again, err)
	}
	if hits["/dl/hd/42/"] != 1 {
		t.Fatalf("no debería volver a descargar: %+v", hits)
	}
}

func TestOnlineDownloadWallhavenValidatesAndSavesImage(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "image/jpeg")
		_, _ = w.Write(minimalJPEG())
	}))
	defer server.Close()
	oldValidate := onlineValidateURL
	onlineValidateURL = func(string, string) error { return nil }
	defer func() { onlineValidateURL = oldValidate }()

	dir := t.TempDir()
	dlURL := server.URL + "/full/ab/wallhaven-abc123.png"
	resp, err := downloadOnline(onlineOptions{
		Source: onlineWallhaven, ID: "abc123", URL: dlURL, Title: "Wall", Dir: dir,
	})
	if err != nil {
		t.Fatalf("downloadOnline: %v", err)
	}
	if filepath.Base(resp.Path) != "wallhaven-abc123.png" || resp.Kind != "image" || resp.Existed {
		t.Fatalf("respuesta inesperada: %+v", resp)
	}
	raw, _ := os.ReadFile(resp.Path)
	if len(raw) < 4 || raw[0] != 0xFF || raw[1] != 0xD8 {
		t.Fatalf("imagen inválida: %q", raw)
	}
	// Sin URL válida se rechaza antes de red.
	oldValidate = validateOnlineURL
	onlineValidateURL = validateOnlineURL
	badDir := t.TempDir()
	if _, err := downloadOnline(onlineOptions{
		Source: onlineWallhaven, ID: "abc123", URL: server.URL + "/full/x.jpg", Dir: badDir,
	}); err == nil {
		t.Fatal("debe rechazar host local con la validación real")
	}
}

func TestOnlineFileExistsHandlesGlobCharactersInDirectory(t *testing.T) {
	dir := filepath.Join(t.TempDir(), "fondos[2026]*")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, "wallhaven-abc123.jpg")
	if err := os.WriteFile(path, []byte("contenido"), 0o644); err != nil {
		t.Fatal(err)
	}
	if !onlineFileExists(dir, "wallhaven", "abc123") {
		t.Fatal("no detectó el archivo en una carpeta con corchetes/asterisco")
	}
	if onlineFileExists(dir, "wallhaven", "otro") {
		t.Fatal("marcó como existente un id que no está descargado")
	}
}

func TestLooksLikeImageValidatesSignaturesAndContentType(t *testing.T) {
	cases := []struct {
		name        string
		data        []byte
		contentType string
		want        bool
	}{
		{"jpeg", minimalJPEG(), "image/jpeg", true},
		{"jpeg-generico", minimalJPEG(), "application/octet-stream", true},
		{"png", minimalPNG(), "image/png", true},
		{"gif", minimalGIF(), "image/gif", true},
		{"webp", minimalWebP(), "image/webp", true},
		{"bmp", minimalBMP(), "image/bmp", true},
		{"tiff", minimalTIFF(), "image/tiff", true},
		{"svg", minimalSVG(), "image/svg+xml", true},
		{"avif", minimalAVIF(), "image/avif", true},
		{"html-con-image", []byte("<html><body>no soy imagen</body></html>"), "image/jpeg", false},
		{"jpeg-3-bytes", []byte{0xFF, 0xD8, 0xFF}, "image/jpeg", false},
		{"png-solo-firma", []byte("\x89PNG\r\n\x1a\n"), "image/png", false},
		{"gif-truncado", []byte("GIF89a"), "image/gif", false},
		{"webp-fourcc-malo", append(append([]byte("RIFF"), 0, 0, 0, 0), []byte("WEBPXXXX")...), "image/webp", false},
		{"jpeg-con-content-type-png", minimalJPEG(), "image/png", false},
		{"jpeg-con-content-type-video", minimalJPEG(), "video/mp4", false},
		{"texto-html", minimalSVG(), "text/html", false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := looksLikeImage(tc.data, tc.contentType); got != tc.want {
				t.Fatalf("looksLikeImage(%q) = %v, quiero %v", tc.contentType, got, tc.want)
			}
		})
	}
}

func TestLooksLikeVideoValidatesStructures(t *testing.T) {
	cases := []struct {
		name        string
		data        []byte
		contentType string
		want        bool
	}{
		{"mp4", minimalMP4(), "video/mp4", true},
		{"webm", minimalEBML("webm"), "video/webm", true},
		{"matroska", minimalEBML("matroska"), "video/x-matroska", true},
		{"avi", minimalAVI(), "video/x-msvideo", true},
		{"html-con-ftyp-dentro", []byte("<html>ftyp es una palabra</html>"), "video/mp4", false},
		{"ftyp-sin-caja-siguiente", minimalMP4()[:20], "video/mp4", false},
		{"ftyp-tamano-invalido", []byte{0, 0, 0, 4, 'f', 't', 'y', 'p', 'm', 'p', '4', '2', 0, 0, 0, 0}, "video/mp4", false},
		{"avif-no-es-video", minimalAVIF(), "video/mp4", false},
		{"ebml-sin-doctype", append([]byte{0x1A, 0x45, 0xDF, 0xA3, 0x84, 0x42, 0x86, 0x81, 0x01}, []byte{0x18, 0x53, 0x80, 0x67}...), "video/webm", false},
		{"mp4-con-content-type-webm", minimalMP4(), "video/webm", false},
		{"mp4-con-content-type-imagen", minimalMP4(), "image/png", false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := looksLikeVideo(tc.data, tc.contentType); got != tc.want {
				t.Fatalf("looksLikeVideo(%q) = %v, quiero %v", tc.contentType, got, tc.want)
			}
		})
	}
}

func TestOnlineDownloadRejectsInvalidOrMismatchedFiles(t *testing.T) {
	cases := []struct {
		name        string
		contentType string
		body        []byte
		kind        string
	}{
		{"html-con-image-jpeg", "image/jpeg", []byte("<html><body>error</body></html>"), "image"},
		{"jpeg-truncado", "image/jpeg", []byte{0xFF, 0xD8, 0xFF}, "image"},
		{"jpeg-sin-eoi", "image/jpeg", minimalJPEG()[:len(minimalJPEG())-2], "image"},
		{"jpeg-con-content-type-png", "image/png", minimalJPEG(), "image"},
		{"png-con-content-type-jpeg", "image/jpeg", minimalPNG(), "image"},
		{"mp4-basura-con-ftyp", "video/mp4", []byte("basura ftyp por aqui"), "video"},
		{"mp4-con-content-type-webm", "video/webm", minimalMP4(), "video"},
		{"mp4-avif", "video/mp4", minimalAVIF(), "video"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.Header().Set("Content-Type", tc.contentType)
				_, _ = w.Write(tc.body)
			}))
			defer server.Close()
			oldValidate := onlineValidateURL
			onlineValidateURL = func(string, string) error { return nil }
			defer func() { onlineValidateURL = oldValidate }()
			dir := t.TempDir()
			dest := filepath.Join(dir, "archivo.download")
			if err := fetchOnlineFile(onlineWallhaven, server.URL+"/file", dest, tc.kind, 5*time.Second); err == nil {
				t.Fatalf("debería rechazar %s", tc.name)
			}
			entries, err := os.ReadDir(dir)
			if err != nil {
				t.Fatal(err)
			}
			if len(entries) != 0 {
				t.Fatalf("quedaron archivos tras rechazar %s: %v", tc.name, entries)
			}
		})
	}
}

func TestOnlineDownloadAcceptsValidImageAndVideo(t *testing.T) {
	cases := []struct {
		name        string
		contentType string
		body        []byte
		kind        string
	}{
		{"jpeg", "image/jpeg", minimalJPEG(), "image"},
		{"png", "image/png", minimalPNG(), "image"},
		{"gif", "image/gif", minimalGIF(), "image"},
		{"webp", "image/webp", minimalWebP(), "image"},
		{"bmp", "image/bmp", minimalBMP(), "image"},
		{"tiff", "image/tiff", minimalTIFF(), "image"},
		{"svg", "image/svg+xml", minimalSVG(), "image"},
		{"avif", "image/avif", minimalAVIF(), "image"},
		{"mp4", "video/mp4", minimalMP4(), "video"},
		{"webm", "video/webm", minimalEBML("webm"), "video"},
		{"matroska", "video/x-matroska", minimalEBML("matroska"), "video"},
		{"avi", "video/x-msvideo", minimalAVI(), "video"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.Header().Set("Content-Type", tc.contentType)
				_, _ = w.Write(tc.body)
			}))
			defer server.Close()
			oldValidate := onlineValidateURL
			onlineValidateURL = func(string, string) error { return nil }
			defer func() { onlineValidateURL = oldValidate }()
			dest := filepath.Join(t.TempDir(), "archivo")
			if err := fetchOnlineFile(onlineWallhaven, server.URL+"/file", dest, tc.kind, 5*time.Second); err != nil {
				t.Fatalf("rechazó un %s válido: %v", tc.name, err)
			}
			got, err := os.ReadFile(dest)
			if err != nil || !bytes.Equal(got, tc.body) {
				t.Fatalf("contenido guardado inesperado: %v %d", err, len(got))
			}
		})
	}
}

func TestParseOnlineCLI(t *testing.T) {
	args, err := parseCLI([]string{"online-search", "--source", "wallhaven", "--query=anime", "--page", "3", "--dir", "/tmp/fondos"})
	if err != nil {
		t.Fatalf("parseCLI: %v", err)
	}
	if args.command != "online-search" || args.source != "wallhaven" || args.query != "anime" ||
		args.page != 3 || args.dir != "/tmp/fondos" {
		t.Fatalf("args inesperados: %+v", args)
	}
	if _, err := parseCLI([]string{"online-search", "--page", "x"}); err == nil {
		t.Fatal("falta --source y página inválida deberían fallar")
	}
	if _, err := parseCLI([]string{"online-download", "--source", "motionbgs", "--id", "1", "--quality", "mala"}); err == nil {
		t.Fatal("calidad inválida debe fallar")
	}
	args, err = parseCLI([]string{"online-download", "--source", "motionsbg", "--id", "42", "--quality", "light"})
	if err != nil || args.source != "motionsbg" || args.quality != "light" {
		t.Fatalf("alias/calidad inesperados: %+v %v", args, err)
	}
	// El resultado JSON usa claves estables para QML.
	raw, _ := json.Marshal(onlineResult{ID: "a", Source: "wallhaven", ThumbURL: "t", FullURL: "f", Downloaded: true})
	for _, key := range []string{`"thumbUrl"`, `"fullUrl"`, `"downloaded"`} {
		if !strings.Contains(string(raw), key) {
			t.Fatalf("falta %s en %s", key, raw)
		}
	}
}
