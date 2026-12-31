package main

import (
	"bytes"
	"context"
	"crypto/sha1"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"time"

	"kabuto/backend/internal/wallpaper"
)

const (
	pluginID          = "org.kabuto.shell.wallpaper"
	imagePluginID     = "org.kde.image"
	defaultTransition = "fade"
	defaultDuration   = 300
	minDuration       = 200
	maxDuration       = 1500
	defaultFillMode   = 2
)

var transitions = map[string]bool{"fade": true, "zoom": true, "slide": true}

// normalizeFillModeAny acepta el código numérico de Qt/Plasma (0–4) o los
// nombres canónicos que guarda wallpaper.json. Cualquier valor inválido cae
// al respaldo indicado.
func normalizeFillModeAny(value any, fallback int) int {
	if value == nil {
		return fallback
	}
	switch typed := value.(type) {
	case float64:
		code := int(typed)
		if typed == float64(code) && code >= 0 && code <= 4 {
			return code
		}
	case int:
		if typed >= 0 && typed <= 4 {
			return typed
		}
	case string:
		raw := strings.ToLower(strings.TrimSpace(typed))
		switch raw {
		case "stretch", "fill", "scale":
			return 0
		case "fit", "contain", "preserveaspectfit":
			return 1
		case "crop", "cover", "preserveaspectcrop":
			return 2
		case "tile", "repeat":
			return 3
		case "pad", "center":
			return 4
		}
		if parsed, err := strconv.Atoi(raw); err == nil &&
			parsed >= 0 && parsed <= 4 {
			return parsed
		}
	}
	return fallback
}

var imageExtensions = map[string]bool{
	".jpg": true, ".jpeg": true, ".png": true, ".webp": true,
	".bmp": true, ".tif": true, ".tiff": true, ".svg": true, ".avif": true,
}
var animatedExtensions = map[string]bool{".gif": true}
var videoExtensions = map[string]bool{
	".mp4": true, ".webm": true, ".mov": true, ".avi": true,
	".mkv": true, ".m4v": true,
}
var dbusTools = []string{"qdbus6", "gdbus", "dbus-send"}

// ---------------------------------------------------------------------------
// Entorno y normalización
// ---------------------------------------------------------------------------

func truthyString(value string) bool {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "1", "true", "yes", "on", "si", "sí":
		return true
	}
	return false
}

func truthyAny(value any) bool {
	switch typed := value.(type) {
	case bool:
		return typed
	case float64:
		return typed != 0
	case int:
		return typed != 0
	case string:
		return truthyString(typed)
	default:
		return false
	}
}

func envHome() string {
	if home := os.Getenv("HOME"); home != "" {
		return wallpaper.ExpandUser(home)
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return ""
	}
	return home
}

func envConfigHome() string {
	if value := strings.TrimSpace(os.Getenv("XDG_CONFIG_HOME")); value != "" {
		return wallpaper.ExpandUser(value)
	}
	return filepath.Join(envHome(), ".config")
}

func envDataHome() string {
	if value := strings.TrimSpace(os.Getenv("XDG_DATA_HOME")); value != "" {
		return wallpaper.ExpandUser(value)
	}
	return filepath.Join(envHome(), ".local", "share")
}

func dataDirs() []string {
	dirs := []string{envDataHome()}
	raw, exists := os.LookupEnv("XDG_DATA_DIRS")
	if !exists {
		raw = "/usr/local/share:/usr/share"
	}
	seen := map[string]bool{dirs[0]: true}
	for _, item := range strings.Split(raw, ":") {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		path := wallpaper.ExpandUser(item)
		if seen[path] {
			continue
		}
		seen[path] = true
		dirs = append(dirs, path)
	}
	return dirs
}

func disabled() bool {
	return truthyString(os.Getenv("KABUTO_NO_KDE_WALLPAPER"))
}

func isPlasmaSession() bool {
	desktops := strings.ToUpper(strings.Join([]string{
		os.Getenv("XDG_CURRENT_DESKTOP"),
		os.Getenv("XDG_SESSION_DESKTOP"),
	}, " "))
	if strings.Contains(desktops, "NIRI") {
		return false
	}
	if strings.Contains(desktops, "KDE") || strings.Contains(desktops, "PLASMA") {
		return true
	}
	return truthyString(os.Getenv("KDE_FULL_SESSION"))
}

