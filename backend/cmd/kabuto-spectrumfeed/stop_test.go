package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"
)

// Los tests de stop nunca matan procesos ajenos: o bien el pid está muerto,
// o bien /proc y las señales son falsos inyectables, o bien el proceso es un
// hijo efímero lanzado por el propio test.

func writePidFileForTest(t *testing.T, datadir string, pid int) string {
	t.Helper()
	path := pidFilePath(datadir)
	if err := os.WriteFile(path, []byte(strconv.Itoa(pid)+"\n"), 0o644); err != nil {
		t.Fatalf("escribir pidfile: %v", err)
	}
	return path
}

func installFakeProc(t *testing.T, pid int, cmdline string) {
	t.Helper()
	root := t.TempDir()
	dir := filepath.Join(root, strconv.Itoa(pid))
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "cmdline"), []byte(cmdline), 0o644); err != nil {
		t.Fatal(err)
	}
	previous := procRoot
	procRoot = root
	t.Cleanup(func() { procRoot = previous })
}

type recordedSignal struct {
	pid int
	sig syscall.Signal
}

func installSignalRecorder(t *testing.T, alive func(int) bool) *[]recordedSignal {
	t.Helper()
	signals := &[]recordedSignal{}
	previousKill, previousAlive := killFunc, pidAliveFunc
	killFunc = func(pid int, sig syscall.Signal) error {
		*signals = append(*signals, recordedSignal{pid: pid, sig: sig})
		return nil
	}
	pidAliveFunc = alive
	t.Cleanup(func() {
		killFunc = previousKill
		pidAliveFunc = previousAlive
	})
	return signals
}

func TestStopWithoutPidFileIsOK(t *testing.T) {
	dir := t.TempDir()
	if err := stopSampler(dir); err != nil {
		t.Fatalf("stop sin pidfile: %v", err)
	}
}

func TestStopWithCorruptPidFileIsOK(t *testing.T) {
	dir := t.TempDir()
	path := writePidFileForTest(t, dir, 0)
	if err := os.WriteFile(path, []byte("no-es-un-pid\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := stopSampler(dir); err != nil {
		t.Fatalf("stop con pidfile corrupto: %v", err)
	}
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("el pidfile corrupto no debía borrarse: %v", err)
	}
}

func TestStopWithDeadPidCleansPidFile(t *testing.T) {
	dir := t.TempDir()
	// Un pid que con seguridad no existe: se busca uno libre por encima de
	// cualquier pid realista usando kill(pid, 0).
	dead := 1 << 22
	for pidAlive(dead) {
		dead++
	}
	path := writePidFileForTest(t, dir, dead)
	signals := installSignalRecorder(t, func(pid int) bool { return false })
	if err := stopSampler(dir); err != nil {
		t.Fatalf("stop con pid muerto: %v", err)
	}
	if len(*signals) != 0 {
		t.Fatalf("no debía señalar a un pid muerto: %v", *signals)
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatalf("el pidfile del pid muerto debía retirarse (stat err=%v)", err)
	}
}

func TestStopDoesNotSignalForeignCmdline(t *testing.T) {
	dir := t.TempDir()
	const foreignPid = 424242
	installFakeProc(t, foreignPid,
		"some-other-program\x00"+dir+"\x00")
	writePidFileForTest(t, dir, foreignPid)
	signals := installSignalRecorder(t, func(pid int) bool { return true })

	if err := stopSampler(dir); err != nil {
		t.Fatalf("stop con cmdline ajeno: %v", err)
	}
	if len(*signals) != 0 {
		t.Fatalf("no debía señalar un cmdline sin kabuto-spectrumfeed: %v", *signals)
	}
	if _, err := os.Stat(pidFilePath(dir)); err != nil {
		t.Fatalf("el pidfile ajeno no debía borrarse: %v", err)
	}
}

func TestStopDoesNotSignalOtherDatadir(t *testing.T) {
	dir := t.TempDir()
	other := t.TempDir()
	const otherPid = 434343
	installFakeProc(t, otherPid,
		"kabuto-spectrumfeed\x00"+other+"\x00")
	writePidFileForTest(t, dir, otherPid)
	signals := installSignalRecorder(t, func(pid int) bool { return true })

	if err := stopSampler(dir); err != nil {
		t.Fatalf("stop con otro datadir: %v", err)
	}
	if len(*signals) != 0 {
		t.Fatalf("no debía señalar el sampler de otro datadir: %v", *signals)
	}
	if _, err := os.Stat(pidFilePath(dir)); err != nil {
		t.Fatalf("el pidfile no debía borrarse: %v", err)
	}
}

