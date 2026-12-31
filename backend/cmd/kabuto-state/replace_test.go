package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

// runStateStdin ejecuta el binario compilado alimentando stdin (replace lo lee
// completo; nunca por argv). Mismo entorno aislado que runState.
func runStateStdin(t *testing.T, home, stdin string, args ...string) (int, string, string) {
	t.Helper()
	bin := stateBinary(t)
	cmd := exec.Command(bin, args...)
	cmd.Env = append(os.Environ(),
		"HOME="+home,
		"XDG_CONFIG_HOME="+filepath.Join(home, ".config"),
		"XDG_CACHE_HOME="+filepath.Join(home, ".cache"),
		"XDG_DATA_HOME="+filepath.Join(home, ".local", "share"),
	)
	cmd.Stdin = strings.NewReader(stdin)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	code := 0
	if err := cmd.Run(); err != nil {
		var exitErr *exec.ExitError
		if !errors.As(err, &exitErr) {
			t.Fatalf("runStateStdin %v: %v (stderr=%s)", args, err, stderr.String())
		}
		code = exitErr.ExitCode()
	}
	return code, stdout.String(), stderr.String()
}

func TestReplaceCreatesMissingFile(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, ".config", "kabuto", "deep", "rices.json")
	code, stdout, stderr := runStateStdin(t, home, `{"rices":[],"version":1}`, "replace", target)
	if code != 0 {
		t.Fatalf("replace ausente: código %d (stderr=%s)", code, stderr)
	}
	var payload map[string]interface{}
	if err := json.Unmarshal([]byte(stdout), &payload); err != nil {
		t.Fatalf("replace: salida no JSON %q: %v", stdout, err)
	}
	if payload["path"] != target {
		t.Fatalf("replace: path=%v, quiero %s", payload["path"], target)
	}
	if n, ok := payload["keys"].(float64); !ok || int(n) != 2 {
		t.Fatalf("replace: keys=%v, quiero 2", payload["keys"])
	}
	data, err := os.ReadFile(target)
	if err != nil {
		t.Fatal(err)
	}
	var obj map[string]interface{}
	if err := json.Unmarshal(data, &obj); err != nil {
		t.Fatalf("replace: fichero no JSON %q: %v", data, err)
	}
	if _, ok := obj["overrides"]; ok {
		t.Fatalf("replace: creó overrides fantasma %v", obj)
	}
}

func TestReplaceOverwritesDeletingAbsentKeys(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, "rices.json")
	// Primero con overrides (el caso fantasma de oleada 2).
	code, _, stderr := runStateStdin(t, home,
		`{"rices":[{"id":"rice-1"}],"overrides":{"kabuto":{"panels":{}}},"version":1}`,
		"replace", target)
	if code != 0 {
		t.Fatalf("replace 1: código %d (stderr=%s)", code, stderr)
	}
	data, _ := os.ReadFile(target)
	if !strings.Contains(string(data), `"overrides"`) {
		t.Fatalf("replace 1: debería tener overrides: %q", data)
	}
	// Ahora sin overrides (reset en QML omite la clave): debe DESAPARECER.
	code, stdout, stderr := runStateStdin(t, home,
		`{"rices":[{"id":"rice-1"}],"version":1}`, "replace", target)
	if code != 0 {
		t.Fatalf("replace 2: código %d (stderr=%s)", code, stderr)
	}
	var payload map[string]interface{}
	if err := json.Unmarshal([]byte(stdout), &payload); err != nil {
		t.Fatalf("replace 2: salida no JSON %q: %v", stdout, err)
	}
	if n, ok := payload["keys"].(float64); !ok || int(n) != 2 {
		t.Fatalf("replace 2: keys=%v, quiero 2", payload["keys"])
	}
	data, _ = os.ReadFile(target)
	var obj map[string]interface{}
	if err := json.Unmarshal(data, &obj); err != nil {
		t.Fatalf("replace 2: fichero no JSON %q: %v", data, err)
	}
	if _, present := obj["overrides"]; present {
		t.Fatalf("replace no borró overrides ausente (fantasma): %v", obj)
	}
	// {} es válido y deja fichero {}
	code, stdout, stderr = runStateStdin(t, home, `{}`, "replace", target)
	if code != 0 {
		t.Fatalf("replace {}: código %d (stderr=%s)", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &payload); err != nil {
		t.Fatalf("replace {}: salida no JSON %q: %v", stdout, err)
	}
	if n, ok := payload["keys"].(float64); !ok || int(n) != 0 {
		t.Fatalf("replace {}: keys=%v, quiero 0", payload["keys"])
	}
	if data, _ := os.ReadFile(target); string(data) != `{}` {
		t.Fatalf("replace {}: fichero=%q, quiero {}", data)
	}
}