func normalizeTransitionString(value string) string {
	raw := strings.ToLower(strings.TrimSpace(value))
	if transitions[raw] {
		return raw
	}
	return defaultTransition
}

func stringifyValue(value any) string {
	if value == nil {
		return ""
	}
	switch typed := value.(type) {
	case string:
		return typed
	case bool:
		if typed {
			return "True"
		}
		return "False"
	case float64:
		if typed == math.Trunc(typed) {
			return strconv.FormatInt(int64(typed), 10)
		}
		return strconv.FormatFloat(typed, 'g', -1, 64)
	default:
		return fmt.Sprintf("%v", typed)
	}
}

func normalizeTransitionAny(value any) string {
	text := stringifyValue(value)
	return normalizeTransitionString(text)
}

func clampInt(value, low, high int) int {
	if value < low {
		return low
	}
	if value > high {
		return high
	}
	return value
}

func clampDurationAny(value any, hasValue bool, fallback int) int {
	base := defaultDuration
	if fallback != 0 {
		base = fallback
	}
	base = clampInt(base, minDuration, maxDuration)
	if !hasValue || value == nil {
		return base
	}
	if text, ok := value.(string); ok {
		if text == "" {
			return base
		}
		parsed, err := strconv.ParseFloat(text, 64)
		if err != nil || math.IsNaN(parsed) || math.IsInf(parsed, 0) {
			return base
		}
		return clampInt(int(math.RoundToEven(parsed)), minDuration, maxDuration)
	}
	switch typed := value.(type) {
	case bool:
		return base
	case float64:
		if math.IsNaN(typed) || math.IsInf(typed, 0) {
			return base
		}
		return clampInt(int(math.RoundToEven(typed)), minDuration, maxDuration)
	case int:
		return clampInt(typed, minDuration, maxDuration)
	default:
		parsed, err := strconv.ParseFloat(strings.TrimSpace(stringifyValue(value)), 64)
		if err != nil {
			return base
		}
		return clampInt(int(math.RoundToEven(parsed)), minDuration, maxDuration)
	}
}

func normalizeBoolArg(raw string, present bool, fallback bool) bool {
	if !present || raw == "" {
		return fallback
	}
	return truthyString(raw)
}

func normalizePathValue(raw any) string {
	value := ""
	if raw != nil {
		switch typed := raw.(type) {
		case string:
			value = typed
		case bool:
			if typed {
				value = "True"
			}
		case float64:
			if typed != 0 {
				value = stringifyValue(typed)
			}
		default:
			value = stringifyValue(raw)
		}
	}
	value = strings.TrimSpace(value)
	if value == "" {
		return ""
	}
	if strings.HasPrefix(value, "file://") {
		rest := strings.TrimPrefix(value, "file://")
		pathPart := ""
		if strings.HasPrefix(rest, "/") {
			pathPart = rest
		} else if slash := strings.Index(rest, "/"); slash >= 0 {
			pathPart = rest[slash:]
		}
		if decoded, err := url.PathUnescape(pathPart); err == nil {
			value = decoded
		} else {
			value = pathPart
		}
	}
	value = wallpaper.ExpandUser(value)
	if value == "" {
		return ""
	}
	if abs, err := filepath.Abs(value); err == nil {
		return abs
	}
	return value
}

func pythonSuffix(path string) string {
	base := filepath.Base(strings.TrimSpace(path))
	index := strings.LastIndex(base, ".")
	if index <= 0 || index == len(base)-1 {
		return ""
	}
	return strings.ToLower(base[index:])
}

func kindFor(path string) string {
	suffix := pythonSuffix(path)
	if videoExtensions[suffix] {
		return "video"
	}
	if animatedExtensions[suffix] {
		return "animated"
	}
	return "image"
}

func cacheRoot() string {
	if value := strings.TrimSpace(os.Getenv("XDG_CACHE_HOME")); value != "" {
		return filepath.Join(wallpaper.ExpandUser(value), "kabuto")
	}
	return filepath.Join(envHome(), ".cache", "kabuto")
}

func pluginInstalled() bool {
	for _, directory := range dataDirs() {
		uiDir := filepath.Join(directory, "plasma", "wallpapers", pluginID, "contents", "ui")
		packageDir := filepath.Dir(filepath.Dir(uiDir))
		if isRegularFile(filepath.Join(packageDir, "metadata.json")) &&
			isRegularFile(filepath.Join(uiDir, "main.qml")) {
			return true
		}
	}
	return false
}

