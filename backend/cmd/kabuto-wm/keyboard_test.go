package main

import (
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func isolateKeyboardTools(t *testing.T, scripts map[string]string) (dir, logPath string) {
	t.Helper()
	dir = t.TempDir()
	home := filepath.Join(dir, "home")
	config := filepath.Join(dir, "config")
	data := filepath.Join(dir, "data")
	binDir := filepath.Join(dir, "bin")
	for _, path := range []string{home, config, data, binDir} {
		if err := os.MkdirAll(path, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	logPath = filepath.Join(dir, "calls.log")
	t.Setenv("HOME", home)
	t.Setenv("XDG_CONFIG_HOME", config)
	t.Setenv("XDG_CACHE_HOME", filepath.Join(dir, "cache"))
	t.Setenv("XDG_DATA_HOME", data)
	t.Setenv("KABUTO_KEYBOARD_BACKEND", "")
	t.Setenv("KABUTO_KEYBOARD_DISABLE", "")
	t.Setenv("KEYBOARD_TEST_LOG", logPath)
	t.Setenv("PATH", binDir)
	for name, body := range scripts {
		path := filepath.Join(binDir, name)
		if err := os.WriteFile(path, []byte(body), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	oldInterval, oldTimeout, oldCommand := keyboardPollInterval, keyboardPollTimeout, keyboardCommandTimeout
	keyboardPollInterval = 5 * time.Millisecond
	keyboardPollTimeout = 200 * time.Millisecond
	keyboardCommandTimeout = 2 * time.Second
	t.Cleanup(func() {
		keyboardPollInterval = oldInterval
		keyboardPollTimeout = oldTimeout
		keyboardCommandTimeout = oldCommand
	})
	return dir, logPath
}

func readKeyboardLog(t *testing.T, path string) string {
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

func captureKeyboardCommand(t *testing.T, args []string) (int, string, string) {
	t.Helper()
	oldOut, oldErr := os.Stdout, os.Stderr
	outR, outW, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	errR, errW, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	os.Stdout, os.Stderr = outW, errW
	code := keyboardCommand(args)
	_ = outW.Close()
	_ = errW.Close()
	os.Stdout, os.Stderr = oldOut, oldErr
	outBytes, _ := io.ReadAll(outR)
	errBytes, _ := io.ReadAll(errR)
	_ = outR.Close()
	_ = errR.Close()
	return code, string(outBytes), string(errBytes)
}

func writeKeyboardTestFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func TestKeyboardParsePropertiesFormats(t *testing.T) {
	samples := map[string]string{
		"gdbus":  `({'active': <true>, 'activeClientSupportsTextInput': <true>, 'available': <true>, 'mode': <uint32 2>, 'visible': <false>},)`,
		"qdbus6": "active: true\nactiveClientSupportsTextInput: true\navailable: true\nmode: 2\nvisible: false\n",
		"busctl": `a{sv} 5 "active" b true "activeClientSupportsTextInput" b true "available" b true "mode" i 2 "visible" b false`,
		"busctl-json": `{"type":"a{sv}","data":[{"active":{"type":"b","data":true},` +
			`"activeClientSupportsTextInput":{"type":"b","data":true},"available":{"type":"b","data":true},` +
			`"mode":{"type":"i","data":2},"visible":{"type":"b","data":false}}]}`,
		"dbus-send": "method return time=1 sender=:1.1 -> destination=:1.2 serial=3 reply_serial=2\n" +
			"   array [\n" +
			"      dict entry(\n         string \"active\"\n         variant             boolean true\n      )\n" +
			"      dict entry(\n         string \"activeClientSupportsTextInput\"\n         variant             boolean true\n      )\n" +
			"      dict entry(\n         string \"available\"\n         variant             boolean true\n      )\n" +
			"      dict entry(\n         string \"mode\"\n         variant             int32 2\n      )\n" +
			"      dict entry(\n         string \"visible\"\n         variant             boolean false\n      )\n" +
			"   ]\n",
	}
	for name, sample := range samples {
		t.Run(name, func(t *testing.T) {
			props, ok := parseKeyboardProperties(sample)
			if !ok {
				t.Fatalf("parseKeyboardProperties(%s) no reconoció propiedades", name)
			}
			if !props.available || !props.active || !props.activeClientSupportsTextInput {
				t.Fatalf("props = %+v, faltan booleanos true", props)
			}
			if props.visible {
				t.Fatalf("props.visible = true, want false")
			}
			if props.mode != 2 {
				t.Fatalf("props.mode = %d, want 2", props.mode)
			}
		})
	}
}

func TestKeyboardStatusParsesPropertiesAndDoesNotWrite(t *testing.T) {
	dir, logPath := isolateKeyboardTools(t, map[string]string{
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *GetAll*)
    printf '%s\n' "({'active': <true>, 'activeClientSupportsTextInput': <true>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    exit 0 ;;
esac
exit 1
`,
		"kwriteconfig6": `#!/bin/sh
printf 'kwriteconfig6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
`,
	})
	kwinrc := filepath.Join(dir, "config", "kwinrc")
	writeKeyboardTestFile(t, kwinrc, "[Wayland]\nInputMethod=/tmp/plasma-keyboard.desktop\n")

	code, stdout, stderr := captureKeyboardCommand(t, []string{"status", "--json"})
	if code != 0 {
		t.Fatalf("status = %d, stderr=%q", code, stderr)
	}
	if stderr != "" {
		t.Fatalf("stderr inesperado en status: %q", stderr)
	}
	var fields map[string]any
	if err := json.Unmarshal([]byte(stdout), &fields); err != nil {
		t.Fatalf("stdout no es JSON: %v (%q)", err, stdout)
	}
	wantKeys := []string{
		"backend", "available", "visible", "active", "mode",
		"activeClientSupportsTextInput", "inputMethod", "reason",
	}
	if len(fields) != len(wantKeys) {
		t.Fatalf("claves JSON = %v, want exactamente %v", fields, wantKeys)
	}
	for _, key := range wantKeys {
		if _, ok := fields[key]; !ok {
			t.Fatalf("falta la clave %q en %v", key, fields)
		}
	}
	if fields["backend"] != "kwin" || fields["available"] != true || fields["active"] != true ||
		fields["visible"] != false || fields["mode"] != float64(1) ||
		fields["activeClientSupportsTextInput"] != true ||
		fields["inputMethod"] != "/tmp/plasma-keyboard.desktop" || fields["reason"] != "" {
		t.Fatalf("estado inesperado: %v", fields)
	}
	if got, _ := os.ReadFile(kwinrc); string(got) != "[Wayland]\nInputMethod=/tmp/plasma-keyboard.desktop\n" {
		t.Fatalf("status modificó kwinrc: %q", string(got))
	}
	log := readKeyboardLog(t, logPath)
	if !strings.Contains(log, "gdbus call --session --dest org.kde.KWin --object-path /VirtualKeyboard --method org.freedesktop.DBus.Properties.GetAll org.kde.kwin.VirtualKeyboard") {
		t.Fatalf("no se consultó GetAll por gdbus: %q", log)
	}
	if strings.Contains(log, "kwriteconfig6") {
		t.Fatalf("status no debe escribir kwinrc: %q", log)
	}
}

func TestKeyboardShowProvisionsPreferredDesktop(t *testing.T) {
	dir, logPath := isolateKeyboardTools(t, map[string]string{
		"kreadconfig6": `#!/bin/sh
printf 'kreadconfig6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
`,
		"kwriteconfig6": `#!/bin/sh
printf 'kwriteconfig6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
: > "$KEYBOARD_TEST_PROVISIONED"
exit 0
`,
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *forceActivate*)
    : > "$KEYBOARD_TEST_FORCE"
    exit 0 ;;
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_FORCE" ]; then
      printf '%s\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    elif [ -f "$KEYBOARD_TEST_PROVISIONED" ]; then
      printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    else
      printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <false>, 'mode': <uint32 1>, 'visible': <false>},)"
    fi
    exit 0 ;;
  *reconfigure*)
    exit 0 ;;
esac
exit 1
`,
	})
	t.Setenv("KEYBOARD_TEST_PROVISIONED", filepath.Join(dir, "provisioned"))
	t.Setenv("KEYBOARD_TEST_FORCE", filepath.Join(dir, "force"))
	apps := filepath.Join(dir, "data", "applications")
	preferred := filepath.Join(apps, "org.kde.plasma.keyboard.desktop")
	writeKeyboardTestFile(t, preferred, "[Desktop Entry]\nName=Plasma Keyboard\nX-KDE-Wayland-VirtualKeyboard=true\n")
	writeKeyboardTestFile(t, filepath.Join(apps, "maliit-keyboard.desktop"),
		"[Desktop Entry]\nName=Maliit\nX-KDE-Wayland-VirtualKeyboard=true\n")
	writeKeyboardTestFile(t, filepath.Join(apps, "otra.desktop"),
		"[Desktop Entry]\nName=Otra\nExec=foo\n")

	code, stdout, stderr := captureKeyboardCommand(t, []string{"show"})
	if code != 0 {
		t.Fatalf("show = %d, stderr=%q", code, stderr)
	}
	var fields map[string]any
	if err := json.Unmarshal([]byte(stdout), &fields); err != nil {
		t.Fatalf("stdout no es JSON: %v (%q)", err, stdout)
	}
	if fields["available"] != true || fields["visible"] != true || fields["active"] != true {
		t.Fatalf("estado tras show inesperado: %v", fields)
	}
	if fields["inputMethod"] != preferred {
		t.Fatalf("inputMethod = %v, want %s", fields["inputMethod"], preferred)
	}
	log := readKeyboardLog(t, logPath)
	wantWrite := "kwriteconfig6 --file kwinrc --group Wayland --key InputMethod " + preferred + " --notify"
	if !strings.Contains(log, wantWrite) {
		t.Fatalf("no se escribió InputMethod con la ruta preferida:\n%s", log)
	}
	if strings.Count(log, "kwriteconfig6") != 1 {
		t.Fatalf("kwriteconfig6 se llamó más de una vez:\n%s", log)
	}
	if !strings.Contains(log, "org.kde.KWin.reconfigure") {
		t.Fatalf("no se avisó a KWin para recargar kwinrc:\n%s", log)
	}
	if !strings.Contains(log, "org.kde.kwin.VirtualKeyboard.forceActivate") {
		t.Fatalf("no se llamó forceActivate:\n%s", log)
	}
}

func TestKeyboardShowDoesNotOverwriteInputMethod(t *testing.T) {
	dir, logPath := isolateKeyboardTools(t, map[string]string{
		"kwriteconfig6": `#!/bin/sh
printf 'kwriteconfig6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
`,
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *forceActivate*)
    : > "$KEYBOARD_TEST_FORCE"
    exit 0 ;;
  *reconfigure*)
    : > "$KEYBOARD_TEST_RECONFIGURED"
    exit 0 ;;
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_FORCE" ]; then
      printf '%s\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    elif [ -f "$KEYBOARD_TEST_RECONFIGURED" ]; then
      printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    else
      printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <false>, 'mode': <uint32 1>, 'visible': <false>},)"
    fi
    exit 0 ;;
esac
exit 1
`,
	})
	t.Setenv("KEYBOARD_TEST_RECONFIGURED", filepath.Join(dir, "reconfigured"))
	t.Setenv("KEYBOARD_TEST_FORCE", filepath.Join(dir, "force"))
	kwinrc := filepath.Join(dir, "config", "kwinrc")
	writeKeyboardTestFile(t, kwinrc, "[Wayland]\nInputMethod=/opt/custom/keyboard.desktop\n")
	// Hay un .desktop preferido disponible, pero no debe usarse ni escribirse.
	preferred := filepath.Join(dir, "data", "applications", "org.kde.plasma.keyboard.desktop")
	writeKeyboardTestFile(t, preferred, "[Desktop Entry]\nX-KDE-Wayland-VirtualKeyboard=true\n")

	state, err := keyboardShow()
	if err != nil {
		t.Fatalf("keyboardShow() error: %v", err)
	}
	if state.InputMethod != "/opt/custom/keyboard.desktop" {
		t.Fatalf("inputMethod = %q, want el existente", state.InputMethod)
	}
	if !state.Available || !state.Visible || !state.Active {
		t.Fatalf("estado inesperado: %+v", state)
	}
	if got, _ := os.ReadFile(kwinrc); string(got) != "[Wayland]\nInputMethod=/opt/custom/keyboard.desktop\n" {
		t.Fatalf("se modificó kwinrc existente: %q", string(got))
	}
	log := readKeyboardLog(t, logPath)
	if strings.Contains(log, "kwriteconfig6") {
		t.Fatalf("no debe sobrescribir InputMethod existente:\n%s", log)
	}
	if !strings.Contains(log, "org.kde.kwin.VirtualKeyboard.forceActivate") {
		t.Fatalf("no se llamó forceActivate:\n%s", log)
	}
}

func TestKeyboardHideSetsActiveFalse(t *testing.T) {
	dir, logPath := isolateKeyboardTools(t, map[string]string{
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *Properties.Set*)
    case "$*" in
      *active*false*) ;;
      *) exit 9 ;;
    esac
    : > "$KEYBOARD_TEST_HIDDEN"
    exit 0 ;;
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_HIDDEN" ]; then
      printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    else
      printf '%s\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    fi
    exit 0 ;;
esac
exit 1
`,
	})
	t.Setenv("KEYBOARD_TEST_HIDDEN", filepath.Join(dir, "hidden"))

	state, err := keyboardHide()
	if err != nil {
		t.Fatalf("keyboardHide() error: %v", err)
	}
	if !state.Available || state.Active || state.Visible {
		t.Fatalf("estado tras hide inesperado: %+v", state)
	}
	log := readKeyboardLog(t, logPath)
	if !strings.Contains(log, "org.freedesktop.DBus.Properties.Set org.kde.kwin.VirtualKeyboard active <false>") {
		t.Fatalf("no se llamó Properties.Set active false:\n%s", log)
	}
}

func TestKeyboardToggleAlternates(t *testing.T) {
	dir, logPath := isolateKeyboardTools(t, map[string]string{
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *forceActivate*)
    : > "$KEYBOARD_TEST_FORCE"
    exit 0 ;;
  *Properties.Set*)
    : > "$KEYBOARD_TEST_HIDDEN"
    exit 0 ;;
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_FORCE" ]; then
      printf '%s\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    elif [ -f "$KEYBOARD_TEST_HIDDEN" ]; then
      printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <false>},)"
    else
      printf '%s\n' "({'active': <true>, 'activeClientSupportsTextInput': <false>, 'available': <true>, 'mode': <uint32 1>, 'visible': <true>},)"
    fi
    exit 0 ;;
