package main

// Monitor de recursos de la barra: `watch-resources` (JSON por línea, una
// muestra por segundo), `disks` (JSON de discos montados) y `cpu-model`
// (línea "model name" cruda de /proc/cpuinfo). Cada bloque lleva su
// comentario en español describiendo la fórmula aplicada.
//
// Las raíces /proc y /sys son inyectables para pruebas: precedencia
// flag (--proc-root/--sysfs-root) > variable de entorno > valor por defecto.
// El sysfs se toma de KABUTO_SYSFS_ROOT si existe y si no de KABUTO_SYSFS
// (compatibilidad con el script antiguo), con defecto /sys.

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/signal"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"syscall"
	"time"

	"kabuto/backend/internal/kdeutil"
)

// Raíces del sistema de archivos virtual, resueltas desde el entorno en
// cada arranque de comando (los tests en proceso las fijan vía argv+env).
var (
	resourcesProcRoot  = resolveResourcesProcRoot("")
	resourcesSysfsRoot = resolveResourcesSysfsRoot("")
)

// resolveResourcesProcRoot aplica la precedencia flag > env > /proc.
func resolveResourcesProcRoot(flag string) string {
	if flag != "" {
		return flag
	}
	if value := strings.TrimSpace(os.Getenv("KABUTO_PROC_ROOT")); value != "" {
		return value
	}
	return "/proc"
}

// resolveResourcesSysfsRoot aplica flag > KABUTO_SYSFS_ROOT > KABUTO_SYSFS > /sys
// (KABUTO_SYSFS se conserva por compatibilidad con las pruebas antiguas).
func resolveResourcesSysfsRoot(flag string) string {
	if flag != "" {
		return flag
	}
	if value := strings.TrimSpace(os.Getenv("KABUTO_SYSFS_ROOT")); value != "" {
		return value
	}
	if value := strings.TrimSpace(os.Getenv("KABUTO_SYSFS")); value != "" {
		return value
	}
	return "/sys"
}

// parseResourceFlags lee --proc-root, --sysfs-root y --interval-ms de forma
// compartida. Devuelve error de uso (2) ante banderas desconocidas o sin valor.
func parseResourceFlags(args []string) (procRoot, sysfsRoot string, intervalMs int, err error) {
	intervalMs = 1000
	next := func(i *int, name, inline string, hasInline bool) (string, error) {
		if hasInline {
			return inline, nil
		}
		if *i+1 >= len(args) {
			return "", fmt.Errorf("kabuto-wm: falta el valor de %s", name)
		}
		*i++
		return args[*i], nil
	}
	for i := 0; i < len(args); i++ {
		arg := args[i]
		name, inline, hasInline := arg, "", false
		if eq := strings.Index(arg, "="); eq >= 0 {
			name, inline, hasInline = arg[:eq], arg[eq+1:], true
		}
		switch name {
		case "--proc-root":
			value, ferr := next(&i, name, inline, hasInline)
			if ferr != nil {
				return "", "", 0, ferr
			}
			procRoot = value
		case "--sysfs-root":
			value, ferr := next(&i, name, inline, hasInline)
			if ferr != nil {
				return "", "", 0, ferr
			}
			sysfsRoot = value
		case "--interval-ms":
			value, ferr := next(&i, name, inline, hasInline)
			if ferr != nil {
				return "", "", 0, ferr
			}
			ms, aerr := strconv.Atoi(value)
			if aerr != nil || ms <= 0 {
				return "", "", 0, fmt.Errorf("kabuto-wm: --interval-ms inválido: %s", value)
			}
			intervalMs = ms
		default:
			return "", "", 0, fmt.Errorf("kabuto-wm: bandera desconocida: %s", arg)
		}
	}
	return procRoot, sysfsRoot, intervalMs, nil
}

// resourceSample es una línea JSON de watch-resources. Los campos son los
// mismos valores que entregaba el script por espacios, con nombre.
type resourceSample struct {
	CPU          int    `json:"cpu"`
	RAM          int    `json:"ram"`
	GPU          int    `json:"gpu"`
	Swap         int    `json:"swap"`
	Net          int    `json:"net"`
	PowerProfile string `json:"powerProfile"`
	Temperature  int    `json:"temperature"`
	RxRate       int64  `json:"rxRate"`
	TxRate       int64  `json:"txRate"`
}

