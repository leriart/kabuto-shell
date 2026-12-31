package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"math"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"

	"kabuto/backend/internal/kdeutil"
)

const (
	recordApp              = "com.dec05eba.gpu_screen_recorder"
	recordCommand          = "gpu-screen-recorder"
	recordBackendSpectacle = "spectacle"
	recordBackendFlatpak   = "flatpak"
	recordBackendNative    = "native"
)

var recordOptionValues = map[string][]string{
	"resolution": {"native", "1080p", "720p"},
	"fps":        {"30", "60"},
	"cursor":     {"yes", "no"},
	"codec":      {"h264", "hevc", "vp9", "av1"},
	"audio":      {"system", "microphone", "none"},
}

var recordOptionDefaults = map[string]string{
	"resolution": "native",
	"fps":        "60",
	"cursor":     "yes",
	"codec":      "h264",
	"audio":      "system",
}

func recordStatePath() string {
	return filepath.Join(kdeutil.CacheHome(), "kabuto", "record.json")
}

func recordLockPath() string {
	return filepath.Join(filepath.Dir(recordStatePath()), "record.lock")
}

func recordSocketPath() string {
	return strings.TrimSuffix(recordStatePath(), filepath.Ext(recordStatePath())) + ".sock"
}

func recordSettingsPath() string {
	return filepath.Join(kdeutil.ConfigHome(), "kabuto", "record.json")
}

// Audio temporal de la grabación (WAV) que se mezcla en el vídeo al parar.
func recordAudioPath() string {
	return filepath.Join(filepath.Dir(recordStatePath()), "record-audio.wav")
}

// Registro de diagnóstico de la grabación (no se muestra como error en la UI).
func recordLogPath() string {
	return filepath.Join(filepath.Dir(recordStatePath()), "record.log")
}

func recordLog(format string, args ...any) {
	path := recordLogPath()
	_ = os.MkdirAll(filepath.Dir(path), 0o755)
	file, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		return
	}
	defer file.Close()
	_, _ = fmt.Fprintf(file, "%s %s\n", time.Now().Format(time.RFC3339),
		fmt.Sprintf(format, args...))
}

func contains(list []string, value string) bool {
	for _, item := range list {
		if item == value {
			return true
		}
	}
	return false
}

func recordOptions() map[string]string {
	options := map[string]string{}
	for key, value := range recordOptionDefaults {
		options[key] = value
	}
	stored, err := kdeutil.ReadJSONMap(recordSettingsPath())
	if err != nil {
		return options
	}
	for key, allowed := range recordOptionValues {
		if value, ok := stored[key].(string); ok && contains(allowed, value) {
			options[key] = value
		}
	}
	return options
}

func recordFlatpakAppInstalled() bool {
	flatpak := kdeutil.Which("flatpak")
	if flatpak == "" {
		return false
	}
	res := kdeutil.RunTimeout(2*time.Second, flatpak, "info", recordApp)
	return res.Code == 0
}

func recordBackend() string {
	// GPU Screen Recorder respeta resolución/FPS/códec/audio; Spectacle es
	// sólo el respaldo cuando no está instalado. Se acepta tanto el Flatpak
	// como el binario nativo (Arch/Fedora/compilado a mano).
	if recordFlatpakAppInstalled() {
		return recordBackendFlatpak
	}
	if kdeutil.Which(recordCommand) != "" {
		return recordBackendNative
	}
	if kdeutil.Which("spectacle") != "" {
		return recordBackendSpectacle
	}
	return ""
}

func recordSettingsPayload() map[string]any {
	options := recordOptions()
	backend := recordBackend()
	payload := map[string]any{
		"available": backend != "",
		"backend":   backend,
	}
	for key, value := range options {
		payload[key] = value
	}
	return payload
}

func recordCloseOverlays() {
	ipc := kdeutil.Which("kabuto-shell-ipc")
	if ipc == "" {
		return
	}
	_ = kdeutil.RunTimeout(time.Second, ipc, "overlays", "close")
	time.Sleep(120 * time.Millisecond)
}

func recordSettings() int {
	kdeutil.PrintJSON(recordSettingsPayload())
	return 0
}

func recordSet(key, value string) int {
	allowed, ok := recordOptionValues[key]
	if !ok {
		fmt.Fprintf(os.Stderr, "record: opción desconocida: %s\n", key)
		return 2
	}
	if !contains(allowed, value) {
		fmt.Fprintf(os.Stderr, "record: valor inválido para %s: %s\n", key, value)
		return 2
	}
	options := recordOptions()
	options[key] = value
	payload := map[string]any{}
	for k, v := range options {
		payload[k] = v
	}
	if err := kdeutil.WriteJSON(recordSettingsPath(), payload); err != nil {
		fmt.Fprintf(os.Stderr, "record: no se pudo guardar la configuración: %v\n", err)
		return 1
	}
	kdeutil.PrintJSON(recordSettingsPayload())
	return 0
}

