package main

import (
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

func serviceState() string {
	systemctl := systemctlBin()
	if systemctl == "" {
		return "unknown"
	}
	res := kdeutil.RunTimeout(5*time.Second, systemctl, "--user", "is-active", serviceName)
	output := strings.TrimSpace(res.Stdout)
	if res.Code == 0 {
		if output != "" {
			return output
		}
		return "active"
	}
	if output != "" {
		return output
	}
	return "inactive"
}

func serviceIsActive() bool {
	systemctl := systemctlBin()
	if systemctl == "" {
		return false
	}
	res := kdeutil.RunTimeout(5*time.Second, systemctl, "--user", "is-active", "--quiet", serviceName)
	return res.Code == 0
}

func runSystemctlAction(action string) (bool, string, int) {
	systemctl := systemctlBin()
	if systemctl == "" {
		return false, "systemctl no está disponible o KABUTO_NO_SYSTEMCTL=1 está activo.", 1
	}
	res := kdeutil.RunTimeout(15*time.Second, systemctl, "--user", action, serviceName)
	parts := []string{}
	if strings.TrimSpace(res.Stdout) != "" {
		parts = append(parts, strings.TrimSpace(res.Stdout))
	}
	if strings.TrimSpace(res.Stderr) != "" {
		parts = append(parts, strings.TrimSpace(res.Stderr))
	}
	combined := strings.Join(parts, "\n")
	if res.Code == 0 {
		return true, combined, 0
	}
	if combined == "" {
		combined = fmt.Sprintf("systemctl terminó con código %d", res.Code)
	}
	code := res.Code
	if code < 0 {
		code = 1
	}
	return false, combined, code
}

// runDaemonReload recarga la configuración de systemd --user para que un
// drop-in recién escrito (escala, entorno) se aplique al reiniciar. Es
// best-effort: un fallo aquí no debe impedir el reinicio posterior, y con
// KABUTO_NO_SYSTEMCTL=1 (o sin systemctl) no hace nada.
func runDaemonReload() {
	systemctl := systemctlBin()
	if systemctl == "" {
		return
	}
	_ = kdeutil.RunTimeout(15*time.Second, systemctl, "--user", "daemon-reload")
}

func noteShellRestart(noRestart bool, hotReload bool) {
	if noRestart {
		if hotReload {
			fmt.Println("Aviso: no se reinició la shell (--no-restart); wallpaper.json se recarga en caliente si está activa.")
		} else {
			fmt.Println("Aviso: no se reinició la shell (--no-restart); reiníciala para aplicar el cambio.")
		}
		return
	}
	if !serviceIsActive() {
		if hotReload {
			fmt.Println("La shell no está activa; wallpaper.json se recarga automáticamente cuando arranque.")
		} else {
			fmt.Println("La shell no está activa; el cambio se aplicará cuando arranque.")
		}
		return
	}
	ok, message, _ := runSystemctlAction("restart")
	if ok {
		if hotReload {
			fmt.Println("La shell se reinició para aplicar el cambio; además wallpaper.json se recarga en caliente.")
		} else {
			fmt.Println("Aviso: la shell se reinició para aplicar el cambio (ThemeStyle no recarga style.json en caliente).")
		}
		if message != "" {
			fmt.Println(message)
		}
		return
	}
	fmt.Fprintf(os.Stderr, "Aviso: no se pudo reiniciar %s: %s\n", serviceName, message)
}

func bashBin() string {
	if found := kdeutil.Which("bash"); found != "" {
		return found
	}
	return "/bin/bash"
}

func runInherit(command []string, description string) (int, error) {
	if len(command) == 0 {
		return 1, fail(fmt.Sprintf("No se encontró el ejecutable para %s", description), 1)
	}
	cmd := exec.Command(command[0], command[1:]...)
	cmd.Stdin = os.Stdin
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	cmd.Env = os.Environ()
	err := cmd.Run()
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok {
			return exitErr.ExitCode(), nil
		}
		return 1, fail(fmt.Sprintf("No se pudo ejecutar %s: %v", description, err), 1)
	}
	return 0, nil
}

func requireInstallScript(repo string) (string, error) {
	if repo == "" {
		return "", fail("No se encontró el repositorio de Kabuto Shell. Define KABUTO_REPO, configura update.conf o ejecuta desde el repositorio.", 1)
	}
	if !dirExists(repo) {
		return "", fail(fmt.Sprintf("El repositorio no existe: %s", repo), 1)
	}
	script := filepath.Join(repo, "install.sh")
	if !fileExists(script) {
		return "", fail(fmt.Sprintf("No existe %s; el repositorio no es válido.", script), 1)
	}
	return script, nil
}

