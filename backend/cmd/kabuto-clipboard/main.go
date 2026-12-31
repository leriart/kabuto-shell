// Guarda el portapapeles de Wayland en un historial JSON pequeño.
//
// wl-paste --watch ejecuta este binario con el contenido actual en stdin cada
// vez que cambia el portapapeles. El archivo se escribe de forma atómica y con
// bloqueo para no perder entradas si llegan dos cambios seguidos.
package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"syscall"
	"time"
	"unicode/utf8"
)

const (
	maxItems = 40
	maxChars = 100000
)

func cacheDir() string {
	cache := os.Getenv("XDG_CACHE_HOME")
	if cache == "" {
		home := os.Getenv("HOME")
		if home == "" {
			if resolved, err := os.UserHomeDir(); err == nil {
				home = resolved
			} else {
				home = "."
			}
		}
		cache = filepath.Join(home, ".cache")
	}
	return cache
}

func historyPath() string {
	return filepath.Join(cacheDir(), "kabuto", "clipboard-history.json")
}

func decodeJSON(data []byte) interface{} {
	decoder := json.NewDecoder(bytes.NewReader(data))
	decoder.UseNumber()
	var value interface{}
	if err := decoder.Decode(&value); err != nil {
		return nil
	}
	return value
}

func encodeJSON(payload interface{}) ([]byte, error) {
	var buffer bytes.Buffer
	encoder := json.NewEncoder(&buffer)
	encoder.SetEscapeHTML(false)
	if err := encoder.Encode(payload); err != nil {
		return nil, err
	}
	return bytes.TrimSuffix(buffer.Bytes(), []byte("\n")), nil
}

func load(path string) []interface{} {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil
	}
	decoded := decodeJSON(data)
	obj, ok := decoded.(map[string]interface{})
	if !ok {
		return nil
	}
	items, ok := obj["items"].([]interface{})
	if !ok {
		return nil
	}
	return items
}

