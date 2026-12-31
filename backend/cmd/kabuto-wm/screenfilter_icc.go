package main

import (
	"math"
	"sort"
	"strings"
)

// Generador del perfil ICC de filtros de pantalla.
//
// KWin 6.7 aplica los perfiles ICC de salida en el compositor (con prefer-
// accuracy, mediante el shader ICC de GPU) y en KMS. Kabuto usa un perfil
// ICC v2 de pantalla (RGB/XYZ, clase Display) con una transformación B2A1
// (mft2/LUT16) que codifica exactamente el filtro activo:
//
//   - la matriz del tag mft2 se fija a inv(toXYZD50) / k, de modo que al
//     fusionarse con el multiplicador XYZ de KWin (65536 / (2·65535)) el
//     shader obtiene inv(toXYZD50) y recupera el RGB lineal;
//   - las tablas de entrada aplican la codificación gamma 2.2 de KWin;
//   - la CLUT 3D de 33³ nodos aplica el filtro de color sobre los valores
//     codificados (igual que el antiguo shader kabutofilter);
//   - las tablas de salida son identidad.
//
// La matriz no puede ser una escala pura: KWin simplificaría ColorMatrix a
// ColorMultiplier y su shader ICC no admitiría el primer stage. Por eso se
// usa una matriz completa (inv(toXYZD50) / k), que KWin conserva como
// ColorMatrix y absorbe el multiplicador inicial.

const (
	iccGridPoints      = 33
	iccInputEntries    = 4096
	iccOutputEntries   = 2
	iccFilterToneCurve = 2.2
)

type mat3 [3][3]float64

var (
	iccIdentityMat = mat3{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}}
	iccD50         = [3]float64{0.9642, 1.0, 0.8249}
	iccBradford    = mat3{
		{0.8951, 0.2664, -0.1614},
		{-0.7502, 1.7135, 0.0367},
		{0.0389, -0.0685, 1.0296},
	}
	iccInvBradford = mat3{
		{0.9869929, -0.1470543, 0.1599627},
		{0.4323053, 0.5183603, 0.0492912},
		{-0.0085287, 0.0400428, 0.9684867},
	}
	iccProfileConsts = buildICCProfileConstants()
)

// iccProfileConstants contiene los valores ya cuantizados a s15Fixed16 que
// KWin lee del perfil, junto con la matriz toXYZD50 que aplica su shader.
type iccProfileConstants struct {
	redTag   [3]float64
	greenTag [3]float64
	blueTag  [3]float64
	chadTag  mat3
	toD50    mat3
	invToD50 mat3
	rawMat   mat3
}

func buildICCProfileConstants() iccProfileConstants {
	btWhite := iccXYToXYZ(0.3127, 0.3290)
	btRed := iccXYToXYZ(0.64, 0.33)
	btGreen := iccXYToXYZ(0.30, 0.60)
	btBlue := iccXYToXYZ(0.15, 0.06)
	btToXYZ := iccMakeColorimetry(btRed, btGreen, btBlue, btWhite)
	chad := iccChromaAdapt(btWhite, iccD50)
	redD50 := iccMatVec(chad, [3]float64{btToXYZ[0][0], btToXYZ[1][0], btToXYZ[2][0]})
	greenD50 := iccMatVec(chad, [3]float64{btToXYZ[0][1], btToXYZ[1][1], btToXYZ[2][1]})
	blueD50 := iccMatVec(chad, [3]float64{btToXYZ[0][2], btToXYZ[1][2], btToXYZ[2][2]})

	// Replica la lectura de KWin::IccProfile::load con los tags cuantizados.
	redTag := iccQuantizeVec(redD50)
	greenTag := iccQuantizeVec(greenD50)
	blueTag := iccQuantizeVec(blueD50)
	chadTag := iccQuantizeMat(chad)

	invChad := iccMatInv(chadTag)
	white := iccMatVec(invChad, iccD50)
	red := iccMatVec(invChad, redTag)
	green := iccMatVec(invChad, greenTag)
	blue := iccMatVec(invChad, blueTag)
	cols := mat3{
		{red[0], green[0], blue[0]},
		{red[1], green[1], blue[1]},
		{red[2], green[2], blue[2]},
	}
	scale := iccMatVec(iccMatInv(cols), white)
	profToXYZ := mat3{
		{cols[0][0] * scale[0], cols[0][1] * scale[1], cols[0][2] * scale[2]},
		{cols[1][0] * scale[0], cols[1][1] * scale[1], cols[1][2] * scale[2]},
		{cols[2][0] * scale[0], cols[2][1] * scale[1], cols[2][2] * scale[2]},
	}
	adapt := iccChromaAdapt(white, iccD50)
	toD50 := iccMatMul(adapt, profToXYZ)
	invToD50 := iccMatInv(toD50)

	// KWin multiplica el matrix2 por k = 65536/(2·65535); el tag guarda
	// inv(toXYZD50)/k para que el resultado efectivo sea inv(toXYZD50).
	k := 65536.0 / (2.0 * 65535.0)
	raw := mat3{}
	for i := 0; i < 3; i++ {
		for j := 0; j < 3; j++ {
			raw[i][j] = iccQuantizeS15(invToD50[i][j] / k)
		}
	}
	return iccProfileConstants{
		redTag:   redTag,
		greenTag: greenTag,
		blueTag:  blueTag,
		chadTag:  chadTag,
		toD50:    toD50,
		invToD50: invToD50,
		rawMat:   raw,
	}
}

