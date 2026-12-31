package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// Teclado virtual de KWin (org.kde.kwin.VirtualKeyboard).
//
// `kabuto-wm keyboard [status|show|hide|toggle] [--json]` mantiene la
// integración D-Bus/KConfig en el backend Go para que QML nunca hable con
// KWin. La salida de `status` y de las acciones correctas es siempre JSON
// compacto estable (el flag `--json` se acepta por compatibilidad).

const (
	keyboardUsage          = "uso: kabuto-wm keyboard [status|show|hide|toggle] [--json]"
	keyboardBus            = "org.kde.KWin"
	keyboardObjectPath     = "/VirtualKeyboard"
	keyboardInterface      = "org.kde.kwin.VirtualKeyboard"
	keyboardPropsInterface = "org.freedesktop.DBus.Properties"
)

var (
	keyboardPollInterval   = 100 * time.Millisecond
	keyboardPollTimeout    = 2500 * time.Millisecond
	keyboardCommandTimeout = 3 * time.Second

	keyboardDesktopDirs = func() []string {
		dirs := []string{
			filepath.Join(kdeutil.DataHome(), "applications"),
		}
		rawDirs := strings.TrimSpace(os.Getenv("XDG_DATA_DIRS"))
		if rawDirs == "" {
			rawDirs = "/usr/local/share:/usr/share"
		}
		for _, base := range filepath.SplitList(rawDirs) {
			base = strings.TrimSpace(base)
			if base == "" {
				continue
			}
			dirs = append(dirs, filepath.Join(kdeutil.ExpandHome(base), "applications"))
		}
		// Respaldo clásico si XDG_DATA_DIRS no incluye las rutas de sistema
		// (algunos entornos lanzan la shell con un entorno reducido).
		dirs = append(dirs,
			"/usr/local/share/applications",
			"/usr/share/applications",
		)
		seen := map[string]bool{}
		result := make([]string, 0, len(dirs))
		for _, dir := range dirs {
			if dir == "" || seen[dir] {
				continue
			}
			seen[dir] = true
			result = append(result, dir)
		}
		return result
	}
)

var preferredKeyboardDesktops = []string{
	"org.kde.plasma.keyboard.desktop",
	"org.kde.plasma.keyboard",
	"maliit-keyboard.desktop",
	"maliit-keyboard",
	"com.github.maliit.keyboard.desktop",
	"com.github.maliit.keyboard",
}

type keyboardState struct {
	Backend                       string `json:"backend"`
	Available                     bool   `json:"available"`
	Visible                       bool   `json:"visible"`
	Active                        bool   `json:"active"`
	Mode                          int    `json:"mode"`
	ActiveClientSupportsTextInput bool   `json:"activeClientSupportsTextInput"`
	InputMethod                   string `json:"inputMethod"`
	Reason                        string `json:"reason"`
}

type keyboardProperties struct {
	available                     bool
	visible                       bool
	active                        bool
	mode                          int
	activeClientSupportsTextInput bool
}

func keyboardBackendSelection() (string, string) {
	if raw := strings.TrimSpace(os.Getenv("KABUTO_KEYBOARD_DISABLE")); raw != "" {
		if disabled, ok := parseBoolText(raw); ok && disabled {
			return "none", "teclado virtual desactivado (KABUTO_KEYBOARD_DISABLE)"
		}
	}
	raw := strings.ToLower(strings.TrimSpace(os.Getenv("KABUTO_KEYBOARD_BACKEND")))
	switch raw {
	case "", "kwin":
		return "kwin", ""
	case "none":
		return "none", "teclado virtual desactivado (KABUTO_KEYBOARD_BACKEND=none)"
	default:
		return "none", fmt.Sprintf("backend de teclado virtual no soportado: %s (usa kwin o none)", raw)
	}
}

// --- lectura de propiedades por D-Bus --------------------------------------

var keyboardPropertyKeys = map[string]bool{
	"available":                     true,
	"visible":                       true,
	"active":                        true,
	"mode":                          true,
	"activeclientsupportstextinput": true,
}

