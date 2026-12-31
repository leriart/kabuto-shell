package main

import (
	"os"
	"strings"
	"testing"
)

const fakeKScreenDoctor = `#!/bin/sh
if [ "$1" = "--json" ]; then
  printf '%s\n' '{"outputs":[{"name":"DP-1","enabled":true,"connected":true,"priority":1,"mode":"1920x1080","x":0,"y":0,"rotation":1,"modes":[{"id":"m1","width":1920,"height":1080,"refreshRate":60}]},{"name":"HDMI-A-1","enabled":false,"connected":true,"priority":0,"mode":"1280x720","x":0,"y":0,"rotation":1,"modes":[{"id":"m2","width":1280,"height":720,"refreshRate":60}]},{"name":"VIRTUAL-1","enabled":true,"connected":false,"priority":0,"mode":"1024x768","x":0,"y":0,"rotation":1,"modes":[{"id":"m3","width":1024,"height":768,"refreshRate":60}]}]}'
  exit 0
fi
printf '%s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
exit 0
`

func TestMonitorStateOmitsDisabledAndDisconnectedOutputs(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeKScreenDoctor,
	})
	state := monitorState()
	outputs, ok := state["outputs"].([]any)
	if !ok {
		t.Fatalf("outputs inválido: %#v", state["outputs"])
	}
	if len(outputs) != 1 {
		t.Fatalf("sólo debe exponerse la salida activa, got %#v", outputs)
	}
	row, _ := outputs[0].(map[string]any)
	if row["name"] != "DP-1" || row["primary"] != true {
		t.Fatalf("salida inesperada: %#v", row)
	}
	if _, err := os.Stat(logPath); err == nil {
		t.Fatalf("monitorState no debe invocar la aplicación")
	}
}

func TestMonitorApplySkipsDisabledOutputs(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"kscreen-doctor": fakeKScreenDoctor,
	})
	payload := `{"primary":"DP-1","outputs":[
		{"name":"DP-1","mode":"1920x1080","transform":"normal","x":0,"y":0},
		{"name":"HDMI-A-1","mode":"1280x720","transform":"normal","x":1920,"y":0}
	]}`
	if code := monitorApply(payload); code != 0 {
		t.Fatalf("monitorApply = %d", code)
	}
	data, err := os.ReadFile(logPath)
	if err != nil {
		t.Fatalf("kscreen-doctor no se ejecutó: %v", err)
	}
	raw := string(data)
	if !strings.Contains(raw, "output.DP-1.enable") {
		t.Fatalf("falta la salida activa: %q", raw)
	}
	if strings.Contains(raw, "HDMI-A-1") {
		t.Fatalf("no debe reactivarse una salida deshabilitada: %q", raw)
	}
}