func iccQuantizeS15(v float64) float64 {
	return math.Round(v*65536.0) / 65536.0
}

func iccQuantizeVec(v [3]float64) [3]float64 {
	return [3]float64{iccQuantizeS15(v[0]), iccQuantizeS15(v[1]), iccQuantizeS15(v[2])}
}

func iccQuantizeMat(m mat3) mat3 {
	out := mat3{}
	for i := 0; i < 3; i++ {
		for j := 0; j < 3; j++ {
			out[i][j] = iccQuantizeS15(m[i][j])
		}
	}
	return out
}

func iccXYToXYZ(x, y float64) [3]float64 {
	if y == 0 {
		return [3]float64{}
	}
	return [3]float64{x / y, 1.0, (1.0 - x - y) / y}
}

func iccMakeColorimetry(red, green, blue, white [3]float64) mat3 {
	cols := mat3{
		{red[0], green[0], blue[0]},
		{red[1], green[1], blue[1]},
		{red[2], green[2], blue[2]},
	}
	scale := iccMatVec(iccMatInv(cols), white)
	return mat3{
		{cols[0][0] * scale[0], cols[0][1] * scale[1], cols[0][2] * scale[2]},
		{cols[1][0] * scale[0], cols[1][1] * scale[1], cols[1][2] * scale[2]},
		{cols[2][0] * scale[0], cols[2][1] * scale[1], cols[2][2] * scale[2]},
	}
}

func iccChromaAdapt(srcWhite, dstWhite [3]float64) mat3 {
	fSrc := iccMatVec(iccBradford, srcWhite)
	fDst := iccMatVec(iccBradford, dstWhite)
	diag := mat3{}
	for i := 0; i < 3; i++ {
		diag[i][i] = fDst[i] / fSrc[i]
	}
	return iccMatMul(iccInvBradford, iccMatMul(diag, iccBradford))
}

func iccMatVec(m mat3, v [3]float64) [3]float64 {
	return [3]float64{
		m[0][0]*v[0] + m[0][1]*v[1] + m[0][2]*v[2],
		m[1][0]*v[0] + m[1][1]*v[1] + m[1][2]*v[2],
		m[2][0]*v[0] + m[2][1]*v[1] + m[2][2]*v[2],
	}
}

func iccMatMul(a, b mat3) mat3 {
	out := mat3{}
	for i := 0; i < 3; i++ {
		for j := 0; j < 3; j++ {
			out[i][j] = a[i][0]*b[0][j] + a[i][1]*b[1][j] + a[i][2]*b[2][j]
		}
	}
	return out
}

func iccMatInv(m mat3) mat3 {
	a, b, c := m[0][0], m[0][1], m[0][2]
	d, e, f := m[1][0], m[1][1], m[1][2]
	g, h, i := m[2][0], m[2][1], m[2][2]
	det := a*(e*i-f*h) - b*(d*i-f*g) + c*(d*h-e*g)
	if math.Abs(det) < 1e-12 {
		return iccIdentityMat
	}
	inv := 1.0 / det
	return mat3{
		{(e*i - f*h) * inv, (c*h - b*i) * inv, (b*f - c*e) * inv},
		{(f*g - d*i) * inv, (a*i - c*g) * inv, (c*d - a*f) * inv},
		{(d*h - e*g) * inv, (b*g - a*h) * inv, (a*e - b*d) * inv},
	}
}

// ── Codificación binaria ICC ───────────────────────────────────────────────

type iccTag struct {
	signature string
	data      []byte
}

func iccPutU32(buf []byte, value uint32) []byte {
	return append(buf, byte(value>>24), byte(value>>16), byte(value>>8), byte(value))
}

