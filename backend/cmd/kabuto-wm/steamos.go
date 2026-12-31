package main

import (
	"fmt"
	"os"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// Integración con SteamOS (steamosctl): estado de la sesión, cambio entre
// Modo juego y Modo escritorio y alternancia. Todo pasa por binarios del PATH
// con timeout; si no estamos en SteamOS el comando no falla y responde
// available=false. QML sólo consulta este CLI.

const steamosUsage = "uso: kabuto-wm steamos [status|game-mode|desktop-mode|toggle]"

var (
	steamosQueryTimeout  = 2 * time.Second
	steamosActionTimeout = 15 * time.Second
)

type steamosState struct {
	Available      bool     `json:"available"`
	LoginMode      string   `json:"loginMode"`
	DesktopSession string   `json:"desktopSession"`
	Sessions       []string `json:"sessions"`
	InGameMode     bool     `json:"inGameMode"`
}

func steamosInGameMode() bool {
	for _, key := range []string{"XDG_CURRENT_DESKTOP", "DESKTOP_SESSION", "XDG_SESSION_DESKTOP"} {
		value := strings.ToLower(strings.TrimSpace(os.Getenv(key)))
		value = strings.ReplaceAll(value, "_", " ")
		if strings.Contains(value, "gamescope") ||
			strings.Contains(value, "steam gaming") ||
			strings.Contains(value, "steam-gaming") ||
			strings.Contains(value, "steamgaming") {
			return true
		}
	}
	return false
}

func steamosScalar(value string) string {
	return strings.Trim(strings.TrimSpace(value), "\"'")
}

// parseSteamosValue extrae el valor de una salida de una línea de steamosctl,
// tolerando prefijos como «Default login mode: desktop».
func parseSteamosValue(out string) string {
	lines := strings.Split(strings.ReplaceAll(out, "\r\n", "\n"), "\n")
	for i := len(lines) - 1; i >= 0; i-- {
		line := strings.TrimSpace(lines[i])
		if line == "" {
			continue
		}
		if idx := strings.LastIndex(line, ":"); idx >= 0 {
			if value := steamosScalar(line[idx+1:]); value != "" {
				return value
			}
			continue
		}
		return steamosScalar(line)
	}
	return ""
}

func parseSteamosSessions(out string) []string {
	sessions := []string{}
	seen := map[string]bool{}
	add := func(value string) {
		value = steamosScalar(value)
		if value == "" || seen[value] {
			return
		}
		seen[value] = true
		sessions = append(sessions, value)
	}
	for _, rawLine := range strings.Split(strings.ReplaceAll(out, "\r\n", "\n"), "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		if idx := strings.LastIndex(line, ":"); idx >= 0 {
			line = strings.TrimSpace(line[idx+1:])
		}
		line = strings.TrimLeft(line, "-*• \t")
		if line == "" {
			continue
		}
		for _, field := range strings.FieldsFunc(line, func(r rune) bool {
			return r == ',' || r == ' ' || r == '\t'
		}) {
			add(field)
		}
	}
	return sessions
}

func steamosModeLooksGame(value string) bool {
	mode := strings.ToLower(strings.TrimSpace(value))
	mode = strings.ReplaceAll(mode, "_", " ")
	return strings.Contains(mode, "gamescope") ||
		strings.Contains(mode, "game") ||
		strings.Contains(mode, "juego")
}

func steamosReadStatus() steamosState {
	state := steamosState{
		Sessions:   []string{},
		InGameMode: steamosInGameMode(),
	}
	tool := kdeutil.Which("steamosctl")
	if tool == "" {
		return state
	}
	state.Available = true
	if res := kdeutil.RunTimeout(steamosQueryTimeout, tool, "get-default-login-mode"); res.Code == 0 {
		state.LoginMode = parseSteamosValue(res.Stdout)
	}
	if res := kdeutil.RunTimeout(steamosQueryTimeout, tool, "get-default-desktop-session"); res.Code == 0 {
		state.DesktopSession = parseSteamosValue(res.Stdout)
	}
	if res := kdeutil.RunTimeout(steamosQueryTimeout, tool, "get-valid-desktop-sessions"); res.Code == 0 {
		state.Sessions = parseSteamosSessions(res.Stdout)
	}
	return state
}

func runForwarded(timeout time.Duration, name string, args ...string) int {
	res := kdeutil.RunTimeout(timeout, name, args...)
	if res.Stdout != "" {
		fmt.Fprint(os.Stdout, res.Stdout)
	}
	if res.Stderr != "" {
		fmt.Fprint(os.Stderr, res.Stderr)
	}
	if res.Code != 0 && res.Err != nil && strings.TrimSpace(res.Stderr) == "" {
		fmt.Fprintf(os.Stderr, "%s: %v\n", name, res.Err)
	}
	return res.Code
}

func steamosGameMode() int {
	if tool := kdeutil.Which("steamosctl"); tool != "" {
		if code := runForwarded(steamosActionTimeout, tool, "switch-to-game-mode"); code == 0 {
			return 0
		}
	}
	if fallback := kdeutil.Which("steamos-session-select"); fallback != "" {
		if code := runForwarded(steamosActionTimeout, fallback, "gamescope"); code == 0 {
			return 0
		}
	}
	fmt.Fprintln(os.Stderr,
		"steamos: no se pudo cambiar a Modo juego (steamosctl switch-to-game-mode o steamos-session-select gamescope fallaron).")
	return 1
}

func steamosDesktopMode() int {
	tool := kdeutil.Which("steamosctl")
	if tool == "" {
		fmt.Fprintln(os.Stderr,
			"steamos: no se pudo cambiar a Modo escritorio: steamosctl no está instalado.")
		return 1
	}
	code := runForwarded(steamosActionTimeout, tool, "switch-to-desktop-mode")
	if code != 0 {
		return 1
	}
	return 0
}

func steamosToggle() int {
	if steamosInGameMode() {
		return steamosDesktopMode()
	}
	if tool := kdeutil.Which("steamosctl"); tool != "" {
		if res := kdeutil.RunTimeout(steamosQueryTimeout, tool, "get-default-login-mode"); res.Code == 0 {
			if steamosModeLooksGame(parseSteamosValue(res.Stdout)) {
				return steamosDesktopMode()
			}
		}
	}
	return steamosGameMode()
}

func steamosCommand(args []string) int {
	if len(args) == 0 || args[0] == "status" {
		if len(args) > 1 {
			fmt.Fprintln(os.Stderr, steamosUsage)
			return 2
		}
		kdeutil.PrintJSON(steamosReadStatus())
		return 0
	}
	action := strings.ToLower(strings.TrimSpace(args[0]))
	if action == "-h" || action == "--help" {
		fmt.Println(steamosUsage)
		return 0
	}
	if len(args) != 1 {
		fmt.Fprintln(os.Stderr, steamosUsage)
		return 2
	}
	switch action {
	case "game-mode":
		return steamosGameMode()
	case "desktop-mode":
		return steamosDesktopMode()
	case "toggle":
		return steamosToggle()
	default:
		fmt.Fprintf(os.Stderr, "steamos: acción desconocida: %s\n%s\n", args[0], steamosUsage)
		return 2
	}
}