// resourcesSampler guarda el estado entre muestras: deltas de CPU y de red,
// caché de la interfaz y su velocidad, carga NVIDIA y perfil de energía.
type resourcesSampler struct {
	procRoot  string
	sysfsRoot string
	// pathEnv fija el PATH para las herramientas externas del sampler
	// (busctl, nvidia-smi). En producción queda vacío y se usa el del
	// proceso; en los tests permite inyectar stubs sin tocar el entorno
	// global del paquete.
	pathEnv string

	tick int64

	// CPU: totales de la muestra anterior (primera muestra: sin delta).
	prevTotal     uint64
	prevIdleTotal uint64
	hasPrevCPU    bool

	// GPU NVIDIA: última carga consultada y tick a partir del que se puede
	// volver a consultar (cada 3 s; 15 s si la secundaria está libre).
	nvidiaLoad int
	nvidiaNext int64

	// Red: interfaz cacheada y su velocidad de enlace en Mbps.
	iface      string
	ifaceSpeed int64

	prevIface   string
	prevRx      int64
	prevTx      int64
	hasPrevRxTx bool

	powerProfile string
}

func newResourcesSamplerEnv(procRoot, sysfsRoot, pathEnv string) *resourcesSampler {
	if procRoot == "" {
		procRoot = resourcesProcRoot
	}
	if sysfsRoot == "" {
		sysfsRoot = resourcesSysfsRoot
	}
	return &resourcesSampler{
		procRoot:     procRoot,
		sysfsRoot:    sysfsRoot,
		pathEnv:      pathEnv,
		ifaceSpeed:   1000,
		powerProfile: "balanced",
	}
}

// sampleOnce toma una muestra completa. Si /proc/stat no se puede leer o
// parsear devuelve la muestra parcial con error: el bucle termina con error
// sólo si todavía no ha emitido ninguna línea (sin datos no hay nada que
// muestrear y QML relanza con backoff); con datos previos emite el resto en
// ceros y sigue, conservando el estado anterior de CPU.
func (s *resourcesSampler) sampleOnce() (resourceSample, error) {
	s.tick++
	sample := resourceSample{PowerProfile: s.powerProfile}

	// CPU agregada desde /proc/stat (suma de user..steal; guest y
	// guest_nice se ignoran como en el script).
	var cpuErr error
	total, idleTotal, err := readCPUStatTimes(s.procRoot)
	if err != nil {
		cpuErr = err
	} else {
		sample.CPU = s.cpuPercent(total, idleTotal)
	}

	// RAM y swap/zram desde /proc/meminfo (truncado entero).
	memTotal, memAvailable, swapTotal, swapFree := readMemInfoValues(s.procRoot)
	sample.RAM = percentUsed(memTotal, memAvailable)
	sample.Swap = percentUsed(swapTotal, swapFree)

	// GPU (AMD por sysfs; NVIDIA por nvidia-smi sólo si no hay AMD).
	sample.GPU = s.sampleGPU()

	// Red por la interfaz por defecto.
	sample.Net, sample.RxRate, sample.TxRate = s.sampleNetwork()

	// Perfil de energía cada 6 ticks (tick%6==1, primera muestra incluida).
	if s.tick%6 == 1 {
		s.powerProfile = readActivePowerProfileEnv(s.powerProfile, s.pathEnv)
	}
	sample.PowerProfile = s.powerProfile

	// Temperatura de la CPU desde hwmon.
	sample.Temperature = sampleTemperatureC(s.sysfsRoot)

	return sample, cpuErr
}

// readCPUStatTimes lee la línea agregada "cpu " de /proc/stat y devuelve el
// total (user+nice+system+idle+iowait+irq+softirq+steal) y el tiempo en
// reposo (idle+iowait). Falla si no se puede leer o parsear.
func readCPUStatTimes(procRoot string) (total, idleTotal uint64, err error) {
	raw, rerr := os.ReadFile(filepath.Join(procRoot, "stat"))
	if rerr != nil {
		return 0, 0, fmt.Errorf("leer /proc/stat: %w", rerr)
	}
	for _, line := range strings.Split(string(raw), "\n") {
		if !strings.HasPrefix(line, "cpu ") {
			continue
		}
		fields := strings.Fields(line)
		// fields[0]="cpu"; 1=user 2=nice 3=system 4=idle 5=iowait
		// 6=irq 7=softirq 8=steal. guest/guest_nice (9, 10) se ignoran.
		if len(fields) < 9 {
			return 0, 0, fmt.Errorf("línea cpu de /proc/stat incompleta")
		}
		values := make([]uint64, 8)
		for i := 0; i < 8; i++ {
			value, perr := strconv.ParseUint(fields[i+1], 10, 64)
			if perr != nil {
				return 0, 0, fmt.Errorf("campo %d de /proc/stat no numérico: %w", i+1, perr)
			}
			values[i] = value
		}
		for _, value := range values {
			total += value
		}
		idleTotal = values[3] + values[4]
		return total, idleTotal, nil
	}
	return 0, 0, fmt.Errorf("sin línea agregada cpu en /proc/stat")
}

