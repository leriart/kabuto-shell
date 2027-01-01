package main

import (
	"encoding/json"
	"os"
	"os/signal"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"

	"kabuto/backend/internal/kdeutil"
)

const busKWin = "org.kde.KWin"

func activeOutput() string {
	busctl := kdeutil.Which("busctl")
	if busctl == "" {
		return ""
	}
	res := kdeutil.Run(busctl, "--user", "call", busKWin, "/KWin", busKWin, "activeOutputName")
	if res.Code != 0 {
		return ""
	}
	if strings.Contains(res.Stdout, `"`) {
		parts := strings.SplitN(res.Stdout, `"`, 3)
		if len(parts) >= 2 {
			return parts[1]
		}
	}
	return ""
}

func primaryOutput() string {
	kscreen := kdeutil.Which("kscreen-doctor")
	if kscreen == "" {
		return activeOutput()
	}
	res := kdeutil.Run(kscreen, "--json", "-o")
	raw := res.Stdout
	start := strings.Index(raw, "{")
	end := strings.LastIndex(raw, "}")
	if start < 0 || end <= start {
		return activeOutput()
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(raw[start:end+1]), &doc); err != nil {
		return activeOutput()
	}
	outs, ok := doc["outputs"].([]any)
	if !ok {
		return activeOutput()
	}
	bestName := ""
	bestPriority := 0.0
	for _, item := range outs {
		out, ok := item.(map[string]any)
		if !ok {
			continue
		}
		name, _ := out["name"].(string)
		if name == "" {
			continue
		}
		if enabled, ok := out["enabled"].(bool); ok && !enabled {
			continue
		}
		if connected, ok := out["connected"].(bool); ok && !connected {
			continue
		}
		priority, ok := out["priority"].(float64)
		if !ok || priority <= 0 {
			continue
		}
		if bestName == "" || priority < bestPriority {
			bestName = name
			bestPriority = priority
		}
	}
	if bestName != "" {
		return bestName
	}
	return activeOutput()
}

func windowsCachePath() string {
	return filepath.Join(kdeutil.CacheHome(), "kabuto", "desktops.json")
}

func windowsCacheIsCurrent(path string, data map[string]any) bool {
	bootID := kdeutil.ReadBootID()
	cached, _ := data["bootId"].(string)
	if bootID != "" && cached != "" && cached != bootID {
		return false
	}
	// El puente publica updatedAt en cada latido. Si el puente o el daemon
	// murieron hace rato, el estado de ventanas queda caducado y no debe
	// seguir pintando apps cerradas ni ocultando la shell con geometría vieja.
	if updated, ok := data["updatedAt"].(float64); ok && updated > 0 {
		const maxAge = 90 * time.Second
		if time.Since(time.UnixMilli(int64(updated))) > maxAge {
			return false
		}
	}
	started := kdeutil.BootTime()
	if started <= 0 {
		return true
	}
	info, err := os.Stat(path)
	if err != nil {
		return false
	}
	return float64(info.ModTime().UnixNano())/1e9 >= started
}

func workspacesState() map[string]any {
	state := emptyWorkspacesState()
	data := readCurrentCache(windowsCachePath())
	// El puente KWin (kabutodesktops) ya empuja current/desktops/perOutput/
	// occupied al caché en cada cambio. Cuando el caché fresco trae esa
	// lista, el estado entero sale de ahí sin forkear busctl: dos busctl
	// por señal eran el coste caliente redundante.
	mergeCacheFields(state, data)
	if list, ok := data["desktops"].([]any); ok && len(list) > 0 {
		applyCacheDesktops(state, data)
		return state
	}
	state = queryLiveDesktops(state)
	mergeCacheFields(state, data)
	return state
}

func emptyWorkspacesState() map[string]any {
	return map[string]any{
		"current":           "",
		"desktops":          []any{},
		"occupied":          []any{},
		"perOutput":         map[string]any{},
		"focusedScreen":     "",
		"occupiedPerOutput": map[string]any{},
		"perOutputDesktops": map[string]any{},
		"watcherHot":        true,
	}
}