func readRecordState() map[string]any {
	data, err := kdeutil.ReadJSONMap(recordStatePath())
	if err != nil {
		return nil
	}
	return data
}

func writeRecordState(state map[string]any) error {
	return kdeutil.WriteJSON(recordStatePath(), state)
}

func acquireRecordLock() (*os.File, error) {
	path := recordLockPath()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return nil, err
	}
	file, err := os.OpenFile(path, os.O_CREATE|os.O_RDWR, 0o644)
	if err != nil {
		return nil, err
	}
	if err := syscall.Flock(int(file.Fd()), syscall.LOCK_EX); err != nil {
		_ = file.Close()
		return nil, err
	}
	return file, nil
}

func releaseRecordLock(file *os.File) {
	if file == nil {
		return
	}
	_ = syscall.Flock(int(file.Fd()), syscall.LOCK_UN)
	_ = file.Close()
}

func withRecordLock(action func() int) int {
	lock, err := acquireRecordLock()
	if err != nil {
		fmt.Fprintf(os.Stderr, "record: no se pudo bloquear el estado: %v\n", err)
		return 1
	}
	defer releaseRecordLock(lock)
	return action()
}

func clearRecordState() {
	_ = os.Remove(recordStatePath())
	_ = os.Remove(recordSocketPath())
	_ = os.Remove(recordAudioPath())
}

// discardRecordState limpia un estado obsoleto sin tocar el proceso principal
// (puede pertenecer ya a otra app), pero sí termina el ffmpeg de audio que
// este estado dejó vivo para que no siga grabando sobre un WAV desenlazado.
func discardRecordState(state map[string]any) {
	if audioPID, audioPGID := recordLiveAudio(state); audioPID > 0 {
		recordTerminate(audioPID, audioPGID, time.Second)
	}
	clearRecordState()
}

func pidAlive(pid int) bool {
	if pid <= 0 {
		return false
	}
	err := syscall.Kill(pid, 0)
	return err == nil || err == syscall.EPERM
}

type recordProcStat struct {
	state      string
	startTicks uint64
}

func readRecordProcStat(pid int) (recordProcStat, error) {
	if pid <= 1 {
		return recordProcStat{}, fmt.Errorf("pid inválido: %d", pid)
	}
	raw, err := os.ReadFile(fmt.Sprintf("/proc/%d/stat", pid))
	if err != nil {
		return recordProcStat{}, err
	}
	text := string(raw)
	closing := strings.LastIndex(text, ")")
	if closing < 0 || closing+2 > len(text) {
		return recordProcStat{}, fmt.Errorf("stat inválido")
	}
	fields := strings.Fields(text[closing+2:])
	// Tras el campo 2 (comm) quedan state(3), ppid(4)... starttime(22).
	if len(fields) < 20 {
		return recordProcStat{}, fmt.Errorf("stat incompleto")
	}
	ticks, err := strconv.ParseUint(fields[19], 10, 64)
	if err != nil {
		return recordProcStat{}, err
	}
	return recordProcStat{state: fields[0], startTicks: ticks}, nil
}

func recordCmdline(pid int) ([]string, error) {
	if pid <= 1 {
		return nil, fmt.Errorf("pid inválido: %d", pid)
	}
	raw, err := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", pid))
	if err != nil {
		return nil, err
	}
	if len(raw) == 0 {
		return nil, fmt.Errorf("cmdline vacío")
	}
	trimmed := strings.TrimRight(string(raw), "\x00")
	return strings.Split(trimmed, "\x00"), nil
}

func recordCmdlineMatches(pid int, expected string) bool {
	if expected == "" {
		return false
	}
	args, err := recordCmdline(pid)
	if err != nil {
		return false
	}
	needle := strings.ToLower(expected)
	for _, arg := range args {
		if strings.Contains(strings.ToLower(arg), needle) {
			return true
		}
	}
	return false
}

// Inicio aproximado del proceso en segundos epoch usando /proc/uptime y el
// starttime de /proc/<pid>/stat (USER_HZ = 100 en Linux).
func recordProcessStartEpoch(startTicks uint64) (float64, bool) {
	raw, err := os.ReadFile("/proc/uptime")
	if err != nil {
		return 0, false
	}
	fields := strings.Fields(string(raw))
	if len(fields) < 1 {
		return 0, false
	}
	uptime, err := strconv.ParseFloat(fields[0], 64)
	if err != nil {
		return 0, false
	}
	age := uptime - float64(startTicks)/100.0
	if age < 0 {
		age = 0
	}
	now := float64(time.Now().UnixNano()) / 1e9
	return now - age, true
}

const (
	recordStartSkewFuture = 2.0
	recordStartSkewPast   = 15.0
)

func recordProcessValid(pid int, storedStart uint64, expectedCmd string, started float64) bool {
	if pid <= 1 || storedStart == 0 || expectedCmd == "" || started <= 0 {
		return false
	}
	stat, err := readRecordProcStat(pid)
	if err != nil || stat.state == "Z" || stat.state == "X" {
		return false
	}
	if stat.startTicks != storedStart {
		return false
	}
	if !recordCmdlineMatches(pid, expectedCmd) {
		return false
	}
	processEpoch, ok := recordProcessStartEpoch(storedStart)
	if !ok {
		return false
	}
	if processEpoch > started+recordStartSkewFuture {
		return false
	}
	if started-processEpoch > recordStartSkewPast {
		return false
	}
	return true
}

