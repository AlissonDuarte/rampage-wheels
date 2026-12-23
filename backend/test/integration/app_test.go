// Package integration contém testes de integração dos endpoints principais,
// rodando contra um PostgreSQL real. Só executa quando TEST_DATABASE_URL está
// definida (ex.: via docker compose service "test").
package integration

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/config"
	"github.com/clashofcars/backend/internal/httpapi"
	"github.com/clashofcars/backend/internal/logging"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/store/pg"
)

var testApp *app

type app struct {
	server   *httptest.Server
	dsn      string
	cancelMM context.CancelFunc
}

func TestMain(m *testing.M) {
	dsn := os.Getenv("TEST_DATABASE_URL")
	if dsn == "" {
		fmt.Println("TEST_DATABASE_URL não definido; pulando testes de integração")
		os.Exit(0)
	}
	if err := prepareTestDatabase(dsn); err != nil {
		fmt.Printf("falha ao preparar banco de teste: %v\n", err)
		os.Exit(1)
	}
	a, err := buildApp(dsn)
	if err != nil {
		fmt.Printf("falha ao montar app: %v\n", err)
		os.Exit(1)
	}
	testApp = a
	code := m.Run()
	a.close()
	os.Exit(code)
}

// prepareTestDatabase troca o nome do banco para "postgres" (manutenção),
// e recria o banco de teste do zero.
func prepareTestDatabase(dsn string) error {
	admin, err := swapDBName(dsn, "postgres")
	if err != nil {
		return err
	}
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, admin)
	if err != nil {
		return err
	}
	defer conn.Close(ctx)
	if _, err := conn.Exec(ctx, `DROP DATABASE IF EXISTS rampage_test`); err != nil {
		return err
	}
	if _, err := conn.Exec(ctx, `CREATE DATABASE rampage_test`); err != nil {
		return err
	}
	return nil
}

func swapDBName(dsn, name string) (string, error) {
	u, err := url.Parse(dsn)
	if err != nil {
		return "", err
	}
	u.Path = "/" + name
	return u.String(), nil
}

func buildApp(dsn string) (*app, error) {
	ctx := context.Background()
	st, err := pg.New(ctx, dsn)
	if err != nil {
		return nil, err
	}
	if err := st.Migrate(ctx); err != nil {
		return nil, err
	}

	cfg := config.Config{
		HTTPAddr:            ":0",
		JWTSecret:           "integration-test-secret",
		JWTAccessTTL:        time.Hour,
		JWTRefreshTTL:       24 * time.Hour,
		CORSAllowedOrigins:  nil,
		RateLimitRPS:        1000,
		RateLimitBurst:      5000,
		MatchSize:           2,
		NeoShangaiMatchSize: 6,
		MatchTimeout:        30 * time.Second,
		FillWithBots:        false,
		AuthGuestEnabled:    true,
		MatchServerAddr:     "ws://match.test:9100",
		MatchServerToken:    "service-test-secret",
		LogLevel:            "error",
		ShutdownTimeout:     5 * time.Second,
	}

	log := logging.New("error")
	tokens := auth.NewTokenManager(cfg.JWTSecret, cfg.JWTAccessTTL, cfg.JWTRefreshTTL)
	authSvc := auth.NewService(st, tokens, auth.StubAppleVerifier{})
	engine := matchmaking.New(cfg.MatchSize, cfg.MatchTimeout, cfg.FillWithBots)
	authSvc.GuestEnabled = cfg.AuthGuestEnabled
	hub := httpapi.NewHub(authSvc, st, log)
	mmCtx, cancelMM := context.WithCancel(context.Background())
	mm := matchmaking.NewService(engine, st, hub, log, cfg.MatchServerAddr, 50*time.Millisecond, cfg.MatchTimeout, nil)
	mm.AddArena(matchmaking.New(cfg.NeoShangaiMatchSize, cfg.MatchTimeout, false).ForArena(arena.NeoShangai))
	mm.Start(mmCtx)

	srv := httpapi.NewServer(st, authSvc, mm, hub, cfg, log)
	ts := httptest.NewServer(srv.Router())
	return &app{server: ts, dsn: dsn, cancelMM: cancelMM}, nil
}