func cmdInstall(args []string) error {
	repo := detectRepo()
	script, err := requireInstallScript(repo)
	if err != nil {
		return err
	}
	code, err := runInherit(append([]string{bashBin(), script}, args...), "install.sh")
	if err != nil {
		return err
	}
	if code != 0 {
		return &cliError{code: code}
	}
	return nil
}

func cmdUninstall(args []string) error {
	assumeYes := false
	purge := false
	for _, arg := range args {
		switch arg {
		case "-y", "--yes":
			assumeYes = true
		case "--purge", "--remove-config", "--borrar-config":
			purge = true
		case "-h", "--help":
			fmt.Println("Uso: kabuto uninstall [--yes|-y] [--purge]\n  --purge borra también la configuración y la caché de usuario.")
			return nil
		default:
			return fail(fmt.Sprintf("Opción desconocida para uninstall: %s", arg), 2)
		}
	}
	if !assumeYes {
		fmt.Println("Esto desinstalará Kabuto Shell. Tu configuración de usuario no se borra.")
		if purge {
			fmt.Println("Con --purge también se borrarán tu configuración y tu caché.")
		}
		fmt.Print("¿Continuar? [s/N] ")
		reply := strings.ToLower(strings.TrimSpace(readLine()))
		if reply != "s" && reply != "si" && reply != "sí" && reply != "y" && reply != "yes" {
			fmt.Println("Desinstalación cancelada.")
			return nil
		}
	}
	scriptPath := ""
	if repo := detectRepo(); repo != "" {
		candidate := filepath.Join(repo, "install.sh")
		if fileExists(candidate) {
			scriptPath = candidate
		}
	}
	if scriptPath != "" {
		code, err := runInherit([]string{bashBin(), scriptPath, "desinstalar"}, "install.sh")
		if err != nil {
			return err
		}
		if code != 0 {
			return &cliError{code: code}
		}
	} else {
		if err := directUninstall(); err != nil {
			return err
		}
	}
	if purge {
		if err := os.RemoveAll(configDir()); err != nil {
			return fail(fmt.Sprintf("No se pudo borrar la configuración (%s): %v", configDir(), err), 1)
		}
		_ = os.RemoveAll(cacheDir())
		fmt.Println("Configuración y caché de usuario eliminadas.")
	}
	return nil
}

// isUserLocalBinary evita ejecutar un binario del sistema al desinstalar:
// sólo los comandos instalados en directorios de usuario se invocan.
func isUserLocalBinary(path string) bool {
	if strings.TrimSpace(path) == "" {
		return false
	}
	clean := filepath.Clean(path)
	for _, dir := range kdeutil.LocalBinDirs() {
		if strings.TrimSpace(dir) == "" {
			continue
		}
		userDir := filepath.Clean(kdeutil.Abs(dir))
		if clean == userDir || strings.HasPrefix(clean, userDir+string(os.PathSeparator)) {
			return true
		}
	}
	return false
}

const notificationPortalKey = "org.freedesktop.impl.portal.Notification"

// removeNotificationPortalPreference retira sólo la preferencia gtk que
// añadió el instalador para org.freedesktop.impl.portal.Notification, sin
// tocar otras claves, comentarios o preferencias del usuario (equivalente a
// remove_notification_portal de install.sh).
func removeNotificationPortalPreference() {
	path := filepath.Join(kdeutil.ConfigHome(), "xdg-desktop-portal", "portals.conf")
	raw, err := os.ReadFile(path)
	if err != nil {
		return
	}
	lines := strings.Split(strings.ReplaceAll(string(raw), "\r\n", "\n"), "\n")
	section := ""
	changed := false
	out := make([]string, 0, len(lines))
	for _, line := range lines {
		trimmed := strings.TrimSpace(line)
		if strings.HasPrefix(trimmed, "[") && strings.HasSuffix(trimmed, "]") {
			section = strings.TrimSpace(trimmed[1 : len(trimmed)-1])
			out = append(out, line)
			continue
		}
		if section == "preferred" {
			if eq := strings.Index(trimmed, "="); eq > 0 {
				key := strings.TrimSpace(trimmed[:eq])
				value := strings.ToLower(strings.TrimSpace(trimmed[eq+1:]))
				if key == notificationPortalKey && value == "gtk" {
					changed = true
					continue
				}
			}
		}
		out = append(out, line)
	}
	if !changed {
		return
	}
	filtered := make([]string, 0, len(out))
	for index := 0; index < len(out); index++ {
		trimmed := strings.TrimSpace(out[index])
		if trimmed != "[preferred]" {
			filtered = append(filtered, out[index])
			continue
		}
		end := index + 1
		hasContent := false
		for ; end < len(out); end++ {
			candidate := strings.TrimSpace(out[end])
			if strings.HasPrefix(candidate, "[") && strings.HasSuffix(candidate, "]") {
				break
			}
			if candidate != "" {
				hasContent = true
			}
		}
		if !hasContent {
			index = end - 1
			continue
		}
		filtered = append(filtered, out[index])
	}
	if strings.TrimSpace(strings.Join(filtered, "\n")) == "" {
		_ = os.Remove(path)
		_ = os.Remove(filepath.Dir(path))
		return
	}
	mode := os.FileMode(0o644)
	if info, err := os.Stat(path); err == nil {
		mode = info.Mode().Perm()
	}
	_ = kdeutil.AtomicWrite(path, []byte(strings.Join(filtered, "\n")), mode)
}

