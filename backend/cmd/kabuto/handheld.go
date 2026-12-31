package main

import (
	"encoding/json"
	"fmt"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

// Modo touch/handheld: el estado vive en kabuto-wm (handheld.json) y aquí sólo
// se ofrece un alias en español con lectura legible y salida JSON opcional.

type handheldInfo struct {
	Enabled bool   `json:"enabled"`
	Side    string `json:"side"`
	Tiling  bool   `json:"tiling"`
}

const handheldUsage = `Uso: kabuto handheld [status|--json]
       kabuto handheld on|off|toggle|activar|desactivar|enable|disable|true|false
       kabuto handheld side <left|right|izquierda|derecha>
       kabuto handheld tiling <on|off|true|false|activar|desactivar>
       kabuto handheld apply`

func handheldCheckResult(res kdeutil.Result) error {
	if res.Code == 0 {
		return nil
	}
	message := strings.TrimSpace(res.Stderr)
	if message == "" {
		message = strings.TrimSpace(res.Stdout)
	}
	if message == "" {
		message = fmt.Sprintf("kabuto-wm handheld terminó con código %d", res.Code)
	}
	code := res.Code
	if code <= 0 {
		code = 1
	}
	return fail(message, code)
}

func parseHandheldResult(res kdeutil.Result) (handheldInfo, error) {
	if err := handheldCheckResult(res); err != nil {
		return handheldInfo{}, err
	}
	var info handheldInfo
	if err := json.Unmarshal([]byte(res.Stdout), &info); err != nil {
		return handheldInfo{}, fail(fmt.Sprintf("kabuto-wm handheld devolvió una respuesta inválida: %v", err), 1)
	}
	info.Side = strings.ToLower(strings.TrimSpace(info.Side))
	if info.Side == "" {
		info.Side = "right"
	}
	return info, nil
}

func handheldRead() (handheldInfo, error) {
	res, err := runWMCapture("handheld")
	if err != nil {
		return handheldInfo{}, err
	}
	return parseHandheldResult(res)
}

func handheldSet(assignment string) (handheldInfo, error) {
	res, err := runWMCapture("handheld", "--set", assignment)
	if err != nil {
		return handheldInfo{}, err
	}
	return parseHandheldResult(res)
}

func handheldBoolValue(value string) (string, bool) {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "on", "true", "1", "si", "sí", "yes", "enable", "activar", "activado":
		return "true", true
	case "off", "false", "0", "no", "disable", "desactivar", "desactivado":
		return "false", true
	default:
		return "", false
	}
}

func normalizeHandheldSide(value string) string {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "left", "izquierda", "izquierdo":
		return "left"
	case "right", "derecha", "derecho":
		return "right"
	default:
		return ""
	}
}

func handheldEnabledLabel(enabled bool) string {
	if enabled {
		return "activado"
	}
	return "apagado"
}

func handheldSideLabel(side string) string {
	switch side {
	case "left":
		return "izquierdo (left)"
	case "right":
		return "derecho (right)"
	default:
		return side
	}
}

func printHandheldState(info handheldInfo) {
	fmt.Printf("Modo touch/handheld: %s\n", handheldEnabledLabel(info.Enabled))
	fmt.Printf("Lado del notch: %s\n", handheldSideLabel(info.Side))
	fmt.Printf("Mosaico: %s\n", handheldEnabledLabel(info.Tiling))
}

func outputHandheldState(info handheldInfo, jsonOutput bool) {
	if jsonOutput {
		writeStdoutJSONIndent(info)
		return
	}
	printHandheldState(info)
}

func handheldUpdate(assignment string, jsonOutput bool) error {
	info, err := handheldSet(assignment)
	if err != nil {
		return err
	}
	outputHandheldState(info, jsonOutput)
	return nil
}

func cmdHandheld(args []string) error {
	args, jsonOutput := removeFlag(args, "--json")
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println(handheldUsage)
			return nil
		}
	}
	if len(args) == 0 {
		info, err := handheldRead()
		if err != nil {
			return err
		}
		outputHandheldState(info, jsonOutput)
		return nil
	}
	head := strings.ToLower(strings.TrimSpace(args[0]))
	rest := args[1:]
	switch head {
	case "status", "estado", "show", "mostrar":
		if len(rest) != 0 {
			return fail(handheldUsage, 2)
		}
		info, err := handheldRead()
		if err != nil {
			return err
		}
		outputHandheldState(info, jsonOutput)
		return nil
	case "toggle", "alternar":
		if len(rest) != 0 {
			return fail("Uso: kabuto handheld toggle", 2)
		}
		info, err := handheldRead()
		if err != nil {
			return err
		}
		return handheldUpdate(fmt.Sprintf("enabled=%t", !info.Enabled), jsonOutput)
	case "side", "lado", "notch":
		if len(rest) != 1 {
			return fail("Uso: kabuto handheld side <left|right|izquierda|derecha>", 2)
		}
		side := normalizeHandheldSide(rest[0])
		if side == "" {
			return fail(fmt.Sprintf("Lado inválido para handheld: %q. Usa left o right (izquierda o derecha).", rest[0]), 2)
		}
		return handheldUpdate("side="+side, jsonOutput)
	case "tiling", "mosaico":
		if len(rest) != 1 {
			return fail("Uso: kabuto handheld tiling <on|off>", 2)
		}
		value, ok := handheldBoolValue(rest[0])
		if !ok {
			return fail(fmt.Sprintf("Valor inválido para tiling: %q. Usa on u off (true/false, activar/desactivar).", rest[0]), 2)
		}
		return handheldUpdate("tiling="+value, jsonOutput)
	case "apply", "aplicar":
		if len(rest) != 0 {
			return fail("Uso: kabuto handheld apply", 2)
		}
		res, err := runWMCapture("handheld", "--apply")
		if err != nil {
			return err
		}
		if err := handheldCheckResult(res); err != nil {
			return err
		}
		if jsonOutput {
			info, err := handheldRead()
			if err != nil {
				return err
			}
			outputHandheldState(info, true)
			return nil
		}
		fmt.Println("Modo touch/handheld aplicado.")
		return nil
	default:
		if value, ok := handheldBoolValue(head); ok {
			if len(rest) != 0 {
				return fail("Uso: kabuto handheld on|off", 2)
			}
			return handheldUpdate("enabled="+value, jsonOutput)
		}
		return fail(fmt.Sprintf("Subcomando desconocido para handheld: %q. Usa status, on/off, toggle, side, tiling o apply.", args[0]), 2)
	}
}