// cpuPercent calcula 100*(delta-idle_delta)/delta truncado. La primera
// muestra (sin anterior) es 0 y actualiza el estado.
func (s *resourcesSampler) cpuPercent(total, idleTotal uint64) int {
	defer func() {
		s.prevTotal = total
		s.prevIdleTotal = idleTotal
		s.hasPrevCPU = true
	}()
	if !s.hasPrevCPU || total <= s.prevTotal {
		return 0
	}
	delta := total - s.prevTotal
	var idleDelta uint64
	if idleTotal > s.prevIdleTotal {
		idleDelta = idleTotal - s.prevIdleTotal
	}
	if idleDelta > delta {
		idleDelta = delta
	}
	return int(100 * (delta - idleDelta) / delta)
}

// percentUsed es 100*(total-disponible)/total truncado; 0 si total<=0.
func percentUsed(total, available int64) int {
	if total <= 0 {
		return 0
	}
	return int(100 * (total - available) / total)
}

// readMemInfoValues lee MemTotal, MemAvailable, SwapTotal y SwapFree de
// /proc/meminfo (kB). Si el archivo falta o falla, devuelve ceros.
func readMemInfoValues(procRoot string) (memTotal, memAvailable, swapTotal, swapFree int64) {
	raw, err := os.ReadFile(filepath.Join(procRoot, "meminfo"))
	if err != nil {
		return 0, 0, 0, 0
	}
	for _, line := range strings.Split(string(raw), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 2 {
			continue
		}
		key := strings.TrimSuffix(fields[0], ":")
		value, perr := strconv.ParseInt(fields[1], 10, 64)
		if perr != nil {
			continue
		}
		switch key {
		case "MemTotal":
			memTotal = value
		case "MemAvailable":
			memAvailable = value
		case "SwapTotal":
			swapTotal = value
		case "SwapFree":
			swapFree = value
		}
	}
	return memTotal, memAvailable, swapTotal, swapFree
}

// sampleGPU lee la carga de la GPU. AMD (amdgpu) va por sysfs: el primer
// gpu_busy_percent legible en orden de glob manda (vacío = sin dato AMD y se
// pasa a NVIDIA; no numérico = 0, igual que el clamp de la shell vieja). El
// driver NVIDIA no publica la carga en sysfs: sin AMD se consulta
// nvidia-smi, cada 3 ticks y sólo a las gráficas despiertas, porque en un
// portátil híbrido nvidia-smi las encendería. Si una secundaria (boot_vga=0)
// está libre se esperan 15 ticks: el driver necesita unos 10 sin consultas.
// Manda la mayor carga entre las despiertas; carga no numérica = 0.
func (s *resourcesSampler) sampleGPU() int {
	// GPU AMD por sysfs. Si no hay dato legible, se sigue a NVIDIA.
	matches, _ := filepath.Glob(filepath.Join(s.sysfsRoot, "class/drm/card*/device/gpu_busy_percent"))
	for _, path := range matches {
		raw, err := os.ReadFile(path)
		if err != nil {
			continue
		}
		text := strings.TrimSpace(string(raw))
		if text == "" {
			// Legible pero vacío: sin dato AMD, como `gpu=""` en el script.
			break
		}
		return parseDigitsInt(text)
	}

	if s.tick >= s.nvidiaNext {
		s.nvidiaLoad = 0
		s.nvidiaNext = s.tick + 3
		waitSecondary := false
		slots, _ := filepath.Glob(filepath.Join(s.sysfsRoot, "bus/pci/drivers/nvidia/*:*"))
		tool := whichInPath(s.pathEnv, "nvidia-smi")
		for _, device := range slots {
			statusRaw, err := os.ReadFile(filepath.Join(device, "power/runtime_status"))
			if err != nil {
				continue
			}
			if strings.TrimSpace(string(statusRaw)) != "active" {
				continue
			}
			load := 0
			if tool != "" {
				res := kdeutil.RunTimeout(2*time.Second, tool, "-i", filepath.Base(device),
					"--query-gpu=utilization.gpu", "--format=csv,noheader,nounits")
				load = parseNvidiaLoadField(res.Stdout)
			}
			if load > s.nvidiaLoad {
				s.nvidiaLoad = load
			}
			if raw, err := os.ReadFile(filepath.Join(device, "boot_vga")); err == nil &&
				strings.TrimSpace(string(raw)) == "0" {
				waitSecondary = true
			}
		}
		if waitSecondary && s.nvidiaLoad == 0 {
			s.nvidiaNext = s.tick + 15
		}
	}
	return s.nvidiaLoad
}