func directUninstall() error {
	cfgHome := kdeutil.ConfigHome()
	binDirs := kdeutil.LocalBinDirs()
	if theme := findBinary("kabuto-kde-theme"); isUserLocalBinary(theme) {
		_ = kdeutil.RunTimeout(15*time.Second, theme, "--uninstall")
	}
	if wm := findBinary("kabuto-wm"); isUserLocalBinary(wm) {
		_ = kdeutil.RunTimeout(30*time.Second, wm, "screen-filter", "--off")
	}
	units := []string{serviceName, "kabuto-guardian.service"}
	if systemctl := systemctlBin(); systemctl != "" {
		for _, unit := range units {
			_ = kdeutil.RunTimeout(15*time.Second, systemctl, "--user", "disable", "--now", unit)
		}
	}
	paths := []string{
		filepath.Join(cfgHome, "systemd", "user", "kabuto-guardian.service"),
		filepath.Join(cfgHome, "systemd", "user", serviceName),
		filepath.Join(cfgHome, "systemd", "user", "kabuto-shell.service.d", "scale.conf"),
		filepath.Join(cfgHome, "systemd", "user", "kabuto-shell.service.d", "scale-xdg.conf"),
		filepath.Join(cfgHome, "quickshell", "kabuto"),
		// Kani es exclusivo de Kabuto: sin Kabuto no queda motor. Se borra su
		// prefijo propio (opt/kabuto-kani); jamas el qs/quickshell del sistema.
		filepath.Join(kdeutil.DataHome(), "..", "opt", "kabuto-kani"),
		filepath.Join(os.Getenv("HOME"), ".local", "opt", "kabuto-kani"),
		filepath.Join(cfgHome, "kabuto", "update.conf"),
		filepath.Join(cfgHome, "kabuto", "app-theme.json"),
		filepath.Join(cfgHome, "kabuto", "app-theme"),
		filepath.Join(cfgHome, "kabuto", "screen-filter-origins.json"),
		filepath.Join(kdeutil.DataHome(), "kabuto", "screen-filter"),
		filepath.Join(cfgHome, "autostart", "kabuto.desktop"),
		filepath.Join(cfgHome, "autostart", "kabuto-guardian.desktop"),
		filepath.Join(cfgHome, "autostart", "kabuto-desktops-bridge.desktop"),
		filepath.Join(cfgHome, "plasma-workspace", "env", "10-kabuto-path.sh"),
		filepath.Join(cfgHome, "systemd", "user", "accent-theme.service.d", "10-generate-on-start.conf"),
		filepath.Join(kdeutil.DataHome(), "kwin", "scripts", "kabutodesktops"),
		filepath.Join(kdeutil.DataHome(), "kwin", "scripts", "kabutohandheld"),
		filepath.Join(kdeutil.DataHome(), "applications", "steamos-gaming-mode.desktop"),
	}
	for _, variant := range []string{"kabuto-shell", "kabuto-shell-oled", "kabuto-shell-perla", "kabuto-shell-ghost", "kabuto-shell-mamba-negra"} {
		paths = append(paths, filepath.Join(cfgHome, "accent-theme", "templates", variant))
		paths = append(paths, filepath.Join(cfgHome, "accent-theme", "templates.d", variant+".toml"))
	}
	// Enlaces que systemd crea al habilitar las unidades (enable --now):
	// si no se retiran, el siguiente arranque intenta lanzar scripts ya
	// desinstalados.
	for _, unit := range units {
		for _, target := range []string{"default.target", "graphical-session.target"} {
			paths = append(paths,
				filepath.Join(cfgHome, "systemd", "user", target+".wants", unit))
		}
	}
	for _, path := range paths {
		_ = os.RemoveAll(path)
	}
	_ = os.Remove(filepath.Join(cfgHome, "systemd", "user", "accent-theme.service.d"))
	if info, err := os.Lstat(cacheDir()); err == nil && info.Mode()&os.ModeSymlink != 0 {
		_ = os.Remove(cacheDir())
	}
	if source := filepath.Join(kdeutil.DataHome(), "accent-theme", "source", "install.sh"); fileExists(source) {
		_ = kdeutil.RunTimeout(60*time.Second, bashBin(), source, "desinstalar")
	}
	shortcutDirs := []string{
		filepath.Join(cfgHome, "autostart"),
		filepath.Join(kdeutil.DataHome(), "applications"),
		filepath.Join(kdeutil.DataHome(), "kglobalaccel"),
	}
	for _, dir := range shortcutDirs {
		for _, pattern := range []string{"*kabuto*.desktop", "net.local.kabuto-*.desktop*", "net.local.quickshell-2.desktop*"} {
			matches, _ := filepath.Glob(filepath.Join(dir, pattern))
			for _, match := range matches {
				_ = os.Remove(match)
			}
		}
	}
	binNames := []string{
		"kabuto-wm", "kabuto-shell", "kabuto-shell-ipc", "kabuto-shell-path",
		"kabuto", "kabuto-cli", "kabuto-wallpaper", "kabuto-kde-wallpaper",
		"kabuto-kde-theme", "kabuto-deps", "kabuto-spectrumfeed", "kabuto-state",
		"kabuto-clipboard", "kabuto-gcal", "kabuto-lyrics", "kabuto-guardian.sh",
		"kabuto-update-check.sh", "kabuto-update.sh",
		"kabuto-desktops-bootstrap.sh", "kabuto-desktops-daemon",
		"niri-solo-maximize",
	}
	for _, dir := range binDirs {
		for _, name := range binNames {
			_ = os.Remove(filepath.Join(dir, name))
		}
	}
	_ = os.Remove(filepath.Join(cfgHome, "systemd", "user", "kabuto-shell.service.d"))
	_ = os.Remove(filepath.Join(cfgHome, "plasma-workspace", "env", "10-kabuto-path.sh"))
	removeNotificationPortalPreference()
	fmt.Println("Kabuto Shell desinstalado. Tu configuración de usuario se conserva.")
	return nil
}

