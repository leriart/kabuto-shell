package main

import (
	"os"

	"kabuto/backend/internal/wallpaper"
)

func main() {
	os.Exit(wallpaper.RunCLI(os.Args[1:]))
}
