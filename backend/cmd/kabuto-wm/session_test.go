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

func writeSessionTool(t *testing.T, logPath, name, body string) {
	t.Helper()
	binDir := filepath.Join(filepath.Dir(logPath), "bin")
	if err := os.MkdirAll(binDir, 0o755); err != nil {
		t.Fatal(err)
	}
	script := "#!/bin/sh\nprintf '%s %s\\n' \"" + name + "\" \"$*\" >> \"$SESSION_TEST_LOG\"\n" + body + "\n"
	if err := os.WriteFile(filepath.Join(binDir, name), []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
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
			name:   "lock prioriza kscreenlocker",
			action: "lock",
			tools:  []string{"qdbus6", "qdbus", "dbus-send", "loginctl"},
			want:   "qdbus6 org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock",
		},
		{
			name:   "lock qdbus6",
			action: "lock",
			tools:  []string{"qdbus6"},
			want:   "qdbus6 org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock",
		},
		{
			name:   "lock qdbus",
			action: "lock",
			tools:  []string{"qdbus"},
			want:   "qdbus org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock",
		},
		{
			name:   "lock dbus-send",
			action: "lock",
			tools:  []string{"dbus-send"},
			want:   "dbus-send --session --print-reply --dest=org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock",
		},
		{
			name:   "lock loginctl sin dbus",
			action: "lock",
			tools:  []string{"loginctl"},
			want:   "loginctl lock-session",
		},
		{
			name:   "suspend prioriza powerdevil",
			action: "suspend",
			tools:  []string{"qdbus6", "qdbus", "dbus-send", "systemctl", "loginctl"},
			want: "qdbus6 org.kde.Solid.PowerManagement " +
				"/org/kde/Solid/PowerManagement/Actions/SuspendSession " +
				"org.kde.Solid.PowerManagement.Actions.SuspendSession.suspendToRam",
		},
		{
			name:   "suspend systemctl sin herramientas kde",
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
			name:   "suspend dbus-send nativo",
			action: "suspend",
			tools:  []string{"dbus-send"},
			want: "dbus-send --session --print-reply --dest=org.kde.Solid.PowerManagement " +
				"/org/kde/Solid/PowerManagement/Actions/SuspendSession " +
				"org.kde.Solid.PowerManagement.Actions.SuspendSession.suspendToRam",
		},
		{
			name:   "shutdown prioriza kde shutdown",
			action: "shutdown",
			tools:  []string{"qdbus6", "qdbus", "dbus-send", "systemctl", "loginctl"},
			want:   "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndShutdown",
		},
		{
			name:   "shutdown systemctl sin qdbus",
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
			name:   "reboot prioriza kde shutdown",
			action: "reboot",
			tools:  []string{"qdbus6", "qdbus", "dbus-send", "systemctl", "loginctl"},
			want:   "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndReboot",
		},
		{
			name:   "reboot systemctl sin qdbus",
			action: "reboot",
			tools:  []string{"systemctl"},
			want:   "systemctl reboot",
		},
		{
			name:   "reboot dbus-send nativo",
			action: "reboot",
			tools:  []string{"dbus-send"},
			want:   "dbus-send --session --print-reply --dest=org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndReboot",
		},
		{
			name:   "logout qdbus6",
			action: "logout",
			tools:  []string{"qdbus6"},
			want:   "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout",
		},
		{
			name:   "logout qdbus",
			action: "logout",
			tools:  []string{"qdbus"},
			want:   "qdbus org.kde.Shutdown /Shutdown org.kde.Shutdown.logout",
		},
		{
			name:   "logout dbus-send",
			action: "logout",
			tools:  []string{"dbus-send"},
			want:   "dbus-send --session --print-reply --dest=org.kde.Shutdown /Shutdown org.kde.Shutdown.logout",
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

func TestSessionFallsBackWhenKdeBusFails(t *testing.T) {
	t.Run("shutdown", func(t *testing.T) {
		logPath := isolateSessionTools(t, "systemctl", "loginctl")
		writeSessionTool(t, logPath, "qdbus6", "exit 1")
		if code := sessionAction([]string{"shutdown"}); code != 0 {
			t.Fatalf("sessionAction(shutdown) = %d, want 0", code)
		}
		want := "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndShutdown\n" +
			"systemctl poweroff"
		if got := readSessionTestLog(t, logPath); got != want {
			t.Fatalf("llamadas = %q, want %q", got, want)
		}
	})

	t.Run("reboot", func(t *testing.T) {
		logPath := isolateSessionTools(t, "systemctl", "loginctl")
		writeSessionTool(t, logPath, "qdbus6", "exit 1")
		if code := sessionAction([]string{"reboot"}); code != 0 {
			t.Fatalf("sessionAction(reboot) = %d, want 0", code)
		}
		want := "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logoutAndReboot\n" +
			"systemctl reboot"
		if got := readSessionTestLog(t, logPath); got != want {
			t.Fatalf("llamadas = %q, want %q", got, want)
		}
	})

	t.Run("suspend segundo backend kde", func(t *testing.T) {
		logPath := isolateSessionTools(t, "systemctl")
		writeSessionTool(t, logPath, "qdbus6",
			`case "$*" in *SuspendSession*) exit 1 ;; esac`)
		if code := sessionAction([]string{"suspend"}); code != 0 {
			t.Fatalf("sessionAction(suspend) = %d, want 0", code)
		}
		want := "qdbus6 org.kde.Solid.PowerManagement " +
			"/org/kde/Solid/PowerManagement/Actions/SuspendSession " +
			"org.kde.Solid.PowerManagement.Actions.SuspendSession.suspendToRam\n" +
			"qdbus6 org.freedesktop.PowerManagement " +
			"/org/freedesktop/PowerManagement " +
			"org.freedesktop.PowerManagement.Suspend"
		if got := readSessionTestLog(t, logPath); got != want {
			t.Fatalf("llamadas = %q, want %q", got, want)
		}
	})

	t.Run("suspend dbus-send login1", func(t *testing.T) {
		logPath := isolateSessionTools(t, "dbus-send")
		writeSessionTool(t, logPath, "dbus-send",
			`case "$*" in *--system*) exit 0 ;; esac; exit 1`)
		if code := sessionAction([]string{"suspend"}); code != 0 {
			t.Fatalf("sessionAction(suspend) = %d, want 0", code)
		}
		lines := strings.Split(readSessionTestLog(t, logPath), "\n")
		last := lines[len(lines)-1]
		want := "dbus-send --system --print-reply --dest=org.freedesktop.login1 " +
			"/org/freedesktop/login1 org.freedesktop.login1.Manager.Suspend boolean:true"
		if last != want {
			t.Fatalf("última llamada = %q, want %q", last, want)
		}
	})

	t.Run("lock loginctl", func(t *testing.T) {
		logPath := isolateSessionTools(t, "loginctl")
		writeSessionTool(t, logPath, "qdbus6", "exit 1")
		if code := sessionAction([]string{"lock"}); code != 0 {
			t.Fatalf("sessionAction(lock) = %d, want 0", code)
		}
		want := "qdbus6 org.kde.screensaver /ScreenSaver org.freedesktop.ScreenSaver.Lock\n" +
			"loginctl lock-session"
		if got := readSessionTestLog(t, logPath); got != want {
			t.Fatalf("llamadas = %q, want %q", got, want)
		}
	})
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