func isRegularFile(path string) bool {
	info, err := os.Stat(path)
	if err != nil {
		return false
	}
	return info.Mode().IsRegular()
}

func isValidImage(path string) bool {
	info, err := os.Stat(path)
	if err != nil {
		return false
	}
	return info.Mode().IsRegular() &&
		info.Size() > 0 &&
		imageExtensions[pythonSuffix(path)]
}

func keyedStaticFrame(source, cacheDir string) string {
	realSource := source
	if abs, err := filepath.Abs(source); err == nil {
		realSource = abs
	}
	if resolved, err := filepath.EvalSymlinks(realSource); err == nil {
		realSource = resolved
	}
	sum := sha1.Sum([]byte(realSource))
	key := hex.EncodeToString(sum[:])
	frames := filepath.Join(cacheDir, "wallpapers", "frames")
	thumbs := filepath.Join(cacheDir, "wallpapers", "thumbs")
	preferred := []string{}
	for _, suffix := range []string{".png", ".jpg", ".jpeg", ".webp"} {
		preferred = append(preferred, filepath.Join(frames, key+suffix))
	}
	for _, suffix := range []string{".jpg", ".jpeg", ".png", ".webp"} {
		preferred = append(preferred, filepath.Join(thumbs, key+suffix))
	}
	for _, candidate := range preferred {
		if isValidImage(candidate) {
			return candidate
		}
	}
	return ""
}

func previousStaticFrame(source, cacheDir string) string {
	if keyed := keyedStaticFrame(source, cacheDir); keyed != "" {
		return keyed
	}
	frames := filepath.Join(cacheDir, "wallpapers", "frames")
	thumbs := filepath.Join(cacheDir, "wallpapers", "thumbs")
	candidates := []string{}
	for _, folder := range []string{frames, thumbs} {
		entries, err := os.ReadDir(folder)
		if err != nil {
			continue
		}
		for _, entry := range entries {
			candidate := filepath.Join(folder, entry.Name())
			if isValidImage(candidate) {
				candidates = append(candidates, candidate)
			}
		}
	}
	if len(candidates) == 0 {
		return ""
	}
	sort.SliceStable(candidates, func(i, j int) bool {
		left, leftErr := os.Stat(candidates[i])
		right, rightErr := os.Stat(candidates[j])
		if leftErr != nil || rightErr != nil {
			return false
		}
		return left.ModTime().UnixNano() > right.ModTime().UnixNano()
	})
	return candidates[0]
}

func extractStaticFrame(path, cacheDir string) (string, string) {
	if kindFor(path) == "image" {
		return path, ""
	}
	fallback := func(message string) (string, string) {
		previous := previousStaticFrame(path, cacheDir)
		if previous != "" {
			return previous, ""
		}
		return "", message
	}
	result, err := wallpaper.Frame(path, cacheDir, "")
	if err != nil {
		return fallback(err.Error())
	}
	if result.Path == "" || !isRegularFile(result.Path) {
		return fallback("el primer fotograma extraído no existe")
	}
	return result.Path, ""
}

// ---------------------------------------------------------------------------
// Configuración y plan de evaluateScript
// ---------------------------------------------------------------------------

func readConfig(path string) map[string]any {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil
	}
	var data any
	if err := json.Unmarshal(raw, &data); err != nil {
		return nil
	}
	object, ok := data.(map[string]any)
	if !ok {
		return nil
	}
	return object
}

type jsEntry struct {
	key   string
	value any
}

func jsonText(value any) string {
	data, err := wallpaper.MarshalCompact(value)
	if err != nil {
		return "null"
	}
	return string(data)
}

func jsObject(values []jsEntry) string {
	lines := make([]string, 0, len(values))
	for _, item := range values {
		lines = append(lines, "    "+jsonText(item.key)+": "+jsonText(item.value))
	}
	return "{\n" + strings.Join(lines, ",\n") + "\n}"
}

