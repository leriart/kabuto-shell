package main

// Parada dirigida del sampler por pidfile.
//
// El sampler escribe <datadir>/spectrumfeed.pid al arrancar (su propio pid,
// escritura atómica con modo 0644) y lo retira al salir limpiamente. La shell
// deja de matar por patrón (`pkill -f`) y llama a
//
//	kabuto-spectrumfeed stop <datadir>
//
// que lee el pidfile, verifica que /proc/<pid>/cmdline contiene el nombre
// kabuto-spectrumfeed y el datadir pedido (nunca matar a ciegas: si no
// coincide no señala y no borra el pidfile ajeno), envía SIGTERM y espera
// hasta ~2 s a que el proceso muera (poll de 50 ms, la misma cadencia
// idleSleep del bucle principal), retirando el pidfile si sigue siendo el
// mismo pid. Dos samplers con distinto datadir jamás se cruzan: cada uno
// tiene su pidfile y la verificación exige el datadir exacto.

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const (
	pidFileName = "spectrumfeed.pid"
	// La parada espera al sampler con la misma cadencia que su bucle
	// principal (idleSleep = 50 ms) y un presupuesto total de ~2 s: el
	// sampler sale en cuanto recibe SIGTERM en su select, así que en la
	// práctica muere en el primer poll.
	stopPollInterval = idleSleep
	stopWaitBudget   = 2 * time.Second
)

// procRoot es la raíz /proc; variable de paquete para que los tests puedan
// inyectar un árbol falso sin tocar procesos reales.
var procRoot = "/proc"

// killFunc envía una señal a un pid; variable de paquete para que los tests
// registren las señales sin matar procesos ajenos.
var killFunc = func(pid int, sig syscall.Signal) error {
	return syscall.Kill(pid, sig)
}

// pidAliveFunc comprueba si un pid sigue vivo; inyectable en tests.
var pidAliveFunc = func(pid int) bool {
	return pidAlive(pid)
}

func pidFilePath(datadir string) string {
	return filepath.Join(datadir, pidFileName)
}

// writePidFile publica el pid propio de forma atómica (temporal único en el
// mismo directorio, Chmod 0644 y rename), igual que publish()/waveWriter.
func writePidFile(datadir string) error {
	dir := datadir
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	path := pidFilePath(datadir)
	tmp, err := os.CreateTemp(dir, ".spectrumfeed-pid-*.tmp")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpName)
		}
	}()
	if _, err := tmp.WriteString(strconv.Itoa(os.Getpid()) + "\n"); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Chmod(0o644); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Rename(tmpName, path); err != nil {
		return err
	}
	cleanup = false
	return nil
}

// readPidFile lee y valida el pid del pidfile. Devuelve pid > 0 y ok=true
// sólo si el contenido es un entero positivo.
func readPidFile(datadir string) (pid int, ok bool) {
	data, err := os.ReadFile(pidFilePath(datadir))
	if err != nil {
		return 0, false
	}
	value, err := strconv.Atoi(strings.TrimSpace(string(data)))
	if err != nil || value <= 0 {
		return 0, false
	}
	return value, true
}

// removePidFileIfSame retirado el pidfile sólo si sigue conteniendo el pid
// esperado: un sampler nuevo pudo haberlo sobrescrito entre tanto y no hay
// que borrar su pidfile.
func removePidFileIfSame(datadir string, pid int) {
	if current, ok := readPidFile(datadir); ok && current == pid {
		_ = os.Remove(pidFilePath(datadir))
	}
}

// removeOwnPidFile retira el pidfile propio al salir limpiamente.
func removeOwnPidFile(datadir string) {
	removePidFileIfSame(datadir, os.Getpid())
}

// pidAlive dice si el pid existe (kill(pid, 0) sin error o EPERM).
func pidAlive(pid int) bool {
	if pid <= 0 {
		return false
	}
	err := syscall.Kill(pid, 0)
	return err == nil || errors.Is(err, syscall.EPERM)
}

