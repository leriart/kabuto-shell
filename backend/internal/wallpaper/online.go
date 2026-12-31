package wallpaper

// Cliente de fondos online (Wallhaven y MotionBGs).
//
// Adapta el flujo de búsqueda y descarga de Ryoku (GPL-3.0) al backend de
// Kabuto Shell: búsqueda con validación de URL por origen, descarga atómica
// con límite de tamaño y comprobación básica del contenido, y guardado en la
// carpeta local de fondos para que aparezca en la galería.

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

const (
	onlineUserAgent  = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
	onlineWallhaven  = "wallhaven"
	onlineMotionBGs  = "motionbgs"
	onlinePerPage    = 24
	onlineSearchTTL  = 25 * time.Second
	onlineDownloadTT = 5 * time.Minute
)

var (
	wallhavenAPIBase = "https://wallhaven.cc/api/v1"
	motionbgsBase    = "https://motionbgs.com"
	// Se sustituye en tests para permitir un servidor httptest local.
	onlineValidateURL = validateOnlineURL
)

var (
	onlineImageExtRe = regexp.MustCompile(`(?i)^\.(jpe?g|png|webp|gif|bmp|avif)$`)
	onlineIDCleanRe  = regexp.MustCompile(`[^A-Za-z0-9._-]+`)

	mbAnchorRe     = regexp.MustCompile(`(?s)<a title="([^"]*)" href=/([a-z0-9][a-z0-9-]*)>(.*?)</a>`)
	mbThumbRe      = regexp.MustCompile(`/i/c/([0-9]+)x[0-9]+/media/([0-9]+)/([^ >"]+?\.(?:jpe?g|png))`)
	mbTitleRe      = regexp.MustCompile(`<span class=ttl>([^<]*)</span>`)
	mbQualityRe    = regexp.MustCompile(`<span class=frm>\s*([^<]*?)\s*</span>`)
	mbStemRe       = regexp.MustCompile(`(?:\.[0-9]+x[0-9]+)?\.(?:jpe?g|png)$`)
	mbLiveSuffixRe = regexp.MustCompile(`(?i)\s+live wallpaper$`)
)

type onlineResult struct {
	ID         string `json:"id"`
	Source     string `json:"source"`
	Title      string `json:"title,omitempty"`
	ThumbURL   string `json:"thumbUrl"`
	FullURL    string `json:"fullUrl"`
	Resolution string `json:"resolution,omitempty"`
	Category   string `json:"category,omitempty"`
	Purity     string `json:"purity,omitempty"`
	FileSize   uint64 `json:"fileSize,omitempty"`
	Downloaded bool   `json:"downloaded"`
}

type onlineSearchResponse struct {
	Ok       bool           `json:"ok"`
	Source   string         `json:"source"`
	Query    string         `json:"query,omitempty"`
	Page     int            `json:"page"`
	LastPage int            `json:"lastPage"`
	Results  []onlineResult `json:"results"`
}

type onlineDownloadResponse struct {
	Ok      bool   `json:"ok"`
	Source  string `json:"source"`
	ID      string `json:"id"`
	Title   string `json:"title,omitempty"`
	Path    string `json:"path"`
	Kind    string `json:"kind"`
	Existed bool   `json:"existed"`
}

type onlineOptions struct {
	Source     string
	Query      string
	Dir        string
	Sorting    string
	AtLeast    string
	Ratios     string
	Colors     string
	Categories string
	Purity     string
	APIKey     string
	Page       int

	ID      string
	URL     string
	Title   string
	Quality string
}

type whParams struct {
	query       string
	categories  string
	purity      string
	sorting     string
	order       string
	topRange    string
	atleast     string
	resolutions string
	ratios      string
	colors      string
	page        int
}

func (p whParams) values() url.Values {
	v := url.Values{}
	if p.query != "" {
		v.Set("q", p.query)
	}
	v.Set("categories", p.categories)
	v.Set("purity", p.purity)
	v.Set("sorting", p.sorting)
	v.Set("order", p.order)
	if p.sorting == "toplist" && p.topRange != "" {
		v.Set("topRange", p.topRange)
	}
	if p.resolutions != "" {
		v.Set("resolutions", p.resolutions)
	} else if p.atleast != "" {
		v.Set("atleast", p.atleast)
	}
	if p.ratios != "" {
		v.Set("ratios", p.ratios)
	}
	if p.colors != "" {
		v.Set("colors", p.colors)
	}
	v.Set("page", strconv.Itoa(p.page))
	return v
}

type whThumbs struct {
	Small string `json:"small"`
	Large string `json:"large"`
}

type whItem struct {
	ID         string    `json:"id"`
	Path       string    `json:"path"`
	Resolution string    `json:"resolution"`
	FileSize   uint64    `json:"file_size"`
	Purity     string    `json:"purity"`
	Category   string    `json:"category"`
	Thumbs     *whThumbs `json:"thumbs"`
}

type whMeta struct {
	LastPage    *int `json:"last_page"`
	CurrentPage *int `json:"current_page"`
}

type whResponse struct {
	Error *string  `json:"error"`
	Data  []whItem `json:"data"`
	Meta  *whMeta  `json:"meta"`
}

func normalizeOnlineSource(raw string) (string, bool) {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case onlineWallhaven, "wh":
		return onlineWallhaven, true
	case onlineMotionBGs, "motionbg", "motionsbg":
		return onlineMotionBGs, true
	default:
		return "", false
	}
}