func TestStopSignalsMatchingSamplerAndWaits(t *testing.T) {
	dir := t.TempDir()
	const pid = 444444
	installFakeProc(t, pid, "kabuto-spectrumfeed\x00"+dir+"\x00")
	writePidFileForTest(t, dir, pid)

	alive := true
	signals := installSignalRecorder(t, func(int) bool { return alive })
	previousKill := killFunc
	killFunc = func(got int, sig syscall.Signal) error {
		*signals = append(*signals, recordedSignal{pid: got, sig: sig})
		alive = false
		return nil
	}
	defer func() { killFunc = previousKill }()

	if err := stopSampler(dir); err != nil {
		t.Fatalf("stop válido: %v", err)
	}
	if len(*signals) != 1 || (*signals)[0].pid != pid || (*signals)[0].sig != syscall.SIGTERM {
		t.Fatalf("señales = %v, quiero un SIGTERM a %d", *signals, pid)
	}
	if _, err := os.Stat(pidFilePath(dir)); !os.IsNotExist(err) {
		t.Fatalf("el pidfile debía retirarse tras morir el sampler (err=%v)", err)
	}
}

// TestStopKillsOwnSleepingChild lanza un `sleep` efímero propio del test y
// comprueba que stop lo mata por pidfile (cmdline falso coherente con el
// pid y el datadir; la señal y la espera son reales sobre ese hijo).
func TestStopKillsOwnSleepingChild(t *testing.T) {
	if _, err := exec.LookPath("sleep"); err != nil {
		t.Skip("sin comando sleep para el proceso efímero")
	}
	dir := t.TempDir()
	cmd := exec.Command("sleep", "30")
	if err := cmd.Start(); err != nil {
		t.Fatalf("arrancar sleep efímero: %v", err)
	}
	t.Cleanup(func() {
		_ = cmd.Process.Kill()
		_ = cmd.Wait()
	})
	childPid := cmd.Process.Pid
	// cmdline real: "sleep 30" no contiene el datadir, así que sembramos un
	// /proc falso coherente con el pid y el datadir del hijo.
	installFakeProc(t, childPid, "kabuto-spectrumfeed\x00"+dir+"\x00")
	writePidFileForTest(t, dir, childPid)

	// Reapamos al hijo en cuanto muera: hasta entonces es un zombie y
	// kill(pid, 0) seguiría diciendo que vive.
	reaped := make(chan struct{})
	waitErr := make(chan error, 1)
	go func() {
		waitErr <- cmd.Wait()
		close(reaped)
	}()
	previousAlive := pidAliveFunc
	pidAliveFunc = func(pid int) bool {
		select {
		case <-reaped:
			return false
		default:
			return pidAlive(pid)
		}
	}
	t.Cleanup(func() { pidAliveFunc = previousAlive })

	done := make(chan error, 1)
	go func() { done <- stopSampler(dir) }()
	select {
	case err := <-done:
		if err != nil {
			t.Fatalf("stop del hijo: %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("stop tardó demasiado con un hijo que obedece SIGTERM")
	}

	if err := <-waitErr; err == nil {
		t.Fatal("el hijo efímero debía haber muerto por SIGTERM")
	}
	if _, err := os.Stat(pidFilePath(dir)); !os.IsNotExist(err) {
		t.Fatalf("el pidfile debía retirarse (err=%v)", err)
	}
}

func TestWriteAndRemoveOwnPidFile(t *testing.T) {
	dir := t.TempDir()
	if err := writePidFile(dir); err != nil {
		t.Fatalf("writePidFile: %v", err)
	}
	path := pidFilePath(dir)
	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o644 {
		t.Fatalf("permisos = %o, quiero 644", info.Mode().Perm())
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(string(raw)) != strconv.Itoa(os.Getpid()) {
		t.Fatalf("pidfile = %q, quiero el pid propio %d", raw, os.Getpid())
	}
	removeOwnPidFile(dir)
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatalf("removeOwnPidFile debía retirarlo (err=%v)", err)
	}
	// Un pidfile ajeno (otro pid) no se borra.
	writePidFileForTest(t, dir, os.Getpid()+1)
	removeOwnPidFile(dir)
	if _, err := os.Stat(path); err != nil {
		t.Fatalf("no debía borrarse el pidfile ajeno: %v", err)
	}
}

func TestRunSamplerWritesPidFileAndRemovesItOnExit(t *testing.T) {
	// Sin cava en PATH, runSampler sale enseguida (proc == nil) pero ya debió
	// escribir su pidfile y retirarlo al salir limpiamente.
	pathDir := t.TempDir()
	t.Setenv("PATH", pathDir)
	dir := t.TempDir()

	runSampler(dir)

	path := pidFilePath(dir)
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatalf("al salir limpiamente el pidfile debía retirarse (err=%v)", err)
	}
}
