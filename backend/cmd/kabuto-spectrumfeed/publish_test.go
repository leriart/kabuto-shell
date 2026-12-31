package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"testing"
	"time"
)

// Los tests de publicación usan reloj y escritor inyectados: nunca tocan
// el host ni relojes reales. El estado (lastPublished*) se resetea entre
// tests con resetWavePublishState.

func installFakeClock(t *testing.T, start time.Time) *time.Time {
	t.Helper()
	now := start
	previous := nowWaves
	publishLock.Lock()
	nowWaves = func() time.Time { return now }
	lastPublishedSpec = nil
	lastPublishedAt = time.Time{}
	lastPublishedOk = false
	publishLock.Unlock()
	t.Cleanup(func() {
		publishLock.Lock()
		nowWaves = previous
		publishLock.Unlock()
	})
	return &now
}

func installCountingWriter(t *testing.T) *int {
	t.Helper()
	writes := 0
	publishLock.Lock()
	previous := writeWavesFile
	writeWavesFile = func(string, wavePayload) error {
		writes++
		return nil
	}
	publishLock.Unlock()
	t.Cleanup(func() {
		publishLock.Lock()
		writeWavesFile = previous
		publishLock.Unlock()
	})
	return &writes
}

func TestPublishFirstPublicationIsMandatoryAndIdenticalFramesAreSkipped(t *testing.T) {
	now := installFakeClock(t, time.Unix(1_700_000_000, 0))
	writes := installCountingWriter(t)
	path := filepath.Join(t.TempDir(), "waves.json")
	frame := []int{0, 10, 20, 255}

	publish(path, frame)
	*now = now.Add(30 * time.Millisecond)
	publish(path, frame)
	publish(path, frame)
	if *writes != 1 {
		t.Fatalf("frames idénticos en <1 s: writes = %d, quiero 1", *writes)
	}

	// Un frame distinto sí se publica aunque llegue enseguida.
	publish(path, []int{0, 10, 21, 255})
	if *writes != 2 {
		t.Fatalf("frame distinto: writes = %d, quiero 2", *writes)
	}
	// La copia defensiva: mutar el slice del llamador no debe afectar a lo
	// ya publicado (el dedupe compara contra la copia, no contra el buffer).
	frame[1] = 99
	publish(path, []int{0, 10, 21, 255})
	if *writes != 2 {
		t.Fatalf("frame repetido tras mutar el original: writes = %d, quiero 2", *writes)
	}
	// Y mutar el frame distinto original tampoco rompe el dedupe.
	other := []int{1, 2, 3}
	publish(path, other)
	other[0] = 77
	publish(path, []int{1, 2, 3})
	if *writes != 3 {
		t.Fatalf("frame repetido tras mutar su origen: writes = %d, quiero 3", *writes)
	}
}

func TestPublishHeartbeatRepublishesIdenticalFrameAtMostOncePerSecond(t *testing.T) {
	start := time.Unix(1_700_000_000, 0)
	now := installFakeClock(t, start)
	writes := installCountingWriter(t)
	path := filepath.Join(t.TempDir(), "waves.json")
	frame := make([]int, bars) // silencio: todo a cero

	publish(path, frame)
	*now = start.Add(500 * time.Millisecond)
	publish(path, frame)
	if *writes != 1 {
		t.Fatalf("a los 500 ms: writes = %d, quiero 1 (aún sin heartbeat)", *writes)
	}
	*now = start.Add(time.Second)
	publish(path, frame)
	if *writes != 2 {
		t.Fatalf("a los 1 s: writes = %d, quiero 2 (heartbeat plano)", *writes)
	}
	*now = start.Add(1500 * time.Millisecond)
	publish(path, frame)
	if *writes != 2 {
		t.Fatalf("a los 1.5 s: writes = %d, quiero 2", *writes)
	}
	*now = start.Add(2 * time.Second)
	publish(path, frame)
	if *writes != 3 {
		t.Fatalf("a los 2 s: writes = %d, quiero 3 (segundo heartbeat)", *writes)
	}
}

func TestPublishResetForcesRepublication(t *testing.T) {
	installFakeClock(t, time.Unix(1_700_000_000, 0))
	writes := installCountingWriter(t)
	path := filepath.Join(t.TempDir(), "waves.json")
	frame := []int{5, 6, 7}

	publish(path, frame)
	publish(path, frame)
	resetWavePublishState()
	// resetWavePublishState restaura reloj y escritor reales: hay que
	// reinstalar los falsos, conservando el primer escritor ya olvidado.
	writes2 := installCountingWriter(t)
	publish(path, frame)
	if *writes+*writes2 != 2 {
		t.Fatalf("tras reset: writes = %d+%d, quiero 2 (1 antes + 1 forzado)", *writes, *writes2)
	}
}

func TestPublishDifferentLengthsAreNotIdentical(t *testing.T) {
	installFakeClock(t, time.Unix(1_700_000_000, 0))
	writes := installCountingWriter(t)
	path := filepath.Join(t.TempDir(), "waves.json")

	publish(path, []int{1, 2, 3})
	publish(path, []int{1, 2, 3, 4})
	publish(path, []int{1, 2})
	publish(path, []int{1, 2})
	if *writes != 3 {
		t.Fatalf("longitudes distintas: writes = %d, quiero 3", *writes)
	}
}

func TestPublishIsThreadSafeUnderPublishLock(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "waves.json")
	resetWavePublishState()

	frames := [][]int{
		{0, 0, 0},
		{10, 20, 30},
		{255, 128, 64},
	}
	var group sync.WaitGroup
	for worker := 0; worker < 8; worker++ {
		group.Add(1)
		go func(worker int) {
			defer group.Done()
			for step := 0; step < 50; step++ {
				publish(path, frames[(worker+step)%len(frames)])
			}
		}(worker)
	}
	group.Wait()

	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("leer waves.json: %v", err)
	}
	var payload wavePayload
	if err := json.Unmarshal(raw, &payload); err != nil {
		t.Fatalf("waves.json no es JSON válido: %v", err)
	}
	matched := false
	for _, frame := range frames {
		if sameInts(payload.Spec, frame) {
			matched = true
		}
	}
	if !matched {
		t.Fatalf("spec = %v, quiero uno de %v", payload.Spec, frames)
	}
	if payload.Ts <= 0 {
		t.Fatalf("ts = %v, quiero > 0", payload.Ts)
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 1 || entries[0].Name() != "waves.json" {
		t.Fatalf("quedaron temporales en %s: %v", dir, entries)
	}
}