func save(path string, items []interface{}) error {
	if items == nil {
		items = make([]interface{}, 0)
	}
	directory := filepath.Dir(path)
	if err := os.MkdirAll(directory, 0o755); err != nil {
		return err
	}
	encoded, err := encodeJSON(map[string]interface{}{"items": items})
	if err != nil {
		return err
	}
	tmp, err := os.CreateTemp(directory, ".clipboard-*.json")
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
	if _, err := tmp.Write(encoded); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Sync(); err != nil {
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

func truncateRunes(text string, limit int) string {
	if utf8.RuneCountInString(text) <= limit {
		return text
	}
	count := 0
	for index := range text {
		if count == limit {
			return text[:index]
		}
		count++
	}
	return text
}

// readClipboardInput lee stdin con un tope de bytes (4 bytes por carácter más
// margen) para que copiar un texto gigante no agote la memoria; después aplica
// las mismas validaciones que antes (NUL, UTF-8, blanco).
func readClipboardInput(reader io.Reader) (string, bool) {
	limit := maxChars*utf8.UTFMax + utf8.UTFMax
	raw, err := io.ReadAll(io.LimitReader(reader, int64(limit)+1))
	if err != nil || len(raw) == 0 {
		return "", false
	}
	if len(raw) > limit {
		raw = raw[:limit]
		for trim := 0; trim < utf8.UTFMax && len(raw) > 0 && !utf8.Valid(raw); trim++ {
			raw = raw[:len(raw)-1]
		}
	}
	if bytes.IndexByte(raw, 0) >= 0 || !utf8.Valid(raw) {
		return "", false
	}
	text := string(raw)
	if strings.TrimSpace(text) == "" {
		return "", false
	}
	return truncateRunes(text, maxChars), true
}

// withHistory carga, transforma y guarda el historial bajo el mismo bloqueo
// exclusivo que usa el watcher. Si la transformación falla no se guarda nada.
func withHistory(path string, update func([]interface{}) ([]interface{}, error)) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	lock, err := os.OpenFile(path+".lock", os.O_CREATE|os.O_RDWR, 0o666)
	if err != nil {
		return err
	}
	defer lock.Close()
	if err := syscall.Flock(int(lock.Fd()), syscall.LOCK_EX); err != nil {
		return err
	}
	defer func() { _ = syscall.Flock(int(lock.Fd()), syscall.LOCK_UN) }()

	items := load(path)
	if items == nil {
		items = make([]interface{}, 0)
	}
	next, err := update(items)
	if err != nil {
		return err
	}
	return save(path, next)
}

func entryPinned(item interface{}) bool {
	obj, ok := item.(map[string]interface{})
	if !ok {
		return false
	}
	pinned, _ := obj["pinned"].(bool)
	return pinned
}

// Las entradas fijadas van delante conservando su orden relativo; el resto
// mantiene el orden de llegada (más reciente primero).
func orderPinnedFirst(items []interface{}) []interface{} {
	pinned := make([]interface{}, 0, len(items))
	rest := make([]interface{}, 0, len(items))
	for _, item := range items {
		if entryPinned(item) {
			pinned = append(pinned, item)
		} else {
			rest = append(rest, item)
		}
	}
	return append(pinned, rest...)
}

// El tope maxItems cuenta sólo las entradas no fijadas: las fijadas quedan
// exentas para no desaparecer al copiar cosas nuevas.
func trimHistory(items []interface{}) []interface{} {
	result := make([]interface{}, 0, len(items))
	nonPinned := 0
	for _, item := range items {
		if entryPinned(item) {
			result = append(result, item)
			continue
		}
		if nonPinned >= maxItems {
			continue
		}
		nonPinned++
		result = append(result, item)
	}
	return result
}

func recordClipboard(text string) error {
	return withHistory(historyPath(), func(existing []interface{}) ([]interface{}, error) {
		items := make([]interface{}, 0, len(existing)+1)
		pinned := false
		for _, item := range existing {
			obj, ok := item.(map[string]interface{})
			if !ok {
				continue
			}
			if previous, ok := obj["text"].(string); ok && previous == text {
				if value, _ := obj["pinned"].(bool); value {
					pinned = true
				}
				continue
			}
			items = append(items, obj)
		}
		entry := map[string]interface{}{
			"text": text,
			"ts":   float64(time.Now().UnixNano()) / 1e9,
		}
		if pinned {
			entry["pinned"] = true
		}
		items = append([]interface{}{entry}, items...)
		return trimHistory(orderPinnedFirst(items)), nil
	})
}

func clearHistory(keepPinned bool) error {
	return withHistory(historyPath(), func(items []interface{}) ([]interface{}, error) {
		result := make([]interface{}, 0)
		if keepPinned {
			for _, item := range items {
				if entryPinned(item) {
					result = append(result, item)
				}
			}
		}
		return result, nil
	})
}

func parseIndexArgs(args []string, usage string) (int, error) {
	raw := ""
	switch {
	case len(args) == 1 && strings.HasPrefix(args[0], "--index="):
		raw = strings.TrimPrefix(args[0], "--index=")
	case len(args) == 2 && args[0] == "--index":
		raw = args[1]
	default:
		return 0, errors.New(usage)
	}
	index, err := strconv.Atoi(strings.TrimSpace(raw))
	if err != nil {
		return 0, fmt.Errorf("índice inválido: %q", raw)
	}
	return index, nil
}

func removeHistory(index int) error {
	return withHistory(historyPath(), func(items []interface{}) ([]interface{}, error) {
		if index < 0 || index >= len(items) {
			return nil, fmt.Errorf("índice %d fuera de rango (historial con %d elementos)", index, len(items))
		}
		result := make([]interface{}, 0, len(items)-1)
		result = append(result, items[:index]...)
		result = append(result, items[index+1:]...)
		return result, nil
	})
}

func setPinned(index int, pinned bool) error {
	return withHistory(historyPath(), func(items []interface{}) ([]interface{}, error) {
		if index < 0 || index >= len(items) {
			return nil, fmt.Errorf("índice %d fuera de rango (historial con %d elementos)", index, len(items))
		}
		obj, ok := items[index].(map[string]interface{})
		if !ok {
			return nil, fmt.Errorf("la entrada %d no es válida", index)
		}
		if pinned {
			obj["pinned"] = true
		} else {
			delete(obj, "pinned")
		}
		items[index] = obj
		return trimHistory(orderPinnedFirst(items)), nil
	})
}

func main() {
	args := os.Args[1:]
	if len(args) > 0 {
		switch args[0] {
		case "clear":
			keepPinned := false
			if len(args) == 2 && args[1] == "--keep-pinned" {
				keepPinned = true
			} else if len(args) != 1 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-clipboard clear [--keep-pinned]")
				os.Exit(2)
			}
			if err := clearHistory(keepPinned); err != nil {
				fmt.Fprintln(os.Stderr, "kabuto-clipboard:", err)
				os.Exit(1)
			}
			return
		case "remove", "pin", "unpin":
			index, err := parseIndexArgs(args[1:],
				"uso: kabuto-clipboard "+args[0]+" --index N")
			if err == nil {
				switch args[0] {
				case "remove":
					err = removeHistory(index)
				case "pin":
					err = setPinned(index, true)
				case "unpin":
					err = setPinned(index, false)
				}
			}
			if err != nil {
				fmt.Fprintln(os.Stderr, "kabuto-clipboard:", err)
				os.Exit(1)
			}
			return
		default:
			fmt.Fprintln(os.Stderr, "uso: kabuto-clipboard [clear [--keep-pinned] | remove --index N | pin --index N | unpin --index N]")
			os.Exit(2)
		}
	}

	// wl-paste marca así lo que copia un gestor de contraseñas.
	if strings.EqualFold(strings.TrimSpace(os.Getenv("CLIPBOARD_STATE")), "sensitive") {
		return
	}
	text, ok := readClipboardInput(os.Stdin)
	if !ok {
		return
	}
	_ = recordClipboard(text)
}
