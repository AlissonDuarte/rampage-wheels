package daily

import (
	"testing"
	"time"
)

func at(s string) time.Time {
	t, err := time.Parse(time.RFC3339, s)
	if err != nil {
		panic(err)
	}
	return t
}

func TestDayTurnsAtBrasiliaMidnight(t *testing.T) {
	if d := Day(at("2026-03-01T02:59:59Z")); d != "2026-02-28" {
		t.Fatal(d)
	}
	if d := Day(at("2026-03-01T03:00:00Z")); d != "2026-03-01" {
		t.Fatal(d)
	}
	if r := ResetsAt(at("2026-03-01T02:59:59Z")).Format(time.RFC3339); r != "2026-03-01T00:00:00-03:00" {
		t.Fatal(r)
	}
}

func TestLoginStreak(t *testing.T) {
	now := at("2026-03-10T12:00:00Z")
	for _, c := range []struct {
		last    string
		lastDay int
		day     int
		claimed bool
	}{
		{"", 0, 1, false},
		{"2026-03-10", 3, 3, true},
		{"2026-03-09", 3, 4, false},
		{"2026-03-09", 7, 1, false},
		{"2026-03-08", 6, 1, false},
	} {
		if d, cl := Login(c.last, c.lastDay, now); d != c.day || cl != c.claimed {
			t.Errorf("%+v: %d %v", c, d, cl)
		}
	}
}
