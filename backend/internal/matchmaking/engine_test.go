package matchmaking

import (
	"testing"
	"time"

	"github.com/clashofcars/backend/internal/domain"
)

func newSoloTicket(id, user string, at time.Time) *Ticket {
	return &Ticket{
		ID:         id,
		UserID:     user,
		Mode:       domain.ModeSolo,
		Players:    []Player{{UserID: user, Role: domain.RoleDriver}},
		EnqueuedAt: at,
		ExpiresAt:  at.Add(10 * time.Minute),
	}
}

func newPartyTicket(id, leader, member string, at time.Time) *Ticket {
	return &Ticket{
		ID:      id,
		UserID:  leader,
		Mode:    domain.ModeDuo,
		PartyID: "party-" + id,
		Players: []Player{
			{UserID: leader, Role: domain.RoleDriver},
			{UserID: member, Role: domain.RoleGunner},
		},
		EnqueuedAt: at,
		ExpiresAt:  at.Add(10 * time.Minute),
	}
}

func newDuoSoloTicket(id, user string, at time.Time) *Ticket {
	return &Ticket{
		ID:         id,
		UserID:     user,
		Mode:       domain.ModeDuo,
		Players:    []Player{{UserID: user, Role: domain.RoleDriver}},
		EnqueuedAt: at,
		ExpiresAt:  at.Add(10 * time.Minute),
	}
}

func carContainsBoth(c Car, a, b string) bool {
	has := func(u string) bool {
		return (c.Driver != nil && c.Driver.UserID == u) || (c.Gunner != nil && c.Gunner.UserID == u)
	}
	return has(a) && has(b)
}

func findCarWithPair(m FormedMatch, a, b string) (Car, bool) {
	for _, c := range m.Cars {
		if carContainsBoth(c, a, b) {
			return c, true
		}
	}
	return Car{}, false
}

func TestPartyOfTwoNotSeparated(t *testing.T) {
	e := New(5, time.Minute, false)
	base := time.Now()
	mustEnqueue(t, e, newPartyTicket("p1", "A", "B", base))
	mustEnqueue(t, e, newPartyTicket("p2", "C", "D", base))
	mustEnqueue(t, e, newPartyTicket("p3", "E", "F", base))
	mustEnqueue(t, e, newPartyTicket("p4", "G", "H", base))
	mustEnqueue(t, e, newPartyTicket("p5", "I", "J", base))

	formed := e.Tick()
	if len(formed) != 1 {
		t.Fatalf("esperava 1 partida, obteve %d", len(formed))
	}
	m := formed[0]
	if m.Mode != domain.ModeDuo {
		t.Fatalf("esperava modo duo, obteve %s", m.Mode)
	}
	if len(m.Cars) != 5 {
		t.Fatalf("esperava 5 carros, obteve %d", len(m.Cars))
	}
	// A e B devem permanecer no mesmo carro (mesmo car_index).
	if _, ok := findCarWithPair(m, "A", "B"); !ok {
		t.Fatalf("A e B foram separados: %+v", m.Cars)
	}
	if _, ok := findCarWithPair(m, "C", "D"); !ok {
		t.Fatalf("C e D foram separados")
	}
}

func TestSoloDuoPlayersPaired(t *testing.T) {
	e := New(5, time.Minute, false)
	base := time.Now()
	mustEnqueue(t, e, newDuoSoloTicket("s1", "A", base))
	mustEnqueue(t, e, newDuoSoloTicket("s2", "B", base))
	mustEnqueue(t, e, newPartyTicket("p1", "C", "D", base))
	mustEnqueue(t, e, newPartyTicket("p2", "E", "F", base))
	mustEnqueue(t, e, newPartyTicket("p3", "G", "H", base))
	mustEnqueue(t, e, newPartyTicket("p4", "I", "J", base))

	formed := e.Tick()
	if len(formed) != 1 {
		t.Fatalf("esperava 1 partida, obteve %d", len(formed))
	}
	m := formed[0]
	if len(m.Cars) != 5 {
		t.Fatalf("esperava 5 carros, obteve %d", len(m.Cars))
	}
	// A e B (solitários) devem ter sido pareados no mesmo carro.
	car, ok := findCarWithPair(m, "A", "B")
	if !ok {
		t.Fatalf("solitários A e B não foram pareados: %+v", m.Cars)
	}
	if car.Driver == nil || car.Gunner == nil {
		t.Fatalf("carro pareado deve ter motorista e atirador: %+v", car)
	}
}

