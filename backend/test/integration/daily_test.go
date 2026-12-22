package integration

import (
	"context"
	"errors"
	"net/http"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/clashofcars/backend/internal/daily"
	"github.com/clashofcars/backend/internal/store"
)

type dailyResp struct {
	Date     string    `json:"date"`
	ResetsAt time.Time `json:"resets_at"`
	Login    struct {
		Day     int  `json:"day"`
		Claimed bool `json:"claimed"`
		Rewards []struct {
			Day      int    `json:"day"`
			Currency string `json:"currency"`
			Amount   int64  `json:"amount"`
		} `json:"rewards"`
	} `json:"login"`
	Missions []struct {
		ID       string `json:"id"`
		Progress int64  `json:"progress"`
		Target   int64  `json:"target"`
		Claimed  bool   `json:"claimed"`
	} `json:"missions"`
}

type claimResp struct {
	Currency string `json:"currency"`
	Amount   int64  `json:"amount"`
	Wallets  []struct {
		Currency string `json:"currency"`
		Balance  int64  `json:"balance"`
	} `json:"wallets"`
}

func getDaily(t *testing.T, token string) dailyResp {
	t.Helper()
	var d dailyResp
	if code := doJSON(t, "GET", "/v1/daily", token, nil, &d); code != 200 {
		t.Fatalf("daily %d", code)
	}
	return d
}

// parallelClaims chama a rota 8 vezes ao mesmo tempo e exige um único 200.
func parallelClaims(t *testing.T, token, path string) {
	t.Helper()
	var wg sync.WaitGroup
	codes := make(chan int, 8)
	for range 8 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			codes <- doJSON(t, "POST", path, token, nil, nil)
		}()
	}
	wg.Wait()
	close(codes)
	count := map[int]int{}
	for c := range codes {
		count[c]++
	}
	if count[200] != 1 || count[409] != 7 {
		t.Fatalf("%s: %v", path, count)
	}
}

func ledger(t *testing.T, userID, reason string) (n int) {
	t.Helper()
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	if err := conn.QueryRow(ctx, `SELECT count(*) FROM currency_transactions WHERE user_id=$1 AND reason=$2`, userID, reason).Scan(&n); err != nil {
		t.Fatal(err)
	}
	return n
}

func TestDailyLoginClaim(t *testing.T) {
	u := createGuest(t, "daily-login-device")
	tok := u.Tokens.AccessToken
	d := getDaily(t, tok)
	if d.Login.Day != 1 || d.Login.Claimed || len(d.Login.Rewards) != 7 || d.Login.Rewards[6].Currency != "gems" || len(d.Missions) != 3 || d.ResetsAt.IsZero() {
		t.Fatalf("estado inicial: %+v", d)
	}
	parallelClaims(t, tok, "/v1/daily/login/claim")
	if n := ledger(t, u.User.ID, "daily_login"); n != 1 {
		t.Fatalf("ledger %d", n)
	}
	if d = getDaily(t, tok); !d.Login.Claimed || d.Login.Day != 1 {
		t.Fatalf("depois: %+v", d.Login)
	}
	if code := doJSON(t, "GET", "/v1/daily", "", nil, nil); code != http.StatusUnauthorized {
		t.Fatalf("sem token %d", code)
	}
}

func TestDailyLoginStreak(t *testing.T) {
	st := openStore(t)
	u := createGuest(t, "daily-streak-device")
	ctx := context.Background()
	start := time.Date(2026, 3, 1, 12, 0, 0, 0, time.UTC)
	for i := range 8 {
		c, err := st.ClaimDailyLogin(ctx, u.User.ID, start.AddDate(0, 0, i))
		if err != nil {
			t.Fatal(err)
		}
		if want := daily.LoginRewards[i%7]; c.Amount != want.Amount || c.Currency != want.Currency {
			t.Fatalf("dia %d: %+v", i+1, c)
		}
	}
	// faltou um dia: volta a 1
	c, err := st.ClaimDailyLogin(ctx, u.User.ID, start.AddDate(0, 0, 9))
	if err != nil || c.Amount != 50 {
		t.Fatalf("apos falta: %+v %v", c, err)
	}
	got := map[string]int64{}
	for _, w := range c.Wallets {
		got[string(w.Currency)] = w.Balance
	}
	// 825 da semana + 50 do dia 8 + 50 após a falta
	if got["coins"] != 925 || got["gems"] != 5 {
		t.Fatalf("saldos: %v", got)
	}
	if _, err := st.ClaimDailyLogin(ctx, u.User.ID, start.AddDate(0, 0, 9)); !errors.Is(err, store.ErrAlreadyClaimed) {
		t.Fatalf("repetido: %v", err)
	}
}

func TestDailyMissionsFromFinish(t *testing.T) {
	st := openStore(t)
	u := createGuest(t, "daily-mission-device")
	tok := u.Tokens.AccessToken

	if code := doJSON(t, "POST", "/v1/daily/missions/nada/claim", tok, nil, nil); code != 404 {
		t.Fatalf("desconhecida %d", code)
	}
	if code := doJSON(t, "POST", "/v1/daily/missions/play/claim", tok, nil, nil); code != 409 {
		t.Fatalf("incompleta %d", code)
	}
	progress := func() map[string]int64 {
		m := map[string]int64{}
		for _, x := range getDaily(t, tok).Missions {
			m[x.ID] = x.Progress
		}
		return m
	}
	// botResult(7): o humano faz 7 abates na partida.
	first := botMatch(t, st, u.User.ID)
	result := botResult(7)
	for i := range 3 {
		if code, _ := finish(t, first, result); code != 200 {
			t.Fatalf("finish %d: %d", i, code)
		}
	}
	if p := progress(); p["play"] != 1 || p["kills"] != 5 {
		t.Fatalf("finish repetido contou em dobro ou não contou: %v", p)
	}
	if code := doJSON(t, "POST", "/v1/daily/missions/play/claim", tok, nil, nil); code != 409 {
		t.Fatalf("play com 1 de 2: %d", code)
	}
	if code, _ := finish(t, botMatch(t, st, u.User.ID), botResult(0)); code != 200 {
		t.Fatalf("segundo finish %d", code)
	}
	if p := progress(); p["play"] != 2 {
		t.Fatalf("play: %v", p)
	}
	parallelClaims(t, tok, "/v1/daily/missions/play/claim")
	parallelClaims(t, tok, "/v1/daily/missions/kills/claim")
	if n := ledger(t, u.User.ID, "daily_mission:play"); n != 1 {
		t.Fatalf("ledger %d", n)
	}
	var c claimResp
	if code := doJSON(t, "POST", "/v1/daily/login/claim", tok, nil, &c); code != 200 || c.Amount != 50 || len(c.Wallets) != 3 {
		t.Fatalf("formato do resgate: %d %+v", code, c)
	}
	// no dia seguinte o progresso começa do zero
	s, err := st.GetDaily(context.Background(), u.User.ID, time.Now().Add(24*time.Hour))
	if err != nil || len(s.Missions) != 0 {
		t.Fatalf("amanhã: %+v %v", s, err)
	}
}
