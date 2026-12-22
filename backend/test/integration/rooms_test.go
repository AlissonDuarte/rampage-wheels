package integration

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"hash/fnv"
	"io"
	"net/http"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
)

// Os testes de sala rodam no mesmo servidor de teste (MatchSize=2: no máximo 2
// carros). Cada jogador usa um IP próprio (X-Forwarded-For) para o limite de
// "entrar com código" por IP não juntar testes diferentes.

type roomResp struct {
	Code          string `json:"code"`
	HostID        string `json:"host_id"`
	Mode          string `json:"mode"`
	Arena         string `json:"arena"`
	FillBots      bool   `json:"fill_bots"`
	BotDifficulty string `json:"bot_difficulty"`
	MinCars       int    `json:"min_cars"`
	MaxCars       int    `json:"max_cars"`
	State         string `json:"state"`
	Players       []struct {
		ID   string `json:"id"`
		Name string `json:"name"`
		Car  int    `json:"car"`
		Role string `json:"role"`
	} `json:"players"`
	Match *matchResp `json:"match"`
}

type matchResp struct {
	ID            string `json:"id"`
	Mode          string `json:"mode"`
	Status        string `json:"status"`
	Arena         string `json:"arena"`
	BotDifficulty string `json:"bot_difficulty"`
	ServerAddr    string `json:"server_addr"`
	ServerToken   string `json:"server_token"`
	Participants  []struct {
		UserID   string `json:"user_id"`
		CarIndex int    `json:"car_index"`
		Role     string `json:"role"`
		IsBot    bool   `json:"is_bot"`
	} `json:"participants"`
}

type apiError struct {
	Error string `json:"error"`
}