func buildEvaluateScript(
	plugin string,
	values []jsEntry,
	screenPaths map[int]string,
	pathKey string,
) string {
	const template = `// Kabuto Shell: aplica el fondo a todos los escritorios y actividades.
var kabutoPlugin = __PLUGIN__;
var kabutoValues = __VALUES__;
var kabutoScreenPaths = __SCREEN_PATHS__;
var kabutoGroup = ["Wallpaper", kabutoPlugin, "General"];
var kabutoSeen = [];

function kabutoApplyDesktop(desktop) {
    if (!desktop)
        return;
    for (var seenIndex = 0; seenIndex < kabutoSeen.length; ++seenIndex) {
        if (kabutoSeen[seenIndex] === desktop)
            return;
    }
    kabutoSeen.push(desktop);
    desktop.wallpaperPlugin = kabutoPlugin;
    desktop.currentConfigGroup = kabutoGroup;
    for (var key in kabutoValues) {
        if (Object.prototype.hasOwnProperty.call(kabutoValues, key))
            desktop.writeConfig(key, kabutoValues[key]);
    }
    // Fondo por pantalla: si el escritorio tiene asignación propia (índice
    // de pantalla), manda su Path/Image sobre el valor global.
    var kabutoScreenIndex = (typeof desktop.screen === "number")
        ? desktop.screen : -1;
    if (Object.prototype.hasOwnProperty.call(kabutoScreenPaths, String(kabutoScreenIndex))) {
        desktop.writeConfig(__PATHKEY__, kabutoScreenPaths[String(kabutoScreenIndex)]);
    }
    if (typeof desktop.reloadConfig === "function")
        desktop.reloadConfig();
}

try {
    if (typeof activities === "function") {
        var kabutoActivities = activities();
        if (typeof desktopsForActivity === "function") {
            for (var ai = 0; ai < kabutoActivities.length; ++ai) {
                var activityDesktops = desktopsForActivity(kabutoActivities[ai]);
                for (var aj = 0; aj < activityDesktops.length; ++aj)
                    kabutoApplyDesktop(activityDesktops[aj]);
            }
        }
    }
} catch (error) {}

try {
    var kabutoDesktops = desktops();
    for (var di = 0; di < kabutoDesktops.length; ++di)
        kabutoApplyDesktop(kabutoDesktops[di]);
} catch (error) {}
`
	valuesJS := jsObject(values)
	pluginJS := jsonText(plugin)
	lines := make([]string, 0, len(screenPaths))
	for idx, screenPath := range screenPaths {
		lines = append(lines, "    "+jsonText(strconv.Itoa(idx))+": "+jsonText(screenPath))
	}
	screensJS := "{}"
	if len(lines) > 0 {
		screensJS = "{\n" + strings.Join(lines, ",\n") + "\n}"
	}
	script := strings.Replace(template, "__PLUGIN__", pluginJS, 1)
	script = strings.Replace(script, "__VALUES__", valuesJS, 1)
	script = strings.Replace(script, "__SCREEN_PATHS__", screensJS, 1)
	script = strings.Replace(script, "__PATHKEY__", jsonText(pathKey), 1)
	return script
}

type plan struct {
	plugin      string
	kind        string
	values      []jsEntry
	screenPaths map[int]string
	script      string
}

func buildPlan(
	path string,
	transition string,
	durationMs int,
	kenBurns bool,
	pluginAvailable bool,
	fillMode int,
	perScreen map[int]string,
) *plan {
	kind := kindFor(path)
	pathKey := "Image"
	if pluginAvailable {
		pathKey = "Path"
		values := []jsEntry{
			{"Path", path},
			{"Transition", normalizeTransitionString(transition)},
			{"DurationMs", clampDurationAny(durationMs, true, defaultDuration)},
			{"KenBurns", kenBurns},
			{"FillMode", fillMode},
			{"Transparent", false},
		}
		return &plan{
			plugin:      pluginID,
			kind:        kind,
			values:      values,
			screenPaths: perScreen,
			script:      buildEvaluateScript(pluginID, values, perScreen, pathKey),
		}
	}
	if kind == "video" {
		return nil
	}
	values := []jsEntry{
		{"Image", path},
		{"FillMode", fillMode},
		{"PreviewImage", "null"},
		{"ForceImageAnimation", kind == "animated"},
	}
	return &plan{
		plugin:      imagePluginID,
		kind:        kind,
		values:      values,
		screenPaths: perScreen,
		script:      buildEvaluateScript(imagePluginID, values, perScreen, pathKey),
	}
}

// ---------------------------------------------------------------------------
// D-Bus
// ---------------------------------------------------------------------------