func TestReplaceLargeStdinRoundTrip(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, "big.json")
	big := strings.Repeat("x", 200*1024) // >128KB, vía stdin nunca argv
	input := `{"data":"` + big + `","n":1}`
	if len(input) < 128*1024 {
		t.Fatalf("fixture pequeña: %d bytes", len(input))
	}
	code, _, stderr := runStateStdin(t, home, input, "replace", target)
	if code != 0 {
		t.Fatalf("replace grande: código %d (stderr=%s)", code, stderr)
	}
	data, err := os.ReadFile(target)
	if err != nil {
		t.Fatal(err)
	}
	var obj map[string]interface{}
	if err := json.Unmarshal(data, &obj); err != nil {
		t.Fatalf("replace grande: fichero no JSON: %v", err)
	}
	if obj["data"] != big {
		t.Fatalf("replace grande: round-trip truncado (len=%d, quiero %d)",
			len(obj["data"].(string)), len(big))
	}
	if len(data) < 128*1024 {
		t.Fatalf("replace grande: fichero %d bytes, quiero >128KB", len(data))
	}
}

func TestReplaceInvalidInputsExit2AndLeaveFileIntact(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, "ices.json")
	original := `{"keep":true,"version":1}`
	if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(target, []byte(original), 0o644); err != nil {
		t.Fatal(err)
	}
	cases := map[string]string{
		"vacio":         ``,
		"solo-espacios": "  \n\t ",
		"array":         `[1,2,3]`,
		"string":        `"hola"`,
		"numero":        `42`,
		"basura":        `{roto`,
		"dos-valores":   `{"a":1} {"b":2}`,
		"extra-basura":  `{"a":1} basura`,
	}
	for name, stdin := range cases {
		code, _, _ := runStateStdin(t, home, stdin, "replace", target)
		if code != 2 {
			t.Fatalf("%s: código %d, quiero 2", name, code)
		}
		data, err := os.ReadFile(target)
		if err != nil {
			t.Fatal(err)
		}
		if string(data) != original {
			t.Fatalf("%s: tocó el fichero: %q, quiero %q", name, data, original)
		}
	}
	// Sin <archivo> también exit 2.
	if code, _, _ := runStateStdin(t, home, `{"a":1}`, "replace"); code != 2 {
		t.Fatalf("sin archivo: código %d, quiero 2", code)
	}
	// Fichero corrupto previo: replace lo sobrescribe (reemplazo total).
	if err := os.WriteFile(target, []byte(`{corrupto`), 0o644); err != nil {
		t.Fatal(err)
	}
	code, _, stderr := runStateStdin(t, home, `{"ok":true}`, "replace", target)
	if code != 0 {
		t.Fatalf("replace sobre corrupto: código %d (stderr=%s)", code, stderr)
	}
	if data, _ := os.ReadFile(target); string(data) != `{"ok":true}` {
		t.Fatalf("replace sobre corrupto: fichero=%q", data)
	}
}

func TestReplaceIdempotentSamePayloadTwice(t *testing.T) {
	home := t.TempDir()
	target := filepath.Join(home, "sub", "rices.json")
	payload := `{"z":1,"a":"<tag>&","rices":[{"id":"rice-x","name":"A<B>&C"}],"version":1}`
	// Primera vez.
	code, _, stderr := runStateStdin(t, home, payload, "replace", target)
	if code != 0 {
		t.Fatalf("replace 1: código %d (stderr=%s)", code, stderr)
	}
	first, _ := os.ReadFile(target)
	// Segunda vez con el MISMO payload stdin.
	code, _, stderr = runStateStdin(t, home, payload, "replace", target)
	if code != 0 {
		t.Fatalf("replace 2: código %d (stderr=%s)", code, stderr)
	}
	second, _ := os.ReadFile(target)
	if !bytes.Equal(first, second) {
		t.Fatalf("no idempotente:\n1ª: %q\n2ª: %q", first, second)
	}
	// Serialización real del paquete: encodeJSON usa SetEscapeHTML(false) =>
	// <>& van literales (nunca \u003c), y las claves de mapa salen ordenadas.
	text := string(second)
	if strings.Contains(text, `\u003c`) || strings.Contains(text, `\u003e`) || strings.Contains(text, `\u0026`) {
		t.Fatalf("escape HTML inesperado (debería ser literal): %q", text)
	}
	if !strings.Contains(text, `<tag>&`) {
		t.Fatalf("esperado <tag>& literal: %q", text)
	}
	// Orden alfabético de encoding/json para map[string]any: "a" antes que "rices"/"version"/"z".
	ia := strings.Index(text, `"a":`)
	ir := strings.Index(text, `"rices"`)
	iv := strings.Index(text, `"version"`)
	iz := strings.Index(text, `"z":`)
	if !(ia >= 0 && ir > ia && iv > ir && iz > iv) {
		t.Fatalf("claves no ordenadas alfabéticamente: %q", text)
	}
}
