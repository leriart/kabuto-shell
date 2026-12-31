package main

import (
	"fmt"
	"os"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

const sessionUsage = "uso: kabuto-wm session <lock|logout|suspend|shutdown|reboot>"

// sessionCommandTimeout acota cada herramienta de sesión (systemctl,
// loginctl, qdbus6, dbus-send) igual que el CLI kabuto (5 s) para que un
// bus colgado no deje bloqueada la acción del menú de sesión.
const sessionCommandTimeout = 5 * time.Second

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

// runSessionCommand ejecuta una herramienta del sistema con timeout,
// heredando stdin y reenviando stdout/stderr para conservar su código de
// salida tal como hacía el CLI kabuto.
func runSessionCommand(command []string) int {
	if len(command) == 0 {
		return 1
	}
	res := kdeutil.RunTimeout(sessionCommandTimeout, command[0], command[1:]...)
	if res.Stdout != "" {
		fmt.Fprint(os.Stdout, res.Stdout)
	}
	if res.Stderr != "" {
		fmt.Fprint(os.Stderr, res.Stderr)
	}
	if res.Code == 0 {
		return 0
	}
	if res.Code > 0 {
		return res.Code
	}
	// Sin código (timeout o error al arrancar) la herramienta ya explicó el
	// motivo por stderr; si no escribió nada, se conserva el mensaje previo.
	if res.Err != nil && strings.TrimSpace(res.Stderr) == "" {
		fmt.Fprintf(os.Stderr, "session: no se pudo ejecutar %s: %v\n", command[0], res.Err)
	}
	return 1
}

// kdeSessionCommands devuelve las invocaciones disponibles para llamar a un
// método de la sesión de KDE. Se prueban en orden qdbus6, qdbus y dbus-send
// sobre el bus de sesión, que es donde viven org.kde.Shutdown, PowerDevil y
// el bloqueo de KScreenLocker.
func kdeSessionCommands(service, path, method string) [][]string {
	commands := make([][]string, 0, 3)
	for _, tool := range []string{"qdbus6", "qdbus"} {
		if bin := kdeutil.Which(tool); bin != "" {
			commands = append(commands, []string{bin, service, path, method})
		}
	}
	if bin := kdeutil.Which("dbus-send"); bin != "" {
		commands = append(commands, []string{
			bin, "--session", "--print-reply", "--dest=" + service, path, method,
		})
	}
	return commands
}

// runSessionCandidates ejecuta las herramientas en orden hasta que una
// devuelva 0. Si fallan todas, conserva el último código real para no ocultar
// el error.
func runSessionCandidates(commands [][]string) int {
	code := 1
	for _, command := range commands {
		if code = runSessionCommand(command); code == 0 {
			return 0
		}
	}
	return code
}

// runKdeSessionMethod prueba las herramientas disponibles para un método
// D-Bus de KDE. El booleano indica si existía alguna herramienta que probar.
func runKdeSessionMethod(service, path, method string) (int, bool) {
	commands := kdeSessionCommands(service, path, method)
	if len(commands) == 0 {
		return 1, false
	}
	return runSessionCandidates(commands), true
}

// sessionAction despacha las acciones del menú de sesión. El QML sólo invoca
// `kabuto-wm session <acción>` y aquí se eligen los servicios nativos de KDE
// con respaldo en las herramientas estándar del sistema.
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
		return sessionLogout()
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
	// KScreenLocker es el bloqueo nativo de KDE (mismo servicio que usa
	// Plasma); loginctl queda como respaldo si no hay herramientas D-Bus.
	if code, ok := runKdeSessionMethod("org.kde.screensaver", "/ScreenSaver",
		"org.freedesktop.ScreenSaver.Lock"); ok && code == 0 {
		return 0
	}
	if loginctl := kdeutil.Which("loginctl"); loginctl != "" {
		return runSessionCommand([]string{loginctl, "lock-session"})
	}
	fmt.Fprintln(os.Stderr, "session: no se pudo bloquear la sesión: faltan qdbus6, qdbus, dbus-send y loginctl.")
	return 1
}

// sessionLogout pide a ksmserver el cierre de sesión nativo de Plasma 6.
func sessionLogout() int {
	if code, ok := runKdeSessionMethod("org.kde.Shutdown", "/Shutdown",
		"org.kde.Shutdown.logout"); ok {
		return code
	}
	fmt.Fprintln(os.Stderr, "session: no se pudo cerrar sesión: faltan qdbus6, qdbus y dbus-send.")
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

// sessionKdeShutdown cierra la sesión y apaga/reinicia mediante
// org.kde.Shutdown (ksmserver), que ejecuta la secuencia nativa de Plasma:
// cierre ordenado, fundido y apagado vía logind sin congelar el escritorio.
func sessionKdeShutdown(method string) bool {
	code, ok := runKdeSessionMethod("org.kde.Shutdown", "/Shutdown",
		"org.kde.Shutdown."+method)
	return ok && code == 0
}

func sessionSuspend() int {
	// PowerDevil gestiona la suspensión nativa (incluye el aviso visual y
	// las políticas de sesión); se prueban sus dos interfaces conocidas antes
	// de caer a systemctl/loginctl.
	if code, ok := runKdeSessionMethod(
		"org.kde.Solid.PowerManagement",
		"/org/kde/Solid/PowerManagement/Actions/SuspendSession",
		"org.kde.Solid.PowerManagement.Actions.SuspendSession.suspendToRam",
	); ok && code == 0 {
		return 0
	}
	if code, ok := runKdeSessionMethod(
		"org.freedesktop.PowerManagement",
		"/org/freedesktop/PowerManagement",
		"org.freedesktop.PowerManagement.Suspend",
	); ok && code == 0 {
		return 0
	}
	return sessionSystemAction("suspend", "suspend", "Suspend",
		"session: no se pudo suspender: faltan PowerDevil, systemctl, loginctl y dbus-send.")
}

func sessionShutdown() int {
	if sessionKdeShutdown("logoutAndShutdown") {
		return 0
	}
	return sessionSystemAction("poweroff", "poweroff", "PowerOff",
		"session: no se pudo apagar: faltan org.kde.Shutdown, systemctl, loginctl y dbus-send.")
}

func sessionReboot() int {
	if sessionKdeShutdown("logoutAndReboot") {
		return 0
	}
	return sessionSystemAction("reboot", "reboot", "Reboot",
		"session: no se pudo reiniciar: faltan org.kde.Shutdown, systemctl, loginctl y dbus-send.")
}