func buildDbusCommand(tool, executable, script string) ([]string, error) {
	switch tool {
	case "qdbus6":
		return []string{
			executable,
			"org.kde.plasmashell",
			"/PlasmaShell",
			"org.kde.PlasmaShell.evaluateScript",
			script,
		}, nil
	case "gdbus":
		return []string{
			executable,
			"call",
			"--session",
			"--dest",
			"org.kde.plasmashell",
			"--object-path",
			"/PlasmaShell",
			"--method",
			"org.kde.PlasmaShell.evaluateScript",
			jsonText(script),
		}, nil
	case "dbus-send":
		return []string{
			executable,
			"--session",
			"--dest=org.kde.plasmashell",
			"--type=method_call",
			"--print-reply",
			"/PlasmaShell",
			"org.kde.PlasmaShell.evaluateScript",
			"string:" + script,
		}, nil
	default:
		return nil, fmt.Errorf("herramienta D-Bus desconocida: %s", tool)
	}
}

func stripANSI(value string) string {
	var builder strings.Builder
	escaped := false
	for i := 0; i < len(value); i++ {
		char := value[i]
		if escaped {
			if char == 'm' {
				escaped = false
			}
			continue
		}
		if char == 0x1b {
			escaped = true
			continue
		}
		builder.WriteByte(char)
	}
	return builder.String()
}

// screenIndexesFromKscreen pregunta a `kscreen-doctor -o` el orden de salidas
// de KWin: el índice de escritorio de Plasma (desktop.screen) sigue ese orden
// (salida N → pantalla N-1). Sin kscreen-doctor, sin salidas o salida
// irreconocible devuelve mapa vacío y el caller usa el --screen-map que manda
// la shell como respaldo (no siempre coincide con Plasma).
func screenIndexesFromKscreen() map[string]int {
	result := map[string]int{}
	tool := findExecutable("kscreen-doctor")
	if tool == "" {
		return result
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, tool, "-o")
	output, err := cmd.Output()
	if err != nil {
		return result
	}
	for _, line := range strings.Split(string(output), "\n") {
		fields := strings.Fields(stripANSI(line))
		for i := 0; i+2 < len(fields); i++ {
			if fields[i] != "Output:" {
				continue
			}
			if number, convErr := strconv.Atoi(fields[i+1]); convErr == nil && number > 0 {
				result[fields[i+2]] = number - 1
			}
			break
		}
	}
	return result
}

func findExecutable(name string) string {
	searchPath := os.Getenv("PATH")
	if searchPath == "" {
		searchPath = "/bin:/usr/bin"
	}
	for _, directory := range filepath.SplitList(searchPath) {
		if directory == "" {
			directory = "."
		}
		candidate := filepath.Join(directory, name)
		info, err := os.Stat(candidate)
		if err != nil {
			continue
		}
		if info.Mode().IsRegular() && info.Mode().Perm()&0o111 != 0 {
			return candidate
		}
	}
	return ""
}

type dbusTool struct {
	name       string
	executable string
}

func candidateDbusTools() []dbusTool {
	found := []dbusTool{}
	for _, tool := range dbusTools {
		if executable := findExecutable(tool); executable != "" {
			found = append(found, dbusTool{tool, executable})
		}
	}
	return found
}

type evalResult struct {
	ok     bool
	tool   string
	stdout string
	stderr string
	errMsg string
}

func evaluateScript(script string, timeout time.Duration) evalResult {
	tools := candidateDbusTools()
	if len(tools) == 0 {
		return evalResult{errMsg: "no hay qdbus6, gdbus ni dbus-send en PATH"}
	}
	errorsList := []string{}
	for _, tool := range tools {
		command, err := buildDbusCommand(tool.name, tool.executable, script)
		if err != nil {
			errorsList = append(errorsList, fmt.Sprintf("%s: %v", tool.name, err))
			continue
		}
		ctx, cancel := context.WithTimeout(context.Background(), timeout)
		cmd := exec.CommandContext(ctx, command[0], command[1:]...)
		cmd.WaitDelay = time.Second
		var stdout, stderr bytes.Buffer
		cmd.Stdout = &stdout
		cmd.Stderr = &stderr
		runErr := cmd.Run()
		if ctx.Err() != nil {
			cancel()
			errorsList = append(errorsList, fmt.Sprintf("%s: %v", tool.name, ctx.Err()))
			continue
		}
		cancel()
		if runErr != nil {
			var exitErr *exec.ExitError
			if !asExitError(runErr, &exitErr) {
				errorsList = append(errorsList, fmt.Sprintf("%s: %v", tool.name, runErr))
				continue
			}
			detail := strings.TrimSpace(stderr.String())
			if detail == "" {
				detail = strings.TrimSpace(stdout.String())
			}
			message := fmt.Sprintf("%s: código %d", tool.name, exitErr.ExitCode())
			if detail != "" {
				message += fmt.Sprintf(" (%s)", detail)
			}
			errorsList = append(errorsList, message)
			continue
		}
		return evalResult{
			ok:     true,
			tool:   tool.name,
			stdout: stdout.String(),
			stderr: stderr.String(),
		}
	}
	return evalResult{errMsg: strings.Join(errorsList, "; ")}
}

