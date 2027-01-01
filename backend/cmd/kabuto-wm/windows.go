package main

import (
	"bufio"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

func execCommand(name string, args ...string) *exec.Cmd {
	return exec.Command(name, args...)
}

func newLineScanner(reader io.Reader) *bufio.Scanner {
	return bufio.NewScanner(reader)
}

func windowsState() map[string]any {
	path := windowsCachePath()
	raw, err := os.ReadFile(path)
	if err != nil {
		return emptyWindowsState()
	}
	return windowsStateFromBytes(raw, path)
}

func emptyWindowsState() map[string]any {
	return map[string]any{
		"appId":  "",
		"title":  "",
		"appIds": []string{},
	}
}

// windowsStateFromBytes parsea el estado ya leído en memoria: watchWindows
// lo llama con los bytes de la única lectura por cambio de stamp, sin
// volver a abrir el caché. La forma de salida es idéntica a la histórica.
func windowsStateFromBytes(raw []byte, path string) map[string]any {
	state := emptyWindowsState()
	var data map[string]any
	if err := json.Unmarshal(raw, &data); err != nil || data == nil {
		return state
	}
	if !windowsCacheIsCurrent(path, data) {
		return state
	}
	appID := ""
	title := ""
	if active, ok := data["active"].(map[string]any); ok {
		appID, _ = active["class"].(string)
		title, _ = active["caption"].(string)
	}
	appIDs := []string{}
	windowRows := []any{}
	if windows, ok := data["windows"].([]any); ok {
		for _, item := range windows {
			switch typed := item.(type) {
			case map[string]any:
				cid, _ := typed["class"].(string)
				if cid == "" {
					cid, _ = typed["appId"].(string)
				}
				if geometry := bridgeWindowGeometry(typed); geometry != nil {
					windowRows = append(windowRows, geometry)
				}
				if cid != "" && !ghostWindowRecord(typed) {
					appIDs = append(appIDs, cid)
				}
			case string:
				if typed != "" {
					appIDs = append(appIDs, typed)
				}
			}
		}
	}
	state["appId"] = appID
	state["title"] = title
	state["appIds"] = appIDs
	if len(windowRows) > 0 {
		state["windows"] = windowRows
	}
	return state
}

// ghostWindowRecord detecta ventanas ocultas en el escritorio actual que no
// están minimizadas: siguen en la lista de KWin pero no son una app abierta
// enfocable. Las de otros escritorios (visible=false) y las minimizadas se
// conservan para que el dock pueda mostrarlas y restaurarlas.
func ghostWindowRecord(entry map[string]any) bool {
	hidden, _ := entry["hidden"].(bool)
	if !hidden {
		return false
	}
	if minimized, _ := entry["minimized"].(bool); minimized {
		return false
	}
	if visible, ok := entry["visible"].(bool); ok && !visible {
		return false
	}
	if onCurrent, ok := entry["onCurrentDesktop"].(bool); ok && !onCurrent {
		return false
	}
	return true
}

func bridgeWindowGeometry(entry map[string]any) map[string]any {
	x, okX := numberValue(entry["x"])
	y, okY := numberValue(entry["y"])
	width, okW := numberValue(entry["width"])
	height, okH := numberValue(entry["height"])
	if !okX || !okY || !okW || !okH {
		return nil
	}
	appID, _ := entry["class"].(string)
	if appID == "" {
		appID, _ = entry["appId"].(string)
	}
	title, _ := entry["title"].(string)
	if title == "" {
		title, _ = entry["caption"].(string)
	}
	output, _ := entry["output"].(string)
	minimized, _ := entry["minimized"].(bool)
	active, _ := entry["active"].(bool)
	visible := true
	if value, ok := entry["visible"].(bool); ok {
		visible = value
	}
	row := map[string]any{
		"appId":     appID,
		"title":     title,
		"x":         int(roundFloat(x)),
		"y":         int(roundFloat(y)),
		"width":     int(roundFloat(width)),
		"height":    int(roundFloat(height)),
		"output":    output,
		"minimized": minimized,
		"visible":   visible,
		"active":    active,
	}
	if uuid, ok := entry["uuid"].(string); ok && uuid != "" {
		row["uuid"] = uuid
	}
	if maximized, ok := entry["maximized"].(bool); ok {
		row["maximized"] = maximized
	}
	if fullScreen, ok := entry["fullScreen"].(bool); ok {
		row["fullScreen"] = fullScreen
	}
	if onAllDesktops, ok := entry["onAllDesktops"].(bool); ok {
		row["onAllDesktops"] = onAllDesktops
	}
	if hidden, ok := entry["hidden"].(bool); ok {
		row["hidden"] = hidden
	}
	if onCurrentDesktop, ok := entry["onCurrentDesktop"].(bool); ok {
		row["onCurrentDesktop"] = onCurrentDesktop
	}
	if dialog, ok := entry["dialog"].(bool); ok {
		row["dialog"] = dialog
	}
	if transient, ok := entry["transient"].(bool); ok {
		row["transient"] = transient
	}
	if outputWidth, ok := numberValue(entry["outputWidth"]); ok && outputWidth > 0 {
		row["outputWidth"] = int(roundFloat(outputWidth))
	}
	if outputHeight, ok := numberValue(entry["outputHeight"]); ok && outputHeight > 0 {
		row["outputHeight"] = int(roundFloat(outputHeight))
	}
	return row
}

func numberValue(value any) (float64, bool) {
	switch typed := value.(type) {
	case float64:
		return typed, true
	case int:
		return float64(typed), true
	case json.Number:
		f, err := typed.Float64()
		return f, err == nil
	default:
		return 0, false
	}
}

func roundFloat(value float64) float64 {
	if value < 0 {
		return float64(int(value - 0.5))
	}
	return float64(int(value + 0.5))
}

// windowsCacheSignature firma los bytes ya leídos: misma comparación que
// antes (SHA-256 hex), pero sobre la única lectura de watchWindows.
func windowsCacheSignature(raw []byte) string {
	if raw == nil {
		return ""
	}
	sum := sha256.Sum256(raw)
	return hex.EncodeToString(sum[:])
}

func windowsCacheStamp(path string) string {
	info, err := os.Stat(path)
	if err != nil {
		return ""
	}
	return strconv.FormatInt(info.ModTime().UnixNano(), 10) + ":" +
		strconv.FormatInt(info.Size(), 10)
}

func watchWindows() int {
	cache := windowsCachePath()
	last := "<sin-estado>"
	lastStamp := "<none>"
	empty := emptyWindowsState()
	for {
		// Primero sólo stat: mientras no cambie mtime/tamaño no se relee ni
		// hashea el JSON completo 4 veces por segundo. Al cambiar el stamp
		// se lee UNA vez: la firma y el parseo salen de esos mismos bytes
		// (antes: signature leía el fichero y windowsState lo releía). Si el
		// caché desaparece entre el stat y la lectura, se emite el estado
		// vacío, igual que con la firma "" histórica.
		stamp := windowsCacheStamp(cache)
		if stamp != lastStamp {
			lastStamp = stamp
			raw, readErr := os.ReadFile(cache)
			signature := ""
			if readErr == nil {
				signature = windowsCacheSignature(raw)
			}
			if signature != last {
				last = signature
				if signature == "" {
					kdeutil.PrintJSON(empty)
				} else {
					kdeutil.PrintJSON(windowsStateFromBytes(raw, cache))
				}
			}
		}
		time.Sleep(250 * time.Millisecond)
	}
}

var (
	safeWindowID = regexp.MustCompile(`^[A-Za-z0-9_{}:.-]+$`)
	safeOutput   = regexp.MustCompile(`^[A-Za-z0-9_.-]+$`)
)

func shellRootCandidates() []string {
	var roots []string
	if root := strings.TrimSpace(os.Getenv("KABUTO_SHELL_DIR")); root != "" {
		roots = append(roots, root)
	}
	installed := filepath.Join(kdeutil.ConfigHome(), "quickshell", "kabuto")
	if info, err := os.Stat(filepath.Join(installed, "shell.qml")); err == nil && !info.IsDir() {
		// La shell instalada ya está en una ruta fija: no hace falta lanzar
		// kabuto-shell-path en cada window-control/handheld.
		return append(roots, installed)
	}
	if helper := kdeutil.Which("kabuto-shell-path"); helper != "" {
		res := kdeutil.Run(helper)
		if res.Code == 0 {
			if value := strings.TrimSpace(res.Stdout); value != "" {
				roots = append(roots, value)
			}
		}
	}
	roots = append(roots, installed)
	return roots
}

func repoRootFromExecutable() string {
	exe, err := os.Executable()
	if err != nil {
		return ""
	}
	dir := filepath.Dir(exe)
	candidates := []string{
		filepath.Dir(filepath.Dir(dir)),
		filepath.Dir(filepath.Dir(filepath.Dir(dir))),
	}
	for _, candidate := range candidates {
		if _, err := os.Stat(filepath.Join(candidate, "shell.qml")); err == nil {
			return candidate
		}
	}
	return ""
}

func kwinWindowActionScript() string {
	var candidates []string
	for _, env := range []string{"KABUTO_REPO"} {
		if root := strings.TrimSpace(os.Getenv(env)); root != "" {
			candidates = append(candidates, filepath.Join(kdeutil.ExpandHome(root), "modules", "bar", "KWinWindowAction.js"))
		}
	}
	if root := repoRootFromExecutable(); root != "" {
		candidates = append(candidates, filepath.Join(root, "modules", "bar", "KWinWindowAction.js"))
	}
	for _, root := range shellRootCandidates() {
		candidates = append(candidates, filepath.Join(root, "modules", "bar", "KWinWindowAction.js"))
	}
	candidates = append(candidates, filepath.Join(kdeutil.Home(), ".local", "share", "kabuto-shell", "modules", "bar", "KWinWindowAction.js"))
	for _, path := range candidates {
		if info, err := os.Stat(path); err == nil && !info.IsDir() {
			return path
		}
	}
	return ""
}

func jsStringLiteral(value string) string {
	encoded, err := json.Marshal(value)
	if err != nil {
		return `""`
	}
	return string(encoded)
}

// substituteWindowActionScript serializa modo, candidatos y app activa como
// literales de cadena JavaScript. Así los appIds con espacios, +, @ o Unicode
// (o comillas) viajan intactos sin inyectar código en el script de KWin.
func substituteWindowActionScript(content, mode, target, active string) string {
	modeLiteral := jsStringLiteral(mode)
	targetLiteral := jsStringLiteral(target)
	activeLiteral := jsStringLiteral(active)
	replacer := strings.NewReplacer(
		`"__MODE__"`, modeLiteral, `'__MODE__'`, modeLiteral, "__MODE__", modeLiteral,
		`"__TARGET__"`, targetLiteral, `'__TARGET__'`, targetLiteral, "__TARGET__", targetLiteral,
		`"__ACTIVE__"`, activeLiteral, `'__ACTIVE__'`, activeLiteral, "__ACTIVE__", activeLiteral,
	)
	return replacer.Replace(content)
}

func runWindowActionScript(mode, active string, candidates []string) int {
	script := kwinWindowActionScript()
	if script == "" {
		fmt.Fprintln(os.Stderr, "kabuto-wm: no encuentro KWinWindowAction.js")
		return 1
	}
	target := strings.Join(candidates, "|")
	content := kdeutil.ReadFile(script)
	if content == "" {
		fmt.Fprintf(os.Stderr, "kabuto-wm: no se pudo leer el script KWin %s\n", script)
		return 1
	}
	content = substituteWindowActionScript(content, mode, target, active)
	runtimeDir := os.Getenv("XDG_RUNTIME_DIR")
	if runtimeDir == "" {
		runtimeDir = os.TempDir()
	}
	// Temporal único (0600) en el runtime del usuario: evita symlinks
	// precreados y colisiones entre instancias.
	tmpFile, err := os.CreateTemp(runtimeDir, "kabuto-window-action-*.js")
	if err != nil {
		fmt.Fprintf(os.Stderr, "kabuto-wm: no se pudo crear el script temporal de KWin: %v\n", err)
		return 1
	}
	tmp := tmpFile.Name()
	if _, err := tmpFile.WriteString(content); err != nil {
		_ = tmpFile.Close()
		_ = os.Remove(tmp)
		fmt.Fprintf(os.Stderr, "kabuto-wm: no se pudo escribir el script temporal de KWin: %v\n", err)
		return 1
	}
	if err := tmpFile.Close(); err != nil {
		_ = os.Remove(tmp)
		fmt.Fprintf(os.Stderr, "kabuto-wm: no se pudo cerrar el script temporal de KWin: %v\n", err)
		return 1
	}
	defer os.Remove(tmp)
	gdbus := kdeutil.Which("gdbus")
	if gdbus == "" {
		fmt.Fprintln(os.Stderr, "kabuto-wm: no encuentro gdbus para cargar la acción de ventana en KWin")
		return 1
	}
	steps := [][]string{
		{"call", "--session", "--dest", busKWin, "--object-path", "/Scripting",
			"--method", "org.kde.kwin.Scripting.unloadScript", "kabuto-window-action"},
		{"call", "--session", "--dest", busKWin, "--object-path", "/Scripting",
			"--method", "org.kde.kwin.Scripting.loadScript", tmp, "kabuto-window-action"},
		{"call", "--session", "--dest", busKWin, "--object-path", "/Scripting",
			"--method", "org.kde.kwin.Scripting.start"},
	}
	for _, step := range steps {
		res := kdeutil.Run(gdbus, step...)
		if res.Code != 0 {
			detail := strings.TrimSpace(res.Stderr)
			if detail == "" {
				detail = strings.TrimSpace(res.Stdout)
			}
			if detail == "" {
				detail = fmt.Sprintf("código %d", res.Code)
			}
			fmt.Fprintf(os.Stderr, "kabuto-wm: KWin Scripting (%s) falló: %s\n", step[7], detail)
			return 1
		}
	}
	return 0
}

func windowAction(active string, candidates []string) int {
	return runWindowActionScript("activate", active, candidates)
}

func closeApp(candidates []string) int {
	if len(candidates) == 0 {
		return 2
	}
	return runWindowActionScript("close", "", candidates)
}

func kwinWorkspaceActionScript() string {
	var candidates []string
	for _, env := range []string{"KABUTO_REPO"} {
		if root := strings.TrimSpace(os.Getenv(env)); root != "" {
			candidates = append(candidates, filepath.Join(kdeutil.ExpandHome(root), "modules", "bar", "KWinWorkspaceAction.js"))
		}
	}
	if root := repoRootFromExecutable(); root != "" {
		candidates = append(candidates, filepath.Join(root, "modules", "bar", "KWinWorkspaceAction.js"))
	}
	for _, root := range shellRootCandidates() {
		candidates = append(candidates, filepath.Join(root, "modules", "bar", "KWinWorkspaceAction.js"))
	}
	candidates = append(candidates, filepath.Join(kdeutil.Home(), ".local", "share", "kabuto-shell", "modules", "bar", "KWinWorkspaceAction.js"))
	for _, path := range candidates {
		if info, err := os.Stat(path); err == nil && !info.IsDir() {
			return path
		}
	}
	return ""
}

func workspaceSwitch(index int, output string) int {
	if index < 1 {
		return 1
	}
	output = strings.TrimSpace(output)
	if output != "" && !safeOutput.MatchString(output) {
		fmt.Fprintln(os.Stderr, "workspace-switch: salida inválida")
		return 2
	}
	if script := kwinWorkspaceActionScript(); script != "" {
		if localKWinScriptFile(script, "kabuto-workspace-switch",
			"kabuto-workspace-switch", map[string]string{
				"__INDEX__":  strconv.Itoa(index),
				"__OUTPUT__": output,
			}) == 0 {
			return 0
		}
	}
	// Respaldo por D-Bus si no se pudo cargar el script de KWin (p. ej. sin
	// gdbus): cambia el escritorio global/activo.
	qdbus := kdeutil.Which("qdbus6")
	if qdbus == "" {
		return 1
	}
	res := kdeutil.Run(qdbus, "org.kde.KWin", "/KWin", "org.kde.KWin.setCurrentDesktop", fmt.Sprint(index))
	return res.Code
}