func safeOnlineID(id string) string {
	cleaned := onlineIDCleanRe.ReplaceAllString(strings.TrimSpace(id), "-")
	cleaned = strings.Trim(cleaned, ".-")
	if cleaned == "" || cleaned == "." || cleaned == ".." {
		return ""
	}
	if len(cleaned) > 120 {
		cleaned = cleaned[:120]
	}
	return cleaned
}

func defaultDownloadDir() string {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		home = "."
	}
	return filepath.Join(home, "Pictures", "Wallpapers")
}

func resolveDownloadDir(raw string) string {
	value := strings.TrimSpace(raw)
	if value == "" {
		value = defaultDownloadDir()
	} else {
		value = ExpandUser(value)
	}
	if abs, err := filepath.Abs(value); err == nil {
		return abs
	}
	return filepath.Clean(value)
}

func onlineHostAllowed(source, host string) bool {
	host = strings.ToLower(host)
	switch source {
	case onlineWallhaven:
		return host == "wallhaven.cc" || strings.HasSuffix(host, ".wallhaven.cc") ||
			host == "whvn.cc" || strings.HasSuffix(host, ".whvn.cc")
	case onlineMotionBGs:
		return host == "motionbgs.com" || strings.HasSuffix(host, ".motionbgs.com")
	}
	return false
}

func requirePublicOnlineHost(raw string) error {
	u, err := url.Parse(raw)
	if err != nil {
		return err
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return fmt.Errorf("esquema de URL no permitido: %q", u.Scheme)
	}
	host := strings.ToLower(u.Hostname())
	if host == "" {
		return fmt.Errorf("la URL no tiene host")
	}
	if host == "localhost" || strings.HasSuffix(host, ".localhost") {
		return fmt.Errorf("host local bloqueado: %s", host)
	}
	if ip := net.ParseIP(host); ip != nil {
		if !ip.IsGlobalUnicast() || ip.IsPrivate() || ip.IsLoopback() ||
			ip.IsLinkLocalUnicast() || ip.IsLinkLocalMulticast() || ip.IsUnspecified() {
			return fmt.Errorf("host no público bloqueado: %s", host)
		}
	}
	return nil
}

func validateOnlineURL(source, raw string) error {
	if err := requirePublicOnlineHost(raw); err != nil {
		return err
	}
	u, err := url.Parse(raw)
	if err != nil {
		return err
	}
	if !onlineHostAllowed(source, u.Hostname()) {
		return fmt.Errorf("host no permitido para %s: %s", source, u.Hostname())
	}
	return nil
}

func resolveOnlineRedirect(base, location string) (string, error) {
	b, err := url.Parse(base)
	if err != nil {
		return "", err
	}
	loc, err := url.Parse(location)
	if err != nil {
		return "", err
	}
	return b.ResolveReference(loc).String(), nil
}

func onlineHTTPClient(source string, timeout time.Duration) *http.Client {
	transport := &http.Transport{
		DialContext:           (&net.Dialer{Timeout: 10 * time.Second, KeepAlive: 30 * time.Second}).DialContext,
		TLSHandshakeTimeout:   10 * time.Second,
		ResponseHeaderTimeout: 30 * time.Second,
		ForceAttemptHTTP2:     true,
	}
	return &http.Client{
		Transport: transport,
		Timeout:   timeout,
		CheckRedirect: func(req *http.Request, via []*http.Request) error {
			if len(via) >= 5 {
				return fmt.Errorf("demasiadas redirecciones")
			}
			if err := onlineValidateURL(source, req.URL.String()); err != nil {
				return err
			}
			return nil
		},
	}
}

func fetchOnlineText(source, rawURL, referer string, timeout time.Duration) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, nil)
	if err != nil {
		return "", err
	}
	req.Header.Set("User-Agent", onlineUserAgent)
	req.Header.Set("Accept", "text/html,application/json;q=0.9,*/*;q=0.8")
	if referer != "" {
		req.Header.Set("Referer", referer)
	}
	client := onlineHTTPClient(source, timeout)
	resp, err := client.Do(req)
	if err != nil {
		return "", fmt.Errorf("error de red con %s: %w", source, err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", &onlineHTTPStatusError{Status: resp.StatusCode}
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 32*1024*1024))
	if err != nil {
		return "", fmt.Errorf("error de red con %s: %w", source, err)
	}
	return string(body), nil
}

type onlineHTTPStatusError struct {
	Status int
}

func (e *onlineHTTPStatusError) Error() string {
	return fmt.Sprintf("HTTP %d", e.Status)
}

func parseWallhavenSearch(body string, source string) (onlineSearchResponse, error) {
	var parsed whResponse
	if err := json.Unmarshal([]byte(body), &parsed); err != nil {
		return onlineSearchResponse{}, err
	}
	if parsed.Error != nil && strings.TrimSpace(*parsed.Error) != "" {
		return onlineSearchResponse{}, fmt.Errorf("wallhaven: %s", strings.TrimSpace(*parsed.Error))
	}
	results := make([]onlineResult, 0, len(parsed.Data))
	for _, item := range parsed.Data {
		thumb := ""
		if item.Thumbs != nil {
			thumb = item.Thumbs.Large
			if thumb == "" {
				thumb = item.Thumbs.Small
			}
		}
		title := strings.TrimSpace(item.ID)
		results = append(results, onlineResult{
			ID:         item.ID,
			Source:     source,
			Title:      title,
			ThumbURL:   thumb,
			FullURL:    item.Path,
			Resolution: item.Resolution,
			Category:   item.Category,
			Purity:     item.Purity,
			FileSize:   item.FileSize,
		})
	}
	last, cur := 1, 1
	if parsed.Meta != nil {
		if parsed.Meta.LastPage != nil && *parsed.Meta.LastPage > 0 {
			last = *parsed.Meta.LastPage
		}
		if parsed.Meta.CurrentPage != nil && *parsed.Meta.CurrentPage > 0 {
			cur = *parsed.Meta.CurrentPage
		}
	}
	return onlineSearchResponse{
		Ok:       true,
		Source:   source,
		Page:     cur,
		LastPage: last,
		Results:  results,
	}, nil
}

