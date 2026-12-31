package main

import (
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
)

// --- helpers ---------------------------------------------------------------

func writeFile(t *testing.T, path, content string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
		t.Fatal(err)
	}
}

func installStub(t *testing.T, binDir, name, body string) {
	t.Helper()
	if err := os.MkdirAll(binDir, 0o755); err != nil {
		t.Fatal(err)
	}
	writeFile(t, filepath.Join(binDir, name), body)
	if err := os.Chmod(filepath.Join(binDir, name), 0o755); err != nil {
		t.Fatal(err)
	}
}

// fakeProcSys crea una pareja proc/sys mínimos con cpuinfo identificable.
func fakeProcSys(t *testing.T) (procRoot, sysfsRoot string) {
	t.Helper()
	root := t.TempDir()
	procRoot = filepath.Join(root, "proc")
	sysfsRoot = filepath.Join(root, "sys")
	writeFile(t, filepath.Join(procRoot, "stat"),
		"cpu  100 0 100 800 0 0 0 0 0 0\ncpu0 100 0 100 800 0 0 0 0 0 0\nintr 0\n")
	writeFile(t, filepath.Join(procRoot, "meminfo"),
		"MemTotal:       1000 kB\nMemAvailable:    400 kB\nSwapTotal:       200 kB\nSwapFree:        150 kB\n")
	writeFile(t, filepath.Join(procRoot, "net/route"),
		"Iface\tDestination\tGateway\neth0\t00000000\t0100007F\n")
	writeFile(t, filepath.Join(procRoot, "cpuinfo"),
		"processor\t: 0\nmodel name\t: AMD Ryzen 5 5600G with Radeon Graphics\n")
	if err := os.MkdirAll(filepath.Join(sysfsRoot, "class/net/eth0/statistics"), 0o755); err != nil {
		t.Fatal(err)
	}
	writeFile(t, filepath.Join(sysfsRoot, "class/net/eth0/speed"), "1000\n")
	writeFile(t, filepath.Join(sysfsRoot, "class/net/eth0/statistics/rx_bytes"), "1000000\n")
	writeFile(t, filepath.Join(sysfsRoot, "class/net/eth0/statistics/tx_bytes"), "500000\n")
	return procRoot, sysfsRoot
}

func TestResourceSamplerCPUAndRAM(t *testing.T) {
	procRoot, sysfsRoot := fakeProcSys(t)
	sampler := newResourcesSampler(procRoot, sysfsRoot)
	// Sin busctl en el PATH forzado el perfil conserva el anterior; el
	// resto es determinista con los archivos fake.
	sampler.pathEnv = t.TempDir()

	first, err := sampler.sampleOnce()
	if err != nil {
		t.Fatalf("primera muestra: %v", err)
	}
	if first.CPU != 0 {
		t.Errorf("primera CPU = %d, quiero 0 (sin delta)", first.CPU)
	}
	if first.RAM != 60 || first.Swap != 25 {
		t.Errorf("RAM=%d Swap=%d, quiero 60/25", first.RAM, first.Swap)
	}
	if first.PowerProfile != "balanced" {
		t.Errorf("perfil = %q, quiero balanced", first.PowerProfile)
	}

	// delta total 200 (100 busy + 100 idle) -> 50 %.
	writeFile(t, filepath.Join(procRoot, "stat"),
		"cpu  200 0 100 900 0 0 0 0 0 0\n")
	writeFile(t, filepath.Join(procRoot, "net/route"),
		"Iface\tDestination\neth0\t00000000\n")
	writeFile(t, filepath.Join(sysfsRoot, "class/net/eth0/statistics/rx_bytes"), "1100000\n")
	writeFile(t, filepath.Join(sysfsRoot, "class/net/eth0/statistics/tx_bytes"), "600000\n")
	second, err := sampler.sampleOnce()
	if err != nil {
		t.Fatalf("segunda muestra: %v", err)
	}
	if second.CPU != 50 {
		t.Errorf("segunda CPU = %d, quiero 50", second.CPU)
	}
	if second.RxRate != 100000 || second.TxRate != 100000 || second.Net == 0 {
		t.Errorf("red = %+v, quiero tasas 100000/100000 y net>0", second)
	}
}

func TestResourceSamplerRequiresProcStat(t *testing.T) {
	procRoot, sysfsRoot := fakeProcSys(t)
	if err := os.Remove(filepath.Join(procRoot, "stat")); err != nil {
		t.Fatal(err)
	}
	sampler := newResourcesSampler(procRoot, sysfsRoot)
	sampler.pathEnv = t.TempDir()
	if _, err := sampler.sampleOnce(); err == nil {
		t.Error("sin /proc/stat quiero error para que el bucle termine y QML relance")
	}
}

