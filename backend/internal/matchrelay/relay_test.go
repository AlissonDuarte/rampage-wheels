package matchrelay

import (
	"encoding/json"
	"testing"
)

type fakeSink struct {
	sent   [][]byte
	closed bool
}

func (f *fakeSink) Send(payload []byte) {
	f.sent = append(f.sent, append([]byte(nil), payload...))
}

func (f *fakeSink) Close() { f.closed = true }

func (f *fakeSink) last(t *testing.T) map[string]any {
	t.Helper()
	if len(f.sent) == 0 {
		t.Fatalf("nenhuma mensagem enviada")
	}
	var m map[string]any
	if err := json.Unmarshal(f.sent[len(f.sent)-1], &m); err != nil {
		t.Fatalf("payload inválido: %v", err)
	}
	return m
}

func welcomeOf(t *testing.T, b []byte) (typ string, data struct {
	Car   int    `json:"car"`
	Role  string `json:"role"`
	Peers []Peer `json:"peers"`
}) {
	t.Helper()
	var m struct {
		Type string `json:"type"`
		Data struct {
			Car   int    `json:"car"`
			Role  string `json:"role"`
			Peers []Peer `json:"peers"`
		} `json:"data"`
	}
	if err := json.Unmarshal(b, &m); err != nil {
		t.Fatalf("welcome inválido: %v", err)
	}
	return m.Type, m.Data
}

func stateOf(t *testing.T, b []byte) (typ string, data struct {
	Car int             `json:"car"`
	Seq uint64          `json:"seq"`
	D   json.RawMessage `json:"d"`
}) {
	t.Helper()
	var m struct {
		Type string `json:"type"`
		Data struct {
			Car int             `json:"car"`
			Seq uint64          `json:"seq"`
			D   json.RawMessage `json:"d"`
		} `json:"data"`
	}
	if err := json.Unmarshal(b, &m); err != nil {
		t.Fatalf("state inválido: %v", err)
	}
	return m.Type, m.Data
}

func TestWelcomeIncludesBotsAndConnectedHumans(t *testing.T) {
	r := New()
	roster := []Peer{
		{Car: 0, Role: "driver", Bot: false},
		{Car: 1, Role: "driver", Bot: true},
		{Car: 2, Role: "driver", Bot: false},
	}
	a := &fakeSink{}
	_, welcome := r.Join("m1", "userA", 0, "driver", roster, a)
	typ, data := welcomeOf(t, welcome)
	if typ != "welcome" {
		t.Fatalf("tipo=%q, esperava welcome", typ)
	}
	if data.Car != 0 || data.Role != "driver" {
		t.Fatalf("welcome car/role = %d/%s", data.Car, data.Role)
	}
	// Deve listar o bot (car 1) e ainda nenhum humano conectado.
	if len(data.Peers) != 1 || data.Peers[0].Car != 1 || !data.Peers[0].Bot {
		t.Fatalf("peers inesperados: %+v", data.Peers)
	}

	b := &fakeSink{}
	_, welcomeB := r.Join("m1", "userC", 2, "driver", roster, b)
	_, dataB := welcomeOf(t, welcomeB)
	// B (car 2) deve ver o bot + o humano A já conectado (car 0).
	if len(dataB.Peers) != 2 {
		t.Fatalf("esperava 2 peers (bot + A), obteve %+v", dataB.Peers)
	}
	// A também recebeu peer_joined de B.
	if m := a.last(t); m["type"] != "peer_joined" {
		t.Fatalf("A deveria ter recebido peer_joined, obteve %v", m)
	}
}

func TestRelayStateBroadcastsToOthersWithSeq(t *testing.T) {
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}, {Car: 1, Role: "driver"}, {Car: 2, Role: "driver"}}
	a := &fakeSink{}
	b := &fakeSink{}
	c := &fakeSink{}
	seatA, _ := r.Join("m1", "A", 0, "driver", roster, a)
	_, _ = r.Join("m1", "B", 1, "driver", roster, b)
	_, _ = r.Join("m1", "C", 2, "driver", roster, c)

	// A manda estado opaco.
	a.sent = nil
	b.sent = nil
	c.sent = nil
	r.RelayState("m1", seatA, json.RawMessage(`{"x":1,"y":2}`))

	if len(a.sent) != 0 {
		t.Fatalf("remetente não deveria receber o próprio estado")
	}
	if len(b.sent) != 1 || len(c.sent) != 1 {
		t.Fatalf("B e C deveriam receber 1 estado cada (B=%d C=%d)", len(b.sent), len(c.sent))
	}
	typ, st := stateOf(t, b.sent[0])
	if typ != "state" {
		t.Fatalf("tipo=%q", typ)
	}
	if st.Car != 0 || st.Seq != 1 {
		t.Fatalf("car=%d seq=%d", st.Car, st.Seq)
	}
	if string(st.D) != `{"x":1,"y":2}` {
		t.Fatalf("d opaco alterado: %s", st.D)
	}

	// Segundo estado incrementa o seq.
	r.RelayState("m1", seatA, json.RawMessage(`{}`))
	_, st2 := stateOf(t, b.sent[1])
	if st2.Seq != 2 {
		t.Fatalf("seq=%d, esperava 2", st2.Seq)
	}
}