func (a *app) close() {
	a.cancelMM()
	a.server.Close()
}

// ---- helpers ----

func doJSON(t *testing.T, method, path, token string, body any, out any) int {
	t.Helper()
	var rdr io.Reader
	if body != nil {
		b, err := json.Marshal(body)
		if err != nil {
			t.Fatalf("marshal body: %v", err)
		}
		rdr = bytes.NewReader(b)
	}
	req, err := http.NewRequest(method, testApp.server.URL+path, rdr)
	if err != nil {
		t.Fatalf("new request: %v", err)
	}
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("%s %s: %v", method, path, err)
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(resp.Body)
	if resp.StatusCode >= 400 {
		t.Logf("%s %s -> %d: %s", method, path, resp.StatusCode, string(raw))
	}
	if out != nil && len(raw) > 0 {
		if err := json.Unmarshal(raw, out); err != nil {
			t.Fatalf("unmarshal %s %s (%d): %v\nbody=%s", method, path, resp.StatusCode, err, raw)
		}
	}
	return resp.StatusCode
}

type sessionResp struct {
	User    struct{ ID string } `json:"user"`
	Profile struct {
		Nickname string `json:"nickname"`
	} `json:"profile"`
	Tokens struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
	} `json:"tokens"`
	IsNew bool `json:"is_new"`
}

func createGuest(t *testing.T, deviceID string) sessionResp {
	t.Helper()
	var s sessionResp
	code := doJSON(t, http.MethodPost, "/v1/auth/guest", "", map[string]string{"device_id": deviceID}, &s)
	if code != http.StatusCreated && code != http.StatusOK {
		t.Fatalf("guest login status=%d", code)
	}
	return s
}

var userSeq atomic.Int64

// createUser cria (ou reentra em) uma conta registrada com usuário e senha: é o
// jogador "de verdade", o único que pode entrar em fila e salas. Cada chamada
// usa um IP próprio para não esbarrar no limite de cadastro por IP.
func createUser(t *testing.T, tag string) sessionResp {
	t.Helper()
	sum := sha256.Sum256([]byte(tag))
	body := map[string]string{"username": "t" + hex.EncodeToString(sum[:])[:14], "password": "senha-de-teste-123", "device_id": "dev-" + tag}
	ip := fmt.Sprintf("10.%d.%d.%d", (userSeq.Add(1)>>16)&255, (userSeq.Load()>>8)&255, userSeq.Load()&255)
	for _, path := range []string{"/v1/auth/register", "/v1/auth/login"} {
		raw, _ := json.Marshal(body)
		req, err := http.NewRequest(http.MethodPost, testApp.server.URL+path, bytes.NewReader(raw))
		if err != nil {
			t.Fatal(err)
		}
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("X-Forwarded-For", ip)
		resp, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		out, _ := io.ReadAll(resp.Body)
		resp.Body.Close()
		if resp.StatusCode == http.StatusConflict {
			continue // já existe: entra com a senha
		}
		if resp.StatusCode != http.StatusCreated && resp.StatusCode != http.StatusOK {
			t.Fatalf("%s status=%d body=%s", path, resp.StatusCode, out)
		}
		var s sessionResp
		if err := json.Unmarshal(out, &s); err != nil {
			t.Fatal(err)
		}
		return s
	}
	t.Fatalf("não foi possível criar a conta %s", tag)
	return sessionResp{}
}

// ---- testes ----

func TestHealthz(t *testing.T) {
	code := doJSON(t, http.MethodGet, "/healthz", "", nil, nil)
	if code != http.StatusOK {
		t.Fatalf("healthz status=%d", code)
	}
	code = doJSON(t, http.MethodGet, "/readyz", "", nil, nil)
	if code != http.StatusOK {
		t.Fatalf("readyz status=%d", code)
	}
}

