package main

import (
	"fmt"
	"os"
	"strings"
	"syscall"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// KRunner de KDE por D-Bus (org.kde.krunner /App). En toggle/display, si
// qdbus6/qdbus no está o falla, se abre el binario krunner en segundo plano.

const (
	krunnerBus       = "org.kde.krunner"
	krunnerObject    = "/App"
	krunnerInterface = "org.kde.krunner.App"
	krunnerUsage     = "uso: kabuto-wm krunner [toggle|display|query <texto>]"
	krunnerTimeout   = 3 * time.Second
)

func krunnerDBusCall(method string, args ...string) bool {
	tool := kdeutil.FindAny("qdbus6", "qdbus")
	if tool == "" {
		return false
	}
	callArgs := append([]string{
		krunnerBus,
		krunnerObject,
		krunnerInterface + "." + method,
	}, args...)
	res := kdeutil.RunTimeout(krunnerTimeout, tool, callArgs...)
	return res.Code == 0
}

func launchKRunnerBinary() int {
	binary := kdeutil.Which("krunner")
	if binary == "" {
		fmt.Fprintln(os.Stderr,
			"krunner: no se pudo abrir KRunner: faltan qdbus6/qdbus y el binario krunner.")
		return 1
	}
	cmd := execCommand(binary)
	cmd.Stdout = nil
	cmd.Stderr = nil
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		fmt.Fprintf(os.Stderr, "krunner: no se pudo lanzar krunner: %v\n", err)
		return 1
	}
	time.Sleep(100 * time.Millisecond)
	_ = cmd.Process.Release()
	return 0
}

func krunnerCommand(args []string) int {
	action := "toggle"
	if len(args) > 0 {
		action = strings.ToLower(strings.TrimSpace(args[0]))
	}
	if action == "-h" || action == "--help" {
		fmt.Println(krunnerUsage)
		return 0
	}
	switch action {
	case "toggle", "display":
		if len(args) > 1 {
			fmt.Fprintln(os.Stderr, krunnerUsage)
			return 2
		}
		method := "toggleDisplay"
		if action == "display" {
			method = "display"
		}
		if krunnerDBusCall(method) {
			return 0
		}
		return launchKRunnerBinary()
	case "query":
		if len(args) != 2 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm krunner query <texto>")
			return 2
		}
		text := strings.TrimSpace(args[1])
		if text == "" {
			fmt.Fprintln(os.Stderr, "krunner: la consulta no puede estar vacía")
			return 2
		}
		if krunnerDBusCall("query", text) {
			return 0
		}
		fmt.Fprintln(os.Stderr,
			"krunner: no se pudo enviar la consulta a KRunner (faltan qdbus6/qdbus o KRunner no responde).")
		return 1
	default:
		fmt.Fprintf(os.Stderr, "krunner: acción desconocida: %s\n%s\n", args[0], krunnerUsage)
		return 2
	}
}