var (
	keyboardGVariantRe = regexp.MustCompile(`['"]([A-Za-z][A-Za-z0-9_]*)['"]\s*:\s*<([^<>]*)>`)
	keyboardDbusSendRe = regexp.MustCompile(`string\s+"([A-Za-z][A-Za-z0-9_]*)"\s+variant\s+[A-Za-z0-9_]+\s+([^\s\)]+)`)
	keyboardTokenRe    = regexp.MustCompile(`"([A-Za-z][A-Za-z0-9_]*)"\s+[a-z]{1,2}\s+("[^"]*"|[^\s,}]+)`)
	keyboardColonRe    = regexp.MustCompile(`(?i)([A-Za-z][A-Za-z0-9_]*)\s*[:=]\s*(?:[A-Za-z]+\([^)\n]*,\s*)?['"]?(true|false|-?[0-9]+)['"]?`)
)

func normalizeKeyboardScalar(value string) string {
	value = strings.TrimSpace(value)
	value = strings.Trim(value, "\"'")
	if idx := strings.LastIndexAny(value, " \t"); idx >= 0 {
		value = value[idx+1:]
	}
	return strings.Trim(value, "\"'")
}

func parseBusctlJSONKeyboard(stdout string) map[string]string {
	trimmed := strings.TrimSpace(stdout)
	if !strings.HasPrefix(trimmed, "{") && !strings.HasPrefix(trimmed, "[") {
		return nil
	}
	var document struct {
		Data []map[string]struct {
			Type string          `json:"type"`
			Data json.RawMessage `json:"data"`
		} `json:"data"`
	}
	if err := json.Unmarshal([]byte(trimmed), &document); err == nil && len(document.Data) > 0 {
		result := map[string]string{}
		for key, entry := range document.Data[0] {
			var value any
			if json.Unmarshal(entry.Data, &value) != nil {
				continue
			}
			switch typed := value.(type) {
			case bool:
				result[key] = strconv.FormatBool(typed)
			case float64:
				result[key] = strconv.FormatInt(int64(typed), 10)
			case string:
				result[key] = typed
			}
		}
		if len(result) > 0 {
			return result
		}
	}
	var direct map[string]any
	if err := json.Unmarshal([]byte(trimmed), &direct); err == nil {
		result := map[string]string{}
		for key, value := range direct {
			switch typed := value.(type) {
			case bool:
				result[key] = strconv.FormatBool(typed)
			case float64:
				result[key] = strconv.FormatInt(int64(typed), 10)
			case string:
				result[key] = typed
			}
		}
		if len(result) > 0 {
			return result
		}
	}
	return nil
}

func parseKeyboardProperties(stdout string) (keyboardProperties, bool) {
	raw := map[string]string{}
	add := func(key, value string) {
		canonical := strings.ToLower(strings.TrimSpace(key))
		if !keyboardPropertyKeys[canonical] {
			return
		}
		normalized := normalizeKeyboardScalar(value)
		if normalized == "" {
			return
		}
		raw[canonical] = normalized
	}
	if parsed := parseBusctlJSONKeyboard(stdout); len(parsed) > 0 {
		for key, value := range parsed {
			add(key, value)
		}
	}
	for _, match := range keyboardGVariantRe.FindAllStringSubmatch(stdout, -1) {
		add(match[1], match[2])
	}
	for _, match := range keyboardDbusSendRe.FindAllStringSubmatch(stdout, -1) {
		add(match[1], match[2])
	}
	for _, match := range keyboardTokenRe.FindAllStringSubmatch(stdout, -1) {
		add(match[1], match[2])
	}
	for _, match := range keyboardColonRe.FindAllStringSubmatch(stdout, -1) {
		add(match[1], match[2])
	}
	return keyboardPropertiesFromRaw(raw)
}