// parseDigitsInt convierte un texto de sólo dígitos ASCII a entero; si no,
// devuelve 0 (equivalente a la regex ^[0-9]+$ del script).
func parseDigitsInt(text string) int {
	text = strings.TrimSpace(text)
	if text == "" {
		return 0
	}
	for _, r := range text {
		if r < '0' || r > '9' {
			return 0
		}
	}
	value, err := strconv.Atoi(text)
	if err != nil {
		return 0
	}
	return value
}

func execLookPathIn(pathEnv, name string) string {
	if strings.ContainsRune(name, os.PathSeparator) {
		if info, err := os.Stat(name); err == nil && !info.IsDir() && info.Mode()&0o111 != 0 {
			return name
		}
		return ""
	}
	for _, dir := range filepath.SplitList(pathEnv) {
		if dir == "" {
			dir = "."
		}
		candidate := filepath.Join(dir, name)
		if info, err := os.Stat(candidate); err == nil && !info.IsDir() && info.Mode()&0o111 != 0 {
			return candidate
		}
	}
	return ""
}

// whichInPath busca un ejecutable en un PATH dado (los stubs de los tests lo
// fuerzan); con pathEnv vacío delega en kdeutil.Which (PATH del proceso más
// ~/.local/bin), que es la búsqueda normal en producción.
func whichInPath(pathEnv, name string) string {
	if pathEnv == "" {
		return kdeutil.Which(name)
	}
	if found := execLookPathIn(pathEnv, name); found != "" {
		return found
	}
	return ""
}

// parseNvidiaLoadField toma la primera línea de la salida de nvidia-smi y
// exige sólo dígitos (carga no numérica = 0, como el script).
func parseNvidiaLoadField(stdout string) int {
	line := stdout
	if idx := strings.IndexByte(line, '\n'); idx >= 0 {
		line = line[:idx]
	}
	return parseDigitsInt(line)
}

// sampleNetwork calcula la escala de red y las tasas rx/tx de la interfaz por
// defecto. La interfaz se cachea y sólo se redescubre si queda vacía o
// desaparece de sysfs; la velocidad del enlace se lee sólo al (re)descubrirla.
func (s *resourcesSampler) sampleNetwork() (net int, rxRate, txRate int64) {
	netDir := filepath.Join(s.sysfsRoot, "class/net", s.iface)
	if s.iface == "" {
		s.discoverIface()
	} else if _, err := os.Stat(netDir); err != nil {
		s.discoverIface()
	}
	if s.iface == "" {
		return 0, 0, 0
	}
	ifaceDir := filepath.Join(s.sysfsRoot, "class/net", s.iface)
	rx := readUintFile(filepath.Join(ifaceDir, "statistics/rx_bytes"))
	tx := readUintFile(filepath.Join(ifaceDir, "statistics/tx_bytes"))

	if s.iface == s.prevIface && s.hasPrevRxTx {
		rxRate = rx - s.prevRx
		if rxRate < 0 {
			rxRate = 0
		}
		txRate = tx - s.prevTx
		if txRate < 0 {
			txRate = 0
		}
		net = scaleNetPercent(rxRate+txRate, s.ifaceSpeed)
	}
	s.prevIface = s.iface
	s.prevRx = rx
	s.prevTx = tx
	s.hasPrevRxTx = true
	return net, rxRate, txRate
}

