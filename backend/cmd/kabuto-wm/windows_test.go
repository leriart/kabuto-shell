package main

import (
	"os"
	"path/filepath"
	"reflect"
	"testing"
)

// windowsStateFromBytes debe producir exactamente el mismo mapa que el
// camino histórico de doble lectura (signature + ReadJSONMap): watchWindows
// lo alimenta con los bytes de la única lectura por cambio de stamp y el
// protocolo de salida no cambia.
func TestWindowsStateFromBytesMatchesFilePath(t *testing.T) {
	t.Setenv("XDG_CACHE_HOME", t.TempDir())
	dir := filepath.Join(os.Getenv("XDG_CACHE_HOME"), "kabuto")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	cache := filepath.Join(dir, "desktops.json")
	raw := []byte(`{"active":{"class":"firefox","caption":"Mozilla Firefox"},` +
		`"windows":[` +
		`{"class":"firefox","x":10.4,"y":20.6,"width":800,"height":600,"output":"DP-1","uuid":"u1","active":true,"maximized":true,"fullScreen":false,"onAllDesktops":false},` +
		`"kwin",` +
		`{"class":"","appId":"code","x":0,"y":0,"width":10,"height":10,"output":"DP-1"}` +
		`]}`)
	if err := os.WriteFile(cache, raw, 0o644); err != nil {
		t.Fatal(err)
	}

	fromFile := windowsState()
	fromBytes := windowsStateFromBytes(raw, cache)
	if !reflect.DeepEqual(fromFile, fromBytes) {
		t.Fatalf("windowsState() = %#v\nwindowsStateFromBytes() = %#v", fromFile, fromBytes)
	}
	if fromBytes["appId"] != "firefox" || fromBytes["title"] != "Mozilla Firefox" {
		t.Fatalf("appId/title = %q/%q, quiero firefox/Mozilla Firefox", fromBytes["appId"], fromBytes["title"])
	}
	rows, ok := fromBytes["windows"].([]any)
	if !ok || len(rows) != 2 {
		t.Fatalf("windows = %#v, quiero 2 filas con geometría", fromBytes["windows"])
	}
	first := rows[0].(map[string]any)
	if first["x"] != 10 || first["y"] != 21 {
		t.Fatalf("geometría redondeada = %v,%v, quiero 10,21", first["x"], first["y"])
	}
}

// Bytes corruptos o ajenos producen el estado vacío histórico, sin error.
func TestWindowsStateFromBytesRejectsGarbage(t *testing.T) {
	for name, raw := range map[string][]byte{
		"corrupto": []byte(`{roto`),
		"vacio":    nil,
		"array":    []byte(`[]`),
		"nulo":     []byte(`null`),
	} {
		state := windowsStateFromBytes(raw, filepath.Join(t.TempDir(), "nope.json"))
		if state["appId"] != "" || state["title"] != "" {
			t.Fatalf("%s: estado = %#v, quiero vacío", name, state)
		}
		if ids, ok := state["appIds"].([]string); !ok || len(ids) != 0 {
			t.Fatalf("%s: appIds = %#v, quiero []string{}", name, state["appIds"])
		}
		if _, hasWindows := state["windows"]; hasWindows {
			t.Fatalf("%s: no debe publicar clave windows: %#v", name, state)
		}
	}
}

// La firma sigue siendo SHA-256 hex sobre los bytes (mismo criterio de
// comparación que la lectura histórica que hasheaba el fichero).
func TestWindowsCacheSignature(t *testing.T) {
	if got := windowsCacheSignature(nil); got != "" {
		t.Fatalf("firma(nil) = %q, quiero %q", got, "")
	}
	if windowsCacheSignature([]byte("a")) == windowsCacheSignature([]byte("b")) {
		t.Fatal("firmas distintas deben diferir")
	}
	if windowsCacheSignature([]byte("a")) != windowsCacheSignature([]byte("a")) {
		t.Fatal("la firma debe ser estable para los mismos bytes")
	}
}