// rcall chama a API como o jogador de token tok, com IP próprio. body pode ser
// um valor (vira JSON) ou string (vai como está).
func rcall(t *testing.T, method, path, tok string, body any, out any) (int, apiError) {
	t.Helper()
	var rdr io.Reader
	switch b := body.(type) {
	case nil:
	case string:
		rdr = strings.NewReader(b)
	default:
		raw, err := json.Marshal(b)
		if err != nil {
			t.Fatal(err)
		}
		rdr = bytes.NewReader(raw)
	}
	req, _ := http.NewRequest(method, testApp.server.URL+path, rdr)
	req.Header.Set("Content-Type", "application/json")
	if tok != "" {
		req.Header.Set("Authorization", "Bearer "+tok)
		h := fnv.New32a()
		h.Write([]byte(tok))
		sum := h.Sum32()
		req.Header.Set("X-Forwarded-For", fmt.Sprintf("10.%d.%d.%d", sum>>16&255, sum>>8&255, sum&255))
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(resp.Body)
	var e apiError
	if resp.StatusCode >= 400 {
		_ = json.Unmarshal(raw, &e)
		t.Logf("%s %s -> %d %s", method, path, resp.StatusCode, strings.TrimSpace(string(raw)))
	} else if out != nil {
		if err := json.Unmarshal(raw, out); err != nil {
			t.Fatalf("%s %s: %v\n%s", method, path, err, raw)
		}
	}
	return resp.StatusCode, e
}

var roomUsers int

func newUser(t *testing.T) sessionResp {
	t.Helper()
	roomUsers++
	return createGuest(t, fmt.Sprintf("room-user-%d-%d", time.Now().UnixNano(), roomUsers))
}

func newRoom(t *testing.T, host sessionResp, body map[string]any) roomResp {
	t.Helper()
	var out struct {
		Code string   `json:"code"`
		Room roomResp `json:"room"`
	}
	if code, e := rcall(t, "POST", "/v1/rooms", host.Tokens.AccessToken, body, &out); code != 201 {
		t.Fatalf("criar sala: %d %s", code, e.Error)
	}
	if out.Code == "" || out.Code != out.Room.Code {
		t.Fatalf("código ausente: %+v", out)
	}
	return out.Room
}

func joinRoom(t *testing.T, u sessionResp, code string) (int, roomResp, apiError) {
	t.Helper()
	var out struct {
		Room roomResp `json:"room"`
	}
	c, e := rcall(t, "POST", "/v1/rooms/join", u.Tokens.AccessToken, map[string]any{"code": code}, &out)
	return c, out.Room, e
}

func getRoom(t *testing.T, u sessionResp, code string) (int, roomResp) {
	t.Helper()
	var out roomResp
	c, _ := rcall(t, "GET", "/v1/rooms/"+code, u.Tokens.AccessToken, nil, &out)
	return c, out
}

func TestRoomCreateRejectsEverythingButTheFiveOptions(t *testing.T) {
	host := newUser(t)
	tok := host.Tokens.AccessToken
	// campos que o servidor decide sozinho: nenhum pode vir do cliente
	for _, body := range []string{
		`{"mode":"solo","min_cars":2,"kill_target":1}`,
		`{"mode":"solo","min_cars":2,"duration_s":5}`,
		`{"mode":"solo","min_cars":2,"target_score":1}`,
		`{"mode":"solo","min_cars":2,"score_weights":{"kills":9999}}`,
		`{"mode":"solo","min_cars":2,"rewards":{"coins":1000000}}`,
		`{"mode":"solo","min_cars":2,"host_id":"x","state":"started","code":"AAAAAA","max_cars":99}`,
		`{"mode":"solo","min_cars":2} {"mode":"duo"}`,
		`nao e json`,
	} {
		if c, e := rcall(t, "POST", "/v1/rooms", tok, body, nil); c != 400 || e.Error == "" {
			t.Fatalf("%s: esperava 400 com erro, veio %d %q", body, c, e.Error)
		}
	}
	if c, _ := rcall(t, "GET", "/v1/rooms/current", tok, nil, nil); c != 404 {
		t.Fatalf("pedido recusado criou sala: %d", c)
	}
	// valores inválidos nas cinco opções
	for _, body := range []string{
		`{"mode":"squad","min_cars":2}`,
		`{"mode":"solo","arena":"lua","min_cars":2}`,
		`{"mode":"solo","bot_difficulty":"insano","min_cars":2}`,
		`{"mode":"solo","min_cars":1}`,
		`{"mode":"solo","min_cars":3}`, // o servidor de teste comporta 2 carros
		`{"mode":"solo","min_cars":0}`,
	} {
		if c, e := rcall(t, "POST", "/v1/rooms", tok, body, nil); c != 400 || e.Error == "" {
			t.Fatalf("%s: esperava 400, veio %d", body, c)
		}
	}
	if c, _ := rcall(t, "POST", "/v1/rooms", "", `{"min_cars":2}`, nil); c != 401 {
		t.Fatalf("sem login: %d", c)
	}

	r := newRoom(t, host, map[string]any{"mode": "duo", "arena": "parque_do_deserto", "fill_bots": true, "bot_difficulty": "hard", "min_cars": 2})
	if len(r.Code) != 6 || strings.ContainsAny(r.Code, "0O1IL") || r.HostID != host.User.ID || r.Mode != "duo" ||
		r.Arena != "parque_do_deserto" || !r.FillBots || r.BotDifficulty != "hard" || r.MinCars != 2 || r.MaxCars != 2 ||
		r.State != "lobby" || len(r.Players) != 1 || r.Players[0].ID != host.User.ID || r.Players[0].Name == "" {
		t.Fatalf("sala criada: %+v", r)
	}
	// padrões: só o mínimo de carros é preciso
	d := newRoom(t, newUser(t), map[string]any{"min_cars": 2})
	if d.Mode != "solo" || d.Arena != "parque_do_deserto" || d.FillBots || d.BotDifficulty != "normal" {
		t.Fatalf("padrões: %+v", d)
	}
}

func TestRoomJoinErrorsAndVisibility(t *testing.T) {
	host, p2, p3, outsider := newUser(t), newUser(t), newUser(t), newUser(t)
	r := newRoom(t, host, map[string]any{"min_cars": 2})

	if c, _, e := joinRoom(t, p2, "ZZZZZZ"); c != 404 || e.Error == "" {
		t.Fatalf("código inexistente: %d", c)
	}
	if c, _, _ := joinRoom(t, p2, "abc"); c != 404 {
		t.Fatalf("código malformado: %d", c)
	}
	if c, _ := rcall(t, "POST", "/v1/rooms/join", p2.Tokens.AccessToken, `{"code":"ABC234","senha":"x"}`, nil); c != 400 {
		t.Fatalf("campo extra no join: %d", c)
	}
	// minúsculas e espaços valem
	c, joined, _ := joinRoom(t, p2, " "+strings.ToLower(r.Code)+" ")
	if c != 200 || len(joined.Players) != 2 {
		t.Fatalf("entrar com código: %d %+v", c, joined)
	}
	// repetir não duplica
	if c, again, _ := joinRoom(t, p2, r.Code); c != 200 || len(again.Players) != 2 {
		t.Fatalf("entrar de novo: %d %+v", c, again)
	}
	// sala cheia (2 carros no servidor de teste)
	if c, _, e := joinRoom(t, p3, r.Code); c != 409 || !strings.Contains(e.Error, "cheia") {
		t.Fatalf("sala cheia: %d %q", c, e.Error)
	}
	// quem não está na sala não a vê
	if c, _ := getRoom(t, outsider, r.Code); c != 404 {
		t.Fatalf("estranho leu a sala: %d", c)
	}
	c, seen := getRoom(t, p2, r.Code)
	if c != 200 || len(seen.Players) != 2 || seen.Players[0].ID != host.User.ID || seen.Players[1].ID != p2.User.ID {
		t.Fatalf("lobby: %d %+v", c, seen)
	}
	if c, cur := func() (int, struct{ Room roomResp }) {
		var o struct{ Room roomResp }
		code, _ := rcall(t, "GET", "/v1/rooms/current", p2.Tokens.AccessToken, nil, &o)
		return code, o
	}(); c != 200 || cur.Room.Code != r.Code {
		t.Fatalf("sala atual: %d %+v", c, cur)
	}
}

func TestRoomJoinRateLimit(t *testing.T) {
	u := newUser(t)
	limited := 0
	for i := 0; i < 14; i++ {
		c, _, e := joinRoom(t, u, "ZZZZZZ")
		if c == 429 {
			limited++
			if e.Error == "" {
				t.Fatal("429 sem mensagem em português")
			}
		} else if c != 404 {
			t.Fatalf("tentativa %d: %d", i, c)
		}
	}
	if limited == 0 {
		t.Fatal("força bruta de códigos não foi limitada")
	}
	// o limite é por jogador: outro jogador, de outro IP, não é afetado
	if c, _, _ := joinRoom(t, newUser(t), "ZZZZZZ"); c != 404 {
		t.Fatalf("outro jogador foi limitado: %d", c)
	}
}

func TestRoomStartWithBotsAndHandoff(t *testing.T) {
	host, guest := newUser(t), newUser(t)
	r := newRoom(t, host, map[string]any{"fill_bots": true, "bot_difficulty": "easy", "min_cars": 2})

	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", guest.Tokens.AccessToken, nil, nil); c != 404 {
		t.Fatalf("estranho iniciando: %d", c)
	} else if e.Error == "" {
		t.Fatal("sem mensagem")
	}
	if c, _, _ := joinRoom(t, guest, r.Code); c != 200 {
		t.Fatalf("join: %d", c)
	}
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", guest.Tokens.AccessToken, nil, nil); c != 403 || !strings.Contains(e.Error, "dono") {
		t.Fatalf("convidado iniciando: %d %q", c, e.Error)
	}

	var started struct {
		State string    `json:"state"`
		Match matchResp `json:"match"`
	}
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, &started); c != 200 {
		t.Fatalf("iniciar: %d %s", c, e.Error)
	}
	m := started.Match
	if started.State != "started" || m.ID == "" || m.Mode != "solo" || m.Arena != "parque_do_deserto" || m.BotDifficulty != "easy" ||
		len(m.Participants) != 2 || m.ServerToken == "" || m.ServerAddr == "" || m.Status != "ready" {
		t.Fatalf("partida: %+v", m)
	}
	for _, p := range m.Participants {
		if p.IsBot {
			t.Fatalf("2 jogadores e mínimo 2: não deveria haver bot: %+v", m.Participants)
		}
	}

	// cada um enxerga a partida com o PRÓPRIO token
	var hostView, guestView roomResp
	rcall(t, "GET", "/v1/rooms/"+r.Code, host.Tokens.AccessToken, nil, &hostView)
	rcall(t, "GET", "/v1/rooms/"+r.Code, guest.Tokens.AccessToken, nil, &guestView)
	if hostView.State != "started" || hostView.Match == nil || guestView.Match == nil ||
		hostView.Match.ID != m.ID || guestView.Match.ID != m.ID ||
		hostView.Match.ServerToken != m.ServerToken || guestView.Match.ServerToken == "" ||
		guestView.Match.ServerToken == hostView.Match.ServerToken {
		t.Fatalf("handoff: host=%+v guest=%+v", hostView.Match, guestView.Match)
	}
	// iniciar de novo, entrar e sair depois de iniciada: 409
	if c, _ := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, nil); c != 409 {
		t.Fatalf("iniciar duas vezes: %d", c)
	}
	if c, _, _ := joinRoom(t, newUser(t), r.Code); c != 409 {
		t.Fatalf("entrar em sala iniciada: %d", c)
	}
	if c, _ := rcall(t, "POST", "/v1/rooms/"+r.Code+"/leave", guest.Tokens.AccessToken, nil, nil); c != 409 {
		t.Fatalf("sair de sala iniciada: %d", c)
	}

	// a finalização e a pontuação são as de sempre: um item por assento
	var seats []map[string]any
	for i, p := range m.Participants {
		seats = append(seats, map[string]any{"car_index": p.CarIndex, "role": p.Role, "kills": 5 - i, "deaths": 1, "distance_m": 100, "damage_dealt": 50, "damage_healed": 0, "orbs_collected": 1})
	}
	if c, _ := rcall(t, "POST", "/v1/service/matches/"+m.ID+"/finish", "service-test-secret", map[string]any{"participants": seats}, nil); c != 200 {
		t.Fatalf("finish da partida da sala: %d", c)
	}
}