func asExitError(err error, target **exec.ExitError) bool {
	if exitErr, ok := err.(*exec.ExitError); ok {
		*target = exitErr
		return true
	}
	return false
}

// ---------------------------------------------------------------------------
// CLI
// ---------------------------------------------------------------------------

type options struct {
	configSet     bool
	config        string
	pathSet       bool
	path          string
	transitionSet bool
	transition    string
	durationSet   bool
	durationRaw   string
	kenBurnsSet   bool
	kenBurnsRaw   string
	fillModeSet     bool
	fillMode        string
	printScript     bool
	cacheSet        bool
	cache           string
	dryRun          bool
	screenMapValues []string
}

func parseArgs(argv []string) (options, error) {
	result := options{fillMode: strconv.Itoa(defaultFillMode)}
	for i := 0; i < len(argv); i++ {
		arg := argv[i]
		if !strings.HasPrefix(arg, "--") {
			return result, fmt.Errorf("argumento no reconocido: %s", arg)
		}
		name := arg
		value := ""
		hasValue := false
		if index := strings.Index(arg, "="); index >= 0 {
			name = arg[:index]
			value = arg[index+1:]
			hasValue = true
		}
		takeValue := func() (string, error) {
			if hasValue {
				return value, nil
			}
			if i+1 >= len(argv) {
				return "", fmt.Errorf("falta el valor de %s", name)
			}
			i++
			return argv[i], nil
		}
		switch name {
		case "--config":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.configSet = true
			result.config = raw
		case "--path":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.pathSet = true
			result.path = raw
		case "--transition":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.transitionSet = true
			result.transition = raw
		case "--duration-ms":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.durationSet = true
			result.durationRaw = raw
		case "--ken-burns":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.kenBurnsSet = true
			result.kenBurnsRaw = raw
		case "--fill-mode":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.fillModeSet = true
			result.fillMode = raw
		case "--cache":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.cacheSet = true
			result.cache = raw
		case "--print-script":
			if hasValue {
				return result, fmt.Errorf("%s no admite valor", name)
			}
			result.printScript = true
		case "--screen-map":
			raw, err := takeValue()
			if err != nil {
				return result, err
			}
			result.screenMapValues = append(result.screenMapValues, raw)
		case "--dry-run":
			if hasValue {
				return result, fmt.Errorf("%s no admite valor", name)
			}
			result.dryRun = true
		default:
			return result, fmt.Errorf("argumento no reconocido: %s", arg)
		}
	}
	return result, nil
}

type request struct {
	path            string
	sourcePath      string
	staticFrame     bool
	transition      string
	durationMs      int
	kenBurns        bool
	fillMode        int
	pluginAvailable bool
	// perScreen asigna el ÍNDICE de pantalla de Plasma (desktop.screen del
	// script de plasmashell) a la ruta ya resuelta (fotograma fijo si era
	// vídeo) que ese escritorio debe mostrar. Vacío = comportamiento global.
	perScreen map[int]string
}

