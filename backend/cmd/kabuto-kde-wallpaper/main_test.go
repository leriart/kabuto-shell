package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestNormalizePathValueMakesRelativePathsAbsolute(t *testing.T) {
	dir := t.TempDir()
	previous, err := os.Getwd()
	if err != nil {
		t.Fatal(err)
	}
	if err := os.Chdir(dir); err != nil {
		t.Fatal(err)
	}
	defer func() { _ = os.Chdir(previous) }()

	got := normalizePathValue("fondo.png")
	want := filepath.Join(dir, "fondo.png")
	if got != want {
		t.Fatalf("normalizePathValue relativo = %q, quiero %q", got, want)
	}
	urlPath := filepath.Join(dir, "fondo #1.png")
	got = normalizePathValue("file://" + urlPath)
	if got != urlPath {
		t.Fatalf("normalizePathValue file:// = %q, quiero %q", got, urlPath)
	}
}
