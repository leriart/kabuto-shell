package main

import (
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

const fakeOpenAppGio = `#!/bin/sh
printf 'gio %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
if [ -n "${OPENAPP_ENV_LOG:-}" ]; then
  printf 'XAUTHORITY=%s\nDISPLAY=%s\n' "${XAUTHORITY:-}" "${DISPLAY:-}" > "$OPENAPP_ENV_LOG"
fi
exit 0
`

const fakeOpenAppGapplication = `#!/bin/sh
printf 'gapplication %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 0
`

const fakeOpenAppSystemdRun = `#!/bin/sh
printf 'systemd-run %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
shift 3
exec "$@"
`

const fakeOpenAppKstart = `#!/bin/sh
printf 'kstart %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 0
`

func setupOpenAppTools(t *testing.T, tools map[string]string) (string, string, string) {
	t.Helper()
	_, logPath := isolateIntegrationTools(t, tools)
	dir := filepath.Dir(logPath)
	runtimeDir := filepath.Join(dir, "runtime")
	if err := os.MkdirAll(runtimeDir, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("XDG_RUNTIME_DIR", runtimeDir)
	t.Setenv("OPENAPP_ENV_LOG", filepath.Join(dir, "env.log"))
	// Sin XAUTHORITY/DISPLAY heredados del host: cada test decide.
	t.Setenv("XAUTHORITY", "")
	t.Setenv("DISPLAY", "")
	oldProc, oldSocket := openAppProcRoot, openAppX11Socket
	emptyProc := filepath.Join(dir, "proc-empty")
	if err := os.MkdirAll(emptyProc, 0o755); err != nil {
		t.Fatal(err)
	}
	openAppProcRoot = emptyProc
	openAppX11Socket = filepath.Join(dir, "X0")
	t.Cleanup(func() {
		openAppProcRoot = oldProc
		openAppX11Socket = oldSocket
	})
	return dir, logPath, runtimeDir
}

func writeOpenAppDesktop(t *testing.T, dir, name, content string) string {
	t.Helper()
	path := filepath.Join(dir, name)
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
	return path
}

func dataApplicationsDir(t *testing.T) string {
	t.Helper()
	return filepath.Join(os.Getenv("XDG_DATA_HOME"), "applications")
}

func waitForOpenAppLog(t *testing.T, logPath, want string) string {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		log := readIntegrationLog(t, logPath)
		if strings.Contains(log, want) {
			return log
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("no apareció %q en el log:\n%s", want, readIntegrationLog(t, logPath))
	return ""
}

func waitForOpenAppEnv(t *testing.T, path string) map[string]string {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		raw, err := os.ReadFile(path)
		if err == nil && len(strings.TrimSpace(string(raw))) > 0 {
			env := map[string]string{}
			for _, line := range strings.Split(strings.TrimSpace(string(raw)), "\n") {
				if key, value, found := strings.Cut(line, "="); found {
					env[key] = value
				}
			}
			return env
		}
		time.Sleep(20 * time.Millisecond)
	}
	t.Fatalf("no apareció el entorno registrado en %s", path)
	return nil
}

func TestOpenAppNormalUsesGioWithResolvedPath(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	app := writeOpenAppDesktop(t, dataApplicationsDir(t), "nuvio.desktop",
		"[Desktop Entry]\nName=Nuvio\nExec=/opt/nuvio/bin/Nuvio\n")
	code, _, stderr := captureRun(t, "open-app", "nuvio", "--flag")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "gio launch")
	want := "gio launch " + app + " --flag"
	if !strings.Contains(log, want) {
		t.Fatalf("gio no recibió la ruta resuelta:\n%s", log)
	}
}

func TestOpenAppDBusActivatableUsesGapplication(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{
		"gio":          fakeOpenAppGio,
		"gapplication": fakeOpenAppGapplication,
	})
	writeOpenAppDesktop(t, dataApplicationsDir(t), "com.github.tchx84.Flatseal.desktop",
		"[Desktop Entry]\nName=Flatseal\nDBusActivatable=true\n")
	code, _, stderr := captureRun(t, "open-app", "com.github.tchx84.Flatseal.desktop", "extra")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "gapplication launch")
	if !strings.Contains(log, "gapplication launch com.github.tchx84.Flatseal extra") {
		t.Fatalf("gapplication no recibió el id:\n%s", log)
	}
	if strings.Contains(log, "gio launch") {
		t.Fatalf("una app DBusActivatable no debe pasar por gio:\n%s", log)
	}
}