// discoverIface busca la ruta por defecto en <proc>/net/route (destino
// 00000000) y, si no hay, la primera entrada de sysfs que no sea "lo".
// Después lee la velocidad del enlace (inválida o <=0 => 1000 Mbps).
func (s *resourcesSampler) discoverIface() {
	s.iface = ""
	if raw, err := os.ReadFile(filepath.Join(s.procRoot, "net/route")); err == nil {
		for _, line := range strings.Split(string(raw), "\n") {
			fields := strings.Fields(line)
			if len(fields) >= 2 && fields[1] == "00000000" {
				s.iface = fields[0]
				break
			}
		}
	}
	if s.iface == "" {
		matches, _ := filepath.Glob(filepath.Join(s.sysfsRoot, "class/net/*"))
		for _, path := range matches {
			base := filepath.Base(path)
			if base != "lo" && base != "*" {
				s.iface = base
				break
			}
		}
	}

	s.ifaceSpeed = 1000
	if s.iface != "" {
		if raw, err := os.ReadFile(filepath.Join(s.sysfsRoot, "class/net", s.iface, "speed")); err == nil {
			if speed := parseDigitsInt64(string(raw)); speed > 0 {
				s.ifaceSpeed = speed
			}
		}
	}
}

// readUintFile lee un entero simple de un archivo de sysfs; 0 si falla.
func readUintFile(path string) int64 {
	raw, err := os.ReadFile(path)
	if err != nil {
		return 0
	}
	return parseDigitsInt64(string(raw))
}

// parseDigitsInt64 es parseDigitsInt para int64.
func parseDigitsInt64(text string) int64 {
	text = strings.TrimSpace(text)
	if text == "" {
		return 0
	}
	for _, r := range text {
		if r < '0' || r > '9' {
			return 0
		}
	}
	value, err := strconv.ParseInt(text, 10, 64)
	if err != nil {
		return 0
	}
	return value
}

// scaleNetPercent escala bytes/s a 0..100 por tramos, para que el tráfico
// bajo también mueva el anillo: 0-100 KB/s -> 1-20 %, 100 KB/s-1 MB/s ->
// 20-45 %, 1-10 MB/s -> 45-75 %, 10 MB/s-enlace -> 75-100 %. Si el máximo
// del enlace no supera 10 MB/s se usa 125000000 (también cuando da justo
// 10485760, para no dividir entre cero), igual que el script. Topa en 100.
func scaleNetPercent(bytesTotal, speedMbps int64) int {
	switch {
	case bytesTotal <= 0:
		return 0
	case bytesTotal <= 102400:
		return int(1 + bytesTotal*19/102400)
	case bytesTotal <= 1048576:
		return int(20 + (bytesTotal-102400)*25/946176)
	case bytesTotal <= 10485760:
		return int(45 + (bytesTotal-1048576)*30/9437184)
	default:
		maxBytes := speedMbps * 125000
		if maxBytes <= 10485760 {
			maxBytes = 125000000
		}
		net := 75 + (bytesTotal-10485760)*25/(maxBytes-10485760)
		if net > 100 {
			net = 100
		}
		return int(net)
	}
}

func newResourcesSampler(procRoot, sysfsRoot string) *resourcesSampler {
	return newResourcesSamplerEnv(procRoot, sysfsRoot, "")
}

// readActivePowerProfile lee el perfil activo directo de
// power-profiles-daemon por D-Bus (busctl, 1 s). Si falla o viene vacío,
// cae a powerProfileState() del paquete, que ya encapsula Solid, PPD y
// steamosctl sin lanzar kabuto-wm como subproceso. Sólo se aceptan
// performance|balanced|power-saver; si no, conserva el anterior.
func readActivePowerProfile(previous string) string {
	return readActivePowerProfileEnv(previous, "")
}

func readActivePowerProfileEnv(previous, pathEnv string) string {
	profile := ""
	if busctl := whichInPath(pathEnv, "busctl"); busctl != "" {
		res := kdeutil.RunTimeout(time.Second, busctl, "--system", "--timeout=1",
			"get-property", "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles",
			"net.hadess.PowerProfiles", "ActiveProfile")
		// Como el script: se parsea la salida aunque el código no sea 0
		// (busctl falla sin salida o con un error que no parsea).
		out := strings.TrimSpace(res.Stdout)
		out = strings.TrimPrefix(out, `s "`)
		out = strings.TrimSuffix(out, `"`)
		profile = strings.TrimSpace(out)
	}
	if profile == "" && !hasForcedPath(pathEnv) {
		if state := powerProfileState(); state != nil {
			if value, ok := state["profile"].(string); ok {
				profile = strings.TrimSpace(value)
			}
		}
	}
	switch profile {
	case "performance", "balanced", "power-saver":
		return profile
	}
	return previous
}

// hasForcedPath indica si el sampler trabaja con un PATH forzado (tests),
// en cuyo caso no se cae a los proveedores del sistema para mantener el
// entorno hermético.
func hasForcedPath(pathEnv string) bool {
	return strings.TrimSpace(pathEnv) != ""
}