// readCurrentCache lee el caché del puente una sola vez y lo descarta si
// pertenece a otro arranque: un desktops.json viejo no debe pintar
// escritorios de sesiones anteriores.
func readCurrentCache(path string) map[string]any {
	cache, err := kdeutil.ReadJSONMap(path)
	if err != nil || !windowsCacheIsCurrent(path, cache) {
		return nil
	}
	return cache
}

func mergeCacheFields(state, cache map[string]any) {
	if cache == nil {
		return
	}
	if occupied, ok := cache["occupied"].([]any); ok {
		list := make([]string, 0, len(occupied))
		for _, item := range occupied {
			if s, ok := item.(string); ok {
				list = append(list, s)
			}
		}
		state["occupied"] = list
	}
	if perOutput, ok := cache["perOutput"].(map[string]any); ok {
		out := map[string]any{}
		for k, v := range perOutput {
			if s, ok := v.(string); ok {
				out[k] = s
			}
		}
		state["perOutput"] = out
	}
	if focused, ok := cache["focusedScreen"].(string); ok {
		state["focusedScreen"] = focused
	}
	if occPerOutput, ok := cache["occupiedPerOutput"].(map[string]any); ok {
		out := map[string]any{}
		for k, v := range occPerOutput {
			if arr, ok := v.([]any); ok {
				list := make([]string, 0, len(arr))
				for _, item := range arr {
					if s, ok := item.(string); ok {
						list = append(list, s)
					}
				}
				out[k] = list
			}
		}
		state["occupiedPerOutput"] = out
	}
}

// copyDesktopRows normaliza las filas {pos,id,name} del caché o de una
// lista por salida. Las filas sin id se descartan y el orden es por pos.
func copyDesktopRows(rows []any) []any {
	list := make([]any, 0, len(rows))
	for _, row := range rows {
		entry, ok := row.(map[string]any)
		if !ok {
			continue
		}
		id, _ := entry["id"].(string)
		if id == "" {
			continue
		}
		name, _ := entry["name"].(string)
		pos := 0
		switch typed := entry["pos"].(type) {
		case float64:
			pos = int(typed)
		case json.Number:
			if n, err := typed.Int64(); err == nil {
				pos = int(n)
			}
		}
		if name == "" {
			name = "Escritorio " + strconv.Itoa(pos+1)
		}
		list = append(list, map[string]any{"pos": pos, "id": id, "name": name})
	}
	sort.SliceStable(list, func(i, j int) bool {
		left := list[i].(map[string]any)["pos"].(int)
		right := list[j].(map[string]any)["pos"].(int)
		return left < right
	})
	return list
}

// applyCacheDesktops copia current/desktops desde el caché del puente y
// deriva perOutputDesktops: una copia de la lista global por salida, con
// «active» marcado sólo en el escritorio actual de esa salida. Sin esto
// el pager QML siempre caía a la lista global y no podía resaltar por
// pantalla cuando cada salida está en un escritorio distinto.
func applyCacheDesktops(state, cache map[string]any) {
	if current, ok := cache["current"].(string); ok && current != "" {
		state["current"] = current
	}
	rows, ok := cache["desktops"].([]any)
	if !ok {
		return
	}
	list := copyDesktopRows(rows)
	state["desktops"] = list

	perOutput := map[string]any{}
	if raw, ok := cache["perOutput"].(map[string]any); ok {
		for screen, value := range raw {
			if currentID, ok := value.(string); ok && screen != "" && currentID != "" {
				perOutput[screen] = currentID
			}
		}
	}
	if len(perOutput) == 0 {
		return
	}
	byScreen := make(map[string]any, len(perOutput))
	for screen, value := range perOutput {
		currentID := value.(string)
		screenList := make([]any, 0, len(list))
		for _, row := range list {
			entry := row.(map[string]any)
			screenList = append(screenList, map[string]any{
				"pos":    entry["pos"],
				"id":     entry["id"],
				"name":   entry["name"],
				"active": entry["id"] == currentID,
			})
		}
		byScreen[screen] = screenList
	}
	state["perOutputDesktops"] = byScreen
}