func TestRoomStartFillsBotsToMinimumAndBlocksWithoutBots(t *testing.T) {
	// com bots: 1 jogador + bot = 2 carros
	solo := newUser(t)
	r := newRoom(t, solo, map[string]any{"fill_bots": true, "bot_difficulty": "hard", "min_cars": 2})
	var st struct{ Match matchResp }
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", solo.Tokens.AccessToken, nil, &st); c != 200 {
		t.Fatalf("%d %s", c, e.Error)
	}
	bots := 0
	for _, p := range st.Match.Participants {
		if p.IsBot {
			bots++
		}
	}
	if len(st.Match.Participants) != 2 || bots != 1 || st.Match.BotDifficulty != "hard" {
		t.Fatalf("bots: %+v", st.Match)
	}

	// sem bots e sem jogadores suficientes: não inicia e a sala continua aberta
	alone := newUser(t)
	r2 := newRoom(t, alone, map[string]any{"fill_bots": false, "min_cars": 2})
	if c, e := rcall(t, "POST", "/v1/rooms/"+r2.Code+"/start", alone.Tokens.AccessToken, nil, nil); c != 422 || !strings.Contains(e.Error, "mais jogadores") {
		t.Fatalf("sem bots: %d %q", c, e.Error)
	}
	if c, again := getRoom(t, alone, r2.Code); c != 200 || again.State != "lobby" {
		t.Fatalf("a sala deveria seguir no lobby: %d %+v", c, again)
	}
	// com a segunda pessoa, inicia
	other := newUser(t)
	if c, _, _ := joinRoom(t, other, r2.Code); c != 200 {
		t.Fatal("join")
	}
	if c, e := rcall(t, "POST", "/v1/rooms/"+r2.Code+"/start", alone.Tokens.AccessToken, nil, &st); c != 200 || len(st.Match.Participants) != 2 {
		t.Fatalf("%d %s %+v", c, e.Error, st.Match)
	}
}