func TestGuestAuthAndProfile(t *testing.T) {
	s := createGuest(t, "device-profile-1")
	if s.Tokens.AccessToken == "" || s.Tokens.RefreshToken == "" {
		t.Fatalf("tokens ausentes")
	}
	if s.Profile.Nickname == "" {
		t.Fatalf("nickname ausente")
	}
	// GET profile
	code := doJSON(t, http.MethodGet, "/v1/profile", s.Tokens.AccessToken, nil, &s.Profile)
	if code != http.StatusOK {
		t.Fatalf("get profile status=%d", code)
	}
	// PATCH profile
	var p struct {
		Nickname string `json:"nickname"`
	}
	code = doJSON(t, http.MethodPatch, "/v1/profile", s.Tokens.AccessToken, map[string]string{"nickname": "Corredor7"}, &p)
	if code != http.StatusOK || p.Nickname != "Corredor7" {
		t.Fatalf("patch profile code=%d nick=%q", code, p.Nickname)
	}
	// refresh
	var pair struct {
		AccessToken  string `json:"access_token"`
		RefreshToken string `json:"refresh_token"`
	}
	code = doJSON(t, http.MethodPost, "/v1/auth/refresh", "", map[string]string{"refresh_token": s.Tokens.RefreshToken}, &pair)
	if code != http.StatusOK || pair.AccessToken == "" {
		t.Fatalf("refresh code=%d", code)
	}
}

func TestFriendsFlow(t *testing.T) {
	a := createUser(t, "device-friend-a")
	b := createUser(t, "device-friend-b")
	// pedido de A para B
	code := doJSON(t, http.MethodPost, "/v1/friends/requests", a.Tokens.AccessToken,
		map[string]string{"user_id": b.User.ID}, nil)
	if code != http.StatusCreated {
		t.Fatalf("send request code=%d", code)
	}
	// B lista pedidos
	var reqs struct {
		Requests []struct {
			ID       string `json:"id"`
			SenderID string `json:"sender_id"`
		} `json:"requests"`
	}
	code = doJSON(t, http.MethodGet, "/v1/friends/requests", b.Tokens.AccessToken, nil, &reqs)
	if code != http.StatusOK || len(reqs.Requests) != 1 {
		t.Fatalf("list requests code=%d len=%d", code, len(reqs.Requests))
	}
	// B aceita
	code = doJSON(t, http.MethodPost, "/v1/friends/requests/"+reqs.Requests[0].ID+"/accept", b.Tokens.AccessToken, nil, nil)
	if code != http.StatusOK {
		t.Fatalf("accept code=%d", code)
	}
	// A lista amigos
	var friends struct {
		Friends []struct {
			UserID string `json:"user_id"`
		} `json:"friends"`
	}
	code = doJSON(t, http.MethodGet, "/v1/friends", a.Tokens.AccessToken, nil, &friends)
	if code != http.StatusOK || len(friends.Friends) != 1 {
		t.Fatalf("list friends code=%d len=%d", code, len(friends.Friends))
	}
}

func TestGarageAndWallet(t *testing.T) {
	s := createUser(t, "device-garage-1")
	var garage struct {
		Garage []struct {
			CarID    string `json:"car_id"`
			Unlocked bool   `json:"unlocked"`
			Equipped bool   `json:"equipped"`
		} `json:"garage"`
	}
	code := doJSON(t, http.MethodGet, "/v1/garage", s.Tokens.AccessToken, nil, &garage)
	if code != http.StatusOK || len(garage.Garage) != 4 {
		t.Fatalf("garage code=%d len=%d", code, len(garage.Garage))
	}
	// equipar tank
	code = doJSON(t, http.MethodPost, "/v1/garage/equip", s.Tokens.AccessToken, map[string]string{"car_id": "tank"}, nil)
	if code != http.StatusOK {
		t.Fatalf("equip code=%d", code)
	}
	var wallet struct {
		Wallets []struct {
			Currency string `json:"currency"`
			Balance  int64  `json:"balance"`
		} `json:"wallets"`
	}
	code = doJSON(t, http.MethodGet, "/v1/wallet", s.Tokens.AccessToken, nil, &wallet)
	if code != http.StatusOK || len(wallet.Wallets) != 3 {
		t.Fatalf("wallet code=%d len=%d", code, len(wallet.Wallets))
	}
}

