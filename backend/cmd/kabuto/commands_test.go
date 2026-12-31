package main

import (
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func isolateCLITools(t *testing.T, tools map[string]string) (string, string) {
	t.Helper()
	dir := t.TempDir()
	home := filepath.Join(dir, "home")
	binDir := filepath.Join(dir, "bin")
	configDir := filepath.Join(dir, "config")
	cacheDir := filepath.Join(dir, "cache")
	dataDir := filepath.Join(dir, "data")
	for _, folder := range []string{home, binDir, configDir, cacheDir, dataDir} {
		if err := os.MkdirAll(folder, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	logPath := filepath.Join(dir, "calls.log")
	t.Setenv("HOME", home)
	t.Setenv("XDG_BIN_HOME", filepath.Join(dir, "xdg-bin"))
	t.Setenv("XDG_CONFIG_HOME", configDir)
	t.Setenv("XDG_CACHE_HOME", cacheDir)
	t.Setenv("XDG_DATA_HOME", dataDir)
	t.Setenv("PATH", binDir)
	t.Setenv("KABUTO_REPO", "")
	t.Setenv("KABUTO_NO_SYSTEMCTL", "1")
	t.Setenv("FAKE_KABUTO_LOG", logPath)
	for name, body := range tools {
		path := filepath.Join(binDir, name)
		if err := os.WriteFile(path, []byte(body), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	return binDir, logPath
}

func captureCLI(t *testing.T, args ...string) (int, string, string) {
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
	code := runCLI(args)
	_ = outW.Close()
	_ = errW.Close()
	os.Stdout, os.Stderr = oldOut, oldErr
	outRaw, _ := io.ReadAll(outR)
	errRaw, _ := io.ReadAll(errR)
	_ = outR.Close()
	_ = errR.Close()
	return code, string(outRaw), string(errRaw)
}

func readCLITestLog(t *testing.T, path string) string {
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

func TestBrightnessRestoreRejectsMissingOrInvalidPercent(t *testing.T) {
	_, logPath := isolateCLITools(t, map[string]string{
		"kabuto-wm": `#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_KABUTO_LOG"
printf '{"available":true,"percent":50,"display":"eDP-1","backend":"sysfs","error":null}\n'
`,
	})
	configDir := filepath.Join(os.Getenv("XDG_CONFIG_HOME"), "kabuto")
	if err := os.MkdirAll(configDir, 0o755); err != nil {
		t.Fatal(err)
	}
	savedPath := filepath.Join(configDir, "brightness.json")

	for _, payload := range []string{
		"{}\n",
		`{"percent": null}` + "\n",
		`{"percent": "abc"}` + "\n",
		`{"percent": 150}` + "\n",
	} {
		if err := os.WriteFile(savedPath, []byte(payload), 0o644); err != nil {
			t.Fatal(err)
		}
		code, stdout, stderr := captureCLI(t, "brightness", "-r")
		if code == 0 {
			t.Fatalf("brightness -r con %q debería fallar (stdout=%q)", payload, stdout)
		}
		if strings.Contains(stdout, "restaurado") {
			t.Fatalf("no debe anunciar restauración con %q: %q", payload, stdout)
		}
		if !strings.Contains(stderr, "percent") {
			t.Fatalf("el error debe mencionar percent con %q: %q", payload, stderr)
		}
		if calls := readCLITestLog(t, logPath); calls != "" {
			t.Fatalf("no debe invocarse kabuto-wm con %q: %q", payload, calls)
		}
	}

	if err := os.WriteFile(savedPath, []byte(`{"percent": 40}`+"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	code, _, stderr := captureCLI(t, "brightness", "-r")
	if code != 0 {
		t.Fatalf("brightness -r válido = %d, stderr=%q", code, stderr)
	}
	if calls := readCLITestLog(t, logPath); calls != "brightness --set 40" {
		t.Fatalf("llamada inesperada a kabuto-wm: %q", calls)
	}
}

func TestLockQDBusFallbackUsesScreenSaverLock(t *testing.T) {
	_, logPath := isolateCLITools(t, map[string]string{
		"qdbus": `#!/bin/sh
printf 'qdbus %s\n' "$*" >> "$FAKE_KABUTO_LOG"
exit 0
`,
	})
	code, _, stderr := captureCLI(t, "lock")
	if code != 0 {
		t.Fatalf("lock = %d, stderr=%q", code, stderr)
	}
	want := "qdbus org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock"
	if calls := readCLITestLog(t, logPath); calls != want {
		t.Fatalf("llamadas = %q, want %q", calls, want)
	}
}

// «kabuto restart» recarga la unidad (daemon-reload) antes de reiniciar para
// que un drop-in recién escrito (escala) se aplique; con KABUTO_NO_SYSTEMCTL=1
// no se invoca systemctl en absoluto.
func TestRestartDaemonReloadsBeforeRestarting(t *testing.T) {
	_, logPath := isolateCLITools(t, map[string]string{
		"systemctl": `#!/bin/sh
echo "systemctl $*" >> "$FAKE_KABUTO_LOG"
exit 0
`,
	})
	t.Setenv("KABUTO_NO_SYSTEMCTL", "0")
	code, stdout, stderr := captureCLI(t, "restart")
	if code != 0 {
		t.Fatalf("restart = %d, stdout=%q, stderr=%q", code, stdout, stderr)
	}
	want := "systemctl --user daemon-reload\nsystemctl --user restart kabuto-shell.service"
	if calls := readCLITestLog(t, logPath); calls != want {
		t.Fatalf("llamadas = %q, want %q", calls, want)
	}
}

func TestRestartSkipsSystemctlWhenDisabled(t *testing.T) {
	_, logPath := isolateCLITools(t, map[string]string{
		"systemctl": `#!/bin/sh
echo "systemctl $*" >> "$FAKE_KABUTO_LOG"
exit 0
`,
	})
	// isolateCLITools ya deja KABUTO_NO_SYSTEMCTL=1.
	code, _, _ := captureCLI(t, "restart")
	if code == 0 {
		t.Fatalf("restart con KABUTO_NO_SYSTEMCTL=1 debe fallar controlado")
	}
	if calls := readCLITestLog(t, logPath); calls != "" {
		t.Fatalf("no debe invocarse systemctl con %q", calls)
	}
}
