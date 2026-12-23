package integration

import (
	"context"
	"testing"

	"github.com/jackc/pgx/v5"

	"github.com/clashofcars/backend/internal/rank"
)

func TestRankOnFinish(t *testing.T) {
	st := openStore(t)
	u := createUser(t, "rank-device")
	tok := u.Tokens.AccessToken
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)

	get := func() rank.Status {
		var s rank.Status
		if code := doJSON(t, "GET", "/v1/rank", tok, nil, &s); code != 200 {
			t.Fatalf("rank %d", code)
		}
		return s
	}
	set := func(n int64) {
		if _, err := conn.Exec(ctx, `UPDATE wallets SET balance=$2 WHERE user_id=$1 AND currency='trophies'`, u.User.ID, n); err != nil {
			t.Fatal(err)
		}
	}
	// play encerra uma partida com o humano fazendo kills abates e devolve o
	// valor lançado no ledger.
	play := func(win bool, repeats int) (delta int64) {
		id := botMatch(t, st, u.User.ID, createUser(t, "rank-b").User.ID, createUser(t, "rank-c").User.ID)
		res := botResult(7)
		if !win {
			// o humano (carro 0) fica com o pior saldo: 5º lugar
			res = botResult(0)
			res["participants"].([]map[string]any)[0]["deaths"] = 9
		}
		for range repeats {
			if code, _ := finish(t, id, res); code != 200 {
				t.Fatalf("finish %d", code)
			}
		}
		var rows int
		if err := conn.QueryRow(ctx, `SELECT count(*),sum(amount) FROM currency_transactions WHERE user_id=$1 AND ref_id=$2 AND currency='trophies'`, u.User.ID, id).Scan(&rows, &delta); err != nil || rows != 1 {
			t.Fatal(rows, err)
		}
		return delta
	}

	if s := get(); s.Trophies != 0 || s.Tier != "sucata" || s.Division != 1 || len(s.Tiers) != 8 {
		t.Fatalf("inicial %+v", s)
	}
	// subida: 1º lugar, reenviado 3 vezes, conta uma
	if d := play(true, 3); d != 36 || get().Trophies != 36 { // 30 + 20% do solo
		t.Fatalf("subida %d %d", d, get().Trophies)
	}
	// piso: em Sucata a última colocação não tira nada
	if d := play(false, 1); d != 0 || get().Trophies != 36 {
		t.Fatalf("piso %d %d", d, get().Trophies)
	}
	// queda: acima de 300 o ledger guarda a perda real
	set(750)
	if d := play(false, 1); d != -20 || get().Trophies != 750+d {
		t.Fatalf("queda %d %d", d, get().Trophies)
	}
	if code := doJSON(t, "GET", "/v1/rank", "", nil, nil); code != 401 {
		t.Fatalf("sem token %d", code)
	}
}
