package main

import (
	"os"
	"path/filepath"
	"reflect"
	"testing"
	"time"
)

// workspacesFlush debe devolver el mismo mapa que el camino histórico
// (busctl para current/desktops + caché para ocupación) cuando el caché
// fresco no trae desktops: es el rescate, no la vía caliente.
//
// workspacesState() ya no fork busctl por señal cuando el caché fresco
// trae desktops: el puente KWin publica current/desktops/perOutput en
// ~/.cache/kabuto/desktops.json y el watcher sirve desde ahí.
func TestWorkspacesStateFromCacheAvoidsBusctl(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CACHE_HOME", dir)
	cacheDir := filepath.Join(dir, "kabuto")
	if err := os.MkdirAll(cacheDir, 0o755); err != nil {
		t.Fatal(err)
	}
	boot := readTestBootID(t)
	raw := []byte(`{"bootId":"` + boot + `","current":"uuid-b",` +
		`"desktops":[{"pos":0,"id":"uuid-a","name":"Uno"},{"pos":1,"id":"uuid-b","name":"Dos"}],` +
		`"occupied":["uuid-b"],"perOutput":{"DP-1":"uuid-b"},` +
		`"focusedScreen":"DP-1","occupiedPerOutput":{"DP-1":["uuid-b"]}}`)
	path := filepath.Join(cacheDir, "desktops.json")
	if err := os.WriteFile(path, raw, 0o644); err != nil {
		t.Fatal(err)
	}
	state := workspacesState()
	if state["current"] != "uuid-b" {
		t.Fatalf("current = %v, quiero uuid-b (del caché)", state["current"])
	}
	desks, ok := state["desktops"].([]any)
	if !ok || len(desks) != 2 {
		t.Fatalf("desktops = %#v, quiero 2 filas del caché", state["desktops"])
	}
	first := desks[0].(map[string]any)
	if first["id"] != "uuid-a" || first["name"] != "Uno" {
		t.Fatalf("primera fila = %#v", first)
	}
	if !reflect.DeepEqual(state["occupied"], []string{"uuid-b"}) {
		t.Fatalf("occupied = %#v", state["occupied"])
	}
	if state["focusedScreen"] != "DP-1" {
		t.Fatalf("focusedScreen = %v", state["focusedScreen"])
	}
	if state["watcherHot"] != true {
		t.Fatalf("watcherHot = %v, quiero true", state["watcherHot"])
	}
	// Sin busctl en PATH el resultado es el mismo: la vía caliente no
	// depende de forkear busctl.
	t.Setenv("PATH", dir)
	again := workspacesState()
	if !reflect.DeepEqual(again["desktops"], state["desktops"]) || again["current"] != state["current"] {
		t.Fatalf("sin busctl cambió el estado: %#v vs %#v", again, state)
	}
}

func TestWorkspacesStateIgnoresStaleCache(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CACHE_HOME", dir)
	cacheDir := filepath.Join(dir, "kabuto")
	if err := os.MkdirAll(cacheDir, 0o755); err != nil {
		t.Fatal(err)
	}
	raw := []byte(`{"bootId":"arranque-anterior","current":"uuid-old",` +
		`"desktops":[{"pos":0,"id":"uuid-old","name":"Viejo"}],` +
		`"occupied":["uuid-old"],"focusedScreen":"DP-1"}`)
	path := filepath.Join(cacheDir, "desktops.json")
	if err := os.WriteFile(path, raw, 0o644); err != nil {
		t.Fatal(err)
	}
	// Sin busctl el rescate no inventa nada: vacío y sin ocupar.
	t.Setenv("PATH", dir)
	state := workspacesState()
	if state["current"] != "" {
		t.Fatalf("current stale = %v, quiero vacío", state["current"])
	}
	if desks, ok := state["desktops"].([]any); !ok || len(desks) != 0 {
		t.Fatalf("desktops stale = %#v, quiero vacío", state["desktops"])
	}
	if occ, ok := state["occupied"].([]any); !ok || len(occ) != 0 {
		// occupied vacío se serializa como []string{} o []any{} según camino;
		// lo importante es que no trae uuid-old.
		if list, isList := state["occupied"].([]string); isList && len(list) != 0 {
			t.Fatalf("occupied stale = %#v", state["occupied"])
		}
	}
}