esac
exit 1
`,
	})
	t.Setenv("KEYBOARD_TEST_FORCE", filepath.Join(dir, "force"))
	t.Setenv("KEYBOARD_TEST_HIDDEN", filepath.Join(dir, "hidden"))

	hidden, err := keyboardToggle()
	if err != nil {
		t.Fatalf("keyboardToggle() hide error: %v", err)
	}
	if hidden.Active || hidden.Visible {
		t.Fatalf("toggle desde visible debe ocultar: %+v", hidden)
	}
	shown, err := keyboardToggle()
	if err != nil {
		t.Fatalf("keyboardToggle() show error: %v", err)
	}
	if !shown.Active || !shown.Visible {
		t.Fatalf("toggle desde oculto debe mostrar: %+v", shown)
	}
	log := readKeyboardLog(t, logPath)
	if !strings.Contains(log, "Properties.Set") || !strings.Contains(log, "forceActivate") {
		t.Fatalf("toggle no usó ocultar y mostrar:\n%s", log)
	}
}

func TestKeyboardToolFallbacks(t *testing.T) {
	cases := []struct {
		name  string
		tools map[string]string
	}{
		{
			name: "qdbus6",
			tools: map[string]string{
				"qdbus6": `#!/bin/sh
printf 'qdbus6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *GetAll*)
    printf '%s\n' "active: true" "activeClientSupportsTextInput: false" "available: true" "mode: 1" "visible: true"
    exit 0 ;;
  *Properties.Set*) exit 0 ;;
