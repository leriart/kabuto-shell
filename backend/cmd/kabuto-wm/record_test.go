package main

import (
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"

	"kabuto/backend/internal/kdeutil"
)

const fakeRecordFlatpak = `#!/bin/sh
if [ "$1" = "info" ]; then
  exit 0
fi
printf '%s\n' "$$" > "$FAKE_FLATPAK_PID"
trap 'exit 0' INT TERM
while :; do /bin/sleep 1; done
`

func findSleepBinary(t *testing.T) string {
	t.Helper()
	path, err := exec.LookPath("sleep")
	if err != nil {
		path = "/bin/sleep"
	}
	if _, err := os.Stat(path); err != nil {
		t.Skip("sleep no está disponible para la prueba")
	}
	return path
}

// spawnFakeProcess lanza un proceso propio del test en su propia sesión con
// argv[0] falso para simular un grabador o ffmpeg sin tocar procesos ajenos.
func spawnFakeProcess(t *testing.T, sleepBin, argv0 string) (int, uint64) {
	t.Helper()
	cmd := exec.Command(sleepBin, "30")
	cmd.Args[0] = argv0
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		t.Fatalf("no se pudo lanzar el proceso falso: %v", err)
	}
	pid := cmd.Process.Pid
	t.Cleanup(func() {
		_ = syscall.Kill(-pid, syscall.SIGKILL)
		_ = cmd.Wait()
	})
	// cmd.Start() vuelve antes de que el hijo termine execve: /proc/<pid>/cmdline
	// puede estar vacío durante unos instantes y las validaciones de cmdline
	// fallarían de forma intermitente.
	for deadline := time.Now().Add(2 * time.Second); time.Now().Before(deadline); {
		if args, err := recordCmdline(pid); err == nil && len(args) > 0 {
			break
		}
		time.Sleep(5 * time.Millisecond)
	}
	stat, err := readRecordProcStat(pid)
	if err != nil {
		t.Fatalf("no se pudo leer /proc/%d/stat: %v", pid, err)
	}
	return pid, stat.startTicks
}

func validRecordState(pid int, startTicks uint64) map[string]any {
	return map[string]any{
		"backend":         recordBackendNative,
		"pid":             float64(pid),
		"pgid":            float64(pid),
		"pid_starttime":   float64(startTicks),
		"boot_id":         kdeutil.ReadBootID(),
		"started":         float64(time.Now().UnixNano()) / 1e9,
		"path":            "/tmp/falso.mp4",
		"paused":          false,
		"paused_total":    0.0,
		"audio_pid":       float64(0),
		"audio_pgid":      float64(0),
		"audio_starttime": float64(0),
	}
}

func cloneState(state map[string]any) map[string]any {
	copyState := make(map[string]any, len(state))
	for key, value := range state {
		copyState[key] = value
	}
	return copyState
}

func TestRecordLiveValidatesBootStartTimeCmdlineAndPGID(t *testing.T) {
	sleepBin := findSleepBinary(t)
	isolateIntegrationTools(t, nil)
	pid, ticks := spawnFakeProcess(t, sleepBin, "gpu-screen-recorder")
	base := validRecordState(pid, ticks)

	if !recordLive(base) {
		t.Fatalf("el estado válido debería considerarse vivo: %v", base)
	}

	mutations := []struct {
		name string
		edit func(map[string]any)
	}{
		{"boot_id distinto", func(state map[string]any) { state["boot_id"] = "otro-boot" }},
		{"boot_id ausente", func(state map[string]any) { delete(state, "boot_id") }},
		{"pid_starttime distinto", func(state map[string]any) { state["pid_starttime"] = float64(ticks + 1) }},
		{"pid_starttime ausente", func(state map[string]any) { delete(state, "pid_starttime") }},
		{"pgid 1", func(state map[string]any) { state["pgid"] = float64(1) }},
		{"pgid 0", func(state map[string]any) { state["pgid"] = float64(0) }},
		{"backend spectacle con cmdline gpu", func(state map[string]any) { state["backend"] = recordBackendSpectacle }},
		{"comando desconocido", func(state map[string]any) { state["backend"] = "otro" }},
		{"inicio demasiado antiguo", func(state map[string]any) {
			state["started"] = float64(time.Now().UnixNano())/1e9 - 60
		}},
		{"inicio futuro", func(state map[string]any) {
			state["started"] = float64(time.Now().UnixNano())/1e9 + 60
		}},
	}
	for _, tc := range mutations {
		t.Run(tc.name, func(t *testing.T) {
			state := cloneState(base)
			tc.edit(state)
			if recordLive(state) {
				t.Fatalf("recordLive debería rechazar el estado: %v", state)
			}
			if !pidAlive(pid) {
				t.Fatalf("la verificación no debe enviar señales al proceso")
			}
		})
	}
}