// queryLiveDesktops es el rescate por busctl: sólo se invoca cuando el
// caché fresco no trae la lista de escritorios (puente caído o esquema
// antiguo). Son los mismos dos Get históricos de VDM.
func queryLiveDesktops(state map[string]any) map[string]any {
	busctl := kdeutil.Which("busctl")
	if busctl == "" {
		return state
	}
	desks := kdeutil.Run(busctl, "--user", "--json=short", "call", busKWin,
		"/VirtualDesktopManager", "org.freedesktop.DBus.Properties", "Get", "ss",
		"org.kde.KWin.VirtualDesktopManager", "desktops")
	current := kdeutil.Run(busctl, "--user", "--json=short", "call", busKWin,
		"/VirtualDesktopManager", "org.freedesktop.DBus.Properties", "Get", "ss",
		"org.kde.KWin.VirtualDesktopManager", "current")
	type envelope struct {
		Data []struct {
			Data json.RawMessage `json:"data"`
		} `json:"data"`
	}
	var deskDoc envelope
	if json.Unmarshal([]byte(desks.Stdout), &deskDoc) == nil && len(deskDoc.Data) > 0 {
		var rows []any
		if json.Unmarshal(deskDoc.Data[0].Data, &rows) == nil {
			list := make([]any, 0, len(rows))
			for _, row := range rows {
				entry, ok := row.([]any)
				if !ok || len(entry) < 3 {
					continue
				}
				pos := 0
				if f, ok := entry[0].(float64); ok {
					pos = int(f)
				}
				list = append(list, map[string]any{
					"pos":  pos,
					"id":   stringify(entry[1]),
					"name": stringify(entry[2]),
				})
			}
			state["desktops"] = list
		}
	}
	var curDoc envelope
	if json.Unmarshal([]byte(current.Stdout), &curDoc) == nil && len(curDoc.Data) > 0 {
		var value any
		if json.Unmarshal(curDoc.Data[0].Data, &value) == nil {
			state["current"] = stringify(value)
		}
	}
	return state
}

func stringify(value any) string {
	switch typed := value.(type) {
	case string:
		return typed
	case float64:
		return json.Number(formatFloat(typed)).String()
	case nil:
		return ""
	default:
		raw, _ := json.Marshal(typed)
		return string(raw)
	}
}

func formatFloat(value float64) string {
	raw, _ := json.Marshal(value)
	return string(raw)
}

// El puente KWin ya anuncia cada cambio por currentDesktopChanged y
// actualiza el caché antes de que dbus-monitor despierte este proceso;
// esperar un poco a que el sello del caché avance evita los dos busctl
// cuando el puente está vivo y deja el rescate sólo para cuando no llega.
const (
	watchCacheWait        = 90 * time.Millisecond
	watchCachePoll        = 10 * time.Millisecond
	watchCacheTick        = 50 * time.Millisecond
	watchRescueRetryEvery = 30 * time.Second
)

// takeCacheAdvance consume el avance del sello si hubo escritura nueva
// del puente; lo hace el tick periódico del watcher, no el camino de
// señal, para que las ráfagas de señales no bloqueen el bucle.
func takeCacheAdvance(path string, last *cacheStamp) (map[string]any, bool) {
	stamp := stampOfCache(path)
	if !cacheAdvanced(*last, stamp) {
		return nil, false
	}
	*last = stamp
	return workspacesState(), true
}

type cacheStamp struct {
	modNano int64
	size    int64
	valid   bool
}