func resolveRequest(opts options) (*request, int) {
	if disabled() || !isPlasmaSession() {
		return nil, 0
	}
	configPath := filepath.Join(envConfigHome(), "kabuto", "wallpaper.json")
	if opts.config != "" {
		configPath = wallpaper.ExpandUser(opts.config)
	}
	config := readConfig(configPath)

	path := ""
	explicitPath := opts.pathSet
	if explicitPath {
		path = normalizePathValue(opts.path)
	} else {
		if config == nil {
			return nil, 0
		}
		enabled, ok := config["enabled"].(bool)
		if !ok || !enabled {
			return nil, 0
		}
		path = normalizePathValue(config["current"])
	}
	if path == "" {
		return nil, 0
	}
	// Un ítem de Wallpaper Engine (escena/web) resuelve a su vista previa
	// estática para el plugin de respaldo y la pantalla de bloqueo.
	path = wallpaper.ResolveWeMediaSource(path)
	if !isRegularFile(path) {
		fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: el fondo no existe o no es un archivo: %s\n", path)
		return nil, 1
	}

	var transition string
	var duration int
	var kenBurns bool
	if explicitPath {
		rawTransition := any(nil)
		if opts.transitionSet {
			rawTransition = opts.transition
		} else if config != nil {
			rawTransition = config["transition"]
		}
		transition = normalizeTransitionAny(rawTransition)

		durationFallback := defaultDuration
		var durationValue any = nil
		hasDuration := false
		if opts.durationSet {
			durationValue = opts.durationRaw
			hasDuration = true
		} else if config != nil {
			if value, ok := config["transitionMs"]; ok {
				durationValue = value
				hasDuration = true
			}
		}
		duration = clampDurationAny(durationValue, hasDuration, durationFallback)

		configKenBurns := false
		if config != nil {
			configKenBurns = truthyAny(config["kenBurns"])
		}
		kenBurns = normalizeBoolArg(opts.kenBurnsRaw, opts.kenBurnsSet, configKenBurns)
	} else {
		rawTransition := any(nil)
		if opts.transitionSet {
			rawTransition = opts.transition
		} else if config != nil {
			rawTransition = config["transition"]
		}
		transition = normalizeTransitionAny(rawTransition)

		var durationValue any = nil
		hasDuration := false
		if opts.durationSet {
			durationValue = opts.durationRaw
			hasDuration = true
		} else if config != nil {
			if value, ok := config["transitionMs"]; ok {
				durationValue = value
				hasDuration = true
			}
		}
		duration = clampDurationAny(durationValue, hasDuration, defaultDuration)

		configKenBurns := false
		if config != nil {
			if value, ok := config["kenBurns"].(bool); ok {
				configKenBurns = value
			}
		}
		kenBurns = normalizeBoolArg(opts.kenBurnsRaw, opts.kenBurnsSet, configKenBurns)
	}

	fillMode := defaultFillMode
	if config != nil {
		if value, ok := config["fillMode"]; ok {
			fillMode = normalizeFillModeAny(value, defaultFillMode)
		}
	}
	if opts.fillModeSet {
		fillMode = normalizeFillModeAny(opts.fillMode, fillMode)
	}

	originalPath := path
	available := pluginInstalled()
	cache := cacheRoot()
	if opts.cache != "" {
		cache = wallpaper.ExpandUser(opts.cache)
	}
	staticPath := ""
	if opts.printScript || opts.dryRun {
		// Las consultas sin efecto no deben ejecutar ffmpeg ni escribir la
		// caché: se usa el fotograma ya cacheado o la ruta determinista que
		// produciría la extracción real.
		if kindFor(path) == "image" {
			staticPath = path
		} else if cached := keyedStaticFrame(path, cache); cached != "" {
			staticPath = cached
		} else {
			staticPath = wallpaper.FrameTargetFor(path, cache)
			if staticPath == "" {
				staticPath = path
			}
		}
	} else {
		var frameError string
		staticPath, frameError = extractStaticFrame(path, cache)
		if frameError != "" {
			fmt.Fprintf(
				os.Stderr,
				"kde-wallpaper-sync: no se pudo preparar el fondo fijo de %s: %s\n",
				filepath.Base(originalPath),
				frameError,
			)
			return nil, 1
		}
	}
	// Fondos por pantalla (perScreen de wallpaper.json + mapa nombre→índice).
	// El índice fiable es el de KWin/Plasma: se toma de `kscreen-doctor -o`
	// (orden de salidas = índice de escritorio de plasma); el --screen-map que
	// manda la shell (orden de Quickshell.screens) queda sólo como respaldo
	// porque no coincide con el orden de Plasma.
	perScreen := map[int]string{}
	nameToIndex := screenIndexesFromKscreen()
	if len(nameToIndex) == 0 {
		for _, item := range opts.screenMapValues {
			name, idxRaw, ok := strings.Cut(item, "=")
			name = strings.TrimSpace(name)
			idx, convErr := strconv.Atoi(strings.TrimSpace(idxRaw))
			if !ok || name == "" || convErr != nil || idx < 0 {
				fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: --screen-map inválido, se ignora: %s\n", item)
				continue
			}
			nameToIndex[name] = idx
		}
	}
	if config != nil && len(nameToIndex) > 0 {
		if raw, ok := config["perScreen"].(map[string]any); ok {
			for name, value := range raw {
				idx, known := nameToIndex[strings.TrimSpace(name)]
				if !known {
					continue
				}
				source := normalizePathValue(value)
				if source == "" {
					continue
				}
				source = wallpaper.ResolveWeMediaSource(source)
				if !isRegularFile(source) {
					fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: fondo por pantalla no encontrado (%s), se omite en KDE\n", name)
					continue
				}
				if !available && kindFor(source) != "image" {
					fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: %s no es imagen y org.kde.image no lo reproduce, se omite en KDE\n", name)
					continue
				}
				display := source
				if kindFor(source) != "image" {
					if opts.printScript || opts.dryRun {
						// Sin efectos: fotograma cacheado o ruta determinista.
						if cached := keyedStaticFrame(source, cache); cached != "" {
							display = cached
						} else if target := wallpaper.FrameTargetFor(source, cache); target != "" {
							display = target
						}
					} else {
						frame, frameErr := extractStaticFrame(source, cache)
						if frameErr != "" {
							fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: no se pudo preparar el fondo fijo de %s: %s\n", filepath.Base(source), frameErr)
							continue
						}
						display = frame
					}
				}
				perScreen[idx] = display
			}
		}
	}

	return &request{
		path:            staticPath,
		sourcePath:      originalPath,
		staticFrame:     staticPath != originalPath,
		transition:      transition,
		durationMs:      duration,
		kenBurns:        kenBurns,
		fillMode:        fillMode,
		pluginAvailable: available,
		perScreen:       perScreen,
	}, 0
}

