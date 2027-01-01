package main

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// open-app: lanza una aplicación por su id de .desktop. Es la vía que usan
// el lanzador, el dock y el menú secundario: valida el id, busca el
// .desktop en las rutas XDG de aplicaciones, repara XAUTHORITY/DISPLAY para
// apps X11 bajo systemd y lanza desacoplado fuera del cgroup de la shell.
//
// "gio launch" trata su argumento como una RUTA, no como un id: por eso se
// resuelve el archivo y se le pasa la ruta completa; las entradas
// DBusActivatable van por "gapplication launch", que espera a que el bus
// complete la activación.

var (
	// openAppProcRoot es la raíz de /proc a escanear buscando el -auth de
	// Xwayland; inyectable para tests con un /proc sintético.
	openAppProcRoot = "/proc"
	// openAppX11Socket es el socket de Xwayland que delata un DISPLAY :0
	// disponible; inyectable para tests.
	openAppX11Socket = "/tmp/.X11-unix/X0"

	// Mismo criterio que el script: ni rutas ni metacaracteres. El sufijo
	// ".desktop" siempre se añade al nombre buscado, así que ningún id
	// puede ser exactamente "." o ".." como componente.
	openAppEntryPattern = regexp.MustCompile(`^[A-Za-z0-9._-]+$`)
)

// openAppDesktopDirs son las rutas donde puede vivir el .desktop, del
// sistema de usuario al del sistema (incluye los exports de Flatpak).
// Respeta XDG_DATA_DIRS además de las rutas estándar.
func openAppDesktopDirs() []string {
	dataHome := kdeutil.DataHome()
	seen := map[string]bool{}
	dirs := []string{}
	add := func(path string) {
		if path == "" || seen[path] {
			return
		}
		seen[path] = true
		dirs = append(dirs, path)
	}
	add(filepath.Join(dataHome, "applications"))
	dataDirs := os.Getenv("XDG_DATA_DIRS")
	if dataDirs == "" {
		dataDirs = "/usr/local/share:/usr/share"
	}
	for _, root := range strings.Split(dataDirs, ":") {
		if root != "" {
			add(filepath.Join(root, "applications"))
		}
	}
	// Conserva las rutas históricas aunque el entorno no las declare.
	add("/usr/local/share/applications")
	add("/usr/share/applications")
	add(filepath.Join(dataHome, "flatpak", "exports", "share", "applications"))
	add("/var/lib/flatpak/exports/share/applications")
	return dirs
}

func isReadableFile(path string) bool {
	info, err := os.Stat(path)
	if err != nil || info.IsDir() {
		return false
	}
	file, err := os.Open(path)
	if err != nil {
		return false
	}
	_ = file.Close()
	return true
}

func isNumericName(name string) bool {
	if name == "" {
		return false
	}
	for _, r := range name {
		if r < '0' || r > '9' {
			return false
		}
	}
	return true
}

// findOpenAppXAuthority replica find_xauthority del script: el -auth del
// proceso Xwayland manda (primer -auth legible); de respaldo, el primer
// xauth* legible del runtime dir.
func findOpenAppXAuthority() string {
	entries, err := os.ReadDir(openAppProcRoot)
	if err == nil {
		names := make([]string, 0, len(entries))
		for _, entry := range entries {
			if entry.IsDir() && isNumericName(entry.Name()) {
				names = append(names, entry.Name())
			}
		}
		sort.Strings(names)
		for _, name := range names {
			raw, err := os.ReadFile(filepath.Join(openAppProcRoot, name, "cmdline"))
			if err != nil {
				continue
			}
			args := strings.Split(string(raw), "\x00")
			hasXwayland := false
			for _, arg := range args {
				if strings.Contains(arg, "Xwayland") {
					hasXwayland = true
					break
				}
			}
			if !hasXwayland {
				continue
			}
			for i, arg := range args {
				if arg == "-auth" && i+1 < len(args) {
					if isReadableFile(args[i+1]) {
						return args[i+1]
					}
					break
				}
			}
		}
	}
	runtimeDir := strings.TrimSpace(os.Getenv("XDG_RUNTIME_DIR"))
	if runtimeDir == "" {
		runtimeDir = filepath.Join("/run/user", strconv.Itoa(os.Getuid()))
	}
	entries, err = os.ReadDir(runtimeDir)
	if err != nil {
		return ""
	}
	names := make([]string, 0, len(entries))
	for _, entry := range entries {
		if strings.HasPrefix(entry.Name(), "xauth") {
			names = append(names, entry.Name())
		}
	}
	sort.Strings(names)
	for _, name := range names {
		path := filepath.Join(runtimeDir, name)
		if isReadableFile(path) {
			return path
		}
	}
	return ""
}

