package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func nightlightFakeTools() map[string]string {
	reader := "#!/bin/sh\n" +
		"case \"$6\" in\n" +
		"  Active) echo false ;;\n" +
		"  Mode) echo 0 ;;\n" +
		"  NightTemperature) echo 6500 ;;\n" +
		"esac\n"
	return map[string]string{
		"kreadconfig6": reader,
		"kwin_wayland": "#!/bin/sh\necho 'kwin 6.7.5'\n",
	}
}

func TestNightlightApplyStateWriteErrorRollsBackAndFails(t *testing.T) {
	binDir, logPath := isolateIntegrationTools(t, nightlightFakeTools())
	// Reemplaza el kwriteconfig6 por uno que apunta al log real.
	writer := "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"" + logPath + "\"\nexit 0\n"
	if err := os.WriteFile(filepath.Join(binDir, "kwriteconfig6"), []byte(writer), 0o755); err != nil {
		t.Fatal(err)
	}
	dir := filepath.Dir(logPath)
	cacheFile := filepath.Join(dir, "cache-como-archivo")
	if err := os.WriteFile(cacheFile, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("XDG_CACHE_HOME", cacheFile)

	code, stdout, stderr := captureRun(t, "nightlight", "--level", "soft")
	if code != 1 {
		t.Fatalf("nightlight --level con estado no escribible = %d, stdout=%q stderr=%q", code, stdout, stderr)
	}
	if !strings.Contains(stderr, "no se pudo guardar el estado") {
		t.Fatalf("falta el error de estado: %q", stderr)
	}
	calls := readIntegrationLog(t, logPath)
	if !strings.Contains(calls, "--key NightTemperature 4000 --notify") {
		t.Fatalf("no se aplicó la temperatura: %s", calls)
	}
	if !strings.Contains(calls, "--key Active false --notify") {
		t.Fatalf("no se restauró Active tras fallar el estado: %s", calls)
	}
	if !strings.Contains(calls, "--key NightTemperature 6500") {
		t.Fatalf("no se restauró la temperatura previa tras fallar el estado: %s", calls)
	}
}

func TestNightlightOffKeepsStateWhenKConfigFails(t *testing.T) {
	binDir, logPath := isolateIntegrationTools(t, nightlightFakeTools())
	writer := "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"" + logPath + "\"\nexit 0\n"
	if err := os.WriteFile(filepath.Join(binDir, "kwriteconfig6"), []byte(writer), 0o755); err != nil {
		t.Fatal(err)
	}

	code, _, stderr := captureRun(t, "nightlight", "--level", "soft")
	if code != 0 {
		t.Fatalf("nightlight --level soft = %d, stderr=%q", code, stderr)
	}
	if _, err := os.Stat(nightlightStatePath()); err != nil {
		t.Fatalf("no se creó nightlight.json: %v", err)
	}

	failing := "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"" + logPath + "\"\nexit 1\n"
	if err := os.WriteFile(filepath.Join(binDir, "kwriteconfig6"), []byte(failing), 0o755); err != nil {
		t.Fatal(err)
	}
	code, _, stderr = captureRun(t, "nightlight", "--off")
	if code != 1 {
		t.Fatalf("nightlight --off con kwriteconfig6 fallando = %d, stderr=%q", code, stderr)
	}
	if !strings.Contains(stderr, "no se pudo restaurar") {
		t.Fatalf("falta el error de restauración: %q", stderr)
	}
	if _, err := os.Stat(nightlightStatePath()); err != nil {
		t.Fatalf("no debe borrarse el estado si falla la restauración: %v", err)
	}
}

func TestNightlightOffWithoutStatePropagatesWriteError(t *testing.T) {
	binDir, logPath := isolateIntegrationTools(t, nightlightFakeTools())
	failing := "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"" + logPath + "\"\nexit 1\n"
	if err := os.WriteFile(filepath.Join(binDir, "kwriteconfig6"), []byte(failing), 0o755); err != nil {
		t.Fatal(err)
	}
	code, _, stderr := captureRun(t, "nightlight", "--off")
	if code != 1 {
		t.Fatalf("nightlight --off sin estado y con escritura fallida = %d, stderr=%q", code, stderr)
	}
	if !strings.Contains(stderr, "no se pudo restaurar") {
		t.Fatalf("falta el error: %q", stderr)
	}
}

func TestWriteNightlightStateFileReturnsError(t *testing.T) {
	binDir, _ := isolateIntegrationTools(t, nightlightFakeTools())
	_ = binDir
	dir := t.TempDir()
	cacheFile := filepath.Join(dir, "cache-como-archivo")
	if err := os.WriteFile(cacheFile, []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("XDG_CACHE_HOME", cacheFile)
	if err := writeNightlightStateFile(map[string]any{"level": "soft"}); err == nil {
		t.Fatalf("writeNightlightStateFile debería devolver error")
	}
}