func iccPutS32(buf []byte, value int32) []byte {
	return iccPutU32(buf, uint32(value))
}

func iccPutU16(buf []byte, value uint16) []byte {
	return append(buf, byte(value>>8), byte(value))
}

func iccS15Int(v float64) int32 {
	return int32(math.Round(v * 65536.0))
}

func iccXYZTag(v [3]float64) []byte {
	out := make([]byte, 0, 20)
	out = append(out, "XYZ "...)
	out = append(out, 0, 0, 0, 0)
	for i := 0; i < 3; i++ {
		out = iccPutS32(out, iccS15Int(v[i]))
	}
	return out
}

func iccSf32Tag(m mat3) []byte {
	out := make([]byte, 0, 44)
	out = append(out, "sf32"...)
	out = append(out, 0, 0, 0, 0)
	for i := 0; i < 3; i++ {
		for j := 0; j < 3; j++ {
			out = iccPutS32(out, iccS15Int(m[i][j]))
		}
	}
	return out
}

func iccDescTag(text string) []byte {
	ascii := append([]byte(text), 0)
	out := make([]byte, 0, 90+len(ascii))
	out = append(out, "desc"...)
	out = append(out, 0, 0, 0, 0)
	out = iccPutU32(out, uint32(len(ascii)))
	out = append(out, ascii...)
	for len(out)%4 != 0 {
		out = append(out, 0)
	}
	out = iccPutU32(out, 0) // Unicode language code
	out = iccPutU32(out, 0) // Unicode count
	out = iccPutU16(out, 0) // ScriptCode code
	out = append(out, 0)    // ScriptCode count
	out = append(out, make([]byte, 67)...)
	return out
}

func iccTextTag(text string) []byte {
	out := make([]byte, 0, 12+len(text))
	out = append(out, "text"...)
	out = append(out, 0, 0, 0, 0)
	out = append(out, []byte(text)...)
	out = append(out, 0)
	for len(out)%4 != 0 {
		out = append(out, 0)
	}
	return out
}

func iccBuildLut16Tag(settings screenFilterSettings) []byte {
	grid := iccGridPoints
	out := make([]byte, 0, 52+3*iccInputEntries*2+grid*grid*grid*6+3*iccOutputEntries*2)
	out = append(out, "mft2"...)
	out = append(out, 0, 0, 0, 0)
	out = append(out, 3, 3, byte(grid), 0)
	for i := 0; i < 3; i++ {
		for j := 0; j < 3; j++ {
			out = iccPutS32(out, iccS15Int(iccProfileConsts.rawMat[i][j]))
		}
	}
	out = iccPutU16(out, iccInputEntries)
	out = iccPutU16(out, iccOutputEntries)

	// Tablas de entrada: codificación gamma 2.2 (lineal -> codificado).
	for channel := 0; channel < 3; channel++ {
		for i := 0; i < iccInputEntries; i++ {
			x := float64(i) / float64(iccInputEntries-1)
			value := math.Pow(math.Max(0, x), 1.0/iccFilterToneCurve)
			out = iccPutU16(out, iccU16Clamp(value))
		}
	}

	// CLUT 3D: el canal de entrada 0 varía más lento (orden ICC/lcms).
	// Cada nodo ya está en RGB codificado y se filtra directamente.
	scale := float64(grid - 1)
	for c0 := 0; c0 < grid; c0++ {
		r := float64(c0) / scale
		for c1 := 0; c1 < grid; c1++ {
			g := float64(c1) / scale
			for c2 := 0; c2 < grid; c2++ {
				b := float64(c2) / scale
				fr, fg, fb := screenFilterColor(r, g, b, settings)
				out = iccPutU16(out, iccU16Clamp(fr))
				out = iccPutU16(out, iccU16Clamp(fg))
				out = iccPutU16(out, iccU16Clamp(fb))
			}
		}
	}

	// Tablas de salida: identidad.
	for channel := 0; channel < 3; channel++ {
		for i := 0; i < iccOutputEntries; i++ {
			value := float64(i) / float64(iccOutputEntries-1)
			out = iccPutU16(out, iccU16Clamp(value))
		}
	}
	return out
}

func iccU16Clamp(v float64) uint16 {
	if math.IsNaN(v) {
		return 0
	}
	scaled := math.Round(math.Max(0, math.Min(1, v)) * 65535.0)
	if scaled <= 0 {
		return 0
	}
	if scaled >= 65535 {
		return 65535
	}
	return uint16(scaled)
}