func wallhavenSearch(ctx context.Context, opts onlineOptions) (onlineSearchResponse, error) {
	page := opts.Page
	if page < 1 {
		page = 1
	}
	query := strings.TrimSpace(opts.Query)
	sorting := strings.TrimSpace(opts.Sorting)
	if sorting == "" {
		if query != "" {
			sorting = "relevance"
		} else {
			sorting = "toplist"
		}
	}
	atleast := strings.TrimSpace(opts.AtLeast)
	if atleast == "" {
		atleast = "1920x1080"
	}
	if strings.EqualFold(atleast, "any") || atleast == "-" {
		atleast = ""
	}
	params := whParams{
		query:      query,
		categories: firstNonEmpty(opts.Categories, "111"),
		purity:     firstNonEmpty(opts.Purity, "100"),
		sorting:    sorting,
		order:      "desc",
		topRange:   "1M",
		atleast:    atleast,
		ratios:     strings.TrimSpace(opts.Ratios),
		colors:     strings.TrimSpace(opts.Colors),
		page:       page,
	}
	v := params.values()
	if key := strings.TrimSpace(opts.APIKey); key != "" {
		v.Set("apikey", key)
	}
	body, err := fetchOnlineText(onlineWallhaven, wallhavenAPIBase+"/search?"+v.Encode(), "", onlineSearchTTL)
	if err != nil {
		return onlineSearchResponse{}, err
	}
	resp, err := parseWallhavenSearch(body, onlineWallhaven)
	if err != nil {
		return onlineSearchResponse{}, err
	}
	resp.Query = query
	return resp, nil
}

func firstNonEmpty(values ...string) string {
	for _, value := range values {
		if trimmed := strings.TrimSpace(value); trimmed != "" {
			return trimmed
		}
	}
	return ""
}

func motionbgsPath(query string, page int) string {
	q := url.PathEscape(strings.Join(strings.Fields(strings.ToLower(query)), "-"))
	switch {
	case q != "":
		p := "/tag:" + q + "/"
		if page > 1 {
			p += strconv.Itoa(page) + "/"
		}
		return p
	case page > 1:
		return "/" + strconv.Itoa(page) + "/"
	default:
		return "/"
	}
}

func bestMotionbgsThumb(inner string) (id, path, file string) {
	best := 0
	for _, match := range mbThumbRe.FindAllStringSubmatch(inner, -1) {
		width, _ := strconv.Atoi(match[1])
		if width > best {
			best, path, id, file = width, match[0], match[2], match[3]
		}
	}
	return id, path, file
}

func parseMotionbgsHTML(body string) []onlineResult {
	seen := map[string]bool{}
	results := make([]onlineResult, 0, onlinePerPage)
	for _, match := range mbAnchorRe.FindAllStringSubmatch(body, -1) {
		anchorTitle, inner := match[1], match[3]
		id, thumbPath, file := bestMotionbgsThumb(inner)
		if id == "" || seen[id] {
			continue
		}
		seen[id] = true
		quality := "HD"
		if qm := mbQualityRe.FindStringSubmatch(inner); qm != nil {
			quality = strings.ToUpper(strings.TrimSpace(qm[1]))
		}
		title := anchorTitle
		if tm := mbTitleRe.FindStringSubmatch(inner); tm != nil && strings.TrimSpace(tm[1]) != "" {
			title = tm[1]
		}
		title = strings.TrimSpace(mbLiveSuffixRe.ReplaceAllString(title, ""))
		resolution := "1920x1080"
		if quality == "4K" {
			resolution = "3840x2160"
		}
		stem := mbStemRe.ReplaceAllString(file, "")
		results = append(results, onlineResult{
			ID:         id,
			Source:     onlineMotionBGs,
			Title:      title,
			ThumbURL:   motionbgsBase + thumbPath,
			FullURL:    motionbgsBase + "/media/" + id + "/" + stem + ".960x540.mp4",
			Resolution: resolution,
		})
		if len(results) >= onlinePerPage {
			break
		}
	}
	return results
}

func motionbgsSearch(opts onlineOptions) (onlineSearchResponse, error) {
	page := opts.Page
	if page < 1 {
		page = 1
	}
	query := strings.TrimSpace(opts.Query)
	body, err := fetchOnlineText(
		onlineMotionBGs,
		motionbgsBase+motionbgsPath(query, page),
		motionbgsBase+"/",
		onlineSearchTTL,
	)
	if err != nil {
		var status *onlineHTTPStatusError
		if page > 1 && errors.As(err, &status) && status.Status == http.StatusNotFound {
			return onlineSearchResponse{
				Ok: true, Source: onlineMotionBGs, Query: query,
				Page: page, LastPage: page, Results: []onlineResult{},
			}, nil
		}
		return onlineSearchResponse{}, err
	}
	results := parseMotionbgsHTML(body)
	lastPage := page
	if len(results) > 0 {
		lastPage = page + 1
	}
	return onlineSearchResponse{
		Ok:       true,
		Source:   onlineMotionBGs,
		Query:    query,
		Page:     page,
		LastPage: lastPage,
		Results:  results,
	}, nil
}

