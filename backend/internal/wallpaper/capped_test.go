package wallpaper

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// La salida corta se conserva intacta y el código de salida se respeta.
func TestRunCommandPreservesShortOutput(t *testing.T) {
	dir := t.TempDir()
	stub := filepath.Join(dir, "tool")
	if err := os.WriteFile(stub, []byte("#!/bin/sh\nprintf 'hola\\n'\nprintf 'err\\n' >&2\n"), 0o755); err != nil {
		t.Fatal(err)
	}
	res := runCommand([]string{stub}, 5*time.Second)
	if res == nil {
		t.Fatal("runCommand = nil, quiero resultado con code 0")
	}
	if res.returncode != 0 {
		t.Fatalf("returncode = %d, quiero 0", res.returncode)
	}
	if string(res.stdout) != "hola\n" || string(res.stderr) != "err\n" {
		t.Fatalf("stdout=%q stderr=%q, quiero %q/%q", res.stdout, res.stderr, "hola\n", "err\n")
	}
}

// Un hijo que escribe por encima del tope no puede llenar la RAM: la salida
// retenida queda acotada, el truncado no se convierte en error funcional
// (el código de salida del hijo se conserva) y el hijo no se bloquea.
func TestRunCommandCapsOutputAboveLimit(t *testing.T) {
	dir := t.TempDir()
	stub := filepath.Join(dir, "tool")
	script := "#!/bin/sh\n" +
		"head -c 9000000 /dev/zero | tr '\\0' x\n" +
		"head -c 9000000 /dev/zero | tr '\\0' y >&2\n" +
		"exit 3\n"
	if err := os.WriteFile(stub, []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	start := time.Now()
	res := runCommand([]string{stub}, 10*time.Second)
	elapsed := time.Since(start)
	if elapsed > 8*time.Second {
		t.Fatalf("runCommand tardó %v: el hijo se bloqueó escribiendo", elapsed)
	}
	if res == nil {
		t.Fatal("runCommand = nil tras truncar; el truncado no debe anular el resultado")
	}
	if res.returncode != 3 {
		t.Fatalf("returncode = %d, quiero 3 (el del hijo)", res.returncode)
	}
	if len(res.stdout) != kdeutil.MaxCommandOutputBytes {
		t.Fatalf("len(stdout) = %d, quiero el tope %d", len(res.stdout), kdeutil.MaxCommandOutputBytes)
	}
	if strings.Trim(string(res.stdout), "x") != "" {
		t.Fatal("stdout conserva bytes ajenos al prefijo del hijo")
	}
	if len(res.stderr) != kdeutil.MaxCommandOutputBytes {
		t.Fatalf("len(stderr) = %d, quiero el tope %d", len(res.stderr), kdeutil.MaxCommandOutputBytes)
	}
	if strings.Trim(string(res.stderr), "y") != "" {
		t.Fatal("stderr conserva bytes ajenos al prefijo del hijo")
	}
}