func TestRoomDuoLineup(t *testing.T) {
	a, b, c3 := newUser(t), newUser(t), newUser(t)
	r := newRoom(t, a, map[string]any{"mode": "duo", "fill_bots": false, "min_cars": 2})
	joinRoom(t, b, r.Code)
	// 2 jogadores em duo = 1 carro; mínimo 2 e sem bots: bloqueia
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", a.Tokens.AccessToken, nil, nil); c != 422 {
		t.Fatalf("duo sem bots: %d %s", c, e.Error)
	}
	_, seen := getRoom(t, a, r.Code)
	if len(seen.Players) != 2 || seen.Players[0].Car != 0 || seen.Players[1].Car != 0 || seen.Players[0].Role != "driver" || seen.Players[1].Role != "gunner" {
		t.Fatalf("duplas pela ordem de entrada: %+v", seen.Players)
	}

	// com bots: a dupla é a do carro 0 e o carro 1 vira bots
	r2 := newRoom(t, c3, map[string]any{"mode": "duo", "fill_bots": true, "min_cars": 2})
	var st struct{ Match matchResp }
	if c, e := rcall(t, "POST", "/v1/rooms/"+r2.Code+"/start", c3.Tokens.AccessToken, nil, &st); c != 200 {
		t.Fatalf("%d %s", c, e.Error)
	}
	human, bots := 0, 0
	for _, p := range st.Match.Participants {
		if p.IsBot {
			bots++
		} else {
			human++
		}
	}
	// 2 carros x 2 assentos; o único humano é o motorista do carro 0
	if st.Match.Mode != "duo" || len(st.Match.Participants) != 4 || human != 1 || bots != 3 {
		t.Fatalf("duo com bots: %+v", st.Match)
	}
}

