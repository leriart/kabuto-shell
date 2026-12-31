package main

import (
	"fmt"
	"os"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// status: lectura batch de los estados que Configs rápidas consulta por
// separado (brillo, perfil energético, luz nocturna, grabación y SteamOS).
// Una sola invocación reutiliza el lector de cada comando individual; si una
// parte falla, su campo lleva {"error": "..."} y el resto sigue. Sin efectos
// laterales: sólo se lee, y cada lector respeta los guardas del resto del CLI
// (KABUTO_NO_SYSTEMCTL/KABUTO_NO_KDE_WALLPAPER) igual que su comando.

const statusUsage = "uso: kabuto-wm status [--parts brightness,power,nightlight,record,steamos] [--json]"

// statusPartsOrder es el orden de las partes cuando no se pide --parts.
var statusPartsOrder = []string{"brightness", "power", "nightlight", "record", "steamos"}

// statusReaders reutiliza los lectores de los comandos individuales. Es una
// var para que las pruebas puedan simular el fallo de una parte.
var statusReaders = map[string]func() (any, error){
	"brightness": func() (any, error) { return brightnessState().toMap(), nil },
	"power":      func() (any, error) { return powerProfileState(), nil },
	"nightlight": func() (any, error) { return nightlightState(), nil },
	"record":     recordStatusReadOnly,
	"steamos":    func() (any, error) { return steamosReadStatus(), nil },
}

// recordStatusReadOnly lee el estado de grabación sin lock ni descarte:
// `kabuto-wm status` no escribe nada (a diferencia de `record status`, que
// limpia un estado obsoleto). Reutiliza el mismo documento que record status.
func recordStatusReadOnly() (any, error) {
	state := readRecordState()
	if !recordLive(state) {
		return map[string]any{"recording": false}, nil
	}
	return recordStatusDocument(state), nil
}

func parseStatusParts(value string) ([]string, error) {
	valid := strings.Join(statusPartsOrder, ",")
	parts := []string{}
	seen := map[string]bool{}
	for _, raw := range strings.Split(value, ",") {
		part := strings.ToLower(strings.TrimSpace(raw))
		if part == "" {
			continue
		}
		if _, ok := statusReaders[part]; !ok {
			return nil, fmt.Errorf("parte desconocida: %s (válidas: %s)", part, valid)
		}
		if seen[part] {
			continue
		}
		seen[part] = true
		parts = append(parts, part)
	}
	if len(parts) == 0 {
		return nil, fmt.Errorf("--parts sin partes válidas (válidas: %s)", valid)
	}
	return parts, nil
}

// safeStatusRead aisla el fallo de una parte: un error (o un panic del lector)
// se convierte en {"error": "..."} de esa parte sin tumbar el resto.
func safeStatusRead(reader func() (any, error)) (value any, err error) {
	defer func() {
		if recovered := recover(); recovered != nil {
			value = nil
			err = fmt.Errorf("panic: %v", recovered)
		}
	}()
	if reader == nil {
		return nil, fmt.Errorf("lector no disponible")
	}
	return reader()
}

func statusCommand(args []string) int {
	parts := append([]string(nil), statusPartsOrder...)
	for i := 0; i < len(args); i++ {
		arg := args[i]
		switch {
		case arg == "-h" || arg == "--help":
			fmt.Println(statusUsage)
			return 0
		case arg == "--json":
			// La salida es siempre un único JSON de una línea, con o sin
			// --json; se acepta por simetría con el resto de consultas.
		case arg == "--parts":
			if i+1 >= len(args) {
				fmt.Fprintf(os.Stderr, "status: falta la lista de --parts\n%s\n", statusUsage)
				return 2
			}
			i++
			list, err := parseStatusParts(args[i])
			if err != nil {
				fmt.Fprintf(os.Stderr, "status: %v\n%s\n", err, statusUsage)
				return 2
			}
			parts = list
		case strings.HasPrefix(arg, "--parts="):
			list, err := parseStatusParts(strings.TrimPrefix(arg, "--parts="))
			if err != nil {
				fmt.Fprintf(os.Stderr, "status: %v\n%s\n", err, statusUsage)
				return 2
			}
			parts = list
		default:
			fmt.Fprintf(os.Stderr, "status: argumento desconocido: %s\n%s\n", arg, statusUsage)
			return 2
		}
	}
	doc := map[string]any{"ts": time.Now().UTC().Format(time.RFC3339)}
	for _, part := range parts {
		value, err := safeStatusRead(statusReaders[part])
		if err != nil {
			doc[part] = map[string]any{"error": err.Error()}
			continue
		}
		doc[part] = value
	}
	kdeutil.PrintJSON(doc)
	return 0
}
