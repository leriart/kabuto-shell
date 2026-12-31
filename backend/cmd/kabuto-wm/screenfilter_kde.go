package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"kabuto/backend/internal/kdeutil"
)

// Aplicación de los filtros de pantalla mediante el perfil ICC de salida de
// KWin (gestión de color de KDE Plasma). KScreen/kscreen-doctor es la única
// vía para cambiar el perfil ICC y la preferencia de precisión de cada salida;
// QML nunca habla con KWin.

var screenFilterAnsiRe = regexp.MustCompile(`\x1b\[[0-9;]*[A-Za-z]`)

type kscreenOutputState struct {
	Name               string
	Enabled            bool
	ICCOK              bool
	ColorOK            bool
	ICCProfilePath     string
	ColorProfileSource string
	ColorPowerTradeoff string
}

type screenFilterOrigin struct {
	ICCProfilePath     string `json:"iccProfilePath"`
	ColorProfileSource string `json:"colorProfileSource"`
	ColorPowerTradeoff string `json:"colorPowerTradeoff"`
}

type screenFilterOrigins struct {
	Outputs map[string]screenFilterOrigin `json:"outputs"`
}

func screenFilterProfileDir() string {
	return filepath.Join(kdeutil.DataHome(), "kabuto", "screen-filter")
}

func screenFilterProfilePathFor(profile []byte) string {
	sum := sha256.Sum256(profile)
	return filepath.Join(screenFilterProfileDir(), fmt.Sprintf("profile-%x.icc", sum[:8]))
}

func isScreenFilterProfilePath(path string) bool {
	text := strings.TrimSpace(path)
	if text == "" {
		return false
	}
	clean := filepath.Clean(text)
	if filepath.Dir(clean) != filepath.Clean(screenFilterProfileDir()) {
		return false
	}
	base := filepath.Base(clean)
	if base == "profile.icc" {
		return true
	}
	return strings.HasPrefix(base, "profile-") && strings.HasSuffix(base, ".icc")
}

func screenFilterProfileFiles() []string {
	entries, err := os.ReadDir(screenFilterProfileDir())
	if err != nil {
		return nil
	}
	var files []string
	for _, entry := range entries {
		if entry.IsDir() {
			continue
		}
		name := entry.Name()
		if name == "profile.icc" ||
			(strings.HasPrefix(name, "profile-") && strings.HasSuffix(name, ".icc")) {
			files = append(files, filepath.Join(screenFilterProfileDir(), name))
		}
	}
	return files
}

func cleanupScreenFilterProfiles(keep string) {
	keepClean := ""
	if strings.TrimSpace(keep) != "" {
		keepClean = filepath.Clean(keep)
	}
	for _, path := range screenFilterProfileFiles() {
		if keepClean != "" && filepath.Clean(path) == keepClean {
			continue
		}
		_ = os.Remove(path)
	}
}

func screenFilterOriginsPath() string {
	return filepath.Join(kdeutil.ConfigHome(), "kabuto", "screen-filter-origins.json")
}

func screenFilterStripANSI(text string) string {
	clean := screenFilterAnsiRe.ReplaceAllString(text, "")
	clean = strings.ReplaceAll(clean, "\r", "")
	return clean
}

func sameScreenFilterPath(a, b string) bool {
	if strings.TrimSpace(a) == "" || strings.TrimSpace(b) == "" {
		return false
	}
	return filepath.Clean(a) == filepath.Clean(b)
}

func screenFilterKDEUnavailableError() error {
	return fmt.Errorf("kscreen-doctor no está instalado; los filtros de pantalla necesitan KDE Plasma 6 con gestión de color ICC")
}

