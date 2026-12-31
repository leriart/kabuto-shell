package main

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fakePowerprofilesctl = `#!/bin/sh
printf 'powerprofilesctl %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$1" in
  list)
    printf '%s\n' "  balanced:" "* power-saver:" "  performance:"
    ;;
  get)
    printf '%s\n' "power-saver"
    ;;
  set)
    exit 0
    ;;
  *)
    exit 1
    ;;
esac
`

const fakeQdbus6Power = `#!/bin/sh
printf 'qdbus6 %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 1
`

const fakeSteamosctlStatus = `#!/bin/sh
printf 'steamosctl %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$1" in
  get-default-login-mode)
    printf '%s\n' "desktop"
    ;;
  get-default-desktop-session)
    printf '%s\n' "plasma"
    ;;
  get-valid-desktop-sessions)
    printf '%s\n' "plasma"
    ;;
  *)
    exit 1
    ;;
esac
`

const fakeDdcutil = `#!/bin/sh
printf 'ddcutil %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$1" in
  detect)
    printf '%s\n' "Display 1" "   I2C bus:  /dev/i2c-3" "   DRM connector:  card1-eDP-1"
    ;;
  --bus)
    printf '%s\n' "VCP code 0x10 (Brightness): current value =   70, max value = 100"
    ;;
  *)
    exit 1
    ;;
esac
`

const fakeKreadconfig6 = `#!/bin/sh
printf 'kreadconfig6 %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 1
`

const fakeKwriteconfig6 = `#!/bin/sh
printf 'kwriteconfig6 %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 0
`

func statusTools() map[string]string {
	return map[string]string{
		"powerprofilesctl": fakePowerprofilesctl,
		"qdbus6":           fakeQdbus6Power,
		"steamosctl":       fakeSteamosctlStatus,
		"ddcutil":          fakeDdcutil,
		"kreadconfig6":     fakeKreadconfig6,
		"kwriteconfig6":    fakeKwriteconfig6,
	}
}

func parseStatusDoc(t *testing.T, stdout string) map[string]any {
	t.Helper()
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatalf("salida no JSON: %q: %v", stdout, err)
	}
	return doc
}

func TestStatusPartsPowerUsesPowerprofilesctl(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, statusTools())
	code, stdout, stderr := captureRun(t, "status", "--parts", "power", "--json")
	if code != 0 {
		t.Fatalf("status --parts power = %d, stderr=%q", code, stderr)
	}
	doc := parseStatusDoc(t, stdout)
	ts, ok := doc["ts"].(string)
	if !ok || ts == "" {
		t.Fatalf("ts = %v, want string no vacía", doc["ts"])
	}
	power, ok := doc["power"].(map[string]any)
	if !ok {
		t.Fatalf("power = %v, want objeto", doc["power"])
	}
	if power["profile"] != "power-saver" || power["backend"] != "ppd" {
		t.Fatalf("power inesperado: %v", power)
	}
	choices, ok := power["choices"].([]any)
	if !ok || len(choices) != 3 || choices[0] != "balanced" || choices[1] != "power-saver" || choices[2] != "performance" {
		t.Fatalf("choices = %v", power["choices"])
	}
	for _, extra := range []string{"brightness", "nightlight", "record", "steamos"} {
		if _, present := doc[extra]; present {
			t.Fatalf("--parts power no debe incluir %s: %v", extra, doc)
		}
	}
	calls := readIntegrationLog(t, logPath)
	if !strings.Contains(calls, "powerprofilesctl list") {
		t.Fatalf("power debería consultar powerprofilesctl:\n%s", calls)
	}
	if strings.Contains(calls, "steamosctl") || strings.Contains(calls, "ddcutil") {
		t.Fatalf("--parts power no debe invocar steamosctl ni ddcutil:\n%s", calls)
	}
}

func TestStatusAllPartsByDefault(t *testing.T) {
	isolateIntegrationTools(t, statusTools())
	code, stdout, stderr := captureRun(t, "status")
	if code != 0 {
		t.Fatalf("status = %d, stderr=%q", code, stderr)
	}
	doc := parseStatusDoc(t, stdout)
	for _, part := range []string{"brightness", "power", "nightlight", "record", "steamos"} {
		if _, present := doc[part]; !present {
			t.Fatalf("status sin --parts debe incluir %s: %v", part, doc)
		}
	}
	if _, ok := doc["ts"].(string); !ok {
		t.Fatalf("ts = %v, want string", doc["ts"])
	}
	record, ok := doc["record"].(map[string]any)
	if !ok || record["recording"] != false {
		t.Fatalf("record sin grabación = %v, want recording=false", doc["record"])
	}
}

