package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
)

// Contrato de eco para QML (oleada 3) — ver informe al maestro.
// kabuto-state replace re-codifica el objeto con encodeJSON (SetEscapeHTML(false)):
// claves de mapa ordenadas alfabéticamente (encoding/json ordena map[string]any),
// sin escapar <>& como \u003c. Los números preservan su literal (UseNumber).
// Por eso el texto escrito NO es verbatim el payload de QML (JSON.stringify de
// ThemeStyle): la detección de eco por comparación === (inflightRicesPayload /
// lastRicesPayload) deja de casar y debe pasar a comparar el JSON ya aplicado:
// parsear el texto leído con JSON.parse y comparar sus claves/estructura con el
// estado en memoria (p. ej. JSON.stringify(sorted(parsed)) === JSON.stringify(sorted(inflight))),
// o guardar tras replace con éxito el payload CANÓNICO (parse+stringify ordenado
// en QML) y comparar contra ese. No comparar el texto crudo del archivo con el
// payload enviado. Este subcomando además no toca el fichero ante entrada
// inválida (exit 2), así que un eco "casi igual" que difiera solo en orden se
// tratará como cambio externo — debe normalizarse en QML.

// runReplace implementa `kabuto-state replace <archivo>`: lee el JSON completo
// desde stdin (sin límite de argv), valida UN único valor objeto y, bajo
// WithFileLock, escribe el objeto EXACTAMENTE (reemplazo total: las claves
// ausentes desaparecen; {} es válido). Un fichero corrupto previo se sobrescribe
// (es reemplazo total). Devuelve las claves top-level escritas.
func runReplace(path string) (int, error) {
	if path == "" {
		return 0, errors.New("replace: falta <archivo>")
	}
	data, err := io.ReadAll(io.LimitReader(os.Stdin, maxStateInputBytes+1))
	if err != nil {
		return 0, fmt.Errorf("replace: leer stdin: %w", err)
	}
	if len(data) > maxStateInputBytes {
		return 0, fmt.Errorf("replace: entrada mayor que %d bytes", maxStateInputBytes)
	}
	trimmed := bytes.TrimSpace(data)
	if len(trimmed) == 0 {
		return 0, errors.New("replace: entrada vacía")
	}
	// decodeJSON exige un único valor JSON sin datos extra (vía Decoder).
	value, err := decodeJSON(trimmed)
	if err != nil {
		return 0, fmt.Errorf("replace: JSON inválido: %w", err)
	}
	obj, ok := value.(map[string]interface{})
	if !ok {
		return 0, errors.New("replace: se esperaba un único objeto JSON")
	}
	// Defensa: decodeJSON ya rechaza datos extra; verificar también que el
	// primer byte sea '{' (un array/string/number ya falló arriba, pero el
	// contrato es "objeto", explícito).
	if trimmed[0] != '{' {
		return 0, errors.New("replace: se esperaba un objeto JSON")
	}
	keys := len(obj)
	err = withLock(path, func() error {
		// Reemplazo total: NO leemos el fichero previo (merge conserva claves
		// ausentes => fantasma tras reset; corrupto previo se sobrescribe).
		return atomicWrite(path, obj)
	})
	if err != nil {
		return 0, fmt.Errorf("replace: escribir %s: %w", path, err)
	}
	return keys, nil
}

func replaceMain(args []string) int {
	if len(args) != 2 {
		fmt.Fprintln(os.Stderr, "kabuto-state: uso: kabuto-state replace <archivo> < <json>")
		return 2
	}
	keys, err := runReplace(args[1])
	if err != nil {
		fmt.Fprintln(os.Stderr, "kabuto-state:", err)
		return 2
	}
	printJSON(map[string]interface{}{"path": args[1], "keys": json.Number(fmt.Sprint(keys))})
	return 0
}