func TestRecordLiveAudioValidatesFFmpeg(t *testing.T) {
	sleepBin := findSleepBinary(t)
	isolateIntegrationTools(t, nil)
	pid, ticks := spawnFakeProcess(t, sleepBin, "ffmpeg")
	state := map[string]any{
		"boot_id":         kdeutil.ReadBootID(),
		"started":         float64(time.Now().UnixNano()) / 1e9,
		"audio_pid":       float64(pid),
		"audio_pgid":      float64(pid),
		"audio_starttime": float64(ticks),
	}
	if audioPID, audioPGID := recordLiveAudio(state); audioPID != pid || audioPGID != pid {
		t.Fatalf("audio válido no reconocido: pid=%d pgid=%d", audioPID, audioPGID)
	}
	state["audio_pgid"] = float64(1)
	if audioPID, _ := recordLiveAudio(state); audioPID != 0 {
		t.Fatalf("audio con pgid<=1 no debe aceptarse")
	}
	state["audio_pgid"] = float64(pid)
	state["audio_starttime"] = float64(ticks + 5)
	if audioPID, _ := recordLiveAudio(state); audioPID != 0 {
		t.Fatalf("audio con starttime incorrecto no debe aceptarse")
	}
}

func TestRecordStatusClearsStaleStateWithoutSignaling(t *testing.T) {
	sleepBin := findSleepBinary(t)
	isolateIntegrationTools(t, nil)
	pid, ticks := spawnFakeProcess(t, sleepBin, "sleep")
	state := validRecordState(pid, ticks)
	if err := writeRecordState(state); err != nil {
		t.Fatalf("no se pudo escribir el estado: %v", err)
	}

	code, stdout, stderr := captureRun(t, "record", "status")
	if code != 0 {
		t.Fatalf("record status = %d, stderr=%q", code, stderr)
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatalf("salida no JSON: %q: %v", stdout, err)
	}
	if doc["recording"] != false {
		t.Fatalf("la grabación obsoleta no debería figurar viva: %v", doc)
	}
	if _, err := os.Stat(recordStatePath()); !os.IsNotExist(err) {
		t.Fatalf("el estado obsoleto debería limpiarse: %v", err)
	}
	if !pidAlive(pid) {
		t.Fatalf("status no debe señalar al proceso ajeno")
	}

	// Incluso un stop sobre un estado obsoleto no debe señalar al proceso.
	if err := writeRecordState(state); err != nil {
		t.Fatalf("no se pudo reescribir el estado: %v", err)
	}
	code, stdout, stderr = captureRun(t, "record", "stop")
	if code != 0 {
		t.Fatalf("record stop = %d, stderr=%q", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil || doc["recording"] != false {
		t.Fatalf("stop obsoleto inesperado: stdout=%q err=%v", stdout, err)
	}
	if _, err := os.Stat(recordStatePath()); !os.IsNotExist(err) {
		t.Fatalf("el estado obsoleto debería limpiarse en stop: %v", err)
	}
	if !pidAlive(pid) {
		t.Fatalf("stop no debe señalar al proceso ajeno")
	}
}

func TestRecordStatusCleansOrphanAudioProcess(t *testing.T) {
	sleepBin := findSleepBinary(t)
	isolateIntegrationTools(t, nil)
	mainPID, mainTicks := spawnFakeProcess(t, sleepBin, "sleep")
	audioPID, audioTicks := spawnFakeProcess(t, sleepBin, "ffmpeg")
	state := validRecordState(mainPID, mainTicks)
	state["audio_pid"] = float64(audioPID)
	state["audio_pgid"] = float64(audioPID)
	state["audio_starttime"] = float64(audioTicks)
	if err := writeRecordState(state); err != nil {
		t.Fatalf("no se pudo escribir el estado: %v", err)
	}

	code, stdout, stderr := captureRun(t, "record", "status")
	if code != 0 {
		t.Fatalf("record status = %d, stderr=%q", code, stderr)
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil || doc["recording"] != false {
		t.Fatalf("status inesperado: stdout=%q err=%v", stdout, err)
	}
	stopped := false
	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		stat, serr := readRecordProcStat(audioPID)
		if serr != nil || stat.state == "Z" || stat.state == "X" || !pidAlive(audioPID) {
			stopped = true
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	if !stopped {
		t.Fatalf("el ffmpeg huérfano del estado obsoleto sigue vivo")
	}
	if !pidAlive(mainPID) {
		t.Fatalf("limpiar un estado obsoleto no debe señalar al proceso principal ajeno")
	}
}

func TestRecordStopRejectsInvalidPGIDWithoutSignaling(t *testing.T) {
	sleepBin := findSleepBinary(t)
	isolateIntegrationTools(t, nil)
	pid, ticks := spawnFakeProcess(t, sleepBin, "gpu-screen-recorder")
	state := validRecordState(pid, ticks)
	state["pgid"] = float64(1)
	if err := writeRecordState(state); err != nil {
		t.Fatalf("no se pudo escribir el estado: %v", err)
	}

	code, _, stderr := captureRun(t, "record", "stop")
	if code != 0 {
		t.Fatalf("record stop = %d, stderr=%q", code, stderr)
	}
	if !pidAlive(pid) {
		t.Fatalf("pgid<=1 debe rechazarse sin enviar señales")
	}
}

func TestRecordSignalRejectsInvalidPGID(t *testing.T) {
	sleepBin := findSleepBinary(t)
	pid, _ := spawnFakeProcess(t, sleepBin, "gpu-screen-recorder")
	recordSignal(pid, 1, syscall.SIGTERM)
	recordSignal(pid, 0, syscall.SIGTERM)
	time.Sleep(100 * time.Millisecond)
	if !pidAlive(pid) {
		t.Fatalf("recordSignal no debe señalar con pgid<=1")
	}
}

func TestWriteRecordStateReturnsError(t *testing.T) {
	isolateIntegrationTools(t, nil)
	statePath := recordStatePath()
	if err := os.MkdirAll(statePath, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(statePath, "marca"), []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := writeRecordState(map[string]any{"pid": 1}); err == nil {
		t.Fatalf("writeRecordState debería devolver error si no puede renombrar")
	}
}

func TestRecordStartWriteFailureTerminatesSpawnedProcess(t *testing.T) {
	isolateIntegrationTools(t, map[string]string{
		"flatpak": fakeRecordFlatpak,
	})
	pidFile := filepath.Join(filepath.Dir(recordLogPath()), "flatpak.pid")
	t.Setenv("FAKE_FLATPAK_PID", pidFile)
	statePath := recordStatePath()
	if err := os.MkdirAll(statePath, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(statePath, "marca"), []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}

	code, stdout, stderr := captureRun(t, "record", "start")
	if code != 1 {
		t.Fatalf("record start = %d, stdout=%q stderr=%q", code, stdout, stderr)
	}
	if !strings.Contains(stderr, "no se pudo guardar el estado") {
		t.Fatalf("falta el error de estado en stderr: %q", stderr)
	}
	if strings.TrimSpace(stdout) != "" {
		t.Fatalf("no debe responder ok si falló el estado: %q", stdout)
	}
	raw, err := os.ReadFile(pidFile)
	if err != nil {
		t.Fatalf("el grabador falso no llegó a arrancar: %v", err)
	}
	pid, err := strconv.Atoi(strings.TrimSpace(string(raw)))
	if err != nil {
		t.Fatalf("pid inválido en %q: %v", raw, err)
	}
	deadline := time.Now().Add(4 * time.Second)
	for time.Now().Before(deadline) && pidAlive(pid) {
		time.Sleep(100 * time.Millisecond)
	}
	if pidAlive(pid) {
		t.Fatalf("el proceso huérfano %d no se terminó tras fallar el estado", pid)
	}
}

func TestRecordStartStoresBootIDAndStartTimeAndStops(t *testing.T) {
	isolateIntegrationTools(t, map[string]string{
		"flatpak": fakeRecordFlatpak,
	})
	pidFile := filepath.Join(filepath.Dir(recordLogPath()), "flatpak.pid")
	if err := os.MkdirAll(filepath.Dir(pidFile), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("FAKE_FLATPAK_PID", pidFile)

	code, stdout, stderr := captureRun(t, "record", "start")
	if code != 0 {
		t.Fatalf("record start = %d, stderr=%q", code, stderr)
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil || doc["recording"] != true {
		t.Fatalf("salida start inválida: %q err=%v", stdout, err)
	}
	state, err := kdeutil.ReadJSONMap(recordStatePath())
	if err != nil {
		t.Fatalf("no se pudo leer record.json: %v", err)
	}
	if state["boot_id"] != kdeutil.ReadBootID() || state["boot_id"] == "" {
		t.Fatalf("boot_id ausente o incorrecto: %v", state["boot_id"])
	}
	if uintValue(state["pid_starttime"]) == 0 {
		t.Fatalf("pid_starttime ausente: %v", state["pid_starttime"])
	}
	if intValue(state["pgid"]) <= 1 {
		t.Fatalf("pgid inválido: %v", state["pgid"])
	}
	if !recordLive(state) {
		t.Fatalf("el estado recién creado debería estar vivo: %v", state)
	}

	code, stdout, stderr = captureRun(t, "record", "stop")
	if code != 0 {
		t.Fatalf("record stop = %d, stderr=%q", code, stderr)
	}
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil || doc["recording"] != false {
		t.Fatalf("salida stop inválida: %q err=%v", stdout, err)
	}
	if _, err := os.Stat(recordStatePath()); !os.IsNotExist(err) {
		t.Fatalf("record.json debería borrarse al parar: %v", err)
	}
}

func TestRecordLockIsExclusiveAndNextToState(t *testing.T) {
	isolateIntegrationTools(t, nil)
	if filepath.Dir(recordLockPath()) != filepath.Dir(recordStatePath()) {
		t.Fatalf("record.lock debe estar junto a record.json")
	}
	lock, err := acquireRecordLock()
	if err != nil {
		t.Fatalf("no se pudo adquirir el bloqueo: %v", err)
	}
	second, err := os.OpenFile(recordLockPath(), os.O_CREATE|os.O_RDWR, 0o644)
	if err != nil {
		releaseRecordLock(lock)
		t.Fatal(err)
	}
	err = syscall.Flock(int(second.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
	_ = second.Close()
	if err == nil {
		releaseRecordLock(lock)
		t.Fatalf("el segundo flock exclusivo no debería concederse")
	}
	releaseRecordLock(lock)
	lock, err = acquireRecordLock()
	if err != nil {
		t.Fatalf("el bloqueo debería liberarse: %v", err)
	}
	releaseRecordLock(lock)
}
