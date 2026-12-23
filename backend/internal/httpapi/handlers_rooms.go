package httpapi

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"
	"sync/atomic"
	"time"

	"github.com/go-chi/chi/v5"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/ratelimit"
	"github.com/clashofcars/backend/internal/rooms"
)

// Limites do "entrar com código": o código tem ~30^6 combinações, então o
// limite por usuário e por IP é o que impede adivinhar por força bruta.
// Os valores vêm de ROOM_JOIN_* (padrão: usuário 0,2/s rajada 8; IP 0,5/s rajada 20).
var roomJoinCalls atomic.Int64

type roomPlayerView struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Car  int    `json:"car"`
	Role string `json:"role"`
}

type roomView struct {
	Code          string               `json:"code"`
	HostID        string               `json:"host_id"`
	Mode          domain.MatchMode     `json:"mode"`
	Arena         string               `json:"arena"`
	FillBots      bool                 `json:"fill_bots"`
	BotDifficulty domain.BotDifficulty `json:"bot_difficulty"`
	MinCars       int                  `json:"min_cars"`
	MaxCars       int                  `json:"max_cars"`
	State         domain.RoomState     `json:"state"`
	ExpiresAt     time.Time            `json:"expires_at"`
	Players       []roomPlayerView     `json:"players"`
	Match         *domain.Match        `json:"match,omitempty"`
}

func (s *Server) roomView(r *http.Request, room domain.Room) roomView {
	v := roomView{
		Code: room.Code, HostID: room.HostID, Mode: room.Mode, Arena: arena.Normalize(room.Arena), FillBots: room.FillBots,
		BotDifficulty: room.BotDifficulty, MinCars: room.MinCars, MaxCars: s.rooms.MaxCarsFor(room.Arena), State: room.State,
		ExpiresAt: room.ExpiresAt, Players: make([]roomPlayerView, 0, len(room.Players)),
	}
	for i, p := range room.Players {
		pv := roomPlayerView{ID: p.UserID, Name: p.Name, Car: i, Role: string(domain.RoleDriver)}
		if room.Mode == domain.ModeDuo {
			pv.Car = i / 2
			if i%2 == 1 {
				pv.Role = string(domain.RoleGunner)
			}
		}
		v.Players = append(v.Players, pv)
	}
	if room.State == domain.RoomStarted && room.MatchID != "" {
		if m, err := s.store.GetMatch(r.Context(), room.MatchID); err == nil {
			// o token é por assento: cada jogador recebe só o seu
			m.ServerToken = seatTokenFor(m, userID(r))
			v.Match = &m
		}
	}
	return v
}

func writeRoomError(w http.ResponseWriter, err error) {
	var e *rooms.Error
	if errors.As(err, &e) {
		writeError(w, e.Status, e.Msg)
		return
	}
	writeError(w, http.StatusInternalServerError, "Erro interno. Tente de novo.")
}

// decodeStrict rejeita campos que não são das opções da sala: o cliente não
// decide fim de partida, duração, pontuação nem recompensas.
func decodeStrict(w http.ResponseWriter, r *http.Request, dst any) bool {
	raw, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 4096))
	if err != nil {
		writeError(w, http.StatusBadRequest, "Corpo inválido.")
		return false
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	if err := dec.Decode(dst); err != nil {
		msg := "Corpo inválido."
		if rest, ok := strings.CutPrefix(err.Error(), "json: unknown field "); ok {
			msg = "Campo não permitido: " + strings.Trim(rest, `"`) + ". A sala só aceita modo, arena, bots, dificuldade e mínimo de carros."
		}
		writeError(w, http.StatusBadRequest, msg)
		return false
	}
	if dec.More() {
		writeError(w, http.StatusBadRequest, "Corpo inválido.")
		return false
	}
	return true
}

func (s *Server) handleCreateRoom(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Mode          string `json:"mode"`
		Arena         string `json:"arena"`
		FillBots      bool   `json:"fill_bots"`
		BotDifficulty string `json:"bot_difficulty"`
		MinCars       *int   `json:"min_cars"`
	}
	if !decodeStrict(w, r, &req) {
		return
	}
	opts := rooms.Options{
		Mode: domain.MatchMode(req.Mode), Arena: req.Arena, FillBots: req.FillBots,
		BotDifficulty: domain.BotDifficulty(req.BotDifficulty), MinCars: rooms.MinCarsDefault,
	}
	if req.MinCars != nil {
		opts.MinCars = *req.MinCars
		if opts.MinCars == rooms.MinCarsDefault {
			opts.MinCars = 0 // -1 é só o marcador interno de "sem min_cars"
		}
	}
	room, err := s.rooms.Create(r.Context(), userID(r), opts)
	if err != nil {
		writeRoomError(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"code": room.Code, "room": s.roomView(r, room)})
}

func (s *Server) handleJoinRoom(w http.ResponseWriter, r *http.Request) {
	if roomJoinCalls.Add(1)%500 == 0 {
		s.roomJoinByUser.Cleanup(10 * time.Minute)
		s.roomJoinByIP.Cleanup(10 * time.Minute)
	}
	if !s.roomJoinByIP.Allow(ratelimit.ClientIP(r)) || !s.roomJoinByUser.Allow(userID(r)) {
		w.Header().Set("Retry-After", "10")
		writeError(w, http.StatusTooManyRequests, "Muitas tentativas de entrar. Aguarde um pouco e tente de novo.")
		return
	}
	var req struct {
		Code string `json:"code"`
	}
	if !decodeStrict(w, r, &req) {
		return
	}
	room, err := s.rooms.Join(r.Context(), userID(r), req.Code)
	if err != nil {
		writeRoomError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"room": s.roomView(r, room)})
}

func (s *Server) handleCurrentRoom(w http.ResponseWriter, r *http.Request) {
	room, err := s.rooms.Current(r.Context(), userID(r))
	if err != nil {
		writeRoomError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"room": s.roomView(r, room)})
}

func (s *Server) handleGetRoom(w http.ResponseWriter, r *http.Request) {
	room, err := s.rooms.Get(r.Context(), userID(r), chi.URLParam(r, "code"))
	if err != nil {
		writeRoomError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, s.roomView(r, room))
}

func (s *Server) handleLeaveRoom(w http.ResponseWriter, r *http.Request) {
	closed, err := s.rooms.Leave(r.Context(), userID(r), chi.URLParam(r, "code"))
	if err != nil {
		writeRoomError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "left", "closed": closed})
}

func (s *Server) handleStartRoom(w http.ResponseWriter, r *http.Request) {
	room, matchID, err := s.rooms.Start(r.Context(), userID(r), chi.URLParam(r, "code"))
	if err != nil {
		writeRoomError(w, err)
		return
	}
	m, err := s.store.GetMatch(r.Context(), matchID)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	m.ServerToken = seatTokenFor(m, userID(r))
	writeJSON(w, http.StatusOK, map[string]any{"code": room.Code, "state": room.State, "match": m})
}
