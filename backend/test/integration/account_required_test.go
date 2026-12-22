package integration

import (
	"context"
	"net/http"
	"strings"
	"testing"

	"github.com/gorilla/websocket"
	"github.com/jackc/pgx/v5"
)

// Regra do dono: só quem tem conta joga online. Token de convidado é recusado
// em fila, salas, grupo e nos WebSockets, com o código estável conta_necessaria.
func TestGuestTokenRefusedOnlineEverywhere(t *testing.T) {
	g := createGuest(t, "dev-convidado-online")
	tok := g.Tokens.AccessToken
	type call struct {
		method, path string
		body         any
	}
	for _, c := range []call{
		{"POST", "/v1/matchmaking/join", map[string]any{"mode": "solo"}},
		{"POST", "/v1/matchmaking/cancel", nil},
		{"GET", "/v1/matchmaking/status", nil},
		{"POST", "/v1/rooms", map[string]any{"mode": "solo"}},
		{"POST", "/v1/rooms/join", map[string]any{"code": "ABCDEF"}},
		{"GET", "/v1/rooms/current", nil},
		{"GET", "/v1/rooms/ABCDEF", nil},
		{"POST", "/v1/rooms/ABCDEF/leave", nil},
		{"POST", "/v1/rooms/ABCDEF/start", nil},
		{"POST", "/v1/party", map[string]any{}},
		{"POST", "/v1/party/join", map[string]any{"code": "X"}},
	} {
		var out struct {
			Error string `json:"error"`
			Code  string `json:"code"`
		}
		code, _ := rcall(t, c.method, c.path, tok, c.body, &out)
		if code != http.StatusForbidden {
			t.Errorf("%s %s com convidado: %d (esperado 403)", c.method, c.path, code)
		}
	}
	// conferir a mensagem e o código estável uma vez
	var out struct{ Error, Code string }
	if code := doJSON(t, "POST", "/v1/rooms", tok, map[string]any{"mode": "solo"}, &out); code != 403 || out.Code != "conta_necessaria" || !strings.Contains(out.Error, "conta") {
		t.Fatalf("resposta: %d %+v", code, out)
	}
	// a conta registrada continua entrando
	u := createUser(t, "dev-conta-online")
	if code := doJSON(t, "POST", "/v1/rooms", u.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil); code != 201 {
		t.Fatalf("conta registrada recusada: %d", code)
	}
	// dados que não são jogo online seguem abertos ao convidado (perfil, carteira)
	if code := doJSON(t, "GET", "/v1/wallet", tok, nil, nil); code != 200 {
		t.Fatalf("carteira do convidado: %d", code)
	}
}

func TestGuestTokenRefusedOnWebSockets(t *testing.T) {
	g := createGuest(t, "dev-convidado-ws")
	base := "ws" + strings.TrimPrefix(testApp.server.URL, "http")
	for _, path := range []string{"/v1/ws?token=", "/v1/match/ws?match_id=00000000-0000-0000-0000-000000000000&token="} {
		_, resp, err := websocket.DefaultDialer.Dial(base+path+g.Tokens.AccessToken, nil)
		if err == nil {
			t.Fatalf("%s: conexão de convidado aceita", path)
		}
		if resp == nil || resp.StatusCode != http.StatusForbidden {
			t.Fatalf("%s: resposta %+v err=%v", path, resp, err)
		}
	}
}

// Defesa extra no encerramento: participante sem conta (convidado) não recebe
// moedas, XP, estatísticas nem missão, mesmo que esteja numa partida antiga.
func TestFinishGivesNothingToGuestParticipant(t *testing.T) {
	a := createUser(t, "fin-conta-a")
	b := createUser(t, "fin-conta-b")
	for _, p := range []sessionResp{a, b} {
		if code := doJSON(t, "POST", "/v1/matchmaking/join", p.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil); code != 201 {
			t.Fatalf("join %d", code)
		}
	}
	m := waitMatched(t, a.Tokens.AccessToken)
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	// b vira "convidado" no banco (partida antiga de antes da regra)
	if _, err = conn.Exec(ctx, `UPDATE users SET provider='guest' WHERE id=$1`, b.User.ID); err != nil {
		t.Fatal(err)
	}
	var seats []map[string]any
	for _, p := range m.Participants {
		seats = append(seats, map[string]any{"car_index": p.CarIndex, "role": p.Role, "kills": 3, "deaths": 1, "distance_m": 200, "damage_dealt": 500, "damage_healed": 10, "orbs_collected": 2})
	}
	if code := doJSON(t, "POST", "/v1/service/matches/"+m.ID+"/finish", "service-test-secret", map[string]any{"participants": seats}, nil); code != 200 {
		t.Fatalf("finish %d", code)
	}
	count := func(user string) (ledger, matches int) {
		if e := conn.QueryRow(ctx, `SELECT count(*) FROM currency_transactions WHERE user_id=$1 AND ref_id=$2`, user, m.ID).Scan(&ledger); e != nil {
			t.Fatal(e)
		}
		if e := conn.QueryRow(ctx, `SELECT matches FROM player_stats WHERE user_id=$1`, user).Scan(&matches); e != nil {
			t.Fatal(e)
		}
		return
	}
	if l, n := count(a.User.ID); l == 0 || n != 1 {
		t.Fatalf("conta registrada sem recompensa: ledger=%d matches=%d", l, n)
	}
	if l, n := count(b.User.ID); l != 0 || n != 0 {
		t.Fatalf("convidado recebeu recompensa: ledger=%d matches=%d", l, n)
	}
}

// Só partida criada pela fila ou por sala tem encerramento: id de partida local ou
// desconhecido não existe no servidor e nada é creditado.
func TestFinishOnlyForOnlineCreatedMatches(t *testing.T) {
	u := createUser(t, "fin-so-online")
	body := map[string]any{"participants": []map[string]any{{"car_index": 0, "role": "driver", "kills": 9, "deaths": 0, "distance_m": 100, "damage_dealt": 100, "damage_healed": 0, "orbs_collected": 1}}}
	for _, id := range []string{"local-1", "0", "partida_local", "00000000-0000-0000-0000-000000000000", "abc def"} {
		if code, _ := finish(t, id, body); code != http.StatusNotFound {
			t.Errorf("finish de %q: %d (esperado 404)", id, code)
		}
	}
	// o cliente também não encerra nada com o token de jogador
	if code := doJSON(t, "POST", "/v1/service/matches/00000000-0000-0000-0000-000000000000/finish", u.Tokens.AccessToken, body, nil); code != http.StatusUnauthorized {
		t.Errorf("token de jogador no finish: %d", code)
	}
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	var n int
	if err = conn.QueryRow(ctx, `SELECT count(*) FROM currency_transactions WHERE user_id=$1`, u.User.ID).Scan(&n); err != nil || n != 0 {
		t.Fatalf("lançamentos indevidos: %d %v", n, err)
	}
}