func TestRoomLeaveTransfersHostAndClosesEmpty(t *testing.T) {
	host, guest := newUser(t), newUser(t)
	r := newRoom(t, host, map[string]any{"min_cars": 2})
	joinRoom(t, guest, r.Code)

	var out struct {
		Status string `json:"status"`
		Closed bool   `json:"closed"`
	}
	if c, _ := rcall(t, "POST", "/v1/rooms/"+r.Code+"/leave", host.Tokens.AccessToken, nil, &out); c != 200 || out.Closed {
		t.Fatalf("dono saindo: %d %+v", c, out)
	}
	c, now := getRoom(t, guest, r.Code)
	if c != 200 || now.HostID != guest.User.ID || len(now.Players) != 1 {
		t.Fatalf("dono deveria passar ao convidado: %d %+v", c, now)
	}
	if c, _ := getRoom(t, host, r.Code); c != 404 {
		t.Fatalf("quem saiu ainda vê a sala: %d", c)
	}
	if c, _ := rcall(t, "POST", "/v1/rooms/"+r.Code+"/leave", host.Tokens.AccessToken, nil, nil); c != 404 {
		t.Fatalf("sair duas vezes: %d", c)
	}
	// o novo dono inicia
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, nil); c != 404 {
		t.Fatalf("ex-dono iniciando: %d %s", c, e.Error)
	}
	// última pessoa sai: a sala fecha e o código deixa de valer
	if c, _ := rcall(t, "POST", "/v1/rooms/"+r.Code+"/leave", guest.Tokens.AccessToken, nil, &out); c != 200 || !out.Closed {
		t.Fatalf("sala vazia: %d %+v", c, out)
	}
	if c, _, _ := joinRoom(t, host, r.Code); c != 404 {
		t.Fatalf("código de sala fechada: %d", c)
	}
}

