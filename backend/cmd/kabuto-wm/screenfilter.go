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

// Filtros de pantalla de Kabuto Shell.
//
// El estado se guarda en $XDG_CONFIG_HOME/kabuto/screen-filter.json:
//
//	{"enabled":false,"preset":"none","intensity":1.0,"temperature":0.0,
//	 "brightness":0.0,"contrast":1.0,"saturation":1.0,"gamma":1.0,
//	 "grayscale":0.0,"invert":0.0,"sepia":0.0,"chroma":0.0,"hdr":0.0,
//	 "tintStrength":0.0,"tintColor":"#ffffff"}
//
// `kabuto-wm screen-filter --set ...` valida y normaliza los parámetros,
// escribe el estado de forma atómica, genera un perfil ICC de pantalla en
// $XDG_DATA_HOME/kabuto/screen-filter/profile.icc con el filtro y lo aplica
// a las salidas activas mediante kscreen-doctor (gestión de color de KWin,
// con preferencia de precisión). Al desactivarlo se restaura el perfil y la
// preferencia originales de cada salida.
//
// Rangos canónicos:
//   intensity      0..2      (200 %)
//   temperature   -1..1      (+ cálido, - frío)
//   brightness   -0.5..0.5   (-50 %..50 %)
//   contrast      0.2..2     (20 %..200 %)
//   saturation    0..2       (0 %..200 %)
//   gamma         0.4..2.2   (40 %..220 %)
//   grayscale     0..1
//   invert        0..1
//   sepia         0..1
//   chroma        0..0.02    (fracción de coordenada de textura)
//   hdr           0..1
//   tintStrength  0..1
//   tintColor     #rrggbb

type screenFilterSettings struct {
	Enabled      bool    `json:"enabled"`
	Preset       string  `json:"preset"`
	Intensity    float64 `json:"intensity"`
	Temperature  float64 `json:"temperature"`
	Brightness   float64 `json:"brightness"`
	Contrast     float64 `json:"contrast"`
	Saturation   float64 `json:"saturation"`
	Gamma        float64 `json:"gamma"`
	Grayscale    float64 `json:"grayscale"`
	Invert       float64 `json:"invert"`
	Sepia        float64 `json:"sepia"`
	Chroma       float64 `json:"chroma"`
	HDR          float64 `json:"hdr"`
	TintStrength float64 `json:"tintStrength"`
	TintColor    string  `json:"tintColor"`
}

type screenFilterPresetInfo struct {
	Key      string               `json:"key"`
	Label    string               `json:"label"`
	Note     string               `json:"note"`
	Settings screenFilterSettings `json:"settings"`
}

var screenFilterColorRe = regexp.MustCompile(`^#[0-9a-fA-F]{6}$`)

var screenFilterPresetOrder = []string{
	"none",
	"nightlight",
	"eyecare",
	"cool",
	"grayscale",
	"invert",
	"sepia",
	"contrast",
	"hdr",
	"chroma",
	"vivid",
	"noir",
	"amber",
	"matrix",
	"custom",
}

var screenFilterPresetLabels = map[string]string{
	"none":       "Ninguno",
	"nightlight": "Luz cálida",
	"eyecare":    "Cuidado ocular",
	"cool":       "Frío",
	"grayscale":  "Escala de grises",
	"invert":     "Invertir",
	"sepia":      "Sepia",
	"contrast":   "Alto contraste",
	"hdr":        "HDR",
	"chroma":     "Cromático",
	"vivid":      "Vívido",
	"noir":       "Noir",
	"amber":      "Ámbar",
	"matrix":     "Matriz",
	"custom":     "Personalizado",
}

var screenFilterPresetNotes = map[string]string{
	"none":       "Sin filtro de pantalla.",
	"nightlight": "Luz cálida suave para la noche.",
	"eyecare":    "Tono cálido suave y contraste ligero para leer.",
	"cool":       "Balance frío para pantallas muy cálidas.",
	"grayscale":  "Escala de grises con algo de contraste.",
	"invert":     "Invierte todos los colores de la pantalla.",
	"sepia":      "Papel envejecido cálido.",
	"contrast":   "Alto contraste para texto y detalles.",
	"hdr":        "Curva S HDR con un punto extra de saturación.",
	"chroma":     "Realce cromático RGB sutil (rojo/azul).",
	"vivid":      "Saturación y contraste vivos.",
	"noir":       "Blanco y negro duro con contraste alto.",
	"amber":      "Ámbar cálido de terminal clásico.",
	"matrix":     "Tinte verde de pantalla de fósforo.",
	"custom":     "Parámetros propios; conserva lo que ya tengas.",
}

