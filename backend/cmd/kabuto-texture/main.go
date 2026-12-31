package main

import (
	"os"

	"kabuto/backend/internal/texture"
)

func main() {
	os.Exit(texture.RunCLI(os.Args[1:]))
}
