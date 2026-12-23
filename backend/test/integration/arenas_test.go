package integration

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"
)

// Várias arenas: "deserto" (padrão, a Arena 1) e "neo_shangai" (Arena 2, de 6 a
// 10 carros). Cliente antigo, que não manda arena, continua no deserto.

func TestRoomNeoShangai(t *testing.T) {
	host := newUser(t)
	r := newRoom(t, host, map[string]any{"arena": "neo_shangai", "fill_bots": true})
	if r.Arena != "neo_shangai" || r.MinCars != 6 || r.MaxCars != 10 {
		t.Fatalf("sala neo: %+v", r)
	}
	// o estado da sala devolve a arena para quem entra
	guest := newUser(t)
	if c, jr, _ := joinRoom(t, guest, r.Code); c != 200 || jr.Arena != "neo_shangai" || jr.MaxCars != 10 {
		t.Fatalf("entrar: %d %+v", c, jr)
	}
	_, got := getRoom(t, host, r.Code)
	if got.Arena != "neo_shangai" {
		t.Fatalf("estado: %+v", got)
	}

	// iniciar com bots completa até 6 carros e a partida sai na Neo Shangai
	var started struct {
		State string    `json:"state"`
		Match matchResp `json:"match"`
	}
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, &started); c != 200 {
		t.Fatalf("iniciar: %d %s", c, e.Error)
	}
	if started.Match.Arena != "neo_shangai" || len(started.Match.Participants) != 6 {
		t.Fatalf("partida: %+v", started.Match)
	}
	// o jogador vê a mesma arena ao consultar a partida da sala
	var guestView roomResp
	rcall(t, "GET", "/v1/rooms/"+r.Code, guest.Tokens.AccessToken, nil, &guestView)
	if guestView.Match == nil || guestView.Match.Arena != "neo_shangai" {
		t.Fatalf("handoff do convidado: %+v", guestView.Match)
	}
}

func TestRoomNeoShangaiLimits(t *testing.T) {
	host := newUser(t)
	for _, n := range []int{2, 5, 11} {
		c, e := rcall(t, "POST", "/v1/rooms", host.Tokens.AccessToken, map[string]any{"arena": "neo_shangai", "min_cars": n}, nil)
		if c != 400 || e.Error == "" {
			t.Fatalf("neo min_cars %d: %d %q", n, c, e.Error)
		}
	}
	r := newRoom(t, host, map[string]any{"arena": "neo_shangai", "min_cars": 10})
	if r.MinCars != 10 || r.MaxCars != 10 {
		t.Fatalf("sala de 10: %+v", r)
	}
	// 10 jogadores cabem, o 11º não
	for i := 1; i < 10; i++ {
		if c, _, e := joinRoom(t, newUser(t), r.Code); c != 200 {
			t.Fatalf("jogador %d: %d %s", i+1, c, e.Error)
		}
	}
	if c, _, _ := joinRoom(t, newUser(t), r.Code); c != 409 {
		t.Fatalf("11º jogador deveria dar 409, deu %d", c)
	}
}

func TestRoomInvalidArenaAndDefault(t *testing.T) {
	host := newUser(t)
	for _, a := range []string{"lua", "Neo_Shangai", "neo shangai"} {
		c, e := rcall(t, "POST", "/v1/rooms", host.Tokens.AccessToken, map[string]any{"arena": a, "min_cars": 2}, nil)
		if c != 400 || !strings.Contains(e.Error, "Arena inválida") {
			t.Fatalf("arena %q: %d %q", a, c, e.Error)
		}
	}
	// cliente antigo: sem arena => deserto, limites de sempre
	r := newRoom(t, host, map[string]any{"min_cars": 2})
	if r.Arena != "deserto" || r.MaxCars != 2 {
		t.Fatalf("padrão: %+v", r)
	}
	// o id antigo do cliente continua valendo e sai normalizado
	other := newUser(t)
	r = newRoom(t, other, map[string]any{"arena": "parque_do_deserto", "min_cars": 2})
	if r.Arena != "deserto" {
		t.Fatalf("alias: %+v", r)
	}
	// no deserto o mínimo de sempre: 6 carros não cabem
	third := newUser(t)
	if c, _ := rcall(t, "POST", "/v1/rooms", third.Tokens.AccessToken, map[string]any{"arena": "deserto", "min_cars": 6}, nil); c != 400 {
		t.Fatalf("deserto min 6: %d", c)
	}
}

