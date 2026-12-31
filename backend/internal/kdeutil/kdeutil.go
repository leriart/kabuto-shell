// Paquete kdeutil reúne las utilidades mínimas que comparten los comandos Go
// de Kabuto Shell para apoyarse en las herramientas y archivos de KDE.
package kdeutil

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
)

// Result es el resultado de ejecutar una herramienta externa.
type Result struct {
	Stdout string
	Stderr string
	Code   int
	Err    error
}

// Run ejecuta un comando con un tiempo límite razonable para un CLI de escritorio.
func Run(name string, args ...string) Result {
	return RunTimeout(10*time.Second, name, args...)
}

// commandWaitDelay acota la espera de pipes heredados por nietos cuando el
// proceso principal ya terminó o el timeout lo mató.
const commandWaitDelay = time.Second

// MaxCommandOutputBytes acota lo que RunTimeout conserva por flujo (stdout y
// stderr por separado). Los consumidores actuales parsean salidas cortas
// (JSON de kscreen/matugen/ffprobe, líneas de D-Bus) muy por debajo de
// este tope; sin él, una herramienta verbosa o en bucle hasta el timeout
// llenaría la RAM sin límite. El excedente se descarta sin error: el
// código de salida se conserva y la salida truncada sigue sirviendo como
// diagnóstico, cayendo los parsers a sus respaldos actuales.
const MaxCommandOutputBytes = 8 << 20 // 8 MiB

// CappedBuffer conserva como mucho limit bytes y descarta el resto sin
// fallar, para que el hijo nunca se bloquee escribiendo en un pipe.
// No es seguro para uso concurrente: exec escribe cada flujo desde su
// propia goroutine, y aquí cada buffer tiene exactamente un flujo.
type CappedBuffer struct {
	buf       bytes.Buffer
	limit     int
	truncated bool // ya descartó bytes (diagnóstico interno/tests)
}

// NewCappedBuffer crea un destino de proceso que retiene como mucho limit
// bytes por flujo y siempre declara consumida toda la escritura.
func NewCappedBuffer(limit int) *CappedBuffer {
	return &CappedBuffer{limit: limit}
}

func (b *CappedBuffer) Write(p []byte) (int, error) {
	if b.limit > 0 && b.buf.Len() < b.limit {
		room := b.limit - b.buf.Len()
		if len(p) > room {
			b.buf.Write(p[:room])
			b.truncated = true
			// Se declara consumido todo: el hijo no debe ver EPIPE.
			return len(p), nil
		}
		b.buf.Write(p)
		return len(p), nil
	}
	if len(p) > 0 {
		b.truncated = true
	}
	return len(p), nil
}

func (b *CappedBuffer) String() string { return b.buf.String() }
func (b *CappedBuffer) Bytes() []byte  { return b.buf.Bytes() }
func (b *CappedBuffer) Len() int       { return b.buf.Len() }

// RunTimeout ejecuta un comando con timeout.
func RunTimeout(timeout time.Duration, name string, args ...string) Result {
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	cmd := exec.CommandContext(ctx, name, args...)
	cmd.WaitDelay = commandWaitDelay
	stdout := NewCappedBuffer(MaxCommandOutputBytes)
	stderr := NewCappedBuffer(MaxCommandOutputBytes)
	cmd.Stdout = stdout
	cmd.Stderr = stderr
	err := cmd.Run()
	code := 0
	if err != nil {
		var exitErr *exec.ExitError
		if errors.As(err, &exitErr) {
			code = exitErr.ExitCode()
		} else {
			code = 127
		}
	}
	return Result{Stdout: stdout.String(), Stderr: stderr.String(), Code: code, Err: err}
}

// Home devuelve el HOME expandido.
func Home() string {
	if home := os.Getenv("HOME"); home != "" {
		return home
	}
	if home, err := os.UserHomeDir(); err == nil {
		return home
	}
	return "/"
}

