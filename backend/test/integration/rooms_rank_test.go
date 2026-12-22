package integration

import (
	"context"
	"fmt"
	"testing"

	"github.com/clashofcars/backend/internal/domain"
)

// Partida de sala nunca vale troféus, mesmo com 3 carros humanos; moedas e XP
// seguem as regras de sempre.
func TestCustomMatchNeverRanks(t *testing.T) {
	st := openStore(t)
	ctx := context.Background()
	for _, custom := range []bool{true, false} {
		m, err := st.CreateMatch(ctx, domain.Match{Mode: domain.ModeSolo, MatchSize: 3, Custom: custom, Arena: "parque_do_deserto", BotDifficulty: "hard"})
		if err != nil {
			t.Fatal(err)
		}
		var ps []domain.MatchParticipant
		var seats []map[string]any
		var users []sessionResp
		for car := 0; car < 3; car++ {
			u := createGuest(t, fmt.Sprintf("custom-rank-%v-%d", custom, car))
			users = append(users, u)
			ps = append(ps, domain.MatchParticipant{UserID: u.User.ID, CarIndex: car, Role: domain.RoleDriver, Token: fmt.Sprintf("c%d", car)})
			seats = append(seats, map[string]any{"car_index": car, "role": "driver", "kills": 3 - car, "deaths": car,
				"distance_m": 100, "damage_dealt": 100, "damage_healed": 0, "orbs_collected": 1})
		}
		if err := st.AddParticipants(ctx, m.ID, ps); err != nil {
			t.Fatal(err)
		}
		if err := st.SetMatchHandoff(ctx, m.ID, ""); err != nil {
			t.Fatal(err)
		}
		if code, _ := finish(t, m.ID, map[string]any{"participants": seats}); code != 200 {
			t.Fatalf("finish %d", code)
		}
		var got struct {
			Ranked        bool   `json:"ranked"`
			Custom        bool   `json:"custom"`
			Arena         string `json:"arena"`
			BotDifficulty string `json:"bot_difficulty"`
		}
		doJSON(t, "GET", "/v1/matches/"+m.ID, users[0].Tokens.AccessToken, nil, &got)
		var w struct{ Wallets []domain.Wallet }
		doJSON(t, "GET", "/v1/wallet", users[0].Tokens.AccessToken, nil, &w)
		bal := map[domain.Currency]int64{}
		for _, x := range w.Wallets {
			bal[x.Currency] = x.Balance
		}
		if got.Custom != custom || got.Ranked == custom || bal["coins"] <= 0 {
			t.Fatalf("custom=%v: %+v carteira=%v", custom, got, bal)
		}
		if custom && (bal["trophies"] != 0 || got.Arena != "parque_do_deserto" || got.BotDifficulty != "hard") {
			t.Fatalf("sala não pode mexer em troféus: %+v %v", got, bal)
		}
		if !custom && bal["trophies"] != 30 {
			t.Fatalf("partida da fila com 3 humanos deveria render troféus: %v", bal)
		}
	}
}

func TestRoomMatchIsNotRankedAndKeepsBotLevelMapping(t *testing.T) {
	host := newUser(t)
	r := newRoom(t, host, map[string]any{"fill_bots": true, "bot_difficulty": "normal", "min_cars": 2})
	var st struct {
		Match struct {
			Ranked bool `json:"ranked"`
			Custom bool `json:"custom"`
		}
	}
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, &st); c != 200 {
		t.Fatalf("%d %s", c, e.Error)
	}
	if st.Match.Ranked || !st.Match.Custom {
		t.Fatalf("partida de sala: %+v", st.Match)
	}
}