func TestOpenAppWithSystemdSessionUsesScope(t *testing.T) {
	_, logPath, runtimeDir := setupOpenAppTools(t, map[string]string{
		"gio":         fakeOpenAppGio,
		"systemd-run": fakeOpenAppSystemdRun,
	})
	if err := os.MkdirAll(filepath.Join(runtimeDir, "systemd"), 0o755); err != nil {
		t.Fatal(err)
	}
	app := writeOpenAppDesktop(t, dataApplicationsDir(t), "nuvio.desktop",
		"[Desktop Entry]\nName=Nuvio\n")
	code, _, stderr := captureRun(t, "open-app", "nuvio")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "gio launch")
	if !strings.Contains(log, "systemd-run --user --scope --collect") ||
		!strings.Contains(log, "gio launch "+app) {
		t.Fatalf("no se lanzó en scope propio:\n%s", log)
	}
}

func TestOpenAppWithoutSystemdSessionLaunchesDirectly(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{
		"gio":         fakeOpenAppGio,
		"systemd-run": fakeOpenAppSystemdRun,
	})
	app := writeOpenAppDesktop(t, dataApplicationsDir(t), "nuvio.desktop",
		"[Desktop Entry]\nName=Nuvio\n")
	code, _, stderr := captureRun(t, "open-app", "nuvio")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "gio launch")
	if strings.Contains(log, "systemd-run") {
		t.Fatalf("sin sesión systemd no debe usar systemd-run:\n%s", log)
	}
	if !strings.Contains(log, "gio launch "+app) {
		t.Fatalf("gio no recibió la ruta:\n%s", log)
	}
}

func TestOpenAppInvalidEntryExits2WithoutLaunching(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{
		"gio":          fakeOpenAppGio,
		"gapplication": fakeOpenAppGapplication,
		"systemd-run":  fakeOpenAppSystemdRun,
		"kstart":       fakeOpenAppKstart,
	})
	for _, bad := range []string{"../../etc/passwd", "a/b", "con espacio", "a;b", "$HOME"} {
		code, _, stderr := captureRun(t, "open-app", bad)
		if code != 2 {
			t.Fatalf("open-app %q = %d, want 2 (stderr=%q)", bad, code, stderr)
		}
	}
	if log := readIntegrationLog(t, logPath); log != "" {
		t.Fatalf("una entrada inválida no debe ejecutar nada:\n%s", log)
	}
}

func TestOpenAppMissingDesktopExits1(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	code, _, stderr := captureRun(t, "open-app", "no-existe-esta-app")
	if code != 1 {
		t.Fatalf("open-app = %d, want 1 (stderr=%q)", code, stderr)
	}
	if !strings.Contains(stderr, "no se encontró no-existe-esta-app.desktop") {
		t.Fatalf("stderr inesperado: %q", stderr)
	}
	if log := readIntegrationLog(t, logPath); log != "" {
		t.Fatalf("sin .desktop ni kstart no debe ejecutarse nada:\n%s", log)
	}
}

func TestOpenAppMissingDesktopFallsBackToKstart(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{
		"gio":    fakeOpenAppGio,
		"kstart": fakeOpenAppKstart,
	})
	code, _, stderr := captureRun(t, "open-app", "fantasma.desktop", "--arg")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "kstart --application")
	if !strings.Contains(log, "kstart --application fantasma --arg") {
		t.Fatalf("kstart no recibió el id sin extensión:\n%s", log)
	}
	if strings.Contains(log, "gio launch") {
		t.Fatalf("gio no debe recibir una entrada inexistente:\n%s", log)
	}
}

