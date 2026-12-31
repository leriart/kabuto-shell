package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"testing"
)

func TestWaveWriterPublishesAtomicallyWithoutTemporaries(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "wave.json")
	writer := newWaveWriter(path)
	samples := make([]float64, wavePoints)
	for index := range samples {
		samples[index] = float64(index) / float64(wavePoints)
	}

	var group sync.WaitGroup
	for index := 0; index < 8; index++ {
		group.Add(1)
		go func() {
			defer group.Done()
			for step := 0; step < 20; step++ {
				writer.publish(samples, false)
			}
		}()
	}
	group.Wait()

	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("leer wave.json: %v", err)
	}
	var payload waveFramePayload
	if err := json.Unmarshal(raw, &payload); err != nil {
		t.Fatalf("wave.json no es JSON válido: %v", err)
	}
	if len(payload.Samples) != wavePoints || payload.Silent {
		t.Fatalf("payload inesperado: %d muestras, silent=%v", len(payload.Samples), payload.Silent)
	}
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o644 {
		t.Fatalf("permisos = %o, quiero 644", info.Mode().Perm())
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 1 || entries[0].Name() != "wave.json" {
		t.Fatalf("quedaron temporales en %s: %v", dir, entries)
	}
}