func cmdUpdate(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println("Uso: kabuto update")
			return nil
		}
		return fail(fmt.Sprintf("Opción desconocida para update: %s", arg), 2)
	}
	confPath := updateConfPath()
	if !fileExists(confPath) {
		return fail(fmt.Sprintf("No existe %s. Instala Kabuto Shell con ./install.sh o crea update.conf con las claves repo, branch y shell.", confPath), 1)
	}
	conf, err := readUpdateConf()
	if err != nil {
		return err
	}
	repo := repoFromConf(conf)
	if repo == "" {
		return fail(fmt.Sprintf("update.conf no define «repo» (%s).", confPath), 2)
	}
	if !dirExists(repo) || !dirExists(filepath.Join(repo, ".git")) {
		return fail(fmt.Sprintf("El repositorio configurado no existe o no es un repo git: %s", repo), 2)
	}
	branch := "main"
	if conf != nil {
		if value, ok := conf["branch"].(string); ok && strings.TrimSpace(value) != "" {
			branch = strings.TrimSpace(value)
		}
	}
	git := findBinary("git")
	if git == "" {
		return fail("No se encontró git en el PATH.", 1)
	}
	status := kdeutil.RunTimeout(15*time.Second, git, "-C", repo, "status", "--porcelain", "--untracked-files=no")
	if status.Code != 0 {
		detail := strings.TrimSpace(status.Stderr)
		if detail == "" {
			detail = fmt.Sprintf("código %d", status.Code)
		}
		return fail("No se pudo consultar el estado del repo: "+detail, 1)
	}
	if strings.TrimSpace(status.Stdout) != "" {
		return fail("El repositorio tiene cambios locales sin commit; no se actualiza. Guárdalos o descártalos antes de ejecutar «kabuto update».", 2)
	}
	fmt.Printf("Actualizando %s (rama %s)...\n", repo, branch)
	code, err := runInherit([]string{git, "-C", repo, "pull", "--ff-only", "origin", branch}, "git pull")
	if err != nil {
		return err
	}
	if code != 0 {
		return fail("git pull --ff-only falló; no se modificó la instalación.", 4)
	}
	script, err := requireInstallScript(repo)
	if err != nil {
		return err
	}
	fmt.Printf("Ejecutando %s...\n", script)
	code, err = runInherit([]string{bashBin(), script}, "install.sh")
	if err != nil {
		return err
	}
	if code != 0 {
		if code < 1 {
			code = 1
		}
		return fail(fmt.Sprintf("El instalador falló con código %d.", code), code)
	}
	if systemctlBin() == "" {
		fmt.Println("systemd no disponible; reinicia la shell manualmente si hace falta.")
	} else {
		ok, message, _ := runSystemctlAction("restart")
		if ok {
			fmt.Printf("%s reiniciado.\n", serviceName)
			if message != "" {
				fmt.Println(message)
			}
		} else {
			fmt.Fprintf(os.Stderr, "Aviso: no se pudo reiniciar %s: %s\n", serviceName, message)
		}
	}
	fmt.Println("Actualización completada.")
	return nil
}