func recordExpectedCommand(backend string) string {
	switch backend {
	case recordBackendSpectacle:
		return "spectacle"
	case recordBackendFlatpak, recordBackendNative:
		return "gpu-screen-recorder"
	default:
		return ""
	}
}

func recordStateBootMatches(state map[string]any) bool {
	if state == nil {
		return false
	}
	current := kdeutil.ReadBootID()
	if current == "" {
		return false
	}
	stored, _ := state["boot_id"].(string)
	return stored != "" && stored == current
}

func recordStateMainProcessValid(state map[string]any) bool {
	if state == nil || !recordStateBootMatches(state) {
		return false
	}
	pid := intValue(state["pid"])
	pgid := intValue(state["pgid"])
	if pid <= 1 || pgid <= 1 {
		return false
	}
	backend, _ := state["backend"].(string)
	return recordProcessValid(pid, uintValue(state["pid_starttime"]),
		recordExpectedCommand(backend), floatValue(state["started"]))
}

func recordStateAudioProcessValid(state map[string]any, pid, pgid int) bool {
	if state == nil || pid <= 1 || pgid <= 1 || !recordStateBootMatches(state) {
		return false
	}
	return recordProcessValid(pid, uintValue(state["audio_starttime"]), "ffmpeg",
		floatValue(state["started"]))
}

func recordLive(state map[string]any) bool {
	return recordStateMainProcessValid(state)
}

func recordLiveAudio(state map[string]any) (int, int) {
	pid := intValue(state["audio_pid"])
	pgid := intValue(state["audio_pgid"])
	if pid <= 1 || !recordStateAudioProcessValid(state, pid, pgid) {
		return 0, 0
	}
	return pid, pgid
}

func uintValue(value any) uint64 {
	switch typed := value.(type) {
	case float64:
		if typed < 0 {
			return 0
		}
		return uint64(typed)
	case int:
		if typed < 0 {
			return 0
		}
		return uint64(typed)
	case int64:
		if typed < 0 {
			return 0
		}
		return uint64(typed)
	case uint64:
		return typed
	case json.Number:
		n, err := typed.Int64()
		if err != nil || n < 0 {
			return 0
		}
		return uint64(n)
	case string:
		n, err := strconv.ParseUint(strings.TrimSpace(typed), 10, 64)
		if err != nil {
			return 0
		}
		return n
	default:
		return 0
	}
}

func intValue(value any) int {
	switch typed := value.(type) {
	case float64:
		return int(typed)
	case int:
		return typed
	case int64:
		return int(typed)
	case json.Number:
		n, _ := typed.Int64()
		return int(n)
	default:
		return 0
	}
}

func floatValue(value any) float64 {
	switch typed := value.(type) {
	case float64:
		return typed
	case int:
		return float64(typed)
	case json.Number:
		f, _ := typed.Float64()
		return f
	default:
		return 0
	}
}

func recordOutput() string {
	output := activeOutput()
	if output == "" {
		return "portal"
	}
	return output
}

func recordOptionFlags(options map[string]string) []string {
	flags := []string{}
	switch options["resolution"] {
	case "1080p":
		flags = append(flags, "-s", "1920x1080")
	case "720p":
		flags = append(flags, "-s", "1280x720")
	}
	flags = append(flags, "-f", options["fps"], "-cursor", options["cursor"], "-k", options["codec"])
	switch options["audio"] {
	case "system":
		flags = append(flags, "-a", "default_output", "-ac", "aac")
	case "microphone":
		flags = append(flags, "-a", "default_input", "-ac", "aac")
	}
	return flags
}

func recordGpuArgs(output, path, socketPath string) []string {
	args := []string{"-w", output}
	args = append(args, recordOptionFlags(recordOptions())...)
	args = append(args, "-ipc", socketPath, "-o", path)
	return args
}

func recordFlatpakCommand(output, path, socketPath string) ([]string, bool) {
	flatpak := kdeutil.Which("flatpak")
	if flatpak == "" {
		return nil, false
	}
	args := []string{"run", "--command=gpu-screen-recorder", recordApp}
	args = append(args, recordGpuArgs(output, path, socketPath)...)
	return append([]string{flatpak}, args...), true
}

func recordNativeCommand(output, path, socketPath string) ([]string, bool) {
	bin := kdeutil.Which(recordCommand)
	if bin == "" {
		return nil, false
	}
	return append([]string{bin}, recordGpuArgs(output, path, socketPath)...), true
}

func recordGpuCommand(backend, output, path, socketPath string) ([]string, bool) {
	if backend == recordBackendNative {
		return recordNativeCommand(output, path, socketPath)
	}
	return recordFlatpakCommand(output, path, socketPath)
}