// sampleTemperatureC busca el primer hwmon coretemp|k10temp|zenpower y
// devuelve temp1_input/1000 truncado. Para tras el primer sensor con nombre
// válido aunque su temperatura no se pueda leer (0), igual que el script.
func sampleTemperatureC(sysfsRoot string) int {
	matches, _ := filepath.Glob(filepath.Join(sysfsRoot, "class/hwmon/hwmon*"))
	for _, dir := range matches {
		raw, err := os.ReadFile(filepath.Join(dir, "name"))
		if err != nil {
			continue
		}
		switch strings.TrimSpace(string(raw)) {
		case "coretemp", "k10temp", "zenpower":
			milliRaw, rerr := os.ReadFile(filepath.Join(dir, "temp1_input"))
			if rerr != nil {
				return 0
			}
			milli, perr := strconv.ParseInt(strings.TrimSpace(string(milliRaw)), 10, 64)
			if perr != nil {
				return 0
			}
			return int(milli / 1000)
		}
	}
	return 0
}

// watchResourcesLoop emite una línea JSON por muestra con flush por línea
// hasta que el contexto se cancela (SIGTERM/SIGINT) o falla la escritura.
func watchResourcesLoop(ctx context.Context, sampler *resourcesSampler, interval time.Duration, out io.Writer) int {
	writer := bufio.NewWriter(out)
	ticker := time.NewTicker(interval)
	defer ticker.Stop()
	emitted := false
	for {
		sample, serr := sampler.sampleOnce()
		if serr != nil && !emitted {
			fmt.Fprintf(os.Stderr, "kabuto-wm watch-resources: %v\n", serr)
			return 1
		}
		raw, merr := json.Marshal(sample)
		if merr != nil {
			return 1
		}
		if _, werr := writer.Write(raw); werr != nil {
			return 1
		}
		if werr := writer.WriteByte('\n'); werr != nil {
			return 1
		}
		if ferr := writer.Flush(); ferr != nil {
			return 1
		}
		emitted = true
		select {
		case <-ctx.Done():
			return 0
		case <-ticker.C:
		}
	}
}

// watchResources es el bucle principal de `kabuto-wm watch-resources`:
// primera muestra inmediata y luego una por ticker (1 s por defecto).
func watchResources(args []string) int {
	procFlag, sysfsFlag, intervalMs, err := parseResourceFlags(args)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm watch-resources [--proc-root X] [--sysfs-root X] [--interval-ms N]")
		return 2
	}
	resourcesProcRoot = resolveResourcesProcRoot(procFlag)
	resourcesSysfsRoot = resolveResourcesSysfsRoot(sysfsFlag)
	sampler := newResourcesSampler(resourcesProcRoot, resourcesSysfsRoot)
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer stop()
	return watchResourcesLoop(ctx, sampler, time.Duration(intervalMs)*time.Millisecond, os.Stdout)
}

// --- discos ---------------------------------------------------------------

// diskEntry es un disco del JSON de `kabuto-wm disks` (enteros de 64 bits
// para tamaños).
type diskEntry struct {
	Device  string `json:"device"`
	Label   string `json:"label"`
	Mount   string `json:"mount"`
	Fstype  string `json:"fstype"`
	Size    int64  `json:"size"`
	Used    int64  `json:"used"`
	Avail   int64  `json:"avail"`
	Percent int    `json:"percent"`
}

// disksReport es el JSON completo de `kabuto-wm disks`.
type disksReport struct {
	OverallPercent int         `json:"overallPercent"`
	TotalSize      int64       `json:"totalSize"`
	TotalUsed      int64       `json:"totalUsed"`
	TotalAvail     int64       `json:"totalAvail"`
	Disks          []diskEntry `json:"disks"`
}

// Sistemas de archivos virtuales que no son discos de usuario.
var diskExcludedFstypes = map[string]bool{
	"tmpfs": true, "devtmpfs": true, "squashfs": true, "overlay": true,
	"efivarfs": true, "tracefs": true, "proc": true, "sysfs": true,
	"devpts": true, "cgroup": true, "cgroup2": true, "debugfs": true,
	"securityfs": true, "fusectl": true, "configfs": true, "pstore": true,
	"mqueue": true, "hugetlbfs": true, "ramfs": true, "autofs": true,
	"fuse.portal": true, "fuse.gvfsd-fuse": true,
}