// readKScreenOutputs consulta el estado actual de las salidas de KScreen.
func readKScreenOutputs() ([]kscreenOutputState, error) {
	kscreen := kdeutil.Which("kscreen-doctor")
	if kscreen == "" {
		return nil, screenFilterKDEUnavailableError()
	}
	res := kdeutil.Run(kscreen, "-o")
	if res.Code != 0 {
		detail := strings.TrimSpace(screenFilterStripANSI(res.Stderr))
		if detail == "" {
			detail = strings.TrimSpace(screenFilterStripANSI(res.Stdout))
		}
		return nil, fmt.Errorf("kscreen-doctor no pudo leer las pantallas: %s", detail)
	}
	text := screenFilterStripANSI(res.Stdout)
	var outputs []kscreenOutputState
	var current *kscreenOutputState
	flush := func() {
		if current != nil {
			if current.ColorProfileSource == "" {
				current.ColorProfileSource = "sRGB"
			}
			if current.ColorPowerTradeoff == "" {
				current.ColorPowerTradeoff = "preferEfficiency"
			}
			outputs = append(outputs, *current)
			current = nil
		}
	}
	for _, rawLine := range strings.Split(text, "\n") {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			continue
		}
		if strings.HasPrefix(line, "Output:") {
			fields := strings.Fields(line)
			if len(fields) < 3 {
				continue
			}
			flush()
			current = &kscreenOutputState{
				Name:               fields[2],
				ColorProfileSource: "sRGB",
				ColorPowerTradeoff: "preferEfficiency",
			}
			continue
		}
		if current == nil {
			continue
		}
		switch {
		case line == "enabled":
			current.Enabled = true
		case line == "disabled":
			current.Enabled = false
		case strings.HasPrefix(line, "ICC profile:"):
			value := strings.TrimSpace(strings.TrimPrefix(line, "ICC profile:"))
			if value == "incapable" {
				current.ICCOK = false
			} else {
				current.ICCOK = true
				if value == "none" {
					value = ""
				}
				current.ICCProfilePath = value
			}
		case strings.HasPrefix(line, "Color profile source:"):
			value := strings.TrimSpace(strings.TrimPrefix(line, "Color profile source:"))
			if value == "incapable" {
				current.ColorOK = false
			} else {
				current.ColorOK = true
				if value == "sRGB" || value == "ICC" || value == "EDID" {
					current.ColorProfileSource = value
				}
			}
		case strings.HasPrefix(line, "Color power preference:"):
			value := strings.ToLower(strings.TrimSpace(strings.TrimPrefix(line, "Color power preference:")))
			if strings.Contains(value, "accuracy") {
				current.ColorPowerTradeoff = "preferAccuracy"
			} else {
				current.ColorPowerTradeoff = "preferEfficiency"
			}
		}
	}
	flush()
	if len(outputs) == 0 {
		return nil, fmt.Errorf("kscreen-doctor no devolvió ninguna pantalla")
	}
	return outputs, nil
}

func loadScreenFilterOrigins() screenFilterOrigins {
	origins := screenFilterOrigins{Outputs: map[string]screenFilterOrigin{}}
	raw, err := os.ReadFile(screenFilterOriginsPath())
	if err != nil {
		return origins
	}
	var parsed screenFilterOrigins
	if json.Unmarshal(raw, &parsed) == nil && parsed.Outputs != nil {
		origins.Outputs = parsed.Outputs
	}
	return origins
}

func saveScreenFilterOrigins(origins screenFilterOrigins) error {
	return kdeutil.WriteJSON(screenFilterOriginsPath(), origins)
}

func kscreenApply(args []string) error {
	if len(args) == 0 {
		return nil
	}
	kscreen := kdeutil.Which("kscreen-doctor")
	if kscreen == "" {
		return screenFilterKDEUnavailableError()
	}
	res := kdeutil.Run(kscreen, args...)
	stdout := strings.TrimSpace(screenFilterStripANSI(res.Stdout))
	stderr := strings.TrimSpace(screenFilterStripANSI(res.Stderr))
	lowerOut := strings.ToLower(stdout)
	lowerErr := strings.ToLower(stderr)
	if res.Code != 0 || strings.Contains(lowerOut, "applying config failed") ||
		strings.Contains(lowerErr, "wrong input") || strings.Contains(lowerErr, "invalid argument") {
		detail := stderr
		if detail == "" {
			detail = stdout
		}
		if detail == "" {
			detail = fmt.Sprintf("código de salida %d", res.Code)
		}
		return fmt.Errorf("KScreen/KWin rechazó el filtro de pantalla: %s", detail)
	}
	return nil
}