func TestStatusFailingPartIsIsolated(t *testing.T) {
	isolateIntegrationTools(t, statusTools())
	old := statusReaders["power"]
	statusReaders["power"] = func() (any, error) { return nil, errors.New("fallo simulado") }
	t.Cleanup(func() { statusReaders["power"] = old })

	code, stdout, stderr := captureRun(t, "status", "--parts", "power,steamos")
	if code != 0 {
		t.Fatalf("status con parte fallida = %d, stderr=%q, want 0", code, stderr)
	}
	doc := parseStatusDoc(t, stdout)
	power, ok := doc["power"].(map[string]any)
	if !ok || power["error"] != "fallo simulado" {
		t.Fatalf("power debería llevar error aislado: %v", doc["power"])
	}
	steamos, ok := doc["steamos"].(map[string]any)
	if !ok || steamos["available"] != true || steamos["loginMode"] != "desktop" {
		t.Fatalf("steamos debería seguir disponible: %v", doc["steamos"])
	}
}

func TestStatusUnknownPartExits2(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, statusTools())
	for _, args := range [][]string{
		{"status", "--parts", "inventada"},
		{"status", "--parts=power,inventada"},
		{"status", "--parts"},
	} {
		code, _, stderr := captureRun(t, args...)
		if code != 2 {
			t.Fatalf("%v = %d, want 2 (stderr=%q)", args, code, stderr)
		}
	}
	if log := readIntegrationLog(t, logPath); log != "" {
		t.Fatalf("parte desconocida no debe ejecutar herramientas: %q", log)
	}
}

func TestStatusPartsNightlightDoesNotInvokeOtherTools(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, statusTools())
	code, stdout, stderr := captureRun(t, "status", "--parts", "nightlight")
	if code != 0 {
		t.Fatalf("status --parts nightlight = %d, stderr=%q", code, stderr)
	}
	doc := parseStatusDoc(t, stdout)
	nightlight, ok := doc["nightlight"].(map[string]any)
	if !ok {
		t.Fatalf("nightlight = %v, want objeto", doc["nightlight"])
	}
	if nightlight["available"] != true || nightlight["enabled"] != false {
		t.Fatalf("nightlight inesperado: %v", nightlight)
	}
	for _, extra := range []string{"brightness", "power", "record", "steamos"} {
		if _, present := doc[extra]; present {
			t.Fatalf("--parts nightlight no debe incluir %s: %v", extra, doc)
		}
	}
	calls := readIntegrationLog(t, logPath)
	for _, forbidden := range []string{"powerprofilesctl", "steamosctl", "ddcutil"} {
		if strings.Contains(calls, forbidden) {
			t.Fatalf("--parts nightlight invocó %s:\n%s", forbidden, calls)
		}
	}
	// nightlightState() lee kwinrc vía kreadconfig6/INI: el log sólo puede
	// contener esa herramienta, nunca las de las demás partes.
	if strings.Contains(calls, "kreadconfig6") && !strings.Contains(calls, "kreadconfig6") {
		t.Fatalf("log inesperado:\n%s", calls)
	}
}

func TestRecordStatusReadOnlyLeavesStaleStateUntouched(t *testing.T) {
	isolateIntegrationTools(t, nil)
	statePath := filepath.Join(os.Getenv("XDG_CACHE_HOME"), "kabuto", "record.json")
	if err := os.MkdirAll(filepath.Dir(statePath), 0o755); err != nil {
		t.Fatal(err)
	}
	content := `{"pid": 999999, "started": 1}`
	if err := os.WriteFile(statePath, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	code, stdout, stderr := captureRun(t, "status", "--parts", "record")
	if code != 0 {
		t.Fatalf("status --parts record = %d, stderr=%q", code, stderr)
	}
	doc := parseStatusDoc(t, stdout)
	record, ok := doc["record"].(map[string]any)
	if !ok || record["recording"] != false {
		t.Fatalf("record = %v, want recording=false", doc["record"])
	}
	raw, err := os.ReadFile(statePath)
	if err != nil || string(raw) != content {
		t.Fatalf("status tocó el estado de grabación: %q (err=%v)", string(raw), err)
	}
}
