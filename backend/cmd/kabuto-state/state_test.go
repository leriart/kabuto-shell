package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"testing"
)

func TestAddNotificationConcurrentWritesKeepAllEntries(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "notifications.json")
	const workers = 16
	var group sync.WaitGroup
	errs := make(chan error, workers)
	for index := 0; index < workers; index++ {
		group.Add(1)
		go func(index int) {
			defer group.Done()
			entry := map[string]interface{}{
				"appName":   "Prueba",
				"summary":   fmt.Sprintf("Aviso %02d", index),
				"body":      "cuerpo",
				"timestamp": int64(1_700_000_000_000 + index*1000),
			}
			if _, err := addNotification(entry, path); err != nil {
				errs <- err
			}
		}(index)
	}
	group.Wait()
	close(errs)
	for err := range errs {
		t.Fatalf("addNotification concurrente: %v", err)
	}
	entries := loadNotifications(path)
	if len(entries) != workers {
		t.Fatalf("entradas = %d, quiero %d", len(entries), workers)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o644 {
		t.Fatalf("permisos = %o, quiero 644", info.Mode().Perm())
	}
	files, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	for _, file := range files {
		if strings.HasPrefix(file.Name(), ".") {
			t.Fatalf("quedó un temporal: %s", file.Name())
		}
	}
}

func TestReadJSONRejectsOversizedFiles(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "enorme.json")
	file, err := os.Create(path)
	if err != nil {
		t.Fatal(err)
	}
	if err := file.Truncate(maxStateFileBytes + 1); err != nil {
		file.Close()
		t.Fatal(err)
	}
	if err := file.Close(); err != nil {
		t.Fatal(err)
	}
	if value := readJSON(path); value != nil {
		t.Fatalf("readJSON aceptó un archivo de %d bytes: %v", maxStateFileBytes+1, value)
	}
}

func TestNormalizeHistoryLimitsAndDedupesAfterConcurrentInput(t *testing.T) {
	entries := make([]Entry, 0, 64)
	for index := 0; index < 64; index++ {
		entries = append(entries, Entry{
			AppName:   "Prueba",
			Summary:   fmt.Sprintf("Aviso %02d", index),
			Timestamp: int64(1_700_000_000_000 + index*1000),
		})
	}
	normalized := normalizeHistoryEntries(entries)
	if len(normalized) != maxHistory {
		t.Fatalf("historial = %d, quiero %d", len(normalized), maxHistory)
	}
	if normalized[0].Summary != "Aviso 63" || normalized[len(normalized)-1].Summary != "Aviso 14" {
		t.Fatalf("orden inesperado: primero=%q último=%q",
			normalized[0].Summary, normalized[len(normalized)-1].Summary)
	}
	duplicate := append([]Entry{}, entries...)
	duplicate = append(duplicate, Entry{
		AppName:   "Prueba",
		Summary:   "Aviso 63",
		Timestamp: int64(1_700_000_000_000 + 64_000),
	})
	normalized = normalizeHistoryEntries(duplicate)
	count := 0
	for _, entry := range normalized {
		if entry.Summary == "Aviso 63" {
			count++
		}
	}
	if count != 1 {
		t.Fatalf("Aviso 63 quedó %d veces", count)
	}
}

