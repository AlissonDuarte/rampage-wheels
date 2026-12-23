package httpapi

import (
	"errors"
	"net/http"
	"strconv"
	"strings"

	"github.com/go-chi/chi/v5"

	"github.com/clashofcars/backend/internal/arena"
	"github.com/clashofcars/backend/internal/domain"
	"github.com/clashofcars/backend/internal/matchmaking"
	"github.com/clashofcars/backend/internal/store"
)

func (s *Server) handleMatchmakingJoin(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Mode    string  `json:"mode"`
		PartyID string  `json:"party_id"`
		Role    *string `json:"role"`
		Arena   string  `json:"arena"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}
	mode := domain.MatchMode(req.Mode)
	if mode != domain.ModeSolo && mode != domain.ModeDuo {
		writeError(w, http.StatusBadRequest, "mode deve ser 'solo' ou 'duo'")
		return
	}
	arenaID, okArena := arena.Parse(req.Arena) // vazio = deserto (clientes antigos)
	if !okArena {
		writeError(w, http.StatusBadRequest, "Arena inválida. Use "+strings.Join(arena.All, " ou ")+".")
		return
	}
	var role *domain.MatchRole
	if req.Role != nil {
		r := domain.MatchRole(*req.Role)
		if r != domain.RoleDriver && r != domain.RoleGunner {
			writeError(w, http.StatusBadRequest, "role deve ser 'driver' ou 'gunner'")
			return
		}
		role = &r
	}
	s.rooms.LeaveLobbies(r.Context(), userID(r)) // quem entra na fila sai das salas
	ticket, err := s.mm.Join(r.Context(), userID(r), mode, req.PartyID, role, arenaID)
	if err != nil {
		if errors.Is(err, matchmaking.ErrArenaUnavailable) {
			writeError(w, http.StatusBadRequest, "Esta arena não está disponível na fila agora.")
			return
		}
		if err == matchmaking.ErrAlreadyQueued {
			writeError(w, http.StatusConflict, "jogador já está na fila")
			return
		}
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, ticket)
}

func (s *Server) handleMatchmakingCancel(w http.ResponseWriter, r *http.Request) {
	if err := s.mm.Cancel(r.Context(), userID(r)); err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "cancelled"})
}

func (s *Server) handleMatchmakingStatus(w http.ResponseWriter, r *http.Request) {
	uid := userID(r)
	t, err := s.store.GetLatestTicket(r.Context(), uid)
	if err != nil {
		if err == store.ErrNotFound {
			writeJSON(w, http.StatusOK, map[string]any{"status": "idle"})
			return
		}
		writeStoreError(w, err)
		return
	}

	resp := map[string]any{
		"status":    string(t.Status),
		"ticket_id": t.ID,
		"mode":      t.Mode,
	}
	if t.Status == domain.TicketMatched && t.MatchID != nil {
		m, err := s.store.GetMatch(r.Context(), *t.MatchID)
		if err != nil {
			writeStoreError(w, err)
			return
		}
		// Token é por assento: devolve apenas o do próprio jogador.
		m.ServerToken = seatTokenFor(m, uid)
		resp["match"] = m
	}
	writeJSON(w, http.StatusOK, resp)
}

func seatTokenFor(m domain.Match, userID string) string {
	for _, p := range m.Participants {
		if !p.IsBot && p.UserID == userID {
			return p.Token
		}
	}
	return ""
}

func (s *Server) handleListMatches(w http.ResponseWriter, r *http.Request) {
	limit := 20
	if v := r.URL.Query().Get("limit"); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			limit = n
		}
	}
	matches, err := s.store.ListMatchHistory(r.Context(), userID(r), limit)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"matches": matches})
}

func (s *Server) handleGetMatch(w http.ResponseWriter, r *http.Request) {
	id := chi.URLParam(r, "id")
	m, err := s.store.GetMatch(r.Context(), id)
	if err != nil {
		writeStoreError(w, err)
		return
	}
	writeJSON(w, http.StatusOK, m)
}
