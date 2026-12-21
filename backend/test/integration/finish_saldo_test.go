package integration

import (
	"context"
	"net/http"
	"testing"

	"github.com/jackc/pgx/v5"
)

// Colocacao pelo saldo (+2 abate, -1 morte), nao pelos abates: B tem mais
// abates (6 x 5) mas mais mortes (5 x 0), entao saldo 7 < 10 de A e fica em 2.
func TestFinishRankingFollowsSaldo(t *testing.T) {
	a := createGuest(t, "saldo-device-a")
	b := createGuest(t, "saldo-device-b")
	for _, p := range []sessionResp{a, b} {
		if code := doJSON(t, http.MethodPost, "/v1/matchmaking/join", p.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil); code != 201 {
			t.Fatalf("join %d", code)
		}
	}
	m := waitMatched(t, a.Tokens.AccessToken)
	var seats []map[string]any
	for _, p := range m.Participants {
		kills, deaths := int64(0), int64(0)
		switch p.UserID {
		case a.User.ID:
			kills, deaths = 5, 0
		case b.User.ID:
			kills, deaths = 6, 5
		}
		seats = append(seats, map[string]any{"car_index": p.CarIndex, "role": p.Role, "kills": kills, "deaths": deaths,
			"distance_m": 100, "damage_dealt": 50, "damage_healed": 0, "orbs_collected": 0})
	}
	if code := doJSON(t, "POST", "/v1/service/matches/"+m.ID+"/finish", "service-test-secret", map[string]any{"participants": seats}, nil); code != 200 {
		t.Fatalf("finish: %d", code)
	}
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	place := func(userID string) int {
		var p int
		if err := conn.QueryRow(ctx, `SELECT placement FROM match_participants WHERE match_id=$1 AND user_id=$2`, m.ID, userID).Scan(&p); err != nil {
			t.Fatal(err)
		}
		return p
	}
	if pa, pb := place(a.User.ID), place(b.User.ID); pa != 1 || pb != 2 {
		t.Fatalf("colocacao deveria seguir o saldo (A=1, B=2): A=%d B=%d", pa, pb)
	}
}