func TestScaleEnvironmentFileQuotesSpecialXDGPaths(t *testing.T) {
	root := t.TempDir()
	home := filepath.Join(root, "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)

	t.Setenv("XDG_CONFIG_HOME", filepath.Join(root, "config & espacios | ya"))
	want := `EnvironmentFile=-"` + filepath.Join(root, "config & espacios | ya", "kabuto", "scale.env") + `"`
	if got := scaleEnvironmentFile(); got != want {
		t.Fatalf("scaleEnvironmentFile con espacios = %q, quiero %q", got, want)
	}

	t.Setenv("XDG_CONFIG_HOME", filepath.Join(home, ".config"))
	if got := scaleEnvironmentFile(); got != "EnvironmentFile=-%h/.config/kabuto/scale.env" {
		t.Fatalf("scaleEnvironmentFile por defecto = %q", got)
	}

	t.Setenv("XDG_CONFIG_HOME", filepath.Join(root, "100%"))
	if got := scaleEnvironmentFile(); got != "EnvironmentFile=-"+filepath.Join(root, "100%%", "kabuto", "scale.env") {
		t.Fatalf("scaleEnvironmentFile con %% = %q", got)
	}
}

// stateBinary compila el paquete una vez por test en un directorio temporal
// (go run aplanaría cualquier exit !=0 a 1 y los códigos 2 de uso se perderían).
func stateBinary(t *testing.T) string {
	t.Helper()
	dir, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	bin := filepath.Join(t.TempDir(), "kabuto-state")
	cmd := exec.Command("go", "build", "-o", bin, ".")
	cmd.Dir = dir
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("go build kabuto-state: %v\n%s", err, out)
	}
	return bin
}

// runState ejecuta el binario compilado con HOME/XDG en un directorio temporal
// para no tocar el host. Devuelve código de salida y stdout/stderr.
func runState(t *testing.T, home string, args ...string) (int, string, string) {
	t.Helper()
	cmd := exec.Command(stateBinary(t), args...)
	cmd.Env = append(os.Environ(),
		"HOME="+home,
		"XDG_CONFIG_HOME="+filepath.Join(home, ".config"),
		"XDG_CACHE_HOME="+filepath.Join(home, ".cache"),
		"XDG_DATA_HOME="+filepath.Join(home, ".local", "share"),
	)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	code := 0
	if err := cmd.Run(); err != nil {
		var exitErr *exec.ExitError
		if !errors.As(err, &exitErr) {
			t.Fatalf("runState %v: %v (stderr=%s)", args, err, stderr.String())
		}
		code = exitErr.ExitCode()
	}
	return code, stdout.String(), stderr.String()
}

func TestEnsureCommandCreatesMissingAndIsIdempotent(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, ".config", "kabuto", "nuevo.json")
	code, stdout, stderr := runState(t, home, "ensure", target, `{"ok":true}`)
	if code != 0 {
		t.Fatalf("ensure ausente: código %d (stderr=%s)", code, stderr)
	}
	var payload map[string]interface{}
	if err := json.Unmarshal([]byte(stdout), &payload); err != nil {
		t.Fatalf("ensure: salida no JSON %q: %v", stdout, err)
	}
	if payload["created"] != true || payload["path"] != target {
		t.Fatalf("ensure: payload inesperado %v", payload)
	}
	if data, err := os.ReadFile(target); err != nil || string(data) != `{"ok":true}` {
		t.Fatalf("ensure: contenido %q err=%v", data, err)
	}

	code, stdout, stderr = runState(t, home, "ensure", target, `{"otro":2}`)
	if code != 0 {
		t.Fatalf("ensure segunda vez: código %d (stderr=%s)", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &payload); err != nil {
		t.Fatalf("ensure segunda vez: salida no JSON %q: %v", stdout, err)
	}
	if payload["created"] != false {
		t.Fatalf("ensure segunda vez: created=%v, quiero false (idempotente)", payload["created"])
	}
	if data, _ := os.ReadFile(target); string(data) != `{"ok":true}` {
		t.Fatalf("ensure pisó el archivo existente: %q", data)
	}
}

func TestEnsureCommandRejectsInvalidDefaultAndMissingArgs(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, "roto.json")
	code, _, _ := runState(t, home, "ensure", target, `{roto`)
	if code != 2 {
		t.Fatalf("default inválido: código %d, quiero 2", code)
	}
	if _, err := os.Stat(target); !os.IsNotExist(err) {
		t.Fatalf("default inválido creó el archivo (err=%v)", err)
	}
	if code, _, _ := runState(t, home, "ensure", target); code != 2 {
		t.Fatalf("sin JSON: código %d, quiero 2", code)
	}
	if code, _, _ := runState(t, home, "ensure"); code != 2 {
		t.Fatalf("sin args: código %d, quiero 2", code)
	}
}