func main() {
	code := run(os.Args[1:])
	os.Exit(code)
}

func run(argv []string) int {
	opts, err := parseArgs(argv)
	if err != nil {
		fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: %v\n", err)
		return 2
	}
	req, noopCode := resolveRequest(opts)
	if req == nil {
		return noopCode
	}
	planned := buildPlan(
		req.path,
		req.transition,
		req.durationMs,
		req.kenBurns,
		req.pluginAvailable,
		req.fillMode,
		req.perScreen,
	)
	if planned == nil {
		fmt.Fprintln(os.Stderr, "kde-wallpaper-sync: el plugin de Kabuto no está instalado y org.kde.image no reproduce vídeo; no se toca el fondo de KDE")
		if !opts.printScript && !opts.dryRun {
			if err := applyLockScreenConfig(envConfigHome(), buildLockScreenPlan(req)); err != nil {
				fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: no se pudo actualizar la pantalla de bloqueo: %v\n", err)
				return 1
			}
		}
		return 0
	}
	if opts.printScript {
		fmt.Fprint(os.Stdout, planned.script)
		return 0
	}
	if opts.dryRun {
		fmt.Printf(
			"kde-wallpaper-sync: %s -> %s (%s, %s, %d ms)\n",
			planned.plugin,
			req.path,
			planned.kind,
			req.transition,
			req.durationMs,
		)
		if lockPlan := buildLockScreenPlan(req); lockPlan != nil {
			fmt.Printf(
				"kde-wallpaper-sync: bloqueo -> %s (ForceImageAnimation=%t)\n",
				lockPlan.imageURL,
				lockPlan.animated,
			)
		}
		return 0
	}
	result := evaluateScript(planned.script, 10*time.Second)
	if !result.ok {
		message := result.errMsg
		if message == "" {
			message = "error desconocido"
		}
		fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: no se pudo aplicar el fondo a Plasma: %s\n", message)
		return 1
	}
	if err := applyLockScreenConfig(envConfigHome(), buildLockScreenPlan(req)); err != nil {
		fmt.Fprintf(os.Stderr, "kde-wallpaper-sync: no se pudo actualizar la pantalla de bloqueo: %v\n", err)
		return 1
	}
	fmt.Printf(
		"kde-wallpaper-sync: %s -> %s (%s, %s, %d ms)\n",
		planned.plugin,
		req.path,
		planned.kind,
		req.transition,
		req.durationMs,
	)
	return 0
}
