// Sampler de espectro para el modo compacto de Música y el visualizador.
//
// Lee el FIFO raw de cava en bucle (o el stdout ASCII del shim de SteamOS) y
// escribe waves.json con los 128 niveles del frame, para que la shell los pinte
// sin tener que hablar con cava y el visualizador de fondo tenga una banda
// independiente por barra.
//
// Uso: kabuto-spectrumfeed <datadir>
//
//	kabuto-spectrumfeed stop <datadir>
package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

const (
	bars          = 128
	rate          = 30
	asciiMax      = 100.0
	noiseFloor    = 6
	referenceRate = 0.12
	checkSeconds  = 2.0
	idleSleep     = 50 * time.Millisecond
	// Si cava muere nada más arrancar (sin dispositivo de audio, shim roto,
	// configuración rechazada) no se considera una ejecución válida: el
	// sampler debe salir para que la shell aplique su backoff en vez de
	// relanzar cava cada dos segundos para siempre.
	cavaStartProbe = 400 * time.Millisecond
	// Heartbeat máximo cuando el frame no cambia: en silencio cava sigue
	// publicando el mismo frame a 30 fps y reescribir waves.json en cada uno
	// despertaba a los lectores sin motivo. Con el frame idéntico sólo se
	// republica si ha pasado este intervalo, para que `ts` no quede
	// congelado y la shell siga viendo un sampler vivo.
	wavesHeartbeatInterval = time.Second
)

type wavePayload struct {
	Ts   float64 `json:"ts"`
	Spec []int   `json:"spec"`
}

var publishLock sync.Mutex

// Último frame publicado en waves.json y cuándo. Guardados bajo
// publishLock: publish() puede llegar de la goroutina ASCII y del bucle
// FIFO a la vez. nowWaves es inyectable en tests; writeWavesFile escribe
// el payload de forma atómica.
var (
	lastPublishedSpec []int
	lastPublishedAt   time.Time
	lastPublishedOk   bool
	nowWaves          = time.Now
	writeWavesFile    = writeWavesFileAtomic
)

// resetWavePublishState olvida el último frame publicado. Sólo para tests:
// la primera publicación tras el reset es obligatoria aunque el frame se
// repita, igual que al arrancar el sampler.
func resetWavePublishState() {
	publishLock.Lock()
	defer publishLock.Unlock()
	lastPublishedSpec = nil
	lastPublishedAt = time.Time{}
	lastPublishedOk = false
	nowWaves = time.Now
	writeWavesFile = writeWavesFileAtomic
}

func sameInts(a, b []int) bool {
	if len(a) != len(b) {
		return false
	}
	for index := range a {
		if a[index] != b[index] {
			return false
		}
	}
	return true
}

func normalizeInts(frame []int, reference float64) ([]int, float64) {
	if len(frame) == 0 {
		return []int{}, 0.0
	}
	peak := 0
	for _, value := range frame {
		if value > peak {
			peak = value
		}
	}
	if peak < noiseFloor {
		return make([]int, len(frame)), 0.0
	}
	if reference <= 0.0 {
		reference = float64(peak)
	} else {
		reference += (float64(peak) - reference) * referenceRate
	}
	scale := 255.0 / reference
	out := make([]int, len(frame))
	for index, value := range frame {
		scaled := int(math.RoundToEven(float64(value) * scale))
		if scaled > 255 {
			scaled = 255
		}
		if scaled < 0 {
			scaled = 0
		}
		out[index] = scaled
	}
	return out, reference
}

func normalizeBytes(frame []byte, reference float64) ([]int, float64) {
	values := make([]int, len(frame))
	for index, value := range frame {
		values[index] = int(value)
	}
	return normalizeInts(values, reference)
}

func decodeASCIIFrame(line string, count int) []int {
	text := strings.TrimSpace(line)
	if text == "" {
		return []int{}
	}
	tokens := strings.Split(text, ";")
	values := make([]int, 0, len(tokens))
	for _, token := range tokens {
		number, err := strconv.ParseFloat(strings.TrimSpace(token), 64)
		if err != nil || math.IsNaN(number) || math.IsInf(number, 0) {
			number = 0
		}
		if number < 0 {
			number = 0
		}
		if number > asciiMax {
			number = asciiMax
		}
		values = append(values, int(math.RoundToEven(number*255.0/asciiMax)))
	}
	if len(values) == 0 {
		return []int{}
	}
	total := count
	if total <= 0 {
		return values
	}
	if len(values) == total {
		return values
	}
	if len(values) < total {
		if len(values) == 1 {
			out := make([]int, total)
			for i := range out {
				out[i] = values[0]
			}
			return out
		}
		out := make([]int, 0, total)
		for i := 0; i < total; i++ {
			position := 0.0
			if total > 1 {
				position = float64(i*(len(values)-1)) / float64(total-1)
			}
			low := int(position)
			high := low + 1
			if high > len(values)-1 {
				high = len(values) - 1
			}
			fraction := position - float64(low)
			value := float64(values[low]) + (float64(values[high])-float64(values[low]))*fraction
			out = append(out, int(math.RoundToEven(value)))
		}
		return out
	}
	out := make([]int, 0, total)
	countValues := len(values)
	for i := 0; i < total; i++ {
		start := float64(i*countValues) / float64(total)
		end := float64((i+1)*countValues) / float64(total)
		totalValue := 0.0
		weight := 0.0
		k := int(start)
		for float64(k) < end {
			overlap := math.Min(end, float64(k+1)) - math.Max(start, float64(k))
			if overlap > 0 && k < countValues {
				totalValue += float64(values[k]) * overlap
				weight += overlap
			}
			k++
		}
		if weight > 0 {
			out = append(out, int(math.RoundToEven(totalValue/weight)))
		} else {
			out = append(out, 0)
		}
	}
	return out
}

