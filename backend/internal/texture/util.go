// Paquete texture implementa el backend Go de texturas para la apariencia
// «Textura» de Kabuto Shell: caché de imágenes fijas y atlas PNG de
// animaciones (GIF y vídeo) listos para pintar en QML.
package texture

import (
	"bytes"
	"context"
	"crypto/sha1"
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// Error es un error controlado del CLI con mensaje y código de salida.
type Error struct {
	Message string
	Code    int
}

func (e *Error) Error() string { return e.Message }

// NewError crea un error controlado; un código 0 se trata como 1.
func NewError(message string, code int) *Error {
	if code == 0 {
		code = 1
	}
	return &Error{Message: message, Code: code}
}

// MarshalCompact serializa JSON compacto sin escapar HTML.
func MarshalCompact(payload any) ([]byte, error) {
	var buffer bytes.Buffer
	encoder := json.NewEncoder(&buffer)
	encoder.SetEscapeHTML(false)
	if err := encoder.Encode(payload); err != nil {
		return nil, err
	}
	out := buffer.Bytes()
	if len(out) > 0 && out[len(out)-1] == '\n' {
		out = out[:len(out)-1]
	}
	return out, nil
}

// EmitJSON escribe una línea JSON compacta en el escritor indicado.
func EmitJSON(writer *os.File, payload any) {
	data, err := MarshalCompact(payload)
	if err != nil {
		data = []byte(`{"error":"no se pudo serializar la respuesta"}`)
	}
	_, _ = writer.Write(append(data, '\n'))
}

// EmitError escribe el error como JSON compacto por stderr.
func EmitError(message string) {
	EmitJSON(os.Stderr, map[string]string{"error": message})
}

// ExpandUser expande "~" y "~/..." usando el HOME del proceso.
func ExpandUser(path string) string {
	if path == "~" || strings.HasPrefix(path, "~/") {
		home, err := os.UserHomeDir()
		if err == nil && home != "" {
			if path == "~" {
				return home
			}
			return home + path[1:]
		}
	}
	return path
}

// CacheDirFor resuelve la caché de Kabuto: --cache literal o XDG.
func CacheDirFor(explicit string) string {
	if explicit != "" {
		expanded := ExpandUser(explicit)
		if abs, err := filepath.Abs(expanded); err == nil {
			return abs
		}
		return filepath.Clean(expanded)
	}
	xdg := strings.TrimSpace(os.Getenv("XDG_CACHE_HOME"))
	var base string
	if xdg != "" {
		base = ExpandUser(xdg)
	} else {
		home, err := os.UserHomeDir()
		if err != nil || home == "" {
			home = "."
		}
		base = filepath.Join(home, ".cache")
	}
	joined := filepath.Join(base, "kabuto")
	if abs, err := filepath.Abs(joined); err == nil {
		return abs
	}
	return filepath.Clean(joined)
}

// AtomicWriteJSON escribe JSON compacto con temporal en el mismo directorio.
func AtomicWriteJSON(path string, payload any) error {
	data, err := MarshalCompact(payload)
	if err != nil {
		return err
	}
	return writeFileAtomic(path, append(data, '\n'))
}

// writeFileAtomic escribe bytes en path usando temporal + rename atómico.
func writeFileAtomic(path string, data []byte) error {
	parent := filepath.Dir(path)
	if err := os.MkdirAll(parent, 0o755); err != nil {
		return err
	}
	tmp, err := os.CreateTemp(parent, "."+filepath.Base(path)+"-*.tmp")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = tmp.Close()
			_ = os.Remove(tmpName)
		}
	}()
	if _, err := tmp.Write(data); err != nil {
		return err
	}
	if err := tmp.Sync(); err != nil {
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Chmod(tmpName, 0o644); err != nil {
		return err
	}
	if err := os.Rename(tmpName, path); err != nil {
		return err
	}
	cleanup = false
	return nil
}

type cmdResult struct {
	stdout     []byte
	stderr     []byte
	returncode int
}

// runCommand ejecuta un subproceso con timeout; devuelve nil si no arranca o
// si expira.
func runCommand(command []string, timeout time.Duration) *cmdResult {
	if len(command) == 0 || strings.TrimSpace(command[0]) == "" {
		return nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	cmd := exec.CommandContext(ctx, command[0], command[1:]...)
	cmd.WaitDelay = time.Second
	stdout := kdeutil.NewCappedBuffer(kdeutil.MaxCommandOutputBytes)
	stderr := kdeutil.NewCappedBuffer(kdeutil.MaxCommandOutputBytes)
	cmd.Stdout = stdout
	cmd.Stderr = stderr
	err := cmd.Run()
	if ctx.Err() != nil {
		return nil
	}
	if err != nil {
		var exitErr *exec.ExitError
		if !errors.As(err, &exitErr) {
			return nil
		}
		return &cmdResult{
			stdout:     stdout.Bytes(),
			stderr:     stderr.Bytes(),
			returncode: exitErr.ExitCode(),
		}
	}
	return &cmdResult{
		stdout:     stdout.Bytes(),
		stderr:     stderr.Bytes(),
		returncode: 0,
	}
}

func isFile(path string) bool {
	info, err := os.Stat(path)
	if err != nil {
		return false
	}
	return info.Mode().IsRegular()
}

// resolveTool usa la ruta explícita o busca el binario en PATH.
func resolveTool(explicit string, name string) string {
	if explicit != "" {
		return ExpandUser(explicit)
	}
	path, err := exec.LookPath(name)
	if err != nil {
		return ""
	}
	return path
}

// extension devuelve la extensión en minúsculas, incluido el punto.
func extension(path string) string {
	base := filepath.Base(path)
	index := strings.LastIndex(base, ".")
	if index <= 0 || index == len(base)-1 {
		return ""
	}
	return strings.ToLower(base[index:])
}

func realPath(path string) string {
	if resolved, err := filepath.EvalSymlinks(path); err == nil {
		if abs, err := filepath.Abs(resolved); err == nil {
			return abs
		}
		return resolved
	}
	if abs, err := filepath.Abs(path); err == nil {
		return abs
	}
	return path
}

func sha1Hex(value string) string {
	sum := sha1.Sum([]byte(value))
	return hex.EncodeToString(sum[:])
}

func clampOption(value, def, minValue, maxValue int) int {
	if value <= 0 {
		return def
	}
	if value < minValue {
		return minValue
	}
	if value > maxValue {
		return maxValue
	}
	return value
}
