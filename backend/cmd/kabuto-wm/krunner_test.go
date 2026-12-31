package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fakeKRunnerQDBus = `#!/bin/sh
for a in "$@"; do
  printf '%s\n' "$a" >> "$FAKE_INTEGRATION_LOG"
done
case "$FAKE_QDBUS_EXIT" in
  ""|0) exit 0 ;;
  *) exit "$FAKE_QDBUS_EXIT" ;;
esac
`

const fakeKRunnerBinary = `#!/bin/sh
printf 'krunner-binary\n' >> "$FAKE_INTEGRATION_LOG"
exit 0
`

func TestKRunnerUsesQDBusForToggleDisplayAndQuery(t *testing.T) {
	cases := []struct {
		name string
		args []string
		want []string
	}{
		{
			name: "toggle por defecto",
			args: []string{"krunner"},
			want: []string{"org.kde.krunner", "/App", "org.kde.krunner.App.toggleDisplay"},
		},
		{
			name: "toggle explícito",
			args: []string{"krunner", "toggle"},
			want: []string{"org.kde.krunner", "/App", "org.kde.krunner.App.toggleDisplay"},
		},
		{
			name: "display",
			args: []string{"krunner", "display"},
			want: []string{"org.kde.krunner", "/App", "org.kde.krunner.App.display"},
		},
		{
			name: "query",
			args: []string{"krunner", "query", "hola mundo"},
			want: []string{"org.kde.krunner", "/App", "org.kde.krunner.App.query", "hola mundo"},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, logPath := isolateIntegrationTools(t, map[string]string{
				"qdbus6": fakeKRunnerQDBus,
			})
			code, _, stderr := captureRun(t, tc.args...)
			if code != 0 {
				t.Fatalf("%v = %d, stderr=%q", tc.args, code, stderr)
			}
			raw, err := os.ReadFile(logPath)
			if err != nil {
				t.Fatal(err)
			}
			lines := strings.Split(strings.TrimSpace(string(raw)), "\n")
			if len(lines) != len(tc.want) {
				t.Fatalf("argumentos = %v, want %v", lines, tc.want)
			}
			for i, want := range tc.want {
				if lines[i] != want {
					t.Fatalf("arg %d = %q, want %q", i, lines[i], want)
				}
			}
		})
	}
}

func TestKRunnerFallsBackToTheBackgroundBinaryForToggleAndDisplay(t *testing.T) {
	for _, action := range []string{"toggle", "display"} {
		t.Run(action, func(t *testing.T) {
			_, logPath := isolateIntegrationTools(t, map[string]string{
				"qdbus6":  fakeKRunnerQDBus,
				"krunner": fakeKRunnerBinary,
			})
			t.Setenv("FAKE_QDBUS_EXIT", "1")
			code, _, stderr := captureRun(t, "krunner", action)
			if code != 0 {
				t.Fatalf("krunner %s = %d, stderr=%q", action, code, stderr)
			}
			log := readIntegrationLog(t, logPath)
			if !strings.Contains(log, "krunner-binary") {
				t.Fatalf("no se lanzó el binario krunner:\n%s", log)
			}
		})
	}

	_, logPath := isolateIntegrationTools(t, map[string]string{
		"krunner": fakeKRunnerBinary,
	})
	code, _, stderr := captureRun(t, "krunner", "toggle")
	if code != 0 {
		t.Fatalf("fallback sin qdbus = %d, stderr=%q", code, stderr)
	}
	if log := readIntegrationLog(t, logPath); !strings.Contains(log, "krunner-binary") {
		t.Fatalf("no se lanzó krunner sin qdbus: %q", log)
	}
}

func TestKRunnerValidationAndErrors(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"qdbus6": fakeKRunnerQDBus,
	})
	for _, args := range [][]string{
		{"krunner", "query"},
		{"krunner", "query", "   "},
		{"krunner", "toggle", "extra"},
		{"krunner", "display", "extra"},
		{"krunner", "inventado"},
	} {
		if code, _, _ := captureRun(t, args...); code != 2 {
			t.Fatalf("%v = %d, want 2", args, code)
		}
	}
	if log := readIntegrationLog(t, logPath); log != "" {
		t.Fatalf("argumentos inválidos llamaron a qdbus:\n%s", log)
	}

	t.Setenv("FAKE_QDBUS_EXIT", "1")
	code, _, stderr := captureRun(t, "krunner", "query", "texto")
	if code != 1 || !strings.Contains(stderr, "KRunner") {
		t.Fatalf("query con qdbus fallando = %d, stderr=%q", code, stderr)
	}
	if log := readIntegrationLog(t, logPath); strings.Contains(log, "krunner-binary") {
		t.Fatalf("query no debe usar el binario krunner:\n%s", log)
	}

	isolateIntegrationTools(t, nil)
	code, _, stderr = captureRun(t, "krunner", "toggle")
	if code != 1 || !strings.Contains(stderr, "KRunner") {
		t.Fatalf("toggle sin herramientas = %d, stderr=%q", code, stderr)
	}
	if _, err := os.Stat(filepath.Join(t.TempDir(), "nada")); !os.IsNotExist(err) {
		t.Fatalf("archivo inesperado: %v", err)
	}
}
