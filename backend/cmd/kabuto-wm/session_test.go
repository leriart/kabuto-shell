package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func isolateSessionTools(t *testing.T, names ...string) string {
	t.Helper()
	dir := t.TempDir()
	home := filepath.Join(dir, "home")
	if err := os.MkdirAll(home, 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)
	t.Setenv("XDG_BIN_HOME", filepath.Join(dir, "xdg-bin"))
	t.Setenv("KABUTO_NO_SYSTEMCTL", "")
	t.Setenv("PATH", filepath.Join(dir, "bin"))
	logPath := filepath.Join(dir, "calls.log")
	t.Setenv("SESSION_TEST_LOG", logPath)
	binDir := filepath.Join(dir, "bin")
	if err := os.MkdirAll(binDir, 0o755); err != nil {
		t.Fatal(err)
	}
	for _, name := range names {
		script := "#!/bin/sh\nprintf '%s %s\\n' \"" + name + "\" \"$*\" >> \"$SESSION_TEST_LOG\"\nexit 0\n"
		if err := os.WriteFile(filepath.Join(binDir, name), []byte(script), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	return logPath
}

func readSessionTestLog(t *testing.T, path string) string {
	t.Helper()
	raw, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return ""
	}
	if err != nil {
		t.Fatal(err)
	}
	return strings.TrimSpace(string(raw))
}

func TestSessionActionsRouteToSystemTools(t *testing.T) {
	cases := []struct {
		name        string
		action      string
		tools       []string
		noSystemctl string
		want        string
	}{
		{
			name:   "lock loginctl",
			action: "lock",
			tools:  []string{"loginctl", "qdbus6", "dbus-send"},
			want:   "loginctl lock-session",
		},
		{
			name:   "lock qdbus6",
			action: "lock",
			tools:  []string{"qdbus6"},
			want:   "qdbus6 org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock",
		},
		{
			name:   "lock dbus-send",
			action: "lock",
			tools:  []string{"dbus-send"},
			want:   "dbus-send --session --print-reply --dest=org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock",
		},
		{
			name:   "suspend systemctl",
			action: "suspend",
			tools:  []string{"systemctl", "loginctl"},
			want:   "systemctl suspend",
		},
		{
			name:        "suspend loginctl sin systemctl",
			action:      "suspend",
			tools:       []string{"systemctl", "loginctl"},
			noSystemctl: "1",
			want:        "loginctl suspend",
		},
		{
			name:   "suspend dbus-send",
			action: "suspend",
			tools:  []string{"dbus-send"},
			want:   "dbus-send --system --print-reply --dest=org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager.Suspend boolean:true",
		},
		{
			name:   "shutdown poweroff",
			action: "shutdown",
			tools:  []string{"systemctl", "loginctl"},
			want:   "systemctl poweroff",
		},
		{
			name:        "shutdown loginctl sin systemctl",
			action:      "shutdown",
			tools:       []string{"systemctl", "loginctl"},
			noSystemctl: "yes",
			want:        "loginctl poweroff",
		},
		{
			name:   "reboot systemctl",
			action: "reboot",
			tools:  []string{"systemctl"},
			want:   "systemctl reboot",
		},
		{
			name:   "reboot dbus-send",
			action: "reboot",
			tools:  []string{"dbus-send"},
			want:   "dbus-send --system --print-reply --dest=org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager.Reboot boolean:true",
		},
		{
			name:   "logout qdbus6",
			action: "logout",
			tools:  []string{"qdbus6"},
			want:   "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout",
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			logPath := isolateSessionTools(t, tc.tools...)
			t.Setenv("KABUTO_NO_SYSTEMCTL", tc.noSystemctl)
			if code := sessionAction([]string{tc.action}); code != 0 {
				t.Fatalf("sessionAction(%q) = %d, want 0", tc.action, code)
			}
			if got := readSessionTestLog(t, logPath); got != tc.want {
				t.Fatalf("llamadas = %q, want %q", got, tc.want)
			}
		})
	}
}

func TestSessionSystemctlEnabledRespectsEnv(t *testing.T) {
	for _, value := range []string{"1", "true", "YES", "on", "si", "sí"} {
		t.Setenv("KABUTO_NO_SYSTEMCTL", value)
		if sessionSystemctlEnabled() {
			t.Fatalf("KABUTO_NO_SYSTEMCTL=%q debería desactivar systemctl", value)
		}
	}
	for _, value := range []string{"", "0", "false", "no"} {
		t.Setenv("KABUTO_NO_SYSTEMCTL", value)
		if !sessionSystemctlEnabled() {
			t.Fatalf("KABUTO_NO_SYSTEMCTL=%q no debería desactivar systemctl", value)
		}
	}
}

func TestSessionActionValidation(t *testing.T) {
	logPath := isolateSessionTools(t, "systemctl")

	if code := sessionAction(nil); code != 2 {
		t.Fatalf("sessionAction(nil) = %d, want 2", code)
	}
	if code := sessionAction([]string{"hibernate"}); code != 2 {
		t.Fatalf("sessionAction(hibernate) = %d, want 2", code)
	}
	if code := sessionAction([]string{"lock", "extra"}); code != 2 {
		t.Fatalf("sessionAction(lock extra) = %d, want 2", code)
	}
	if code := sessionAction([]string{"--help"}); code != 0 {
		t.Fatalf("sessionAction(--help) = %d, want 0", code)
	}
	if got := readSessionTestLog(t, logPath); got != "" {
		t.Fatalf("no se esperaba ejecutar herramientas: %q", got)
	}
}

func TestSessionWithoutToolsFails(t *testing.T) {
	for _, action := range []string{"lock", "logout", "suspend", "shutdown", "reboot"} {
		t.Run(action, func(t *testing.T) {
			logPath := isolateSessionTools(t)
			if code := sessionAction([]string{action}); code != 1 {
				t.Fatalf("sessionAction(%q) = %d, want 1", action, code)
			}
			if got := readSessionTestLog(t, logPath); got != "" {
				t.Fatalf("no se esperaba ejecutar herramientas: %q", got)
			}
		})
	}
}

func TestSessionPropagatesToolExitCode(t *testing.T) {
	dir := t.TempDir()
	home := filepath.Join(dir, "home")
	binDir := filepath.Join(dir, "bin")
	if err := os.MkdirAll(home, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(binDir, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(binDir, "systemctl"), []byte("#!/bin/sh\nexit 7\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("HOME", home)
	t.Setenv("XDG_BIN_HOME", filepath.Join(dir, "xdg-bin"))
	t.Setenv("PATH", binDir)
	t.Setenv("KABUTO_NO_SYSTEMCTL", "")
	if code := sessionAction([]string{"suspend"}); code != 7 {
		t.Fatalf("sessionAction(suspend) = %d, want 7", code)
	}
}
