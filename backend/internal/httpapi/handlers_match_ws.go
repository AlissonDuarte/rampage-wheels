package httpapi

import (
	"encoding/json"
	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"

	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchrelay"
)

const (
	matchWSPongWait       = 60 * time.Second
	matchWSPingPeriod     = 30 * time.Second
	matchWSWriteWait      = 10 * time.Second
	matchWSMaxMessageSize = 2048
	matchWSSendBuffer     = 32
)

// handleMatchWS abre a conexão de partida (fase 1): o jogador autentica com o
// access token (query param) e informa o match_id; só participantes humanos de
// uma partida aberta (ready/in_progress) são aceitos.
func (s *Server) handleMatchWS(w http.ResponseWriter, r *http.Request) {
	token := r.URL.Query().Get("token")
	claims, err := s.auth.Authenticate(token)
	if err != nil {
		http.Error(w, "não autorizado", http.StatusUnauthorized)
		return
	}
	if isGuestProvider(claims.Provider) {
		http.Error(w, msgContaNecessaria, http.StatusForbidden)
		return
	}
	matchID := r.URL.Query().Get("match_id")
	if matchID == "" {
		http.Error(w, "match_id ausente", http.StatusBadRequest)
		return
	}
	m, err := s.store.GetMatch(r.Context(), matchID)
	if err != nil {
		http.Error(w, "partida não encontrada", http.StatusNotFound)
		return
	}
	if m.Status != domain.MatchReady && m.Status != domain.MatchInProgress {
		http.Error(w, "partida não está aberta", http.StatusForbidden)
		return
	}
	car, role, ok := humanSeat(m, claims.UserID)
	if !ok {
		http.Error(w, "você não participa desta partida", http.StatusForbidden)
		return
	}

	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}

	roster := make([]matchrelay.Peer, 0, len(m.Participants))
	for _, p := range m.Participants {
		roster = append(roster, matchrelay.Peer{Car: p.CarIndex, Role: string(p.Role), Bot: p.IsBot})
	}

	c := &matchClient{conn: conn, send: make(chan []byte, matchWSSendBuffer)}
	seat, welcome := s.relay.JoinArena(matchID, claims.UserID, car, role, roster, c, m.Arena)

	go c.writePump()
	c.Send(welcome)
	go c.readPump(s, matchID, seat)
}

func humanSeat(m domain.Match, userID string) (car int, role string, ok bool) {
	for _, p := range m.Participants {
		if !p.IsBot && p.UserID == userID {
			return p.CarIndex, string(p.Role), true
		}
	}
	return 0, "", false
}

type matchClient struct {
	conn      *websocket.Conn
	send      chan []byte
	closeOnce sync.Once
}

// Send enfileira sem bloquear (descarta se a fila estiver cheia).
func (c *matchClient) Send(payload []byte) {
	select {
	case c.send <- payload:
	default:
	}
}

// Close encerra a conexão de forma idempotente (fecha o canal de envio; o
// writePump, ao notar o canal fechado, fecha o WebSocket).
func (c *matchClient) Close() {
	c.closeOnce.Do(func() { close(c.send) })
}

func (c *matchClient) writePump() {
	ticker := time.NewTicker(matchWSPingPeriod)
	defer func() {
		ticker.Stop()
		c.conn.Close()
	}()
	for {
		select {
		case msg, ok := <-c.send:
			c.conn.SetWriteDeadline(time.Now().Add(matchWSWriteWait))
			if !ok {
				c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				return
			}
		case <-ticker.C:
			c.conn.SetWriteDeadline(time.Now().Add(matchWSWriteWait))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

func (c *matchClient) readPump(s *Server, matchID string, seat *matchrelay.Seat) {
	defer func() {
		s.relay.Leave(matchID, seat)
		c.conn.Close()
	}()
	c.conn.SetReadLimit(matchWSMaxMessageSize)
	c.conn.SetReadDeadline(time.Now().Add(matchWSPongWait))
	c.conn.SetPongHandler(func(string) error {
		c.conn.SetReadDeadline(time.Now().Add(matchWSPongWait))
		return nil
	})
	limiter := matchrelay.NewMsgLimiter(time.Now, matchrelay.MsgRatePerSec, matchrelay.MsgBurst, matchrelay.MsgMaxAbuse)
	for {
		_, data, err := c.conn.ReadMessage()
		if err != nil {
			return
		}
		ok, abusive := limiter.Allow()
		if abusive {
			return // abuso sustentado: derruba a conexão
		}
		if !ok {
			continue // acima da taxa: descarta
		}
		c.handleMessage(s, matchID, seat, data)
	}
}

func (c *matchClient) handleMessage(s *Server, matchID string, seat *matchrelay.Seat, data []byte) {
	var in struct {
		Type string          `json:"type"`
		Data json.RawMessage `json:"data"`
	}
	if err := json.Unmarshal(data, &in); err != nil {
		return
	}
	switch in.Type {
	case "state":
		if len(in.Data) > matchrelay.MaxStateDataBytes {
			return // dado maior que o permitido: descarta
		}
		dados, ok := matchrelay.NormalizeState(in.Data)
		if !ok {
			return // não é um objeto JSON: descarta
		}
		s.relay.RelayState(matchID, seat, dados)
	case "ping":
		var p struct {
			T any `json:"t"`
		}
		_ = json.Unmarshal(in.Data, &p)
		pong, _ := json.Marshal(map[string]any{"type": "pong", "data": map[string]any{"t": p.T}})
		c.Send(pong)
	default:
		// tipo desconhecido: ignora silenciosamente.
	}
}