// buildScreenFilterICC construye un perfil ICC v2 de pantalla para KWin.
func buildScreenFilterICC(settings screenFilterSettings) []byte {
	tags := []iccTag{
		{"desc", iccDescTag("Kabuto Screen Filter")},
		{"cprt", iccTextTag("Kabuto Shell GPL-3.0-or-later")},
		{"wtpt", iccXYZTag(iccD50)},
		{"rXYZ", iccXYZTag(iccProfileConsts.redTag)},
		{"gXYZ", iccXYZTag(iccProfileConsts.greenTag)},
		{"bXYZ", iccXYZTag(iccProfileConsts.blueTag)},
		// Sin tags rTRC/gTRC/bTRC a propósito: KWin usa B2A1 (no las
		// necesita) y lcms no puede interpretar el perfil como matrix-shaper
		// de entrada; cmsDetectDestinationBlackPoint devuelve false y KWin
		// deja minLuminance en 0 en vez de alterar la entrada del shader
		// según la forma no lineal de la LUT del filtro.
		{"chad", iccSf32Tag(iccProfileConsts.chadTag)},
		{"B2A1", iccBuildLut16Tag(settings)},
	}
	sort.Slice(tags, func(i, j int) bool { return tags[i].signature < tags[j].signature })

	header := make([]byte, 128)
	// Versión 2.1, clase Display, espacio RGB, PCS XYZ.
	copy(header[8:12], []byte{0x02, 0x10, 0x00, 0x00})
	copy(header[12:16], "mntr")
	copy(header[16:20], "RGB ")
	copy(header[20:24], "XYZ ")
	// Fecha fija para que el perfil sea determinista entre ejecuciones.
	iccPutHeaderDate(header, 2026, 1, 1)
	copy(header[36:40], "acsp")
	// Intento de renderizado relativo colorimétrico.
	iccPutHeaderU32(header, 64, 1)
	// Iluminante PCS D50.
	for i := 0; i < 3; i++ {
		iccPutHeaderS32(header, 68+i*4, iccS15Int(iccD50[i]))
	}

	tableStart := 132 + 12*len(tags)
	offset := tableStart
	blobs := make([][]byte, len(tags))
	entries := make([]byte, 0, 12*len(tags))
	total := tableStart
	for i, tag := range tags {
		padding := (4 - offset%4) % 4
		if padding > 0 {
			blobs[i] = append(blobs[i], make([]byte, padding)...)
			offset += padding
		}
		entries = append(entries, tag.signature...)
		entries = iccPutU32(entries, uint32(offset))
		entries = iccPutU32(entries, uint32(len(tag.data)))
		blobs[i] = append(blobs[i], tag.data...)
		offset += len(tag.data)
		total = offset
	}
	if pad := (4 - total%4) % 4; pad > 0 {
		total += pad
	}

	out := make([]byte, 0, total)
	out = append(out, header...)
	out = iccPutU32(out, uint32(len(tags)))
	out = append(out, entries...)
	for i := range tags {
		out = append(out, blobs[i]...)
	}
	if len(out) < total {
		out = append(out, make([]byte, total-len(out))...)
	}
	iccPutHeaderU32(out, 0, uint32(len(out)))
	return out
}

func iccPutHeaderU32(buf []byte, offset int, value uint32) {
	buf[offset] = byte(value >> 24)
	buf[offset+1] = byte(value >> 16)
	buf[offset+2] = byte(value >> 8)
	buf[offset+3] = byte(value)
}

func iccPutHeaderS32(buf []byte, offset int, value int32) {
	iccPutHeaderU32(buf, offset, uint32(value))
}

func iccPutHeaderDate(buf []byte, year, month, day int) {
	for i, value := range []int{year, month, day, 0, 0, 0} {
		buf[24+i*2] = byte(value >> 8)
		buf[24+i*2+1] = byte(value)
	}
}