func readTestBootID(t *testing.T) string {
	t.Helper()
	raw, err := os.ReadFile("/proc/sys/kernel/random/boot_id")
	if err != nil {
		t.Skipf("sin boot_id legible: %v", err)
	}
	return string(bytesTrimSpace(raw))
}

func bytesTrimSpace(raw []byte) []byte {
	start, end := 0, len(raw)
	for start < end && (raw[start] == ' ' || raw[start] == '\t' || raw[start] == '\n' || raw[start] == '\r') {
		start++
	}
	for end > start && (raw[end-1] == ' ' || raw[end-1] == '\t' || raw[end-1] == '\n' || raw[end-1] == '\r') {
		end--
	}
	return raw[start:end]
}

// cacheAdvanced compara sellos mtime+size del caché: el watcher sólo
// emite por la vía del caché cuando el puente avanzó; si no, rescata.
func TestCacheAdvancedStamp(t *testing.T) {
	path := filepath.Join(t.TempDir(), "desktops.json")
	if err := os.WriteFile(path, []byte(`{"a":1}`), 0o644); err != nil {
		t.Fatal(err)
	}
	before := stampOfCache(path)
	if !before.valid {
		t.Fatal("sello sin válido tras escribir")
	}
	if cacheAdvanced(before, before) {
		t.Fatal("mismo sello no debe avanzar")
	}
	// Reescritura con contenido distinto (mtime y/o tamaño cambian).
	time.Sleep(2 * time.Millisecond)
	if err := os.WriteFile(path, []byte(`{"a":2,"b":3}`), 0o644); err != nil {
		t.Fatal(err)
	}
	after := stampOfCache(path)
	if !cacheAdvanced(before, after) {
		t.Fatal("reescritura debe avanzar el sello")
	}
	// Archivo desaparecido: no avanza.
	_ = os.Remove(path)
	if cacheAdvanced(after, stampOfCache(path)) {
		t.Fatal("archivo ausente no debe avanzar")
	}
	// Sin sello previo (caché recién creado): sí avanza.
	if !cacheAdvanced(cacheStamp{}, after) {
		t.Fatal("sin sello previo y con archivo debe avanzar")
	}
}

func TestWaitForCacheAdvanceSeesLateWrite(t *testing.T) {
	path := filepath.Join(t.TempDir(), "desktops.json")
	if err := os.WriteFile(path, []byte(`{"v":1}`), 0o644); err != nil {
		t.Fatal(err)
	}
	before := stampOfCache(path)
	go func() {
		time.Sleep(30 * time.Millisecond)
		// El daemon publica temporal + rename: no expone el truncado
		// intermedio de os.WriteFile como si fuese un frame del puente.
		late := path + ".late"
		if os.WriteFile(late, []byte(`{"v":2}`), 0o644) == nil {
			_ = os.Rename(late, path)
		}
	}()
	if !waitForCacheAdvance(path, before, 500*time.Millisecond) {
		t.Fatal("la escritura tardía del puente debe detectarse")
	}
	unchanged := stampOfCache(path)
	if waitForCacheAdvance(path, unchanged, 30*time.Millisecond) {
		t.Fatalf("sin cambios no debe avanzar: antes=%+v después=%+v",
			unchanged, stampOfCache(path))
	}
}

