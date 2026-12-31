package main

import (
	"fmt"
	"os"
	"regexp"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// Actividades de KDE mediante el servicio org.kde.ActivityManager. Se usa
// qdbus6 (o qdbus como respaldo) con argumentos separados: nunca se pasa un
// id por shell y `set` exige un identificador seguro (UUID o alfanumérico
// con guiones).

const (
	activityBus       = "org.kde.ActivityManager"
	activityObject    = "/ActivityManager/Activities"
	activityInterface = "org.kde.ActivityManager.Activities"
	activitiesUsage   = "uso: kabuto-wm activities [status|next|prev|set <id>]"
	activityTimeout   = 3 * time.Second
)

var safeActivityID = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9-]{0,127}$`)

type activityEntry struct {
	ID   string `json:"id"`
	Name string `json:"name"`
}

type activitiesState struct {
	Available   bool            `json:"available"`
	Current     string          `json:"current"`
	CurrentName string          `json:"currentName"`
	Activities  []activityEntry `json:"activities"`
}

func activityTool() string {
	return kdeutil.FindAny("qdbus6", "qdbus")
}

func activityCall(tool, method string, args ...string) kdeutil.Result {
	callArgs := append([]string{
		activityBus,
		activityObject,
		activityInterface + "." + method,
	}, args...)
	return kdeutil.RunTimeout(activityTimeout, tool, callArgs...)
}

func parseActivityIDs(out string) []string {
	ids := []string{}
	seen := map[string]bool{}
	for _, raw := range strings.Split(strings.ReplaceAll(out, "\r\n", "\n"), "\n") {
		line := strings.TrimSpace(raw)
		line = strings.Trim(line, "\"',[]")
		if line == "" || !safeActivityID.MatchString(line) || seen[line] {
			continue
		}
		seen[line] = true
		ids = append(ids, line)
	}
	return ids
}

func parseActivityText(out string) string {
	for _, raw := range strings.Split(strings.ReplaceAll(out, "\r\n", "\n"), "\n") {
		line := strings.TrimSpace(raw)
		if line == "" {
			continue
		}
		if len(line) >= 2 && ((line[0] == '"' && line[len(line)-1] == '"') ||
			(line[0] == '\'' && line[len(line)-1] == '\'')) {
			line = line[1 : len(line)-1]
		}
		return strings.TrimSpace(line)
	}
	return ""
}

func activitiesReadState() activitiesState {
	state := activitiesState{Activities: []activityEntry{}}
	tool := activityTool()
	if tool == "" {
		return state
	}
	state.Available = true
	if res := activityCall(tool, "CurrentActivity"); res.Code == 0 {
		current := parseActivityText(res.Stdout)
		if safeActivityID.MatchString(current) {
			state.Current = current
		}
	}
	if res := activityCall(tool, "ListActivities"); res.Code == 0 {
		for _, id := range parseActivityIDs(res.Stdout) {
			name := ""
			if nameRes := activityCall(tool, "ActivityName", id); nameRes.Code == 0 {
				name = parseActivityText(nameRes.Stdout)
			}
			state.Activities = append(state.Activities, activityEntry{ID: id, Name: name})
			if id == state.Current {
				state.CurrentName = name
			}
		}
	}
	if state.Current != "" && state.CurrentName == "" {
		if res := activityCall(tool, "ActivityName", state.Current); res.Code == 0 {
			state.CurrentName = parseActivityText(res.Stdout)
		}
	}
	return state
}

func activitiesAction(method string, args ...string) int {
	tool := activityTool()
	if tool == "" {
		fmt.Fprintln(os.Stderr,
			"activities: no se pudo contactar con KDE Activities: faltan qdbus6 y qdbus.")
		return 1
	}
	res := activityCall(tool, method, args...)
	if res.Code != 0 {
		message := strings.TrimSpace(res.Stderr)
		if message == "" {
			message = strings.TrimSpace(res.Stdout)
		}
		if message == "" {
			message = "qdbus devolvió un error"
		}
		fmt.Fprintf(os.Stderr, "activities: %s\n", message)
		return 1
	}
	return 0
}

func activitiesCommand(args []string) int {
	if len(args) == 0 || args[0] == "status" {
		if len(args) > 1 {
			fmt.Fprintln(os.Stderr, activitiesUsage)
			return 2
		}
		kdeutil.PrintJSON(activitiesReadState())
		return 0
	}
	action := strings.ToLower(strings.TrimSpace(args[0]))
	if action == "-h" || action == "--help" {
		fmt.Println(activitiesUsage)
		return 0
	}
	switch action {
	case "next":
		if len(args) != 1 {
			fmt.Fprintln(os.Stderr, activitiesUsage)
			return 2
		}
		return activitiesAction("NextActivity")
	case "prev":
		if len(args) != 1 {
			fmt.Fprintln(os.Stderr, activitiesUsage)
			return 2
		}
		return activitiesAction("PreviousActivity")
	case "set":
		if len(args) != 2 {
			fmt.Fprintln(os.Stderr, "uso: kabuto-wm activities set <id>")
			return 2
		}
		id := strings.TrimSpace(args[1])
		if !safeActivityID.MatchString(id) {
			fmt.Fprintln(os.Stderr,
				"activities: identificador inválido (usa un UUID o un id alfanumérico con guiones).")
			return 2
		}
		return activitiesAction("SetCurrentActivity", id)
	default:
		fmt.Fprintf(os.Stderr, "activities: acción desconocida: %s\n%s\n", args[0], activitiesUsage)
		return 2
	}
}