func cmdService(action string, args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Printf("Uso: kabuto %s\n", action)
			return nil
		}
		return fail(fmt.Sprintf("Opción desconocida para %s: %s", action, arg), 2)
	}
	type mapping struct {
		action string
		label  string
	}
	mapped := map[string]mapping{
		"restart": {"restart", "reiniciada"},
		"reload":  {"restart", "recargada (reinicio)"},
		"start":   {"start", "arrancada"},
		"stop":    {"stop", "detenida"},
		"quit":    {"stop", "detenida"},
	}[action]
	// Recargar la definición de la unidad antes de reiniciar: si el panel
	// acaba de escribir un drop-in (p. ej. la escala de ShellConfigPanel,
	// que reinicia vía «kabuto restart»), un restart sin daemon-reload
	// reutiliza la unidad vieja y el cambio no aplicaría. Respeta
	// KABUTO_NO_SYSTEMCTL vía systemctlBin() dentro de runDaemonReload.
	if mapped.action == "restart" {
		runDaemonReload()
	}
	ok, message, code := runSystemctlAction(mapped.action)
	if !ok {
		detail := ""
		if message != "" {
			detail = ": " + message
		}
		return fail(fmt.Sprintf("No se pudo ejecutar systemctl --user %s %s%s", mapped.action, serviceName, detail), code)
	}
	if message != "" {
		fmt.Println(message)
	}
	fmt.Printf("Kabuto Shell %s.\n", mapped.label)
	return nil
}

func tailLog(logFile string, lines int, follow bool) (int, error) {
	if follow {
		if tail := findBinary("tail"); tail != "" {
			code, err := runInherit([]string{tail, "-n", fmt.Sprint(lines), "-f", logFile}, "tail")
			if err == nil {
				return code, nil
			}
		}
		fmt.Fprintln(os.Stderr, "Aviso: seguimiento en vivo no disponible sin tail; mostrando el final del registro.")
	}
	raw, err := os.ReadFile(logFile)
	if err != nil {
		return 1, fail(fmt.Sprintf("No se pudo leer el registro %s: %v", logFile, err), 1)
	}
	content := strings.Split(strings.TrimSuffix(string(raw), "\n"), "\n")
	if len(content) == 1 && content[0] == "" {
		content = nil
	}
	selected := content
	if lines > 0 && len(content) > lines {
		selected = content[len(content)-lines:]
	}
	if len(selected) > 0 {
		fmt.Print(strings.Join(selected, "\n") + "\n")
	}
	return 0, nil
}