// Fuente PulseAudio/PipeWire para la captura externa de audio. Los alias
// @DEFAULT_MONITOR@ y @DEFAULT_SOURCE@ los entiende pipewire-pulse y también
// libpulse moderno; así se graba el audio del sistema o del micrófono sin
// depender de que el grabador de vídeo sepa hacerlo.
func recordAudioSource(options map[string]string) string {
	switch options["audio"] {
	case "system":
		return "@DEFAULT_MONITOR@"
	case "microphone":
		return "@DEFAULT_SOURCE@"
	default:
		return ""
	}
}

func recordAudioCaptureCommand(options map[string]string, audioPath string) ([]string, bool) {
	source := recordAudioSource(options)
	if source == "" {
		return nil, false
	}
	ffmpeg := kdeutil.Which("ffmpeg")
	if ffmpeg == "" {
		return nil, false
	}
	return []string{
		ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin", "-y",
		"-f", "pulse", "-i", source,
		"-ac", "2", "-ar", "48000", "-c:a", "pcm_s16le",
		audioPath,
	}, true
}

func recordMuxAudio(videoPath, audioPath string) bool {
	if videoPath == "" || audioPath == "" {
		return false
	}
	if videoInfo, err := os.Stat(videoPath); err != nil || videoInfo.IsDir() {
		recordLog("mux omitido: no existe el vídeo %s", videoPath)
		return false
	}
	info, err := os.Stat(audioPath)
	if err != nil || info.Size() == 0 {
		recordLog("mux omitido: audio ausente o vacío (%s)", audioPath)
		return false
	}
	ffmpeg := kdeutil.Which("ffmpeg")
	if ffmpeg == "" {
		recordLog("mux omitido: falta ffmpeg")
		return false
	}
	// La salida temporal conserva la extensión .mp4 para que ffmpeg elija el
	// contenedor correcto antes de renombrarla atómicamente sobre el vídeo.
	// Sin -shortest: con copia de vídeo, -shortest puede cortar el vídeo en el
	// siguiente keyframe cuando el audio temporal es más corto.
	tmp := strings.TrimSuffix(videoPath, filepath.Ext(videoPath)) + ".mux.mp4"
	_ = os.Remove(tmp)
	res := kdeutil.RunTimeout(90*time.Second, ffmpeg,
		"-hide_banner", "-loglevel", "error", "-nostdin", "-y",
		"-i", videoPath, "-i", audioPath,
		"-map", "0:v:0", "-map", "1:a:0",
		"-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
		"-movflags", "+faststart", tmp)
	if res.Code != 0 {
		_ = os.Remove(tmp)
		recordLog("mux falló: %s", strings.TrimSpace(res.Stderr))
		return false
	}
	if stat, err := os.Stat(tmp); err != nil || stat.Size() == 0 {
		_ = os.Remove(tmp)
		recordLog("mux falló: salida vacía")
		return false
	}
	if err := os.Rename(tmp, videoPath); err != nil {
		_ = os.Remove(tmp)
		recordLog("no se pudo guardar el vídeo con audio: %v", err)
		return false
	}
	recordLog("audio incrustado en %s", videoPath)
	return true
}

func recordSignal(pid, pgid int, signal syscall.Signal) {
	// Nunca enviar a -1/-0: pgid<=1 señalaría procesos ajenos.
	if pid <= 1 || pgid <= 1 {
		return
	}
	if err := syscall.Kill(-pgid, signal); err != nil {
		_ = syscall.Kill(pid, signal)
	}
}

func recordWaitGone(pid int, timeout time.Duration) bool {
	if pid <= 0 {
		return true
	}
	deadline := time.Now().Add(timeout)
	for time.Now().Before(deadline) {
		if !pidAlive(pid) {
			return true
		}
		time.Sleep(100 * time.Millisecond)
	}
	return !pidAlive(pid)
}

func recordTerminate(pid, pgid int, grace time.Duration) {
	if pid <= 0 {
		return
	}
	// Un ffmpeg pausado con SIGSTOP no atendería SIGINT: despertarlo antes.
	recordSignal(pid, pgid, syscall.SIGCONT)
	recordSignal(pid, pgid, syscall.SIGINT)
	if recordWaitGone(pid, grace) {
		return
	}
	recordSignal(pid, pgid, syscall.SIGTERM)
	if recordWaitGone(pid, time.Second) {
		return
	}
	recordSignal(pid, pgid, syscall.SIGKILL)
	recordWaitGone(pid, 500*time.Millisecond)
}

func recordWaitChildDone(cmd *exec.Cmd, timeout time.Duration) bool {
	if cmd == nil || cmd.Process == nil {
		return true
	}
	deadline := time.Now().Add(timeout)
	for {
		if processDone(cmd) {
			return true
		}
		if !time.Now().Before(deadline) {
			return processDone(cmd)
		}
		time.Sleep(100 * time.Millisecond)
	}
}

