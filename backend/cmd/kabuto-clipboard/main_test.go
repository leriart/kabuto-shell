package main

import (
	"strings"
	"testing"
	"unicode/utf8"
)

func TestReadClipboardInputTruncatesByRunes(t *testing.T) {
	text, ok := readClipboardInput(strings.NewReader(strings.Repeat("é", maxChars+25)))
	if !ok {
		t.Fatal("entrada UTF-8 válida rechazada")
	}
	if got := utf8.RuneCountInString(text); got != maxChars {
		t.Fatalf("runas = %d, quiero %d", got, maxChars)
	}
	if !utf8.ValidString(text) {
		t.Fatal("el texto truncado dejó UTF-8 inválido")
	}
}

func TestReadClipboardInputCapsHugeInput(t *testing.T) {
	huge := strings.Repeat("x", maxChars*utf8.UTFMax+5000)
	text, ok := readClipboardInput(strings.NewReader(huge))
	if !ok {
		t.Fatal("entrada ASCII gigante rechazada")
	}
	if len(text) != maxChars {
		t.Fatalf("longitud = %d, quiero %d", len(text), maxChars)
	}
}

func TestReadClipboardInputRejectsInvalidAndBlank(t *testing.T) {
	for name, input := range map[string]string{
		"nul":      "hola\x00mundo",
		"invalido": "\xff\xfe",
		"blanco":   "   \n\t",
		"vacio":    "",
	} {
		if _, ok := readClipboardInput(strings.NewReader(input)); ok {
			t.Fatalf("%s no debería aceptarse", name)
		}
	}
}
