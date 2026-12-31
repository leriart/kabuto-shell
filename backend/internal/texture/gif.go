package texture

import (
	"bytes"
	"fmt"
	"image"
	stddraw "image/draw"
	"image/gif"
	"math"
	"os"
)

func disposeAt(list []byte, index int) byte {
	if index < 0 || index >= len(list) {
		return gif.DisposalNone
	}
	return list[index]
}

func cloneRGBA(src *image.RGBA) *image.RGBA {
	if src == nil {
		return nil
	}
	dst := image.NewRGBA(src.Bounds())
	stddraw.Draw(dst, dst.Bounds(), src, src.Bounds().Min, stddraw.Src)
	return dst
}

func processGIFGo(path string, opts Options) (produced, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return produced{}, err
	}
	decoded, err := gif.DecodeAll(bytes.NewReader(raw))
	if err != nil {
		return produced{}, err
	}
	if len(decoded.Image) == 0 {
		return produced{}, fmt.Errorf("GIF sin fotogramas")
	}
	width := decoded.Config.Width
	height := decoded.Config.Height
	if width <= 0 || height <= 0 {
		width = decoded.Image[0].Bounds().Dx()
		height = decoded.Image[0].Bounds().Dy()
	}
	if width <= 0 || height <= 0 {
		return produced{}, fmt.Errorf("GIF sin dimensiones")
	}

	if len(decoded.Image) == 1 {
		canvas := image.NewRGBA(image.Rect(0, 0, width, height))
		frame := decoded.Image[0]
		rect := frame.Bounds()
		stddraw.Draw(canvas, rect, frame, rect.Min, stddraw.Over)
		return processStillImage(canvas, opts)
	}

	delays := make([]int, len(decoded.Image))
	totalCentis := 0
	for index := range decoded.Image {
		delay := 10
		if index < len(decoded.Delay) && decoded.Delay[index] > 0 {
			delay = decoded.Delay[index]
		}
		delays[index] = delay
		totalCentis += delay
	}
	if totalCentis <= 0 {
		totalCentis = len(decoded.Image) * 10
		for index := range delays {
			delays[index] = 10
		}
	}
	durationMs := totalCentis * 10
	duration := float64(totalCentis) / 100.0

	tileWidth, tileHeight := scaleDims(width, height, opts.MaxTile)
	allowed := atlasFrameLimit(tileWidth, tileHeight, opts.MaxFrames)
	limitByFPS := int(math.Floor(float64(opts.FPS)*duration + 1e-9))
	if limitByFPS < 1 {
		limitByFPS = 1
	}
	count := len(decoded.Image)
	if count > allowed {
		count = allowed
	}
	if count > limitByFPS {
		count = limitByFPS
	}
	if count < 1 {
		count = 1
	}
	// Muestreo temporal uniforme sobre TODO el bucle: cada celda representa
	// el intervalo [i*duración/count, (i+1)*duración/count). Así el primer
	// fotograma es t=0 y el último no pisa el cierre del bucle (t=duración
	// sería otra vez el primer fotograma). Con delays variables se elige el
	// fotograma vivo en el centro de cada intervalo.
	sampled := make(map[int]bool, count)
	if count <= len(decoded.Image) {
		centisPerCell := float64(totalCentis) / float64(count)
		starts := make([]int, len(decoded.Image))
		acc := 0
		for index, delay := range delays {
			starts[index] = acc
			acc += delay
		}
		for cell := 0; cell < count; cell++ {
			center := (float64(cell) + 0.5) * centisPerCell
			chosen := len(decoded.Image) - 1
			for index, start := range starts {
				if center >= float64(start) && center < float64(start+delays[index]) {
					chosen = index
					break
				}
			}
			sampled[chosen] = true
		}
	} else {
		for index := range decoded.Image {
			sampled[index] = true
		}
	}
	// fps heredado (sólo informativo; la cadencia canónica al reproducir es
	// durationMs/frames). Se redondea para no perder precisión con duraciones
	// cortas: 5 fotogramas en 2,0 s son 2,5 fps, no 3.
	fpsOut := int(math.Round(float64(count) / duration))
	if fpsOut < 1 {
		fpsOut = 1
	}
	if fpsOut > opts.FPS {
		fpsOut = opts.FPS
	}

	canvas := image.NewRGBA(image.Rect(0, 0, width, height))
	var prevBefore *image.RGBA
	var prevRect image.Rectangle
	captured := make([]*image.RGBA, 0, count)
	for index, frame := range decoded.Image {
		if index > 0 {
			switch disposeAt(decoded.Disposal, index-1) {
			case gif.DisposalBackground:
				stddraw.Draw(canvas, prevRect, image.Transparent, image.Point{}, stddraw.Src)
			case gif.DisposalPrevious:
				if prevBefore != nil {
					canvas = cloneRGBA(prevBefore)
				}
			}
		}
		currentDisposal := disposeAt(decoded.Disposal, index)
		if currentDisposal == gif.DisposalPrevious {
			prevBefore = cloneRGBA(canvas)
		} else {
			prevBefore = nil
		}
		rect := frame.Bounds()
		stddraw.Draw(canvas, rect, frame, rect.Min, stddraw.Over)
		prevRect = rect
		if sampled[index] {
			captured = append(captured, cloneRGBA(canvas))
		}
	}
	if len(captured) == 0 {
		return produced{}, fmt.Errorf("GIF sin fotogramas capturados")
	}

	hasAlpha := false
	for index, frame := range captured {
		if pixelHasAlpha(frame) {
			hasAlpha = true
		}
		if frame.Bounds().Dx() != tileWidth || frame.Bounds().Dy() != tileHeight {
			captured[index] = resizeRGBA(frame, tileWidth, tileHeight)
		}
	}
	atlas, columns, rows, err := buildAtlas(captured, tileWidth, tileHeight)
	if err != nil {
		return produced{}, err
	}
	data, err := encodePNG(atlas)
	if err != nil {
		return produced{}, err
	}
	return produced{
		file:       "atlas.png",
		data:       data,
		kind:       "animated",
		atlas:      true,
		width:      tileWidth,
		height:     tileHeight,
		frames:     len(captured),
		fps:        fpsOut,
		columns:    columns,
		rows:       rows,
		hasAlpha:   hasAlpha,
		optimized:  true,
		durationMs: durationMs,
	}, nil
}

// posterFromGIF compone el primer fotograma del GIF en Go puro, sin
// depender de ffmpeg. Devuelve el lienzo completo con el primer frame
// dibujado sobre transparente.
func posterFromGIF(path string) (*image.RGBA, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	decoded, err := gif.DecodeAll(bytes.NewReader(raw))
	if err != nil {
		return nil, err
	}
	if len(decoded.Image) == 0 {
		return nil, fmt.Errorf("GIF sin fotogramas")
	}
	width := decoded.Config.Width
	height := decoded.Config.Height
	if width <= 0 || height <= 0 {
		width = decoded.Image[0].Bounds().Dx()
		height = decoded.Image[0].Bounds().Dy()
	}
	if width <= 0 || height <= 0 {
		return nil, fmt.Errorf("GIF sin dimensiones")
	}
	canvas := image.NewRGBA(image.Rect(0, 0, width, height))
	frame := decoded.Image[0]
	rect := frame.Bounds()
	stddraw.Draw(canvas, rect, frame, rect.Min, stddraw.Over)
	return canvas, nil
}