func keyboardPropertiesFromRaw(raw map[string]string) (keyboardProperties, bool) {
	var props keyboardProperties
	availableRaw, hasAvailable := raw["available"]
	if !hasAvailable {
		return props, false
	}
	available, ok := parseBoolText(normalizeKeyboardScalar(availableRaw))
	if !ok {
		return props, false
	}
	props.available = available
	if value, ok := raw["visible"]; ok {
		if parsed, ok := parseBoolText(normalizeKeyboardScalar(value)); ok {
			props.visible = parsed
		}
	}
	if value, ok := raw["active"]; ok {
		if parsed, ok := parseBoolText(normalizeKeyboardScalar(value)); ok {
			props.active = parsed
		}
	}
	if value, ok := raw["activeclientsupportstextinput"]; ok {
		if parsed, ok := parseBoolText(normalizeKeyboardScalar(value)); ok {
			props.activeClientSupportsTextInput = parsed
		}
	}
	if value, ok := raw["mode"]; ok {
		if parsed, err := strconv.Atoi(normalizeKeyboardScalar(value)); err == nil {
			props.mode = parsed
		}
	}
	return props, true
}

func queryKWinVirtualKeyboard() (keyboardProperties, error) {
	tried := false
	lastFailure := ""

	if tool := kdeutil.Which("gdbus"); tool != "" {
		tried = true
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "call", "--session",
			"--dest", keyboardBus,
			"--object-path", keyboardObjectPath,
			"--method", keyboardPropsInterface+".GetAll",
			keyboardInterface)
		if res.Code == 0 {
			if props, ok := parseKeyboardProperties(res.Stdout); ok {
				return props, nil
			}
			lastFailure = "gdbus devolvió propiedades ilegibles"
		} else {
			lastFailure = "gdbus falló"
		}
	}

	if tool := kdeutil.Which("qdbus6"); tool != "" {
		tried = true
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool,
			keyboardBus, keyboardObjectPath,
			keyboardPropsInterface+".GetAll", keyboardInterface)
		if res.Code == 0 {
			if props, ok := parseKeyboardProperties(res.Stdout); ok {
				return props, nil
			}
			lastFailure = "qdbus6 devolvió propiedades ilegibles"
		} else {
			lastFailure = "qdbus6 falló"
		}
	}

	if tool := kdeutil.Which("busctl"); tool != "" {
		tried = true
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--user", "call",
			keyboardBus, keyboardObjectPath,
			keyboardPropsInterface, "GetAll", "s", keyboardInterface)
		if res.Code == 0 {
			if props, ok := parseKeyboardProperties(res.Stdout); ok {
				return props, nil
			}
			lastFailure = "busctl devolvió propiedades ilegibles"
		} else {
			lastFailure = "busctl falló"
		}
	}

	if tool := kdeutil.Which("dbus-send"); tool != "" {
		tried = true
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--session", "--print-reply",
			"--dest="+keyboardBus, keyboardObjectPath,
			keyboardPropsInterface+".GetAll", "string:"+keyboardInterface)
		if res.Code == 0 {
			if props, ok := parseKeyboardProperties(res.Stdout); ok {
				return props, nil
			}
			lastFailure = "dbus-send devolvió propiedades ilegibles"
		} else {
			lastFailure = "dbus-send falló"
		}
	}

	if !tried {
		return keyboardProperties{}, fmt.Errorf("no se pudo consultar KWin VirtualKeyboard: faltan gdbus, qdbus6, busctl y dbus-send")
	}
	if lastFailure == "" {
		lastFailure = "sin respuesta"
	}
	return keyboardProperties{}, fmt.Errorf("KWin VirtualKeyboard no responde por D-Bus (%s)", lastFailure)
}

// --- llamadas de escritura por la cadena de herramientas D-Bus -------------

func runKWinVirtualKeyboardMethod(method string) bool {
	if tool := kdeutil.Which("gdbus"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "call", "--session",
			"--dest", keyboardBus,
			"--object-path", keyboardObjectPath,
			"--method", keyboardInterface+"."+method)
		if res.Code == 0 {
			return true
		}
	}
	if tool := kdeutil.Which("qdbus6"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool,
			keyboardBus, keyboardObjectPath,
			keyboardInterface+"."+method)
		if res.Code == 0 {
			return true
		}
	}
	if tool := kdeutil.Which("busctl"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--user", "call",
			keyboardBus, keyboardObjectPath,
			keyboardInterface, method)
		if res.Code == 0 {
			return true
		}
	}
	if tool := kdeutil.Which("dbus-send"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--session", "--print-reply",
			"--dest="+keyboardBus, keyboardObjectPath,
			keyboardInterface+"."+method)
		if res.Code == 0 {
			return true
		}
	}
	return false
}

