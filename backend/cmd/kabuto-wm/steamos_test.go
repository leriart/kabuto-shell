package main

import (
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func isolateIntegrationTools(t *testing.T, tools map[string]string) (string, string) {
	t.Helper()
	dir := t.TempDir()
	home := filepath.Join(dir, "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		t.Fatal(err)
	}
	binDir := filepath.Join(dir, "bin")
	if err := os.MkdirAll(binDir, 0o755); err != nil {
		t.Fatal(err)
	}
	logPath := filepath.Join(dir, "calls.log")
	t.Setenv("HOME", home)
	t.Setenv("XDG_BIN_HOME", filepath.Join(dir, "xdg-bin"))
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(dir, "config"))
	t.Setenv("XDG_CACHE_HOME", filepath.Join(dir, "cache"))
	t.Setenv("XDG_DATA_HOME", filepath.Join(home, ".local", "share"))
	t.Setenv("PATH", binDir)
	t.Setenv("FAKE_INTEGRATION_LOG", logPath)
	t.Setenv("FAKE_LOGIN_MODE", "desktop")
	t.Setenv("FAKE_QDBUS_EXIT", "0")
	t.Setenv("XDG_CURRENT_DESKTOP", "")
	t.Setenv("DESKTOP_SESSION", "")
	t.Setenv("XDG_SESSION_DESKTOP", "")
	for name, script := range tools {
		if err := os.WriteFile(filepath.Join(binDir, name), []byte(script), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	return binDir, logPath
}

func readIntegrationLog(t *testing.T, path string) string {
	t.Helper()
	raw, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return ""
	}
	if err != nil {
		t.Fatal(err)
	}
	return strings.TrimSpace(string(raw))
}

func captureRun(t *testing.T, args ...string) (int, string, string) {
	t.Helper()
	oldOut, oldErr := os.Stdout, os.Stderr
	outR, outW, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	errR, errW, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	os.Stdout, os.Stderr = outW, errW
	code := run(args)
	_ = outW.Close()
	_ = errW.Close()
	os.Stdout, os.Stderr = oldOut, oldErr
	outRaw, _ := io.ReadAll(outR)
	errRaw, _ := io.ReadAll(errR)
	_ = outR.Close()
	_ = errR.Close()
	return code, string(outRaw), string(errRaw)
}

const fakeSteamosctl = `#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$1" in
  get-default-login-mode)
    printf '%s\n' "$FAKE_LOGIN_MODE"
    ;;
  get-default-desktop-session)
    printf '%s\n' "plasma"
    ;;
  get-valid-desktop-sessions)
    printf '%s\n' "plasma" "plasma-x11"
    ;;
  switch-to-game-mode|switch-to-desktop-mode)
    exit 0
    ;;
  *)
    exit 1
    ;;
esac
`

const fakeSessionSelect = `#!/bin/sh
printf 'session-select %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 0
`

func TestSteamosStatusReportsSteamOSStateWithFakeTools(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"steamosctl": fakeSteamosctl,
	})
	code, stdout, stderr := captureRun(t, "steamos", "status")
	if code != 0 {
		t.Fatalf("steamos status = %d, stderr=%q", code, stderr)
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatalf("salida no JSON: %q: %v", stdout, err)
	}
	if doc["available"] != true {
		t.Fatalf("available = %v", doc["available"])
	}
	if doc["loginMode"] != "desktop" || doc["desktopSession"] != "plasma" {
		t.Fatalf("estado inesperado: %v", doc)
	}
	sessions, ok := doc["sessions"].([]any)
	if !ok || len(sessions) != 2 || sessions[0] != "plasma" || sessions[1] != "plasma-x11" {
		t.Fatalf("sessions = %v", doc["sessions"])
	}
	if doc["inGameMode"] != false {
		t.Fatalf("inGameMode = %v", doc["inGameMode"])
	}
	calls := readIntegrationLog(t, logPath)
	for _, want := range []string{
		"get-default-login-mode",
		"get-default-desktop-session",
		"get-valid-desktop-sessions",
	} {
		if !strings.Contains(calls, want) {
			t.Fatalf("no se llamó a %s:\n%s", want, calls)
		}
	}
}