func cmdLogs(args []string) error {
	lines := 100
	follow := false
	index := 0
	for index < len(args) {
		arg := args[index]
		switch {
		case arg == "-h" || arg == "--help":
			fmt.Println("Uso: kabuto logs [--lines N] [--follow]")
			return nil
		case arg == "--follow" || arg == "-f":
			follow = true
			index++
			continue
		}
		raw := ""
		if strings.HasPrefix(arg, "--lines=") {
			raw = strings.TrimPrefix(arg, "--lines=")
			index++
		} else if arg == "--lines" || arg == "-n" {
			if index+1 >= len(args) {
				return fail("Falta el número de líneas para --lines.", 2)
			}
			raw = args[index+1]
			index += 2
		} else {
			return fail(fmt.Sprintf("Opción desconocida para logs: %s", arg), 2)
		}
		var value int
		if _, err := fmt.Sscanf(raw, "%d", &value); err != nil || fmt.Sprint(value) != strings.TrimSpace(raw) {
			return fail(fmt.Sprintf("Número de líneas inválido: %q", raw), 2)
		}
		if value <= 0 {
			return fail("El número de líneas debe ser mayor que cero.", 2)
		}
		lines = value
	}
	journalctl := findBinary("journalctl")
	logFile := filepath.Join(cacheDir(), "update.log")
	if journalctl != "" {
		command := []string{journalctl, "--user", "-u", serviceName, "-n", fmt.Sprint(lines), "--no-pager"}
		if follow {
			command = append(command, "-f")
		}
		if follow {
			code, err := runInherit(command, "journalctl")
			if err != nil {
				return err
			}
			if code != 0 {
				return &cliError{code: code}
			}
			return nil
		}
		res := kdeutil.RunTimeout(15*time.Second, command[0], command[1:]...)
		if res.Code == 0 && res.Err == nil {
			fmt.Print(res.Stdout)
			if res.Stderr != "" {
				fmt.Fprint(os.Stderr, res.Stderr)
			}
			return nil
		}
		if fileExists(logFile) {
			detail := "journalctl falló"
			if res.Err != nil {
				detail = "journalctl no disponible"
			}
			fmt.Fprintf(os.Stderr, "Aviso: %s; mostrando %s.\n", detail, logFile)
			code, err := tailLog(logFile, lines, follow)
			if err != nil {
				return err
			}
			if code != 0 {
				return &cliError{code: code}
			}
			return nil
		}
		if res.Err == nil {
			if res.Stderr != "" {
				fmt.Fprint(os.Stderr, res.Stderr)
			}
			if res.Code > 0 {
				return &cliError{code: res.Code}
			}
			return &cliError{code: 1}
		}
		return fail("No se pudo ejecutar journalctl ni leer el log de respaldo.", 1)
	}
	if fileExists(logFile) {
		fmt.Fprintf(os.Stderr, "journalctl no disponible; mostrando %s.\n", logFile)
		code, err := tailLog(logFile, lines, follow)
		if err != nil {
			return err
		}
		if code != 0 {
			return &cliError{code: code}
		}
		return nil
	}
	return fail(fmt.Sprintf("No se pudo leer el registro: journalctl no está disponible y no existe %s.", logFile), 1)
}

func cmdRepair(args []string) error {
	var candidates []string
	if shell := detectShell(); shell != "" {
		candidates = append(candidates, filepath.Join(shell, "scripts", "kabuto-repair"))
	}
	if repo := detectRepo(); repo != "" {
		candidates = append(candidates, filepath.Join(repo, "scripts", "kabuto-repair"))
	}
	script := ""
	for _, candidate := range candidates {
		if fileExists(candidate) {
			script = candidate
			break
		}
	}
	if script == "" {
		return fail("No se encontró scripts/kabuto-repair ni en la shell instalada ni en el repositorio.", 1)
	}
	code, err := runInherit(append([]string{bashBin(), script}, args...), "kabuto-repair")
	if err != nil {
		return err
	}
	if code != 0 {
		return &cliError{code: code}
	}
	return nil
}

// --- IPC, menús y compositor ------------------------------------------------

func findIpcWrapper() string {
	return kdeutil.FindAny("kabuto-shell-ipc")
}

func runIpcCommand(ipcArgs []string) error {
	wrapper := findIpcWrapper()
	if wrapper != "" {
		code, err := runInherit(append([]string{wrapper}, ipcArgs...), "kabuto-shell-ipc")
		if err != nil {
			return err
		}
		if code != 0 {
			return &cliError{code: code}
		}
		return nil
	}
	shell := detectShell()
	if shell == "" {
		return fail("No se encontró kabuto-shell-ipc ni la shell de Kabuto. Instala Kabuto Shell o revisa tu configuración.", 1)
	}
	quickshell := findBinary("quickshell")
	if quickshell == "" {
		return fail("No se encontró quickshell en el PATH y no hay kabuto-shell-ipc.", 1)
	}
	command := []string{quickshell, "-p", shell, "ipc", "call"}
	command = append(command, ipcArgs...)
	code, err := runInherit(command, "quickshell ipc")
	if err != nil {
		return err
	}
	if code != 0 {
		return &cliError{code: code}
	}
	return nil
}