func onlineFileExists(dir, source, id string) bool {
	if dir == "" {
		return false
	}
	safe := safeOnlineID(id)
	if safe == "" {
		return false
	}
	prefix := source + "-" + safe + "."
	entries, err := os.ReadDir(dir)
	if err != nil {
		return false
	}
	for _, entry := range entries {
		if entry.IsDir() || !strings.HasPrefix(entry.Name(), prefix) {
			continue
		}
		info, err := entry.Info()
		if err == nil && info.Mode().IsRegular() && info.Size() > 0 {
			return true
		}
	}
	return false
}

func markOnlineDownloaded(results []onlineResult, dir, source string) {
	for i := range results {
		if results[i].Source == "" {
			results[i].Source = source
		}
		results[i].Downloaded = onlineFileExists(dir, results[i].Source, results[i].ID)
	}
}

func searchOnline(opts onlineOptions) (onlineSearchResponse, error) {
	source, ok := normalizeOnlineSource(opts.Source)
	if !ok {
		return onlineSearchResponse{}, NewError("Origen online no soportado: usa wallhaven o motionbgs.", 2)
	}
	opts.Source = source
	opts.Dir = resolveDownloadDirIfSet(opts.Dir)
	var (
		resp onlineSearchResponse
		err  error
	)
	switch source {
	case onlineWallhaven:
		resp, err = wallhavenSearch(context.Background(), opts)
	case onlineMotionBGs:
		resp, err = motionbgsSearch(opts)
	}
	if err != nil {
		return onlineSearchResponse{}, NewError(fmt.Sprintf("No se pudo buscar en %s: %v", source, err), 1)
	}
	if opts.Dir != "" {
		markOnlineDownloaded(resp.Results, opts.Dir, source)
	}
	if resp.Results == nil {
		resp.Results = []onlineResult{}
	}
	return resp, nil
}

func resolveDownloadDirIfSet(raw string) string {
	if strings.TrimSpace(raw) == "" {
		return ""
	}
	return resolveDownloadDir(raw)
}

func parseMediaContentType(raw string) (family, format string, specific bool) {
	value := strings.ToLower(strings.TrimSpace(raw))
	if idx := strings.IndexByte(value, ';'); idx >= 0 {
		value = strings.TrimSpace(value[:idx])
	}
	if value == "" {
		return "", "", false
	}
	switch value {
	case "application/octet-stream", "binary/octet-stream", "application/binary",
		"application/download", "application/force-download", "application/x-download",
		"application/unknown", "*/*", "text/plain":
		return "", "", false
	}
	if strings.HasPrefix(value, "image/") {
		format := ""
		switch strings.TrimPrefix(value, "image/") {
		case "jpeg", "jpg", "pjpeg":
			format = "jpeg"
		case "png":
			format = "png"
		case "gif":
			format = "gif"
		case "webp":
			format = "webp"
		case "bmp", "x-ms-bmp", "x-bmp":
			format = "bmp"
		case "tiff", "tif":
			format = "tiff"
		case "svg+xml":
			format = "svg"
		case "avif":
			format = "avif"
		case "heic", "heif", "heic-sequence", "heif-sequence":
			format = "heif"
		}
		return "image", format, true
	}
	if strings.HasPrefix(value, "video/") {
		format := ""
		switch strings.TrimPrefix(value, "video/") {
		case "mp4", "quicktime":
			format = "isobmff"
		case "webm":
			format = "webm"
		case "x-matroska", "matroska", "mkv":
			format = "matroska"
		case "x-msvideo", "avi", "msvideo":
			format = "avi"
		}
		return "video", format, true
	}
	return "other", "", true
}

func contentTypeAllows(expectedFamily, detectedFormat, rawContentType string) bool {
	family, format, specific := parseMediaContentType(rawContentType)
	if !specific {
		return true
	}
	if family != expectedFamily {
		return false
	}
	if format != "" && format != detectedFormat {
		return false
	}
	return format == "" || format == detectedFormat
}

func detectImageFormat(head []byte) string {
	switch {
	case detectJPEG(head):
		return "jpeg"
	case detectPNG(head):
		return "png"
	case detectGIF(head):
		return "gif"
	case detectWebP(head):
		return "webp"
	case detectBMP(head):
		return "bmp"
	case detectTIFF(head):
		return "tiff"
	case detectSVG(head):
		return "svg"
	}
	if format := detectISOBMFFImage(head, int64(len(head))); format != "" {
		return format
	}
	return ""
}

func detectJPEG(head []byte) bool {
	if len(head) < 4 || head[0] != 0xFF || head[1] != 0xD8 || head[2] != 0xFF {
		return false
	}
	pos := 2
	sawSOF := false
	for pos < len(head) {
		if head[pos] != 0xFF {
			return false
		}
		for pos < len(head) && head[pos] == 0xFF {
			pos++
		}
		if pos >= len(head) {
			return false
		}
		marker := head[pos]
		pos++
		if marker == 0xD9 || marker == 0xD8 {
			return false
		}
		if marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7) {
			continue
		}
		if pos+2 > len(head) {
			return false
		}
		segLen := int(binary.BigEndian.Uint16(head[pos : pos+2]))
		if segLen < 2 || pos+segLen > len(head) {
			return false
		}
		if marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC {
			if segLen < 8 {
				return false
			}
			height := int(binary.BigEndian.Uint16(head[pos+3 : pos+5]))
			width := int(binary.BigEndian.Uint16(head[pos+5 : pos+7]))
			if height <= 0 || width <= 0 {
				return false
			}
			sawSOF = true
		}
		if marker == 0xDA {
			return sawSOF
		}
		pos += segLen
	}
	return false
}

