package integration

import (
	"encoding/json"
	"net/http"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

func dialMatch(t *testing.T, matchID, token string) (*websocket.Conn, *http.Response, error) {
	t.Helper()
	u := "ws" + strings.TrimPrefix(testApp.server.URL, "http") +
		"/v1/match/ws?match_id=" + url.QueryEscape(matchID) + "&token=" + url.QueryEscape(token)
	return websocket.DefaultDialer.Dial(u, nil)
}

func readWS(t *testing.T, conn *websocket.Conn) map[string]any {
	t.Helper()
	conn.SetReadDeadline(time.Now().Add(5 * time.Second))
	_, data, err := conn.ReadMessage()
	if err != nil {
		t.Fatalf("ler mensagem WS: %v", err)
	}
	var m map[string]any
	if err := json.Unmarshal(data, &m); err != nil {
		t.Fatalf("payload WS inválido: %v (%s)", err, data)
	}
	return m
}

func sendWS(t *testing.T, conn *websocket.Conn, payload any) {
	t.Helper()
	b, _ := json.Marshal(payload)
	if err := conn.WriteMessage(websocket.TextMessage, b); err != nil {
		t.Fatalf("escrever WS: %v", err)
	}
}

func TestMatchWSRelayAndAuth(t *testing.T) {
	a := createGuest(t, "device-ws-a")
	b := createGuest(t, "device-ws-b")
	doJSON(t, http.MethodPost, "/v1/matchmaking/join", a.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil)
	doJSON(t, http.MethodPost, "/v1/matchmaking/join", b.Tokens.AccessToken, map[string]any{"mode": "solo"}, nil)
	m := waitMatched(t, a.Tokens.AccessToken)
	if len(m.Participants) != 2 {
		t.Fatalf("esperava 2 participantes, obteve %d", len(m.Participants))
	}

	// A conecta e recebe o welcome (sem peers ainda).
	connA, respA, err := dialMatch(t, m.ID, a.Tokens.AccessToken)
	if err != nil {
		t.Fatalf("conectar A: %v", err)
	}
	defer connA.Close()
	if respA.StatusCode != http.StatusSwitchingProtocols {
		t.Fatalf("A status=%d", respA.StatusCode)
	}
	welcomeA := readWS(t, connA)
	if welcomeA["type"] != "welcome" {
		t.Fatalf("A esperava welcome, obteve %v", welcomeA["type"])
	}
	dataA := welcomeA["data"].(map[string]any)
	if int(dataA["car"].(float64)) != m.Participants[0].CarIndex {
		t.Fatalf("car de A = %v", dataA["car"])
	}

	// B conecta e recebe o welcome com A como peer.
	connB, _, err := dialMatch(t, m.ID, b.Tokens.AccessToken)
	if err != nil {
		t.Fatalf("conectar B: %v", err)
	}
	defer connB.Close()
	welcomeB := readWS(t, connB)
	dataB := welcomeB["data"].(map[string]any)
	peers := dataB["peers"].([]any)
	if len(peers) != 1 {
		t.Fatalf("B esperava 1 peer (A), obteve %d", len(peers))
	}

	// A recebe peer_joined de B.
	joinedA := readWS(t, connA)
	if joinedA["type"] != "peer_joined" {
		t.Fatalf("A esperava peer_joined, obteve %v", joinedA["type"])
	}

	// A manda estado; B recebe o estado com o car de A, seq=1 e o d opaco.
	sendWS(t, connA, map[string]any{"type": "state", "data": map[string]any{"pos": 1, "rot": 2}})
	stB := readWS(t, connB)
	if stB["type"] != "state" {
		t.Fatalf("B esperava state, obteve %v", stB["type"])
	}
	d := stB["data"].(map[string]any)
	if int(d["car"].(float64)) != m.Participants[0].CarIndex {
		t.Fatalf("car do remetente = %v", d["car"])
	}
	if int(d["seq"].(float64)) != 1 {
		t.Fatalf("seq = %v", d["seq"])
	}

	// ping/pong ecoa o t.
	sendWS(t, connA, map[string]any{"type": "ping", "data": map[string]any{"t": 1234}})
	pong := readWS(t, connA)
	if pong["type"] != "pong" {
		t.Fatalf("esperava pong, obteve %v", pong["type"])
	}
	if int(pong["data"].(map[string]any)["t"].(float64)) != 1234 {
		t.Fatalf("pong.t = %v", pong["data"])
	}

	// Não participante recebe 403.
	c := createGuest(t, "device-ws-c")
	_, respC, err := dialMatch(t, m.ID, c.Tokens.AccessToken)
	if err == nil {
		t.Fatalf("não participante deveria receber 403, conectou")
	}
	if respC == nil || respC.StatusCode != http.StatusForbidden {
		t.Fatalf("não participante: status esperado 403, obteve %v", respC)
	}
}