esac
exit 1
`,
			},
		},
		{
			name: "busctl",
			tools: map[string]string{
				"busctl": `#!/bin/sh
printf 'busctl %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *GetAll*)
    printf '%s\n' 'a{sv} 5 "active" b true "activeClientSupportsTextInput" b false "available" b true "mode" i 1 "visible" b true'
    exit 0 ;;
  *set-property*) exit 0 ;;
esac
exit 1
`,
			},
		},
		{
			name: "dbus-send",
			tools: map[string]string{
				"dbus-send": `#!/bin/sh
printf 'dbus-send %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *GetAll*)
    printf '%s\n' 'method return time=1 sender=:1.1 -> destination=:1.2 serial=3 reply_serial=2' '   array [' '      dict entry(' '         string "active"' '         variant             boolean true' '      )' '      dict entry(' '         string "available"' '         variant             boolean true' '      )' '      dict entry(' '         string "mode"' '         variant             int32 1' '      )' '      dict entry(' '         string "visible"' '         variant             boolean true' '      )' '   ]'
    exit 0 ;;
  *Properties.Set*) exit 0 ;;
esac
exit 1
`,
			},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, logPath := isolateKeyboardTools(t, tc.tools)
			state, err := keyboardHide()
			if err != nil {
				t.Fatalf("keyboardHide() con %s error: %v", tc.name, err)
			}
			if !state.Available {
				t.Fatalf("estado inesperado con %s: %+v", tc.name, state)
			}
			log := readKeyboardLog(t, logPath)
			if !strings.Contains(log, tc.name) {
				t.Fatalf("no se usó %s:\n%s", tc.name, log)
			}
			switch tc.name {
			case "qdbus6":
				if !strings.Contains(log, "org.freedesktop.DBus.Properties.Set org.kde.kwin.VirtualKeyboard active false") {
					t.Fatalf("qdbus6 no llamó Properties.Set: %q", log)
				}
			case "busctl":
				if !strings.Contains(log, "set-property org.kde.KWin /VirtualKeyboard org.kde.kwin.VirtualKeyboard active b false") {
					t.Fatalf("busctl no llamó set-property: %q", log)
				}
			case "dbus-send":
				if !strings.Contains(log, "Properties.Set string:org.kde.kwin.VirtualKeyboard string:active variant:boolean:false") {
					t.Fatalf("dbus-send no llamó Properties.Set: %q", log)
				}
			}
		})
	}
}

func TestKeyboardFallsBackWhenGdbusFails(t *testing.T) {
	dir, logPath := isolateKeyboardTools(t, map[string]string{
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 1
`,
		"qdbus6": `#!/bin/sh
printf 'qdbus6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
case "$*" in
  *GetAll*)
    if [ -f "$KEYBOARD_TEST_FORCE" ]; then
      printf '%s\n' "active: true" "activeClientSupportsTextInput: false" "available: true" "mode: 1" "visible: true"
    else
      printf '%s\n' "active: false" "activeClientSupportsTextInput: false" "available: true" "mode: 1" "visible: false"
    fi
    exit 0 ;;
  *forceActivate*)
    : > "$KEYBOARD_TEST_FORCE"
    exit 0 ;;
esac
exit 1
`,
	})
	t.Setenv("KEYBOARD_TEST_FORCE", filepath.Join(dir, "force"))

	state, err := keyboardShow()
	if err != nil {
		t.Fatalf("keyboardShow() fallback error: %v", err)
	}
	if !state.Visible || !state.Active {
		t.Fatalf("show con fallback no activó: %+v", state)
	}
	log := readKeyboardLog(t, logPath)
	if !strings.Contains(log, "gdbus") || !strings.Contains(log, "qdbus6") {
		t.Fatalf("no se intentó gdbus y luego qdbus6:\n%s", log)
	}
	if !strings.Contains(log, "org.kde.kwin.VirtualKeyboard.forceActivate") {
		t.Fatalf("no se llamó forceActivate por qdbus6:\n%s", log)
	}
}

