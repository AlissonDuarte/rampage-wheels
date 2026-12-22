package integration

import (
	"context"
	"fmt"
	"github.com/jackc/pgx/v5"
	"net/http"
	"testing"
)

func TestFinishMatchAndIdempotency(t *testing.T) {
	a := createGuest(t, "finish-device-a")
	b := createGuest(t, "finish-device-b")
	for _, p := range []sessionResp{a, b} {
		if code := doJSON(t, http.MethodPost, "/v1/matchmaking/join", p.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil); code != 201 {
			t.Fatalf("join %d", code)
		}
	}
	m := waitMatched(t, a.Tokens.AccessToken)
	var seats []map[string]any
	for i, p := range m.Participants {
		seats = append(seats, map[string]any{"car_index": p.CarIndex, "role": p.Role, "kills": 10 - i, "deaths": 1, "distance_m": 200, "damage_dealt": 500, "damage_healed": 10, "orbs_collected": 2})
	}
	path := "/v1/service/matches/" + m.ID + "/finish"
	body := map[string]any{"participants": seats}
	if code := doJSON(t, "POST", path, a.Tokens.AccessToken, body, nil); code != 401 {
		t.Fatalf("client token accepted: %d", code)
	}
	if code := doJSON(t, "POST", path, "service-test-secret", map[string]any{"participants": seats[:1]}, nil); code != 400 {
		t.Fatalf("incomplete result accepted: %d", code)
	}
	var res struct {
		Already bool `json:"already_finished"`
	}
	if code := doJSON(t, "POST", path, "service-test-secret", body, &res); code != 200 || res.Already {
		t.Fatalf("first: %d %+v", code, res)
	}
	if code := doJSON(t, "POST", path, "service-test-secret", body, &res); code != 200 || !res.Already {
		t.Fatalf("retry: %d %+v", code, res)
	}
	ctx := context.Background()
	conn, e := pgx.Connect(ctx, testApp.dsn)
	if e != nil {
		t.Fatal(e)
	}
	defer conn.Close(ctx)
	var n, matchCount int
	var xp, coins int64
	if e = conn.QueryRow(ctx, `SELECT count(*) FROM currency_transactions WHERE ref_id=$1`, m.ID).Scan(&n); e != nil {
		t.Fatal(e)
	}
	if n != 2 { // 2 carros humanos: só moedas, sem troféus
		t.Fatal(fmt.Sprintf("ledger rows: %d", n))
	}
	if e = conn.QueryRow(ctx, `SELECT s.matches,p.xp,w.balance FROM player_stats s JOIN profiles p ON p.user_id=s.user_id JOIN wallets w ON w.user_id=s.user_id AND w.currency='coins' WHERE s.user_id=$1`, a.User.ID).Scan(&matchCount, &xp, &coins); e != nil {
		t.Fatal(e)
	}
	if matchCount != 1 || xp <= 0 || coins != xp {
		t.Fatalf("stats=%d xp=%d coins=%d", matchCount, xp, coins)
	}
}