// ExpandHome expande ~ al inicio.
func ExpandHome(path string) string {
	path = strings.TrimSpace(path)
	if path == "~" {
		return Home()
	}
	if strings.HasPrefix(path, "~/") {
		return filepath.Join(Home(), path[2:])
	}
	return path
}

// Abs expande ~ y convierte a ruta absoluta.
func Abs(path string) string {
	path = ExpandHome(path)
	if abs, err := filepath.Abs(path); err == nil {
		return abs
	}
	return path
}

// ConfigHome respeta XDG_CONFIG_HOME.
func ConfigHome() string {
	if value := strings.TrimSpace(os.Getenv("XDG_CONFIG_HOME")); value != "" {
		return ExpandHome(value)
	}
	return filepath.Join(Home(), ".config")
}

// CacheHome respeta XDG_CACHE_HOME.
func CacheHome() string {
	if value := strings.TrimSpace(os.Getenv("XDG_CACHE_HOME")); value != "" {
		return ExpandHome(value)
	}
	return filepath.Join(Home(), ".cache")
}

// DataHome respeta XDG_DATA_HOME.
func DataHome() string {
	if value := strings.TrimSpace(os.Getenv("XDG_DATA_HOME")); value != "" {
		return ExpandHome(value)
	}
	return filepath.Join(Home(), ".local", "share")
}

// LocalBinDirs son los directorios de usuario donde se instalan los comandos.
func LocalBinDirs() []string {
	var dirs []string
	if value := strings.TrimSpace(os.Getenv("XDG_BIN_HOME")); value != "" {
		dirs = append(dirs, ExpandHome(value))
	}
	dirs = append(dirs, filepath.Join(Home(), ".local", "bin"))
	return dirs
}

// Which busca un ejecutable en PATH y en los directorios de usuario.
func Which(name string) string {
	if name == "" {
		return ""
	}
	if strings.ContainsRune(name, os.PathSeparator) {
		if isExecutable(name) {
			return name
		}
		return ""
	}
	if found, err := exec.LookPath(name); err == nil {
		return found
	}
	for _, dir := range LocalBinDirs() {
		candidate := filepath.Join(dir, name)
		if isExecutable(candidate) {
			return candidate
		}
	}
	return ""
}

// FindAny devuelve el primer ejecutable disponible de la lista.
func FindAny(names ...string) string {
	for _, name := range names {
		if found := Which(name); found != "" {
			return found
		}
	}
	return ""
}

func isExecutable(path string) bool {
	info, err := os.Stat(path)
	if err != nil || info.IsDir() {
		return false
	}
	return info.Mode()&0o111 != 0
}

// AtomicWrite escribe un archivo con temporal en el mismo directorio y rename.
func AtomicWrite(path string, data []byte, mode os.FileMode) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(dir, "."+filepath.Base(path)+".*.tmp")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	defer os.Remove(tmpName)
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Chmod(mode); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Sync(); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	return os.Rename(tmpName, path)
}

// ErrInvalidJSON marca los errores de validación de JSON de entrada
// (por ejemplo el defaultJSON de EnsureJSONFile) para que la CLI pueda
// responder con código de uso (2) en vez de error de ejecución (1).
var ErrInvalidJSON = errors.New("JSON inválido")

// WithFileLock ejecuta fn serializando lecturas-modificaciones-escrituras
// sobre path con un flock exclusivo sobre path+".lock" (el propio fichero de
// datos nunca se bloquea: se reemplaza por rename atómico y el inode cambia).
// Crea el directorio padre si falta. Es el patrón que kabuto-state usaba con
// su withLock interno; reutilízalo en cualquier comando que siga el mismo
// ciclo sin abrir más de una superficie de bloqueo por archivo.
func WithFileLock(path string, fn func() error) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	lockPath := path + ".lock"
	file, err := os.OpenFile(lockPath, os.O_CREATE|os.O_RDWR, 0o666)
	if err != nil {
		return err
	}
	defer file.Close()
	if err := syscall.Flock(int(file.Fd()), syscall.LOCK_EX); err != nil {
		return err
	}
	defer func() { _ = syscall.Flock(int(file.Fd()), syscall.LOCK_UN) }()
	return fn()
}