func TestEnsureManyCreatesAllAndRespectsExisting(t *testing.T) {
	home := t.TempDir()
	existing := filepath.Join(home, ".config", "kabuto", "ya.json")
	if err := os.MkdirAll(filepath.Dir(existing), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(existing, []byte(`{corrupto`), 0o644); err != nil {
		t.Fatal(err)
	}
	freshA := filepath.Join(home, ".config", "kabuto", "a.json")
	freshB := filepath.Join(home, ".cache", "kabuto", "b.json")
	manifest := filepath.Join(home, "manifiesto.json")
	body := fmt.Sprintf(`[{"path":%q,"default":{"a":1}},{"path":%q,"default":{"ya":true}},{"path":%q,"default":[1,2]}]`,
		freshA, existing, freshB)
	if err := os.WriteFile(manifest, []byte(body), 0o644); err != nil {
		t.Fatal(err)
	}

	code, stdout, stderr := runState(t, home, "ensure-many", manifest)
	if code != 0 {
		t.Fatalf("ensure-many: código %d (stderr=%s)", code, stderr)
	}
	var results []map[string]interface{}
	if err := json.Unmarshal([]byte(stdout), &results); err != nil {
		t.Fatalf("ensure-many: salida no JSON %q: %v", stdout, err)
	}
	if len(results) != 3 {
		t.Fatalf("ensure-many: %d resultados, quiero 3", len(results))
	}
	createdByPath := map[string]bool{}
	for _, result := range results {
		created, _ := result["created"].(bool)
		createdByPath[result["path"].(string)] = created
	}
	if !createdByPath[freshA] || createdByPath[existing] || !createdByPath[freshB] {
		t.Fatalf("ensure-many: created inesperado %v", createdByPath)
	}
	if data, _ := os.ReadFile(existing); string(data) != `{corrupto` {
		t.Fatalf("ensure-many pisó el corrupto existente: %q", data)
	}
	for path, want := range map[string]string{freshA: `{"a":1}`, freshB: `[1,2]`} {
		if data, err := os.ReadFile(path); err != nil || string(data) != want {
			t.Fatalf("ensure-many %s = %q err=%v, quiero %q", path, data, err, want)
		}
	}

	code, stdout, stderr = runState(t, home, "ensure-many", manifest)
	if code != 0 {
		t.Fatalf("ensure-many segunda vez: código %d (stderr=%s)", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &results); err != nil {
		t.Fatalf("ensure-many segunda vez: %v", err)
	}
	for _, result := range results {
		if result["created"] != false {
			t.Fatalf("ensure-many no idempotente en %v", result["path"])
		}
	}
}

func TestEnsureManyInvalidManifestCreatesNothing(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, ".config", "kabuto", "no-se-crea.json")
	other := filepath.Join(home, "b.json")
	cases := map[string]string{
		"no-array":     `{"path":"x","default":{}}`,
		"sin-default":  fmt.Sprintf(`[{"path":%q,"default":{"ok":true}},{"path":%q}]`, target, other),
		"path-vacio":   `[{"path":"","default":{}}]`,
		"default-roto": `[{"path":"` + target + `","default":}]`,
		"json-basura":  `[{"path":`,
		"datos-extra":  `[{"path":"` + target + `","default":{}}] basura`,
	}
	for name, body := range cases {
		manifest := filepath.Join(home, name+".json")
		if err := os.WriteFile(manifest, []byte(body), 0o644); err != nil {
			t.Fatal(err)
		}
		code, _, _ := runState(t, home, "ensure-many", manifest)
		if code != 2 {
			t.Fatalf("%s: código %d, quiero 2", name, code)
		}
		if _, err := os.Stat(target); !os.IsNotExist(err) {
			t.Fatalf("%s: creó %s pese al manifiesto inválido", name, target)
		}
		if _, err := os.Stat(other); !os.IsNotExist(err) {
			t.Fatalf("%s: creó %s pese al manifiesto inválido", name, other)
		}
	}
	if code, _, _ := runState(t, home, "ensure-many"); code != 2 {
		t.Fatalf("ensure-many sin manifiesto: código %d, quiero 2", code)
	}
}