// screenFilterColor aplica el filtro sobre RGB codificado (gamma 2.2), en el
// mismo orden que el shader original de Kabuto. chroma no puede desplazar
// canales espacialmente en una LUT ICC, así que se aproxima separando los
// canales rojo y azul respecto a la luminancia.
func screenFilterColor(r, g, b float64, settings screenFilterSettings) (float64, float64, float64) {
	intensity := clampFloat(settings.Intensity, 0, 2)
	color := [3]float64{r, g, b}

	luma := 0.2126*color[0] + 0.7152*color[1] + 0.0722*color[2]
	chroma := clampFloat(settings.Chroma/0.02, 0, 1) * intensity
	if chroma > 0.000001 {
		color[0] += (color[0] - luma) * 0.45 * chroma
		color[2] += (color[2] - luma) * 0.45 * chroma
	}

	temperature := clampFloat(settings.Temperature*intensity, -1, 1)
	if temperature >= 0 {
		color[0] *= 1.0 + (1.22-1.0)*temperature
		color[1] *= 1.0 + (1.03-1.0)*temperature
		color[2] *= 1.0 + (0.76-1.0)*temperature
	} else {
		t := -temperature
		color[0] *= 1.0 + (0.78-1.0)*t
		color[1] *= 1.0 + (0.98-1.0)*t
		color[2] *= 1.0 + (1.24-1.0)*t
	}

	tint := clampFloat(settings.TintStrength*intensity, 0, 1)
	if tint > 0 {
		tc := parseScreenFilterTint(settings.TintColor)
		for i := 0; i < 3; i++ {
			value := math.Max(0, tc[i])
			color[i] *= 1.0 + (value-1.0)*tint
		}
	}

	brightness := settings.Brightness * intensity
	for i := 0; i < 3; i++ {
		color[i] += brightness
	}

	contrast := math.Max(0, 1.0+(settings.Contrast-1.0)*intensity)
	for i := 0; i < 3; i++ {
		color[i] = (color[i]-0.5)*contrast + 0.5
	}

	luma = 0.2126*color[0] + 0.7152*color[1] + 0.0722*color[2]
	saturation := math.Max(0, 1.0+(settings.Saturation-1.0)*intensity)
	for i := 0; i < 3; i++ {
		color[i] = luma + (color[i]-luma)*saturation
	}

	gamma := math.Max(0.05, 1.0+(settings.Gamma-1.0)*intensity)
	for i := 0; i < 3; i++ {
		color[i] = math.Pow(math.Max(color[i], 0), 1.0/gamma)
	}

	hdr := clampFloat(settings.HDR*intensity, 0, 1)
	if hdr > 0 {
		curved := [3]float64{}
		for i := 0; i < 3; i++ {
			value := clampFloat(color[i], 0, 1)
			curved[i] = value * value * (3.0 - 2.0*value)
			color[i] = color[i]*(1.0-hdr) + curved[i]*hdr
		}
		hdrLuma := 0.2126*color[0] + 0.7152*color[1] + 0.0722*color[2]
		gain := 1.0 + 0.25*hdr
		for i := 0; i < 3; i++ {
			color[i] = hdrLuma + (color[i]-hdrLuma)*gain
		}
	}

	sepia := clampFloat(settings.Sepia*intensity, 0, 1)
	if sepia > 0 {
		sepiaColor := [3]float64{
			color[0]*0.393 + color[1]*0.769 + color[2]*0.189,
			color[0]*0.349 + color[1]*0.686 + color[2]*0.168,
			color[0]*0.272 + color[1]*0.534 + color[2]*0.131,
		}
		for i := 0; i < 3; i++ {
			color[i] = color[i]*(1.0-sepia) + sepiaColor[i]*sepia
		}
	}

	grayscale := clampFloat(settings.Grayscale*intensity, 0, 1)
	if grayscale > 0 {
		grayLuma := 0.2126*color[0] + 0.7152*color[1] + 0.0722*color[2]
		for i := 0; i < 3; i++ {
			color[i] = color[i]*(1.0-grayscale) + grayLuma*grayscale
		}
	}

	invert := clampFloat(settings.Invert*intensity, 0, 1)
	if invert > 0 {
		for i := 0; i < 3; i++ {
			color[i] = color[i]*(1.0-invert) + (1.0-color[i])*invert
		}
	}

	return clampFloat(color[0], 0, 1), clampFloat(color[1], 0, 1), clampFloat(color[2], 0, 1)
}

func clampFloat(value, min, max float64) float64 {
	if math.IsNaN(value) || math.IsInf(value, 0) {
		return min
	}
	if value < min {
		return min
	}
	if value > max {
		return max
	}
	return value
}

func parseScreenFilterTint(value string) [3]float64 {
	text := strings.ToLower(strings.TrimSpace(value))
	if color, ok := normalizeScreenFilterColor(text); ok {
		text = color
	} else {
		return [3]float64{1, 1, 1}
	}
	hex := strings.TrimPrefix(text, "#")
	var rgb [3]float64
	for i := 0; i < 3; i++ {
		var component int
		for _, ch := range hex[i*2 : i*2+2] {
			component <<= 4
			switch {
			case ch >= '0' && ch <= '9':
				component += int(ch - '0')
			case ch >= 'a' && ch <= 'f':
				component += int(ch-'a') + 10
			}
		}
		rgb[i] = float64(component) / 255.0
	}
	return rgb
}
