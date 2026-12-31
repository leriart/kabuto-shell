package main

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const fakeScreenFilterKScreenDoctor = `#!/bin/sh
if [ "$1" = "-o" ]; then
  printf '\033[01;33mOutput: \033[0;0m1 DP-2 uuid-dp\n'
  printf '\t\033[01;32menabled\033[0;0m\n'
  printf '\t\033[01;32mconnected\033[0;0m\n'
  printf '\033[01;33m\tICC profile: \033[0;0mnone\n'
  printf '\033[01;33m\tColor profile source: \033[0;0msRGB\n'
  printf '\033[01;33m\tColor power preference: \033[0;0mprefer efficiency and performance\n'
  printf 'Output: 2 eDP-1 uuid-edp\n'
  printf '\tenabled\n'
  printf '\tconnected\n'
  printf '\tICC profile: /old/user.icc\n'
  printf '\tColor profile source: ICC\n'
  printf '\tColor power preference: prefer accuracy\n'
  exit 0
fi
printf 'kscreen-doctor %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 0
`

func screenFilterRepoRoot(t *testing.T) string {
	t.Helper()
	root, err := filepath.Abs(filepath.Join("..", "..", ".."))
	if err != nil {
		t.Fatal(err)
	}
	return root
}

func screenFilterStateFile() string {
	return filepath.Join(os.Getenv("XDG_CONFIG_HOME"), "kabuto", "screen-filter.json")
}

func screenFilterTestProfileDir() string {
	return filepath.Join(os.Getenv("XDG_DATA_HOME"), "kabuto", "screen-filter")
}

func screenFilterTestProfileFiles(t *testing.T) []string {
	t.Helper()
	entries, err := os.ReadDir(screenFilterTestProfileDir())
	if os.IsNotExist(err) {
		return nil
	}
	if err != nil {
		t.Fatal(err)
	}
	var files []string
	for _, entry := range entries {
		if !entry.IsDir() && strings.HasSuffix(entry.Name(), ".icc") {
			files = append(files, filepath.Join(screenFilterTestProfileDir(), entry.Name()))
		}
	}
	return files
}

func screenFilterTestProfileFile(t *testing.T) string {
	t.Helper()
	files := screenFilterTestProfileFiles(t)
	if len(files) != 1 {
		t.Fatalf("perfiles ICC presentes = %v, want 1", files)
	}
	return files[0]
}

func screenFilterOriginsFile() string {
	return filepath.Join(os.Getenv("XDG_CONFIG_HOME"), "kabuto", "screen-filter-origins.json")
}

func parseICCTags(t *testing.T, data []byte) map[string][]byte {
	t.Helper()
	if len(data) < 132 {
		t.Fatalf("perfil ICC demasiado corto: %d", len(data))
	}
	if got := int(binary.BigEndian.Uint32(data[:4])); got != len(data) {
		t.Fatalf("tamaño ICC declarado %d != real %d", got, len(data))
	}
	if string(data[36:40]) != "acsp" {
		t.Fatalf("firma ICC inválida: %q", data[36:40])
	}
	if string(data[12:16]) != "mntr" || string(data[16:20]) != "RGB " || string(data[20:24]) != "XYZ " {
		t.Fatalf("cabecera ICC inválida: %q %q %q", data[12:16], data[16:20], data[20:24])
	}
	count := int(binary.BigEndian.Uint32(data[128:132]))
	tags := map[string][]byte{}
	for i := 0; i < count; i++ {
		off := 132 + i*12
		sig := string(data[off : off+4])
		offset := int(binary.BigEndian.Uint32(data[off+4 : off+8]))
		size := int(binary.BigEndian.Uint32(data[off+8 : off+12]))
		if offset < 0 || size < 0 || offset+size > len(data) {
			t.Fatalf("tag %s fuera de rango: %d+%d/%d", sig, offset, size, len(data))
		}
		tags[sig] = data[offset : offset+size]
	}
	return tags
}