func TestSoloMatchFormed(t *testing.T) {
	e := New(5, time.Minute, false)
	base := time.Now()
	for i, u := range []string{"A", "B", "C", "D", "E"} {
		mustEnqueue(t, e, newSoloTicket(string(rune('a'+i)), u, base))
	}
	formed := e.Tick()
	if len(formed) != 1 {
		t.Fatalf("esperava 1 partida, obteve %d", len(formed))
	}
	if formed[0].Mode != domain.ModeSolo {
		t.Fatalf("esperava modo solo, obteve %s", formed[0].Mode)
	}
	if len(formed[0].Cars) != 5 {
		t.Fatalf("esperava 5 carros, obteve %d", len(formed[0].Cars))
	}
}

func TestDuoNotFormedBelowMatchSize(t *testing.T) {
	e := New(5, time.Minute, false)
	base := time.Now()
	mustEnqueue(t, e, newPartyTicket("p1", "A", "B", base))
	mustEnqueue(t, e, newDuoSoloTicket("s1", "C", base))
	mustEnqueue(t, e, newDuoSoloTicket("s2", "D", base))
	formed := e.Tick()
	// 1 party + 1 carro pareado = 2 carros < 5, sem bots: nada formado.
	if len(formed) != 0 {
		t.Fatalf("não deveria formar partida, formou %d", len(formed))
	}
}

func TestBotFillAfterTimeout(t *testing.T) {
	base := time.Unix(1000, 0)
	now := base
	e := New(5, 5*time.Second, true)
	e.SetClock(func() time.Time { return now })

	mustEnqueue(t, e, newDuoSoloTicket("s1", "A", base))
	mustEnqueue(t, e, newDuoSoloTicket("s2", "B", base))

	if got := e.Tick(); len(got) != 0 {
		t.Fatalf("não deveria formar antes do timeout, formou %d", len(got))
	}
	now = base.Add(6 * time.Second) // passa do timeout (5s)
	formed := e.Tick()
	if len(formed) != 1 {
		t.Fatalf("esperava 1 partida com bots, obteve %d", len(formed))
	}
	m := formed[0]
	if !m.BotFilled {
		t.Fatalf("esperava BotFilled=true")
	}
	if len(m.Cars) != 5 {
		t.Fatalf("esperava 5 carros (2 reais + 3 bots), obteve %d", len(m.Cars))
	}
	// Os dois solitários reais permanecem no mesmo carro.
	if _, ok := findCarWithPair(m, "A", "B"); !ok {
		t.Fatalf("A e B não estão no mesmo carro: %+v", m.Cars)
	}
}

func TestCancelRemovesTicket(t *testing.T) {
	e := New(5, time.Minute, false)
	base := time.Now()
	mustEnqueue(t, e, newSoloTicket("s1", "A", base))
	mustEnqueue(t, e, newSoloTicket("s2", "B", base))
	ids := e.Cancel("A")
	if len(ids) != 1 || ids[0] != "s1" {
		t.Fatalf("cancelamento inesperado: %v", ids)
	}
	if err := e.Enqueue(newSoloTicket("s3", "A", base)); err != nil {
		t.Fatalf("após cancelar, A deveria poder reentrar: %v", err)
	}
}

func mustEnqueue(t *testing.T, e *Engine, tkt *Ticket) {
	t.Helper()
	if err := e.Enqueue(tkt); err != nil {
		t.Fatalf("enqueue %s: %v", tkt.ID, err)
	}
}

func TestBotLevelMapping(t *testing.T) {
	for in, want := range map[string]string{"easy": "facil", "normal": "medio", "hard": "dificil", "": "", "ultra": ""} {
		if got := botLevel(in); got != want {
			t.Fatalf("%q -> %q, esperado %q", in, got, want)
		}
	}
}
