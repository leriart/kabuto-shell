package main

import (
	"fmt"
	"os"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// Vista general de KDE (Overview): muestra los escritorios y las ventanas,
// igual que el atajo global Super+Tab (acción «Overview» de kwin).
//
// KWin registra la vista general en KGlobalAccel dentro del componente
// «kwin». Se invoca su método invokeShortcut por D-Bus para no depender de
// atajos sintéticos ni de qdbus6: gdbus es el camino principal y qdbus,
// busctl y dbus-send quedan como respaldos.

const (
	overviewBus        = "org.kde.kglobalaccel"
	overviewObjectPath = "/component/kwin"
	overviewInterface  = "org.kde.kglobalaccel.Component"
	overviewAction     = "Overview"
)

func gdbusString(value string) string {
	escaped := strings.ReplaceAll(value, `\`, `\\`)
	escaped = strings.ReplaceAll(escaped, `'`, `\'`)
	return "'" + escaped + "'"
}

func invokeOverview() bool {
	action := overviewAction
	if gdbus := kdeutil.Which("gdbus"); gdbus != "" {
		res := kdeutil.RunTimeout(3*time.Second, gdbus, "call", "--session",
			"--dest", overviewBus,
			"--object-path", overviewObjectPath,
			"--method", overviewInterface+".invokeShortcut",
			gdbusString(action))
		if res.Code == 0 {
			return true
		}
	}
	if qdbus := kdeutil.FindAny("qdbus6", "qdbus"); qdbus != "" {
		res := kdeutil.RunTimeout(3*time.Second, qdbus,
			overviewBus, overviewObjectPath,
			overviewInterface+".invokeShortcut", action)
		if res.Code == 0 {
			return true
		}
	}
	if busctl := kdeutil.Which("busctl"); busctl != "" {
		res := kdeutil.RunTimeout(3*time.Second, busctl, "--user", "call",
			overviewBus, overviewObjectPath, overviewInterface,
			"invokeShortcut", "s", action)
		if res.Code == 0 {
			return true
		}
	}
	if dbusSend := kdeutil.Which("dbus-send"); dbusSend != "" {
		res := kdeutil.RunTimeout(3*time.Second, dbusSend,
			"--session", "--type=method_call", "--dest="+overviewBus,
			overviewObjectPath, overviewInterface+".invokeShortcut",
			"string:"+action)
		if res.Code == 0 {
			return true
		}
	}
	return false
}

func overviewCommand(args []string) int {
	if len(args) != 0 {
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm overview")
		return 2
	}
	if !invokeOverview() {
		fmt.Fprintln(os.Stderr,
			"overview: no se pudo abrir la vista general de KDE (faltan gdbus, qdbus6, busctl o dbus-send)")
		return 1
	}
	return 0
}
