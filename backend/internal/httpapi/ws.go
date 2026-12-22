package httpapi

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"

	"github.com/clashofcars/backend/internal/auth"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/store"
)

const (
	writeWait      = 10 * time.Second
	pongWait       = 60 * time.Second
	pingPeriod     = 30 * time.Second
	maxMessageSize = 4096
)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  1024,
	WriteBufferSize: 1024,
	// Desenvolvimento: aceita qualquer origem. Em produção, restringir.
	CheckOrigin: func(r *http.Request) bool { return true },
}

type client struct {
	conn   *websocket.Conn
	send   chan []byte
	userID string
}

type Hub struct {
	mu      sync.RWMutex
	clients map[string]*client
	auth    *auth.Service
	store   store.Store
	log     *slog.Logger

	// LockRoles recusa choose_role quando os assentos já foram entregues ao
	// servidor de partida.
	LockRoles bool
}

func NewHub(a *auth.Service, st store.Store, log *slog.Logger) *Hub {
	return &Hub{
		clients: make(map[string]*client),
		auth:    a,
		store:   st,
		log:     log,
	}
}

// NotifyUsers implementa matchmaking.Notifier.
func (h *Hub) NotifyUsers(userIDs []string, ev matchmaking.Event) {
	payload, err := json.Marshal(ev)
	if err != nil {
		return
	}
	for _, uid := range userIDs {
		h.mu.RLock()
		c, ok := h.clients[uid]
		h.mu.RUnlock()
		if !ok {
			continue
		}
		select {
		case c.send <- payload:
		default:
			// Conexão lenta: descarta para não bloquear o matchmaking.
		}
	}
}

func (h *Hub) ServeWS(w http.ResponseWriter, r *http.Request) {
	token := r.URL.Query().Get("token")
	claims, err := h.auth.Authenticate(token)
	if err != nil {
		http.Error(w, "não autorizado", http.StatusUnauthorized)
		return
	}
	if isGuestProvider(claims.Provider) {
		http.Error(w, msgContaNecessaria, http.StatusForbidden)
		return
	}
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	c := &client{conn: conn, send: make(chan []byte, 32), userID: claims.UserID}

	h.mu.Lock()
	if old, ok := h.clients[c.userID]; ok {
		close(old.send)
	}
	h.clients[c.userID] = c
	h.mu.Unlock()

	go h.writePump(c)
	go h.readPump(c)
}

func (h *Hub) writePump(c *client) {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		c.conn.Close()
	}()
	for {
		select {
		case msg, ok := <-c.send:
			c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				return
			}
		case <-ticker.C:
			c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

func (h *Hub) readPump(c *client) {
	defer func() {
		h.remove(c)
		c.conn.Close()
	}()
	c.conn.SetReadLimit(maxMessageSize)
	c.conn.SetReadDeadline(time.Now().Add(pongWait))
	c.conn.SetPongHandler(func(string) error {
		c.conn.SetReadDeadline(time.Now().Add(pongWait))
		return nil
	})
	for {
		_, data, err := c.conn.ReadMessage()
		if err != nil {
			return
		}
		h.handleMessage(c, data)
	}
}

func (h *Hub) remove(c *client) {
	h.mu.Lock()
	if cur, ok := h.clients[c.userID]; ok && cur == c {
		delete(h.clients, c.userID)
	}
	h.mu.Unlock()
}

type wsIn struct {
	Type string          `json:"type"`
	Data json.RawMessage `json:"data"`
}

func (h *Hub) handleMessage(c *client, data []byte) {
	var in wsIn
	if err := json.Unmarshal(data, &in); err != nil {
		return
	}
	switch in.Type {
	case "choose_role":
		h.handleChooseRole(c, in.Data)
	case "heartbeat":
		// mantém vivo; o ping/pong já trata a detecção de desconexão.
	default:
		// mensagem desconhecida: ignora silenciosamente.
	}
}

func (h *Hub) handleChooseRole(c *client, data json.RawMessage) {
	var req struct {
		MatchID string `json:"match_id"`
		Role    string `json:"role"`
	}
	if err := json.Unmarshal(data, &req); err != nil {
		h.sendError(c, "choose_role inválido")
		return
	}
	role := domain.MatchRole(req.Role)
	if role != domain.RoleDriver && role != domain.RoleGunner {
		h.sendError(c, "role deve ser driver ou gunner")
		return
	}
	if h.LockRoles {
		h.sendError(c, "troca de papel indisponível nesta partida")
		return
	}
	ctx := context.Background()
	m, err := h.store.GetMatch(ctx, req.MatchID)
	if err != nil {
		h.sendError(c, "partida não encontrada")
		return
	}
	if err := h.store.SwapParticipantRole(ctx, req.MatchID, c.userID, role); err != nil {
		h.sendError(c, "não foi possível trocar de papel")
		return
	}
	// Transmite a escolha para todos os participantes da partida.
	ids := participantUserIDs(m)
	h.NotifyUsers(ids, matchmaking.Event{Type: matchmaking.EventRoleChoice, Data: map[string]any{
		"match_id": req.MatchID,
		"user_id":  c.userID,
		"role":     role,
	}})
}

func (h *Hub) sendError(c *client, msg string) {
	h.NotifyUsers([]string{c.userID}, matchmaking.Event{Type: matchmaking.EventError, Data: map[string]any{"message": msg}})
}

func participantUserIDs(m domain.Match) []string {
	var out []string
	for _, p := range m.Participants {
		if p.UserID != "" {
			out = append(out, p.UserID)
		}
	}
	return out
}
