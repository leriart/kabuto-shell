package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"

	"kabuto/backend/internal/kdeutil"
)

// errEnsureInvalid marca manifiestos o entradas inválidas de ensure-many para
// que la CLI responda con código de uso (2). Un error de E/S al crear un
// archivo no se envuelve aquí y sale como 1.
var errEnsureInvalid = errors.New("manifiesto ensure-many inválido")

// ensureManifestEntry es una línea del manifiesto de ensure-many: la ruta a
// asegurar y su JSON por defecto (cualquier valor JSON válido).
type ensureManifestEntry struct {
	Path    string          `json:"path"`
	Default json.RawMessage `json:"default"`
}

// ensureResult es el resultado por entrada de ensure/ensure-many.
type ensureResult struct {
	Path    string `json:"path"`
	Created bool   `json:"created"`
}

// ensureMany lee el manifiesto (un array JSON de {"path","default"}) y
// asegura cada entrada en este mismo proceso vía kdeutil.EnsureJSONFile.
// Valida TODO el manifiesto antes de crear nada: si una entrada es inválida
// (ruta vacía, sin default o default no JSON) devuelve errEnsureInvalid sin
// haber creado ningún archivo. Las entradas ya creadas en una ejecución
// anterior no se pisan (created=false); la segunda llamada es idempotente.
func ensureMany(manifestPath string) ([]ensureResult, error) {
	raw, err := os.ReadFile(manifestPath)
	if err != nil {
		return nil, fmt.Errorf("%w: no se puede leer el manifiesto: %w", errEnsureInvalid, err)
	}
	entries, err := decodeEnsureManifest(raw)
	if err != nil {
		return nil, err
	}
	results := make([]ensureResult, 0, len(entries))
	for _, entry := range entries {
		created, err := kdeutil.EnsureJSONFile(entry.Path, entry.Default)
		if err != nil {
			return nil, err
		}
		results = append(results, ensureResult{Path: entry.Path, Created: created})
	}
	return results, nil
}

func decodeEnsureManifest(raw []byte) ([]ensureManifestEntry, error) {
	decoder := json.NewDecoder(bytes.NewReader(raw))
	var entries []ensureManifestEntry
	if err := decoder.Decode(&entries); err != nil {
		return nil, fmt.Errorf("%w: manifiesto no es un array JSON: %w", errEnsureInvalid, err)
	}
	var extra interface{}
	if err := decoder.Decode(&extra); err == nil {
		return nil, fmt.Errorf("%w: datos extra tras el manifiesto", errEnsureInvalid)
	} else if !errors.Is(err, io.EOF) {
		return nil, fmt.Errorf("%w: %w", errEnsureInvalid, err)
	}
	for index, entry := range entries {
		if entry.Path == "" {
			return nil, fmt.Errorf("%w: entrada %d sin path", errEnsureInvalid, index)
		}
		if len(bytes.TrimSpace(entry.Default)) == 0 {
			return nil, fmt.Errorf("%w: entrada %d (%s) sin default", errEnsureInvalid, index, entry.Path)
		}
		// RawMessage ya garantiza JSON bien formado al decodificar el
		// manifiesto; la validación explícita deja el errorIndex claro.
		var probe interface{}
		if err := json.Unmarshal(entry.Default, &probe); err != nil {
			return nil, fmt.Errorf("%w: entrada %d (%s) con default inválido: %w", errEnsureInvalid, index, entry.Path, err)
		}
	}
	return entries, nil
}