func splitFrames(buffer []byte, size int) ([][]byte, []byte) {
	if size <= 0 {
		return nil, buffer
	}
	frames := make([][]byte, 0)
	for len(buffer) >= size {
		frame := make([]byte, size)
		copy(frame, buffer[:size])
		frames = append(frames, frame)
		buffer = buffer[size:]
	}
	return frames, buffer
}

func paths(datadir string) (string, string, string) {
	return filepath.Join(datadir, "cava.conf"),
		filepath.Join(datadir, "cava.fifo"),
		runtimeWavesPath(datadir)
}

// runtimeWavesPath publica waves.json en el tmpfs de sesión
// ($XDG_RUNTIME_DIR/kabuto, p. ej. /run/user/1000) para no reescribir un
// JSON a ~30 Hz en el disco; cae al datadir si el runtime dir no existe o
// no es escribible. La ruta es determinista: el singleton SpectrumFeed.qml
// replica la misma resolución.
func runtimeWavesPath(datadir string) string {
	rt := os.Getenv("XDG_RUNTIME_DIR")
	if rt != "" {
		dir := filepath.Join(rt, "kabuto")
		if err := os.MkdirAll(dir, 0o700); err == nil {
			probe, err := os.CreateTemp(dir, ".probe")
			if err == nil {
				probe.Close()
				os.Remove(probe.Name())
				return filepath.Join(dir, "waves.json")
			}
		}
	}
	return filepath.Join(datadir, "waves.json")
}

func cavaConfig(fifo string) string {
	return fmt.Sprintf("[general]\nframerate = %d\nbars = %d\n"+
		"autosens = 1\nsensitivity = 100\n"+
		"lower_cutoff_freq = 40\nhigher_cutoff_freq = 16000\n"+
		"sleep_timer = 3\n"+
		"[output]\nmethod = raw\nchannels = mono\n"+
		"mono_option = average\n"+
		"raw_target = %s\n"+
		"data_format = binary\nbit_format = 8bit\n"+
		"[smoothing]\nmonstercat = 0\nwaves = 0\nnoise_reduction = 40\n",
		rate, bars, fifo)
}

func processCmdline(pid int) string {
	data, err := os.ReadFile(fmt.Sprintf("/proc/%d/cmdline", pid))
	if err != nil {
		return ""
	}
	parts := bytes.Split(data, []byte{0})
	args := make([]string, 0, len(parts))
	for _, part := range parts {
		if len(part) == 0 {
			continue
		}
		args = append(args, string(part))
	}
	return strings.Join(args, " ")
}

func pidsMatching(pattern string) []int {
	if pattern == "" {
		return nil
	}
	entries, err := os.ReadDir("/proc")
	if err != nil {
		return nil
	}
	me := os.Getpid()
	found := make([]int, 0)
	for _, entry := range entries {
		if !entry.IsDir() {
			continue
		}
		pid, err := strconv.Atoi(entry.Name())
		if err != nil || pid <= 0 || pid == me {
			continue
		}
		if strings.Contains(processCmdline(pid), pattern) {
			found = append(found, pid)
		}
	}
	return found
}

func running(pattern string) []int {
	return pidsMatching(pattern)
}

// writeWavesFileAtomic republica el payload en waves.json de forma
// atómica (temporal único + rename), sin tocar wave.json.
func writeWavesFileAtomic(waves string, payload wavePayload) error {
	var buffer bytes.Buffer
	encoder := json.NewEncoder(&buffer)
	encoder.SetEscapeHTML(false)
	if err := encoder.Encode(payload); err != nil {
		return err
	}
	data := bytes.TrimSuffix(buffer.Bytes(), []byte("\n"))
	dir := filepath.Dir(waves)
	tmp, err := os.CreateTemp(dir, ".waves-*.tmp")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		_ = os.Remove(tmpName)
		return err
	}
	_ = tmp.Chmod(0o644)
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	if err := os.Rename(tmpName, waves); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	return nil
}