func normalizeAction(value string) string {
	aliases := map[string]string{"alternar": "toggle", "abrir": "open", "cerrar": "close"}
	if mapped, ok := aliases[value]; ok {
		return mapped
	}
	return value
}

func cmdMenu(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println("Uso: kabuto menu [toggle|open|close]")
			return nil
		}
	}
	if len(args) > 1 {
		return fail("Uso: kabuto menu [toggle|open|close]", 2)
	}
	action := "toggle"
	if len(args) == 1 {
		action = normalizeAction(strings.ToLower(strings.TrimSpace(args[0])))
	}
	if action != "toggle" && action != "open" && action != "close" {
		return fail(fmt.Sprintf("Acción inválida para menu: %q. Usa toggle, open o close.", args[0]), 2)
	}
	return runIpcCommand([]string{"menu", action})
}

func cmdPower(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println("Uso: kabuto power [toggle|open|close]")
			return nil
		}
	}
	if len(args) > 1 {
		return fail("Uso: kabuto power [toggle|open|close]", 2)
	}
	action := "toggle"
	if len(args) == 1 {
		action = normalizeAction(strings.ToLower(strings.TrimSpace(args[0])))
	}
	if action != "toggle" && action != "open" && action != "close" {
		return fail(fmt.Sprintf("Acción inválida para power: %q. Usa toggle, open o close.", args[0]), 2)
	}
	return runIpcCommand([]string{"power", action})
}

var panelCategories = []string{"rapidas", "barra-dock", "calendario", "musica", "audio", "fondos", "sistema", "escritorio", "atajos", "configs"}

const defaultPanelCategory = "calendario"

func cmdPanel(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Printf("Uso: kabuto panel [categoría|open [categoría]|toggle|close]\nCategorías: %s\n", strings.Join(panelCategories, ", "))
			return nil
		}
	}
	if len(args) > 2 {
		return fail("Uso: kabuto panel [categoría|open [categoría]|toggle|close]", 2)
	}
	if len(args) == 0 {
		return runIpcCommand([]string{"menu2", "open", defaultPanelCategory})
	}
	first := strings.ToLower(strings.TrimSpace(args[0]))
	if first == "toggle" || first == "alternar" {
		if len(args) != 1 {
			return fail("Uso: kabuto panel toggle", 2)
		}
		return runIpcCommand([]string{"menu2", "toggle"})
	}
	if first == "close" || first == "cerrar" {
		if len(args) != 1 {
			return fail("Uso: kabuto panel close", 2)
		}
		return runIpcCommand([]string{"menu2", "close"})
	}
	category := ""
	if first == "open" || first == "abrir" {
		if len(args) == 2 {
			category = strings.ToLower(strings.TrimSpace(args[1]))
		} else {
			category = defaultPanelCategory
		}
	} else {
		if len(args) == 2 {
			return fail("Uso: kabuto panel [categoría|open [categoría]|toggle|close]", 2)
		}
		category = first
	}
	if !containsString(panelCategories, category) {
		return fail(fmt.Sprintf("Categoría inválida para panel: %q. Válidas: %s", category, strings.Join(panelCategories, ", ")), 2)
	}
	return runIpcCommand([]string{"menu2", "open", category})
}

func containsString(list []string, value string) bool {
	for _, item := range list {
		if item == value {
			return true
		}
	}
	return false
}

func cmdIpc(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println("Uso: kabuto ipc <args...>   (se pasan a kabuto-shell-ipc)")
			return nil
		}
	}
	wrapper := findIpcWrapper()
	if wrapper == "" {
		return fail("No se encontró kabuto-shell-ipc en el PATH ni en ~/.local/bin.", 1)
	}
	code, err := runInherit(append([]string{wrapper}, args...), "kabuto-shell-ipc")
	if err != nil {
		return err
	}
	if code != 0 {
		return &cliError{code: code}
	}
	return nil
}

func cmdWm(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println("Uso: kabuto wm <args...>   (se pasan a kabuto-wm)")
			return nil
		}
	}
	command := findWMCommand()
	if len(command) == 0 {
		return fail("No se encontró kabuto-wm en el PATH ni en ~/.local/bin.", 1)
	}
	code, err := runInherit(append(command, args...), "kabuto-wm")
	if err != nil {
		return err
	}
	if code != 0 {
		return &cliError{code: code}
	}
	return nil
}