func TestScreenFilterDefaultsAndPresetList(t *testing.T) {
	isolateIntegrationTools(t, nil)

	code, stdout, stderr := captureRun(t, "screen-filter")
	if code != 0 || stderr != "" {
		t.Fatalf("screen-filter = %d, stderr=%q", code, stderr)
	}
	var defaults screenFilterSettings
	if err := json.Unmarshal([]byte(stdout), &defaults); err != nil {
		t.Fatalf("salida no JSON: %q: %v", stdout, err)
	}
	if defaults != defaultScreenFilterSettings() {
		t.Fatalf("defaults = %+v, want %+v", defaults, defaultScreenFilterSettings())
	}

	code, stdout, stderr = captureRun(t, "screen-filter", "--list")
	if code != 0 || stderr != "" {
		t.Fatalf("screen-filter --list = %d, stderr=%q", code, stderr)
	}
	var presets []screenFilterPresetInfo
	if err := json.Unmarshal([]byte(stdout), &presets); err != nil {
		t.Fatalf("--list no JSON: %q: %v", stdout, err)
	}
	if len(presets) != len(screenFilterPresetOrder) {
		t.Fatalf("presets = %d", len(presets))
	}
	if presets[1].Key != "nightlight" || presets[1].Settings.Temperature <= 0 {
		t.Fatalf("preset nightlight incoherente: %+v", presets[1])
	}
}