// publish escribe waves.json salvo que el frame sea idéntico al último
// publicado y aún no toque heartbeat: en silencio cava repite el mismo
// frame a 30 fps y reescribirlo sólo despertaba a los FileView. La primera
// publicación es obligatoria; con el frame repetido se republica como
// máximo una vez por wavesHeartbeatInterval para que `ts` no congele.
func publish(waves string, spec []int) {
	publishLock.Lock()
	defer publishLock.Unlock()
	now := nowWaves()
	if lastPublishedOk && sameInts(lastPublishedSpec, spec) &&
		now.Sub(lastPublishedAt) < wavesHeartbeatInterval {
		return
	}
	payload := wavePayload{
		Ts:   float64(now.UnixNano()) / 1e9,
		Spec: spec,
	}
	if err := writeWavesFile(waves, payload); err != nil {
		return
	}
	lastPublishedSpec = append([]int(nil), spec...)
	lastPublishedAt = now
	lastPublishedOk = true
}

type cavaProc struct {
	cmd    *exec.Cmd
	stdout io.ReadCloser
	done   chan struct{}
}

func (proc *cavaProc) alive() bool {
	if proc == nil || proc.cmd == nil || proc.cmd.Process == nil {
		return false
	}
	select {
	case <-proc.done:
		return false
	default:
		return true
	}
}

func (proc *cavaProc) terminate() {
	if proc == nil || proc.cmd == nil || proc.cmd.Process == nil {
		return
	}
	_ = proc.cmd.Process.Signal(syscall.SIGTERM)
}

func readASCIICava(stream io.Reader, waves string) {
	if stream == nil {
		return
	}
	reader := bufio.NewReader(stream)
	reference := 0.0
	for {
		line, err := reader.ReadString('\n')
		if len(line) > 0 {
			cleaned := strings.TrimSpace(line)
			if cleaned != "" && strings.Contains(cleaned, ";") {
				values := decodeASCIIFrame(cleaned, bars)
				if len(values) > 0 {
					spec, nextReference := normalizeInts(values, reference)
					reference = nextReference
					publish(waves, spec)
				}
			}
		}
		if err != nil {
			return
		}
	}
}

func ensureCava(conf, fifo, waves string) *cavaProc {
	pattern := "cava -p " + conf
	for _, pid := range running(pattern) {
		_ = syscall.Kill(pid, syscall.SIGTERM)
	}
	_ = os.MkdirAll(filepath.Dir(conf), 0o755)
	_ = os.WriteFile(conf, []byte(cavaConfig(fifo)), 0o644)
	if _, err := os.Stat(fifo); errors.Is(err, os.ErrNotExist) {
		_ = syscall.Mkfifo(fifo, 0o666)
	}
	readEnd, writeEnd, err := os.Pipe()
	if err != nil {
		return nil
	}
	cmd := exec.Command("cava", "-p", conf)
	cmd.Stdout = writeEnd
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	if err := cmd.Start(); err != nil {
		_ = readEnd.Close()
		_ = writeEnd.Close()
		return nil
	}
	_ = writeEnd.Close()
	proc := &cavaProc{cmd: cmd, stdout: readEnd, done: make(chan struct{})}
	go func() {
		_ = cmd.Wait()
		close(proc.done)
	}()
	go func() {
		defer readEnd.Close()
		readASCIICava(readEnd, waves)
	}()
	select {
	case <-proc.done:
		return nil
	case <-time.After(cavaStartProbe):
	}
	if !proc.alive() {
		return nil
	}
	return proc
}

func readChunk(fd int) []byte {
	buffer := make([]byte, 4096)
	n, err := syscall.Read(fd, buffer)
	if err != nil {
		if errors.Is(err, syscall.EAGAIN) || errors.Is(err, syscall.EWOULDBLOCK) || errors.Is(err, syscall.EINTR) {
			return nil
		}
		return nil
	}
	if n <= 0 {
		return nil
	}
	return buffer[:n]
}