// diskMountExcluded descarta ESP/arranque y montajes de host de
// contenedores/Flatpak: no son discos de usuario.
func diskMountExcluded(mount string) bool {
	switch mount {
	case "/boot", "/efi", "/esp", "/run/host":
		return true
	}
	return strings.HasPrefix(mount, "/boot/") || strings.HasPrefix(mount, "/run/host/")
}

var (
	lsblkPathRe  = regexp.MustCompile(`PATH="([^"]*)"`)
	lsblkLabelRe = regexp.MustCompile(`LABEL="([^"]*)"`)
)

// readDiskLabels lee las etiquetas de dispositivo con lsblk. En Go ya no se
// usa lsblk para nada más: sysfs no publica una etiqueta fiable, así que
// lsblk queda sólo como fuente opcional de etiquetas (5 s) y, si falta o
// falla, se aplica la misma cadena de respaldo del script.
func readDiskLabels() map[string]string {
	labels := map[string]string{}
	tool := kdeutil.Which("lsblk")
	if tool == "" {
		return labels
	}
	res := kdeutil.RunTimeout(5*time.Second, tool, "-P", "-o", "PATH,LABEL")
	for _, line := range strings.Split(res.Stdout, "\n") {
		pathMatch := lsblkPathRe.FindStringSubmatch(line)
		labelMatch := lsblkLabelRe.FindStringSubmatch(line)
		if pathMatch == nil || labelMatch == nil {
			continue
		}
		if pathMatch[1] != "" && labelMatch[1] != "" {
			labels[pathMatch[1]] = labelMatch[1]
		}
	}
	return labels
}

// decodeMountEscapes decodifica los escapes octales del kernel en
// /proc/mounts (\\040 espacio, \\011 tab, \\012 salto, \\134 barra).
func decodeMountEscapes(value string) string {
	if !strings.Contains(value, "\\") {
		return value
	}
	var out strings.Builder
	for i := 0; i < len(value); i++ {
		if value[i] == '\\' && i+3 < len(value) {
			if parsed, err := strconv.ParseUint(value[i+1:i+4], 8, 32); err == nil {
				out.WriteRune(rune(parsed))
				i += 3
				continue
			}
		}
		out.WriteByte(value[i])
	}
	return out.String()
}

// clampDiskPercent acota un porcentaje a 0..100.
func clampDiskPercent(value int64) int {
	if value < 0 {
		return 0
	}
	if value > 100 {
		return 100
	}
	return int(value)
}

// diskLabel aplica la cadena de respaldo del script: en "/" la etiqueta de
// lsblk con " (/)" o "Sistema (/)" si no hay; en el resto, la etiqueta de
// lsblk o el último componente del punto de montaje (o el punto completo).
func diskLabel(labels map[string]string, device, mount string) string {
	if mount == "/" {
		if label := labels[device]; label != "" {
			return label + " (/)"
		}
		return "Sistema (/)"
	}
	if label := labels[device]; label != "" {
		return label
	}
	base := mount[strings.LastIndex(mount, "/")+1:]
	if base == "" {
		return mount
	}
	return base
}

