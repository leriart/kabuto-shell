package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fakeDDCBrightness = `#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$1" in
  detect)
    printf '%s\n' 'Display 1'
    printf '%s\n' '   I2C bus:  /dev/i2c-4'
    printf '%s\n' '   DRM connector:           card1-HDMI-A-1'
    exit 0 ;;
  --bus)
    shift 2
    case "$1" in
      getvcp)
        value=100
        if [ -n "${FAKE_DDC_VALUE_FILE:-}" ] && [ -f "$FAKE_DDC_VALUE_FILE" ]; then
          IFS= read -r value < "$FAKE_DDC_VALUE_FILE"
        fi
        printf 'VCP code 0x10 (Brightness): current value = %s, max value = 100\n' "$value"
        exit 0 ;;
      setvcp)
        if [ -n "${FAKE_DDC_VALUE_FILE:-}" ]; then
          printf '%s\n' "$3" > "$FAKE_DDC_VALUE_FILE"
        fi
        exit 0 ;;
    esac ;;
esac
exit 1
`

func TestBrightnessSetResolvesDDCDisplayOnce(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"ddcutil": fakeDDCBrightness,
	})
	dir := filepath.Dir(logPath)
	t.Setenv("KABUTO_BACKLIGHT_DIR", filepath.Join(dir, "sin-backlight"))
	valueFile := filepath.Join(dir, "ddc-value")
	t.Setenv("FAKE_DDC_VALUE_FILE", valueFile)

	code, stdout, stderr := captureRun(t, "brightness", "--set", "42")
	if code != 0 {
		t.Fatalf("brightness --set = %d, stderr=%q", code, stderr)
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatalf("salida no JSON: %q: %v", stdout, err)
	}
	if doc["percent"] != float64(42) || doc["backend"] != "ddcutil" {
		t.Fatalf("estado inesperado: %v", doc)
	}
	calls := readIntegrationLog(t, logPath)
	lines := strings.Split(calls, "\n")
	detect, getvcp, setvcp := 0, 0, 0
	for _, line := range lines {
		switch {
		case line == "detect":
			detect++
		case strings.Contains(line, "getvcp"):
			getvcp++
		case strings.Contains(line, "setvcp"):
			setvcp++
		}
	}
	if detect != 1 || getvcp != 2 || setvcp != 1 {
		t.Fatalf("llamadas ddcutil inesperadas (detect=%d getvcp=%d setvcp=%d):\n%s",
			detect, getvcp, setvcp, calls)
	}
}

func TestScreenFilterDisabledDoesNotWriteICCProfile(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, nil)
	t.Setenv("KABUTO_NO_KWIN_FILTER", "1")

	code, _, stderr := captureRun(t, "screen-filter", "--set", "preset=nightlight")
	if code != 0 {
		t.Fatalf("screen-filter --set = %d, stderr=%q", code, stderr)
	}
	if calls := readIntegrationLog(t, logPath); calls != "" {
		t.Fatalf("se llamó a KScreen con KABUTO_NO_KWIN_FILTER:\n%s", calls)
	}
	profileDir := filepath.Join(os.Getenv("XDG_DATA_HOME"), "kabuto", "screen-filter")
	if entries, err := os.ReadDir(profileDir); err == nil && len(entries) > 0 {
		t.Fatalf("se escribió el perfil ICC con KABUTO_NO_KWIN_FILTER: %v", entries)
	}
	statePath := filepath.Join(os.Getenv("XDG_CONFIG_HOME"), "kabuto", "screen-filter.json")
	if _, err := os.Stat(statePath); err != nil {
		t.Fatalf("no se guardó screen-filter.json: %v", err)
	}
}

func TestWindowControlSkipsShellPathHelperWhenShellIsInstalled(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"gdbus":             "#!/bin/sh\nprintf 'gdbus %s\\n' \"$*\" >> \"$FAKE_INTEGRATION_LOG\"\nexit 0\n",
		"kabuto-shell-path": "#!/bin/sh\nprintf 'helper-called\\n' >> \"$FAKE_INTEGRATION_LOG\"\nprintf '/no/existe\\n'\n",
	})
	t.Setenv("KABUTO_SHELL_DIR", "")
	t.Setenv("KABUTO_REPO", "")

	shellDir := filepath.Join(os.Getenv("XDG_CONFIG_HOME"), "quickshell", "kabuto")
	modules := filepath.Join(shellDir, "modules", "bar")
	if err := os.MkdirAll(modules, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(shellDir, "shell.qml"), []byte("// shell\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(modules, "KWinActiveWindowAction.js"), []byte("var action = \"__ACTION__\";\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(modules, "KWinWindowAction.js"), []byte("var target = \"__TARGET__\";\n"), 0o644); err != nil {
		t.Fatal(err)
	}

	code, _, stderr := captureRun(t, "window-control", "minimize")
	if code != 0 {
		t.Fatalf("window-control = %d, stderr=%q", code, stderr)
	}
	calls := readIntegrationLog(t, logPath)
	if strings.Contains(calls, "helper-called") {
		t.Fatalf("se ejecutó kabuto-shell-path con la shell instalada:\n%s", calls)
	}
	if !strings.Contains(calls, "kabuto-window-control") {
		t.Fatalf("no se cargó el script de control de ventana:\n%s", calls)
	}

	// También la acción del dock evita el helper.
	if err := os.Remove(logPath); err != nil && !os.IsNotExist(err) {
		t.Fatal(err)
	}
	code, _, stderr = captureRun(t, "window-action", "kitty")
	if code != 0 {
		t.Fatalf("window-action = %d, stderr=%q", code, stderr)
	}
	calls = readIntegrationLog(t, logPath)
	if strings.Contains(calls, "helper-called") {
		t.Fatalf("window-action ejecutó kabuto-shell-path:\n%s", calls)
	}
}
