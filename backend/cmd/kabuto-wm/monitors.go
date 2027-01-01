package main

import (
	"encoding/json"
	"fmt"
	"os"
	"strconv"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

func kscreenOutputs() ([]map[string]any, bool) {
	kscreen := kdeutil.Which("kscreen-doctor")
	if kscreen == "" {
		return nil, false
	}
	res := kdeutil.Run(kscreen, "--json", "-o")
	raw := res.Stdout
	start := strings.Index(raw, "{")
	end := strings.LastIndex(raw, "}")
	if start < 0 || end <= start {
		return nil, false
	}
	var doc map[string]any
	if json.Unmarshal([]byte(raw[start:end+1]), &doc) != nil {
		return nil, false
	}
	rows, ok := doc["outputs"].([]any)
	if !ok {
		return nil, false
	}
	outputs := make([]map[string]any, 0, len(rows))
	for _, row := range rows {
		if entry, ok := row.(map[string]any); ok {
			outputs = append(outputs, entry)
		}
	}
	return outputs, true
}

func normalizeTransform(value string) string {
	text := strings.ToLower(strings.ReplaceAll(strings.ReplaceAll(strings.TrimSpace(value), " ", ""), "_", "-"))
	switch text {
	case "90", "left":
		return "90"
	case "180", "inverted":
		return "180"
	case "270", "right":
		return "270"
	case "flipped", "flip", "mirrored", "espejo":
		return "flipped"
	case "flipped-90", "flipped90", "flip90":
		return "flipped-90"
	case "flipped-180", "flipped180", "flip180":
		return "flipped-180"
	case "flipped-270", "flipped270", "flip270":
		return "flipped-270"
	default:
		return "normal"
	}
}

// kscreenRotation convierte la transformación de la UI al nombre de rotación
// que entiende kscreen-doctor (rotationMap de KScreen).
func kscreenRotation(value string) string {
	switch normalizeTransform(value) {
	case "90":
		return "left"
	case "180":
		return "inverted"
	case "270":
		return "right"
	case "flipped":
		return "flipped"
	case "flipped-90":
		return "flipped90"
	case "flipped-180":
		return "flipped180"
	case "flipped-270":
		return "flipped270"
	default:
		return "normal"
	}
}

// transformFromRotation decodifica la rotación de KScreen. El JSON de
// kscreen-doctor serializa Output::Rotation como entero (1=None, 2=Left,
// 4=Inverted, 8=Right, 16=Flipped, 32=Flipped90, ...); los fixtures y
// versiones antiguas pueden traerlo como cadena.
func transformFromRotation(value any) string {
	switch typed := value.(type) {
	case string:
		return normalizeTransform(typed)
	case float64:
		n := int(typed)
		switch n {
		case 1:
			return "normal"
		case 2:
			return "90"
		case 4:
			return "180"
		case 8:
			return "270"
		case 16:
			return "flipped"
		case 32:
			return "flipped-90"
		case 64:
			return "flipped-180"
		case 128:
			return "flipped-270"
		}
		// KScreen también puede publicar rotaciones combinadas: bit 16
		// (Flipped) | base 1/2/4/8 (None/Left/Inverted/Right).
		if n&16 != 0 {
			switch n & 15 {
			case 1:
				return "flipped"
			case 2:
				return "flipped-90"
			case 4:
				return "flipped-180"
			case 8:
				return "flipped-270"
			}
		}
	case int:
		return transformFromRotation(float64(typed))
	}
	return "normal"
}

func modeDimensions(mode map[string]any) (int, int, float64) {
	width := intValue(mode["width"])
	height := intValue(mode["height"])
	if size, ok := mode["size"].(map[string]any); ok {
		if width == 0 {
			width = intValue(size["width"])
		}
		if height == 0 {
			height = intValue(size["height"])
		}
	}
	refresh := floatValue(mode["refreshRate"])
	if refresh == 0 {
		refresh = floatValue(mode["refresh"]) / 1000
	}
	return width, height, refresh
}

func modeLabelFromMap(mode map[string]any) string {
	if label, ok := mode["label"].(string); ok && label != "" {
		return label
	}
	// KScreen JSON expone Mode::name() además de size/refreshRate.
	if name, ok := mode["name"].(string); ok && name != "" {
		return name
	}
	width, height, refresh := modeDimensions(mode)
	if width == 0 || height == 0 {
		return ""
	}
	if refresh > 0 {
		return fmt.Sprintf("%dx%d@%.3f", width, height, refresh)
	}
	return fmt.Sprintf("%dx%d", width, height)
}

func montageModes(output map[string]any) []map[string]any {
	modes := []map[string]any{}
	if raw, ok := output["modes"].([]any); ok {
		for _, item := range raw {
			switch typed := item.(type) {
			case map[string]any:
				label := modeLabelFromMap(typed)
				if label != "" {
					modes = append(modes, map[string]any{"label": label})
				}
			case string:
				if typed != "" {
					modes = append(modes, map[string]any{"label": typed})
				}
			}
		}
	}
	if len(modes) == 0 {
		if label := modeLabelFromMap(output); label != "" {
			modes = append(modes, map[string]any{"label": label})
		}
	}
	return modes
}

func outputCurrentMode(output map[string]any) string {
	if mode, ok := output["mode"].(string); ok && mode != "" {
		return mode
	}
	if mode, ok := output["currentMode"].(string); ok && mode != "" {
		return mode
	}
	if currentID, ok := output["currentModeId"].(string); ok && currentID != "" {
		if modes, ok := output["modes"].([]any); ok {
			for _, item := range modes {
				mode, ok := item.(map[string]any)
				if !ok {
					continue
				}
				if id, _ := mode["id"].(string); id == currentID {
					if label := modeLabelFromMap(mode); label != "" {
						return label
					}
				}
			}
		}
	}
	return modeLabelFromMap(output)
}

// monitorRowActive indica si una salida está conectada y habilitada. Las
// salidas desconectadas o desactivadas (tapa de portátil, monitor apagado)
// se omiten del estado y nunca se reactivan al aplicar otra pantalla.
func monitorRowActive(row map[string]any) bool {
	if enabled, ok := row["enabled"].(bool); ok && !enabled {
		return false
	}
	if connected, ok := row["connected"].(bool); ok && !connected {
		return false
	}
	return true
}

func monitorState() map[string]any {
	rows, ok := kscreenOutputs()
	if !ok {
		return map[string]any{
			"outputs":    []any{},
			"configured": false,
			"error":      "kscreen-doctor no está disponible",
		}
	}
	primaryName := ""
	bestPriority := 0.0
	for _, row := range rows {
		name, _ := row["name"].(string)
		if name == "" || !monitorRowActive(row) {
			continue
		}
		if priority, ok := row["priority"].(float64); ok && priority > 0 {
			if primaryName == "" || priority < bestPriority {
				primaryName = name
				bestPriority = priority
			}
		}
	}
	if primaryName == "" {
		for _, row := range rows {
			name, _ := row["name"].(string)
			if name != "" && monitorRowActive(row) {
				primaryName = name
				break
			}
		}
	}
	outputs := make([]any, 0, len(rows))
	for _, row := range rows {
		name, _ := row["name"].(string)
		if name == "" || !monitorRowActive(row) {
			continue
		}
		enabled := true
		if value, ok := row["enabled"].(bool); ok {
			enabled = value
		}
		connected := true
		if value, ok := row["connected"].(bool); ok {
			connected = value
		}
		x := intValue(row["x"])
		y := intValue(row["y"])
		if pos, ok := row["pos"].(map[string]any); ok {
			x = intValue(pos["x"])
			y = intValue(pos["y"])
		}
		if position, ok := row["position"].(map[string]any); ok {
			x = intValue(position["x"])
			y = intValue(position["y"])
		}
		transform := "normal"
		if value, ok := row["transform"].(string); ok {
			transform = normalizeTransform(value)
		} else if value, ok := row["rotation"]; ok {
			transform = transformFromRotation(value)
		}
		outputs = append(outputs, map[string]any{
			"name":      name,
			"enabled":   enabled,
			"connected": connected,
			"primary":   name == primaryName,
			"mode":      outputCurrentMode(row),
			"modes":     montageModes(row),
			"transform": transform,
			"x":         x,
			"y":         y,
		})
	}
	return map[string]any{
		"outputs":    outputs,
		"configured": len(outputs) > 0,
		"error":      "",
	}
}

// kscreenModeQuery acepta el id o el nombre del modo y devuelve el id cuando
// KScreen lo expone: setMode() acepta el id o "WxH@redondeado", no formatos
// con decimales como "1920x1080@60.000".
func modeMatchesQuery(mode map[string]any, query string) bool {
	if query == "" {
		return false
	}
	if id, ok := mode["id"].(string); ok && id == query {
		return true
	}
	for _, key := range []string{"label", "name"} {
		if value, ok := mode[key].(string); ok && value == query {
			return true
		}
	}
	width, height, refresh := modeDimensions(mode)
	if width <= 0 || height <= 0 {
		return false
	}
	base := fmt.Sprintf("%dx%d", width, height)
	if query == base {
		return true
	}
	if refresh <= 0 {
		return false
	}
	for _, candidate := range []string{
		fmt.Sprintf("%s@%.3f", base, refresh),
		fmt.Sprintf("%s@%.0f", base, refresh),
		fmt.Sprintf("%s@%g", base, refresh),
	} {
		if query == candidate {
			return true
		}
	}
	return false
}

func kscreenModeQuery(row map[string]any, requested string) string {
	if row == nil {
		return requested
	}
	modes, ok := row["modes"].([]any)
	if !ok {
		return requested
	}
	for _, item := range modes {
		mode, ok := item.(map[string]any)
		if !ok || !modeMatchesQuery(mode, requested) {
			continue
		}
		if id, ok := mode["id"].(string); ok && id != "" {
			return id
		}
		return requested
	}
	return requested
}

func monitorApply(payloadJSON string) int {
	var payload struct {
		Primary string `json:"primary"`
		Outputs []struct {
			Name      string `json:"name"`
			Mode      string `json:"mode"`
			Transform string `json:"transform"`
			X         int    `json:"x"`
			Y         int    `json:"y"`
		} `json:"outputs"`
	}
	if err := json.Unmarshal([]byte(payloadJSON), &payload); err != nil {
		fmt.Fprintln(os.Stderr, "monitors: JSON inválido")
		return 2
	}
	if len(payload.Outputs) == 0 {
		fmt.Fprintln(os.Stderr, "monitors: no hay salidas en la configuración")
		return 2
	}
	kscreen := kdeutil.Which("kscreen-doctor")
	if kscreen == "" {
		fmt.Fprintln(os.Stderr, "monitors: kscreen-doctor no está instalado")
		return 1
	}
	current, ok := kscreenOutputs()
	if !ok {
		fmt.Fprintln(os.Stderr, "monitors: no se pudieron consultar las salidas")
		return 1
	}
	known := map[string]map[string]any{}
	for _, row := range current {
		if name, _ := row["name"].(string); name != "" {
			known[name] = row
		}
	}
	args := []string{}
	priority := 2
	foundPrimary := false
	applied := 0
	if _, ok := known[payload.Primary]; payload.Primary != "" && !ok {
		fmt.Fprintf(os.Stderr, "monitors: salida principal desconocida: %s\n", payload.Primary)
		return 2
	}
	for _, output := range payload.Outputs {
		row, exists := known[output.Name]
		if output.Name == "" || !exists {
			fmt.Fprintf(os.Stderr, "monitors: salida desconocida: %s\n", output.Name)
			return 2
		}
		if !monitorRowActive(row) {
			// No se envía ni .enable ni posición a salidas apagadas o
			// desconectadas: KScreen las reactivaría o rechazaría el cambio.
			continue
		}
		args = append(args, "output."+output.Name+".enable")
		if output.Mode != "" {
			args = append(args, "output."+output.Name+".mode."+kscreenModeQuery(row, output.Mode))
		}
		args = append(args, "output."+output.Name+".rotation."+kscreenRotation(output.Transform))
		args = append(args, "output."+output.Name+".position."+strconv.Itoa(output.X)+","+strconv.Itoa(output.Y))
		if output.Name == payload.Primary {
			args = append(args, "output."+output.Name+".priority.1")
			foundPrimary = true
		} else {
			args = append(args, fmt.Sprintf("output.%s.priority.%d", output.Name, priority))
			priority++
		}
		applied++
	}
	if applied == 0 {
		fmt.Fprintln(os.Stderr, "monitors: no hay salidas activas en la configuración")
		return 2
	}
	if payload.Primary != "" && !foundPrimary {
		if row, exists := known[payload.Primary]; exists && monitorRowActive(row) {
			args = append(args, "output."+payload.Primary+".priority.1")
		}
	}
	res := kdeutil.Run(kscreen, args...)
	if res.Code != 0 {
		detail := strings.TrimSpace(res.Stderr)
		if detail == "" {
			detail = fmt.Sprintf("código %d", res.Code)
		}
		fmt.Fprintf(os.Stderr, "monitors: kscreen-doctor falló: %s\n", detail)
		return 1
	}
	return 0
}