func TestScreenFilterSetPresetWritesStateICCAndRestores(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeScreenFilterKScreenDoctor,
	})
	t.Setenv("KABUTO_REPO", screenFilterRepoRoot(t))

	code, stdout, stderr := captureRun(t, "screen-filter", "--set", "preset=nightlight")
	if code != 0 || stderr != "" {
		t.Fatalf("--set preset=nightlight = %d, stderr=%q", code, stderr)
	}
	var state screenFilterSettings
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if !state.Enabled || state.Preset != "nightlight" || state.Temperature != 0.55 ||
		state.Brightness != 0.02 || state.Contrast != 0.98 || state.Saturation != 1.02 {
		t.Fatalf("estado nightlight = %+v", state)
	}
	raw, err := os.ReadFile(screenFilterStateFile())
	if err != nil {
		t.Fatalf("no se escribió screen-filter.json: %v", err)
	}
	var saved screenFilterSettings
	if err := json.Unmarshal(raw, &saved); err != nil || saved != state {
		t.Fatalf("screen-filter.json = %s (%v)", raw, err)
	}

	profileRaw, err := os.ReadFile(screenFilterTestProfileFile(t))
	if err != nil {
		t.Fatalf("no se escribió el perfil ICC: %v", err)
	}
	tags := parseICCTags(t, profileRaw)
	for _, sig := range []string{"B2A1", "bXYZ", "chad", "cprt", "desc", "gXYZ", "rXYZ", "wtpt"} {
		if _, ok := tags[sig]; !ok {
			t.Fatalf("falta tag ICC %s", sig)
		}
	}
	// Sin TRC de propósito: lcms no debe detectar un punto negro distinto de
	// cero a partir de la LUT B2A1 no lineal; KWin usa B2A1 y no las necesita.
	for _, sig := range []string{"rTRC", "gTRC", "bTRC"} {
		if _, ok := tags[sig]; ok {
			t.Fatalf("el tag %s no debe estar presente", sig)
		}
	}
	lut := tags["B2A1"]
	if len(lut) < 52 || string(lut[:4]) != "mft2" {
		t.Fatalf("B2A1 no es mft2: %q", lut[:minInt(len(lut), 4)])
	}
	if lut[8] != 3 || lut[9] != 3 || int(lut[10]) != iccGridPoints {
		t.Fatalf("B2A1 dimensiones inesperadas: %v %v %v", lut[8], lut[9], lut[10])
	}
	if binary.BigEndian.Uint16(lut[48:50]) != iccInputEntries ||
		binary.BigEndian.Uint16(lut[50:52]) != iccOutputEntries {
		t.Fatalf("tablas B2A1 inesperadas: %d/%d",
			binary.BigEndian.Uint16(lut[48:50]), binary.BigEndian.Uint16(lut[50:52]))
	}
	// La matriz debe ser una matriz completa (no escala pura) para que KWin
	// no la simplifique a ColorMultiplier y su shader ICC la acepte.
	offDiagonal := false
	for i := 0; i < 3; i++ {
		for j := 0; j < 3; j++ {
			if i != j {
				v := binary.BigEndian.Uint32(lut[12+(i*3+j)*4 : 16+(i*3+j)*4])
				if v != 0 {
					offDiagonal = true
				}
			}
		}
	}
	if !offDiagonal {
		t.Fatalf("la matriz B2A1 es diagonal; KWin la simplificaría a ColorMultiplier")
	}

	calls := readIntegrationLog(t, logPath)
	profilePath := screenFilterTestProfileFile(t)
	for _, want := range []string{
		"output.DP-2.iccprofile." + profilePath,
		"output.DP-2.colorProfileSource.ICC",
		"output.DP-2.colorPowerTradeoff.preferAccuracy",
		"output.eDP-1.iccprofile." + profilePath,
		"output.eDP-1.colorProfileSource.ICC",
		"output.eDP-1.colorPowerTradeoff.preferAccuracy",
	} {
		if !strings.Contains(calls, want) {
			t.Fatalf("falta llamada %q:\n%s", want, calls)
		}
	}
	if strings.Contains(calls, "kwriteconfig") || strings.Contains(calls, "qdbus") {
		t.Fatalf("no debe tocar kwinrc/D-Bus:\n%s", calls)
	}

	originsRaw, err := os.ReadFile(screenFilterOriginsFile())
	if err != nil {
		t.Fatalf("falta el archivo de orígenes: %v", err)
	}
	var origins screenFilterOrigins
	if err := json.Unmarshal(originsRaw, &origins); err != nil {
		t.Fatal(err)
	}
	if origins.Outputs["DP-2"].ColorProfileSource != "sRGB" ||
		origins.Outputs["DP-2"].ColorPowerTradeoff != "preferEfficiency" ||
		origins.Outputs["eDP-1"].ColorProfileSource != "ICC" ||
		origins.Outputs["eDP-1"].ICCProfilePath != "/old/user.icc" ||
		origins.Outputs["eDP-1"].ColorPowerTradeoff != "preferAccuracy" {
		t.Fatalf("orígenes inesperados: %+v", origins)
	}

	// custom conserva parámetros; los clamps se aplican; un parámetro suelto
	// convierte el preset en custom.
	code, stdout, stderr = captureRun(t, "screen-filter", "--set", "preset=custom", "brightness=0.2")
	if code != 0 || stderr != "" {
		t.Fatalf("custom = %d, stderr=%q", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state.Preset != "custom" || !state.Enabled || state.Temperature != 0.55 || state.Brightness != 0.2 {
		t.Fatalf("estado custom = %+v", state)
	}
	code, stdout, _ = captureRun(t, "screen-filter", "--set", "temperature=9", "contrast=0.01", "chroma=0.5", "tintColor=#AABBCC")
	if code != 0 {
		t.Fatalf("clamps = %d", code)
	}
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state.Temperature != 1 || state.Contrast != 0.2 || state.Chroma != 0.02 || state.TintColor != "#aabbcc" {
		t.Fatalf("estado con clamps = %+v", state)
	}
	code, _, stderr = captureRun(t, "screen-filter", "--set", "preset=sepia")
	if code != 0 {
		t.Fatalf("preset sepia = %d, stderr=%q", code, stderr)
	}
	code, stdout, _ = captureRun(t, "screen-filter", "--set", "intensity=0.5")
	if code != 0 {
		t.Fatalf("intensity = %d", code)
	}
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state.Preset != "custom" || state.Sepia != 0.85 || state.Intensity != 0.5 {
		t.Fatalf("estado individual = %+v", state)
	}
	// Cambiar el filtro con el filtro activo debe cambiar la ruta ICC para
	// que KScreen/KWin recargue el perfil (misma ruta se ignora).
	if current := screenFilterTestProfileFile(t); current == profilePath {
		t.Fatalf("el perfil ICC mantuvo la misma ruta tras cambiar de ajustes: %s", current)
	}
	profilePath = screenFilterTestProfileFile(t)

	// --off desactiva, restaura cada salida y retira perfil y orígenes.
	if err := os.Remove(logPath); err != nil && !os.IsNotExist(err) {
		t.Fatal(err)
	}
	code, stdout, stderr = captureRun(t, "screen-filter", "--off")
	if code != 0 || stderr != "" {
		t.Fatalf("--off = %d, stderr=%q", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state.Enabled || state.Preset != "none" || state != wantDefaultsStruct() {
		t.Fatalf("estado --off = %+v", state)
	}
	calls = readIntegrationLog(t, logPath)
	for _, want := range []string{
		"output.DP-2.iccprofile. output.DP-2.colorProfileSource.sRGB",
		"output.DP-2.colorPowerTradeoff.preferEfficiency",
		"output.eDP-1.iccprofile./old/user.icc",
		"output.eDP-1.colorProfileSource.ICC",
		"output.eDP-1.colorPowerTradeoff.preferAccuracy",
	} {
		if !strings.Contains(calls, want) {
			t.Fatalf("falta restauración %q:\n%s", want, calls)
		}
	}
	if files := screenFilterTestProfileFiles(t); len(files) != 0 {
		t.Fatalf("el perfil ICC debe retirarse al apagar: %v", files)
	}
	if _, err := os.Stat(screenFilterOriginsFile()); !os.IsNotExist(err) {
		t.Fatalf("los orígenes deben retirarse al apagar: %v", err)
	}

	// --apply reaplica el estado guardado y regenera el perfil.
	code, stdout, stderr = captureRun(t, "screen-filter", "--set", "preset=sepia")
	if code != 0 || stderr != "" {
		t.Fatalf("set sepia = %d, stderr=%q", code, stderr)
	}
	_ = os.Remove(logPath)
	code, stdout, stderr = captureRun(t, "screen-filter", "--apply")
	if code != 0 || stderr != "" {
		t.Fatalf("--apply = %d, stderr=%q", code, stderr)
	}
	calls = readIntegrationLog(t, logPath)
	if !strings.Contains(calls, "output.DP-2.colorProfileSource.ICC") ||
		!strings.Contains(calls, "output.eDP-1.colorProfileSource.ICC") {
		t.Fatalf("--apply no reaplicó:\n%s", calls)
	}
	if files := screenFilterTestProfileFiles(t); len(files) != 1 {
		t.Fatalf("--apply no regeneró el perfil ICC: %v", files)
	}
}

func TestScreenFilterCorruptStateAndErrors(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeScreenFilterKScreenDoctor,
	})

	if err := os.MkdirAll(filepath.Dir(screenFilterStateFile()), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(screenFilterStateFile(), []byte("{roto"), 0o644); err != nil {
		t.Fatal(err)
	}
	code, stdout, stderr := captureRun(t, "screen-filter")
	if code != 0 || stderr != "" {
		t.Fatalf("estado corrupto = %d, stderr=%q", code, stderr)
	}
	var state screenFilterSettings
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state != defaultScreenFilterSettings() {
		t.Fatalf("estado corrupto = %+v", state)
	}

	corrupt := `{"enabled":true,"preset":"nightlight","intensity":99,"temperature":-9,"brightness":5,"contrast":0.01,"saturation":9,"gamma":9,"grayscale":2,"invert":-1,"sepia":2,"chroma":1,"hdr":2,"tintStrength":2,"tintColor":"nope"}`
	if err := os.WriteFile(screenFilterStateFile(), []byte(corrupt), 0o644); err != nil {
		t.Fatal(err)
	}
	code, stdout, _ = captureRun(t, "screen-filter")
	if code != 0 {
		t.Fatal(code)
	}
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state.Intensity != 2 || state.Temperature != -1 || state.Brightness != 0.5 ||
		state.Contrast != 0.2 || state.Saturation != 2 || state.Gamma != 2.2 ||
		state.Grayscale != 1 || state.Invert != 0 || state.Sepia != 1 ||
		state.Chroma != 0.02 || state.HDR != 1 || state.TintStrength != 1 ||
		state.TintColor != "#ffffff" {
		t.Fatalf("normalización = %+v", state)
	}

	// Orígenes corruptos: --off no falla y retira el perfil si existía.
	if err := os.WriteFile(screenFilterOriginsFile(), []byte("{roto"), 0o644); err != nil {
		t.Fatal(err)
	}
	code, _, stderr = captureRun(t, "screen-filter", "--off")
	if code != 0 || stderr != "" {
		t.Fatalf("--off con orígenes corruptos = %d, stderr=%q", code, stderr)
	}

	// Sin kscreen-doctor se devuelve un error claro y no se aplica nada.
	isolateIntegrationTools(t, nil)
	code, _, stderr = captureRun(t, "screen-filter", "--set", "preset=amber")
	if code != 1 || !strings.Contains(stderr, "kscreen-doctor") {
		t.Fatalf("sin kscreen-doctor = %d, stderr=%q", code, stderr)
	}
	if calls := readIntegrationLog(t, logPath); calls != "" {
		t.Fatalf("no debía haber llamadas: %q", calls)
	}
}

func TestScreenFilterLegacyEffectCleanupAndRestoreArgs(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeScreenFilterKScreenDoctor,
		"kwriteconfig6":  "#!/bin/sh\nprintf 'kwriteconfig6 %s\\n' \"$*\" >> \"$FAKE_INTEGRATION_LOG\"\nexit 0\n",
		"qdbus6":         "#!/bin/sh\nprintf 'qdbus6 %s\\n' \"$*\" >> \"$FAKE_INTEGRATION_LOG\"\nexit 0\n",
	})
	legacy := filepath.Join(os.Getenv("XDG_DATA_HOME"), "kwin", "effects", "kabutofilter")
	if err := os.MkdirAll(legacy, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(legacy, "metadata.json"), []byte("{}"), 0o644); err != nil {
		t.Fatal(err)
	}
	code, _, stderr := captureRun(t, "screen-filter", "--set", "preset=nightlight")
	if code != 0 || stderr != "" {
		t.Fatalf("set = %d, stderr=%q", code, stderr)
	}
	if _, err := os.Stat(legacy); !os.IsNotExist(err) {
		t.Fatalf("el efecto antiguo debe retirarse: %v", err)
	}
	calls := readIntegrationLog(t, logPath)
	for _, want := range []string{
		"kwriteconfig6 --file kwinrc --group Plugins --key kabutofilterEnabled false",
		"qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect kabutofilter",
		"output.DP-2.colorProfileSource.ICC",
	} {
		if !strings.Contains(calls, want) {
			t.Fatalf("falta %q:\n%s", want, calls)
		}
	}

	args := appendRestoreOutputArgs(nil, "HDMI-A-1", screenFilterOrigin{
		ICCProfilePath:     "/inactive.icc",
		ColorProfileSource: "sRGB",
		ColorPowerTradeoff: "preferAccuracy",
	})
	joined := strings.Join(args, " ")
	for _, want := range []string{
		"output.HDMI-A-1.iccprofile./inactive.icc",
		"output.HDMI-A-1.colorProfileSource.sRGB",
		"output.HDMI-A-1.colorPowerTradeoff.preferAccuracy",
	} {
		if !strings.Contains(joined, want) {
			t.Fatalf("restauración sin %q: %s", want, joined)
		}
	}
}