func TestRoomOneLobbyPerUserAndQueueInteraction(t *testing.T) {
	a, b := newUser(t), newUser(t)
	r1 := newRoom(t, a, map[string]any{"min_cars": 2})
	// criar outra sala tira o jogador da primeira (que, vazia, fecha)
	r2 := newRoom(t, a, map[string]any{"min_cars": 2})
	if c, _ := getRoom(t, a, r1.Code); c != 404 {
		t.Fatalf("sala antiga deveria ter fechado: %d", c)
	}
	// entrar noutra sala também
	joinRoom(t, b, r2.Code)
	r3 := newRoom(t, newUser(t), map[string]any{"min_cars": 2})
	if c, _, _ := joinRoom(t, b, r3.Code); c != 200 {
		t.Fatalf("trocar de sala: %d", c)
	}
	if _, seen := getRoom(t, a, r2.Code); len(seen.Players) != 1 {
		t.Fatalf("b deveria ter saído da sala 2: %+v", seen)
	}
	// na fila, não cria nem entra em sala; entrar na fila tira das salas
	q := newUser(t)
	if c, _ := rcall(t, "POST", "/v1/matchmaking/join", q.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil); c != 201 {
		t.Fatalf("fila: %d", c)
	}
	if c, e := rcall(t, "POST", "/v1/rooms", q.Tokens.AccessToken, map[string]any{"min_cars": 2}, nil); c != 409 || e.Error == "" {
		t.Fatalf("criar sala na fila: %d", c)
	}
	rcall(t, "POST", "/v1/matchmaking/cancel", q.Tokens.AccessToken, nil, nil)
	own := newRoom(t, q, map[string]any{"min_cars": 2})
	if c, _ := rcall(t, "POST", "/v1/matchmaking/join", q.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil); c != 201 {
		t.Fatalf("fila: %d", c)
	}
	if c, _ := getRoom(t, q, own.Code); c != 404 {
		t.Fatalf("entrar na fila deveria tirar da sala: %d", c)
	}
	rcall(t, "POST", "/v1/matchmaking/cancel", q.Tokens.AccessToken, nil, nil)
}

func TestRoomConcurrency(t *testing.T) {
	// 8 jogadores disputam 1 vaga (MatchSize=2: dono + 1)
	host := newUser(t)
	r := newRoom(t, host, map[string]any{"min_cars": 2})
	users := make([]sessionResp, 8)
	for i := range users {
		users[i] = newUser(t)
	}
	var wg sync.WaitGroup
	var mu sync.Mutex
	codes := map[int]int{}
	for _, u := range users {
		wg.Add(1)
		go func() {
			defer wg.Done()
			c, _, _ := joinRoom(t, u, r.Code)
			mu.Lock()
			codes[c]++
			mu.Unlock()
		}()
	}
	wg.Wait()
	if codes[200] != 1 || codes[409] != 7 {
		t.Fatalf("1 vaga: %v", codes)
	}
	if _, seen := getRoom(t, host, r.Code); len(seen.Players) != 2 {
		t.Fatalf("sala deveria ter 2 jogadores: %+v", seen.Players)
	}

	// iniciar várias vezes ao mesmo tempo: só uma cria a partida
	codes = map[int]int{}
	ids := map[string]bool{}
	for i := 0; i < 6; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			var st struct{ Match matchResp }
			c, _ := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, &st)
			mu.Lock()
			codes[c]++
			if c == 200 {
				ids[st.Match.ID] = true
			}
			mu.Unlock()
		}()
	}
	wg.Wait()
	if codes[200] != 1 || codes[409] != 5 || len(ids) != 1 {
		t.Fatalf("iniciar: %v %v", codes, ids)
	}
	// o mesmo jogador entrando em duas salas ao mesmo tempo: fica em uma só
	h1, h2, mover := newUser(t), newUser(t), newUser(t)
	ra := newRoom(t, h1, map[string]any{"min_cars": 2})
	rb := newRoom(t, h2, map[string]any{"min_cars": 2})
	for _, code := range []string{ra.Code, rb.Code} {
		wg.Add(1)
		go func() {
			defer wg.Done()
			joinRoom(t, mover, code)
		}()
	}
	wg.Wait()
	in := 0
	for _, pair := range []struct {
		h    sessionResp
		code string
	}{{h1, ra.Code}, {h2, rb.Code}} {
		if _, seen := getRoom(t, pair.h, pair.code); len(seen.Players) == 2 {
			in++
		}
	}
	if in != 1 {
		t.Fatalf("o jogador deveria estar em uma sala só, está em %d", in)
	}
}

