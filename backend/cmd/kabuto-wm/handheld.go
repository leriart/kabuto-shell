package main

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

// Estado del modo touch/handheld de Kabuto Shell.
//
// Se guarda en $XDG_CONFIG_HOME/kabuto/handheld.json:
//   {"enabled":false,"side":"right","tiling":true}
//
// `kabuto-wm handheld --set ...` persiste los cambios y recarga el script
// KWin «kabuto-handheld» con los dos interruptores (modo touch y mosaico
// dwindle). La UI sólo habla con este CLI; no toca KWin directamente.

type handheldSettings struct {
	Enabled bool   `json:"enabled"`
	Side    string `json:"side"`
	Tiling  bool   `json:"tiling"`
}

func handheldConfigPath() string {
	return filepath.Join(kdeutil.ConfigHome(), "kabuto", "handheld.json")
}

func defaultHandheldSettings() handheldSettings {
	return handheldSettings{
		Enabled: false,
		Side:    "right",
		Tiling:  true,
	}
}

func boolFromJSON(value any, fallback bool) bool {
	switch typed := value.(type) {
	case bool:
		return typed
	case string:
		parsed, ok := parseBoolText(typed)
		if ok {
			return parsed
		}
	}
	return fallback
}

func handheldSettingsFromMap(data map[string]any) handheldSettings {
	settings := defaultHandheldSettings()
	if data == nil {
		return settings
	}
	settings.Enabled = boolFromJSON(data["enabled"], settings.Enabled)
	settings.Tiling = boolFromJSON(data["tiling"], settings.Tiling)
	side := strings.ToLower(strings.TrimSpace(stringValue(data["side"])))
	if side == "" {
		side = strings.ToLower(strings.TrimSpace(stringValue(data["notchSide"])))
	}
	if side == "left" || side == "right" {
		settings.Side = side
	}
	return settings
}

func stringValue(value any) string {
	if text, ok := value.(string); ok {
		return text
	}
	return ""
}

func handheldState() handheldSettings {
	data, err := kdeutil.ReadJSONMap(handheldConfigPath())
	if err != nil {
		return defaultHandheldSettings()
	}
	return handheldSettingsFromMap(data)
}

func handheldSet(assignments []string) (handheldSettings, error) {
	if len(assignments) == 0 {
		return handheldSettings{}, fmt.Errorf("uso: kabuto-wm handheld --set enabled=true side=right tiling=true")
	}
	values, ok := splitAssignments(assignments)
	if !ok || len(values) == 0 {
		return handheldSettings{}, fmt.Errorf("usa clave=valor (enabled, side, tiling)")
	}
	path := handheldConfigPath()
	raw := map[string]any{}
	if data, err := kdeutil.ReadJSONMap(path); err == nil && data != nil {
		raw = data
	}
	settings := handheldSettingsFromMap(raw)
	for key, value := range values {
		switch key {
		case "enabled":
			flag, ok := parseBoolText(value)
			if !ok {
				return handheldSettings{}, fmt.Errorf("valor inválido para enabled: %s", value)
			}
			settings.Enabled = flag
		case "tiling":
			flag, ok := parseBoolText(value)
			if !ok {
				return handheldSettings{}, fmt.Errorf("valor inválido para tiling: %s", value)
			}
			settings.Tiling = flag
		case "side", "notchSide":
			side := strings.ToLower(strings.TrimSpace(value))
			if side != "left" && side != "right" {
				return handheldSettings{}, fmt.Errorf("valor inválido para side: %s (left o right)", value)
			}
			settings.Side = side
		default:
			return handheldSettings{}, fmt.Errorf("clave desconocida: %s", key)
		}
	}
	raw["enabled"] = settings.Enabled
	raw["side"] = settings.Side
	raw["tiling"] = settings.Tiling
	delete(raw, "notchSide")
	if err := kdeutil.WriteJSON(path, raw); err != nil {
		return handheldSettings{}, fmt.Errorf("no se pudo escribir handheld.json: %w", err)
	}
	return settings, nil
}

func repoSearchRoots() []string {
	var roots []string
	add := func(value string) {
		value = strings.TrimSpace(kdeutil.ExpandHome(value))
		if value == "" {
			return
		}
		for _, existing := range roots {
			if existing == value {
				return
			}
		}
		roots = append(roots, value)
	}
	if root := strings.TrimSpace(os.Getenv("KABUTO_REPO")); root != "" {
		add(root)
	}
	if root := repoRootFromExecutable(); root != "" {
		add(root)
	}
	if cwd, err := os.Getwd(); err == nil {
		add(cwd)
	}
	for _, root := range shellRootCandidates() {
		add(root)
	}
	add(filepath.Join(kdeutil.Home(), ".local", "share", "kabuto-shell"))
	return roots
}

func firstExistingFile(paths []string) string {
	for _, path := range paths {
		if info, err := os.Stat(path); err == nil && !info.IsDir() {
			return path
		}
	}
	return ""
}

func kwinHandheldScript() string {
	var candidates []string
	for _, root := range repoSearchRoots() {
		candidates = append(candidates,
			filepath.Join(root, "integration", "kwin", "kabutohandheld", "contents", "code", "main.js"),
			filepath.Join(root, "modules", "bar", "KWinHandheld.js"))
	}
	candidates = append(candidates,
		filepath.Join(kdeutil.DataHome(), "kwin", "scripts", "kabutohandheld", "contents", "code", "main.js"))
	return firstExistingFile(candidates)
}