func setKWinVirtualKeyboardActive(active bool) bool {
	value := "false"
	if active {
		value = "true"
	}
	if tool := kdeutil.Which("gdbus"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "call", "--session",
			"--dest", keyboardBus,
			"--object-path", keyboardObjectPath,
			"--method", keyboardPropsInterface+".Set",
			keyboardInterface, "active", "<"+value+">")
		if res.Code == 0 {
			return true
		}
	}
	if tool := kdeutil.Which("qdbus6"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool,
			keyboardBus, keyboardObjectPath,
			keyboardPropsInterface+".Set",
			keyboardInterface, "active", value)
		if res.Code == 0 {
			return true
		}
	}
	if tool := kdeutil.Which("busctl"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--user", "set-property",
			keyboardBus, keyboardObjectPath,
			keyboardInterface, "active", "b", value)
		if res.Code == 0 {
			return true
		}
	}
	if tool := kdeutil.Which("dbus-send"); tool != "" {
		res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--session", "--print-reply",
			"--dest="+keyboardBus, keyboardObjectPath,
			keyboardPropsInterface+".Set",
			"string:"+keyboardInterface, "string:active", "variant:boolean:"+value)
		if res.Code == 0 {
			return true
		}
	}
	return false
}

func reconfigureKWin() {
	if tool := kdeutil.Which("gdbus"); tool != "" {
		if res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "call", "--session",
			"--dest", keyboardBus,
			"--object-path", "/KWin",
			"--method", "org.kde.KWin.reconfigure"); res.Code == 0 {
			return
		}
	}
	if tool := kdeutil.Which("qdbus6"); tool != "" {
		if res := kdeutil.RunTimeout(keyboardCommandTimeout, tool,
			keyboardBus, "/KWin", "org.kde.KWin.reconfigure"); res.Code == 0 {
			return
		}
	}
	if tool := kdeutil.Which("busctl"); tool != "" {
		if res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--user", "call",
			keyboardBus, "/KWin", "org.kde.KWin", "reconfigure"); res.Code == 0 {
			return
		}
	}
	if tool := kdeutil.Which("dbus-send"); tool != "" {
		if res := kdeutil.RunTimeout(keyboardCommandTimeout, tool, "--session", "--print-reply",
			"--dest="+keyboardBus, "/KWin", "org.kde.KWin.reconfigure"); res.Code == 0 {
			return
		}
	}
}

// --- descubrimiento del .desktop de teclado virtual ------------------------

func desktopFileDeclaresVirtualKeyboard(path string) bool {
	raw, err := os.ReadFile(path)
	if err != nil {
		return false
	}
	section := ""
	for _, line := range strings.Split(string(raw), "\n") {
		clean := strings.TrimSpace(strings.TrimSuffix(line, "\r"))
		if clean == "" || strings.HasPrefix(clean, "#") || strings.HasPrefix(clean, ";") {
			continue
		}
		if strings.HasPrefix(clean, "[") && strings.HasSuffix(clean, "]") {
			section = strings.TrimSpace(clean[1 : len(clean)-1])
			continue
		}
		if !strings.EqualFold(section, "Desktop Entry") {
			continue
		}
		key, value, found := strings.Cut(clean, "=")
		if !found || !strings.EqualFold(strings.TrimSpace(key), "X-KDE-Wayland-VirtualKeyboard") {
			continue
		}
		flag, ok := parseBoolText(strings.TrimSpace(value))
		return ok && flag
	}
	return false
}