// Termina un proceso que sigue siendo hijo directo de este proceso (antes de
// Release) para poder reapearlo con Wait4 y no dejar zombis.
func recordTerminateChild(cmd *exec.Cmd, pgid int, grace time.Duration) {
	if cmd == nil || cmd.Process == nil {
		return
	}
	pid := cmd.Process.Pid
	if pgid <= 1 {
		pgid = pid
	}
	recordSignal(pid, pgid, syscall.SIGCONT)
	recordSignal(pid, pgid, syscall.SIGINT)
	if recordWaitChildDone(cmd, grace) {
		return
	}
	recordSignal(pid, pgid, syscall.SIGTERM)
	if recordWaitChildDone(cmd, time.Second) {
		return
	}
	recordSignal(pid, pgid, syscall.SIGKILL)
	recordWaitChildDone(cmd, 500*time.Millisecond)
}

func spectacleRecordCommand(path string) ([]string, bool) {
	spectacle := kdeutil.Which("spectacle")
	if spectacle == "" {
		return nil, false
	}
	return []string{spectacle, "-n", "-R", "s", "-o", path}, true
}

func spectacleSNITarget() (string, string, bool) {
	qdbus := kdeutil.FindAny("qdbus6", "qdbus")
	if qdbus == "" {
		return "", "", false
	}
	listed := kdeutil.RunTimeout(3*time.Second, qdbus, "org.kde.StatusNotifierWatcher",
		"/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher.RegisteredStatusNotifierItems")
	if listed.Code != 0 {
		return "", "", false
	}
	for _, raw := range strings.Split(listed.Stdout, "\n") {
		item := strings.TrimSpace(raw)
		if item == "" || !strings.Contains(item, "/") {
			continue
		}
		bus, rest, _ := strings.Cut(item, "/")
		itemPath := "/" + rest
		probe := kdeutil.RunTimeout(3*time.Second, qdbus, bus, itemPath, "org.kde.StatusNotifierItem.Id")
		if probe.Code == 0 && strings.TrimSpace(probe.Stdout) == "Spectacle" {
			return bus, itemPath, true
		}
	}
	return "", "", false
}

func spectacleFinish() bool {
	bus, itemPath, ok := spectacleSNITarget()
	if !ok {
		return false
	}
	if gdbus := kdeutil.Which("gdbus"); gdbus != "" {
		res := kdeutil.RunTimeout(3*time.Second, gdbus, "call", "--session", "--dest", bus,
			"--object-path", itemPath, "--method", "org.kde.StatusNotifierItem.Activate", "0", "0")
		return res.Code == 0
	}
	qdbus := kdeutil.FindAny("qdbus6", "qdbus")
	if qdbus == "" {
		return false
	}
	res := kdeutil.RunTimeout(3*time.Second, qdbus, bus, itemPath, "org.kde.StatusNotifierItem.Activate", "0", "0")
	return res.Code == 0
}

func spawnRecord(command []string) (*exec.Cmd, bool) {
	if len(command) == 0 {
		return nil, false
	}
	cmd := exec.Command(command[0], command[1:]...)
	cmd.Stdin = nil
	cmd.Stdout = nil
	cmd.Stderr = nil
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		return nil, false
	}
	return cmd, true
}

func processDone(cmd *exec.Cmd) bool {
	if cmd == nil || cmd.Process == nil {
		return true
	}
	// WNOHANG: el proceso hijo sigue siendo nuestro hasta que lo esperamos.
	var status syscall.WaitStatus
	pid, err := syscall.Wait4(cmd.Process.Pid, &status, syscall.WNOHANG, nil)
	if err != nil {
		return true
	}
	return pid == cmd.Process.Pid
}

// Para procesos ya desligados (Process.Release) sólo queda kill(pid, 0).
// Un hijo zombi de este mismo proceso aún responde a kill(0); se comprueba
// primero con la lista de hijos no esperados.
func processDoneByPid(pid int) bool {
	if pid <= 0 {
		return true
	}
	if !pidAlive(pid) {
		return true
	}
	var status syscall.WaitStatus
	waited, err := syscall.Wait4(pid, &status, syscall.WNOHANG, nil)
	if err == nil && waited == pid {
		return true
	}
	// Si sigue siendo hijo directo, Wait4 devuelve 0 cuando aún vive.
	if err == nil && waited == 0 {
		return false
	}
	return !pidAlive(pid)
}

func recordStart() int {
	return withRecordLock(recordStartLocked)
}