// --- check-update -----------------------------------------------------------

var availableRe = regexp.MustCompile(`^available\s+(\d+)\s+(clean|dirty)$`)

func readableUpdateState(raw, repo, branch string) string {
	line := ""
	var files []string
	trimmed := strings.TrimSpace(raw)
	if trimmed != "" {
		lines := strings.Split(trimmed, "\n")
		line = strings.TrimSpace(strings.TrimSuffix(lines[0], "\r"))
		for _, extra := range lines[1:] {
			name := strings.TrimSpace(strings.TrimSuffix(extra, "\r"))
			if name != "" {
				files = append(files, name)
			}
		}
	}
	switch line {
	case "uptodate":
		return "Kabuto Shell está al día. (uptodate)"
	case "offline":
		return "No se pudo comprobar el remoto (sin red o sin acceso a origin). (offline)"
	case "norepo":
		target := repo
		if target == "" {
			target = "(sin configurar)"
		}
		return fmt.Sprintf("No hay un repositorio git válido en %s. (norepo)", target)
	}
	if match := availableRe.FindStringSubmatch(line); match != nil {
		count, state := match[1], match[2]
		if state == "clean" {
			return fmt.Sprintf("Hay %s actualización(es) disponible(s) en la rama %s. Ejecuta «kabuto update» para aplicarla(s). (%s)", count, branch, line)
		}
		target := repo
		if target == "" {
			target = "(configurado)"
		}
		if len(files) > 0 {
			return fmt.Sprintf("Hay %s actualización(es) disponible(s), pero el repositorio %s tiene cambios locales; no se aplicará automáticamente. Archivos: %s. (%s)", count, target, strings.Join(files, ", "), line)
		}
		return fmt.Sprintf("Hay %s actualización(es) disponible(s), pero el repositorio %s tiene cambios locales; no se aplicará automáticamente. (%s)", count, target, line)
	}
	if line != "" {
		return "Estado de actualización: " + line
	}
	return "No se pudo determinar el estado de actualización."
}

func cmdCheckUpdate(args []string) error {
	for _, arg := range args {
		if arg == "-h" || arg == "--help" {
			fmt.Println("Uso: kabuto check-update")
			return nil
		}
		return fail(fmt.Sprintf("Opción desconocida para check-update: %s", arg), 2)
	}
	conf, err := readUpdateConf()
	if err != nil {
		fmt.Fprintf(os.Stderr, "No se pudo leer update.conf: %v\n", err)
		return &cliError{code: 1}
	}
	repo := ""
	branch := "main"
	if conf != nil {
		if value, ok := conf["repo"].(string); ok && strings.TrimSpace(value) != "" {
			repo = expandAbsolute(value)
		}
		if value, ok := conf["branch"].(string); ok && strings.TrimSpace(value) != "" {
			branch = strings.TrimSpace(value)
		}
	}
	script := kdeutil.FindAny("kabuto-update-check.sh")
	if script != "" {
		res := kdeutil.RunTimeout(30*time.Second, script, repo, branch)
		if res.Code == 0 {
			fmt.Println(readableUpdateState(res.Stdout, repo, branch))
			return nil
		}
		detail := strings.TrimSpace(res.Stderr)
		if detail == "" {
			detail = fmt.Sprintf("código %d", res.Code)
		}
		fmt.Fprintf(os.Stderr, "No se pudo comprobar la actualización: %s\n", detail)
		code := res.Code
		if code <= 0 {
			code = 1
		}
		return &cliError{code: code}
	}
	if conf == nil {
		fmt.Println("No se encontró kabuto-update-check.sh ni update.conf; no se puede comprobar si hay actualizaciones. Instala Kabuto Shell con ./install.sh o ejecuta desde el repositorio.")
		return nil
	}
	if repo == "" {
		fmt.Println("No hay repositorio configurado en update.conf y kabuto-update-check.sh no está instalado.")
		return nil
	}
	repoPath := expandAbsolute(repo)
	if !dirExists(repoPath) {
		fmt.Printf("El repositorio configurado no existe: %s.\n", repoPath)
		return nil
	}
	fmt.Printf("No se encontró kabuto-update-check.sh; no se pudo consultar el remoto. Repositorio configurado: %s (rama %s). Puedes usar «kabuto update» o reinstalar con ./install.sh.\n", repoPath, branch)
	return nil
}

var _ = json.Marshal