func findVirtualKeyboardDesktop() string {
	var candidates []string
	for _, dir := range keyboardDesktopDirs() {
		entries, err := os.ReadDir(dir)
		if err != nil {
			continue
		}
		for _, entry := range entries {
			if entry.IsDir() || !strings.HasSuffix(strings.ToLower(entry.Name()), ".desktop") {
				continue
			}
			path := filepath.Join(dir, entry.Name())
			if desktopFileDeclaresVirtualKeyboard(path) {
				candidates = append(candidates, path)
			}
		}
	}
	if len(candidates) == 0 {
		return ""
	}
	for _, wanted := range preferredKeyboardDesktops {
		for _, candidate := range candidates {
			if strings.EqualFold(filepath.Base(candidate), wanted) {
				if abs, err := filepath.Abs(candidate); err == nil {
					return abs
				}
				return candidate
			}
		}
	}
	if abs, err := filepath.Abs(candidates[0]); err == nil {
		return abs
	}
	return candidates[0]
}

// --- estado y acciones ------------------------------------------------------

func keyboardStateFromProps(props keyboardProperties, backend, inputMethod string) keyboardState {
	return keyboardState{
		Backend:                       backend,
		Available:                     props.available,
		Visible:                       props.visible,
		Active:                        props.active,
		Mode:                          props.mode,
		ActiveClientSupportsTextInput: props.activeClientSupportsTextInput,
		InputMethod:                   inputMethod,
	}
}

func keyboardStatus() keyboardState {
	backend, reason := keyboardBackendSelection()
	if backend == "none" {
		return keyboardState{Backend: "none", Reason: reason}
	}
	state := keyboardState{
		Backend:     "kwin",
		InputMethod: strings.TrimSpace(kdeutil.KConfigRead("kwinrc", "Wayland", "InputMethod")),
	}
	props, err := queryKWinVirtualKeyboard()
	if err != nil {
		state.Reason = err.Error()
		return state
	}
	state = keyboardStateFromProps(props, "kwin", state.InputMethod)
	if !state.Available {
		if state.InputMethod == "" {
			state.Reason = "KWin no tiene disponible el teclado virtual y no hay [Wayland] InputMethod configurado"
		} else {
			state.Reason = fmt.Sprintf("KWin no tiene disponible el teclado virtual (InputMethod=%s)", state.InputMethod)
		}
	}
	return state
}

func waitForKeyboardProps(current keyboardProperties, timeout time.Duration, ready func(keyboardProperties) bool) (keyboardProperties, bool) {
	if ready(current) {
		return current, true
	}
	deadline := time.Now().Add(timeout)
	for {
		if keyboardPollInterval > 0 {
			time.Sleep(keyboardPollInterval)
		}
		if next, err := queryKWinVirtualKeyboard(); err == nil {
			current = next
			if ready(current) {
				return current, true
			}
		}
		if !time.Now().Before(deadline) {
			return current, false
		}
	}
}

func keyboardUnavailableError(inputMethod string) error {
	if inputMethod == "" {
		return fmt.Errorf("el teclado virtual de KWin no está disponible y no hay [Wayland] InputMethod configurado")
	}
	return fmt.Errorf("el teclado virtual de KWin no está disponible (InputMethod=%s)", inputMethod)
}

func keyboardShow() (keyboardState, error) {
	backend, reason := keyboardBackendSelection()
	if backend == "none" {
		return keyboardState{}, fmt.Errorf("%s", reason)
	}
	props, err := queryKWinVirtualKeyboard()
	if err != nil {
		return keyboardState{}, err
	}
	inputMethod := strings.TrimSpace(kdeutil.KConfigRead("kwinrc", "Wayland", "InputMethod"))
	if !props.available {
		if inputMethod == "" {
			desktop := findVirtualKeyboardDesktop()
			if desktop == "" {
				return keyboardState{}, fmt.Errorf("el teclado virtual de KWin no está disponible y no se encontró un .desktop con X-KDE-Wayland-VirtualKeyboard=true")
			}
			if !kdeutil.KConfigWrite("kwinrc", "Wayland", "InputMethod", desktop, true) {
				return keyboardState{}, fmt.Errorf("no se pudo escribir [Wayland] InputMethod en kwinrc")
			}
			inputMethod = desktop
		}
		// Best-effort: pedir a KWin que recargue kwinrc y esperar a que
		// reconozca el método de entrada.
		reconfigureKWin()
		var ok bool
		props, ok = waitForKeyboardProps(props, keyboardPollTimeout, func(p keyboardProperties) bool {
			return p.available
		})
		if !ok {
			return keyboardState{}, fmt.Errorf("KWin no reconoció el teclado virtual configurado (InputMethod=%s)", inputMethod)
		}
	}

	// forceActivate() es el camino principal; si la herramienta no responde se
	// intenta el respaldo Properties.Set active=true.
	runKWinVirtualKeyboardMethod("forceActivate")
	next, queryErr := queryKWinVirtualKeyboard()
	if queryErr != nil {
		next = props
	}
	ready := func(p keyboardProperties) bool {
		return p.visible || p.active
	}
	next, shown := waitForKeyboardProps(next, keyboardPollTimeout, ready)
	if !shown {
		if setKWinVirtualKeyboardActive(true) {
			next, shown = waitForKeyboardProps(next, keyboardPollTimeout, ready)
		}
	}
	if !shown {
		return keyboardState{}, fmt.Errorf("el teclado virtual está disponible pero no llegó a mostrarse (visible=false, active=false)")
	}
	return keyboardStateFromProps(next, "kwin", inputMethod), nil
}