func detectPNG(head []byte) bool {
	if len(head) < 33 || !bytes.Equal(head[:8], []byte("\x89PNG\r\n\x1a\n")) {
		return false
	}
	if binary.BigEndian.Uint32(head[8:12]) != 13 || string(head[12:16]) != "IHDR" {
		return false
	}
	width := binary.BigEndian.Uint32(head[16:20])
	height := binary.BigEndian.Uint32(head[20:24])
	if width == 0 || height == 0 {
		return false
	}
	depth := head[24]
	colorType := head[25]
	compression := head[26]
	filter := head[27]
	interlace := head[28]
	validDepth := depth == 1 || depth == 2 || depth == 4 || depth == 8 || depth == 16
	validColor := colorType == 0 || colorType == 2 || colorType == 3 || colorType == 4 || colorType == 6
	return validDepth && validColor && compression == 0 && filter == 0 && (interlace == 0 || interlace == 1)
}

func detectGIF(head []byte) bool {
	if len(head) < 13 {
		return false
	}
	header := string(head[:6])
	if header != "GIF87a" && header != "GIF89a" {
		return false
	}
	return binary.LittleEndian.Uint16(head[6:8]) > 0 && binary.LittleEndian.Uint16(head[8:10]) > 0
}

func detectWebP(head []byte) bool {
	if len(head) < 20 || string(head[:4]) != "RIFF" || string(head[8:12]) != "WEBP" {
		return false
	}
	fourcc := string(head[12:16])
	if fourcc != "VP8 " && fourcc != "VP8L" && fourcc != "VP8X" {
		return false
	}
	return binary.LittleEndian.Uint32(head[16:20]) > 0
}

func detectBMP(head []byte) bool {
	if len(head) < 26 || head[0] != 'B' || head[1] != 'M' {
		return false
	}
	offset := binary.LittleEndian.Uint32(head[10:14])
	dibSize := binary.LittleEndian.Uint32(head[14:18])
	switch dibSize {
	case 12, 40, 52, 56, 108, 124:
	default:
		return false
	}
	if uint64(dibSize)+14 > uint64(len(head)) {
		return false
	}
	var width, height int32
	var planes, bpp uint16
	if dibSize == 12 {
		width = int32(binary.LittleEndian.Uint16(head[18:20]))
		height = int32(binary.LittleEndian.Uint16(head[20:22]))
		planes = binary.LittleEndian.Uint16(head[22:24])
		bpp = binary.LittleEndian.Uint16(head[24:26])
	} else {
		width = int32(binary.LittleEndian.Uint32(head[18:22]))
		height = int32(binary.LittleEndian.Uint32(head[22:26]))
		planes = binary.LittleEndian.Uint16(head[26:28])
		bpp = binary.LittleEndian.Uint16(head[28:30])
	}
	if width <= 0 || height == 0 || planes != 1 {
		return false
	}
	switch bpp {
	case 1, 4, 8, 16, 24, 32:
	default:
		return false
	}
	return offset >= dibSize+14
}

func detectTIFF(head []byte) bool {
	if len(head) < 16 {
		return false
	}
	var order binary.ByteOrder
	switch {
	case string(head[:4]) == "II*\x00":
		order = binary.LittleEndian
	case string(head[:4]) == "MM\x00*":
		order = binary.BigEndian
	default:
		return false
	}
	offset := order.Uint32(head[4:8])
	if offset < 8 || uint64(offset)+2 > uint64(len(head)) {
		return false
	}
	count := order.Uint16(head[offset : offset+2])
	if count == 0 {
		return false
	}
	end := uint64(offset) + 2 + uint64(count)*12
	return end <= uint64(len(head))
}

func detectSVG(data []byte) bool {
	if len(data) < 10 || !utf8.Valid(data) || bytes.IndexByte(data, 0) >= 0 {
		return false
	}
	trimmed := bytes.TrimSpace(bytes.TrimPrefix(data, []byte("\xef\xbb\xbf")))
	lower := bytes.ToLower(trimmed)
	prefixOK := bytes.HasPrefix(lower, []byte("<svg")) ||
		bytes.HasPrefix(lower, []byte("<?xml")) ||
		bytes.HasPrefix(lower, []byte("<!--")) ||
		bytes.HasPrefix(lower, []byte("<!doctype svg"))
	if !prefixOK || !bytes.Contains(lower, []byte("<svg")) {
		return false
	}
	return bytes.Contains(lower, []byte("</svg>"))
}

var isoImageBrands = map[string]bool{
	"avif": true, "avis": true, "heic": true, "heix": true, "hevc": true,
	"hevx": true, "heif": true, "mif1": true, "msf1": true,
}

var isoVideoBrands = map[string]bool{
	"mp41": true, "mp42": true, "mp71": true, "isom": true, "iso2": true,
	"iso3": true, "iso4": true, "iso5": true, "iso6": true, "iso8": true,
	"iso9": true, "avc1": true, "dash": true, "msnv": true, "qt  ": true,
	"M4V ": true, "M4VH": true, "M4VP": true, "mmp4": true, "3gp4": true,
	"3gp5": true, "3gp6": true, "3g2a": true, "3g2b": true, "3g2c": true,
	"f4v ": true,
}