func kwinActiveWindowControlScript() string {
	var candidates []string
	for _, root := range repoSearchRoots() {
		candidates = append(candidates,
			filepath.Join(root, "modules", "bar", "KWinActiveWindowAction.js"))
	}
	return firstExistingFile(candidates)
}

func kwinFocusWindowScript() string {
	var candidates []string
	for _, root := range repoSearchRoots() {
		candidates = append(candidates,
			filepath.Join(root, "modules", "bar", "KWinFocusWindowAction.js"))
	}
	return firstExistingFile(candidates)
}

func localKWinScriptFile(scriptPath, scriptName, tempPrefix string, replacements map[string]string) int {
	content := kdeutil.ReadFile(scriptPath)
	if content == "" {
		return 1
	}
	for key, value := range replacements {
		content = strings.ReplaceAll(content, key, value)
	}
	runtimeDir := os.Getenv("XDG_RUNTIME_DIR")
	if runtimeDir == "" {
		runtimeDir = os.TempDir()
	}
	tmpFile, err := os.CreateTemp(runtimeDir, tempPrefix+"-*.js")
	if err != nil {
		return 1
	}
	tmp := tmpFile.Name()
	if _, err := tmpFile.WriteString(content); err != nil {
		_ = tmpFile.Close()
		_ = os.Remove(tmp)
		return 1
	}
	if err := tmpFile.Close(); err != nil {
		_ = os.Remove(tmp)
		return 1
	}
	defer os.Remove(tmp)
	gdbus := kdeutil.Which("gdbus")
	if gdbus == "" {
		return 1
	}
	steps := [][]string{
		{"call", "--session", "--dest", busKWin, "--object-path", "/Scripting",
			"--method", "org.kde.kwin.Scripting.unloadScript", scriptName},
		{"call", "--session", "--dest", busKWin, "--object-path", "/Scripting",
			"--method", "org.kde.kwin.Scripting.loadScript", tmp, scriptName},
		{"call", "--session", "--dest", busKWin, "--object-path", "/Scripting",
			"--method", "org.kde.kwin.Scripting.start"},
	}
	for _, step := range steps {
		res := kdeutil.Run(gdbus, step...)
		if res.Code != 0 {
			return 1
		}
	}
	return 0
}

func applyHandheld(settings handheldSettings) error {
	script := kwinHandheldScript()
	if script == "" {
		return fmt.Errorf("no encuentro el script KWin de modo handheld")
	}
	touch := "false"
	if settings.Enabled {
		touch = "true"
	}
	tiling := "false"
	if settings.Tiling {
		tiling = "true"
	}
	code := localKWinScriptFile(script, "kabuto-handheld", "kabuto-handheld", map[string]string{
		"__TOUCH_MODE__":     touch,
		"__TILING_ENABLED__": tiling,
	})
	if code != 0 {
		return fmt.Errorf("no se pudo cargar kabuto-handheld en KWin")
	}
	return nil
}

func handheldCommand(args []string) int {
	if len(args) == 0 {
		kdeutil.PrintJSON(handheldState())
		return 0
	}
	switch args[0] {
	case "--apply":
		if len(args) != 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm handheld [--set enabled=true side=right tiling=true | --apply]")
			return 2
		}
		if err := applyHandheld(handheldState()); err != nil {
			fmt.Fprintln(os.Stderr, "handheld:", err)
			return 1
		}
		return 0
	case "--set":
		settings, err := handheldSet(args[1:])
		if err != nil {
			fmt.Fprintln(os.Stderr, "handheld:", err)
			return 2
		}
		if applyErr := applyHandheld(settings); applyErr != nil {
			fmt.Fprintln(os.Stderr, "handheld: aviso:", applyErr)
		}
		kdeutil.PrintJSON(settings)
		return 0
	default:
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm handheld [--set enabled=true side=right tiling=true | --apply]")
		return 2
	}
}

func windowControl(action string) int {
	normalized := strings.ToLower(strings.TrimSpace(action))
	if normalized == "toggle-maximize" || normalized == "restore" {
		normalized = "maximize"
	}
	if normalized == "desktop-pin" || normalized == "pin-desktop" {
		normalized = "pin"
	}
	if normalized != "minimize" && normalized != "maximize" &&
		normalized != "close" && normalized != "pin" {
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm window-control <minimize|maximize|close|pin>")
		return 2
	}
	script := kwinActiveWindowControlScript()
	if script == "" {
		fmt.Fprintln(os.Stderr, "kabuto-wm: no encuentro KWinActiveWindowAction.js")
		return 1
	}
	if localKWinScriptFile(script, "kabuto-window-control", "kabuto-window-control", map[string]string{
		"__ACTION__": normalized,
	}) != 0 {
		fmt.Fprintln(os.Stderr, "kabuto-wm: no se pudo aplicar el control de ventana en KWin")
		return 1
	}
	return 0
}

func windowFocus(windowID string) int {
	id := strings.TrimSpace(windowID)
	if id == "" || !safeWindowID.MatchString(id) {
		fmt.Fprintln(os.Stderr, "window-focus: identificador de ventana inválido")
		return 2
	}
	script := kwinFocusWindowScript()
	if script == "" {
		fmt.Fprintln(os.Stderr, "kabuto-wm: no encuentro KWinFocusWindowAction.js")
		return 1
	}
	if localKWinScriptFile(script, "kabuto-window-focus", "kabuto-window-focus", map[string]string{
		"__WINDOW_ID__": id,
	}) != 0 {
		fmt.Fprintln(os.Stderr, "kabuto-wm: no se pudo enfocar la ventana en KWin")
		return 1
	}
	return 0
}