func TestSteamosStatusDetectsGameModeFromSessionEnv(t *testing.T) {
	cases := []struct {
		key   string
		value string
	}{
		{"XDG_CURRENT_DESKTOP", "gamescope"},
		{"DESKTOP_SESSION", "Steam Gaming"},
		{"XDG_SESSION_DESKTOP", "SteamOS-GAMESCOPE"},
	}
	for _, tc := range cases {
		t.Run(tc.key, func(t *testing.T) {
			isolateIntegrationTools(t, nil)
			t.Setenv(tc.key, tc.value)
			code, stdout, stderr := captureRun(t, "steamos", "status")
			if code != 0 {
				t.Fatalf("status = %d, stderr=%q", code, stderr)
			}
			var doc steamosState
			if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
				t.Fatal(err)
			}
			if !doc.InGameMode {
				t.Fatalf("%s=%q no detectado como Modo juego: %+v", tc.key, tc.value, doc)
			}
			if doc.Available {
				t.Fatalf("sin steamosctl available debería ser false: %+v", doc)
			}
			if doc.Sessions == nil || len(doc.Sessions) != 0 {
				t.Fatalf("sessions sin steamosctl debe ser []: %+v", doc.Sessions)
			}
		})
	}
}

func TestSteamosStatusWithoutSteamOSDoesNotFail(t *testing.T) {
	isolateIntegrationTools(t, nil)
	code, stdout, stderr := captureRun(t, "steamos", "status")
	if code != 0 || stderr != "" {
		t.Fatalf("status = %d, stderr=%q", code, stderr)
	}
	if !strings.Contains(stdout, `"available":false`) ||
		!strings.Contains(stdout, `"sessions":[]`) {
		t.Fatalf("JSON inesperado: %q", stdout)
	}
}

func TestSteamosStatusHonorsTimeout(t *testing.T) {
	old := steamosQueryTimeout
	steamosQueryTimeout = 100 * time.Millisecond
	defer func() { steamosQueryTimeout = old }()
	isolateIntegrationTools(t, map[string]string{
		"steamosctl": "#!/bin/sh\nwhile :; do :; done\n",
	})
	start := time.Now()
	code, stdout, stderr := captureRun(t, "steamos", "status")
	if code != 0 {
		t.Fatalf("status = %d, stderr=%q", code, stderr)
	}
	if time.Since(start) > 2*time.Second {
		t.Fatalf("status no respetó el timeout: %s", time.Since(start))
	}
	var doc steamosState
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatal(err)
	}
	if !doc.Available || doc.LoginMode != "" {
		t.Fatalf("estado tras timeout inesperado: %+v", doc)
	}
}

func TestSteamosGameModePrefersSteamosctlAndFallsBackToSessionSelect(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"steamosctl":             fakeSteamosctl,
		"steamos-session-select": fakeSessionSelect,
	})
	code, _, stderr := captureRun(t, "steamos", "game-mode")
	if code != 0 {
		t.Fatalf("game-mode = %d, stderr=%q", code, stderr)
	}
	log := readIntegrationLog(t, logPath)
	if !strings.Contains(log, "switch-to-game-mode") {
		t.Fatalf("no se llamó a steamosctl:\n%s", log)
	}
	if strings.Contains(log, "session-select") {
		t.Fatalf("no debe usar el fallback si steamosctl funciona:\n%s", log)
	}

	_, logPath = isolateIntegrationTools(t, map[string]string{
		"steamos-session-select": fakeSessionSelect,
	})
	code, _, stderr = captureRun(t, "steamos", "game-mode")
	if code != 0 {
		t.Fatalf("fallback game-mode = %d, stderr=%q", code, stderr)
	}
	log = readIntegrationLog(t, logPath)
	if log != "session-select gamescope" {
		t.Fatalf("fallback = %q", log)
	}

	isolateIntegrationTools(t, nil)
	code, _, stderr = captureRun(t, "steamos", "game-mode")
	if code != 1 || !strings.Contains(stderr, "Modo juego") {
		t.Fatalf("sin herramientas = %d, stderr=%q", code, stderr)
	}
}