var isoTopLevelBoxes = map[string]bool{
	"moov": true, "mdat": true, "free": true, "wide": true, "skip": true,
	"uuid": true, "moof": true, "meta": true, "styp": true, "sidx": true,
	"mfra": true, "udta": true, "junk": true, "pnot": true, "pdin": true,
}

func readISOFtyp(head []byte, fileSize int64) (major string, brands []string, boxSize int, ok bool) {
	if len(head) < 16 || fileSize < 16 {
		return "", nil, 0, false
	}
	size := binary.BigEndian.Uint32(head[0:4])
	if size < 16 || uint64(size) > uint64(fileSize) || int(size) > len(head) {
		return "", nil, 0, false
	}
	if string(head[4:8]) != "ftyp" {
		return "", nil, 0, false
	}
	boxSize = int(size)
	major = string(head[8:12])
	if (boxSize-16)%4 != 0 {
		return "", nil, 0, false
	}
	for pos := 16; pos+4 <= boxSize; pos += 4 {
		brand := string(head[pos : pos+4])
		if brand != "" {
			brands = append(brands, brand)
		}
	}
	return major, brands, boxSize, true
}

func detectISOBMFFImage(head []byte, fileSize int64) string {
	major, brands, _, ok := readISOFtyp(head, fileSize)
	if !ok {
		return ""
	}
	allBrands := append([]string{major}, brands...)
	hasImage := false
	for _, brand := range allBrands {
		if isoImageBrands[brand] {
			hasImage = true
			break
		}
	}
	if !hasImage {
		return ""
	}
	for _, brand := range allBrands {
		if brand == "avif" || brand == "avis" {
			return "avif"
		}
	}
	for _, brand := range allBrands {
		if brand == "heic" || brand == "heix" || brand == "hevc" || brand == "hevx" || brand == "heif" {
			return "heif"
		}
	}
	// mif1/msf1: HEIF genérico salvo que declare una marca de vídeo.
	for _, brand := range allBrands {
		if isoVideoBrands[brand] {
			return ""
		}
	}
	return "heif"
}

func detectISOBMFFVideo(head []byte, fileSize int64) bool {
	major, brands, boxSize, ok := readISOFtyp(head, fileSize)
	if !ok {
		return false
	}
	for _, brand := range append([]string{major}, brands...) {
		if isoImageBrands[brand] {
			return false
		}
	}
	hasVideo := isoVideoBrands[major]
	for _, brand := range brands {
		if isoVideoBrands[brand] {
			hasVideo = true
		}
	}
	if !hasVideo {
		return false
	}
	if boxSize+8 > len(head) || int64(boxSize+8) > fileSize {
		return false
	}
	secondSize := binary.BigEndian.Uint32(head[boxSize : boxSize+4])
	secondType := string(head[boxSize+4 : boxSize+8])
	if !isoTopLevelBoxes[secondType] {
		return false
	}
	if secondSize == 0 {
		return true
	}
	if secondSize == 1 {
		if boxSize+16 > len(head) || int64(boxSize+16) > fileSize {
			return false
		}
		large := binary.BigEndian.Uint64(head[boxSize+8 : boxSize+16])
		return large >= 16 && int64(large) <= fileSize-int64(boxSize)
	}
	if secondSize < 8 {
		return false
	}
	if int64(secondSize) > fileSize-int64(boxSize) {
		return false
	}
	return true
}

func readEBMLVint(data []byte, pos int) (raw []byte, value uint64, ok bool) {
	if pos >= len(data) {
		return nil, 0, false
	}
	first := data[pos]
	if first == 0 {
		return nil, 0, false
	}
	mask := byte(0x80)
	length := 1
	for length <= 8 && first&mask == 0 {
		mask >>= 1
		length++
	}
	if length > 8 || pos+length > len(data) {
		return nil, 0, false
	}
	raw = data[pos : pos+length]
	value = uint64(first & (mask - 1))
	for i := 1; i < length; i++ {
		value = (value << 8) | uint64(data[pos+i])
	}
	return raw, value, true
}

func detectEBML(data []byte, docTypes ...string) (string, bool) {
	if len(data) < 16 || string(data[:4]) != "\x1a\x45\xdf\xa3" {
		return "", false
	}
	_, headerSize, ok := readEBMLVint(data, 4)
	if !ok {
		return "", false
	}
	first := data[4]
	mask := byte(0x80)
	hlen := 1
	for hlen <= 8 && first&mask == 0 {
		mask >>= 1
		hlen++
	}
	if hlen > 8 || 4+hlen+int(headerSize) > len(data) {
		return "", false
	}
	start := 4 + hlen
	end := start + int(headerSize)
	if end <= start {
		return "", false
	}
	docType := ""
	pos := start
	for pos < end {
		idRaw, _, ok := readEBMLVint(data, pos)
		if !ok || len(idRaw) == 0 {
			return "", false
		}
		pos += len(idRaw)
		_, val, ok := readEBMLVint(data, pos)
		if !ok {
			return "", false
		}
		// Longitud del VINT de tamaño.
		szFirst := data[pos]
		szMask := byte(0x80)
		szLen := 1
		for szLen <= 8 && szFirst&szMask == 0 {
			szMask >>= 1
			szLen++
		}
		if szLen > 8 || pos+szLen+int(val) > end {
			return "", false
		}
		pos += szLen
		if len(idRaw) == 2 && idRaw[0] == 0x42 && idRaw[1] == 0x82 {
			docType = string(data[pos : pos+int(val)])
		}
		pos += int(val)
	}
	if docType == "" {
		return "", false
	}
	allowed := false
	for _, want := range docTypes {
		if docType == want {
			allowed = true
			break
		}
	}
	if !allowed {
		return "", false
	}
	if pos+4 > len(data) {
		return "", false
	}
	// Debe seguir el elemento Segment (ID 0x18538067).
	segmentID := []byte{0x18, 0x53, 0x80, 0x67}
	if !bytes.Equal(data[pos:pos+4], segmentID) {
		return "", false
	}
	return docType, true
}