func keyboardHide() (keyboardState, error) {
	backend, reason := keyboardBackendSelection()
	if backend == "none" {
		return keyboardState{}, fmt.Errorf("%s", reason)
	}
	props, err := queryKWinVirtualKeyboard()
	if err != nil {
		return keyboardState{}, err
	}
	inputMethod := strings.TrimSpace(kdeutil.KConfigRead("kwinrc", "Wayland", "InputMethod"))
	if !props.available {
		return keyboardState{}, keyboardUnavailableError(inputMethod)
	}
	if !setKWinVirtualKeyboardActive(false) {
		return keyboardState{}, fmt.Errorf("no se pudo ocultar el teclado virtual: faltan gdbus, qdbus6, busctl y dbus-send")
	}
	next, queryErr := queryKWinVirtualKeyboard()
	if queryErr != nil {
		next = props
		next.active = false
		next.visible = false
	}
	return keyboardStateFromProps(next, "kwin", inputMethod), nil
}

func keyboardToggle() (keyboardState, error) {
	backend, reason := keyboardBackendSelection()
	if backend == "none" {
		return keyboardState{}, fmt.Errorf("%s", reason)
	}
	props, err := queryKWinVirtualKeyboard()
	if err != nil {
		return keyboardState{}, err
	}
	inputMethod := strings.TrimSpace(kdeutil.KConfigRead("kwinrc", "Wayland", "InputMethod"))
	if !props.available {
		return keyboardState{}, keyboardUnavailableError(inputMethod)
	}
	if props.visible || props.active {
		return keyboardHide()
	}
	return keyboardShow()
}

func keyboardCommand(args []string) int {
	action := "status"
	actionSet := false
	for _, arg := range args {
		switch arg {
		case "--json":
			// La salida ya es siempre JSON compacto; se acepta por compatibilidad.
		case "-h", "--help":
			fmt.Println(keyboardUsage)
			return 0
		default:
			if strings.HasPrefix(arg, "-") {
				fmt.Fprintln(os.Stderr, keyboardUsage)
				return 2
			}
			if actionSet {
				fmt.Fprintln(os.Stderr, keyboardUsage)
				return 2
			}
			action = strings.ToLower(arg)
			actionSet = true
		}
	}

	switch action {
	case "status":
		kdeutil.PrintJSON(keyboardStatus())
		return 0
	case "show":
		state, err := keyboardShow()
		if err != nil {
			fmt.Fprintln(os.Stderr, "keyboard:", err)
			return 1
		}
		kdeutil.PrintJSON(state)
		return 0
	case "hide":
		state, err := keyboardHide()
		if err != nil {
			fmt.Fprintln(os.Stderr, "keyboard:", err)
			return 1
		}
		kdeutil.PrintJSON(state)
		return 0
	case "toggle":
		state, err := keyboardToggle()
		if err != nil {
			fmt.Fprintln(os.Stderr, "keyboard:", err)
			return 1
		}
		kdeutil.PrintJSON(state)
		return 0
	default:
		fmt.Fprintln(os.Stderr, keyboardUsage)
		return 2
	}
}