func TestPeerLeft(t *testing.T) {
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}, {Car: 1, Role: "driver"}}
	a := &fakeSink{}
	b := &fakeSink{}
	_, _ = r.Join("m1", "A", 0, "driver", roster, a)
	seatB, _ := r.Join("m1", "B", 1, "driver", roster, b)

	a.sent = nil
	r.Leave("m1", seatB)
	m := a.last(t)
	if m["type"] != "peer_left" {
		t.Fatalf("A deveria receber peer_left, obteve %v", m)
	}
}

func TestReconnectClosesOldConnection(t *testing.T) {
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}}
	a1 := &fakeSink{}
	a2 := &fakeSink{}
	_, _ = r.Join("m1", "A", 0, "driver", roster, a1)
	_, _ = r.Join("m1", "A", 0, "driver", roster, a2)
	if !a1.closed {
		t.Fatalf("conexão antiga deveria ter sido fechada")
	}
	if a2.closed {
		t.Fatalf("conexão nova não deveria ter sido fechada")
	}
}

func TestLeaveOldSeatAfterReconnectIsNoop(t *testing.T) {
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}, {Car: 1, Role: "driver"}}
	a1 := &fakeSink{}
	a2 := &fakeSink{}
	b := &fakeSink{}
	seatOld, _ := r.Join("m1", "A", 0, "driver", roster, a1)
	seatNew, _ := r.Join("m1", "A", 0, "driver", roster, a2)
	_, _ = r.Join("m1", "B", 1, "driver", roster, b)

	// O readPump da conexão antiga, ao notar o fechamento, chama Leave com o
	// seat antigo — não deve derrubar a conexão nova.
	r.Leave("m1", seatOld)

	b.sent = nil
	r.RelayState("m1", seatNew, json.RawMessage(`{}`))
	if len(b.sent) != 1 {
		t.Fatalf("B deveria continuar recebendo estado do A reconectado, recebeu %d", len(b.sent))
	}
}

func TestEmptyRoomIsCleaned(t *testing.T) {
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}}
	a := &fakeSink{}
	seat, _ := r.Join("m1", "A", 0, "driver", roster, a)
	r.Leave("m1", seat)
	if len(r.rooms) != 0 {
		t.Fatalf("sala vazia deveria ter sido removida, restaram %d", len(r.rooms))
	}
	// Reentrar cria uma sala nova com contador de sequência zerado.
	a2 := &fakeSink{}
	seat2, _ := r.Join("m1", "A", 0, "driver", roster, a2)
	b := &fakeSink{}
	_, _ = r.Join("m1", "B", 1, "driver", roster, b)
	r.RelayState("m1", seat2, json.RawMessage(`{}`))
	_, st := stateOf(t, b.sent[0])
	if st.Seq != 1 {
		t.Fatalf("seq reiniciado = %d, esperava 1", st.Seq)
	}
}

func TestWelcomeCarriesArena(t *testing.T) {
	arenaOf := func(b []byte) (string, bool) {
		var m struct {
			Data map[string]any `json:"data"`
		}
		if err := json.Unmarshal(b, &m); err != nil {
			t.Fatal(err)
		}
		v, ok := m.Data["arena"]
		s, _ := v.(string)
		return s, ok
	}
	r := New()
	roster := []Peer{{Car: 0, Role: "driver"}, {Car: 1, Role: "driver"}}
	_, w := r.JoinArena("m1", "u0", 0, "driver", roster, &fakeSink{}, "neo_shangai")
	if got, ok := arenaOf(w); !ok || got != "neo_shangai" {
		t.Fatalf("welcome sem arena: %s", w)
	}
	_, w = r.Join("m2", "u0", 0, "driver", roster, &fakeSink{})
	if _, ok := arenaOf(w); ok {
		t.Fatalf("Join antigo não deve mandar arena: %s", w)
	}
}
