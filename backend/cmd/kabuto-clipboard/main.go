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

func recordClipboard(text string) error {
	return withHistory(historyPath(), func(existing []interface{}) ([]interface{}, error) {
		items := make([]interface{}, 0, maxItems)
		for _, item := range existing {
			obj, ok := item.(map[string]interface{})
			if !ok {
				continue
			}
			if previous, ok := obj["text"].(string); ok && previous == text {
				continue
			}
			items = append(items, obj)
		}
		entry := map[string]interface{}{
			"text": text,
			"ts":   float64(time.Now().UnixNano()) / 1e9,
		}
		items = append([]interface{}{entry}, items...)
		if len(items) > maxItems {
			items = items[:maxItems]
		}
		return items, nil
	})
}

func clearHistory() error {
	return withHistory(historyPath(), func([]interface{}) ([]interface{}, error) {
		return make([]interface{}, 0), nil
	})
}

func parseRemoveIndex(args []string) (int, error) {
	raw := ""
	switch {
	case len(args) == 1 && strings.HasPrefix(args[0], "--index="):
		raw = strings.TrimPrefix(args[0], "--index=")
	case len(args) == 2 && args[0] == "--index":
		raw = args[1]
	default:
		return 0, errors.New("uso: kabuto-clipboard remove --index N")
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

func main() {
	args := os.Args[1:]
	if len(args) > 0 {
		switch args[0] {
		case "clear":
			if len(args) != 1 {
				fmt.Fprintln(os.Stderr, "uso: kabuto-clipboard clear")
				os.Exit(2)
			}
			if err := clearHistory(); err != nil {
				fmt.Fprintln(os.Stderr, "kabuto-clipboard:", err)
				os.Exit(1)
			}
			return
		case "remove":
			index, err := parseRemoveIndex(args[1:])
			if err == nil {
				err = removeHistory(index)
			}
			if err != nil {
				fmt.Fprintln(os.Stderr, "kabuto-clipboard:", err)
				os.Exit(1)
			}
			return
		default:
			fmt.Fprintln(os.Stderr, "uso: kabuto-clipboard [clear | remove --index N]")
			os.Exit(2)
		}
	}

	// wl-paste marca así lo que copia un gestor de contraseñas.
	if strings.EqualFold(strings.TrimSpace(os.Getenv("CLIPBOARD_STATE")), "sensitive") {
		return
	}
	raw, err := io.ReadAll(os.Stdin)
	if err != nil || len(raw) == 0 {
		return
	}
	if bytes.IndexByte(raw, 0) >= 0 {
		return
	}
	if !utf8.Valid(raw) {
		return
	}
	text := string(raw)
	if strings.TrimSpace(text) == "" {
		return
	}
	text = truncateRunes(text, maxChars)
	_ = recordClipboard(text)
}