func recordStartLocked() int {
	previous := readRecordState()
	if recordLive(previous) {
		fmt.Fprintln(os.Stderr, "record: ya hay una grabación en curso")
		return 1
	}
	discardRecordState(previous)
	_ = os.Remove(recordLogPath())
	backend := recordBackend()
	if backend == "" {
		fmt.Fprintln(os.Stderr, "record: no hay grabador disponible (falta GPU Screen Recorder o Spectacle)")
		return 1
	}
	videos := xdgUserDir("VIDEOS", filepath.Join(kdeutil.Home(), "Videos"))
	folder := filepath.Join(videos, "Grabaciones")
	_ = os.MkdirAll(folder, 0o755)
	path := filepath.Join(folder, "Grabación from "+time.Now().Format("2006-01-02 15-04-05")+".mp4")
	socketPath := recordSocketPath()
	_ = os.Remove(socketPath)
	_ = os.MkdirAll(filepath.Dir(socketPath), 0o755)

	output := ""
	var command []string
	var ok bool
	if backend == recordBackendSpectacle {
		command, ok = spectacleRecordCommand(path)
		if !ok {
			fmt.Fprintln(os.Stderr, "record: Spectacle no está instalado")
			return 1
		}
	} else {
		output = recordOutput()
		command, ok = recordGpuCommand(backend, output, path, socketPath)
		if !ok {
			fmt.Fprintln(os.Stderr, "record: no se pudo preparar GPU Screen Recorder")
			return 1
		}
	}
	// El menú o el reloj abiertos no deben salir en el vídeo: se cierran los
	// overlays de la shell y se deja respirar el fundido antes de capturar.
	recordCloseOverlays()
	cmd, ok := spawnRecord(command)
	if !ok {
		fmt.Fprintln(os.Stderr, "record: no se pudo iniciar el grabador")
		return 1
	}
	audioPath := recordAudioPath()
	audioPID := 0
	audioPGID := 0
	audioStartTicks := uint64(0)
	audioSource := ""
	audioStarted := false
	if backend == recordBackendSpectacle {
		// Spectacle < 6.8 no graba audio: se captura en paralelo con ffmpeg
		// (PulseAudio/PipeWire) y se mezcla en el MP4 al detener. Si no hay
		// ffmpeg se sigue grabando el vídeo sin audio.
		_ = os.Remove(audioPath)
		// Esperar a que Spectacle cree el archivo de vídeo antes de arrancar
		// la captura de audio: así el audio no empieza segundos antes que el
		// vídeo (Spectacle tarda en arrancar el pipeline de grabación).
		ready := false
		deadline := time.Now().Add(5 * time.Second)
		for time.Now().Before(deadline) {
			if info, err := os.Stat(path); err == nil && !info.IsDir() {
				ready = true
				break
			}
			if processDone(cmd) {
				break
			}
			time.Sleep(100 * time.Millisecond)
		}
		if !processDone(cmd) {
			if !ready {
				time.Sleep(500 * time.Millisecond)
			}
			options := recordOptions()
			audioCommand, audioOK := recordAudioCaptureCommand(options, audioPath)
			if audioOK {
				if audioCmd, started := spawnRecord(audioCommand); started {
					audioPID = audioCmd.Process.Pid
					if group, err := syscall.Getpgid(audioPID); err == nil {
						audioPGID = group
					} else {
						audioPGID = audioPID
					}
					stat, statErr := readRecordProcStat(audioPID)
					if statErr != nil {
						recordLog("no se pudo verificar la captura de audio: %v", statErr)
						recordTerminateChild(audioCmd, audioPGID, time.Second)
						_ = audioCmd.Process.Release()
						audioPID = 0
						audioPGID = 0
						_ = os.Remove(audioPath)
					} else {
						audioStartTicks = stat.startTicks
						_ = audioCmd.Process.Release()
						audioSource = recordAudioSource(options)
						audioStarted = true
					}
				} else {
					recordLog("no se pudo iniciar la captura de audio")
				}
			} else if recordAudioSource(options) != "" {
				recordLog("captura de audio omitida: falta ffmpeg o fuente")
			}
			time.Sleep(250 * time.Millisecond)
		}
		if processDone(cmd) {
			if audioStarted {
				recordTerminate(audioPID, audioPGID, time.Second)
				_ = os.Remove(audioPath)
			}
			fmt.Fprintln(os.Stderr, "record: no se pudo iniciar Spectacle")
			return 1
		}
		// Si ffmpeg murió al arrancar (sin servidor de audio, por ejemplo),
		// se descarta la captura externa y el vídeo sigue sin audio.
		if audioStarted && processDoneByPid(audioPID) {
			recordLog("la captura de audio terminó al arrancar")
			audioStarted = false
			audioPID = 0
			audioPGID = 0
			audioSource = ""
			_ = os.Remove(audioPath)
		}
	} else {
		time.Sleep(400 * time.Millisecond)
		if processDone(cmd) && output != "portal" {
			output = "portal"
			_ = os.Remove(socketPath)
			command, ok = recordGpuCommand(backend, output, path, socketPath)
			if !ok {
				fmt.Fprintln(os.Stderr, "record: no se pudo preparar GPU Screen Recorder")
				return 1
			}
			cmd, ok = spawnRecord(command)
			if !ok {
				fmt.Fprintln(os.Stderr, "record: no se pudo iniciar GPU Screen Recorder")
				return 1
			}
			time.Sleep(400 * time.Millisecond)
		}
		if processDone(cmd) {
			fmt.Fprintln(os.Stderr, "record: no se pudo iniciar GPU Screen Recorder")
			return 1
		}
	}
	pid := cmd.Process.Pid
	pgid, err := syscall.Getpgid(pid)
	if err != nil {
		pgid = pid
	}
	if pgid <= 1 {
		pgid = pid
	}
	stat, statErr := readRecordProcStat(pid)
	if statErr != nil {
		if audioStarted {
			recordTerminate(audioPID, audioPGID, time.Second)
			_ = os.Remove(audioPath)
		}
		recordTerminateChild(cmd, pgid, time.Second)
		fmt.Fprintln(os.Stderr, "record: no se pudo verificar el proceso grabador")
		return 1
	}
	state := map[string]any{
		"backend":       backend,
		"pid":           pid,
		"pgid":          pgid,
		"pid_starttime": stat.startTicks,
		"boot_id":       kdeutil.ReadBootID(),
		"path":          path,
		"started":       time.Now().UnixNano() / 1e9,
		"output":        output,
		"socket":        socketPath,
		"paused":        false,
		"paused_total":  0.0,
	}
	if audioStarted {
		state["audio_pid"] = audioPID
		state["audio_pgid"] = audioPGID
		state["audio_starttime"] = audioStartTicks
		state["audio_path"] = audioPath
		state["audio_source"] = audioSource
	}
	if err := writeRecordState(state); err != nil {
		if audioStarted {
			recordTerminate(audioPID, audioPGID, time.Second)
			_ = os.Remove(audioPath)
		}
		recordTerminateChild(cmd, pgid, time.Second)
		clearRecordState()
		fmt.Fprintf(os.Stderr, "record: no se pudo guardar el estado: %v\n", err)
		return 1
	}
	_ = cmd.Process.Release()
	kdeutil.PrintJSON(recordStatusDocument(state))
	return 0
}