// EnsureJSONFile se asegura de que path existe como archivo, sin pisar nunca
// uno ya presente (aunque esté corrupto: creado=false y nil). Valida antes
// que defaultJSON es JSON bien formado y sin datos extra; si no lo es, devuelve
// error y no crea nada. Bajo WithFileLock crea los padres y, si el archivo
// falta, lo escribe atómicamente con AtomicWrite (temporal único + Sync +
// Rename). Devuelve created=true solo cuando esta llamada lo creó.
func EnsureJSONFile(path string, defaultJSON []byte) (created bool, err error) {
	if path == "" {
		return false, errors.New("ruta vacía")
	}
	var probe interface{}
	decoder := json.NewDecoder(bytes.NewReader(defaultJSON))
	if err := decoder.Decode(&probe); err != nil {
		return false, fmt.Errorf("JSON por defecto inválido: %w: %w", ErrInvalidJSON, err)
	}
	var extra interface{}
	if err := decoder.Decode(&extra); err == nil {
		return false, fmt.Errorf("JSON por defecto inválido: %w: datos extra tras el valor", ErrInvalidJSON)
	} else if !errors.Is(err, io.EOF) {
		return false, fmt.Errorf("JSON por defecto inválido: %w: %w", ErrInvalidJSON, err)
	}
	err = WithFileLock(path, func() error {
		if _, statErr := os.Stat(path); statErr == nil {
			created = false
			return nil
		} else if !errors.Is(statErr, os.ErrNotExist) {
			return statErr
		}
		if writeErr := AtomicWrite(path, defaultJSON, 0o644); writeErr != nil {
			return writeErr
		}
		created = true
		return nil
	})
	if err != nil {
		return false, err
	}
	return created, nil
}

// ReadJSONMap lee un archivo JSON que debe ser un objeto.
func ReadJSONMap(path string) (map[string]any, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var data map[string]any
	if err := json.Unmarshal(raw, &data); err != nil {
		return nil, err
	}
	return data, nil
}

// WriteJSON escribe un objeto JSON con sangría y salto final.
func WriteJSON(path string, payload any) error {
	raw, err := json.MarshalIndent(payload, "", "  ")
	if err != nil {
		return err
	}
	raw = append(raw, '\n')
	return AtomicWrite(path, raw, 0o644)
}

// PrintJSON imprime JSON compacto en una línea.
func PrintJSON(payload any) {
	raw, err := json.Marshal(payload)
	if err != nil {
		return
	}
	os.Stdout.Write(raw)
	os.Stdout.Write([]byte{'\n'})
}

// INIValue devuelve el valor de una clave en una sección de un INI.
func INIValue(text, section, key string) string {
	current := ""
	for _, raw := range strings.Split(text, "\n") {
		line := strings.TrimSpace(strings.TrimSuffix(raw, "\r"))
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			continue
		}
		if strings.HasPrefix(line, "[") && strings.HasSuffix(line, "]") {
			current = strings.TrimSpace(line[1 : len(line)-1])
			continue
		}
		if !strings.EqualFold(current, section) {
			continue
		}
		if name, value, found := strings.Cut(line, "="); found {
			if strings.EqualFold(strings.TrimSpace(name), key) {
				return strings.TrimSpace(value)
			}
		}
	}
	return ""
}

// ReadINIValue lee una clave de un INI.
func ReadINIValue(path, section, key string) string {
	raw, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	return INIValue(string(raw), section, key)
}

