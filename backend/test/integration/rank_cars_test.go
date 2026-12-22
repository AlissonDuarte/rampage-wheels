package integration

import (
	"context"
	"fmt"
	"testing"

	"github.com/clashofcars/backend/internal/domain"
)

// Só vale rank com 3 carros humanos; dois humanos no mesmo carro contam um.
func TestRankNeedsThreeHumanCars(t *testing.T) {
	st := openStore(t)
	ctx := context.Background()
	roles := []domain.MatchRole{domain.RoleDriver, domain.RoleGunner}
	for n, c := range []struct {
		humans []int // humanos em cada um dos 3 primeiros carros
		ranked bool
	}{
		{[]int{1, 1, 0}, false},
		{[]int{2, 2, 0}, false},
		{[]int{1, 1, 1}, true},
		{[]int{2, 1, 1}, true},
	} {
		m, err := st.CreateMatch(ctx, domain.Match{Mode: domain.ModeDuo, MatchSize: 3})
		if err != nil {
			t.Fatal(err)
		}
		var ps []domain.MatchParticipant
		var seats []map[string]any
		var users []sessionResp
		for car, humans := range c.humans {
			for i, role := range roles {
				p := domain.MatchParticipant{CarIndex: car, Role: role, IsBot: i >= humans}
				if !p.IsBot {
					u := createGuest(t, fmt.Sprintf("ranked-%d-%d-%d", n, car, i))
					users = append(users, u)
					p.UserID, p.Token = u.User.ID, fmt.Sprintf("t%d%d", car, i)
				}
				ps = append(ps, p)
				seats = append(seats, map[string]any{"car_index": car, "role": role, "kills": 3 - car, "deaths": car,
					"distance_m": 100, "damage_dealt": 100, "damage_healed": 0, "orbs_collected": 1})
			}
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
			Ranked bool `json:"ranked"`
		}
		if code := doJSON(t, "GET", "/v1/matches/"+m.ID, users[0].Tokens.AccessToken, nil, &got); code != 200 || got.Ranked != c.ranked {
			t.Fatalf("%v: %d ranked=%v", c.humans, code, got.Ranked)
		}
		for i, u := range users {
			var w struct{ Wallets []domain.Wallet }
			doJSON(t, "GET", "/v1/wallet", u.Tokens.AccessToken, nil, &w)
			bal := map[domain.Currency]int64{}
			for _, x := range w.Wallets {
				bal[x.Currency] = x.Balance
			}
			// o primeiro usuário está no carro 0, o vencedor
			if bal["coins"] <= 0 || !c.ranked && bal["trophies"] != 0 || c.ranked && i == 0 && bal["trophies"] != 30 {
				t.Fatalf("%v usuário %d: %v", c.humans, i, bal)
			}
		}
	}
}