func detectAVI(head []byte) bool {
	if len(head) < 20 || string(head[:4]) != "RIFF" || string(head[8:12]) != "AVI " {
		return false
	}
	if binary.LittleEndian.Uint32(head[4:8]) < 4 {
		return false
	}
	switch string(head[12:16]) {
	case "LIST", "JUNK", "idx1", "movi", "avih":
		return true
	default:
		return false
	}
}

func detectWebPFull(head, tail []byte, size int64) bool {
	if !detectWebP(head) {
		return false
	}
	riffSize := int64(binary.LittleEndian.Uint32(head[4:8]))
	if riffSize < 4 || riffSize+8 > size {
		return false
	}
	return true
}

func detectJPEGEndsWithEOI(tail []byte) bool {
	end := len(tail)
	for end > 0 {
		c := tail[end-1]
		if c == 0x00 || c == '\n' || c == '\r' || c == ' ' || c == '\t' {
			end--
			continue
		}
		break
	}
	return end >= 2 && tail[end-2] == 0xFF && tail[end-1] == 0xD9
}

func validateMediaFile(path, kind, contentType string) error {
	info, err := os.Stat(path)
	if err != nil {
		return err
	}
	size := info.Size()
	if size <= 0 {
		return fmt.Errorf("la descarga llegó vacía")
	}
	file, err := os.Open(path)
	if err != nil {
		return err
	}
	defer file.Close()
	headLen := int64(1024 * 1024)
	if size < headLen {
		headLen = size
	}
	head := make([]byte, headLen)
	if _, err := file.ReadAt(head, 0); err != nil && !errors.Is(err, io.EOF) {
		return err
	}
	tailLen := int64(64 * 1024)
	if size < tailLen {
		tailLen = size
	}
	tail := make([]byte, tailLen)
	if _, err := file.ReadAt(tail, size-tailLen); err != nil && !errors.Is(err, io.EOF) {
		return err
	}
	switch kind {
	case "video":
		var detected string
		switch {
		case detectISOBMFFVideo(head, size):
			detected = "isobmff"
		case func() bool { _, ok := detectEBML(head, "webm"); return ok }():
			detected = "webm"
		case func() bool { _, ok := detectEBML(head, "matroska"); return ok }():
			detected = "matroska"
		case detectAVI(head):
			detected = "avi"
		}
		if detected == "" {
			return fmt.Errorf("el archivo descargado no parece un vídeo válido")
		}
		if !contentTypeAllows("video", detected, contentType) {
			return fmt.Errorf("el tipo de contenido %q no coincide con el vídeo descargado", contentType)
		}
		return nil
	case "image":
		format := ""
		switch {
		case detectJPEG(head):
			if size < 64 || !detectJPEGEndsWithEOI(tail) {
				return fmt.Errorf("el archivo descargado es un JPEG truncado o inválido")
			}
			format = "jpeg"
		case detectPNG(head):
			format = "png"
		case detectGIF(head):
			format = "gif"
		case detectWebPFull(head, tail, size):
			format = "webp"
		case detectBMP(head):
			format = "bmp"
		case detectTIFF(head):
			format = "tiff"
		case detectSVG(head):
			format = "svg"
		default:
			if detected := detectISOBMFFImage(head, size); detected != "" {
				format = detected
			}
		}
		if format == "" {
			return fmt.Errorf("el archivo descargado no parece una imagen válida")
		}
		if !contentTypeAllows("image", format, contentType) {
			return fmt.Errorf("el tipo de contenido %q no coincide con la imagen descargada", contentType)
		}
		return nil
	default:
		return fmt.Errorf("tipo de descarga desconocido: %q", kind)
	}
}

func looksLikeImage(head []byte, contentType string) bool {
	format := detectImageFormat(head)
	if format == "" {
		return false
	}
	return contentTypeAllows("image", format, contentType)
}

func looksLikeVideo(head []byte, contentType string) bool {
	format := ""
	size := int64(len(head))
	switch {
	case detectISOBMFFVideo(head, size):
		format = "isobmff"
	case func() bool { _, ok := detectEBML(head, "webm"); return ok }():
		format = "webm"
	case func() bool { _, ok := detectEBML(head, "matroska"); return ok }():
		format = "matroska"
	case detectAVI(head):
		format = "avi"
	}
	if format == "" {
		return false
	}
	return contentTypeAllows("video", format, contentType)
}