func screenFilterConfigPath() string {
	return filepath.Join(kdeutil.ConfigHome(), "kabuto", "screen-filter.json")
}

func defaultScreenFilterSettings() screenFilterSettings {
	return screenFilterSettings{
		Enabled:      false,
		Preset:       "none",
		Intensity:    1.0,
		Temperature:  0.0,
		Brightness:   0.0,
		Contrast:     1.0,
		Saturation:   1.0,
		Gamma:        1.0,
		Grayscale:    0.0,
		Invert:       0.0,
		Sepia:        0.0,
		Chroma:       0.0,
		HDR:          0.0,
		TintStrength: 0.0,
		TintColor:    "#ffffff",
	}
}

func roundScreenFilterValue(value float64) float64 {
	if math.IsNaN(value) || math.IsInf(value, 0) {
		return 0
	}
	return math.Round(value*10000) / 10000
}

func clampScreenFilterValue(value, min, max, fallback float64) float64 {
	if math.IsNaN(value) || math.IsInf(value, 0) {
		return fallback
	}
	if value < min {
		value = min
	}
	if value > max {
		value = max
	}
	return roundScreenFilterValue(value)
}

func floatFromJSON(value any, fallback float64) float64 {
	switch typed := value.(type) {
	case float64:
		if !math.IsNaN(typed) && !math.IsInf(typed, 0) {
			return typed
		}
	case float32:
		return float64(typed)
	case int:
		return float64(typed)
	case int64:
		return float64(typed)
	case string:
		parsed, err := strconv.ParseFloat(strings.TrimSpace(typed), 64)
		if err == nil && !math.IsNaN(parsed) && !math.IsInf(parsed, 0) {
			return parsed
		}
	}
	return fallback
}

func normalizeScreenFilterColor(value string) (string, bool) {
	text := strings.ToLower(strings.TrimSpace(value))
	if !strings.HasPrefix(text, "#") && len(text) == 6 {
		text = "#" + text
	}
	if !screenFilterColorRe.MatchString(text) {
		return "", false
	}
	return text, true
}

func normalizeScreenFilterSettings(settings screenFilterSettings) screenFilterSettings {
	defaults := defaultScreenFilterSettings()
	preset := strings.ToLower(strings.TrimSpace(settings.Preset))
	if _, ok := screenFilterPresetLabels[preset]; !ok {
		preset = "none"
	}
	if preset == "none" {
		return defaults
	}
	settings.Preset = preset
	settings.Intensity = clampScreenFilterValue(settings.Intensity, 0, 2, defaults.Intensity)
	settings.Temperature = clampScreenFilterValue(settings.Temperature, -1, 1, defaults.Temperature)
	settings.Brightness = clampScreenFilterValue(settings.Brightness, -0.5, 0.5, defaults.Brightness)
	settings.Contrast = clampScreenFilterValue(settings.Contrast, 0.2, 2, defaults.Contrast)
	settings.Saturation = clampScreenFilterValue(settings.Saturation, 0, 2, defaults.Saturation)
	settings.Gamma = clampScreenFilterValue(settings.Gamma, 0.4, 2.2, defaults.Gamma)
	settings.Grayscale = clampScreenFilterValue(settings.Grayscale, 0, 1, defaults.Grayscale)
	settings.Invert = clampScreenFilterValue(settings.Invert, 0, 1, defaults.Invert)
	settings.Sepia = clampScreenFilterValue(settings.Sepia, 0, 1, defaults.Sepia)
	settings.Chroma = clampScreenFilterValue(settings.Chroma, 0, 0.02, defaults.Chroma)
	settings.HDR = clampScreenFilterValue(settings.HDR, 0, 1, defaults.HDR)
	settings.TintStrength = clampScreenFilterValue(settings.TintStrength, 0, 1, defaults.TintStrength)
	if color, ok := normalizeScreenFilterColor(settings.TintColor); ok {
		settings.TintColor = color
	} else {
		settings.TintColor = defaults.TintColor
	}
	return settings
}