// Sin esto el pager QML siempre caía a la lista global: perOutputDesktops
// quedaba vacío y cada pantalla resaltaba el escritorio global, no el suyo.
func TestWorkspacesStateDerivesPerOutputDesktops(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CACHE_HOME", dir)
	cacheDir := filepath.Join(dir, "kabuto")
	if err := os.MkdirAll(cacheDir, 0o755); err != nil {
		t.Fatal(err)
	}
	boot := readTestBootID(t)
	raw := []byte(`{"bootId":"` + boot + `","current":"uuid-b",` +
		`"desktops":[{"pos":0,"id":"uuid-a","name":"Uno"},{"pos":1,"id":"uuid-b","name":"Dos"}],` +
		`"occupied":["uuid-a","uuid-b"],` +
		`"perOutput":{"DP-1":"uuid-a","HDMI-A-1":"uuid-b"},` +
		`"focusedScreen":"HDMI-A-1",` +
		`"occupiedPerOutput":{"DP-1":["uuid-a"],"HDMI-A-1":["uuid-b"]}}`)
	path := filepath.Join(cacheDir, "desktops.json")
	if err := os.WriteFile(path, raw, 0o644); err != nil {
		t.Fatal(err)
	}
	state := workspacesState()
	byScreen, ok := state["perOutputDesktops"].(map[string]any)
	if !ok || len(byScreen) != 2 {
		t.Fatalf("perOutputDesktops = %#v, quiero DP-1 y HDMI-A-1", state["perOutputDesktops"])
	}
	assertActive := func(screen string, wantA, wantB bool) {
		t.Helper()
		rows, ok := byScreen[screen].([]any)
		if !ok || len(rows) != 2 {
			t.Fatalf("%s: filas = %#v", screen, byScreen[screen])
		}
		if got := rows[0].(map[string]any)["active"]; got != wantA {
			t.Fatalf("%s fila 0 active = %v, quiero %v", screen, got, wantA)
		}
		if got := rows[1].(map[string]any)["active"]; got != wantB {
			t.Fatalf("%s fila 1 active = %v, quiero %v", screen, got, wantB)
		}
	}
	assertActive("DP-1", true, false)
	assertActive("HDMI-A-1", false, true)
	// La lista global no lleva «active»: el activo lo decide cada pantalla
	// (screenCurrentId en QML), no un flag único global.
	for _, row := range state["desktops"].([]any) {
		if _, has := row.(map[string]any)["active"]; has {
			t.Fatalf("la lista global no debe llevar active: %#v", row)
		}
	}
}

// El tick del watcher reemite sólo cuando el sello del puente avanza; si
// no, un cambio visto sólo por el puente quedaba sin publicar.
func TestTakeCacheAdvanceReemitsOnlyOnAdvance(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CACHE_HOME", dir)
	cacheDir := filepath.Join(dir, "kabuto")
	if err := os.MkdirAll(cacheDir, 0o755); err != nil {
		t.Fatal(err)
	}
	boot := readTestBootID(t)
	path := filepath.Join(cacheDir, "desktops.json")
	raw := []byte(`{"bootId":"` + boot + `","current":"uuid-a",` +
		`"desktops":[{"pos":0,"id":"uuid-a","name":"Uno"}],` +
		`"perOutput":{"DP-1":"uuid-a"}}`)
	if err := os.WriteFile(path, raw, 0o644); err != nil {
		t.Fatal(err)
	}
	last := stampOfCache(path)
	if _, ok := takeCacheAdvance(path, &last); ok {
		t.Fatal("sin cambios no debe reemitir")
	}
	raw2 := []byte(`{"bootId":"` + boot + `","current":"uuid-b",` +
		`"desktops":[{"pos":0,"id":"uuid-a","name":"Uno"},{"pos":1,"id":"uuid-b","name":"Dos"}],` +
		`"perOutput":{"DP-1":"uuid-b"}}`)
	time.Sleep(2 * time.Millisecond)
	if err := os.WriteFile(path, raw2, 0o644); err != nil {
		t.Fatal(err)
	}
	state, ok := takeCacheAdvance(path, &last)
	if !ok {
		t.Fatal("tras escribir el puente debe reemitir")
	}
	if state["current"] != "uuid-b" {
		t.Fatalf("current = %v, quiero uuid-b", state["current"])
	}
}