func fetchOnlineFile(source, rawURL, dest, kind string, timeout time.Duration) error {
	if err := onlineValidateURL(source, rawURL); err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(dest), 0o755); err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, nil)
	if err != nil {
		return err
	}
	req.Header.Set("User-Agent", onlineUserAgent)
	req.Header.Set("Accept", "image/*,video/*;q=0.9,*/*;q=0.5")
	if source == onlineMotionBGs {
		req.Header.Set("Referer", motionbgsBase+"/")
	}
	client := onlineHTTPClient(source, timeout)
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("error de red con %s: %w", source, err)
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return &onlineHTTPStatusError{Status: resp.StatusCode}
	}
	contentType := resp.Header.Get("Content-Type")
	if strings.Contains(strings.ToLower(contentType), "text/html") {
		return fmt.Errorf("el servidor devolvió una página HTML en vez del archivo")
	}
	tmp, err := os.CreateTemp(filepath.Dir(dest), "."+filepath.Base(dest)+"-*.part")
	if err != nil {
		return err
	}
	tmpPath := tmp.Name()
	committed := false
	defer func() {
		if !committed {
			_ = tmp.Close()
			_ = os.Remove(tmpPath)
		}
	}()
	copied, err := io.Copy(tmp, io.LimitReader(resp.Body, int64(maxSourceBytes)+1))
	if err != nil {
		return err
	}
	total := uint64(copied)
	if total == 0 {
		return fmt.Errorf("la descarga llegó vacía")
	}
	if total > maxSourceBytes {
		return fmt.Errorf("el archivo supera el límite de %d bytes", maxSourceBytes)
	}
	if err := tmp.Sync(); err != nil {
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := validateMediaFile(tmpPath, kind, contentType); err != nil {
		return err
	}
	if err := os.Chmod(tmpPath, 0o644); err != nil {
		return err
	}
	if err := os.Rename(tmpPath, dest); err != nil {
		return err
	}
	committed = true
	return nil
}

func wallhavenDownload(opts onlineOptions, dir, id string) (onlineDownloadResponse, error) {
	fullURL := strings.TrimSpace(opts.URL)
	if fullURL == "" {
		return onlineDownloadResponse{}, NewError("Falta la URL de descarga de Wallhaven.", 2)
	}
	u, err := url.Parse(fullURL)
	if err != nil {
		return onlineDownloadResponse{}, NewError("URL de Wallhaven inválida.", 2)
	}
	ext := strings.ToLower(filepath.Ext(u.Path))
	if !onlineImageExtRe.MatchString(ext) {
		ext = ".jpg"
	}
	dest := filepath.Join(dir, onlineWallhaven+"-"+id+ext)
	if info, err := os.Stat(dest); err == nil && info.Mode().IsRegular() && info.Size() > 0 {
		kind := extensionKinds[ext]
		if kind == "" {
			kind = "image"
		}
		return onlineDownloadResponse{
			Ok: true, Source: onlineWallhaven, ID: id,
			Title: opts.Title, Path: dest, Kind: kind, Existed: true,
		}, nil
	}
	if err := fetchOnlineFile(onlineWallhaven, fullURL, dest, "image", onlineDownloadTT); err != nil {
		return onlineDownloadResponse{}, NewError(fmt.Sprintf("No se pudo descargar el fondo de Wallhaven: %v", err), 1)
	}
	kind := extensionKinds[ext]
	if kind == "" {
		kind = "image"
	}
	return onlineDownloadResponse{
		Ok: true, Source: onlineWallhaven, ID: id,
		Title: opts.Title, Path: dest, Kind: kind,
	}, nil
}

func motionbgsDownload(opts onlineOptions, dir, id string) (onlineDownloadResponse, error) {
	dest := filepath.Join(dir, onlineMotionBGs+"-"+id+".mp4")
	if info, err := os.Stat(dest); err == nil && info.Mode().IsRegular() && info.Size() > 0 {
		return onlineDownloadResponse{
			Ok: true, Source: onlineMotionBGs, ID: id,
			Title: opts.Title, Path: dest, Kind: "video", Existed: true,
		}, nil
	}
	quality := strings.ToLower(strings.TrimSpace(opts.Quality))
	qualities := []string{"4k", "hd"}
	if quality == "light" {
		qualities = []string{"hd"}
	}
	var lastErr error
	for _, q := range qualities {
		dlURL := motionbgsBase + "/dl/" + q + "/" + url.PathEscape(id) + "/"
		if err := fetchOnlineFile(onlineMotionBGs, dlURL, dest, "video", onlineDownloadTT); err != nil {
			lastErr = err
			continue
		}
		return onlineDownloadResponse{
			Ok: true, Source: onlineMotionBGs, ID: id,
			Title: opts.Title, Path: dest, Kind: "video",
		}, nil
	}
	if lastErr == nil {
		lastErr = fmt.Errorf("sin URL de descarga")
	}
	return onlineDownloadResponse{}, NewError(fmt.Sprintf("No se pudo descargar el vídeo de MotionBGs: %v", lastErr), 1)
}

func downloadOnline(opts onlineOptions) (onlineDownloadResponse, error) {
	source, ok := normalizeOnlineSource(opts.Source)
	if !ok {
		return onlineDownloadResponse{}, NewError("Origen online no soportado: usa wallhaven o motionbgs.", 2)
	}
	id := safeOnlineID(opts.ID)
	if id == "" {
		return onlineDownloadResponse{}, NewError("Falta un id válido para descargar.", 2)
	}
	dir := resolveDownloadDir(opts.Dir)
	switch source {
	case onlineWallhaven:
		return wallhavenDownload(opts, dir, id)
	case onlineMotionBGs:
		return motionbgsDownload(opts, dir, id)
	}
	return onlineDownloadResponse{}, NewError("Origen online no soportado.", 2)
}