func screenFilterSettingsFromMap(data map[string]any) screenFilterSettings {
	settings := defaultScreenFilterSettings()
	if data == nil {
		return settings
	}
	settings.Enabled = boolFromJSON(data["enabled"], settings.Enabled)
	rawPreset := strings.ToLower(strings.TrimSpace(stringValue(data["preset"])))
	if _, ok := screenFilterPresetLabels[rawPreset]; ok {
		settings.Preset = rawPreset
	} else {
		settings.Preset = "none"
	}
	settings.Intensity = floatFromJSON(data["intensity"], settings.Intensity)
	settings.Temperature = floatFromJSON(data["temperature"], settings.Temperature)
	settings.Brightness = floatFromJSON(data["brightness"], settings.Brightness)
	settings.Contrast = floatFromJSON(data["contrast"], settings.Contrast)
	settings.Saturation = floatFromJSON(data["saturation"], settings.Saturation)
	settings.Gamma = floatFromJSON(data["gamma"], settings.Gamma)
	settings.Grayscale = floatFromJSON(data["grayscale"], settings.Grayscale)
	settings.Invert = floatFromJSON(data["invert"], settings.Invert)
	settings.Sepia = floatFromJSON(data["sepia"], settings.Sepia)
	settings.Chroma = floatFromJSON(data["chroma"], settings.Chroma)
	settings.HDR = floatFromJSON(data["hdr"], settings.HDR)
	settings.TintStrength = floatFromJSON(data["tintStrength"], settings.TintStrength)
	if rawColor := stringValue(data["tintColor"]); rawColor != "" {
		settings.TintColor = rawColor
	}
	return normalizeScreenFilterSettings(settings)
}

func screenFilterState() screenFilterSettings {
	data, err := kdeutil.ReadJSONMap(screenFilterConfigPath())
	if err != nil {
		return defaultScreenFilterSettings()
	}
	return screenFilterSettingsFromMap(data)
}

func screenFilterSave(settings screenFilterSettings) error {
	return kdeutil.WriteJSON(screenFilterConfigPath(), settings)
}

// screenFilterPresetSettings devuelve los parámetros canónicos de un preset.
// Para "custom" devuelve los valores neutros; screenFilterSet conserva los
// parámetros actuales cuando se elige "custom".
func screenFilterPresetSettings(key string) (screenFilterSettings, bool) {
	key = strings.ToLower(strings.TrimSpace(key))
	if _, ok := screenFilterPresetLabels[key]; !ok {
		return screenFilterSettings{}, false
	}
	if key == "none" {
		return defaultScreenFilterSettings(), true
	}
	settings := defaultScreenFilterSettings()
	settings.Enabled = true
	settings.Preset = key
	if key == "custom" {
		return settings, true
	}
	switch key {
	case "nightlight":
		settings.Temperature = 0.55
		settings.Brightness = 0.02
		settings.Contrast = 0.98
		settings.Saturation = 1.02
	case "eyecare":
		settings.Temperature = 0.32
		settings.Brightness = 0.01
		settings.Contrast = 1.04
		settings.Saturation = 0.96
		settings.TintColor = "#ffe2b8"
		settings.TintStrength = 0.10
	case "cool":
		settings.Temperature = -0.45
		settings.Contrast = 1.03
		settings.Saturation = 1.05
	case "grayscale":
		settings.Grayscale = 1.0
		settings.Contrast = 1.05
	case "invert":
		settings.Invert = 1.0
	case "sepia":
		settings.Sepia = 0.85
		settings.Contrast = 1.02
		settings.Brightness = 0.02
	case "contrast":
		settings.Contrast = 1.35
		settings.Saturation = 1.05
	case "hdr":
		settings.HDR = 0.85
		settings.Contrast = 1.15
		settings.Saturation = 1.12
	case "chroma":
		settings.Chroma = 0.004
		settings.Saturation = 1.05
	case "vivid":
		settings.Saturation = 1.35
		settings.Contrast = 1.10
		settings.HDR = 0.25
	case "noir":
		settings.Grayscale = 1.0
		settings.Contrast = 1.30
		settings.Brightness = -0.03
		settings.Gamma = 1.05
	case "amber":
		settings.Temperature = 0.35
		settings.Sepia = 0.35
		settings.TintColor = "#ffb000"
		settings.TintStrength = 0.35
		settings.Contrast = 1.05
	case "matrix":
		settings.TintColor = "#3cff7a"
		settings.TintStrength = 0.85
		settings.Saturation = 0.45
		settings.Contrast = 1.20
		settings.Gamma = 1.10
		settings.HDR = 0.20
	}
	return normalizeScreenFilterSettings(settings), true
}