func runSampler(datadir string) {
	conf, fifo, waves := paths(datadir)
	_ = os.MkdirAll(datadir, 0o755)
	if len(running("kabuto-spectrumfeed "+datadir)) > 0 {
		return
	}
	// Pidfile propio: la shell para este sampler con
	// `kabuto-spectrumfeed stop <datadir>` sin buscar por patrón. Se escribe
	// ya (arranque) y se retira en cada salida de runSampler vía
	// removeOwnPidFile; ver stop.go.
	if err := writePidFile(datadir); err != nil {
		return
	}
	defer removeOwnPidFile(datadir)

	proc := ensureCava(conf, fifo, waves)
	// Sin cava instalado/arrancable se sale para que la shell aplique su
	// backoff en vez de quedar en un bucle infinito reintentando.
	if proc == nil {
		return
	}
	fd, err := syscall.Open(fifo, syscall.O_RDONLY|syscall.O_NONBLOCK, 0)
	if err != nil {
		if proc != nil {
			proc.terminate()
		}
		return
	}
	defer syscall.Close(fd)

	signals := make(chan os.Signal, 1)
	signal.Notify(signals, syscall.SIGTERM, syscall.SIGINT)
	defer signal.Stop(signals)

	buffer := make([]byte, 0)
	reference := 0.0
	lastCheck := 0.0
	for {
		select {
		case <-signals:
			if proc != nil {
				proc.terminate()
			}
			return
		default:
		}
		chunk := readChunk(fd)
		if len(chunk) > 0 {
			buffer = append(buffer, chunk...)
			var frames [][]byte
			frames, buffer = splitFrames(buffer, bars)
			for _, frame := range frames {
				var spec []int
				spec, reference = normalizeBytes(frame, reference)
				publish(waves, spec)
			}
			continue
		}
		now := float64(time.Now().UnixNano()) / 1e9
		if now-lastCheck >= checkSeconds {
			lastCheck = now
			// El propio proceso de cava ya avisa al morir (cmd.Wait cierra
			// done); no hace falta escanear todo /proc cada 2 s.
			if proc == nil || !proc.alive() {
				if proc != nil {
					proc.terminate()
				}
				proc = ensureCava(conf, fifo, waves)
				if proc == nil {
					// Sin cava arrancable se sale para que la shell aplique su
					// backoff en vez de reintentar en bucle cada 2 s.
					return
				}
			}
		}
		time.Sleep(idleSleep)
	}
}

func encodeCompact(payload interface{}) string {
	var buffer bytes.Buffer
	encoder := json.NewEncoder(&buffer)
	encoder.SetEscapeHTML(false)
	if err := encoder.Encode(payload); err != nil {
		return ""
	}
	return strings.TrimSuffix(buffer.String(), "\n")
}

func main() {
	args := os.Args[1:]
	if len(args) == 0 {
		os.Exit(2)
	}
	switch args[0] {
	case "--cava-config":
		if len(args) < 2 {
			os.Exit(2)
		}
		os.Stdout.WriteString(cavaConfig(args[1]))
	case "--paths":
		if len(args) < 2 {
			os.Exit(2)
		}
		conf, fifo, waves := paths(args[1])
		fmt.Println(encodeCompact(map[string]string{
			"conf": conf, "fifo": fifo, "waves": waves,
			"wave": wavePath(args[1]),
		}))
	case "--wave":
		if len(args) < 2 {
			os.Exit(2)
		}
		runWaveCapture(args[1])
	case "stop":
		if len(args) < 2 {
			os.Exit(2)
		}
		if err := stopSampler(args[1]); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
	case "--decode-ascii":
		if len(args) < 3 {
			os.Exit(2)
		}
		count, err := strconv.Atoi(args[1])
		if err != nil {
			os.Exit(2)
		}
		fmt.Println(encodeCompact(decodeASCIIFrame(args[2], count)))
	case "--normalize":
		data, err := io.ReadAll(os.Stdin)
		if err != nil {
			os.Exit(1)
		}
		var request struct {
			Frame     []int   `json:"frame"`
			Reference float64 `json:"reference"`
		}
		if err := json.Unmarshal(data, &request); err != nil {
			os.Exit(1)
		}
		frame, reference := normalizeInts(request.Frame, request.Reference)
		fmt.Println(encodeCompact(struct {
			Frame     []int   `json:"frame"`
			Reference float64 `json:"reference"`
		}{Frame: frame, Reference: reference}))
	case "--split-frames":
		if len(args) < 2 {
			os.Exit(2)
		}
		size, err := strconv.Atoi(args[1])
		if err != nil {
			os.Exit(2)
		}
		data, err := io.ReadAll(os.Stdin)
		if err != nil {
			os.Exit(1)
		}
		frames, rest := splitFrames(data, size)
		encodedFrames := make([][]int, 0, len(frames))
		for _, frame := range frames {
			values := make([]int, len(frame))
			for index, value := range frame {
				values[index] = int(value)
			}
			encodedFrames = append(encodedFrames, values)
		}
		encodedRest := make([]int, len(rest))
		for index, value := range rest {
			encodedRest[index] = int(value)
		}
		fmt.Println(encodeCompact(map[string]interface{}{
			"frames": encodedFrames, "rest": encodedRest,
		}))
	default:
		// Compatibilidad con el CLI original: el primer argumento es el
		// datadir aunque exista un proceso previo o se pase desde QML.
		runSampler(args[0])
	}
}