func TestDuoMatchmakingPartyNotSeparatedAndSolosPaired(t *testing.T) {
	// 2 convidados formam uma party (duo fechado) -> 1 carro.
	leader := createUser(t, "device-duo-leader")
	member := createUser(t, "device-duo-member")
	var party struct {
		ID   string `json:"id"`
		Code string `json:"code"`
	}
	code := doJSON(t, http.MethodPost, "/v1/party", leader.Tokens.AccessToken, nil, &party)
	if code != http.StatusCreated {
		t.Fatalf("create party code=%d", code)
	}
	code = doJSON(t, http.MethodPost, "/v1/party/join", member.Tokens.AccessToken, map[string]string{"code": party.Code}, nil)
	if code != http.StatusOK {
		t.Fatalf("join party code=%d", code)
	}
	// 2 solitários de duo (duo aleatório) -> serão pareados em 1 carro.
	solo1 := createUser(t, "device-duo-solo1")
	solo2 := createUser(t, "device-duo-solo2")

	// Líder entra no duo fechado.
	code = doJSON(t, http.MethodPost, "/v1/matchmaking/join", leader.Tokens.AccessToken,
		map[string]any{"mode": "duo", "party_id": party.ID}, nil)
	if code != http.StatusCreated {
		t.Fatalf("join duo fechado code=%d", code)
	}
	// Solitários entram no duo aleatório.
	doJSON(t, http.MethodPost, "/v1/matchmaking/join", solo1.Tokens.AccessToken, map[string]any{"mode": "duo"}, nil)
	doJSON(t, http.MethodPost, "/v1/matchmaking/join", solo2.Tokens.AccessToken, map[string]any{"mode": "duo"}, nil)

	match := waitMatched(t, leader.Tokens.AccessToken)
	if len(match.Participants) < 4 {
		t.Fatalf("esperava >=4 participantes (2 carros duo), obteve %d", len(match.Participants))
	}
	carOf := map[string]int{}
	for _, p := range match.Participants {
		carOf[p.UserID] = p.CarIndex
	}
	if carOf[leader.User.ID] != carOf[member.User.ID] {
		t.Fatalf("party separada: leader car=%d member car=%d", carOf[leader.User.ID], carOf[member.User.ID])
	}
	if carOf[solo1.User.ID] != carOf[solo2.User.ID] {
		t.Fatalf("solitários não pareados: solo1 car=%d solo2 car=%d", carOf[solo1.User.ID], carOf[solo2.User.ID])
	}
}

func TestSoloMatchmaking(t *testing.T) {
	var players []sessionResp
	for i := 0; i < 2; i++ { // MATCH_SIZE=2 no app de teste
		players = append(players, createUser(t, fmt.Sprintf("device-solo-%d", i)))
	}
	for _, p := range players {
		doJSON(t, http.MethodPost, "/v1/matchmaking/join", p.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil)
	}
	m := waitMatched(t, players[0].Tokens.AccessToken)
	if len(m.Participants) != 2 {
		t.Fatalf("esperava 2 participantes solo, obteve %d", len(m.Participants))
	}
}

func waitMatched(t *testing.T, token string) struct {
	ID           string `json:"id"`
	Participants []struct {
		UserID   string `json:"user_id"`
		CarIndex int    `json:"car_index"`
		Role     string `json:"role"`
		IsBot    bool   `json:"is_bot"`
	} `json:"participants"`
	ServerAddr  string `json:"server_addr"`
	ServerToken string `json:"server_token"`
} {
	t.Helper()
	var match struct {
		ID           string `json:"id"`
		Participants []struct {
			UserID   string `json:"user_id"`
			CarIndex int    `json:"car_index"`
			Role     string `json:"role"`
			IsBot    bool   `json:"is_bot"`
		} `json:"participants"`
		ServerAddr  string `json:"server_addr"`
		ServerToken string `json:"server_token"`
	}
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		var st struct {
			Status string          `json:"status"`
			Match  json.RawMessage `json:"match"`
		}
		doJSON(t, http.MethodGet, "/v1/matchmaking/status", token, nil, &st)
		if st.Status == "matched" && len(st.Match) > 0 {
			if err := json.Unmarshal(st.Match, &match); err != nil {
				t.Fatalf("unmarshal match: %v", err)
			}
			if match.ServerToken == "" || strings.TrimSpace(match.ServerAddr) == "" {
				t.Fatalf("handoff stub ausente")
			}
			return match
		}
		time.Sleep(100 * time.Millisecond)
	}
	t.Fatalf("matchmaking não completou no prazo")
	return match
}
