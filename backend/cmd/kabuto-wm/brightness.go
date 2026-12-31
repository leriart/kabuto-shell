package main

import (
	"fmt"
	"math"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

const ddcBrightnessVCP = "10"

type brightnessStateDoc struct {
	Available bool
	Value     *int
	Max       *int
	Percent   *int
	Display   string
	Backend   string
	Error     *string
}

func (b brightnessStateDoc) toMap() map[string]any {
	valueOrNil := func(v *int) any {
		if v == nil {
			return nil
		}
		return *v
	}
	errOrNil := any(nil)
	if b.Error != nil {
		errOrNil = *b.Error
	}
	return map[string]any{
		"available": b.Available,
		"value":     valueOrNil(b.Value),
		"max":       valueOrNil(b.Max),
		"percent":   valueOrNil(b.Percent),
		"display":   b.Display,
		"backend":   b.Backend,
		"error":     errOrNil,
	}
}

func intPtr(v int) *int       { return &v }
func strPtr(v string) *string { return &v }

func brightnessUnavailable(message, display, backend string) brightnessStateDoc {
	if backend == "" {
		backend = "ddcutil"
	}
	return brightnessStateDoc{
		Available: false,
		Display:   display,
		Backend:   backend,
		Error:     strPtr(message),
	}
}

func backlightPriority(name, deviceType string) int {
	lowerName := strings.ToLower(name)
	lowerType := strings.ToLower(strings.TrimSpace(deviceType))
	if lowerType == "raw" {
		return 0
	}
	for _, marker := range []string{"amdgpu_bl", "intel_backlight", "panel", "edp", "internal"} {
		if strings.Contains(lowerName, marker) {
			return 0
		}
	}
	if strings.Contains(lowerName, "ddc") {
		return 2
	}
	return 1
}

func sysfsBacklightDevice() (string, string, int, bool) {
	root := strings.TrimSpace(os.Getenv("KABUTO_BACKLIGHT_DIR"))
	if root == "" {
		root = "/sys/class/backlight"
	}
	entries, err := os.ReadDir(root)
	if err != nil {
		return "", "", 0, false
	}
	type backlightCandidate struct {
		name     string
		priority int
	}
	candidates := make([]backlightCandidate, 0, len(entries))
	for _, entry := range entries {
		// En /sys/class/backlight los dispositivos son symlinks al nodo real
		// (p.ej. amdgpu_bl0 -> ../../devices/...); también se aceptan
		// directorios normales para KABUTO_BACKLIGHT_DIR en pruebas.
		if !entry.IsDir() && entry.Type()&os.ModeSymlink == 0 {
			continue
		}
		dir := filepath.Join(root, entry.Name())
		info, err := os.Stat(dir)
		if err != nil || !info.IsDir() {
			continue
		}
		deviceType := kdeutil.ReadFile(filepath.Join(dir, "type"))
		candidates = append(candidates, backlightCandidate{
			name:     entry.Name(),
			priority: backlightPriority(entry.Name(), deviceType),
		})
	}
	sort.Slice(candidates, func(i, j int) bool {
		if candidates[i].priority != candidates[j].priority {
			return candidates[i].priority < candidates[j].priority
		}
		return candidates[i].name < candidates[j].name
	})
	for _, candidate := range candidates {
		name := candidate.name
		dir := filepath.Join(root, name)
		brightnessPath := filepath.Join(dir, "brightness")
		maxPath := filepath.Join(dir, "max_brightness")
		if _, err := os.Stat(brightnessPath); err != nil {
			continue
		}
		if _, err := os.Stat(maxPath); err != nil {
			continue
		}
		f, err := os.OpenFile(brightnessPath, os.O_WRONLY, 0)
		if err != nil {
			continue
		}
		f.Close()
		maxRaw := strings.TrimSpace(kdeutil.ReadFile(maxPath))
		maxValue, err := strconv.Atoi(maxRaw)
		if err != nil || maxValue <= 0 {
			continue
		}
		valueRaw := strings.TrimSpace(kdeutil.ReadFile(brightnessPath))
		if _, err := strconv.Atoi(valueRaw); err != nil {
			continue
		}
		return dir, name, maxValue, true
	}
	return "", "", 0, false
}

func sysfsBrightnessState(dir, name string, maxValue int) brightnessStateDoc {
	raw := strings.TrimSpace(kdeutil.ReadFile(filepath.Join(dir, "brightness")))
	value, err := strconv.Atoi(raw)
	if err != nil {
		return brightnessUnavailable("no se pudo leer el brillo del sistema", name, "sysfs")
	}
	if value < 0 {
		value = 0
	}
	if value > maxValue {
		value = maxValue
	}
	percent := int(math.Round(float64(value) * 100 / float64(maxValue)))
	return brightnessStateDoc{
		Available: true,
		Value:     intPtr(value),
		Max:       intPtr(maxValue),
		Percent:   intPtr(percent),
		Display:   name,
		Backend:   "sysfs",
	}
}

type ddcDisplay struct {
	bus       string
	connector string
}

func (d ddcDisplay) busNumber() string {
	name := filepath.Base(d.bus)
	return strings.TrimPrefix(name, "i2c-")
}

func (d ddcDisplay) label() string {
	if d.connector != "" {
		return d.connector
	}
	return d.bus
}

var (
	ddcHeader     = regexp.MustCompile(`^\s*Display\s+\d+\s*$`)
	ddcInvalid    = regexp.MustCompile(`^\s*Invalid display\s*$`)
	ddcBus        = regexp.MustCompile(`^\s*I2C bus:\s*(\S+)`)
	ddcConnector  = regexp.MustCompile(`^\s*DRM[ _]connector:\s*(\S+)`)
	ddcModel      = regexp.MustCompile(`^\s*Model:\s*(.+?)\s*$`)
	ddcBrightness = regexp.MustCompile(`current value\s*=\s*(\d+)\s*,\s*max value\s*=\s*(\d+)`)
)

func ddcDisplays(raw string) []ddcDisplay {
	type block struct {
		bus       string
		connector string
		invalid   bool
	}
	blocks := []block{}
	var current *block
	flush := func() {
		if current != nil && current.bus != "" && !current.invalid {
			blocks = append(blocks, *current)
		}
	}
	for _, rawLine := range strings.Split(raw, "\n") {
		line := strings.TrimSuffix(rawLine, "\r")
		if ddcHeader.MatchString(line) || ddcInvalid.MatchString(line) {
			flush()
			current = &block{invalid: ddcInvalid.MatchString(line)}
			continue
		}
		if current == nil {
			continue
		}
		if strings.Contains(line, "does not support DDC/CI") {
			current.invalid = true
			continue
		}
		if match := ddcBus.FindStringSubmatch(line); match != nil {
			current.bus = match[1]
			continue
		}
		if match := ddcConnector.FindStringSubmatch(line); match != nil {
			current.connector = match[1]
			continue
		}
		if match := ddcModel.FindStringSubmatch(line); match != nil && current.connector == "" {
			current.connector = strings.TrimSpace(match[1])
		}
	}
	flush()
	out := make([]ddcDisplay, 0, len(blocks))
	for _, b := range blocks {
		out = append(out, ddcDisplay{bus: b.bus, connector: b.connector})
	}
	return out
}

func connectorOutput(connector string) string {
	if strings.HasPrefix(connector, "card") {
		if index := strings.Index(connector, "-"); index > 0 {
			return connector[index+1:]
		}
	}
	return connector
}

func ddcDisplayForCurrent(tool string) (ddcDisplay, bool) {
	res := kdeutil.Run(tool, "detect")
	if res.Code != 0 {
		return ddcDisplay{}, false
	}
	displays := ddcDisplays(res.Stdout)
	if len(displays) == 0 {
		return ddcDisplay{}, false
	}
	if len(displays) > 1 {
		if primary := primaryOutput(); primary != "" {
			for _, display := range displays {
				if connectorOutput(display.connector) == primary {
					return display, true
				}
			}
		}
	}
	return displays[0], true
}

func ddcReadBrightness(tool string, display ddcDisplay) (int, int, bool) {
	res := kdeutil.Run(tool, "--bus", display.busNumber(), "getvcp", ddcBrightnessVCP)
	if res.Code != 0 {
		return 0, 0, false
	}
	match := ddcBrightness.FindStringSubmatch(res.Stdout)
	if match == nil {
		return 0, 0, false
	}
	value, _ := strconv.Atoi(match[1])
	maxValue, _ := strconv.Atoi(match[2])
	return value, maxValue, true
}

func ddcBrightnessState(tool string, display ddcDisplay) brightnessStateDoc {
	value, maxValue, ok := ddcReadBrightness(tool, display)
	if !ok {
		return brightnessUnavailable("no se pudo leer el brillo por DDC/CI", display.label(), "ddcutil")
	}
	if maxValue <= 0 {
		return brightnessUnavailable("el monitor devolvió un máximo de brillo inválido", display.label(), "ddcutil")
	}
	percent := int(math.Round(float64(value) * 100 / float64(maxValue)))
	return brightnessStateDoc{
		Available: true,
		Value:     intPtr(value),
		Max:       intPtr(maxValue),
		Percent:   intPtr(percent),
		Display:   display.label(),
		Backend:   "ddcutil",
	}
}

func brightnessState() brightnessStateDoc {
	if dir, name, maxValue, ok := sysfsBacklightDevice(); ok {
		return sysfsBrightnessState(dir, name, maxValue)
	}
	tool := kdeutil.Which("ddcutil")
	if tool == "" {
		return brightnessUnavailable("ddcutil no está instalado", "", "ddcutil")
	}
	display, ok := ddcDisplayForCurrent(tool)
	if !ok {
		return brightnessUnavailable("no hay un monitor DDC/CI válido", "", "ddcutil")
	}
	return ddcBrightnessState(tool, display)
}

func sysfsBrightnessApply(dir, name string, maxValue, percent int) int {
	raw := int(math.Round(float64(percent) * float64(maxValue) / 100))
	if err := os.WriteFile(filepath.Join(dir, "brightness"), []byte(fmt.Sprintf("%d\n", raw)), 0o644); err != nil {
		fmt.Fprintln(os.Stderr, "brightness: el backlight del sistema rechazó el cambio")
		return 1
	}
	after := sysfsBrightnessState(dir, name, maxValue)
	if !after.Available || after.Value == nil {
		msg := "no se pudo verificar"
		if after.Error != nil {
			msg = *after.Error
		}
		fmt.Fprintf(os.Stderr, "brightness: %s\n", msg)
		return 1
	}
	if *after.Value != raw {
		fmt.Fprintf(os.Stderr, "brightness: el backlight ignoró el cambio (leído %d, esperado %d)\n", *after.Value, raw)
		return 1
	}
	kdeutil.PrintJSON(after.toMap())
	return 0
}

func brightnessApply(percentText string) int {
	percent, err := strconv.Atoi(percentText)
	if err != nil {
		fmt.Fprintln(os.Stderr, "brightness: porcentaje inválido")
		return 2
	}
	if percent < 0 || percent > 100 {
		fmt.Fprintln(os.Stderr, "brightness: el porcentaje debe estar entre 0 y 100")
		return 2
	}
	if dir, name, maxValue, ok := sysfsBacklightDevice(); ok {
		return sysfsBrightnessApply(dir, name, maxValue, percent)
	}
	tool := kdeutil.Which("ddcutil")
	if tool == "" {
		fmt.Fprintln(os.Stderr, "brightness: ddcutil no está instalado")
		return 1
	}
	display, ok := ddcDisplayForCurrent(tool)
	if !ok {
		fmt.Fprintln(os.Stderr, "brightness: no hay un monitor DDC/CI válido")
		return 1
	}
	state := ddcBrightnessState(tool, display)
	if !state.Available || state.Max == nil {
		msg := "no disponible"
		if state.Error != nil {
			msg = *state.Error
		}
		fmt.Fprintf(os.Stderr, "brightness: %s\n", msg)
		return 1
	}
	raw := int(math.Round(float64(percent) * float64(*state.Max) / 100))
	applied := kdeutil.Run(tool, "--bus", display.busNumber(), "setvcp", ddcBrightnessVCP, strconv.Itoa(raw))
	if applied.Code != 0 {
		fmt.Fprintln(os.Stderr, "brightness: el monitor rechazó el cambio")
		return 1
	}
	// Releer con la misma pantalla evita otro `ddcutil detect` lento.
	after := ddcBrightnessState(tool, display)
	if !after.Available || after.Value == nil {
		msg := "no se pudo verificar"
		if after.Error != nil {
			msg = *after.Error
		}
		fmt.Fprintf(os.Stderr, "brightness: %s\n", msg)
		return 1
	}
	if *after.Value != raw {
		fmt.Fprintf(os.Stderr, "brightness: el monitor ignoró el cambio (leído %d, esperado %d)\n", *after.Value, raw)
		return 1
	}
	kdeutil.PrintJSON(after.toMap())
	return 0
}
