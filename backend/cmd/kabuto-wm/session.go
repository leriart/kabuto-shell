package main

import (
	"fmt"
	"os"
	"os/exec"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

const sessionUsage = "uso: kabuto-wm session <lock|logout|suspend|shutdown|reboot>"

// sessionSystemctlEnabled respeta KABUTO_NO_SYSTEMCTL=1 igual que el CLI
// kabuto para que las pruebas no invoquen systemctl del anfitrión.
func sessionSystemctlEnabled() bool {
	switch strings.ToLower(strings.TrimSpace(os.Getenv("KABUTO_NO_SYSTEMCTL"))) {
	case "1", "true", "yes", "on", "si", "sí":
		return false
	default:
		return true
	}
}

func sessionSystemctlBin() string {
	if !sessionSystemctlEnabled() {
		return ""
	}
	return kdeutil.Which("systemctl")
}

// runSessionCommand ejecuta una herramienta del sistema heredando la salida
// para conservar su código de salida tal como hacía el CLI kabuto.
func runSessionCommand(command []string) int {
	if len(command) == 0 {
		return 1
	}
	cmd := execCommand(command[0], command[1:]...)
	cmd.Stdin = os.Stdin
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok {
			if code := exitErr.ExitCode(); code > 0 {
				return code
			}
		}
		fmt.Fprintf(os.Stderr, "session: no se pudo ejecutar %s: %v\n", command[0], err)
		return 1
	}
	return 0
}

// sessionAction despacha las acciones del menú de sesión. El QML sólo invoca
// `kabuto-wm session <acción>` y aquí se eligen las herramientas del sistema.
func sessionAction(args []string) int {
	if len(args) != 1 {
		fmt.Fprintln(os.Stderr, sessionUsage)
		return 2
	}
	action := strings.ToLower(strings.TrimSpace(args[0]))
	if action == "-h" || action == "--help" {
		fmt.Println(sessionUsage)
		return 0
	}
	switch action {
	case "lock":
		return sessionLock()
	case "logout":
		return logout()
	case "suspend":
		return sessionSuspend()
	case "shutdown", "poweroff":
		return sessionShutdown()
	case "reboot":
		return sessionReboot()
	default:
		fmt.Fprintf(os.Stderr, "session: acción desconocida: %s\n%s\n", args[0], sessionUsage)
		return 2
	}
}

func sessionLock() int {
	if loginctl := kdeutil.Which("loginctl"); loginctl != "" {
		return runSessionCommand([]string{loginctl, "lock-session"})
	}
	if qdbus6 := kdeutil.Which("qdbus6"); qdbus6 != "" {
		return runSessionCommand([]string{qdbus6, "org.kde.screensaver", "/ScreenSaver", "org.freedesktop.ScreenSaver.Lock"})
	}
	if qdbus := kdeutil.Which("qdbus"); qdbus != "" {
		return runSessionCommand([]string{qdbus, "org.kde.screensaver", "/ScreenSaver", "org.freedesktop.KScreenSaver.Lock"})
	}
	if dbusSend := kdeutil.Which("dbus-send"); dbusSend != "" {
		return runSessionCommand([]string{dbusSend, "--session", "--print-reply", "--dest=org.kde.screensaver", "/ScreenSaver", "org.freedesktop.ScreenSaver.Lock"})
	}
	fmt.Fprintln(os.Stderr, "session: no se pudo bloquear la sesión: faltan loginctl, qdbus6 y dbus-send.")
	return 1
}

func sessionSystemAction(systemdVerb, loginctlVerb, login1Method, failure string) int {
	if systemctl := sessionSystemctlBin(); systemctl != "" {
		return runSessionCommand([]string{systemctl, systemdVerb})
	}
	if loginctl := kdeutil.Which("loginctl"); loginctl != "" {
		return runSessionCommand([]string{loginctl, loginctlVerb})
	}
	if dbusSend := kdeutil.Which("dbus-send"); dbusSend != "" {
		return runSessionCommand([]string{
			dbusSend,
			"--system",
			"--print-reply",
			"--dest=org.freedesktop.login1",
			"/org/freedesktop/login1",
			"org.freedesktop.login1.Manager." + login1Method,
			"boolean:true",
		})
	}
	fmt.Fprintln(os.Stderr, failure)
	return 1
}

func sessionSuspend() int {
	return sessionSystemAction("suspend", "suspend", "Suspend",
		"session: no se pudo suspender: systemctl, loginctl y dbus-send no están disponibles.")
}

func sessionShutdown() int {
	return sessionSystemAction("poweroff", "poweroff", "PowerOff",
		"session: no se pudo apagar: systemctl, loginctl y dbus-send no están disponibles.")
}

func sessionReboot() int {
	return sessionSystemAction("reboot", "reboot", "Reboot",
		"session: no se pudo reiniciar: systemctl, loginctl y dbus-send no están disponibles.")
}