func TestSampleTemperatureFakeHwmon(t *testing.T) {
	root := t.TempDir()
	writeFile(t, filepath.Join(root, "class/hwmon/hwmon0/name"), "nvme\n")
	writeFile(t, filepath.Join(root, "class/hwmon/hwmon1/name"), "coretemp\n")
	writeFile(t, filepath.Join(root, "class/hwmon/hwmon1/temp1_input"), "65432\n")
	if got := sampleTemperatureC(root); got != 65 {
		t.Errorf("temperatura = %d, quiero 65", got)
	}
}

func nvidiaCard(t *testing.T, sysfsRoot, slot, status string, primary bool) {
	t.Helper()
	device := filepath.Join(sysfsRoot, "bus/pci/drivers/nvidia", slot)
	writeFile(t, filepath.Join(device, "power/runtime_status"), status+"\n")
	writeFile(t, filepath.Join(device, "boot_vga"), boolInt(primary)+"\n")
}

func whichCat(t *testing.T) string {
	t.Helper()
	for _, dir := range strings.Split(os.Getenv("PATH"), string(os.PathListSeparator)) {
		candidate := filepath.Join(dir, "cat")
		if info, err := os.Stat(candidate); err == nil && !info.IsDir() && info.Mode()&0o111 != 0 {
			return candidate
		}
	}
	t.Fatal("cat no disponible en PATH para el stub de lsblk")
	return ""
}

func boolInt(v bool) string {
	if v {
		return "1"
	}
	return "0"
}

func gpuSampler(t *testing.T, sysfsRoot, binDir string) *resourcesSampler {
	t.Helper()
	sampler := newResourcesSampler(filepath.Join(t.TempDir(), "proc"), sysfsRoot)
	sampler.pathEnv = binDir
	return sampler
}

func TestGPUAMDFromSysfs(t *testing.T) {
	procRoot, sysfsRoot := fakeProcSys(t)
	writeFile(t, filepath.Join(sysfsRoot, "class/drm/card1/device/gpu_busy_percent"), "12\n")
	sampler := newResourcesSampler(procRoot, sysfsRoot)
	sampler.pathEnv = t.TempDir()
	if got := sampler.sampleGPU(); got != 12 {
		t.Errorf("GPU AMD = %d, quiero 12", got)
	}
}

func TestGPUNvidiaActive(t *testing.T) {
	_, sysfsRoot := fakeProcSys(t)
	binDir := t.TempDir()
	calls := filepath.Join(binDir, "calls")
	installStub(t, binDir, "nvidia-smi", "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \""+calls+"\"\necho 37\n")
	nvidiaCard(t, sysfsRoot, "0000:01:00.0", "active", true)
	sampler := gpuSampler(t, sysfsRoot, binDir)
	if got := sampler.sampleGPU(); got != 37 {
		t.Errorf("GPU NVIDIA = %d, quiero 37", got)
	}
	raw, _ := os.ReadFile(calls)
	if !strings.Contains(string(raw), "-i 0000:01:00.0") {
		t.Errorf("llamadas a nvidia-smi = %q, quiero -i 0000:01:00.0", raw)
	}
}

func TestGPUNvidiaSuspendedNotAsked(t *testing.T) {
	_, sysfsRoot := fakeProcSys(t)
	binDir := t.TempDir()
	calls := filepath.Join(binDir, "calls")
	installStub(t, binDir, "nvidia-smi", "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \""+calls+"\"\necho 37\n")
	nvidiaCard(t, sysfsRoot, "0000:01:00.0", "suspended", true)
	sampler := gpuSampler(t, sysfsRoot, binDir)
	if got := sampler.sampleGPU(); got != 0 {
		t.Errorf("GPU suspendida = %d, quiero 0", got)
	}
	if raw, _ := os.ReadFile(calls); len(strings.TrimSpace(string(raw))) != 0 {
		t.Errorf("nvidia-smi no debe llamarse con la tarjeta dormida: %q", raw)
	}
}

func countStubCalls(t *testing.T, calls string) int {
	t.Helper()
	raw, err := os.ReadFile(calls)
	if err != nil {
		return 0
	}
	count := 0
	for _, line := range strings.Split(string(raw), "\n") {
		if strings.TrimSpace(line) != "" {
			count++
		}
	}
	return count
}

