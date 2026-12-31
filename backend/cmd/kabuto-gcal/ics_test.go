package main

import (
	"strings"
	"testing"
	"time"
)

func TestOverlapsRangeMatchesDayBounds(t *testing.T) {
	event := Event{
		Start: time.Date(2026, 11, 4, 10, 0, 0, 0, time.UTC),
		End:   time.Date(2026, 11, 4, 12, 0, 0, 0, time.UTC),
	}
	if !overlapsRange(event, civilDate(2026, 11, 4), civilDate(2026, 11, 4)) {
		t.Fatal("el evento debería solapar su propio día")
	}
	if overlapsRange(event, civilDate(2026, 11, 1), civilDate(2026, 11, 3)) {
		t.Fatal("el evento no debería solapar días anteriores")
	}
	if overlapsRange(event, civilDate(2026, 11, 5), civilDate(2026, 11, 30)) {
		t.Fatal("el evento no debería solapar días posteriores")
	}

	allDay := Event{
		AllDay: true,
		Start:  time.Date(2026, 11, 4, 0, 0, 0, 0, time.UTC),
		End:    time.Date(2026, 11, 6, 0, 0, 0, 0, time.UTC),
	}
	if !overlapsRange(allDay, civilDate(2026, 11, 4), civilDate(2026, 11, 4)) ||
		!overlapsRange(allDay, civilDate(2026, 11, 5), civilDate(2026, 11, 5)) ||
		overlapsRange(allDay, civilDate(2026, 11, 6), civilDate(2026, 11, 6)) {
		t.Fatalf("límites de evento de día completo inesperados")
	}
}

func TestOverlapsRangeDoesNotExpandHugeEvent(t *testing.T) {
	event := Event{
		Start: time.Date(2000, 1, 1, 0, 0, 0, 0, time.UTC),
		End:   time.Date(9999, 12, 31, 0, 0, 0, 0, time.UTC),
	}
	start := time.Now()
	if !overlapsRange(event, civilDate(2026, 11, 1), civilDate(2026, 11, 30)) {
		t.Fatal("un evento de siglos debería solapar el rango")
	}
	if elapsed := time.Since(start); elapsed > time.Second {
		t.Fatalf("overlapsRange tardó %v: no debe expandir los días del evento", elapsed)
	}
}

func TestParseICSSkipsMalformedEventAndRequiresCalendarHeader(t *testing.T) {
	ics := strings.Join([]string{
		"BEGIN:VCALENDAR",
		"BEGIN:VEVENT",
		"UID:uno",
		"SUMMARY:Primero",
		"DTSTART:20261103T100000Z",
		"END:VEVENT",
		"BEGIN:VEVENT",
		"UID:roto",
		"SUMMARY:Sin inicio",
		"END:VEVENT",
		"BEGIN:VEVENT",
		"UID:dos",
		"SUMMARY:Segundo",
		"DTSTART:20261104T100000Z",
		"END:VEVENT",
		"END:VCALENDAR",
	}, "\r\n")
	events, err := parseICS(ics)
	if err != nil {
		t.Fatalf("parseICS: %v", err)
	}
	if len(events) != 2 {
		t.Fatalf("eventos = %d, quiero 2", len(events))
	}
	if events[0].Summary != "Primero" || events[1].Summary != "Segundo" {
		t.Fatalf("eventos inesperados: %+v", events)
	}
	if _, err := parseICS("<html>login</html>"); err == nil {
		t.Fatal("parseICS debería rechazar contenido sin BEGIN:VCALENDAR")
	}
}

func TestYearlyOrdinalByDayWithoutByMonthUsesYear(t *testing.T) {
	start := time.Date(2026, 1, 1, 9, 0, 0, 0, time.UTC)
	occurrences := ruleOccurrences(
		"FREQ=YEARLY;BYDAY=2TU",
		start,
		civilDate(2026, 1, 1),
		civilDate(2026, 12, 31),
	)
	if len(occurrences) != 1 {
		t.Fatalf("ocurrencias = %v, quiero sólo el segundo martes del año", occurrences)
	}
	want := time.Date(2026, 1, 13, 9, 0, 0, 0, time.UTC)
	if !occurrences[0].Equal(want) {
		t.Fatalf("ocurrencia = %v, quiero %v", occurrences[0], want)
	}

	negative := ruleOccurrences(
		"FREQ=YEARLY;BYDAY=-1FR",
		start,
		civilDate(2026, 1, 1),
		civilDate(2026, 12, 31),
	)
	if len(negative) != 1 || !negative[0].Equal(time.Date(2026, 12, 25, 9, 0, 0, 0, time.UTC)) {
		t.Fatalf("último viernes del año inesperado: %v", negative)
	}
}

func TestYearlyOrdinalByDayWithByMonthKeepsMonthlySemantics(t *testing.T) {
	start := time.Date(2026, 1, 1, 9, 0, 0, 0, time.UTC)
	occurrences := ruleOccurrences(
		"FREQ=YEARLY;BYMONTH=3;BYDAY=2SU",
		start,
		civilDate(2026, 1, 1),
		civilDate(2026, 12, 31),
	)
	if len(occurrences) != 1 {
		t.Fatalf("ocurrencias = %v, quiero sólo una", occurrences)
	}
	want := time.Date(2026, 3, 8, 9, 0, 0, 0, time.UTC)
	if !occurrences[0].Equal(want) {
		t.Fatalf("ocurrencia = %v, quiero %v", occurrences[0], want)
	}
}
