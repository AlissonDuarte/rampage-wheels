package integration

import (
	"context"
	"fmt"
	"sync"
	"testing"
	"time"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/store/pg"
)

// botMatch cria uma partida pronta com um humano (carro 0) e quatro bots, como o
// matchmaking faz com FILL_WITH_BOTS.
// others ocupam os carros seguintes com mais humanos.
func botMatch(t *testing.T, st *pg.Store, userID string, others ...string) string {
	t.Helper()
	ctx := context.Background()
	m, err := st.CreateMatch(ctx, domain.Match{Mode: domain.ModeSolo, MatchSize: 5})
	if err != nil {
		t.Fatal(err)
	}
	ps := []domain.MatchParticipant{{UserID: userID, CarIndex: 0, Role: domain.RoleDriver, Token: "seat"}}
	for car := 1; car < 5; car++ {
		p := domain.MatchParticipant{IsBot: true, CarIndex: car, Role: domain.RoleDriver}
		if car <= len(others) {
			p.IsBot, p.UserID, p.Token = false, others[car-1], fmt.Sprintf("seat%d", car)
		}
		ps = append(ps, p)
	}
	if err := st.AddParticipants(ctx, m.ID, ps); err != nil {
		t.Fatal(err)
	}
	if err := st.SetMatchHandoff(ctx, m.ID, "wss://x/match/9100"); err != nil {
		t.Fatal(err)
	}
	return m.ID
}

func botResult(kills int) map[string]any {
	var seats []map[string]any
	for car := 0; car < 5; car++ {
		k := 0
		if car == 0 {
			k = kills
		}
		seats = append(seats, map[string]any{"car_index": car, "role": "driver", "kills": k, "deaths": car,
			"distance_m": 900, "damage_dealt": 300, "damage_healed": 0, "orbs_collected": 1})
	}
	return map[string]any{"participants": seats}
}

func openStore(t *testing.T) *pg.Store {
	t.Helper()
	st, err := pg.New(context.Background(), testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(st.Close)
	return st
}

func finish(t *testing.T, matchID string, body any) (int, bool) {
	t.Helper()
	var res struct {
		Already bool `json:"already_finished"`
	}
	code := doJSON(t, "POST", "/v1/service/matches/"+matchID+"/finish", "service-test-secret", body, &res)
	return code, res.Already
}

func matchState(t *testing.T, st *pg.Store, id string) domain.MatchStatus {
	t.Helper()
	m, err := st.GetMatch(context.Background(), id)
	if err != nil {
		t.Fatal(err)
	}
	return m.Status
}

func matchCount(t *testing.T, token string) int {
	t.Helper()
	var res struct {
		Matches int `json:"matches"`
	}
	if code := doJSON(t, "GET", "/v1/stats", token, nil, &res); code != 200 {
		t.Fatalf("stats %d", code)
	}
	return res.Matches
}

// Reenvios simultâneos pontuam uma vez só, e bots não recebem nada.
func TestFinishWithBotsConcurrent(t *testing.T) {
	st := openStore(t)
	u := createGuest(t, "finish-bots-device")
	id := botMatch(t, st, u.User.ID)

	var wg sync.WaitGroup
	var mu sync.Mutex
	first := 0
	for range 8 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			code, already := finish(t, id, botResult(7))
			mu.Lock()
			defer mu.Unlock()
			if code != 200 {
				t.Errorf("finish %d", code)
			} else if !already {
				first++
			}
		}()
	}
	wg.Wait()
	if first != 1 {
		t.Fatalf("pontuou %d vezes", first)
	}
	if n := matchCount(t, u.Tokens.AccessToken); n != 1 {
		t.Fatalf("partidas do jogador: %d", n)
	}
	m, err := st.GetMatch(context.Background(), id)
	if err != nil {
		t.Fatal(err)
	}
	if m.Status != domain.MatchFinished || len(m.Participants) != 5 {
		t.Fatalf("partida: %s %d", m.Status, len(m.Participants))
	}
	// o processo sai logo depois do finish: o abort não pode desfazer o resultado.
	if changed, err := st.AbortMatchIfActive(context.Background(), id); err != nil || changed {
		t.Fatalf("abort em partida encerrada: %v %v", changed, err)
	}
	if s := matchState(t, st, id); s != domain.MatchFinished {
		t.Fatalf("abort mudou partida encerrada: %s", s)
	}
}

func TestFinishRejectsImplausibleAndIncomplete(t *testing.T) {
	st := openStore(t)
	u := createGuest(t, "finish-limits-device")
	id := botMatch(t, st, u.User.ID)

	for name, body := range map[string]any{
		"kills acima do limite": botResult(501),
		"kills negativas":       botResult(-1),
		"sem os bots":           map[string]any{"participants": botResult(1)["participants"].([]map[string]any)[:1]},
	} {
		if code, _ := finish(t, id, body); code != 400 {
			t.Fatalf("%s: %d", name, code)
		}
	}
	if s := matchState(t, st, id); s != domain.MatchReady {
		t.Fatalf("recusa mudou a partida: %s", s)
	}
	if code, _ := finish(t, id, botResult(20)); code != 200 {
		t.Fatalf("resultado válido depois da recusa: %d", code)
	}
}

// Partida cancelada (processo caiu) ou órfã (sweeper) não pontua mais.
func TestFinishCancelledAndStaleMatches(t *testing.T) {
	st := openStore(t)
	ctx := context.Background()
	u := createGuest(t, "finish-cancel-device")

	aborted := botMatch(t, st, u.User.ID)
	if _, err := st.AbortMatchIfActive(ctx, aborted); err != nil {
		t.Fatal(err)
	}
	stale := botMatch(t, st, u.User.ID)
	if _, err := st.AbortStaleMatches(ctx, time.Now().Add(-time.Hour)); err != nil {
		t.Fatal(err)
	}
	if s := matchState(t, st, stale); s != domain.MatchReady {
		t.Fatalf("sweeper cancelou partida recente: %s", s)
	}
	if _, err := st.AbortStaleMatches(ctx, time.Now().Add(time.Minute)); err != nil {
		t.Fatal(err)
	}
	for _, id := range []string{aborted, stale} {
		if s := matchState(t, st, id); s != domain.MatchCancelled {
			t.Fatalf("esperava cancelled, veio %s", s)
		}
		if code, _ := finish(t, id, botResult(3)); code != 409 {
			t.Fatalf("finish em cancelada: %d", code)
		}
	}
	if n := matchCount(t, u.Tokens.AccessToken); n != 0 {
		t.Fatalf("partida cancelada pontuou: %d", n)
	}
}