func TestOpenAppDoubleDesktopSuffixAndApplicationPrefix(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	telegram := writeOpenAppDesktop(t, dataApplicationsDir(t), "org.telegram.desktop.desktop",
		"[Desktop Entry]\nName=Telegram\n")
	heroic := writeOpenAppDesktop(t, dataApplicationsDir(t), "heroic.desktop",
		"[Desktop Entry]\nName=Heroic\n")

	code, _, stderr := captureRun(t, "open-app", "org.telegram.desktop")
	if code != 0 {
		t.Fatalf("telegram = %d, stderr=%q", code, stderr)
	}
	code, _, stderr = captureRun(t, "open-app", "application:heroic.desktop")
	if code != 0 {
		t.Fatalf("heroic = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "gio launch")
	if !strings.Contains(log, "gio launch "+telegram) || !strings.Contains(log, "gio launch "+heroic) {
		t.Fatalf("no se resolvieron las dos entradas:\n%s", log)
	}
}

func TestOpenAppFindsFlatpakExports(t *testing.T) {
	_, logPath, _ := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	exports := filepath.Join(os.Getenv("XDG_DATA_HOME"), "flatpak", "exports", "share", "applications")
	app := writeOpenAppDesktop(t, exports, "it.mijorus.gearlever.desktop",
		"[Desktop Entry]\nName=Gear Lever\n")
	code, _, stderr := captureRun(t, "open-app", "it.mijorus.gearlever.desktop")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	log := waitForOpenAppLog(t, logPath, "gio launch")
	if !strings.Contains(log, "gio launch "+app) {
		t.Fatalf("no se encontró la entrada de Flatpak:\n%s", log)
	}
}

func TestOpenAppRepairsXAuthorityFromProc(t *testing.T) {
	dir, logPath, _ := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	writeOpenAppDesktop(t, dataApplicationsDir(t), "nuvio.desktop", "[Desktop Entry]\nName=Nuvio\n")
	// /proc sintético: un proceso ajeno y, después, el Xwayland con su -auth.
	procRoot := filepath.Join(dir, "proc")
	xwaylandDir := filepath.Join(procRoot, "2000")
	if err := os.MkdirAll(xwaylandDir, 0o755); err != nil {
		t.Fatal(err)
	}
	otherDir := filepath.Join(procRoot, "1000")
	if err := os.MkdirAll(otherDir, 0o755); err != nil {
		t.Fatal(err)
	}
	authFile := filepath.Join(dir, "xauth_FAKE")
	if err := os.WriteFile(authFile, []byte("cookie"), 0o600); err != nil {
		t.Fatal(err)
	}
	otherAuth := filepath.Join(dir, "xauth_OTRO")
	if err := os.WriteFile(otherAuth, []byte("otra"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(otherDir, "cmdline"),
		[]byte("otra-app\x00-auth\x00"+otherAuth+"\x00"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(xwaylandDir, "cmdline"),
		[]byte("/usr/bin/Xwayland\x00:0\x00-auth\x00"+authFile+"\x00"), 0o644); err != nil {
		t.Fatal(err)
	}
	openAppProcRoot = procRoot
	t.Setenv("XAUTHORITY", filepath.Join(dir, "xauth_muerta"))
	t.Setenv("DISPLAY", ":99")

	code, _, stderr := captureRun(t, "open-app", "nuvio")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	waitForOpenAppLog(t, logPath, "gio launch")
	env := waitForOpenAppEnv(t, os.Getenv("OPENAPP_ENV_LOG"))
	if env["XAUTHORITY"] != authFile {
		t.Fatalf("XAUTHORITY = %q, want el -auth de Xwayland %q", env["XAUTHORITY"], authFile)
	}
	if env["DISPLAY"] != ":99" {
		t.Fatalf("un DISPLAY presente no debe pisarse: %q", env["DISPLAY"])
	}
}

func TestOpenAppFallsBackToRuntimeXauthAndExportsDisplay(t *testing.T) {
	_, logPath, runtimeDir := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	writeOpenAppDesktop(t, dataApplicationsDir(t), "nuvio.desktop", "[Desktop Entry]\nName=Nuvio\n")
	fakeAuth := filepath.Join(runtimeDir, "xauth_FAKE")
	if err := os.WriteFile(fakeAuth, []byte("cookie"), 0o600); err != nil {
		t.Fatal(err)
	}
	// Socket X0 sintético: debe disparar DISPLAY=:0.
	listener, err := net.Listen("unix", openAppX11Socket)
	if err != nil {
		t.Skipf("no se pudo crear el socket X0 sintético: %v", err)
	}
	defer listener.Close()

	code, _, stderr := captureRun(t, "open-app", "nuvio")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	waitForOpenAppLog(t, logPath, "gio launch")
	env := waitForOpenAppEnv(t, os.Getenv("OPENAPP_ENV_LOG"))
	if env["XAUTHORITY"] != fakeAuth {
		t.Fatalf("sin Xwayland debe usarse el respaldo xauth*: %q", env["XAUTHORITY"])
	}
	if env["DISPLAY"] != ":0" {
		t.Fatalf("con socket X0 debe exportarse DISPLAY=:0: %q", env["DISPLAY"])
	}
}

func TestOpenAppKeepsReadableXAuthority(t *testing.T) {
	dir, logPath, _ := setupOpenAppTools(t, map[string]string{"gio": fakeOpenAppGio})
	writeOpenAppDesktop(t, dataApplicationsDir(t), "nuvio.desktop", "[Desktop Entry]\nName=Nuvio\n")
	held := filepath.Join(dir, "xauth_HELD")
	if err := os.WriteFile(held, []byte("cookie"), 0o600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("XAUTHORITY", held)

	code, _, stderr := captureRun(t, "open-app", "nuvio")
	if code != 0 {
		t.Fatalf("open-app = %d, stderr=%q", code, stderr)
	}
	waitForOpenAppLog(t, logPath, "gio launch")
	env := waitForOpenAppEnv(t, os.Getenv("OPENAPP_ENV_LOG"))
	if env["XAUTHORITY"] != held {
		t.Fatalf("una autoridad legible no debe pisarse: %q", env["XAUTHORITY"])
	}
}
