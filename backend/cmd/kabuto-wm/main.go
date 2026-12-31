// kabuto-wm — CLI de integración de Kabuto Shell con KDE Plasma 6.
// Todo el estado del escritorio se obtiene de KWin/KScreen/KConfig y de las
// herramientas oficiales de KDE; no hay backend Python ni rama niri.
package main

import (
	"encoding/json"
	"fmt"
	"os"
	"strconv"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

const usage = "uso: kabuto-wm {detect|active-output|primary-output|monitors|" +
	"workspaces|watch-workspaces|windows|watch-windows|watch-resources|disks|cpu-model|" +
	"window-action|close-app|window-control|window-focus|overview|workspace-switch|power-profile|brightness|nightlight|screenshot|" +
	"record|open|open-app|icon-theme|icon-index|app-theme|cursor-theme|keyboard-layout|keyboard|" +
	"window-style|window-behavior|handheld|screen-filter|steamos|activities|krunner|theme|kde-theme-sync|session|logout|status} [args]\n" +
	"     kabuto-wm screen-filter [--set clave=valor... | --off | --apply | --list]\n" +
	"     kabuto-wm session <lock|logout|suspend|shutdown|reboot>\n" +
	"     kabuto-wm steamos [status|game-mode|desktop-mode|toggle]\n" +
	"     kabuto-wm status [--parts brightness,power,nightlight,record,steamos] [--json]\n" +
	"     kabuto-wm activities [status|next|prev|set <id>]\n" +
	"     kabuto-wm krunner [toggle|display|query <texto>]\n" +
	"     kabuto-wm icon-index [--build [--niri] [--themes t1,t2,…]] | --roots [--user-root <ruta>]… [--deep-root <ruta>]… [--app-root <grupo>:<ruta>]…\n"

func main() {
	os.Exit(run(os.Args[1:]))
}

func run(args []string) int {
	if len(args) == 0 {
		fmt.Fprint(os.Stderr, usage)
		return 2
	}
	cmd, rest := args[0], args[1:]
	switch cmd {
	case "detect":
		fmt.Println("kwin")
		return 0
	case "active-output":
		fmt.Println(activeOutput())
		return 0
	case "primary-output":
		fmt.Println(primaryOutput())
		return 0
	case "monitors":
		if len(rest) == 0 {
			kdeutil.PrintJSON(monitorState())
			return 0
		}
		if rest[0] == "--apply" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm monitors --apply <json>")
				return 2
			}
			return monitorApply(rest[1])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm monitors [--apply <json>]")
		return 2
	case "workspaces":
		kdeutil.PrintJSON(workspacesState())
		return 0
	case "watch-workspaces":
		return watchWorkspaces()
	case "windows":
		kdeutil.PrintJSON(windowsState())
		return 0
	case "watch-windows":
		return watchWindows()
	case "watch-resources":
		return watchResources(rest)
	case "disks":
		return disksCommand(rest)
	case "cpu-model":
		return cpuModelCommand(rest)
	case "window-action":
		if len(rest) < 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm window-action <active> [candidatos...]")
			return 2
		}
		return windowAction(rest[0], rest[1:])
	case "close-app":
		if len(rest) < 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm close-app <candidatos...>")
			return 2
		}
		return closeApp(rest)
	case "window-control":
		if len(rest) != 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm window-control <minimize|maximize|close|pin>")
			return 2
		}
		return windowControl(rest[0])
	case "window-focus":
		if len(rest) != 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm window-focus <uuid>")
			return 2
		}
		return windowFocus(rest[0])
	case "overview":
		return overviewCommand(rest)
	case "handheld":
		return handheldCommand(rest)
	case "screen-filter":
		return screenFilterCommand(rest)
	case "steamos":
		return steamosCommand(rest)
	case "activities":
		return activitiesCommand(rest)
	case "krunner":
		return krunnerCommand(rest)
	case "workspace-switch":
		if len(rest) < 1 || len(rest) > 2 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm workspace-switch <indice-1-based> [salida]")
			return 2
		}
		index, err := strconv.Atoi(rest[0])
		if err != nil {
			fmt.Fprintln(os.Stderr, "workspace-switch: índice inválido")
			return 2
		}
		output := ""
		if len(rest) == 2 {
			output = rest[1]
		}
		return workspaceSwitch(index, output)
	case "power-profile":
		if len(rest) == 0 {
			kdeutil.PrintJSON(powerProfileState())
			return 0
		}
		if rest[0] == "--set" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm power-profile --set <perfil>")
				return 2
			}
			return powerProfileApply(rest[1])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm power-profile [--set <perfil>]")
		return 2
	case "brightness":
		if len(rest) == 0 {
			kdeutil.PrintJSON(brightnessState().toMap())
			return 0
		}
		if rest[0] == "--set" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm brightness --set <0-100>")
				return 2
			}
			return brightnessApply(rest[1])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm brightness [--set <0-100>]")
		return 2
	case "nightlight":
		if len(rest) == 0 {
			kdeutil.PrintJSON(nightlightState())
			return 0
		}
		if rest[0] == "--level" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm nightlight [--level soft|medium|strong|--off]")
				return 2
			}
			return nightlightApply(rest[1])
		}
		if rest[0] == "--off" {
			return nightlightOff()
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm nightlight [--level soft|medium|strong|--off]")
		return 2
	case "screenshot":
		if len(rest) > 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm screenshot [full|window|region]")
			return 2
		}
		mode := "full"
		if len(rest) == 1 {
			mode = rest[0]
		}
		return screenshot(mode)
	case "open":
		if len(rest) != 1 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm open <ruta>")
			return 2
		}
		return openPath(rest[0])
	case "open-app":
		return openAppCommand(rest)
	case "record":
		if len(rest) == 0 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm record start|stop|pause|resume|status|settings|set <clave> <valor>")
			return 2
		}
		switch rest[0] {
		case "start":
			return recordStart()
		case "stop":
			return recordStop()
		case "pause":
			return recordPause()
		case "resume":
			return recordResume()
		case "status":
			return recordStatus()
		case "settings":
			return recordSettings()
		case "set":
			if len(rest) < 3 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm record set <clave> <valor>")
				return 2
			}
			return recordSet(rest[1], rest[2])
		default:
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm record start|stop|pause|resume|status|settings|set <clave> <valor>")
			return 2
		}
	case "icon-theme":
		if len(rest) == 0 {
			kdeutil.PrintJSON(iconThemeState())
			return 0
		}
		if rest[0] == "--set" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm icon-theme --set <tema>")
				return 2
			}
			return iconThemeApply(rest[1])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm icon-theme [--set <tema>]")
		return 2
	case "icon-index":
		return iconIndexCommand(rest)
	case "app-theme":
		if len(rest) == 0 {
			kdeutil.PrintJSON(appThemeState())
			return 0
		}
		if rest[0] == "--set" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm app-theme --set <token>")
				return 2
			}
			fmt.Fprintln(os.Stderr, "app-theme: en KDE Plasma la apariencia de las apps la gestiona el escritorio")
			return 1
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm app-theme [--set <token>]")
		return 2
	case "cursor-theme":
		if len(rest) == 0 {
			kdeutil.PrintJSON(cursorThemeState())
			return 0
		}
		if rest[0] == "--set" {
			if len(rest) < 2 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm cursor-theme --set <tema>")
				return 2
			}
			return cursorThemeApply(rest[1])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm cursor-theme [--set <tema>]")
		return 2
	case "keyboard-layout":
		if len(rest) == 0 {
			kdeutil.PrintJSON(keyboardLayoutState())
			return 0
		}
		if rest[0] == "--set" {
			if len(rest) < 2 || len(rest) > 3 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-wm keyboard-layout --set <layout> [variant]")
				return 2
			}
			variant := ""
			if len(rest) == 3 {
				variant = rest[2]
			}
			return keyboardLayoutApply(rest[1], variant)
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm keyboard-layout [--set <layout> [variant]]")
		return 2
	case "keyboard":
		return keyboardCommand(rest)
	case "window-style":
		if len(rest) == 0 {
			kdeutil.PrintJSON(windowStyleState())
			return 0
		}
		if rest[0] == "--set" {
			return windowStyleApply(rest[1:])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm window-style [--set clave=valor...]")
		return 2
	case "window-behavior":
		if len(rest) == 0 {
			kdeutil.PrintJSON(windowBehaviorState())
			return 0
		}
		if rest[0] == "--set" {
			return windowBehaviorApply(rest[1:])
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm window-behavior [--set clave=valor...]")
		return 2
	case "theme":
		if len(rest) == 1 && rest[0] == "status" {
			fmt.Println(themeStatus())
			return 0
		}
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm theme status")
		return 2
	case "kde-theme-sync":
		return kdeThemeSync()
	case "session":
		return sessionAction(rest)
	case "logout":
		return sessionLogout()
	case "status":
		return statusCommand(rest)
	default:
		fmt.Fprintf(os.Stderr, "comando desconocido: %s\n", cmd)
		return 2
	}
}

// compactJSON convierte un mapa ya decodeado a JSON compacto para reutilizar
// campos genéricos en las respuestas.
func compactJSON(value any) string {
	raw, _ := json.Marshal(value)
	return strings.TrimSpace(string(raw))
}