// disksInfo construye el informe de discos desde <proc>/mounts sin df ni
// lsblk (salvo etiquetas opcionales). El espacio por montaje sale de
// syscall.Statfs: size=Blocks*Bsize, avail=Bavail*Bsize y
// used=size-Bfree*Bsize para igualar a df. Si Statfs falla o size<=0 se
// salta la entrada. El porcentaje usa siempre la fórmula de redondeo
// ((used*100+size/2)/size): el script tomaba el pcent de df cuando era
// numérico, y df redondea igual en la práctica. Los subvolúmenes Btrfs
// comparten dispositivo: se conserva el punto de montaje más corto.
func disksInfo(procRoot string) disksReport {
	report := disksReport{Disks: []diskEntry{}}
	raw, err := os.ReadFile(filepath.Join(procRoot, "mounts"))
	if err != nil {
		return report
	}
	labels := readDiskLabels()
	byDevice := map[string]diskEntry{}

	for _, line := range strings.Split(string(raw), "\n") {
		fields := strings.Fields(line)
		if len(fields) < 3 {
			continue
		}
		device := decodeMountEscapes(fields[0])
		mount := decodeMountEscapes(fields[1])
		fstype := fields[2]

		if !strings.HasPrefix(device, "/dev/") {
			continue
		}
		if strings.HasPrefix(device, "/dev/loop") || strings.HasPrefix(device, "/dev/zram") {
			continue
		}
		if diskExcludedFstypes[fstype] {
			continue
		}
		if diskMountExcluded(mount) {
			continue
		}

		var stat syscall.Statfs_t
		if serr := syscall.Statfs(mount, &stat); serr != nil {
			continue
		}
		size := int64(stat.Blocks) * int64(stat.Bsize)
		avail := int64(stat.Bavail) * int64(stat.Bsize)
		used := size - int64(stat.Bfree)*int64(stat.Bsize)
		if size <= 0 {
			continue
		}
		percent := clampDiskPercent((used*100 + size/2) / size)

		// Múltiples subvolúmenes Btrfs comparten el mismo /dev/sdXN: nos
		// quedamos con el punto de montaje más corto (p. ej. "/" antes que
		// "/home"); si el nuevo no es más corto se descarta.
		if current, exists := byDevice[device]; exists && len(mount) >= len(current.Mount) {
			continue
		}
		byDevice[device] = diskEntry{
			Device:  device,
			Label:   diskLabel(labels, device, mount),
			Mount:   mount,
			Fstype:  fstype,
			Size:    size,
			Used:    used,
			Avail:   avail,
			Percent: percent,
		}
	}

	for _, entry := range byDevice {
		report.TotalSize += entry.Size
		report.TotalUsed += entry.Used
		report.TotalAvail += entry.Avail
		report.Disks = append(report.Disks, entry)
	}
	denom := report.TotalUsed + report.TotalAvail
	if denom > 0 {
		report.OverallPercent = clampDiskPercent((report.TotalUsed*100 + denom/2) / denom)
	}

	// Orden: "/" primero y después etiqueta en minúsculas y dispositivo,
	// comparación byte a byte como LC_ALL=C sort -t'\t' -k1,1n -k2,2 -k3,3
	// (strings.ToLower sin locale; la diferencia con locales exóticos es
	// irrelevante para etiquetas de disco).
	sort.Slice(report.Disks, func(i, j int) bool {
		left, right := report.Disks[i], report.Disks[j]
		leftOrder, rightOrder := 1, 1
		if left.Mount == "/" {
			leftOrder = 0
		}
		if right.Mount == "/" {
			rightOrder = 0
		}
		if leftOrder != rightOrder {
			return leftOrder < rightOrder
		}
		leftLabel, rightLabel := strings.ToLower(left.Label), strings.ToLower(right.Label)
		if leftLabel != rightLabel {
			return leftLabel < rightLabel
		}
		return left.Device < right.Device
	})
	return report
}

// disksCommand imprime el JSON de discos montados. --sysfs-root se acepta
// por simetría con watch-resources pero hoy no se usa: no hay etiquetas
// fiables en sysfs (ver readDiskLabels).
func disksCommand(args []string) int {
	procFlag, sysfsFlag, _, err := parseResourceFlags(args)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm disks [--proc-root X] [--sysfs-root X]")
		return 2
	}
	resourcesProcRoot = resolveResourcesProcRoot(procFlag)
	resourcesSysfsRoot = resolveResourcesSysfsRoot(sysfsFlag)
	kdeutil.PrintJSON(disksInfo(resourcesProcRoot))
	return 0
}

// --- modelo de CPU ---------------------------------------------------------

// cpuModelFromProc devuelve la línea "model name" cruda de /proc/cpuinfo
// (primera, tras ": ") o "" si no hay. La limpieza comercial la hace la
// shell (cleanCpuModel en ResourceMonitorService.qml).
func cpuModelFromProc(procRoot string) string {
	raw, err := os.ReadFile(filepath.Join(procRoot, "cpuinfo"))
	if err != nil {
		return ""
	}
	for _, line := range strings.Split(string(raw), "\n") {
		if !strings.HasPrefix(line, "model name") {
			continue
		}
		if idx := strings.Index(line, ": "); idx >= 0 {
			return strings.TrimSpace(line[idx+2:])
		}
		return ""
	}
	return ""
}

// cpuModelCommand imprime el modelo de CPU crudo en una sola línea.
func cpuModelCommand(args []string) int {
	procFlag, sysfsFlag, _, err := parseResourceFlags(args)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		fmt.Fprintln(os.Stderr, "uso: kabuto-wm cpu-model [--proc-root X]")
		return 2
	}
	resourcesProcRoot = resolveResourcesProcRoot(procFlag)
	resourcesSysfsRoot = resolveResourcesSysfsRoot(sysfsFlag)
	fmt.Println(cpuModelFromProc(resourcesProcRoot))
	return 0
}