// disableLegacyScreenFilterEffect retira el antiguo efecto KWin con script
// (kabutofilter), que no aplicaba un filtro en tiempo real, si seguía activo
// o configurado en kwinrc aunque ya no exista su directorio.
func disableLegacyScreenFilterEffect() {
	legacyDir := filepath.Join(kdeutil.DataHome(), "kwin", "effects", "kabutofilter")
	_, dirErr := os.Stat(legacyDir)
	dirExists := dirErr == nil
	pluginEnabled := strings.EqualFold(
		strings.TrimSpace(kdeutil.KConfigRead("kwinrc", "Plugins", "kabutofilterEnabled")),
		"true",
	)
	if !dirExists && !pluginEnabled {
		return
	}
	kdeutil.KConfigWrite("kwinrc", "Plugins", "kabutofilterEnabled", "false", true)
	if qdbus := kdeutil.FindAny("qdbus6", "qdbus"); qdbus != "" {
		_ = kdeutil.Run(qdbus, "org.kde.KWin", "/Effects",
			"org.kde.kwin.Effects.unloadEffect", "kabutofilter")
	}
	if dirExists {
		_ = os.RemoveAll(legacyDir)
	}
}

func applyScreenFilterProfile(profilePath string) error {
	outputs, err := readKScreenOutputs()
	if err != nil {
		return err
	}
	origins := loadScreenFilterOrigins()
	anyICCCapable := false
	var args []string
	applied := 0
	for _, output := range outputs {
		if output.ICCOK && output.ColorOK {
			anyICCCapable = true
		}
		if !output.Enabled || !output.ICCOK || !output.ColorOK {
			continue
		}
		if _, ok := origins.Outputs[output.Name]; !ok {
			original := screenFilterOrigin{
				ICCProfilePath:     output.ICCProfilePath,
				ColorProfileSource: output.ColorProfileSource,
				ColorPowerTradeoff: output.ColorPowerTradeoff,
			}
			if original.ColorProfileSource == "" {
				original.ColorProfileSource = "sRGB"
			}
			if original.ColorPowerTradeoff == "" {
				original.ColorPowerTradeoff = "preferEfficiency"
			}
			// Si el perfil actual ya es el nuestro (reinicio con el filtro
			// activo y orígenes perdidos), el original real es sRGB.
			if isScreenFilterProfilePath(original.ICCProfilePath) {
				original.ICCProfilePath = ""
				if original.ColorProfileSource == "ICC" {
					original.ColorProfileSource = "sRGB"
				}
			}
			origins.Outputs[output.Name] = original
		}
		alreadyApplied := output.ColorProfileSource == "ICC" &&
			sameScreenFilterPath(output.ICCProfilePath, profilePath) &&
			output.ColorPowerTradeoff == "preferAccuracy"
		if !alreadyApplied {
			args = append(args,
				"output."+output.Name+".iccprofile."+profilePath,
				"output."+output.Name+".colorProfileSource.ICC",
				"output."+output.Name+".colorPowerTradeoff.preferAccuracy",
			)
		}
		applied++
	}
	if applied == 0 {
		if !anyICCCapable {
			return fmt.Errorf("esta versión de KWin/KScreen no admite perfiles ICC por salida; se necesita Plasma 6.7 o superior")
		}
		return fmt.Errorf("no hay pantallas activas compatibles con perfiles ICC")
	}
	originsPath := screenFilterOriginsPath()
	previousOrigins, previousErr := os.ReadFile(originsPath)
	if err := saveScreenFilterOrigins(origins); err != nil {
		return fmt.Errorf("no se pudo guardar el estado original de color: %w", err)
	}
	if err := kscreenApply(args); err != nil {
		// Si KScreen rechaza el cambio no debe quedar un origen falso que
		// impida desactivar el filtro después.
		if previousErr == nil {
			_ = kdeutil.AtomicWrite(originsPath, previousOrigins, 0o644)
		} else {
			_ = os.Remove(originsPath)
		}
		return err
	}
	cleanupScreenFilterProfiles(profilePath)
	return nil
}

