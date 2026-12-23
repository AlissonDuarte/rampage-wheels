package integration

import (
	"context"
	"fmt"
	"testing"

	"github.com/clashofcars/backend/internal/domain"
)

// Na fila pública o solo ganha 20% a mais em XP, moedas e troféus; duo e sala não.
func TestSoloQueuePaysTwentyPercentMore(t *testing.T) {
	st := openStore(t)
	ctx := context.Background()
	play := func(name string, mode domain.MatchMode, custom bool) (xp, coins, trophies int64) {
		m, err := st.CreateMatch(ctx, domain.Match{Mode: mode, MatchSize: 3, Custom: custom})
		if err != nil {
			t.Fatal(err)
		}
		var ps []domain.MatchParticipant
		var seats []map[string]any
		var first sessionResp
		for car := 0; car < 3; car++ {
			u := createUser(t, fmt.Sprintf("%s-%d", name, car))
			if car == 0 {
				first = u
			}
			ps = append(ps, domain.MatchParticipant{UserID: u.User.ID, CarIndex: car, Role: domain.RoleDriver, Token: fmt.Sprintf("%s%d", name, car)})
			seats = append(seats, map[string]any{"car_index": car, "role": domain.RoleDriver, "kills": 3 - car, "deaths": car,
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
		var w struct{ Wallets []domain.Wallet }
		doJSON(t, "GET", "/v1/wallet", first.Tokens.AccessToken, nil, &w)
		for _, x := range w.Wallets {
			switch x.Currency {
			case "coins":
				coins = x.Balance
			case "trophies":
				trophies = x.Balance
			}
		}
		var p struct {
			Profile struct {
				XP int64 `json:"xp"`
			} `json:"profile"`
			XP int64 `json:"xp"`
		}
		doJSON(t, "GET", "/v1/profile", first.Tokens.AccessToken, nil, &p)
		return max(p.XP, p.Profile.XP), coins, trophies
	}
	dx, dc, dt := play("bonus-duo", domain.ModeDuo, false)
	sx, sc, st2 := play("bonus-solo", domain.ModeSolo, false)
	_, cc, _ := play("bonus-sala", domain.ModeSolo, true)
	more := func(v int64) int64 { return (v*6 + 2) / 5 }
	if dc <= 0 || dt != 30 || st2 != 36 || sc != more(dc) || sx != more(dx) || dx != dc || cc != dc {
		t.Fatalf("duo xp=%d moedas=%d trofeus=%d; solo xp=%d moedas=%d trofeus=%d; sala moedas=%d", dx, dc, dt, sx, sc, st2, cc)
	}
}

// Só vale rank com 3 carros humanos; dois humanos no mesmo carro contam um.
func TestRankNeedsThreeHumanCars(t *testing.T) {
	st := openStore(t)
	ctx := context.Background()
	roles := []domain.MatchRole{domain.RoleDriver, domain.RoleGunner}
	for n, c := range []struct {
		humans []int // humanos em cada um dos 3 primeiros carros
		ranked bool
		damage string // quem do carro 0 causou dano: "" todos, "nenhum", "gunner"
	}{
		{[]int{1, 1, 0}, false, ""},
		{[]int{2, 2, 0}, false, ""},
		{[]int{1, 1, 1}, true, ""},
		{[]int{2, 1, 1}, true, ""},
		{[]int{1, 1, 1}, true, "nenhum"}, // sem dano não ganha
		{[]int{2, 1, 1}, true, "gunner"}, // no duo o dano é do carro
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
					u := createUser(t, fmt.Sprintf("ranked-%d-%d-%d", n, car, i))
					users = append(users, u)
					p.UserID, p.Token = u.User.ID, fmt.Sprintf("t%d%d", car, i)
				}
				ps = append(ps, p)
				damage := 100
				if car == 0 && (c.damage == "nenhum" || c.damage == "gunner" && role != domain.RoleGunner) {
					damage = 0
				}
				seats = append(seats, map[string]any{"car_index": car, "role": role, "kills": 3 - car, "deaths": car,
					"distance_m": 100, "damage_dealt": damage, "damage_healed": 0, "orbs_collected": 1})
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
			if bal["coins"] <= 0 || !c.ranked && bal["trophies"] != 0 || c.ranked && i == 0 && bal["trophies"] != map[bool]int64{false: 30, true: 0}[c.damage == "nenhum"] {
				t.Fatalf("%v usuário %d: %v", c.humans, i, bal)
			}
		}
	}
}