func TestSteamosDesktopModeRequiresSteamosctl(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"steamosctl": fakeSteamosctl,
	})
	code, _, stderr := captureRun(t, "steamos", "desktop-mode")
	if code != 0 {
		t.Fatalf("desktop-mode = %d, stderr=%q", code, stderr)
	}
	if log := readIntegrationLog(t, logPath); !strings.Contains(log, "switch-to-desktop-mode") {
		t.Fatalf("llamadas = %q", log)
	}

	isolateIntegrationTools(t, map[string]string{
		"steamos-session-select": fakeSessionSelect,
	})
	code, _, stderr = captureRun(t, "steamos", "desktop-mode")
	if code != 1 || !strings.Contains(stderr, "steamosctl") {
		t.Fatalf("desktop-mode sin steamosctl = %d, stderr=%q", code, stderr)
	}
}

func TestSteamosToggleChoosesByInGameModeOrLoginMode(t *testing.T) {
	cases := []struct {
		name       string
		loginMode  string
		envKey     string
		envValue   string
		wantSwitch string
		avoid      string
	}{
		{
			name:       "escritorio con login desktop va a juego",
			loginMode:  "desktop",
			wantSwitch: "switch-to-game-mode",
			avoid:      "switch-to-desktop-mode",
		},
		{
			name:       "login game va a escritorio",
			loginMode:  "game",
			wantSwitch: "switch-to-desktop-mode",
			avoid:      "switch-to-game-mode",
		},
		{
			name:       "entorno gamescope va a escritorio",
			loginMode:  "desktop",
			envKey:     "XDG_CURRENT_DESKTOP",
			envValue:   "gamescope",
			wantSwitch: "switch-to-desktop-mode",
			avoid:      "switch-to-game-mode",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, logPath := isolateIntegrationTools(t, map[string]string{
				"steamosctl": fakeSteamosctl,
			})
			t.Setenv("FAKE_LOGIN_MODE", tc.loginMode)
			if tc.envKey != "" {
				t.Setenv(tc.envKey, tc.envValue)
			}
			code, _, stderr := captureRun(t, "steamos", "toggle")
			if code != 0 {
				t.Fatalf("toggle = %d, stderr=%q", code, stderr)
			}
			log := readIntegrationLog(t, logPath)
			if !strings.Contains(log, tc.wantSwitch) {
				t.Fatalf("toggle debería llamar a %s:\n%s", tc.wantSwitch, log)
			}
			if strings.Contains(log, tc.avoid) {
				t.Fatalf("toggle no debería llamar a %s:\n%s", tc.avoid, log)
			}
		})
	}
}

func TestParseSteamosHelpers(t *testing.T) {
	if got := parseSteamosValue("Default login mode: desktop\n"); got != "desktop" {
		t.Fatalf("parseSteamosValue = %q", got)
	}
	if got := parseSteamosValue("game"); got != "game" {
		t.Fatalf("parseSteamosValue simple = %q", got)
	}
	sessions := parseSteamosSessions("Valid desktop sessions:\n- plasma\n* plasma-x11\nplasma\n")
	if len(sessions) != 2 || sessions[0] != "plasma" || sessions[1] != "plasma-x11" {
		t.Fatalf("parseSteamosSessions = %v", sessions)
	}
}

func TestSteamosCommandValidation(t *testing.T) {
	isolateIntegrationTools(t, nil)
	if code, _, _ := captureRun(t, "steamos", "inventado"); code != 2 {
		t.Fatalf("acción desconocida = %d, want 2", code)
	}
	if code, _, _ := captureRun(t, "steamos", "status", "extra"); code != 2 {
		t.Fatalf("status extra = %d, want 2", code)
	}
}
