package main

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestUpdateConfigSerializesConcurrentReadModifyWrite(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "calendar.json")
	const workers = 16
	var group sync.WaitGroup
	errs := make(chan error, workers)
	for index := 0; index < workers; index++ {
		group.Add(1)
		go func(index int) {
			defer group.Done()
			_, err := updateConfig(path, func(calendars []Calendar) ([]Calendar, error) {
				if index == workers/2 {
					// Mantener el lock un instante hace visible cualquier
					// lectura fuera de la sección crítica.
					time.Sleep(30 * time.Millisecond)
				}
				calendars = append(calendars, Calendar{
					ID:      fmt.Sprintf("cal-%02d", index),
					Name:    fmt.Sprintf("Calendario %d", index),
					Color:   "#4285F4",
					Enabled: true,
					ICalURL: "https://example.invalid/calendario.ics",
				})
				return calendars, nil
			})
			if err != nil {
				errs <- err
			}
		}(index)
	}
	group.Wait()
	close(errs)
	for err := range errs {
		t.Fatalf("updateConfig concurrente: %v", err)
	}

	calendars := loadConfig(path)
	if len(calendars) != workers {
		t.Fatalf("se perdieron actualizaciones: %d calendarios, quiero %d", len(calendars), workers)
	}
	seen := map[string]bool{}
	for _, calendar := range calendars {
		seen[calendar.ID] = true
	}
	for index := 0; index < workers; index++ {
		id := fmt.Sprintf("cal-%02d", index)
		if !seen[id] {
			t.Fatalf("falta %s tras las escrituras concurrentes", id)
		}
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o600 {
		t.Fatalf("permisos de calendar.json = %o, quiero 600", info.Mode().Perm())
	}
	parentInfo, err := os.Stat(dir)
	if err != nil {
		t.Fatal(err)
	}
	if parentInfo.Mode().Perm() != 0o700 {
		t.Fatalf("permisos del directorio = %o, quiero 700", parentInfo.Mode().Perm())
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	for _, entry := range entries {
		if strings.HasPrefix(entry.Name(), ".") {
			t.Fatalf("quedó un temporal: %s", entry.Name())
		}
	}
}

func TestUpdateConfigErrorDoesNotModifyFile(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "calendar.json")
	if _, err := updateConfig(path, func(calendars []Calendar) ([]Calendar, error) {
		return append(calendars, Calendar{ID: "uno", Name: "Uno", Color: "#4285F4", Enabled: true, ICalURL: "https://example.invalid/a.ics"}), nil
	}); err != nil {
		t.Fatal(err)
	}
	before, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := updateConfig(path, func(calendars []Calendar) ([]Calendar, error) {
		return calendars, calendarError("fallo simulado")
	}); err == nil {
		t.Fatal("se esperaba error")
	}
	after, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if string(after) != string(before) {
		t.Fatalf("el archivo cambió tras un error:\n%s", after)
	}
}

func TestFetchICSRejectsNonCalendarResponse(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html")
		_, _ = w.Write([]byte("<html>inicia sesión</html>"))
	}))
	defer server.Close()
	if _, err := fetchICS(server.URL); err == nil {
		t.Fatal("fetchICS debería rechazar una respuesta HTML")
	}
}

func TestBuildPayloadDoesNotCacheInvalidFetchedContent(t *testing.T) {
	dir := t.TempDir()
	cache := filepath.Join(dir, "cache")
	calendars := []Calendar{{
		ID:      "trabajo",
		Name:    "Trabajo",
		Color:   "#4285F4",
		Enabled: true,
		ICalURL: "https://example.invalid/trabajo.ics",
	}}
	fetcher := func(string) (string, error) {
		return "<html>login</html>", nil
	}
	payload := buildPayload(calendars, civilDate(2026, 11, 1), civilDate(2026, 11, 30), fetcher, 900, cache)
	if payload.OK {
		t.Fatal("un HTML 200 no debería considerarse un calendario válido")
	}
	if len(payload.Errors) != 1 || payload.Errors[0].Message == "" {
		t.Fatalf("errores inesperados: %+v", payload.Errors)
	}
	if _, err := os.Stat(filepath.Join(cache, "trabajo.ics")); !os.IsNotExist(err) {
		t.Fatalf("no se debe cachear una respuesta inválida (stat err=%v)", err)
	}
}

func TestBuildPayloadSortsEventsByRealTime(t *testing.T) {
	calendarA := Calendar{ID: "a", Name: "A", Color: "#4285F4", Enabled: true, ICalURL: "https://example.invalid/a.ics"}
	calendarB := Calendar{ID: "b", Name: "B", Color: "#34A853", Enabled: true, ICalURL: "https://example.invalid/b.ics"}
	icsA := "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:a\r\nSUMMARY:A\r\nDTSTART;TZID=Europe/Athens:20261103T100000\r\nDTEND;TZID=Europe/Athens:20261103T110000\r\nEND:VEVENT\r\nEND:VCALENDAR"
	icsB := "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nUID:b\r\nSUMMARY:B\r\nDTSTART:20261103T083000Z\r\nDTEND:20261103T090000Z\r\nEND:VEVENT\r\nEND:VCALENDAR"
	fetcher := func(rawURL string) (string, error) {
		if strings.HasSuffix(rawURL, "/b.ics") {
			return icsB, nil
		}
		return icsA, nil
	}
	payload := buildPayload([]Calendar{calendarB, calendarA}, civilDate(2026, 11, 3), civilDate(2026, 11, 3), fetcher, 900, t.TempDir())
	events := payload.ByDay["2026-11-03"]
	if len(events) != 2 {
		t.Fatalf("eventos = %+v, quiero 2", events)
	}
	if events[0].Name != "A" || events[1].Name != "B" {
		t.Fatalf("orden = %s, %s; quiero A, B por hora real", events[0].Name, events[1].Name)
	}
	if events[0].Start != "2026-11-03T10:00:00+02:00" || events[1].Start != "2026-11-03T08:30:00+00:00" {
		t.Fatalf("formato de salida alterado: %q, %q", events[0].Start, events[1].Start)
	}
}
