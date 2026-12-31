package kdeutil

import (
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestRunTimeoutDoesNotWaitForGrandchildrenHoldingPipes(t *testing.T) {
	start := time.Now()
	result := RunTimeout(100*time.Millisecond, "sh", "-c", "sleep 3 & wait")
	elapsed := time.Since(start)
	if result.Err == nil {
		t.Fatal("se esperaba error por timeout")
	}
	if elapsed > 2500*time.Millisecond {
		t.Fatalf("RunTimeout esperó %v a un nieto que heredó stdout", elapsed)
	}
}

func TestAtomicWriteLeavesNoTemporaryFiles(t *testing.T) {
	dir := t.TempDir()
	path := dir + "/estado.json"
	if err := WriteJSON(path, map[string]any{"ok": true}); err != nil {
		t.Fatalf("WriteJSON: %v", err)
	}
	data, err := ReadJSONMap(path)
	if err != nil || data["ok"] != true {
		t.Fatalf("ReadJSONMap = %v, %v", data, err)
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 1 || entries[0].Name() != "estado.json" {
		t.Fatalf("archivos inesperados: %v", entries)
	}
}

func TestEnsureJSONFileCreatesMissingFile(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "sub", "fresh.json")
	created, err := EnsureJSONFile(path, []byte(`{"ok":true}`))
	if err != nil {
		t.Fatalf("EnsureJSONFile: %v", err)
	}
	if !created {
		t.Fatal("created = false, quiero true para un archivo ausente")
	}
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if string(data) != `{"ok":true}` {
		t.Fatalf("contenido = %q, quiero el default intacto", data)
	}
	if info, err := os.Stat(path); err != nil || info.Mode().Perm() != 0o644 {
		t.Fatalf("permisos = %v, %v; quiero 644", info, err)
	}
	entries, err := os.ReadDir(filepath.Dir(path))
	if err != nil {
		t.Fatal(err)
	}
	for _, entry := range entries {
		if entry.Name() != "fresh.json" && entry.Name() != "fresh.json.lock" {
			t.Fatalf("temporal inesperado: %s", entry.Name())
		}
	}
}

func TestEnsureJSONFileDoesNotOverwriteExisting(t *testing.T) {
	dir := t.TempDir()
	valid := filepath.Join(dir, "valid.json")
	if err := os.WriteFile(valid, []byte(`{"previo":1}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if created, err := EnsureJSONFile(valid, []byte(`{"nuevo":2}`)); err != nil || created {
		t.Fatalf("existente válido: created=%v err=%v, quiero false/nil", created, err)
	}
	if data, _ := os.ReadFile(valid); string(data) != `{"previo":1}` {
		t.Fatalf("pisó un válido: %q", data)
	}

	corrupt := filepath.Join(dir, "corrupt.json")
	if err := os.WriteFile(corrupt, []byte(`{corrupto`), 0o644); err != nil {
		t.Fatal(err)
	}
	if created, err := EnsureJSONFile(corrupt, []byte(`{"nuevo":2}`)); err != nil || created {
		t.Fatalf("existente corrupto: created=%v err=%v, quiero false/nil", created, err)
	}
	if data, _ := os.ReadFile(corrupt); string(data) != `{corrupto` {
		t.Fatalf("pisó un corrupto: %q", data)
	}
}

func TestEnsureJSONFileIsIdempotent(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "once.json")
	for call := 0; call < 2; call++ {
		created, err := EnsureJSONFile(path, []byte(`{"ok":true}`))
		if err != nil {
			t.Fatalf("llamada %d: %v", call, err)
		}
		wantCreated := call == 0
		if created != wantCreated {
			t.Fatalf("llamada %d: created=%v, quiero %v", call, created, wantCreated)
		}
	}
}

func TestEnsureJSONFileRejectsInvalidDefault(t *testing.T) {
	dir := t.TempDir()
	for name, bad := range map[string][]byte{
		"roto":         []byte(`{"ok":`),
		"extra":        []byte(`{"ok":true} basura`),
		"dos-valores":  []byte(`{} {}`),
		"vacio":        nil,
		"solo-espacio": []byte("  \n"),
	} {
		path := filepath.Join(dir, name+".json")
		created, err := EnsureJSONFile(path, bad)
		if err == nil {
			t.Fatalf("%s: se esperaba error, created=%v", name, created)
		}
		if !errors.Is(err, ErrInvalidJSON) {
			t.Fatalf("%s: error %v no envuelve ErrInvalidJSON", name, err)
		}
		if _, statErr := os.Stat(path); !errors.Is(statErr, os.ErrNotExist) {
			t.Fatalf("%s: se creó el archivo pese al default inválido", name)
		}
	}
}

func TestWithFileLockCreatesParentAndLockBesideData(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "anidado", "dato.json")
	ran := false
	if err := WithFileLock(path, func() error {
		ran = true
		return os.WriteFile(path, []byte(`{"ok":true}`), 0o644)
	}); err != nil {
		t.Fatalf("WithFileLock: %v", err)
	}
	if !ran {
		t.Fatal("la función bajo lockdown no se ejecutó")
	}
	if _, err := os.Stat(path + ".lock"); err != nil {
		t.Fatalf("falta el .lock junto al dato: %v", err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("falta el dato escrito bajo lock: %v", err)
	}
}