func TestKeyboardCommandValidation(t *testing.T) {
	_, logPath := isolateKeyboardTools(t, map[string]string{
		"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
`,
	})
	for _, args := range [][]string{
		{"mostrar"},
		{"status", "extra"},
		{"--invalido"},
		{"show", "hide"},
	} {
		code, _, _ := captureKeyboardCommand(t, args)
		if code != 2 {
			t.Fatalf("keyboardCommand(%v) = %d, want 2", args, code)
		}
	}
	if log := readKeyboardLog(t, logPath); log != "" {
		t.Fatalf("uso inválido no debe ejecutar herramientas: %q", log)
	}
	if code, _, _ := captureKeyboardCommand(t, []string{"--help"}); code != 0 {
		t.Fatalf("keyboard --help = %d, want 0", code)
	}
}

func TestKeyboardDisabledAndUnavailable(t *testing.T) {
	t.Run("KABUTO_KEYBOARD_DISABLE", func(t *testing.T) {
		_, logPath := isolateKeyboardTools(t, map[string]string{
			"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
`,
		})
		t.Setenv("KABUTO_KEYBOARD_DISABLE", "1")
		code, stdout, stderr := captureKeyboardCommand(t, []string{"status"})
		if code != 0 || stderr != "" {
			t.Fatalf("status desactivado = %d, stderr=%q", code, stderr)
		}
		var fields map[string]any
		if err := json.Unmarshal([]byte(stdout), &fields); err != nil {
			t.Fatalf("JSON inválido: %v (%q)", err, stdout)
		}
		if fields["backend"] != "none" || fields["available"] != false || fields["reason"] == "" {
			t.Fatalf("estado desactivado inesperado: %v", fields)
		}
		code, _, stderr = captureKeyboardCommand(t, []string{"show"})
		if code != 1 || !strings.Contains(stderr, "desactivado") {
			t.Fatalf("show desactivado = %d, stderr=%q", code, stderr)
		}
		if log := readKeyboardLog(t, logPath); log != "" {
			t.Fatalf("no se debía consultar D-Bus al estar desactivado: %q", log)
		}
	})

	t.Run("KABUTO_KEYBOARD_BACKEND=none", func(t *testing.T) {
		_, logPath := isolateKeyboardTools(t, nil)
		t.Setenv("KABUTO_KEYBOARD_BACKEND", "none")
		code, stdout, _ := captureKeyboardCommand(t, []string{"status"})
		if code != 0 {
			t.Fatalf("status backend none = %d, want 0", code)
		}
		var fields map[string]any
		if err := json.Unmarshal([]byte(stdout), &fields); err != nil {
			t.Fatalf("JSON inválido: %v", err)
		}
		if fields["backend"] != "none" || fields["available"] != false || fields["reason"] == "" {
			t.Fatalf("estado backend none inesperado: %v", fields)
		}
		code, _, _ = captureKeyboardCommand(t, []string{"hide"})
		if code != 1 {
			t.Fatalf("hide backend none = %d, want 1", code)
		}
		if log := readKeyboardLog(t, logPath); log != "" {
			t.Fatalf("no se debía ejecutar nada: %q", log)
		}
	})

	t.Run("KWin unavailable", func(t *testing.T) {
		dir, logPath := isolateKeyboardTools(t, map[string]string{
			"gdbus": `#!/bin/sh
printf 'gdbus %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
printf '%s\n' "({'active': <false>, 'activeClientSupportsTextInput': <false>, 'available': <false>, 'mode': <uint32 0>, 'visible': <false>},)"
exit 0
`,
			"kwriteconfig6": `#!/bin/sh
printf 'kwriteconfig6 %s\n' "$*" >> "$KEYBOARD_TEST_LOG"
exit 0
`,
		})
		code, stdout, stderr := captureKeyboardCommand(t, []string{"status"})
		if code != 0 || stderr != "" {
			t.Fatalf("status sin virtualkeyboard = %d, stderr=%q", code, stderr)
		}
		var fields map[string]any
		if err := json.Unmarshal([]byte(stdout), &fields); err != nil {
			t.Fatalf("JSON inválido: %v (%q)", err, stdout)
		}
		if fields["backend"] != "kwin" || fields["available"] != false || fields["reason"] == "" {
			t.Fatalf("estado no disponible inesperado: %v", fields)
		}
		if _, err := os.Stat(filepath.Join(dir, "config", "kwinrc")); !os.IsNotExist(err) {
			t.Fatalf("status no debe crear kwinrc (err=%v)", err)
		}
		code, _, stderr = captureKeyboardCommand(t, []string{"show"})
		if code != 1 || stderr == "" {
			t.Fatalf("show sin virtualkeyboard = %d, stderr=%q", code, stderr)
		}
		code, _, _ = captureKeyboardCommand(t, []string{"toggle"})
		if code != 1 {
			t.Fatalf("toggle sin virtualkeyboard = %d, want 1", code)
		}
		log := readKeyboardLog(t, logPath)
		if strings.Contains(log, "kwriteconfig6") {
			t.Fatalf("no se debe escribir kwinrc si no hay .desktop: %q", log)
		}
	})
}