func TestGPUNvidiaIdleSecondaryWaits(t *testing.T) {
	_, sysfsRoot := fakeProcSys(t)
	binDir := t.TempDir()
	calls := filepath.Join(binDir, "calls")
	installStub(t, binDir, "nvidia-smi", "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \""+calls+"\"\necho 0\n")
	nvidiaCard(t, sysfsRoot, "0000:01:00.0", "active", false)
	sampler := gpuSampler(t, sysfsRoot, binDir)
	for tick := int64(1); tick <= 15; tick++ {
		sampler.tick = tick - 1
		_ = sampler.sampleGPU()
	}
	if got := countStubCalls(t, calls); got != 1 {
		t.Errorf("secundaria libre en 15 ticks: %d llamadas, quiero 1", got)
	}
}

func TestGPUNvidiaInUseEveryThreeTicks(t *testing.T) {
	for _, tc := range []struct {
		primary bool
		load    string
	}{{true, "0"}, {false, "40"}} {
		_, sysfsRoot := fakeProcSys(t)
		binDir := t.TempDir()
		calls := filepath.Join(binDir, "calls")
		installStub(t, binDir, "nvidia-smi", "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \""+calls+"\"\necho "+tc.load+"\n")
		nvidiaCard(t, sysfsRoot, "0000:01:00.0", "active", tc.primary)
		sampler := gpuSampler(t, sysfsRoot, binDir)
		for tick := int64(1); tick <= 15; tick++ {
			sampler.tick = tick - 1
			_ = sampler.sampleGPU()
		}
		if got := countStubCalls(t, calls); got < 4 {
			t.Errorf("primary=%v load=%s en 15 ticks: %d llamadas, quiero >=4", tc.primary, tc.load, got)
		}
	}
}

func TestGPUNvidiaTwoCardsMaxAndOnlyAwake(t *testing.T) {
	_, sysfsRoot := fakeProcSys(t)
	binDir := t.TempDir()
	calls := filepath.Join(binDir, "calls")
	body := "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"" + calls + "\"\n" +
		"case \"$*\" in *02:00*) echo 88 ;; *) echo 5 ;; esac\n"
	installStub(t, binDir, "nvidia-smi", body)
	nvidiaCard(t, sysfsRoot, "0000:01:00.0", "active", true)
	nvidiaCard(t, sysfsRoot, "0000:02:00.0", "active", false)
	sampler := gpuSampler(t, sysfsRoot, binDir)
	if got := sampler.sampleGPU(); got != 88 {
		t.Errorf("dos tarjetas: GPU = %d, quiero 88 (la mayor)", got)
	}

	// Con la segunda dormida sólo se consulta la despierta.
	_, sysfsRoot2 := fakeProcSys(t)
	binDir2 := t.TempDir()
	calls2 := filepath.Join(binDir2, "calls")
	installStub(t, binDir2, "nvidia-smi", "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \""+calls2+"\"\necho 9\n")
	nvidiaCard(t, sysfsRoot2, "0000:01:00.0", "active", true)
	nvidiaCard(t, sysfsRoot2, "0000:02:00.0", "suspended", false)
	sampler2 := gpuSampler(t, sysfsRoot2, binDir2)
	_ = sampler2.sampleGPU()
	raw, _ := os.ReadFile(calls2)
	lines := strings.Fields(string(raw))
	// Cada llamada registra 6 campos "-i slot --query... --format...";
	// contamos líneas completas.
	callLines := 0
	for _, line := range strings.Split(strings.TrimSpace(string(raw)), "\n") {
		if strings.TrimSpace(line) != "" {
			callLines++
		}
	}
	if callLines != 1 || !strings.Contains(string(raw), "-i 0000:01:00.0") || strings.Contains(string(raw), "02:00") {
		t.Errorf("sólo despierta: llamadas=%q líneas=%d", raw, callLines)
	}
	_ = lines
}

func TestPowerProfileFromBusctl(t *testing.T) {
	binDir := t.TempDir()
	installStub(t, binDir, "busctl", "#!/bin/sh\necho 's \"power-saver\"'\n")
	if got := readActivePowerProfileEnv("balanced", binDir); got != "power-saver" {
		t.Errorf("perfil busctl = %q, quiero power-saver sin llamar a kabuto-wm", got)
	}
}

func TestPowerProfileFallsBackAndConserves(t *testing.T) {
	binDir := t.TempDir()
	// busctl falla y no hay proveedores en el PATH forzado: conserva.
	installStub(t, binDir, "busctl", "#!/bin/sh\nexit 1\n")
	if got := readActivePowerProfileEnv("balanced", binDir); got != "balanced" {
		t.Errorf("perfil sin proveedores = %q, quiero balanced conservado", got)
	}
	if got := readActivePowerProfileEnv("performance", binDir); got != "performance" {
		t.Errorf("perfil previo performance = %q, quiero conservado", got)
	}
}