func stampOfCache(path string) cacheStamp {
	info, err := os.Stat(path)
	if err != nil {
		return cacheStamp{}
	}
	return cacheStamp{modNano: info.ModTime().UnixNano(), size: info.Size(), valid: true}
}

func cacheAdvanced(before, after cacheStamp) bool {
	if !after.valid {
		return false
	}
	if !before.valid {
		return true
	}
	return before.modNano != after.modNano || before.size != after.size
}

func waitForCacheAdvance(path string, before cacheStamp, wait time.Duration) bool {
	deadline := time.Now().Add(wait)
	for {
		if cacheAdvanced(before, stampOfCache(path)) {
			return true
		}
		if time.Now().After(deadline) {
			return false
		}
		time.Sleep(watchCachePoll)
	}
}

func watchWorkspaces() int {
	monitor := kdeutil.Which("dbus-monitor")
	if monitor == "" {
		return 1
	}
	cmd := execCommand(monitor, "--session",
		"type='signal',sender='org.kde.KWin',path='/VirtualDesktopManager'")
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return 1
	}
	if err := cmd.Start(); err != nil {
		return 1
	}
	path := windowsCachePath()
	// Estado inicial por la vía del caché (sin busctl si el puente ya
	// publicó lista fresca). La QML dejó de leer el caché directamente:
	// si el watcher no emite al arrancar, el pager se queda vacío.
	last := stampOfCache(path)
	kdeutil.PrintJSON(workspacesState())
	// El filtro de dbus-monitor sólo atrapa señales de la interfaz
	// propia de KWin, pero los cambios de propiedad llegan también como
	// PropertiesChanged y el puente empuja por D-Bus propio: sin un tick
	// periódico que observe el sello del caché, un cambio cuyo puente ya
	// escribió quedaría sin emitir hasta la siguiente señal VDM. El tick
	// reemite sólo cuando el sello avanza (sin busctl en la vía caliente).
	tick := time.NewTicker(watchCacheTick)
	defer tick.Stop()
	signalsCh := make(chan os.Signal, 1)
	signal.Notify(signalsCh, syscall.SIGTERM, syscall.SIGINT)
	go func() {
		<-signalsCh
		_ = cmd.Process.Kill()
	}()
	lastRescue := time.Time{}
	scanner := newLineScanner(stdout)
	lines := make(chan string, 64)
	go func() {
		defer close(lines)
		for scanner.Scan() {
			lines <- scanner.Text()
		}
	}()
	for {
		select {
		case <-tick.C:
			if state, ok := takeCacheAdvance(path, &last); ok {
				kdeutil.PrintJSON(state)
			}
			continue
		case line, open := <-lines:
			if !open {
				_ = cmd.Process.Kill()
				_ = cmd.Wait()
				return 0
			}
			line = strings.TrimSpace(line)
			// dbus-monitor imprime varias líneas por señal (cabecera + cuerpo):
			// se procesa una sola vez por cabecera «signal ...» en vez de emitir
			// dos veces por señal.
			if !strings.HasPrefix(line, "signal") {
				continue
			}
			advanced := waitForCacheAdvance(path, last, watchCacheWait)
			if advanced {
				last = stampOfCache(path)
				kdeutil.PrintJSON(workspacesState())
				continue
			}
			now := time.Now()
			if now.Sub(lastRescue) >= watchRescueRetryEvery {
				lastRescue = now
				kdeutil.PrintJSON(queryLiveDesktopsIntoWorkspacesState())
			}
		}
	}
}

// queryLiveDesktopsIntoWorkspacesState es el rescate completo de
// workspacesState(): busctl para current/desktops y el caché fresco para
// ocupación/foco. Sólo se usa cuando el puente no avanza tras una señal.
func queryLiveDesktopsIntoWorkspacesState() map[string]any {
	state := emptyWorkspacesState()
	state = queryLiveDesktops(state)
	mergeCacheFields(state, readCurrentCache(windowsCachePath()))
	return state
}
