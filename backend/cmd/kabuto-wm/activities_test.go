package main

import (
	"encoding/json"
	"strings"
	"testing"
)

const fakeActivitiesQDBus = `#!/bin/sh
printf '%s\n' "$*" >> "$FAKE_INTEGRATION_LOG"
case "$3" in
  *.CurrentActivity)
    printf '%s\n' "act-2"
    exit 0
    ;;
  *.ListActivities)
    printf '%s\n' "act-1" "act-2"
    exit 0
    ;;
  *.ActivityName)
    case "$4" in
      act-1) printf '%s\n' "Oficina" ;;
      act-2) printf '%s\n' "Juegos" ;;
      *) exit 1 ;;
    esac
    exit 0
    ;;
  *.NextActivity|*.PreviousActivity|*.SetCurrentActivity)
    exit 0
    ;;
  *)
    exit 1
    ;;
esac
`

func TestActivitiesStatusReadsCurrentListAndNamesFromQDBus6(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"qdbus6": fakeActivitiesQDBus,
	})
	code, stdout, stderr := captureRun(t, "activities", "status")
	if code != 0 {
		t.Fatalf("activities status = %d, stderr=%q", code, stderr)
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatalf("salida no JSON: %q: %v", stdout, err)
	}
	if doc["available"] != true || doc["current"] != "act-2" ||
		doc["currentName"] != "Juegos" {
		t.Fatalf("estado inesperado: %v", doc)
	}
	rows, ok := doc["activities"].([]any)
	if !ok || len(rows) != 2 {
		t.Fatalf("activities = %v", doc["activities"])
	}
	first, _ := rows[0].(map[string]any)
	second, _ := rows[1].(map[string]any)
	if first["id"] != "act-1" || first["name"] != "Oficina" ||
		second["id"] != "act-2" || second["name"] != "Juegos" {
		t.Fatalf("filas = %v", rows)
	}
	calls := readIntegrationLog(t, logPath)
	for _, want := range []string{
		"org.kde.ActivityManager /ActivityManager/Activities org.kde.ActivityManager.Activities.CurrentActivity",
		"org.kde.ActivityManager /ActivityManager/Activities org.kde.ActivityManager.Activities.ListActivities",
		"org.kde.ActivityManager /ActivityManager/Activities org.kde.ActivityManager.Activities.ActivityName act-1",
	} {
		if !strings.Contains(calls, want) {
			t.Fatalf("falta llamada %q:\n%s", want, calls)
		}
	}
}

func TestActivitiesStatusFallsBackToQDBusAndMissingToolIsAvailableFalse(t *testing.T) {
	isolateIntegrationTools(t, map[string]string{
		"qdbus": fakeActivitiesQDBus,
	})
	code, stdout, stderr := captureRun(t, "activities")
	if code != 0 {
		t.Fatalf("activities = %d, stderr=%q", code, stderr)
	}
	var doc activitiesState
	if err := json.Unmarshal([]byte(stdout), &doc); err != nil {
		t.Fatal(err)
	}
	if !doc.Available || doc.Current != "act-2" || len(doc.Activities) != 2 {
		t.Fatalf("estado con qdbus = %+v", doc)
	}

	isolateIntegrationTools(t, nil)
	code, stdout, stderr = captureRun(t, "activities", "status")
	if code != 0 || stderr != "" {
		t.Fatalf("status sin qdbus = %d, stderr=%q", code, stderr)
	}
	if !strings.Contains(stdout, `"available":false`) ||
		!strings.Contains(stdout, `"activities":[]`) {
		t.Fatalf("JSON sin qdbus = %q", stdout)
	}
}

func TestActivitiesActionsCallTheRightMethods(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"qdbus6": fakeActivitiesQDBus,
	})
	for _, tc := range []struct {
		args []string
		want string
	}{
		{[]string{"activities", "next"}, ".NextActivity"},
		{[]string{"activities", "prev"}, ".PreviousActivity"},
		{[]string{"activities", "set", "0f1a2b3c-4d5e-6f70-8192-a3b4c5d6e7f8"}, ".SetCurrentActivity 0f1a2b3c-4d5e-6f70-8192-a3b4c5d6e7f8"},
	} {
		code, _, stderr := captureRun(t, tc.args...)
		if code != 0 {
			t.Fatalf("%v = %d, stderr=%q", tc.args, code, stderr)
		}
		if calls := readIntegrationLog(t, logPath); !strings.Contains(calls, tc.want) {
			t.Fatalf("%v no llamó a %s:\n%s", tc.args, tc.want, calls)
		}
	}
}

func TestActivitiesSetRejectsUnsafeIdentifiersWithoutCallingQDBus(t *testing.T) {
	_, logPath := isolateIntegrationTools(t, map[string]string{
		"qdbus6": fakeActivitiesQDBus,
	})
	invalid := []string{
		"", "-e", "../x", "a b", "foo_bar", "a;rm", "$(id)", "id|cat",
	}
	for _, id := range invalid {
		code, _, _ := captureRun(t, "activities", "set", id)
		if code != 2 {
			t.Fatalf("activities set %q = %d, want 2", id, code)
		}
	}
	if calls := readIntegrationLog(t, logPath); calls != "" {
		t.Fatalf("un id inválido llamó a qdbus:\n%s", calls)
	}
	if code, _, _ := captureRun(t, "activities", "set"); code != 2 {
		t.Fatalf("set sin id = %d, want 2", code)
	}
	if code, _, _ := captureRun(t, "activities", "inventada"); code != 2 {
		t.Fatalf("acción desconocida = %d, want 2", code)
	}
	if code, _, _ := captureRun(t, "activities", "next", "extra"); code != 2 {
		t.Fatalf("next extra = %d, want 2", code)
	}
}

func TestActivitiesReportsClearErrors(t *testing.T) {
	isolateIntegrationTools(t, map[string]string{
		"qdbus6": "#!/bin/sh\nprintf 'no hay sesión D-Bus\\n' >&2\nexit 2\n",
	})
	code, _, stderr := captureRun(t, "activities", "next")
	if code != 1 || !strings.Contains(stderr, "no hay sesión D-Bus") {
		t.Fatalf("next con qdbus fallando = %d, stderr=%q", code, stderr)
	}
	isolateIntegrationTools(t, map[string]string{
		"qdbus6": fakeActivitiesQDBus,
	})
	// CurrentActivity/ListActivities fallan: status sigue respondiendo 0.
	isolateIntegrationTools(t, nil)
	code, _, stderr = captureRun(t, "activities", "next")
	if code != 1 || !strings.Contains(stderr, "qdbus") {
		t.Fatalf("next sin qdbus = %d, stderr=%q", code, stderr)
	}
}

func TestParseActivityIDsFiltersAndDeduplicates(t *testing.T) {
	ids := parseActivityIDs("\"act-1\"\nact-2\r\nact-1\nmala id\n../x\n\n")
	if len(ids) != 2 || ids[0] != "act-1" || ids[1] != "act-2" {
		t.Fatalf("parseActivityIDs = %v", ids)
	}
	if safeActivityID.MatchString("../x") || safeActivityID.MatchString("-e") ||
		!safeActivityID.MatchString("0f1a2b3c-4d5e-6f70-8192-a3b4c5d6e7f8") {
		t.Fatalf("regex de id insegura")
	}
}