func recordStop() int {
	return withRecordLock(recordStopLocked)
}

func recordStopLocked() int {
	state := readRecordState()
	if !recordLive(state) {
		discardRecordState(state)
		kdeutil.PrintJSON(map[string]any{"recording": false})
		return 0
	}
	pid := intValue(state["pid"])
	pgid := intValue(state["pgid"])
	if pid <= 1 || pgid <= 1 {
		discardRecordState(state)
		kdeutil.PrintJSON(map[string]any{"recording": false})
		return 0
	}
	audioPID, audioPGID := recordLiveAudio(state)
	if backend, _ := state["backend"].(string); backend == recordBackendSpectacle {
		if paused, _ := state["paused"].(bool); paused {
			_ = syscall.Kill(pid, syscall.SIGCONT)
			if audioPID > 0 {
				recordSignal(audioPID, audioPGID, syscall.SIGCONT)
			}
		}
		spectacleFinish()
		deadline := time.Now().Add(12 * time.Second)
		for time.Now().Before(deadline) && pidAlive(pid) {
			time.Sleep(100 * time.Millisecond)
		}
		if pidAlive(pid) {
			recordSignal(pid, pgid, syscall.SIGTERM)
			deadline = time.Now().Add(2 * time.Second)
			for time.Now().Before(deadline) && pidAlive(pid) {
				time.Sleep(100 * time.Millisecond)
			}
		}
		if pidAlive(pid) {
			recordSignal(pid, pgid, syscall.SIGKILL)
		}
		audioPath, _ := state["audio_path"].(string)
		if audioPath == "" {
			audioPath = recordAudioPath()
		}
		if audioPID > 0 {
			recordTerminate(audioPID, audioPGID, 3*time.Second)
		}
		if videoPath, _ := state["path"].(string); videoPath != "" {
			recordMuxAudio(videoPath, audioPath)
		}
	} else {
		recordSignal(pid, pgid, syscall.SIGINT)
		deadline := time.Now().Add(5 * time.Second)
		for time.Now().Before(deadline) && pidAlive(pid) {
			time.Sleep(100 * time.Millisecond)
		}
		if pidAlive(pid) {
			recordSignal(pid, pgid, syscall.SIGTERM)
			deadline = time.Now().Add(2 * time.Second)
			for time.Now().Before(deadline) && pidAlive(pid) {
				time.Sleep(100 * time.Millisecond)
			}
		}
		if pidAlive(pid) {
			recordSignal(pid, pgid, syscall.SIGKILL)
		}
	}
	clearRecordState()
	kdeutil.PrintJSON(map[string]any{"recording": false, "path": state["path"]})
	return 0
}

func recordElapsed(state map[string]any) float64 {
	started := floatValue(state["started"])
	pausedTotal := floatValue(state["paused_total"])
	now := float64(time.Now().UnixNano()) / 1e9
	moment := now
	if paused, _ := state["paused"].(bool); paused {
		if value, ok := state["paused_at"]; ok && value != nil {
			moment = floatValue(value)
		}
	}
	elapsed := moment - started - pausedTotal
	if elapsed < 0 {
		return 0
	}
	return elapsed
}

func round2(value float64) float64 {
	return math.Round(value*100) / 100
}