func screenFilterPresetList() []screenFilterPresetInfo {
	rows := make([]screenFilterPresetInfo, 0, len(screenFilterPresetOrder))
	for _, key := range screenFilterPresetOrder {
		settings, _ := screenFilterPresetSettings(key)
		rows = append(rows, screenFilterPresetInfo{
			Key:      key,
			Label:    screenFilterPresetLabels[key],
			Note:     screenFilterPresetNotes[key],
			Settings: settings,
		})
	}
	return rows
}

func screenFilterSet(assignments []string) (screenFilterSettings, error) {
	if len(assignments) == 0 {
		return screenFilterSettings{}, fmt.Errorf("uso: kabuto-wm screen-filter --set clave=valor...")
	}
	values, ok := splitAssignments(assignments)
	if !ok || len(values) == 0 {
		return screenFilterSettings{}, fmt.Errorf("usa clave=valor (enabled, preset, intensity, temperature, brightness, contrast, saturation, gamma, grayscale, invert, sepia, chroma, hdr, tintStrength, tintColor)")
	}

	settings := screenFilterState()
	explicitPreset := false
	if rawPreset, present := values["preset"]; present {
		explicitPreset = true
		key := strings.ToLower(strings.TrimSpace(rawPreset))
		if _, exists := screenFilterPresetLabels[key]; !exists {
			return screenFilterSettings{}, fmt.Errorf("preset desconocido: %s", rawPreset)
		}
		if key == "custom" {
			settings.Preset = "custom"
			settings.Enabled = true
		} else if key == "none" {
			settings = defaultScreenFilterSettings()
		} else {
			presetSettings, _ := screenFilterPresetSettings(key)
			settings = presetSettings
		}
	}

	keys := make([]string, 0, len(values))
	for key := range values {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	paramTouched := false
	for _, key := range keys {
		value := values[key]
		switch key {
		case "preset":
			continue
		case "enabled":
			flag, ok := parseBoolText(value)
			if !ok {
				return screenFilterSettings{}, fmt.Errorf("valor inválido para enabled: %s", value)
			}
			settings.Enabled = flag
		case "intensity":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Intensity = clampScreenFilterValue(number, 0, 2, settings.Intensity)
			paramTouched = true
		case "temperature":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Temperature = clampScreenFilterValue(number, -1, 1, settings.Temperature)
			paramTouched = true
		case "brightness":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Brightness = clampScreenFilterValue(number, -0.5, 0.5, settings.Brightness)
			paramTouched = true
		case "contrast":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Contrast = clampScreenFilterValue(number, 0.2, 2, settings.Contrast)
			paramTouched = true
		case "saturation":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Saturation = clampScreenFilterValue(number, 0, 2, settings.Saturation)
			paramTouched = true
		case "gamma":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Gamma = clampScreenFilterValue(number, 0.4, 2.2, settings.Gamma)
			paramTouched = true
		case "grayscale":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Grayscale = clampScreenFilterValue(number, 0, 1, settings.Grayscale)
			paramTouched = true
		case "invert":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Invert = clampScreenFilterValue(number, 0, 1, settings.Invert)
			paramTouched = true
		case "sepia":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Sepia = clampScreenFilterValue(number, 0, 1, settings.Sepia)
			paramTouched = true
		case "chroma":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.Chroma = clampScreenFilterValue(number, 0, 0.02, settings.Chroma)
			paramTouched = true
		case "hdr":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.HDR = clampScreenFilterValue(number, 0, 1, settings.HDR)
			paramTouched = true
		case "tintStrength":
			number, err := parseScreenFilterNumber(key, value)
			if err != nil {
				return screenFilterSettings{}, err
			}
			settings.TintStrength = clampScreenFilterValue(number, 0, 1, settings.TintStrength)
			paramTouched = true
		case "tintColor":
			color, ok := normalizeScreenFilterColor(value)
			if !ok {
				return screenFilterSettings{}, fmt.Errorf("color inválido para tintColor: %s (usa #rrggbb)", value)
			}
			settings.TintColor = color
			paramTouched = true
		default:
			return screenFilterSettings{}, fmt.Errorf("clave desconocida: %s", key)
		}
	}

	// Cambiar un parámetro suelto sobre un preset concreto lo convierte en
	// personalizado, salvo que en la misma orden se pida un preset explícito.
	if !explicitPreset && paramTouched && settings.Preset != "custom" {
		settings.Preset = "custom"
	}
	if settings.Preset == "none" && settings.Enabled {
		settings.Preset = "custom"
	}
	if settings.Preset == "none" {
		return defaultScreenFilterSettings(), nil
	}
	return normalizeScreenFilterSettings(settings), nil
}

func parseScreenFilterNumber(key, raw string) (float64, error) {
	value, err := strconv.ParseFloat(strings.TrimSpace(raw), 64)
	if err != nil || math.IsNaN(value) || math.IsInf(value, 0) {
		return 0, fmt.Errorf("valor inválido para %s: %s", key, raw)
	}
	return value, nil
}

func screenFilterKWinDisabled() bool {
	for _, name := range []string{"KABUTO_NO_KWIN_FILTER", "KABUTO_NO_SYSTEMCTL"} {
		switch strings.ToLower(strings.TrimSpace(os.Getenv(name))) {
		case "1", "true", "yes", "on":
			return true
		}
	}
	return false
}

func screenFilterCommand(args []string) int {
	usage := "uso: kabuto-wm screen-filter [--set clave=valor... | --off | --apply | --list]"
	if len(args) == 0 {
		kdeutil.PrintJSON(screenFilterState())
		return 0
	}
	switch args[0] {
	case "--list":
		if len(args) != 1 {
			fmt.Fprintln(os.Stderr, usage)
			return 2
		}
		kdeutil.PrintJSON(screenFilterPresetList())
		return 0
	case "--off":
		if len(args) != 1 {
			fmt.Fprintln(os.Stderr, usage)
			return 2
		}
		settings := defaultScreenFilterSettings()
		if err := screenFilterSave(settings); err != nil {
			fmt.Fprintln(os.Stderr, "screen-filter: no se pudo escribir screen-filter.json:", err)
			return 1
		}
		if err := applyScreenFilter(settings); err != nil {
			fmt.Fprintln(os.Stderr, "screen-filter:", err)
			return 1
		}
		kdeutil.PrintJSON(settings)
		return 0
	case "--apply":
		if len(args) != 1 {
			fmt.Fprintln(os.Stderr, usage)
			return 2
		}
		settings := screenFilterState()
		if err := applyScreenFilter(settings); err != nil {
			fmt.Fprintln(os.Stderr, "screen-filter:", err)
			return 1
		}
		kdeutil.PrintJSON(settings)
		return 0
	case "--set":
		settings, err := screenFilterSet(args[1:])
		if err != nil {
			fmt.Fprintln(os.Stderr, "screen-filter:", err)
			return 2
		}
		if err := screenFilterSave(settings); err != nil {
			fmt.Fprintln(os.Stderr, "screen-filter: no se pudo escribir screen-filter.json:", err)
			return 1
		}
		if err := applyScreenFilter(settings); err != nil {
			fmt.Fprintln(os.Stderr, "screen-filter:", err)
			return 1
		}
		kdeutil.PrintJSON(settings)
		return 0
	default:
		fmt.Fprintln(os.Stderr, usage)
		return 2
	}
}
