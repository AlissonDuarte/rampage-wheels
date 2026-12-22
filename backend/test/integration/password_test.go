package integration

import (
	"context"
	"sync"
	"testing"

	"github.com/clashofcars/backend/internal/auth"
)

func TestPasswordRegisterAndLogin(t *testing.T) {
	// cada chamada usa um IP diferente para não esbarrar no limite do login
	st := openStore(t)
	svc := auth.NewService(st, auth.NewTokenManager("integration-test-secret", 60e9, 3600e9), nil)
	body := map[string]string{"username": "Piloto_Teste", "password": "senha-forte-1", "device_id": "pw-dev"}
	var s sessionResp
	if code := doJSON(t, "POST", "/v1/auth/register", "", body, &s); code != 201 || s.Profile.Nickname != "Piloto_Teste" {
		t.Fatalf("register %d %+v", code, s.Profile)
	}
	var wallet struct{ Wallets []struct{} }
	if code := doJSON(t, "GET", "/v1/wallet", s.Tokens.AccessToken, nil, &wallet); code != 200 || len(wallet.Wallets) != 3 {
		t.Fatalf("carteiras %d %d", code, len(wallet.Wallets))
	}
	body["username"] = "piloto_teste"
	if code := doJSON(t, "POST", "/v1/auth/register", "", body, nil); code != 409 {
		t.Fatalf("duplicado %d", code)
	}
	var l sessionResp
	if code := doJSON(t, "POST", "/v1/auth/login", "", body, &l); code != 200 || l.User.ID != s.User.ID {
		t.Fatalf("login %d", code)
	}
	for _, bad := range []map[string]string{
		{"username": "piloto_teste", "password": "senha-errada", "device_id": "d"},
		{"username": "ninguem", "password": "senha-forte-1", "device_id": "d"},
	} {
		if code := doJSON(t, "POST", "/v1/auth/login", "", bad, nil); code != 401 {
			t.Fatalf("credencial errada %d", code)
		}
	}
	for _, bad := range []map[string]string{
		{"username": "a b", "password": "senha-forte-1", "device_id": "d"},
		{"username": "valido", "password": "curta", "device_id": "d"},
	} {
		if code := doJSON(t, "POST", "/v1/auth/register", "", bad, nil); code != 400 {
			t.Fatalf("formato %d", code)
		}
	}
	// convidado desativado: refresh antigo de convidado não vale mais
	g := createGuest(t, "pw-old-guest")
	if _, err := svc.Refresh(context.Background(), g.Tokens.RefreshToken); err == nil {
		t.Fatal("refresh de convidado aceito")
	}

	// cadastro simultâneo do mesmo nome: só um passa
	var wg sync.WaitGroup
	codes := make(chan error, 8)
	for range 8 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, err := svc.Register(context.Background(), "corrida", "senha-forte-1", "d")
			codes <- err
		}()
	}
	wg.Wait()
	close(codes)
	ok := 0
	for err := range codes {
		if err == nil {
			ok++
		}
	}
	if ok != 1 {
		t.Fatalf("cadastros: %d", ok)
	}
	// o limite do login bloqueia insistência
	last := 0
	for range 12 {
		last = doJSON(t, "POST", "/v1/auth/login", "", body, nil)
	}
	if last != 429 {
		t.Fatalf("sem limite: %d", last)
	}
}