func TestQueueArenaChoice(t *testing.T) {
	// arena inválida: 400 e o jogador não fica na fila
	bad := createUser(t, "arena-fila-invalida")
	if c := doJSON(t, http.MethodPost, "/v1/matchmaking/join", bad.Tokens.AccessToken, map[string]any{"mode": "solo", "arena": "lua"}, nil); c != 400 {
		t.Fatalf("arena inválida: %d", c)
	}
	var none struct {
		Status string `json:"status"`
	}
	doJSON(t, http.MethodGet, "/v1/matchmaking/status", bad.Tokens.AccessToken, nil, &none)
	if none.Status == "queued" {
		t.Fatalf("não deveria estar na fila: %+v", none)
	}

	// sem arena: deserto (MATCH_SIZE=2 no app de teste), com "arena" no ticket e na partida
	var players []sessionResp
	for i := 0; i < 2; i++ {
		players = append(players, createUser(t, fmt.Sprintf("arena-fila-deserto-%d", i)))
	}
	for i, p := range players {
		var tk struct {
			Arena string `json:"arena"`
		}
		if c := doJSON(t, http.MethodPost, "/v1/matchmaking/join", p.Tokens.AccessToken, map[string]any{"mode": "solo"}, &tk); c != 201 {
			t.Fatalf("join %d: %d", i, c)
		}
		if tk.Arena != "deserto" {
			t.Fatalf("ticket sem arena deveria ser deserto: %+v", tk)
		}
	}
	if m := statusMatch(t, players[0].Tokens.AccessToken); m.Arena != "deserto" || len(m.Participants) != 2 {
		t.Fatalf("partida deserto: %+v", m)
	}

	// neo_shangai: só fecha com 6 jogadores que pediram a Neo Shangai
	var neo []sessionResp
	for i := 0; i < 6; i++ {
		neo = append(neo, createUser(t, fmt.Sprintf("arena-fila-neo-%d", i)))
	}
	for i, p := range neo {
		var tk struct {
			Arena string `json:"arena"`
		}
		if c := doJSON(t, http.MethodPost, "/v1/matchmaking/join", p.Tokens.AccessToken, map[string]any{"mode": "solo", "arena": "neo_shangai"}, &tk); c != 201 || tk.Arena != "neo_shangai" {
			t.Fatalf("join neo %d: %d %+v", i, c, tk)
		}
	}
	m := statusMatch(t, neo[0].Tokens.AccessToken)
	if m.Arena != "neo_shangai" || len(m.Participants) != 6 {
		t.Fatalf("partida neo: %+v", m)
	}
}

type arenaMatch struct {
	ID           string `json:"id"`
	Arena        string `json:"arena"`
	Participants []struct {
		UserID string `json:"user_id"`
	} `json:"participants"`
}

func statusMatch(t *testing.T, token string) arenaMatch {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		var st struct {
			Status string          `json:"status"`
			Match  json.RawMessage `json:"match"`
		}
		doJSON(t, http.MethodGet, "/v1/matchmaking/status", token, nil, &st)
		if st.Status == "matched" && len(st.Match) > 0 {
			var m arenaMatch
			if err := json.Unmarshal(st.Match, &m); err != nil {
				t.Fatal(err)
			}
			return m
		}
		time.Sleep(100 * time.Millisecond)
	}
	t.Fatal("matchmaking não completou no prazo")
	return arenaMatch{}
}