func TestRoomExpiryAndSweep(t *testing.T) {
	host, guest := newUser(t), newUser(t)
	r := newRoom(t, host, map[string]any{"min_cars": 2})
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, testApp.dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)

	// entrar renova o prazo de 30 minutos
	var before, after time.Time
	conn.QueryRow(ctx, `SELECT expires_at FROM rooms WHERE code=$1`, r.Code).Scan(&before)
	time.Sleep(20 * time.Millisecond)
	joinRoom(t, guest, r.Code)
	conn.QueryRow(ctx, `SELECT expires_at FROM rooms WHERE code=$1`, r.Code).Scan(&after)
	if !after.After(before) || time.Until(after) < 29*time.Minute || time.Until(after) > 31*time.Minute {
		t.Fatalf("prazo do lobby: antes=%v depois=%v", before, after)
	}

	// vencida: some para todos, mesmo antes de o sweeper apagar
	if _, err := conn.Exec(ctx, `UPDATE rooms SET expires_at = now() - interval '1 second' WHERE code=$1`, r.Code); err != nil {
		t.Fatal(err)
	}
	if c, _ := getRoom(t, host, r.Code); c != 404 {
		t.Fatalf("sala vencida: %d", c)
	}
	if c, _, _ := joinRoom(t, newUser(t), r.Code); c != 404 {
		t.Fatalf("entrar em sala vencida: %d", c)
	}
	if c, e := rcall(t, "POST", "/v1/rooms/"+r.Code+"/start", host.Tokens.AccessToken, nil, nil); c != 404 {
		t.Fatalf("iniciar sala vencida: %d %s", c, e.Error)
	}
	// quem estava nela pode criar outra
	if c, _ := rcall(t, "POST", "/v1/rooms", host.Tokens.AccessToken, map[string]any{"min_cars": 2}, nil); c != 201 {
		t.Fatalf("criar depois de vencer: %d", c)
	}
	var n int
	conn.QueryRow(ctx, `SELECT count(*) FROM rooms WHERE code=$1`, r.Code).Scan(&n)
	if n != 1 {
		t.Fatalf("a sala vencida deveria seguir no banco até o sweeper: %d", n)
	}
	// o sweeper apaga a vencida e a partida iniciada há muito tempo, e só elas
	if _, err := conn.Exec(ctx, `UPDATE rooms SET state='started', updated_at = now() - interval '3 hours' WHERE code <> $1 AND host_id = $2`, r.Code, host.User.ID); err != nil {
		t.Fatal(err)
	}
	live := newRoom(t, newUser(t), map[string]any{"min_cars": 2})
	st := openStore(t)
	if _, err := st.SweepRooms(ctx, time.Now(), time.Now().Add(-2*time.Hour)); err != nil {
		t.Fatal(err)
	}
	conn.QueryRow(ctx, `SELECT count(*) FROM rooms WHERE code IN ($1,$2)`, r.Code, live.Code).Scan(&n)
	if n != 1 {
		t.Fatalf("sweeper: deveria sobrar só a sala ativa, sobraram %d", n)
	}
	if c, _ := getRoom(t, host, live.Code); c != 404 {
		t.Fatal("o dono da sala ativa é outro jogador")
	}
}