// repairOpenAppSessionEnv reconstruye XAUTHORITY y DISPLAY antes de lanzar,
// como el script: bajo systemd pueden faltar o quedar muertos tras un
// reinicio de Xwayland.
func repairOpenAppSessionEnv() {
	// El -auth de Xwayland vivo manda incluso si la cookie heredada aún es
	// legible: tras reiniciar Xwayland la vieja queda obsoleta.
	if auth := findOpenAppXAuthority(); auth != "" {
		_ = os.Setenv("XAUTHORITY", auth)
	} else if current := os.Getenv("XAUTHORITY"); current == "" || !isReadableFile(current) {
		if auth := findOpenAppXAuthority(); auth != "" {
			_ = os.Setenv("XAUTHORITY", auth)
		}
	}
	if os.Getenv("DISPLAY") == "" {
		if info, err := os.Stat(openAppX11Socket); err == nil && info.Mode()&os.ModeSocket != 0 {
			_ = os.Setenv("DISPLAY", ":0")
		}
	}
}

// findOpenAppDesktop prueba el id tal cual y sin su extensión (cubre la
// doble entrada "org.telegram.desktop" -> "org.telegram.desktop.desktop").
func findOpenAppDesktop(entry string) string {
	dirs := openAppDesktopDirs()
	for _, candidate := range []string{entry, strings.TrimSuffix(entry, ".desktop")} {
		if candidate == "" {
			continue
		}
		for _, dir := range dirs {
			path := filepath.Join(dir, candidate+".desktop")
			if info, err := os.Stat(path); err == nil && !info.IsDir() {
				if abs, err := filepath.Abs(path); err == nil {
					return abs
				}
				return path
			}
		}
	}
	return ""
}

// desktopFileIsDBusActivatable replica el grep del script: línea completa
// "DBusActivatable=true" sin espacios alrededor del "=", case-insensitive.
func desktopFileIsDBusActivatable(path string) bool {
	raw, err := os.ReadFile(path)
	if err != nil {
		return false
	}
	for _, line := range strings.Split(string(raw), "\n") {
		trimmed := strings.TrimRight(line, " \t\r\f\v")
		if strings.EqualFold(trimmed, "DBusActivatable=true") {
			return true
		}
	}
	return false
}

// launchOpenAppDetached lanza desacoplado (setsid) y, si hay sesión systemd
// de usuario, en su propio scope para sobrevivir al reinicio de la shell
// (KillMode=control-group mataría al cgroup entero).
func launchOpenAppDetached(argv []string) int {
	if len(argv) == 0 {
		return 1
	}
	full := argv
	runtimeDir := strings.TrimSpace(os.Getenv("XDG_RUNTIME_DIR"))
	if systemdRun := kdeutil.Which("systemd-run"); systemdRun != "" && runtimeDir != "" {
		if info, err := os.Stat(filepath.Join(runtimeDir, "systemd")); err == nil && info.IsDir() {
			full = append([]string{systemdRun, "--user", "--scope", "--collect"}, argv...)
		}
	}
	cmd := execCommand(full[0], full[1:]...)
	cmd.Stdin = nil
	cmd.Stdout = nil
	cmd.Stderr = nil
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		fmt.Fprintf(os.Stderr, "open-app: no se pudo lanzar %s: %v\n", filepath.Base(full[0]), err)
		return 1
	}
	time.Sleep(100 * time.Millisecond)
	_ = cmd.Process.Release()
	return 0
}

func openAppCommand(args []string) int {
	if len(args) == 0 || args[0] == "" {
		fmt.Fprintln(os.Stderr, "open-app: falta la entrada")
		return 2
	}
	entry := strings.TrimPrefix(args[0], "application:")
	if !openAppEntryPattern.MatchString(entry) {
		fmt.Fprintln(os.Stderr, "open-app: entrada inválida")
		return 2
	}
	appArgs := args[1:]
	repairOpenAppSessionEnv()
	desktopFile := findOpenAppDesktop(entry)
	if desktopFile != "" {
		if desktopFileIsDBusActivatable(desktopFile) {
			if tool := kdeutil.Which("gapplication"); tool != "" {
				appID := strings.TrimSuffix(filepath.Base(desktopFile), ".desktop")
				argv := append([]string{tool, "launch", appID}, appArgs...)
				return launchOpenAppDetached(argv)
			}
		}
		tool := kdeutil.Which("gio")
		if tool == "" {
			fmt.Fprintf(os.Stderr, "open-app: no se encontró gio para lanzar %s\n", entry)
			return 1
		}
		argv := append([]string{tool, "launch", desktopFile}, appArgs...)
		return launchOpenAppDetached(argv)
	}
	// Sin archivo a la vista: que KDE lo resuelva por su servicio.
	if tool := kdeutil.Which("kstart"); tool != "" {
		argv := append([]string{tool, "--application", strings.TrimSuffix(entry, ".desktop")}, appArgs...)
		return launchOpenAppDetached(argv)
	}
	fmt.Fprintf(os.Stderr, "open-app: no se encontró %s.desktop\n", entry)
	return 1
}