func TestScaleNetPercent(t *testing.T) {
	cases := []struct {
		bytes int64
		speed int64
		want  int
	}{
		{0, 1000, 0},
		{51200, 1000, 10},      // 1 + 51200*19/102400 = 1+9 (9.5 truncado)
		{102400, 1000, 20},     // borde del primer tramo
		{1048576, 1000, 45},    // borde del segundo
		{10485760, 1000, 75},   // borde del tercero
		{125000000, 1000, 100}, // enlace 1000 Mbps = 125 MB/s
		{200000000, 1000, 100}, // topa en 100
		{20000000, 84, 100},    // maxBytes=10500000 <= 10485760? no: 84*125000=10500000 > 10485760 -> fórmula normal
		{20000000, 83, 79},     // 83*125000=10375000 <= 10485760 -> 125000000: 75+9514240*25/114514240=75+2=77? se recalcula abajo
	}
	for _, tc := range cases {
		// El caso speed=83 se verifica con su valor exacto calculado:
		// maxBytes=125000000, (20000000-10485760)*25/(125000000-10485760)
		// = 9514240*25/114514240 = 2 (truncado) -> 77.
		want := tc.want
		if tc.speed == 83 {
			want = 77
		}
		if got := scaleNetPercent(tc.bytes, tc.speed); got != want {
			t.Errorf("scaleNetPercent(%d,%d) = %d, quiero %d", tc.bytes, tc.speed, got, want)
		}
	}
}

func TestDecodeMountEscapes(t *testing.T) {
	if got := decodeMountEscapes("/mnt/mi\\040disco"); got != "/mnt/mi disco" {
		t.Errorf("escape octal = %q, quiero espacio decodificado", got)
	}
	if got := decodeMountEscapes("/home"); got != "/home" {
		t.Errorf("sin escapes = %q", got)
	}
}

// disksFake escribe un /proc/mounts falso cuyos puntos de montaje son
// directorios reales (t.TempDir) para que Statfs funcione en el test.
func disksFake(t *testing.T) (procRoot string, dirs map[string]string) {
	t.Helper()
	root := t.TempDir()
	procRoot = filepath.Join(root, "proc")
	dirs = map[string]string{}
	for _, name := range []string{"root", "home", "media", "bootefi", "loopmnt", "tmpfsmnt"} {
		dir := filepath.Join(root, name)
		if err := os.MkdirAll(dir, 0o755); err != nil {
			t.Fatal(err)
		}
		dirs[name] = dir
	}
	longHome := dirs["home"] + "-subvolumen-largo"
	if err := os.MkdirAll(longHome, 0o755); err != nil {
		t.Fatal(err)
	}
	lines := []string{
		"/dev/fake0 " + dirs["root"] + " ext4 rw,relatime 0 0",
		"/dev/fake0 " + longHome + " btrfs rw 0 0", // subvolumen: se conserva el más corto
		"/dev/fake1 " + dirs["media"] + " xfs rw 0 0",
		"/dev/fake2 /boot/efi-candidate vfat rw 0 0",         // filtrado por mount /boot/*
		"/dev/loop0 " + dirs["loopmnt"] + " squashfs rw 0 0", // filtrado loop
		"tmpfs " + dirs["tmpfsmnt"] + " tmpfs rw 0 0",        // filtrado tmpfs
		"/dev/zram0 " + dirs["media"] + "/zram ext4 rw 0 0",  // filtrado zram
	}
	writeFile(t, filepath.Join(procRoot, "mounts"), strings.Join(lines, "\n")+"\n")
	return procRoot, dirs
}