func TestScreenFilterApplyDisabledAndCleanIsNoop(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeScreenFilterKScreenDoctor,
	})
	code, stdout, stderr := captureRun(t, "screen-filter", "--apply")
	if code != 0 || stderr != "" {
		t.Fatalf("--apply desactivado = %d, stderr=%q", code, stderr)
	}
	var state screenFilterSettings
	if err := json.Unmarshal([]byte(stdout), &state); err != nil {
		t.Fatal(err)
	}
	if state != defaultScreenFilterSettings() {
		t.Fatalf("estado = %+v", state)
	}
	if calls := readIntegrationLog(t, logPath); calls != "" {
		t.Fatalf("--apply limpio no debe llamar a KScreen:\n%s", calls)
	}
}

func TestScreenFilterReportsKScreenFailure(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": `#!/bin/sh
if [ "$1" = "-o" ]; then
  printf 'Output: 1 DP-2 uuid\n\tenabled\n\tICC profile: none\n\tColor profile source: sRGB\n\tColor power preference: prefer efficiency and performance\n'
  exit 0
fi
printf 'kscreen-doctor %s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
printf 'applying config failed! KWin rechazó el perfil ICC\n'
exit 0
`,
	})
	_ = logPath
	code, _, stderr := captureRun(t, "screen-filter", "--set", "preset=vivid")
	if code != 1 || !strings.Contains(stderr, "KWin rechazó el perfil ICC") {
		t.Fatalf("fallo de KScreen = %d, stderr=%q", code, stderr)
	}
}

func TestScreenFilterRejectsInvalidInputWithoutWriting(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeScreenFilterKScreenDoctor,
	})
	for _, args := range [][]string{
		{"screen-filter", "--set"},
		{"screen-filter", "--set", "inventada=1"},
		{"screen-filter", "--set", "preset=inventado"},
		{"screen-filter", "--set", "enabled=quizas"},
		{"screen-filter", "--set", "intensity=abc"},
		{"screen-filter", "--set", "tintColor=rojo"},
		{"screen-filter", "inventada"},
	} {
		code, _, stderr := captureRun(t, args...)
		if code != 2 {
			t.Fatalf("%v = %d, stderr=%q; want 2", args, code, stderr)
		}
	}
	if _, err := os.Stat(screenFilterStateFile()); !os.IsNotExist(err) {
		t.Fatalf("una orden inválida escribió screen-filter.json: %v", err)
	}
	if calls := readIntegrationLog(t, logPath); calls != "" {
		t.Fatalf("una orden inválida llamó a KScreen:\n%s", calls)
	}
}

func TestScreenFilterRespectsNoKWinEnv(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeScreenFilterKScreenDoctor,
	})
	for _, variable := range []string{"KABUTO_NO_SYSTEMCTL", "KABUTO_NO_KWIN_FILTER"} {
		t.Setenv(variable, "1")
		code, stdout, stderr := captureRun(t, "screen-filter", "--set", "preset=eyecare")
		if code != 0 || stderr != "" {
			t.Fatalf("%s: set = %d, stderr=%q", variable, code, stderr)
		}
		var state screenFilterSettings
		if err := json.Unmarshal([]byte(stdout), &state); err != nil {
			t.Fatal(err)
		}
		if state.Preset != "eyecare" || !state.Enabled {
			t.Fatalf("%s: estado = %+v", variable, state)
		}
		if calls := readIntegrationLog(t, logPath); calls != "" {
			t.Fatalf("%s: se llamó a KScreen:\n%s", variable, calls)
		}
		if files := screenFilterTestProfileFiles(t); len(files) != 0 {
			t.Fatalf("%s: no debía escribir perfil ICC: %v", variable, files)
		}
		t.Setenv(variable, "")
	}
}

func TestScreenFilterICCProfileEncodesFilterAndIsDeterministic(t *testing.T) {
	invert, _ := screenFilterPresetSettings("invert")
	invert = normalizeScreenFilterSettings(invert)
	profile := buildScreenFilterICC(invert)
	if !bytes.Equal(profile, buildScreenFilterICC(invert)) {
		t.Fatalf("el perfil ICC debe ser determinista")
	}
	tags := parseICCTags(t, profile)
	lut := tags["B2A1"]
	headerSize := 52
	clutOffset := headerSize + 3*iccInputEntries*2
	// Nodo (r=0.5, g=0.25, b=0.75) con CLUT ordenado c0 lento, c2 rápido.
	r := iccGridPoints / 2
	g := (iccGridPoints - 1) / 4
	b := (3 * (iccGridPoints - 1)) / 4
	index := r*iccGridPoints*iccGridPoints + g*iccGridPoints + b
	node := clutOffset + index*6
	channels := [3]float64{}
	for i := 0; i < 3; i++ {
		channels[i] = float64(binary.BigEndian.Uint16(lut[node+i*2:node+i*2+2])) / 65535.0
	}
	if channels[0] < 0.45 || channels[0] > 0.55 || channels[1] < 0.70 || channels[1] > 0.80 ||
		channels[2] < 0.20 || channels[2] > 0.30 {
		t.Fatalf("nodo CLUT de invert inesperado: %v", channels)
	}

	near := func(got, want float64) bool {
		diff := got - want
		return diff > -1e-9 && diff < 1e-9
	}
	idR, idG, idB := screenFilterColor(0.8, 0.2, 0.3, defaultScreenFilterSettings())
	if !near(idR, 0.8) || !near(idG, 0.2) || !near(idB, 0.3) {
		t.Fatalf("filtro neutro alterado: %v %v %v", idR, idG, idB)
	}
	ir, ig, ib := screenFilterColor(0.8, 0.2, 0.3, invert)
	if !near(ir, 0.2) || !near(ig, 0.8) || !near(ib, 0.7) {
		t.Fatalf("invert = %v %v %v, want 0.2 0.8 0.7", ir, ig, ib)
	}
}

func wantDefaultsStruct() screenFilterSettings {
	return defaultScreenFilterSettings()
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}
