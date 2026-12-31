package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fakeGdbusCopyScript = `#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$*" in
  *loadScript*)
    for arg in "$@"; do
      case "$arg" in
        *kabuto-window-action-*.js) /bin/cp "$arg" "$FAKE_SCRIPT_COPY" ;;
      esac
    done ;;
esac
exit 0
`

func TestWindowActionSerializesArbitraryAppIDsSafely(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"gdbus": fakeGdbusCopyScript,
	})
	root := filepath.Join(filepath.Dir(logPath), "repo")
	modules := filepath.Join(root, "modules", "bar")
	if err := os.MkdirAll(modules, 0o755); err != nil {
		t.Fatal(err)
	}
	template := "const target = \"__TARGET__\";\nconst activeHint = \"__ACTIVE__\";\nconst mode = \"__MODE__\";\n"
	if err := os.WriteFile(filepath.Join(modules, "KWinWindowAction.js"), []byte(template), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("KABUTO_REPO", root)
	copyPath := filepath.Join(filepath.Dir(logPath), "script.js")
	t.Setenv("FAKE_SCRIPT_COPY", copyPath)

	active := "App Act îva + @ \"especial\""
	candidate := `Steam Grande (x86)|app+@ño|evil"; stop(); //|__MODE__`
	code, _, stderr := captureRun(t, "window-action", active, candidate)
	if code != 0 {
		t.Fatalf("window-action = %d, stderr=%q", code, stderr)
	}
	raw, err := os.ReadFile(copyPath)
	if err != nil {
		t.Fatalf("no se copió el script: %v", err)
	}
	modeLiteral, _ := json.Marshal("activate")
	targetLiteral, _ := json.Marshal(candidate)
	activeLiteral, _ := json.Marshal(active)
	want := "const target = " + string(targetLiteral) + ";\n" +
		"const activeHint = " + string(activeLiteral) + ";\n" +
		"const mode = " + string(modeLiteral) + ";\n"
	if string(raw) != want {
		t.Fatalf("script generado inesperado:\n%s\nquiero:\n%s", raw, want)
	}
}

func TestCloseAppSerializesModeAndErrorsAreVisible(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"gdbus": fakeGdbusCopyScript,
	})
	root := filepath.Join(filepath.Dir(logPath), "repo")
	modules := filepath.Join(root, "modules", "bar")
	if err := os.MkdirAll(modules, 0o755); err != nil {
		t.Fatal(err)
	}
	template := "const target = '__TARGET__';\nconst activeHint = '__ACTIVE__';\nconst mode = '__MODE__';\n"
	if err := os.WriteFile(filepath.Join(modules, "KWinWindowAction.js"), []byte(template), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("KABUTO_REPO", root)
	copyPath := filepath.Join(filepath.Dir(logPath), "close.js")
	t.Setenv("FAKE_SCRIPT_COPY", copyPath)

	code, _, stderr := captureRun(t, "close-app", "app con espacios + @", `comillas "dobles"`)
	if code != 0 {
		t.Fatalf("close-app = %d, stderr=%q", code, stderr)
	}
	raw, err := os.ReadFile(copyPath)
	if err != nil {
		t.Fatalf("no se copió el script: %v", err)
	}
	targetLiteral, _ := json.Marshal(`app con espacios + @|comillas "dobles"`)
	activeLiteral, _ := json.Marshal("")
	modeLiteral, _ := json.Marshal("close")
	want := "const target = " + string(targetLiteral) + ";\n" +
		"const activeHint = " + string(activeLiteral) + ";\n" +
		"const mode = " + string(modeLiteral) + ";\n"
	if string(raw) != want {
		t.Fatalf("script de close-app inesperado:\n%s\nquiero:\n%s", raw, want)
	}

	// Si gdbus falla, el error debe explicarse por stderr.
	_, failLog := isolateIntegrationTools(t, map[string]string{
		"gdbus": "#!/bin/sh\nprintf 'sin bus\\n' >&2\nexit 1\n",
	})
	failRoot := filepath.Join(filepath.Dir(failLog), "repo")
	failModules := filepath.Join(failRoot, "modules", "bar")
	if err := os.MkdirAll(failModules, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(failModules, "KWinWindowAction.js"), []byte(template), 0o644); err != nil {
		t.Fatal(err)
	}
	t.Setenv("KABUTO_REPO", failRoot)
	code, _, stderr = captureRun(t, "window-action", "kitty")
	if code == 0 {
		t.Fatal("debería fallar si gdbus falla")
	}
	if !strings.Contains(stderr, "KWin Scripting") || !strings.Contains(stderr, "sin bus") {
		t.Fatalf("stderr sin diagnóstico claro: %q", stderr)
	}
}