func TestDisksInfoDedupFiltersAndTotals(t *testing.T) {
	procRoot, dirs := disksFake(t)
	// lsblk ausente en un PATH mínimo: etiquetas por respaldo.
	t.Setenv("PATH", t.TempDir())
	report := disksInfo(procRoot)
	if len(report.Disks) != 2 {
		t.Fatalf("discos = %d, quiero 2 (dedup + filtros): %+v", len(report.Disks), report.Disks)
	}
	foundFake0 := false
	for _, d := range report.Disks {
		if d.Device == "/dev/fake0" {
			foundFake0 = true
			if d.Mount != dirs["root"] {
				t.Errorf("device duplicado conservó %q, quiero el más corto %q", d.Mount, dirs["root"])
			}
		}
	}
	if !foundFake0 {
		t.Error("falta /dev/fake0 tras el dedup")
	}
	for _, d := range report.Disks {
		if d.Size <= 0 || d.Percent < 0 || d.Percent > 100 {
			t.Errorf("entrada incoherente: %+v", d)
		}
		if d.Used+d.Avail > d.Size+d.Size { // usado+libre nunca supera 2x por reservas
			t.Errorf("used+avail incoherente: %+v", d)
		}
	}
	if report.TotalSize != report.Disks[0].Size+report.Disks[1].Size ||
		report.TotalUsed != report.Disks[0].Used+report.Disks[1].Used ||
		report.TotalAvail != report.Disks[0].Avail+report.Disks[1].Avail {
		t.Errorf("totales no suman los discos: %+v", report)
	}
	if denom := report.TotalUsed + report.TotalAvail; denom > 0 {
		want := int((report.TotalUsed*100 + denom/2) / denom)
		if report.OverallPercent != want {
			t.Errorf("overallPercent = %d, quiero %d", report.OverallPercent, want)
		}
	}
	// Etiquetas de respaldo sin lsblk: basename del montaje (no es "/").
	for _, d := range report.Disks {
		want := filepath.Base(d.Mount)
		if d.Label != want {
			t.Errorf("label de %q = %q, quiero %q", d.Mount, d.Label, want)
		}
	}
}

func TestDisksInfoLabelsWithLsblkStubAndRootFirst(t *testing.T) {
	root := t.TempDir()
	dirA := filepath.Join(root, "a")
	dirB := filepath.Join(root, "b")
	for _, d := range []string{dirA, dirB} {
		if err := os.MkdirAll(d, 0o755); err != nil {
			t.Fatal(err)
		}
	}
	procRoot := filepath.Join(root, "proc")
	// "/" como montaje no puede ser un TempDir: documentamos el orden con
	// un montaje real llamado "/" vía el caso root abajo usando symlink?
	// Para el orden "/" primero usamos un mount literal "/" pero Statfs
	// sobre "/" es real en el host (sólo lectura en el test).
	writeFile(t, filepath.Join(procRoot, "mounts"),
		"/dev/fake9 "+dirB+" ext4 rw 0 0\n"+
			"/dev/fake8 / ext4 rw 0 0\n")
	binDir := t.TempDir()
	catPath := whichCat(t)
	installStub(t, binDir, "lsblk",
		"#!/bin/sh\n\""+catPath+"\" <<'EOF'\nPATH=\"/dev/fake8\" LABEL=\"STEAMOS\"\nPATH=\"/dev/fake9\" LABEL=\"Media Disco\"\nEOF\n")
	t.Setenv("PATH", binDir)
	report := disksInfo(procRoot)
	if len(report.Disks) != 2 {
		t.Fatalf("discos = %d, quiero 2: %+v", len(report.Disks), report.Disks)
	}
	if report.Disks[0].Mount != "/" {
		t.Errorf("orden: primero = %q, quiero /", report.Disks[0].Mount)
	}
	if report.Disks[0].Label != "STEAMOS (/)" {
		t.Errorf("label raíz = %q, quiero STEAMOS (/)", report.Disks[0].Label)
	}
	if report.Disks[1].Label != "Media Disco" {
		t.Errorf("label = %q, quiero Media Disco", report.Disks[1].Label)
	}
}

func TestDisksSortingIsDeterministic(t *testing.T) {
	procRoot, _ := disksFake(t)
	t.Setenv("PATH", t.TempDir())
	first := disksInfo(procRoot)
	second := disksInfo(procRoot)
	if len(first.Disks) != len(second.Disks) {
		t.Fatal("número de discos inestable")
	}
	for i := range first.Disks {
		if first.Disks[i] != second.Disks[i] {
			t.Errorf("orden inestable en %d: %+v vs %+v", i, first.Disks[i], second.Disks[i])
		}
	}
	// Orden esperado: "/" primero, luego label minúscula, luego device.
	keys := make([]string, len(first.Disks))
	for i, d := range first.Disks {
		order := 1
		if d.Mount == "/" {
			order = 0
		}
		keys[i] = string(rune('0'+order)) + "\t" + strings.ToLower(d.Label) + "\t" + d.Device
	}
	if !sort.StringsAreSorted(keys) {
		t.Errorf("claves de orden no ordenadas: %v", keys)
	}
}

func TestCPUModelFromProc(t *testing.T) {
	procRoot, _ := fakeProcSys(t)
	if got := cpuModelFromProc(procRoot); got != "AMD Ryzen 5 5600G with Radeon Graphics" {
		t.Errorf("modelo = %q", got)
	}
	if got := cpuModelFromProc(filepath.Join(t.TempDir(), "missing")); got != "" {
		t.Errorf("sin cpuinfo = %q, quiero vacío", got)
	}
}