func recordStatusDocument(state map[string]any) map[string]any {
	paused, _ := state["paused"].(bool)
	return map[string]any{
		"recording": true,
		"pid":       state["pid"],
		"path":      state["path"],
		"started":   state["started"],
		"paused":    paused,
		"elapsed":   round2(recordElapsed(state)),
	}
}

func recordIPC(state map[string]any, name string, data any) bool {
	socketPath, _ := state["socket"].(string)
	if socketPath == "" {
		return false
	}
	deadline := time.Now().Add(time.Second)
	var conn net.Conn
	var err error
	for {
		conn, err = net.DialTimeout("unix", socketPath, 500*time.Millisecond)
		if err == nil {
			break
		}
		if time.Now().After(deadline) {
			return false
		}
		time.Sleep(50 * time.Millisecond)
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(2 * time.Second))
	request := map[string]any{"id": 1, "name": name}
	if data != nil {
		request["data"] = data
	}
	raw, _ := json.Marshal(request)
	if _, err := conn.Write(append(raw, '\n')); err != nil {
		return false
	}
	reader := bufio.NewReader(conn)
	line, err := reader.ReadString('\n')
	if err != nil && line == "" {
		return false
	}
	var reply map[string]any
	if json.Unmarshal([]byte(line), &reply) != nil {
		return false
	}
	result, _ := reply["result"].(string)
	return result == "ok"
}

func recordPause() int {
	return withRecordLock(recordPauseLocked)
}

func recordPauseLocked() int {
	state := readRecordState()
	if !recordLive(state) {
		discardRecordState(state)
		fmt.Fprintln(os.Stderr, "record: no hay grabación en curso")
		return 1
	}
	if paused, _ := state["paused"].(bool); paused {
		kdeutil.PrintJSON(recordStatusDocument(state))
		return 0
	}
	pid := intValue(state["pid"])
	if backend, _ := state["backend"].(string); backend == recordBackendSpectacle {
		if err := syscall.Kill(pid, syscall.SIGSTOP); err != nil {
			fmt.Fprintln(os.Stderr, "record: no se pudo pausar la grabación")
			return 1
		}
		if audioPID, audioPGID := recordLiveAudio(state); audioPID > 0 {
			recordSignal(audioPID, audioPGID, syscall.SIGSTOP)
		}
	} else if !recordIPC(state, "set-paused", true) {
		fmt.Fprintln(os.Stderr, "record: no se pudo pausar la grabación")
		return 1
	}
	state["paused"] = true
	state["paused_at"] = float64(time.Now().UnixNano()) / 1e9
	if err := writeRecordState(state); err != nil {
		fmt.Fprintf(os.Stderr, "record: no se pudo guardar el estado: %v\n", err)
		return 1
	}
	kdeutil.PrintJSON(recordStatusDocument(state))
	return 0
}

func recordResume() int {
	return withRecordLock(recordResumeLocked)
}

func recordResumeLocked() int {
	state := readRecordState()
	if !recordLive(state) {
		discardRecordState(state)
		fmt.Fprintln(os.Stderr, "record: no hay grabación en curso")
		return 1
	}
	if paused, _ := state["paused"].(bool); !paused {
		kdeutil.PrintJSON(recordStatusDocument(state))
		return 0
	}
	pid := intValue(state["pid"])
	if backend, _ := state["backend"].(string); backend == recordBackendSpectacle {
		if err := syscall.Kill(pid, syscall.SIGCONT); err != nil {
			fmt.Fprintln(os.Stderr, "record: no se pudo reanudar la grabación")
			return 1
		}
		if audioPID, audioPGID := recordLiveAudio(state); audioPID > 0 {
			recordSignal(audioPID, audioPGID, syscall.SIGCONT)
		}
	} else if !recordIPC(state, "set-paused", false) {
		fmt.Fprintln(os.Stderr, "record: no se pudo reanudar la grabación")
		return 1
	}
	pausedAt := floatValue(state["paused_at"])
	if pausedAt == 0 {
		pausedAt = float64(time.Now().UnixNano()) / 1e9
	}
	pausedTotal := floatValue(state["paused_total"])
	now := float64(time.Now().UnixNano()) / 1e9
	if now > pausedAt {
		pausedTotal += now - pausedAt
	}
	state["paused_total"] = pausedTotal
	delete(state, "paused_at")
	state["paused"] = false
	if err := writeRecordState(state); err != nil {
		fmt.Fprintf(os.Stderr, "record: no se pudo guardar el estado: %v\n", err)
		return 1
	}
	kdeutil.PrintJSON(recordStatusDocument(state))
	return 0
}

func recordStatus() int {
	return withRecordLock(recordStatusLocked)
}

func recordStatusLocked() int {
	state := readRecordState()
	if !recordLive(state) {
		discardRecordState(state)
		kdeutil.PrintJSON(map[string]any{"recording": false})
		return 0
	}
	kdeutil.PrintJSON(recordStatusDocument(state))
	return 0
}

// parsePid se usa en pruebas manuales; mantiene strconv importado.
var _ = strconv.Atoi