// procCmdline lee /proc/<pid>/cmdline como string unido por espacios, con la
// misma normalización que processCmdline pero sobre procRoot inyectable.
func procCmdline(pid int) (string, bool) {
	data, err := os.ReadFile(filepath.Join(procRoot, strconv.Itoa(pid), "cmdline"))
	if err != nil {
		return "", false
	}
	parts := strings.Split(string(data), "\x00")
	args := make([]string, 0, len(parts))
	for _, part := range parts {
		if part == "" {
			continue
		}
		args = append(args, part)
	}
	return strings.Join(args, " "), true
}

// waitForDeath espera hasta budget a que el pid muera, con poll de 50 ms.
func waitForDeath(pid int, budget time.Duration) bool {
	deadline := time.Now().Add(budget)
	for {
		if !pidAliveFunc(pid) {
			return true
		}
		if !time.Now().Before(deadline) {
			return false
		}
		time.Sleep(stopPollInterval)
	}
}

// stopSampler detiene el sampler cuyo datadir se pide. Siempre devuelve nil:
// si no hay pidfile, está corrupto, el pid ya murió o el cmdline no coincide
// (pid reutilizado o ajeno), no hay nada que parar y se sale con éxito.
func stopSampler(datadir string) error {
	path := pidFilePath(datadir)
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			fmt.Printf("kabuto-spectrumfeed: sin pidfile en %s; el sampler ya está parado\n", path)
		} else {
			fmt.Printf("kabuto-spectrumfeed: no se pudo leer %s (%v); nada que parar\n", path, err)
		}
		return nil
	}
	pid, parseErr := strconv.Atoi(strings.TrimSpace(string(data)))
	if parseErr != nil || pid <= 0 {
		fmt.Printf("kabuto-spectrumfeed: pidfile %s corrupto; el sampler ya está parado\n", path)
		return nil
	}
	if !pidAliveFunc(pid) {
		fmt.Printf("kabuto-spectrumfeed: el sampler %d ya no vive; pidfile retirado\n", pid)
		removePidFileIfSame(datadir, pid)
		return nil
	}
	cmdline, present := procCmdline(pid)
	if !present {
		// Desapareció entre la comprobación de vida y la lectura: tratar
		// como muerto y limpiar si el pidfile sigue siendo el mismo.
		fmt.Printf("kabuto-spectrumfeed: el proceso %d ya no está; pidfile retirado\n", pid)
		removePidFileIfSame(datadir, pid)
		return nil
	}
	if !strings.Contains(cmdline, "kabuto-spectrumfeed") ||
		!strings.Contains(cmdline, datadir) {
		fmt.Printf("kabuto-spectrumfeed: el pid %d no es el sampler de %s (%q); no se señala\n", pid, datadir, cmdline)
		return nil
	}
	if err := killFunc(pid, syscall.SIGTERM); err != nil {
		if errors.Is(err, syscall.ESRCH) {
			fmt.Printf("kabuto-spectrumfeed: el sampler %d murió antes de recibir SIGTERM; pidfile retirado\n", pid)
			removePidFileIfSame(datadir, pid)
			return nil
		}
		fmt.Printf("kabuto-spectrumfeed: no se pudo enviar SIGTERM al sampler %d: %v\n", pid, err)
		return nil
	}
	if waitForDeath(pid, stopWaitBudget) {
		fmt.Printf("kabuto-spectrumfeed: sampler %d detenido\n", pid)
		removePidFileIfSame(datadir, pid)
		return nil
	}
	// El sampler ignoró SIGTERM: escalar a SIGKILL antes de rendirse. Si aun
	// así sigue vivo no se retira el pidfile para no perder su rastro.
	fmt.Printf("kabuto-spectrumfeed: el sampler %d no murió tras SIGTERM; se envía SIGKILL\n", pid)
	if err := killFunc(pid, syscall.SIGKILL); err != nil && !errors.Is(err, syscall.ESRCH) {
		return fmt.Errorf("kabuto-spectrumfeed: no se pudo enviar SIGKILL al sampler %d: %w", pid, err)
	}
	if waitForDeath(pid, stopWaitBudget) {
		fmt.Printf("kabuto-spectrumfeed: sampler %d detenido con SIGKILL\n", pid)
		removePidFileIfSame(datadir, pid)
		return nil
	}
	return fmt.Errorf("kabuto-spectrumfeed: el sampler %d sigue vivo tras SIGKILL; pidfile conservado", pid)
}