func appendRestoreOutputArgs(args []string, name string, origin screenFilterOrigin) []string {
	source := origin.ColorProfileSource
	if source == "" || source == "ICC" {
		source = "sRGB"
	}
	if strings.TrimSpace(origin.ICCProfilePath) != "" {
		args = append(args, "output."+name+".iccprofile."+origin.ICCProfilePath)
	} else {
		args = append(args, "output."+name+".iccprofile.")
	}
	if origin.ColorProfileSource == "ICC" && strings.TrimSpace(origin.ICCProfilePath) != "" {
		source = "ICC"
	}
	args = append(args, "output."+name+".colorProfileSource."+source)
	tradeoff := origin.ColorPowerTradeoff
	if tradeoff != "preferAccuracy" {
		tradeoff = "preferEfficiency"
	}
	args = append(args, "output."+name+".colorPowerTradeoff."+tradeoff)
	return args
}

func restoreScreenFilter() error {
	origins := loadScreenFilterOrigins()
	profiles := screenFilterProfileFiles()
	if len(origins.Outputs) == 0 && len(profiles) == 0 {
		return nil
	}
	outputs, err := readKScreenOutputs()
	if err != nil {
		if len(origins.Outputs) == 0 {
			cleanupScreenFilterProfiles("")
			return nil
		}
		return err
	}
	var args []string
	for _, output := range outputs {
		if !output.ICCOK || !output.ColorOK {
			continue
		}
		if origin, ok := origins.Outputs[output.Name]; ok {
			args = appendRestoreOutputArgs(args, output.Name, origin)
			continue
		}
		if output.ColorProfileSource == "ICC" &&
			isScreenFilterProfilePath(output.ICCProfilePath) {
			args = append(args,
				"output."+output.Name+".iccprofile.",
				"output."+output.Name+".colorProfileSource.sRGB",
				"output."+output.Name+".colorPowerTradeoff.preferEfficiency",
			)
		}
	}
	if len(args) > 0 {
		if err := kscreenApply(args); err != nil {
			return err
		}
	}
	// Las salidas ausentes (desconectadas) no se pueden restaurar ahora; al
	// retirar orígenes y perfiles ICC KWin vuelve a sRGB al reconectarlas.
	_ = os.Remove(screenFilterOriginsPath())
	cleanupScreenFilterProfiles("")
	return nil
}
func applyScreenFilter(settings screenFilterSettings) error {
	if screenFilterKWinDisabled() {
		return nil
	}
	settings = normalizeScreenFilterSettings(settings)
	disableLegacyScreenFilterEffect()
	active := settings.Enabled && settings.Preset != "none" && settings.Preset != ""
	if !active {
		return restoreScreenFilter()
	}
	profile := buildScreenFilterICC(settings)
	profilePath := screenFilterProfilePathFor(profile)
	if existing, err := os.ReadFile(profilePath); err != nil || !bytes.Equal(existing, profile) {
		if err := kdeutil.AtomicWrite(profilePath, profile, 0o644); err != nil {
			return fmt.Errorf("no se pudo escribir el perfil ICC del filtro: %w", err)
		}
	}
	return applyScreenFilterProfile(profilePath)
}