// WriteINIValue actualiza una clave conservando el resto del INI.
func WriteINIValue(path, section, key, value string) error {
	raw, _ := os.ReadFile(path)
	lines := strings.Split(strings.TrimSuffix(string(raw), "\n"), "\n")
	if len(lines) == 1 && lines[0] == "" {
		lines = nil
	}
	sectionIndex := -1
	for i, line := range lines {
		stripped := strings.TrimSpace(line)
		if strings.HasPrefix(stripped, "[") && strings.HasSuffix(stripped, "]") {
			if strings.EqualFold(strings.TrimSpace(stripped[1:len(stripped)-1]), section) {
				sectionIndex = i
				break
			}
		}
	}
	if sectionIndex < 0 {
		if len(lines) > 0 && strings.TrimSpace(lines[len(lines)-1]) != "" {
			lines = append(lines, "")
		}
		lines = append(lines, "["+section+"]")
		sectionIndex = len(lines) - 1
	}
	replaced := false
	for i := sectionIndex + 1; i < len(lines); i++ {
		stripped := strings.TrimSpace(lines[i])
		if strings.HasPrefix(stripped, "[") && strings.HasSuffix(stripped, "]") {
			break
		}
		if name, _, found := strings.Cut(stripped, "="); found {
			if strings.EqualFold(strings.TrimSpace(name), key) {
				lines[i] = key + "=" + value
				replaced = true
				break
			}
		}
	}
	if !replaced {
		insertAt := sectionIndex + 1
		lines = append(lines, "")
		copy(lines[insertAt+1:], lines[insertAt:])
		lines[insertAt] = key + "=" + value
	}
	return AtomicWrite(path, []byte(strings.Join(lines, "\n")+"\n"), 0o644)
}

// KConfigFile convierte un nombre de archivo de KDE en ruta en XDG_CONFIG_HOME.
func KConfigFile(name string) string {
	if filepath.IsAbs(name) {
		return name
	}
	return filepath.Join(ConfigHome(), name)
}

// KConfigRead lee una clave con kreadconfig6 si existe, o del INI directamente.
func KConfigRead(file, group, key string) string {
	if tool := Which("kreadconfig6"); tool != "" {
		res := Run(tool, "--file", file, "--group", group, "--key", key)
		if value := strings.TrimSpace(res.Stdout); res.Code == 0 && value != "" {
			return value
		}
	}
	return ReadINIValue(KConfigFile(file), group, key)
}

// KConfigWrite escribe una clave con kwriteconfig6 si existe, o en el INI.
func KConfigWrite(file, group, key, value string, notify bool) bool {
	if tool := Which("kwriteconfig6"); tool != "" {
		args := []string{"--file", file, "--group", group, "--key", key, value}
		if notify {
			args = append(args, "--notify")
		}
		res := Run(tool, args...)
		return res.Code == 0
	}
	if err := WriteINIValue(KConfigFile(file), group, key, value); err != nil {
		return false
	}
	if notify {
		// Sin kwriteconfig6 no hay señal KConfigWatcher; se intenta avisar a
		// KWin de forma best-effort si está en el bus.
		if qdbus := Which("qdbus6"); qdbus != "" {
			Run(qdbus, "org.kde.KWin", "/KWin", "org.kde.KWin.reconfigure")
		}
	}
	return true
}

// ReadFile devuelve el contenido de un archivo o "" si no existe.
func ReadFile(path string) string {
	raw, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	return string(raw)
}

// ReadBootID devuelve el identificador del arranque actual.
func ReadBootID() string {
	return strings.TrimSpace(ReadFile("/proc/sys/kernel/random/boot_id"))
}

// BootTime devuelve los segundos epoch del arranque (0 si no se sabe).
func BootTime() float64 {
	for _, line := range strings.Split(ReadFile("/proc/stat"), "\n") {
		if strings.HasPrefix(line, "btime ") {
			fields := strings.Fields(line)
			if len(fields) < 2 {
				return 0
			}
			value, err := strconv.ParseFloat(fields[1], 64)
			if err == nil {
				return value
			}
			return 0
		}
	}
	return 0
}
