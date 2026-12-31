package kdeutil

import (
	"strings"
	"testing"
	"time"
)

// La salida corta se conserva intacta y el código de salida se respeta.
func TestRunTimeoutPreservesShortOutput(t *testing.T) {
	res := RunTimeout(5*time.Second, "sh", "-c", "printf 'hola\\n'; printf 'err\\n' >&2")
	if res.Code != 0 {
		t.Fatalf("Code = %d, quiero 0 (Err=%v)", res.Code, res.Err)
	}
	if res.Stdout != "hola\n" || res.Stderr != "err\n" {
		t.Fatalf("_stdout=%q stderr=%q, quiero %q/%q", res.Stdout, res.Stderr, "hola\n", "err\n")
	}
}

// Un hijo que escribe por encima del tope no puede llenar la RAM: la
// salida retenida queda acotada, el truncado no se convierte en error
// funcional (el código de salida del hijo se conserva) y el hijo no se
// bloquea en el pipe.
func TestRunTimeoutCapsOutputAboveLimit(t *testing.T) {
	start := time.Now()
	res := RunTimeout(10*time.Second, "sh", "-c",
		"head -c 9000000 /dev/zero | tr '\\0' x; "+
			"head -c 9000000 /dev/zero | tr '\\0' y >&2; exit 3")
	elapsed := time.Since(start)
	if elapsed > 8*time.Second {
		t.Fatalf("RunTimeout tardó %v: el hijo se bloqueó escribiendo", elapsed)
	}
	if res.Code != 3 {
		t.Fatalf("Code = %d, quiero 3 (el del hijo); Err=%v", res.Code, res.Err)
	}
	if len(res.Stdout) != MaxCommandOutputBytes {
		t.Fatalf("len(Stdout) = %d, quiero el tope %d", len(res.Stdout), MaxCommandOutputBytes)
	}
	if strings.Trim(res.Stdout, "x") != "" {
		t.Fatal("Stdout conserva bytes ajenos al prefijo del hijo")
	}
	if len(res.Stderr) != MaxCommandOutputBytes {
		t.Fatalf("len(Stderr) = %d, quiero el tope %d", len(res.Stderr), MaxCommandOutputBytes)
	}
	if strings.Trim(res.Stderr, "y") != "" {
		t.Fatal("Stderr conserva bytes ajenos al prefijo del hijo")
	}
}

// El buffer declarado consume todo lo escrito aunque descarte el excedente,
// para que exec no entregue EPIPE al hijo.
func TestCappedBufferTruncatesAndConsumesAll(t *testing.T) {
	b := NewCappedBuffer(4)
	if n, err := b.Write([]byte("ab")); err != nil || n != 2 {
		t.Fatalf("Write(ab) = %d, %v; quiero 2, nil", n, err)
	}
	if n, err := b.Write([]byte("cdef")); err != nil || n != 4 {
		t.Fatalf("Write(cdef) = %d, %v; quiero 4 consumidos, nil", n, err)
	}
	if n, err := b.Write([]byte("ghi")); err != nil || n != 3 {
		t.Fatalf("Write(ghi) = %d, %v; quiero 3 consumidos, nil", n, err)
	}
	if got := b.String(); got != "abcd" {
		t.Fatalf("contenido = %q, quiero %q", got, "abcd")
	}
	if !b.truncated {
		t.Fatal("truncated = false tras descartar bytes")
	}
}
